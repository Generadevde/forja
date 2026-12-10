class_name Headlines
extends RefCounted
## Manchetes (GP-06, GP-07): as histórias mais importantes da crônica desde a última vez que você
## leu. A importância sai de regras em dados (content/procgen/gameplay.json → manchetes): peso por
## tipo de acontecimento, mais quem é importante, mais o seu cânone, mais o seu personagem, mais o
## que é recente. Cada manchete diz onde foi e sugere alguém envolvido para encarnar.
##
## "Lido" é uma marca no estado do universo (`manchetes_lido`): o relógio da última leitura.


static func cfg() -> Dictionary:
	return Ambitions.data().get("manchetes", {})


## As regras deste universo: as do arquivo, com o que o criador ajustou no painel por cima
## (`state.data.manchetes_regras`: {"max": n, "destaque": [grupos que pesam mais]}).
static func rules(s: UniverseSession) -> Dictionary:
	var c: Dictionary = cfg().duplicate(true)
	var mine: Dictionary = s.state.data.get("manchetes_regras", {})
	if mine.has("max"):
		c.max = int(mine.max)
		c.min = mini(int(c.get("min", 3)), int(mine.max))
	c.destaque = mine.get("destaque", [])
	return c


static func set_rule(s: UniverseSession, key: String, value: Variant) -> void:
	if not s.state.data.has("manchetes_regras"):
		s.state.data.manchetes_regras = {}
	s.state.data.manchetes_regras[key] = value


static func read_mark(s: UniverseSession) -> float:
	return float(s.state.data.get("manchetes_lido", -1.0))


## Marca tudo até agora como lido (ao fechar a tela de manchetes).
static func mark_read(s: UniverseSession) -> void:
	s.state.data.manchetes_lido = s.now()


static func kind_of(e: Dictionary) -> String:
	var k := str(e.get("subtipo", ""))
	if not k.is_empty():
		return k
	k = str(e.get("tipo", ""))
	return k if not k.is_empty() else ("evento" if e.has("evento") else "")


## O texto de uma entrada (acontecimentos guardam nome e desfecho à parte).
static func text_of(e: Dictionary) -> String:
	var t := str(e.get("texto", ""))
	if e.has("evento") and e.has("nome"):
		return "%s: %s" % [str(e.nome), t] if not t.is_empty() else "%s terminou (%s)." % [str(e.nome), str(e.get("desfecho", "?"))]
	return t


static func _alive(s: UniverseSession, iid: String) -> bool:
	return s.instances().has(iid) and str(s.instances()[iid].get("estado", "ativo")) != "morto"


static func people_of(s: UniverseSession, e: Dictionary) -> Array:
	var out := []
	for x in e.get("envolvidos", []):
		if s.instances().has(str(x)) and not str(x) in out:
			out.append(str(x))
	var q := str(e.get("quem", ""))
	if s.instances().has(q) and not q in out:
		out.append(q)
	return out


## O peso do TIPO de acontecimento (sem os bônus): é ele que o piso olha.
static func base_weight(e: Dictionary, c: Dictionary) -> float:
	var pesos: Dictionary = c.get("peso", {})
	var kind := kind_of(e)
	return float(pesos[kind]) if pesos.has(kind) else float(e.get("peso", pesos.get(str(e.get("tipo", "")), 2)))


## Quanto pesa uma entrada da crônica (regras em dados; `rules` troca as do arquivo, para teste).
static func score(s: UniverseSession, e: Dictionary, rules: Dictionary = {}) -> float:
	var c := rules if not rules.is_empty() else Headlines.rules(s)
	var base := base_weight(e, c)
	var kind := kind_of(e)
	if base <= 0.0:
		return 0.0
	var bonus: Dictionary = c.get("bonus", {})
	var imp := false
	var canon := false
	var mine := false
	for iid in people_of(s, e):
		var rec: Dictionary = s.instances()[iid]
		imp = imp or bool(rec.get("importante", false))
		canon = canon or s.instance_origin(iid) == "autoral"
		mine = mine or iid == s.player_iid() or iid == str(s.state.data.get("ultimo_encarnado", ""))
	var sc := base
	if imp:
		sc += float(bonus.get("importante", 0))
	if canon:
		sc += float(bonus.get("canone", 0))
	if mine:
		sc += float(bonus.get("meu_personagem", 0))
	for gid in c.get("destaque", []):
		if kind in c.get("grupos", {}).get(str(gid), {}).get("tipos", []):
			sc += float(bonus.get("destaque", 0))
			break
	if e.has("causa"):
		sc += float(bonus.get("minha_intervencao", 0))
	if s.day() - int(e.get("dia", 0)) <= int(bonus.get("recente_dias", 3)):
		sc += float(bonus.get("recente", 0))
	return sc


