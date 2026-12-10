class_name SocialGroups
extends RefCounted
## Grupos com agenda (Etapa 6, GR-01 a GR-04): ordem de heróis, culto, gangue, guilda, família
## nobre, escola de luta — com líder, membros, objetivo, rivais, território e segredos. Surgem da
## vida das pessoas (heróis que se confiam, um vilão com capangas, um mestre com alunos, uma
## família com herança…), ou você põe um da biblioteca (definição do tipo "grupo") ou funda um
## pela conversa. A cada semana recrutam, expulsam, racham, conspiram e brigam entre si e com o
## Estado do lugar. Pertencer muda o que os membros sentem e querem; segredo que vaza vira fio.
##
## Dados em `social.grupos` {id: {id, tipo, rotulo, nome, lider, membros {iid: {desde, cargo}},
## objetivo, objetivo_texto, rivais [id], territorio, segredos [{id, texto, vazou, dia, por}],
## fundado, ativo, origem, def_id, guerra {id: dia}, fora_da_lei, historico [{dia, texto}]}}.

const DATA_PATH := "res://content/procgen/grupos.json"
const HIST_MAX := 30
static var _cfg_cache: Dictionary = {}

var sw: SocialWeb
var d: Dictionary


func _init(p_sw: SocialWeb) -> void:
	sw = p_sw
	if not sw.d.has("grupos"):
		sw.d.grupos = {}
	d = sw.d.grupos


static func cfg() -> Dictionary:
	if _cfg_cache.is_empty():
		var f := FileAccess.open(DATA_PATH, FileAccess.READ)
		if f != null:
			var p: Variant = JSON.parse_string(f.get_as_text())
			if typeof(p) == TYPE_DICTIONARY:
				_cfg_cache = p
	return _cfg_cache


static func types() -> Dictionary:
	return cfg().get("tipos", {})


func _line(kind: String, vars: Dictionary, key: String) -> String:
	var arr: Array = cfg().get("frases", {}).get(kind, [kind])
	return sw._fill(str(arr[absi(hash(sw.seed_str + kind + key)) % arr.size()]), vars)


func _chron(kind: String, text: String, who: Array, rid: String, extra: Dictionary = {}) -> void:
	var e := extra.duplicate()
	e.peso = int(cfg().get("pesos", {}).get(kind, 6))
	sw.chron(kind, text, who, rid, e)


func _hist(g: Dictionary, text: String) -> void:
	(g.historico as Array).append({"dia": sw._dia, "texto": text})
	while (g.historico as Array).size() > HIST_MAX:
		(g.historico as Array).pop_front()


# ================================================================== consultas

func active() -> Array:
	var out := []
	for gid in d:
		if bool(d[gid].get("ativo", true)):
			out.append(d[gid])
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
	return out


func get_group(gid: String) -> Dictionary:
	return d.get(gid, {})


## O grupo (ativo) de alguém, ou {}. Uma pessoa pertence a um grupo por vez.
func of(iid: String) -> Dictionary:
	for gid in d:
		var g: Dictionary = d[gid]
		if bool(g.get("ativo", true)) and (g.membros as Dictionary).has(iid):
			return g
	return {}


func members(g: Dictionary) -> Array:
	var out: Array = (g.get("membros", {}) as Dictionary).keys().filter(func(x: Variant) -> bool: return sw.s.instances().has(str(x)) and str(sw.s.instances()[x].get("estado", "ativo")) != "morto")
	out.sort()
	return out


func in_region(rid: String) -> Array:
	return active().filter(func(g: Dictionary) -> bool: return str(g.territorio) == rid)


func are_rivals(a: String, b: String) -> bool:
	return b in d.get(a, {}).get("rivais", []) or a in d.get(b, {}).get("rivais", [])


func at_war(a: String, b: String) -> bool:
	return (d.get(a, {}).get("guerra", {}) as Dictionary).has(b)


func leader_title(g: Dictionary) -> String:
	var cargos: Array = types().get(str(g.tipo), {}).get("cargos", ["líder", "membro"])
	return "%s de %s" % [str(cargos[0]), str(g.nome)] if str(g.tipo) != "familia_nobre" else "%s %s" % [str(cargos[0]), str(g.nome)]


