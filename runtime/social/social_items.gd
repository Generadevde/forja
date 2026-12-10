class_name SocialItems
extends RefCounted
## Artefatos e objetos de poder na vida social (Parte 3, item J): quem acha, quem disputa, como o
## portador muda e quem vem de longe por causa deles. Segue cada item notável (artefato ou item
## com poder) pelo registro do universo: troca de mãos vira crônica e rumor; quem cobiça (ambição,
## objetivo de achar artefatos, ouviu falar) desafia quem tem; o rumor chega a outras regiões e
## traz interessados; carregar poder muda a pessoa (ambição, orgulho, medo, senso de dever — e o
## amaldiçoado puxa para o lado sombrio), pela personalidade dela e pela origem do poder.

const ACHAR_POR_DIA := 0.03
const DISPUTA_POR_DIA := 0.025
const LONGE_POR_DIA := 0.008
const MUDANCA_POR_DIA := 0.0045
const LIMIARES := [0.2, 0.5]

var sw: SocialWeb


func _init(p_sw: SocialWeb) -> void:
	sw = p_sw
	if not sw.d.has("itens"):
		sw.d.itens = {}


func step(n: int) -> void:
	_track()
	_pick_up(n)
	_drift(n)
	_covet(n)
	_far(n)


func item_name(uid: String) -> String:
	return str(sw.s.items().get(uid, {}).get("def", {}).get("nome", "?"))


static func cursed(it: Dictionary) -> bool:
	var idf: Dictionary = it.get("def", {})
	return "amaldicoado" in idf.get("categorias", []) or "amaldicoado" in idf.get("tags", [])


func _where(uid: String) -> String:
	var it: Dictionary = sw.s.items().get(uid, {})
	var h := str(it.get("portador_inst", ""))
	if not h.is_empty():
		return str(sw._region_of.get(h, ""))
	return str(it.get("regiao", ""))


func _with_cause(uid: String) -> void:
	sw._cause = str(sw.d.itens.get(uid, {}).get("mao", ""))


## Mudou de mãos por fora (simulação distante, mundo de corpo inteiro): crônica e rumor.
func _track() -> void:
	for uid in sw.s.items():
		var it: Dictionary = sw.s.items()[uid]
		if not SocialWeb.notable_item(it):
			continue
		var cur := str(it.get("portador_inst", ""))
		if not sw.d.itens.has(uid):
			sw.d.itens[uid] = {"portador": cur, "desde": sw._dia}
			continue
		var r: Dictionary = sw.d.itens[uid]
		var prev := str(r.get("portador", ""))
		if cur == prev:
			continue
		r.portador = cur
		r.desde = sw._dia
		if not cur.is_empty() and prev.is_empty() and sw._alive_set.has(cur):
			found(cur, str(uid))


func found(who: String, uid: String) -> void:
	var rid := _where(uid)
	_with_cause(uid)
	sw.chron("artefato", sw.line("achado", {"a": sw.nome(who), "item": item_name(uid), "lugar": sw.place_name(rid)}, who + uid), [who], rid, {"item": uid})
	sw.deed(who, "achou", {"b": item_name(uid)})
	sw.rumor("artefato", "%s achou %s em %s" % [sw.nome(who), item_name(uid), sw.place_name(rid)], [who], rid, uid)
	sw._cause = ""
	sw._str.erase(who)


func _give(to: String, uid: String) -> void:
	var it: Dictionary = sw.s.items().get(uid, {})
	var from := str(it.get("portador_inst", ""))
	if not from.is_empty():
		sw._take_item(to, from, uid)
	else:
		it.portador_inst = to
		it.regiao = str(sw._region_of.get(to, ""))
		it.erase("dentro")
		SocialWeb.carry_state(it)
		if not sw._held.has(to):
			sw._held[to] = []
		(sw._held[to] as Array).append(uid)
	sw.d.itens[uid] = {"portador": to, "desde": sw._dia, "mao": str(sw.d.itens.get(uid, {}).get("mao", ""))}
	sw._str.erase(to)
	sw._str.erase(from)