## As manchetes desde `from_clock` (padrão: a última leitura). 3 a 5 por padrão (regra em dados):
## as que passam do corte; se forem menos que o mínimo, completa com as seguintes.
## [{texto, dia, tipo, regiao, lugar, envolvidos, sugestao, sugestao_nome, pontos, indice}]
static func since(s: UniverseSession, from_clock: float = -2.0, rules: Dictionary = {}) -> Array:
	var c := rules if not rules.is_empty() else Headlines.rules(s)
	var from := read_mark(s) if from_clock < -1.5 else from_clock
	var cron: Array = s.state.data.get("cronologia", [])
	var cand := []
	var seen := {}
	for i in range(cron.size() - 1, -1, -1):
		var e: Dictionary = cron[i]
		if float(e.get("relogio", 0.0)) <= from:
			break
		var txt := text_of(e)
		if txt.is_empty() or seen.has(txt):
			continue
		seen[txt] = true
		var sc := score(s, e, c)
		if sc <= 0.0:
			continue
		cand.append({"e": e, "pontos": sc, "indice": i, "base": base_weight(e, c)})
	cand.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.pontos) > float(b.pontos) if float(a.pontos) != float(b.pontos) else int(a.indice) > int(b.indice))
	var mx := int(c.get("max", 5))
	var mn := int(c.get("min", 3))
	var cut := float(c.get("corte", 4))
	var out := []
	for x in cand:
		if out.size() >= mx:
			break
		if float(x.pontos) < cut and (out.size() >= mn or float(x.base) < float(c.get("piso", 0))):
			break                        # abaixo do corte só completa o mínimo, e rotina (abaixo do piso) nunca entra
		out.append(_headline(s, x.e, float(x.pontos), int(x.indice)))
	return out


static func count_since(s: UniverseSession) -> int:
	var from := read_mark(s)
	var n := 0
	var cron: Array = s.state.data.get("cronologia", [])
	for i in range(cron.size() - 1, -1, -1):
		if float(cron[i].get("relogio", 0.0)) <= from:
			break
		n += 1
	return n


static func _headline(s: UniverseSession, e: Dictionary, pts: float, idx: int) -> Dictionary:
	var people := people_of(s, e)
	var rid := str(e.get("regiao", ""))
	if rid.is_empty() or s.region(rid).is_empty():
		rid = ""
		for iid in people:
			if _alive(s, iid):
				rid = Ambitions.where_rid(s, iid)
				if not rid.is_empty():
					break
	if rid.is_empty() and e.has("estado"):
		rid = region_in_state(s, str(e.estado))
	var who := suggest(s, people, rid)
	return {"texto": text_of(e), "dia": int(e.get("dia", 0)), "tipo": kind_of(e), "regiao": rid,
		"lugar": str(s.region(rid).get("nome", "")) if not rid.is_empty() else "", "envolvidos": people,
		"sugestao": who, "sugestao_nome": str(s.instances().get(who, {}).get("def", {}).get("nome", "")), "pontos": pts, "indice": idx}


## Quem encarnar: um envolvido vivo (primeiro os do seu cânone e os importantes); se ninguém
## envolvido está vivo ou a notícia não tem gente (Estados, população), alguém que mora no lugar.
static func suggest(s: UniverseSession, people: Array, rid: String, skip: String = "") -> String:
	var best := ""
	var bs := -1.0
	for iid in people:
		if not _alive(s, iid) or iid == skip or not s.social().can_fight(iid):
			continue                     # mortos e crianças não são sugeridos (não dá para encarnar)
		var rec: Dictionary = s.instances()[iid]
		var sc := 1.0 + (2.0 if s.instance_origin(iid) == "autoral" else 0.0) + (1.0 if bool(rec.get("importante", false)) else 0.0)
		if sc > bs:
			bs = sc
			best = iid
	if not best.is_empty() or rid.is_empty():
		return best
	for iid in s.instances_in(rid):
		if not _alive(s, str(iid)) or str(iid) == skip:
			continue
		var rec2: Dictionary = s.instances()[iid]
		if "crianca" in rec2.get("def", {}).get("tags", []):
			continue
		var sc2 := (2.0 if bool(rec2.get("importante", false)) else 0.0) + (1.0 if s.instance_origin(str(iid)) == "autoral" else 0.0)
		if sc2 > bs:
			bs = sc2
			best = str(iid)
	return best


## Uma região do universo dentro de um Estado ("" se não houver).
static func region_in_state(s: UniverseSession, pid: String) -> String:
	if s.civs == null or pid.is_empty():
		return ""
	for r in s.regions():
		var pl := s.region_planet(str(r.id))
		if pl.has("dir") and s.civs.id_at(PlanetMath.of(pl.dir)) == pid:
			return str(r.id)
	return ""