## Serve para este tipo de grupo? (o que o tipo "aceita")
func fits(iid: String, tipo: String, leader: String = "") -> bool:
	if not sw.s.instances().has(iid) or not sw.can_fight(iid):
		return false
	var t := sw.traits(iid)
	var df: Dictionary = sw.s.instances()[iid].get("def", {})
	match str(types().get(tipo, {}).get("aceita", "")):
		"heroi":
			return sw.plans.is_hero(iid) or float(t.dev) >= 0.4
		"ressentido":
			var mx := 0.0
			for b in sw.d.sent.get(iid, {}):
				mx = maxf(mx, sw.value(iid, str(b), "ressentimento"))
			return mx >= 40.0 or sw.plans.is_villain(iid) or float(sw.d.tracos.get(iid, {}).get("sombra", 0.0)) >= 0.3
		"ambicioso":
			return float(t.amb) >= 0.5 and not sw.plans.is_hero(iid)
		"sociavel":
			return float(t.soc) >= 0.7
		"parente":
			return leader.is_empty() or iid == leader or sw.blood(iid, leader) or str(sw.fam(iid).get("conjuge", "")) == leader or leader in sw.relatives(iid)
		"disciplinado":
			return float(df.get("vida", {}).get("personalidade", {}).get("disciplina", 0.4)) >= 0.5 or bool(t.forte)
	return true


# ================================================================== fundar, entrar, sair

func _new_name(tipo: String, leader: String, rid: String) -> String:
	var td: Dictionary = types().get(tipo, {})
	var names: Array = td.get("nomes", ["Grupo de {lugar}"])
	var sur := SocialFamily._surname(sw.nome(leader))
	if sur.is_empty():
		sur = sw.nome(leader).split(" ")[0].split(",")[0]
	var taken := {}
	for g in d.values():
		taken[str(g.nome)] = true
	var start := absi(hash(sw.seed_str + tipo + leader + rid))
	for i in names.size():
		var nm := sw._fill(str(names[(start + i) % names.size()]), {"lugar": sw.place_name(rid), "sobrenome": sur})
		if not taken.has(nm):
			return nm
	return "%s (%d)" % [sw._fill(str(names[start % names.size()]), {"lugar": sw.place_name(rid), "sobrenome": sur}), d.size() + 1]


## Funda um grupo. opts: nome, objetivo, objetivo_texto, segredos [texto], def_id, origem
## ("surgiu" | "biblioteca" | "voce"), membros [iid] (entram junto), quieto. Devolve o grupo ou {}.
func found(tipo: String, leader: String, rid: String, opts: Dictionary = {}) -> Dictionary:
	if not types().has(tipo) or not sw.s.instances().has(leader) or not sw.can_fight(leader) or not of(leader).is_empty():
		return {}
	var td: Dictionary = types()[tipo]
	sw.d.grupos_n = int(sw.d.get("grupos_n", 0)) + 1
	var gid := "grp_%d" % int(sw.d.grupos_n)
	var nome := str(opts.get("nome", "")).strip_edges()
	if nome.is_empty():
		nome = _new_name(tipo, leader, rid)
	var obj := str(opts.get("objetivo", td.get("objetivo", "proteger")))
	var secrets := []
	var stexts: Array = opts.get("segredos", [])
	if stexts.is_empty():
		var pool: Array = td.get("segredos", [])
		if not pool.is_empty():
			stexts = [str(pool[absi(hash(sw.seed_str + gid)) % pool.size()])]
	for i in stexts.size():
		secrets.append({"id": "%s_s%d" % [gid, i], "texto": str(stexts[i]), "vazou": false, "dia": sw._dia, "por": ""})
	var g := {"id": gid, "tipo": tipo, "rotulo": str(td.get("rotulo", tipo)), "nome": nome, "lider": leader, "membros": {},
		"objetivo": obj, "objetivo_texto": str(opts.get("objetivo_texto", sw._fill(str(cfg().get("objetivos", {}).get(obj, obj)), {"lugar": sw.place_name(rid)}))),
		"rivais": [], "territorio": rid, "segredos": secrets, "fundado": sw._dia, "ativo": true, "origem": str(opts.get("origem", "surgiu")),
		"def_id": str(opts.get("def_id", "")), "guerra": {}, "fora_da_lei": false, "historico": []}
	g.membros[leader] = {"desde": sw._dia, "cargo": 0}
	d[gid] = g
	sw.add_title(leader, leader_title(g))
	# Quem entra na fundação: gente do lugar, com idade, sem outro grupo — até o máximo de membros.
	var with: Array = (opts.get("membros", []) as Array).filter(func(x: Variant) -> bool:
		return str(x) != leader and of(str(x)).is_empty() and sw.s.instances().has(str(x)) and sw.can_fight(str(x)) and _lives_in(str(x), rid))
	if with.size() > int(cfg().get("max_membros", 8)) - 1:
		with.resize(int(cfg().get("max_membros", 8)) - 1)
	for m in with:
		g.membros[str(m)] = {"desde": sw._dia, "cargo": 1}
		_bond(g, str(m))
	# Rivais naturais: os grupos do lugar de tipo oposto.
	for o in in_region(rid):
		if str(o.id) != gid and (str(o.tipo) in td.get("rivais_de", []) or tipo in types().get(str(o.tipo), {}).get("rivais_de", [])):
			_rival(g, o)
	_hist(g, "fundado por %s" % sw.nome(leader))
	if not bool(opts.get("quieto", false)):
		var com := (" com " + ", ".join(with.map(func(x: Variant) -> String: return sw.nome(str(x))))) if not with.is_empty() else ""
		_chron("grupo", _line("fundou", {"a": sw.nome(leader), "g": nome, "lugar": sw.place_name(rid), "tipo": str(g.rotulo), "com": com}, gid), [leader] + with, rid, {"grupo": gid, "acao": "fundou"})
	sw.deed(leader, "fundou_grupo", {"b": nome})
	for m2 in with:
		sw.deed(str(m2), "entrou_grupo", {"b": nome})
	return g