## Quem cobiça: ambição, objetivo de achar artefatos, ter ouvido falar; gostar de quem tem freia.
func covet(who: String, uid: String) -> float:
	var t := sw.traits(who)
	var score := float(t.amb) * 0.9
	for g in sw.s.instances().get(who, {}).get("def", {}).get("vida", {}).get("objetivos", []):
		if str(g.get("tipo", "")) == "encontrar_artefato":
			score += 0.45
	for r in sw.d.rumores:
		if str(r.get("item", "")) == uid and (r.conhecem as Dictionary).has(who):
			score += 0.25
			break
	var h := str(sw.s.items().get(uid, {}).get("portador_inst", ""))
	if not h.is_empty():
		score -= sw.value(who, h, "afeto") / 100.0
		if h in sw.relatives(who):
			score -= 0.5
	score -= float(t.dev) * 0.25 + float(t.medo) * 0.4
	return score


## Achar o que está largado no lugar (quem é curioso ou quer, acha antes).
func _pick_up(n: int) -> void:
	for uid in sw.d.itens:
		var it: Dictionary = sw.s.items().get(uid, {})
		if it.is_empty() or not str(it.get("portador_inst", "")).is_empty():
			continue
		var rid := str(it.get("regiao", ""))
		if rid.is_empty() or sw._live.has(rid):
			continue
		var best := ""
		var bw := 0.0
		for p in sw._by_region.get(rid, []):
			var k := str(p)
			if not bool(sw._phys.get(k, false)) or sw.age(k) < 12.0:
				continue
			var cur := float(sw.s.instances()[k].get("def", {}).get("vida", {}).get("personalidade", {}).get("curiosidade", 0.4))
			var w := (0.4 + cur + maxf(0.0, covet(k, str(uid)))) * sw.rng.randf()
			if w > bw:
				bw = w
				best = k
		if best.is_empty():
			continue
		if sw.rng.randf() < 1.0 - pow(1.0 - ACHAR_POR_DIA * (0.5 + bw), float(n)):
			_give(best, str(uid))
			found(best, str(uid))


## Carregar poder muda a pessoa, pelo jeito dela e pela origem do poder. Cada item conta a sua
## parte (marcos 0,2 e 0,5 por pessoa e por item — a crônica diz qual item mudou quem); o jeito da
## pessoa (`tracos`) soma tudo. Quem ganhou poder no corpo muda pelo poder.
func _drift(n: int) -> void:
	var f := sqrt(sw.factor())
	for iid in sw._alive:
		var k := str(iid)
		var sources := []                # [id da fonte, texto, amaldiçoado, uid]
		for uid in sw._held.get(k, []):
			var it: Dictionary = sw.s.items().get(uid, {})
			if SocialWeb.notable_item(it):
				sources.append(["item:" + str(uid), "pegou %s" % item_name(str(uid)), cursed(it), str(uid)])
		if sw.d.get("surgidos", {}).has(k):
			sources.append(["poder", "ganhou poder", false, ""])
		if sources.is_empty():
			continue
		var t := sw.traits(k)
		var caut := float(sw.s.instances()[k].get("def", {}).get("personalidade", {}).get("cautela", 0.5))
		if not sw.d.tracos.has(k):
			sw.d.tracos[k] = {}
		var tr: Dictionary = sw.d.tracos[k]
		if not tr.has("_fontes"):
			tr._fontes = {}
		for src in sources:
			var dims := {}
			if bool(src[2]):
				dims = {"sombra": 1.0, "ambicao": 0.5}
			elif float(t.dev) >= 0.4:
				dims = {"dever": 1.0}
			elif float(t.amb) >= 0.5:
				dims = {"ambicao": 0.8, "orgulho": 0.6}
			elif caut >= 0.65:
				dims = {"medo": 1.0}
			else:
				dims = {"orgulho": 0.8}
			var acc: Dictionary = tr._fontes.get(str(src[0]), {})
			for dim in dims:
				var inc := MUDANCA_POR_DIA * float(n) * f * float(dims[dim])
				tr[dim] = minf(1.0, float(tr.get(dim, 0.0)) + inc)
				var old := float(acc.get(dim, 0.0))
				var nv := minf(1.0, old + inc)
				acc[dim] = nv
				for lim in LIMIARES:
					if old < float(lim) and nv >= float(lim):
						if str(src[0]) == "poder" and float(lim) < float(LIMIARES[LIMIARES.size() - 1]):
							continue             # o ganho de poder já tem a sua linha; só a mudança completa vira outra
						if not str(src[3]).is_empty():
							_with_cause(str(src[3]))
						sw.chron("mudanca", sw.line("mudanca_" + str(dim), {"a": sw.nome(k), "fonte": str(src[1])}, k + str(dim) + str(lim) + str(src[0])), [k],
							str(sw._region_of.get(k, "")), {"traco": dim, "nivel": lim, "item": str(src[3])})
						sw.deed(k, "mudou_" + str(dim), {"b": str(src[1])})
						sw._cause = ""
			tr._fontes[str(src[0])] = acc