## Funda um grupo a partir de uma definição da biblioteca (tipo "grupo").
func found_from_def(def_id: String, leader: String, rid: String) -> Dictionary:
	var df := sw.s.registry.get_def(def_id)
	if df.is_empty() or str(df.get("tipo", "")) != "grupo":
		return {}
	return found(str(df.get("tipo_grupo", "guilda")), leader, rid, {"nome": str(df.get("nome", "")), "objetivo": str(df.get("objetivo", types().get(str(df.get("tipo_grupo", "guilda")), {}).get("objetivo", ""))),
		"objetivo_texto": str(df.get("objetivo_texto", "")) if not str(df.get("objetivo_texto", "")).is_empty() else sw._fill(str(cfg().get("objetivos", {}).get(str(df.get("objetivo", "")), str(df.get("objetivo", "")))), {"lugar": sw.place_name(rid)}),
		"segredos": (df.get("segredos", []) as Array).duplicate(), "def_id": def_id, "origem": "biblioteca"})


func _rival(a: Dictionary, b: Dictionary) -> void:
	if not str(b.id) in a.rivais:
		(a.rivais as Array).append(str(b.id))
	if not str(a.id) in b.rivais:
		(b.rivais as Array).append(str(a.id))


## Quem entra passa a confiar nos do grupo (e a desconfiar dos rivais): pertencer muda o que se sente.
func _bond(g: Dictionary, iid: String) -> void:
	for m in members(g):
		if str(m) == iid:
			continue
		sw.change(iid, str(m), {"confianca": 10.0, "afeto": 6.0})
		sw.change(str(m), iid, {"confianca": 8.0, "afeto": 4.0})
	for rg in g.rivais:
		for x in members(get_group(str(rg))):
			sw.change(iid, str(x), {"ressentimento": 8.0, "confianca": -6.0})


func join(gid: String, iid: String, quiet: bool = false) -> bool:
	var g := get_group(gid)
	if g.is_empty() or not bool(g.get("ativo", true)) or not of(iid).is_empty() or not sw.s.instances().has(iid) or not sw.can_fight(iid):
		return false
	if members(g).size() >= int(cfg().get("max_membros", 8)):
		return false
	if not _lives_in(iid, str(g.territorio)):
		return false                     # grupo é do lugar: quem mora em outra cidade não entra
	g.membros[iid] = {"desde": sw._dia, "cargo": 1}
	_bond(g, iid)
	_hist(g, "%s entrou" % sw.nome(iid))
	if not quiet:
		_chron("grupo", _line("entrou", {"a": sw.nome(iid), "g": str(g.nome)}, gid + iid + str(sw._dia)), [iid, str(g.lider)], str(g.territorio), {"grupo": gid, "acao": "entrou"})
	sw.deed(iid, "entrou_grupo", {"b": str(g.nome)})
	return true


func _fem(iid: String) -> bool:
	return str(sw.s.instances().get(iid, {}).get("def", {}).get("identidade", {}).get("genero", "")) == "f"


## Sai do grupo. how: "saiu" | "expulso" | "traiu". Quem sai magoado ou traindo pode vazar um segredo.
func leave(gid: String, iid: String, how: String = "saiu", motivo: String = "") -> void:
	var g := get_group(gid)
	if g.is_empty() or not (g.membros as Dictionary).has(iid):
		return
	(g.membros as Dictionary).erase(iid)
	var was_leader := str(g.lider) == iid
	sw.remove_title(iid, leader_title(g))
	_hist(g, "%s %s" % [sw.nome(iid), {"saiu": "saiu", "expulso": "foi expulso", "traiu": "traiu o grupo"}.get(how, how)])
	if how == "expulso":
		_chron("grupo", _line("expulsou", {"a": sw.nome(iid), "g": str(g.nome), "l": sw.nome(str(g.lider)), "motivo": motivo}, gid + iid + "x"), [iid, str(g.lider)], str(g.territorio), {"grupo": gid, "acao": "expulsou"})
		sw.deed(iid, "expulso_grupo", {"b": str(g.nome), "o": "a" if _fem(iid) else "o"})
		sw.change(iid, str(g.lider), {"ressentimento": 25.0, "confianca": -20.0})
	elif how == "saiu":
		_chron("grupo", _line("saiu", {"a": sw.nome(iid), "g": str(g.nome), "motivo": motivo}, gid + iid + "s"), [iid, str(g.lider)], str(g.territorio), {"grupo": gid, "acao": "saiu"})
		sw.deed(iid, "saiu_grupo", {"b": str(g.nome)})
	else:
		sw.deed(iid, "traiu_grupo", {"b": str(g.nome)})
		for m in members(g):
			sw.change(str(m), iid, {"ressentimento": 35.0, "confianca": -40.0})
			sw.remember(str(m), iid, "traiu", "")
	if was_leader:
		_succeed(g, iid, "", "saiu")
	if members(g).is_empty():
		dissolve(g, " — ficou sem ninguém")


func dissolve(g: Dictionary, motivo: String = "") -> void:
	if not bool(g.get("ativo", true)):
		return
	g.ativo = false
	g.fim_dia = sw._dia
	for m in (g.membros as Dictionary).keys():
		sw.remove_title(str(m), leader_title(g))
	if sw.s.instances().has(str(g.lider)):
		sw.remove_title(str(g.lider), leader_title(g))
	for o in d.values():
		(o.rivais as Array).erase(str(g.id))
		(o.guerra as Dictionary).erase(str(g.id))
	_hist(g, "acabou" + motivo)
	_chron("grupo", _line("acabou", {"g": str(g.nome), "motivo": motivo}, str(g.id) + "fim"), [str(g.lider)] if sw.s.instances().has(str(g.lider)) else [], str(g.territorio), {"grupo": str(g.id), "acao": "acabou"})


## Mora (ou está, se é você de corpo inteiro) no lugar do grupo. Quem viaja ou foi evacuado continua contando como de casa.
func _lives_in(iid: String, rid: String) -> bool:
	var rec: Dictionary = sw.s.instances().get(iid, {})
	var r := str(rec.get("regiao", ""))
	return r.is_empty() or r == rid or rec.has("viagem") or sw.evacuated(iid)


## Quem foi morar em outro lugar deixa o grupo (sem mágoa); se era o líder, o comando passa adiante.
func _moved_away(g: Dictionary) -> void:
	for m in members(g):
		var k := str(m)
		if k == sw.s.player_iid() or _lives_in(k, str(g.territorio)):
			continue
		var was_leader := str(g.lider) == k
		(g.membros as Dictionary).erase(k)
		sw.remove_title(k, leader_title(g))
		_hist(g, "%s foi morar em outro lugar" % sw.nome(k))
		if members(g).is_empty():
			dissolve(g, " — todos foram embora")
			return
		if was_leader:
			_succeed(g, k, "", "mudanca")


## Novo líder: o herdeiro, se é do grupo; senão o membro mais admirado pelos outros.
func _succeed(g: Dictionary, old: String, heir: String, why: String) -> void:
	var ms := members(g)
	ms.erase(old)
	if ms.is_empty():
		sw.remove_title(old, leader_title(g))       # último membro: o título acaba com o grupo (não vai para herdeiro)
		return
	var pick := heir if heir in ms else ""
	if pick.is_empty():
		var best := -1.0
		for m in ms:
			var sc := 0.0
			for o in ms:
				if o != m:
					sc += sw.value(str(o), str(m), "admiracao") + sw.value(str(o), str(m), "confianca") * 0.5
			sc += sw.strength(str(m)) * 0.02
			if sc > best:
				best = sc
				pick = str(m)
	sw.remove_title(old, leader_title(g))
	g.lider = pick
	g.membros[pick].cargo = 0
	sw.add_title(pick, leader_title(g))
	_hist(g, "%s passou a liderar" % sw.nome(pick))
	_chron("sucessao", _line("sucessao" if why == "morte" else "sucessao_saida", {"v": sw.nome(old), "h": sw.nome(pick), "g": str(g.nome)}, str(g.id) + pick), [pick, old], str(g.territorio), {"grupo": str(g.id), "titulo": leader_title(g), "motivo": why})
	sw.deed(pick, "liderou_grupo", {"b": str(g.nome)})