## Quem cobiça e está no mesmo lugar desafia quem tem.
func _covet(n: int) -> void:
	var f := sw.factor()
	for uid in sw.d.itens.keys():
		var it: Dictionary = sw.s.items().get(uid, {})
		var h := str(it.get("portador_inst", ""))
		if it.is_empty() or h.is_empty() or not bool(sw._phys.get(h, false)) or not sw._alive_set.has(h):
			continue
		if sw._dia - int(sw.d.ultimos.get("disputa_item|" + str(uid), -999)) < 150:
			continue                     # um artefato não muda de dono todo mês: quem o ganhou respira
		var rid := str(sw._region_of.get(h, ""))
		for p in sw._by_region.get(rid, []):
			var c := str(p)
			if c == h or not bool(sw._phys.get(c, false)) or not sw.adult(c) or not sw.can_fight(h):
				continue
			# Ninguém do lugar bate num velho por um artefato (só quem já escolheu o lado sombrio): ele o guarda até morrer, e aí vem a herança.
			if sw.age(h) >= 70.0 and not sw.plans.is_villain(c):
				continue
			if sw._dia - int(sw.d.ultimos.get("disputou|" + c, -999)) < 240:
				continue
			var sc := covet(c, str(uid))
			if sc < 0.6:
				continue
			if sw.rng.randf() < 1.0 - pow(1.0 - clampf(DISPUTA_POR_DIA * f * sc, 0.0, 0.5), float(n)):
				dispute(c, h, str(uid))
				break


## Ninguém bate num velho por um artefato (só quem já escolheu o lado sombrio): ele o guarda até
## morrer, e aí vem a herança. Quem pergunta antes de abrir uma situação ou tentar a disputa usa isto.
func can_dispute(c: String, h: String) -> bool:
	return sw.age(h) < 70.0 or sw.plans.is_villain(c)


## Devolve se o desafiante TOMOU o item. Falso também quando a disputa nem acontece (can_dispute).
func dispute(c: String, h: String, uid: String) -> bool:
	if not can_dispute(c, h):
		return false
	sw.d.ultimos["disputa_item|" + uid] = sw._dia
	sw.d.ultimos["disputou|" + c] = sw._dia
	var rid := str(sw._region_of.get(h, ""))
	var a := sw.strength(c) * sw.rng.randf_range(0.7, 1.3)
	var b := sw.strength(h) * sw.rng.randf_range(0.7, 1.3)
	var won := a > b
	var nm := item_name(uid)
	var resultado := ("tomou %s" % nm) if won else ("%s não largou %s" % [sw.nome(h), nm])
	_with_cause(uid)
	sw.chron("disputa_item", sw.line("disputa_item", {"a": sw.nome(c), "b": sw.nome(h), "item": nm, "lugar": sw.place_name(rid), "resultado": resultado}, c + h + uid + str(sw._dia)),
		[c, h], rid, {"item": uid, "venceu": c if won else h})
	sw._cause = ""
	if won:
		_give(c, uid)
		sw.change(h, c, {"ressentimento": 30.0, "confianca": -20.0})
		sw.remember(h, c, "tomou", uid)
		sw.deed(c, "venceu", {"b": sw.nome(h)})
		sw.deed(h, "perdeu_duelo", {"b": sw.nome(c)})
		sw.rumor("artefato", "%s tomou %s de %s" % [sw.nome(c), nm, sw.nome(h)], [c, h], rid, uid)
		sw._check_rivalry(h, c, " por causa de %s" % nm)
	else:
		sw.change(c, h, {"ressentimento": 18.0, "admiracao": 6.0})
		sw.change(h, c, {"ressentimento": 15.0, "confianca": -15.0})
		sw.remember(c, h, "duelo_perdeu", uid)
		sw.deed(h, "venceu", {"b": sw.nome(c)})
		sw.deed(c, "perdeu_duelo", {"b": sw.nome(h)})
		sw._check_rivalry(c, h, " por causa de %s" % nm)
	return won