## Morreu alguém: sai do grupo; se era o líder, a liderança passa adiante (FG-04).
func on_death(v: String, heir: String, _rid: String) -> void:
	var g := of(v)
	if g.is_empty():
		for gid in d:
			if (d[gid].membros as Dictionary).has(v) and bool(d[gid].get("ativo", true)):
				g = d[gid]
	if g.is_empty():
		return
	var was_leader := str(g.lider) == v
	(g.membros as Dictionary).erase(v)
	if was_leader:
		_succeed(g, v, heir, "morte")
	if members(g).is_empty():
		dissolve(g, " — com a morte de %s" % sw.nome(v))


# ================================================================== segredos (GR-03)

## Um segredo do grupo vaza: vira rumor e fio; quem é de fora passa a desconfiar; o Estado pode reagir.
func leak(g: Dictionary, by: String = "", to: String = "") -> Dictionary:
	for sc in g.segredos:
		if bool(sc.vazou):
			continue
		sc.vazou = true
		sc.dia = sw._dia
		sc.por = by
		var rid := str(g.territorio)
		var por := (" pela boca de %s" % sw.nome(by)) if not by.is_empty() else ""
		_chron("segredo_grupo", _line("vazou", {"g": str(g.nome), "segredo": str(sc.texto), "lugar": sw.place_name(rid), "por": por}, str(sc.id)),
			([by] if not by.is_empty() else []) + [str(g.lider)] + ([to] if not to.is_empty() else []), rid, {"grupo": str(g.id), "segredo": str(sc.id)})
		sw.rumor("segredo", "%s: %s" % [str(g.nome), str(sc.texto)], [str(g.lider)] + ([by] if not by.is_empty() else []), rid)
		for x in sw._by_region.get(rid, []):
			if not (g.membros as Dictionary).has(str(x)):
				for m in members(g).slice(0, 3):
					sw.change(str(x), str(m), {"confianca": -8.0})
		# Quem tem senso de dever não fica num grupo com esse segredo.
		for m2 in members(g):
			if str(m2) != str(g.lider) and float(sw.traits(str(m2)).dev) >= 0.6 and str(g.tipo) != "ordem_herois":
				leave(str(g.id), str(m2), "saiu", " depois que o segredo vazou")
				break
		_hist(g, "um segredo vazou")
		return sc
	return {}


func leaked(max_days: int = 120) -> Array:
	var out := []
	for g in d.values():
		for sc in g.segredos:
			if bool(sc.vazou) and sw._dia - int(sc.dia) <= max_days and bool(g.get("ativo", true)):
				out.append({"grupo": g, "segredo": sc})
	return out


# ================================================================== a semana do grupo (GR-02)

func step(n: int) -> void:
	# Limpa quem morreu sem passar por `kill` (apagado) e grupos vazios.
	for g in active():
		for m in (g.membros as Dictionary).keys():
			if not sw._alive_set.has(str(m)):
				(g.membros as Dictionary).erase(m)
		if members(g).is_empty():
			dissolve(g, " — ficou sem ninguém")
		elif not (g.membros as Dictionary).has(str(g.lider)):
			_succeed(g, str(g.lider), "", "sumiu")
	if not ((sw._dia % 7) < n or n >= 7):
		return
	var weeks := maxi(1, n / 7)
	_emerge(weeks)
	for g in active():
		_week(g, weeks)


func _p(per_week: float, weeks: int) -> bool:
	return sw.rng.randf() < 1.0 - pow(1.0 - clampf(per_week * sw.factor(), 0.0, 0.9), float(weeks))


## Surgimento: cada lugar olha a vida das pessoas e vê se há motivo para nascer um grupo.
func _emerge(weeks: int) -> void:
	var cap := int(cfg().get("max_por_regiao", 3))
	var me := sw.s.player_iid()
	for rid in sw._by_region:
		if in_region(str(rid)).size() >= cap or not _p(float(cfg().get("surgir_por_semana", 0.05)), weeks):
			continue
		var folk: Array = (sw._by_region[rid] as Array).filter(func(x: Variant) -> bool: return str(x) != me and sw.can_fight(str(x)) and of(str(x)).is_empty() and bool(sw._phys.get(str(x), false)))
		folk.sort()
		var done := false
		# Vilão com gente que o segue → gangue (ou culto, se há algo sombrio).
		for v in folk:
			var fs: Array = sw.talk.followers(str(v)).filter(func(f: String) -> bool: return of(f).is_empty())
			if not done and not fs.is_empty() and (sw.plans.is_villain(str(v)) or float(sw.traits(str(v)).amb) >= 0.7):
				var tipo := "culto" if float(sw.d.tracos.get(str(v), {}).get("sombra", 0.0)) >= 0.3 else "gangue"
				done = not found(tipo, str(v), str(rid), {"membros": fs}).is_empty()
		# Mestre com aprendizes → escola de luta.
		if not done:
			var by_master := {}
			for ap in sw.d.mestres:
				var m := str(sw.d.mestres[ap])
				if m in folk and str(ap) in folk:
					if not by_master.has(m):
						by_master[m] = []
					(by_master[m] as Array).append(str(ap))
			for m2 in by_master:
				if not done:
					done = not found("escola_luta", str(m2), str(rid), {"membros": by_master[m2]}).is_empty()
		# Heróis que se confiam → ordem.
		if not done:
			var heroes: Array = folk.filter(func(x: Variant) -> bool: return sw.plans.is_hero(str(x)))
			for h in heroes:
				var allies: Array = heroes.filter(func(o: Variant) -> bool: return str(o) != str(h) and sw.value(str(o), str(h), "confianca") >= 40.0)
				if not done and not allies.is_empty():
					done = not found("ordem_herois", str(h), str(rid), {"membros": allies.slice(0, 3)}).is_empty()
		# Família com filhos adultos e algo a guardar (um artefato, um título) → família nobre.
		if not done:
			for a in folk:
				var kids: Array = (sw.fam(str(a)).get("filhos", []) as Array).filter(func(k: Variant) -> bool: return str(k) in folk)
				var sp := str(sw.fam(str(a)).get("conjuge", ""))
				var has := not sw.titles(str(a)).is_empty()
				for uid in sw._held.get(str(a), []):
					if SocialWeb.notable_item(sw.s.items().get(uid, {})):
						has = true
				if not done and has and (not kids.is_empty() or sp in folk):
					done = not found("familia_nobre", str(a), str(rid), {"membros": kids + ([sp] if sp in folk else [])}).is_empty()
		# Gente sociável e ambiciosa que se confia → guilda.
		if not done:
			for a2 in folk:
				if float(sw.traits(str(a2)).soc) < 0.7 or float(sw.traits(str(a2)).amb) < 0.45:
					continue
				var partners: Array = folk.filter(func(o: Variant) -> bool: return str(o) != str(a2) and fits(str(o), "guilda") and sw.value(str(o), str(a2), "confianca") >= 45.0 and sw.value(str(o), str(a2), "afeto") >= 20.0)
				if not done and partners.size() >= 2:
					done = not found("guilda", str(a2), str(rid), {"membros": partners.slice(0, 3)}).is_empty()