## O rumor de um artefato chega longe e traz gente: quem cobiça parte atrás dele.
func _far(n: int) -> void:
	var f := sw.factor()
	for r in sw.d.rumores:
		var uid := str(r.get("item", ""))
		if uid.is_empty() or not sw.s.items().has(uid) or sw._dia - int(r.dia) > 240:
			continue
		var there := _where(uid)
		if there.is_empty():
			continue
		for who in r.conhecem:
			var k := str(who)
			if not sw._alive_set.has(k) or not bool(sw._phys.get(k, false)) or sw.d.perseguicoes.has(k) or not sw.adult(k):
				continue
			var from := str(sw._region_of.get(k, ""))
			if from == there or from.is_empty():
				continue
			if sw._dia - int(sw.d.ultimos.get("longe|" + k + "|" + uid, -999)) < 60:
				continue
			if sw._dia - int(sw.d.ultimos.get("longe_reg|" + from + "|" + uid, -999)) < 25:
				continue
			var sc := covet(k, uid)
			if sc < 0.65:
				continue
			if sw.rng.randf() < 1.0 - pow(1.0 - clampf(LONGE_POR_DIA * f * sc, 0.0, 0.6), float(maxi(1, n))):
				sw.d.ultimos["longe|" + k + "|" + uid] = sw._dia
				sw.d.ultimos["longe_reg|" + from + "|" + uid] = sw._dia
				var holder := str(sw.s.items()[uid].get("portador_inst", ""))
				var days := sw._travel_days(from, there)
				sw.d.perseguicoes[k] = {"alvo": holder, "item": uid, "para": there, "de": from, "chega": sw._dia + days, "tipo": "item", "motivo": ""}
				_with_cause(uid)
				sw.chron("perseguicao", sw.line("perseguicao_item", {"a": sw.nome(k), "item": item_name(uid), "de": sw.place_name(from), "lugar": sw.place_name(there)}, k + uid),
					[k], from, {"item": uid, "de_longe": true})
				sw._cause = ""
				sw.deed(k, "partiu_atras", {"b": item_name(uid)})


## Chegou de longe atrás do item: pega se está largado, desafia quem tem.
func arrived(k: String, p: Dictionary) -> void:
	var uid := str(p.get("item", ""))
	var it: Dictionary = sw.s.items().get(uid, {})
	if it.is_empty():
		return
	var rid := str(sw._region_of.get(k, ""))
	_with_cause(uid)
	sw.chron("perseguicao", sw.line("chegada_item", {"a": sw.nome(k), "item": item_name(uid), "de": sw.place_name(str(p.get("de", ""))), "lugar": sw.place_name(rid)}, k + uid + "c"),
		[k], rid, {"item": uid, "de_longe": true, "chegou": true})
	sw._cause = ""
	var h := str(it.get("portador_inst", ""))
	if h.is_empty() and str(it.get("regiao", "")) == rid:
		_give(k, uid)
		found(k, uid)
	elif not h.is_empty() and str(sw._region_of.get(h, "")) == rid and bool(sw._phys.get(h, false)) and sw.can_fight(h):
		dispute(k, h, uid)