func _week(g: Dictionary, weeks: int) -> void:
	_moved_away(g)
	if not bool(g.get("ativo", true)):
		return
	var gid := str(g.id)
	var rid := str(g.territorio)
	var lead := str(g.lider)
	var me := sw.s.player_iid()
	var ms := members(g)
	if ms.is_empty() or not bool(g.get("ativo", true)):
		return
	# Pertencer aproxima (GR-03): quem é do mesmo grupo convive; rivais se estranham.
	for m in ms:
		for o in ms:
			if m != o and sw.rng.randf() < 0.25:
				sw.change(str(m), str(o), {"afeto": 0.8, "confianca": 0.8})
	# Quem jurou contra um membro encontra o grupo no caminho: um companheiro promete proteção.
	for a in sw.d.juras:
		var tgt := str(sw.d.juras[a].get("alvo", ""))
		if tgt in ms and int(sw.d.protecoes.get(tgt, {}).get("ate", -1)) < sw._dia:
			for o2 in ms:
				if str(o2) != tgt and str(o2) != me and str(sw._region_of.get(str(o2), "")) == str(sw._region_of.get(tgt, "")) and sw.can_fight(str(o2)):
					sw.act(str(o2), {"tipo": "proteger", "alvo": tgt})
					break
	# Recrutar.
	if ms.size() < int(cfg().get("max_membros", 8)) and lead != me and _p(0.06, weeks):
		var cands: Array = (sw._by_region.get(rid, []) as Array).filter(func(x: Variant) -> bool:
			return str(x) != me and of(str(x)).is_empty() and fits(str(x), str(g.tipo), lead) and bool(sw._phys.get(str(x), false)) \
				and sw.value(str(x), lead, "ressentimento") < 30.0 and (sw.value(str(x), lead, "confianca") >= 38.0 or sw.value(str(x), lead, "medo") >= 55.0 or ms.any(func(m3: Variant) -> bool: return sw.value(str(x), str(m3), "afeto") >= 50.0)))
		cands.sort()
		if not cands.is_empty():
			join(gid, str(cands[sw.rng.randi() % cands.size()]))
			ms = members(g)
	# Expulsar: quem tem mágoa do líder, ou é amigo íntimo de um rival.
	for m4 in ms:
		var mm := str(m4)
		if mm == lead or mm == me or lead == me:
			continue
		if sw.value(lead, mm, "ressentimento") >= 50.0 or (sw.value(mm, lead, "ressentimento") >= 60.0 and float(sw.traits(mm).amb) < 0.65):
			if _p(0.3, weeks):
				leave(gid, mm, "expulso", " — a confiança acabou")
				if _p(0.35, 1):
					leak(g, mm)
				ms = members(g)
				break
	# Rachar: um membro ambicioso, com mágoa do líder e com quem o apoie, sai levando gente.
	if ms.size() >= 3 and lead != me:
		for m5 in ms:
			var r := str(m5)
			if r == lead or r == me or float(sw.traits(r).amb) < 0.6:
				continue
			if sw.value(r, lead, "ressentimento") < 30.0 and sw.value(r, lead, "confianca") >= 30.0:
				continue
			var sup: Array = ms.filter(func(o3: Variant) -> bool: return str(o3) != r and str(o3) != lead and str(o3) != me and sw.value(str(o3), r, "afeto") + sw.value(str(o3), r, "confianca") > sw.value(str(o3), lead, "afeto") + sw.value(str(o3), lead, "confianca"))
			if sup.is_empty() or not _p(0.25, weeks):
				continue
			split(g, r, sup)
			return
	# Rivais: conspirar e, se a mágoa cresce, guerra; a guerra são confrontos entre os membros.
	for rg in (g.rivais as Array).duplicate():
		var o4 := get_group(str(rg))
		if o4.is_empty() or not bool(o4.get("ativo", true)) or str(o4.territorio) != rid or gid > str(o4.id):
			continue
		if at_war(gid, str(o4.id)):
			_war_week(g, o4, weeks)
		elif sw._dia - int(sw.d.ultimos.get("paz_grupos|" + gid + "|" + str(o4.id), -99999)) >= 730 and _p(0.03, weeks):
			_chron("grupo", _line("conspira", {"g": str(g.nome), "g2": str(o4.nome)}, gid + str(o4.id) + str(sw._dia)), [lead, str(o4.lider)], rid, {"grupo": gid, "acao": "conspira", "contra": str(o4.id)})
			for a2 in ms:
				for b2 in members(o4):
					sw.change(str(a2), str(b2), {"ressentimento": 6.0})
			g.tramas = int(g.get("tramas", 0)) + 1
			if int(g.tramas) >= 2:
				g.guerra[str(o4.id)] = sw._dia
				o4.guerra[gid] = sw._dia
				_chron("guerra_grupos", _line("guerra", {"g": str(g.nome), "g2": str(o4.nome), "lugar": sw.place_name(rid)}, gid + str(o4.id) + "g"), [lead, str(o4.lider)], rid, {"grupos": [gid, str(o4.id)], "acao": "comecou"})
	# Com o Estado do lugar: gangue e culto tiram a segurança; passando do limite, viram fora da lei.
	if str(g.tipo) in ["gangue", "culto"] and _p(0.15, weeks):
		Multiscale.note_violence(sw.s, rid, 0.02 * float(ms.size()))
		g.pressao = int(g.get("pressao", 0)) + 1
		if int(g.pressao) >= 4 and not bool(g.fora_da_lei):
			g.fora_da_lei = true
			var st: Dictionary = Multiscale.state_of_region(sw.s, rid)
			var est := str(st.get("nome", sw.place_name(rid)))
			_chron("grupo", _line("estado", {"g": str(g.nome), "estado": est, "lugar": sw.place_name(rid)}, gid + "lei"), [lead], rid, {"grupo": gid, "acao": "fora_da_lei", "estado": str(st.get("id", ""))})
			sw.rumor("poder", "%s foi declarado fora da lei" % str(g.nome), [lead], rid)
	elif str(g.tipo) == "ordem_herois" and _p(0.1, weeks):
		Multiscale.note_violence(sw.s, rid, -0.01 * float(ms.size()))


func _war_week(g: Dictionary, o: Dictionary, weeks: int) -> void:
	var rid := str(g.territorio)
	var me := sw.s.player_iid()
	var a: Array = members(g).filter(func(x: Variant) -> bool: return str(x) != me and bool(sw._phys.get(str(x), false)) and str(sw._region_of.get(str(x), "")) == rid)
	var b: Array = members(o).filter(func(x: Variant) -> bool: return str(x) != me and bool(sw._phys.get(str(x), false)) and str(sw._region_of.get(str(x), "")) == rid)
	var since := sw._dia - int(g.guerra.get(str(o.id), sw._dia))
	if a.is_empty() or b.is_empty() or since > 200:
		(g.guerra as Dictionary).erase(str(o.id))
		(o.guerra as Dictionary).erase(str(g.id))
		g.tramas = 0
		o.tramas = 0
		sw.d.ultimos["paz_grupos|" + str(g.id) + "|" + str(o.id)] = sw._dia
		_chron("guerra_grupos", _line("guerra_fim", {"g": str(g.nome), "g2": str(o.nome), "motivo": "um dos lados ficou sem gente para lutar" if a.is_empty() or b.is_empty() else "os dois lados se cansaram"}, str(g.id) + str(o.id) + "fim"),
			[str(g.lider), str(o.lider)], rid, {"grupos": [str(g.id), str(o.id)], "acao": "acabou"})
		return
	if _p(0.12, weeks):
		var x := str(a[sw.rng.randi() % a.size()])
		var y := str(b[sw.rng.randi() % b.size()])
		var n0 := sw._buf.size()
		sw._confront(x, y, "duelo")
		for i in range(n0, sw._buf.size()):
			sw._buf[i].guerra_grupos = [str(g.id), str(o.id)]


## Racha (GR-02): `rebel` sai com quem o apoia e funda outro grupo do mesmo tipo; os dois viram rivais.
func split(g: Dictionary, rebel: String, supporters: Array) -> Dictionary:
	var gid := str(g.id)
	var rid := str(g.territorio)
	if not (g.membros as Dictionary).has(rebel) or rebel == str(g.lider):
		return {}
	# O lugar não comporta grupos sem fim: um racha a mais que o teto, e chega.
	if in_region(rid).size() > int(cfg().get("max_por_regiao", 3)):
		return {}
	var took: Array = supporters.filter(func(x: Variant) -> bool: return (g.membros as Dictionary).has(str(x)) and str(x) != str(g.lider) and str(x) != rebel)
	for x in [rebel] + took:
		(g.membros as Dictionary).erase(str(x))
	var ng := found(str(g.tipo), rebel, rid, {"membros": took, "quieto": true, "origem": "racha"})
	if ng.is_empty():
		for x2 in [rebel] + took:
			g.membros[str(x2)] = {"desde": sw._dia, "cargo": 1}
		return {}
	_rival(g, ng)
	ng.racha_de = gid
	_hist(g, "rachou: %s saiu e fundou %s" % [sw.nome(rebel), str(ng.nome)])
	_hist(ng, "nasceu de um racha em %s" % str(g.nome))
	_chron("racha", _line("rachou", {"g": str(g.nome), "a": sw.nome(rebel), "l": sw.nome(str(g.lider)), "g2": str(ng.nome), "n": ("%d membro(s)" % took.size()) if not took.is_empty() else "ninguém"}, gid + rebel),
		[rebel, str(g.lider)] + took, rid, {"grupo": gid, "novo": str(ng.id), "acao": "rachou"})
	sw.deed(rebel, "rachou_grupo", {"b": str(g.nome), "c": str(ng.nome)})
	sw.change(str(g.lider), rebel, {"ressentimento": 30.0, "confianca": -30.0})
	sw.change(rebel, str(g.lider), {"ressentimento": 15.0})
	sw._check_rivalry(str(g.lider), rebel, " pelo racha de %s" % str(g.nome))
	if members(g).is_empty():
		dissolve(g, " — todos foram embora no racha")
	return ng


# ================================================================== para a ficha, os fios e o painel

## Como aparece para quem olha: com `truth` (criador), os segredos que ainda não vazaram.
func describe(g: Dictionary, truth: bool = false) -> Dictionary:
	var ms := members(g)
	return {"id": str(g.id), "nome": str(g.nome), "tipo": str(g.rotulo), "lider": str(g.lider), "lider_nome": sw.nome(str(g.lider)),
		"membros": ms.map(func(m: Variant) -> String: return sw.nome(str(m))), "membros_ids": ms, "objetivo": str(g.objetivo_texto),
		"rivais": (g.rivais as Array).filter(func(r: Variant) -> bool: return bool(get_group(str(r)).get("ativo", false))).map(func(r: Variant) -> String: return str(get_group(str(r)).nome)),
		"guerra": (g.guerra as Dictionary).keys().map(func(r: Variant) -> String: return str(get_group(str(r)).get("nome", "?"))),
		"territorio": sw.place_name(str(g.territorio)), "fora_da_lei": bool(g.get("fora_da_lei", false)), "fundado": int(g.fundado), "origem": str(g.get("origem", "")),
		"segredos": (g.segredos as Array).filter(func(sc: Dictionary) -> bool: return truth or bool(sc.vazou)).map(func(sc: Dictionary) -> String: return str(sc.texto) + ("" if bool(sc.vazou) else " (ninguém de fora sabe)")),
		"historico": (g.historico as Array).duplicate(true)}
