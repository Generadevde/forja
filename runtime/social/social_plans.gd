class_name SocialPlans
extends RefCounted
## Planos de vilão e a reação dos heróis (Etapa 5, SH-06), e gente que vem de longe por causa de
## quem ficou poderoso (MI-04). Um vilão vivo (da sua biblioteca ou surgido) faz UM plano por vez,
## pelo que a vida dele pede: vingar-se de alguém (se jurou), achar um artefato (se há um ao
## alcance do que ele sabe), ou dominar a cidade onde mora. O plano anda em fases, com as ações que
## a simulação já tem (ameaça, recrutar, perseguir, disputar), vira um fio e aparece na crônica.
## Os heróis do lugar reagem: enfrentam o vilão; se vencem, o plano acaba.
##
## Dados em `social.planos` {vilão: {tipo, alvo, item, regiao, dia, fase, proximo, titulo, muda}} e
## `social.dominios` {região: vilão}.

const FASE_DIAS := [12, 25]           # dias entre uma fase e outra
const ESPERA := 365                   # dias entre um plano e o próximo do mesmo vilão
const REACAO_POR_DIA := 0.035
const ATRAI_POR_DIA := 0.012

var sw: SocialWeb
var d: Dictionary


func _init(p_sw: SocialWeb) -> void:
	sw = p_sw
	for k in ["planos", "dominios"]:
		if not sw.d.has(k):
			sw.d[k] = {}
	d = sw.d.planos


func is_villain(iid: String) -> bool:
	if sw.d.surgidos.has(iid):
		return str(sw.d.surgidos[iid].get("papel", "")) == "vilao"
	return "vilao" in sw.s.instances().get(iid, {}).get("def", {}).get("tags", [])


func is_hero(iid: String) -> bool:
	if sw.d.surgidos.has(iid):
		return str(sw.d.surgidos[iid].get("papel", "")) == "heroi"
	return "heroi" in sw.s.instances().get(iid, {}).get("def", {}).get("tags", [])


func plan_of(iid: String) -> Dictionary:
	return d.get(iid, {})


func active() -> Array:
	var out := []
	for v in d:
		var p: Dictionary = (d[v] as Dictionary).duplicate()
		p.vilao = str(v)
		out.append(p)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.vilao) < str(b.vilao))
	return out


func ruler_of(rid: String) -> String:
	var v := str(sw.d.dominios.get(rid, ""))
	return v if sw.s.instances().has(v) and str(sw.s.instances()[v].get("estado", "ativo")) != "morto" else ""


func _next(key: String) -> int:
	return sw._dia + FASE_DIAS[0] + absi(hash(sw.seed_str + key + str(sw._dia))) % (FASE_DIAS[1] - FASE_DIAS[0] + 1)


## Começa um plano para o vilão (o que a vida dele pede). Devolve o plano, ou {} se não há o quê.
func make(v: String) -> Dictionary:
	if not is_villain(v) or d.has(v) or not sw._alive_set.has(v) or not sw.can_fight(v) or v == sw.s.player_iid():
		return {}
	var rid := str(sw._region_of.get(v, ""))
	var p := {}
	var jura := str(sw.d.juras.get(v, {}).get("alvo", ""))
	if not jura.is_empty() and sw._alive_set.has(jura) and sw.can_fight(jura):
		p = {"tipo": "vinganca", "alvo": jura, "regiao": str(sw._region_of.get(jura, rid))}
	if p.is_empty():
		# Um artefato de que ele ouviu falar (ou que está na cidade) e não é dele.
		var want := ""
		for r in sw.rumors_known(v):
			var uid := str(r.get("item", ""))
			if not uid.is_empty() and sw.s.items().has(uid) and str(sw.s.items()[uid].get("portador_inst", "")) != v:
				want = uid
		if want.is_empty() and not rid.is_empty():
			for uid2 in sw.s.items():
				var it: Dictionary = sw.s.items()[uid2]
				var h := str(it.get("portador_inst", ""))
				if SocialWeb.notable_item(it) and h != v and (str(it.get("regiao", "")) == rid or (not h.is_empty() and str(sw._region_of.get(h, "")) == rid)):
					want = str(uid2)
					break
		if not want.is_empty():
			p = {"tipo": "artefato", "item": want, "regiao": sw.items._where(want)}
	if p.is_empty() and not rid.is_empty() and ruler_of(rid).is_empty() and (sw._by_region.get(rid, []) as Array).size() >= 4:
		p = {"tipo": "dominar", "regiao": rid}
	if p.is_empty():
		return {}
	p.dia = sw._dia
	p.fase = 0
	p.proximo = _next(v)
	var vars := {"a": sw.nome(v), "b": sw.nome(str(p.get("alvo", ""))) if p.has("alvo") else "", "item": sw.items.item_name(str(p.item)) if p.has("item") else "", "lugar": sw.place_name(str(p.regiao))}
	p.titulo = sw.line("plano_" + str(p.tipo), vars, v + str(p.tipo))
	p.muda = {"dominar": "Se ninguém o detiver, %s passa a mandar em %s pelo medo. Um herói pode enfrentá-lo." % [vars.a, vars.lugar],
		"artefato": "%s vai disputar %s com quem estiver com ele." % [vars.a, vars.item],
		"vinganca": "%s vai atrás de %s; alguém pode protegê-lo." % [vars.a, vars.b]}.get(str(p.tipo), "")
	d[v] = p
	sw.chron("plano", str(p.titulo), [v] + ([str(p.alvo)] if p.has("alvo") else []), str(sw._region_of.get(v, "")), {"plano": str(p.tipo), "item": str(p.get("item", ""))})
	return p


## O plano acaba sem dar certo (o vilão morreu, mudou de lado, foi derrubado…).
func drop(v: String, why: String = "", by: String = "") -> void:
	if not d.has(v):
		return
	var p: Dictionary = d[v]
	d.erase(v)
	sw.d.ultimos["plano|" + v] = sw._dia
	var rid := str(p.get("regiao", ""))
	if str(sw.d.dominios.get(rid, "")) == v:
		sw.d.dominios.erase(rid)
	if not by.is_empty():
		sw.chron("plano_frustrado", sw.line("plano_frustrado", {"a": sw.nome(v), "b": sw.nome(by), "lugar": sw.place_name(rid)}, v + by + str(sw._dia)), [by, v], rid, {"plano": str(p.tipo)})
		sw.deed(v, "frustrado", {"b": sw.nome(by)})
		sw.deed(by, "deteve", {"b": sw.nome(v)})
		sw.rumor("heroismo", "%s deteve %s" % [sw.nome(by), sw.nome(v)], [by, v], rid)
	elif why != "morreu" and sw._alive_set.has(v):
		sw.chron("plano", sw.line("plano_desistiu", {"a": sw.nome(v), "lugar": sw.place_name(rid)}, v + "desiste" + str(sw._dia)), [v], rid, {"plano": str(p.tipo), "fim": true})


func step(n: int) -> void:
	# Domínios cujo dono morreu ou foi embora acabam.
	for rid in sw.d.dominios.keys():
		var v0 := str(sw.d.dominios[rid])
		if not sw._alive_set.has(v0) or (str(sw._region_of.get(v0, "")) != str(rid) and not str(sw._region_of.get(v0, "")).is_empty()):
			sw.d.dominios.erase(rid)
	for v in d.keys():
		var k := str(v)
		if not sw._alive_set.has(k):
			drop(k, "morreu")
		elif not is_villain(k):
			drop(k, "mudou de lado")
	# Quem é vilão e não tem plano faz um.
	var vs := []
	for iid in sw._alive:
		if is_villain(str(iid)) and not d.has(iid) and bool(sw._phys.get(str(iid), false)) and sw._dia - int(sw.d.ultimos.get("plano|" + str(iid), -9999)) >= ESPERA:
			vs.append(str(iid))
	vs.sort()
	for v2 in vs:
		make(str(v2))
	for v3 in d.keys():
		_advance(str(v3))
	_heroes_react(n)
	_drawn(n)


func _advance(v: String) -> void:
	if not d.has(v):
		return
	var p: Dictionary = d[v]
	if sw._dia < int(p.proximo) or not bool(sw._phys.get(v, false)):
		return
	var rid := str(sw._region_of.get(v, ""))
	p.proximo = _next(v + str(p.fase))
	match str(p.tipo):
		"vinganca":
			var b := str(p.alvo)
			if not sw._alive_set.has(b) or str(sw.d.juras.get(v, {}).get("alvo", "")) != b:
				d.erase(v)               # a jura acabou (cumprida, desfeita): o plano acabou com ela
				sw.d.ultimos["plano|" + v] = sw._dia
				return
			sw._avenge(v, b)
		"artefato":
			var uid := str(p.item)
			var it: Dictionary = sw.s.items().get(uid, {})
			if it.is_empty():
				drop(v, "sumiu")
				return
			var h := str(it.get("portador_inst", ""))
			if h == v:
				d.erase(v)               # conseguiu
				sw.d.ultimos["plano|" + v] = sw._dia
				return
			var there := sw.items._where(uid)
			if there.is_empty():
				return
			if there != rid:
				if not sw.d.perseguicoes.has(v):
					sw.d.perseguicoes[v] = {"alvo": h, "item": uid, "para": there, "de": rid, "chega": sw._dia + sw._travel_days(rid, there), "tipo": "item", "motivo": ""}
					sw.chron("perseguicao", sw.line("perseguicao_item", {"a": sw.nome(v), "item": sw.items.item_name(uid), "de": sw.place_name(rid), "lugar": sw.place_name(there)}, v + uid + "plano"), [v], rid, {"item": uid, "de_longe": true})
			elif h.is_empty():
				sw.items._give(v, uid)
				sw.items.found(v, uid)
			elif bool(sw._phys.get(h, false)) and sw.can_fight(h):
				sw.items.dispute(v, h, uid)
			p.fase = int(p.fase) + 1
			if int(p.fase) >= 4:
				drop(v, "desistiu")
		"dominar":
			if str(p.regiao) != rid:
				drop(v, "foi embora")
				return
			var folk: Array = (sw._by_region.get(rid, []) as Array).filter(func(x: Variant) -> bool: return str(x) != v and sw.can_fight(str(x)) and str(x) != sw.s.player_iid())
			var vars := {"a": sw.nome(v), "lugar": sw.place_name(rid)}
			match int(p.fase):
				0:
					for i in mini(5, folk.size()):
						var x := str(folk[(absi(hash(sw.seed_str + v + str(sw._dia))) + i) % folk.size()])
						sw._apply_event("ameacar", v, x)
						sw.remember(x, v, "ameacou", "")
					sw.chron("plano", sw.line("plano_intimidar", vars, v + "f0"), [v], rid, {"plano": "dominar", "fase": 1})
					sw.rumor("poder", "%s anda metendo medo em %s" % [vars.a, vars.lugar], [v], rid)
				1:
					var got := []
					folk.sort_custom(func(a: Variant, b: Variant) -> bool: return sw.value(str(a), v, "medo") > sw.value(str(b), v, "medo"))
					for x2 in folk:
						if got.size() < 2 and sw.talk.leader_of(str(x2)).is_empty() and sw.value(str(x2), v, "medo") >= 20.0 and not is_hero(str(x2)):
							if not sw.d.seguidores.has(v):
								sw.d.seguidores[v] = {}
							sw.d.seguidores[v][str(x2)] = {"desde": sw._dia, "motivo": "", "medo": true}
							sw.change(str(x2), v, {"medo": 25.0})
							got.append(str(x2))
					if not got.is_empty():
						vars.b = " e ".join(got.map(func(g: String) -> String: return sw.nome(g)))
						sw.chron("plano", sw.line("plano_capangas", vars, v + "f1"), [v] + got, rid, {"plano": "dominar", "fase": 2})
				_:
					sw.d.dominios[rid] = v
					sw.chron("dominio", sw.line("plano_dominou", vars, v + "f2"), [v], rid, {"plano": "dominar", "fase": 3})
					sw.deed(v, "dominou", {"b": sw.place_name(rid)})
					sw.rumor("poder", "%s tomou %s" % [vars.a, vars.lugar], [v], rid)
					for x3 in folk:
						sw.change(str(x3), v, {"medo": 10.0, "ressentimento": 8.0})
					d.erase(v)           # cumprido: o domínio fica (até alguém derrubá-lo)
					sw.d.ultimos["plano|" + v] = sw._dia
					return
			p.fase = int(p.fase) + 1


## Os heróis do lugar reagem ao plano (ou ao domínio) de um vilão: enfrentam; se vencem, acabou.
func _heroes_react(n: int) -> void:
	var targets := {}                  # vilão -> região
	for v in d:
		if str(d[v].tipo) in ["dominar", "artefato"] and int(d[v].fase) >= 1:
			targets[str(v)] = str(sw._region_of.get(str(v), ""))
	for rid in sw.d.dominios:
		targets[str(sw.d.dominios[rid])] = str(rid)
	var f := sw.factor()
	for v2 in targets:
		var vv := str(v2)
		var rid2 := str(targets[v2])
		if rid2.is_empty() or not bool(sw._phys.get(vv, false)) or sw._dia - int(sw.d.ultimos.get("reacao|" + vv, -999)) < 90:
			continue
		for h in sw._by_region.get(rid2, []):
			var hh := str(h)
			if hh == vv or not is_hero(hh) or not sw.can_fight(hh) or not bool(sw._phys.get(hh, false)) or hh == sw.s.player_iid() or sw.talk.leader_of(hh) == vv:
				continue
			if sw.rng.randf() >= 1.0 - pow(1.0 - clampf(REACAO_POR_DIA * f * (0.6 + float(sw.traits(hh).dev)), 0.0, 0.6), float(maxi(1, n))):
				continue
			sw.d.ultimos["reacao|" + vv] = sw._dia
			sw.chron("reacao", sw.line("reacao_heroi", {"a": sw.nome(vv), "b": sw.nome(hh), "lugar": sw.place_name(rid2)}, hh + vv + str(sw._dia)), [hh, vv], rid2)
			var r := sw._confront(hh, vv, "duelo")
			if str(r.get("vencedor", "")) == hh:
				var ruled := str(sw.d.dominios.get(rid2, "")) == vv
				if ruled:
					sw.d.dominios.erase(rid2)
					sw.chron("libertacao", sw.line("libertou", {"a": sw.nome(vv), "b": sw.nome(hh), "lugar": sw.place_name(rid2)}, hh + vv + "lib"), [hh, vv], rid2)
					sw.deed(hh, "deteve", {"b": sw.nome(vv)})
					sw.rumor("heroismo", "%s libertou %s" % [sw.nome(hh), sw.place_name(rid2)], [hh, vv], rid2)
					for x in sw._by_region.get(rid2, []):
						if str(x) != hh and str(x) != vv:
							sw.change(str(x), hh, {"admiracao": 12.0, "afeto": 6.0})
				if d.has(vv):
					drop(vv, "derrubado", hh)
				sw.d.ultimos["plano|" + vv] = sw._dia     # derrubado: fica um tempo sem tramar de novo
				# Quem seguia o vilão por medo se solta.
				for fw in sw.talk.followers(vv):
					if bool(sw.d.seguidores[vv][fw].get("medo", false)):
						sw.talk.leave(vv, fw, "abandono", " — %s caiu" % sw.nome(vv))
			break


## Rumores sobre gente poderosa atraem interessados de outras regiões (MI-04): o ambicioso forte
## vai medir forças, o herói vai deter o vilão, o jovem disciplinado vai pedir para aprender.
func _drawn(n: int) -> void:
	var f := sw.factor()
	for r in sw.d.rumores:
		if str(r.tipo) != "poder" or sw._dia - int(r.dia) > 240 or (r.get("sobre", []) as Array).is_empty():
			continue
		var subj := str(r.sobre[0])
		if not sw._alive_set.has(subj) or not bool(sw._phys.get(subj, false)) or not sw.can_fight(subj):
			continue                     # criança nunca é alvo, nem de quem vem "deter"
		var there := str(sw._region_of.get(subj, ""))
		if there.is_empty():
			continue
		for who in r.conhecem:
			var k := str(who)
			if k == subj or not sw._alive_set.has(k) or not bool(sw._phys.get(k, false)) or sw.d.perseguicoes.has(k) or not sw.adult(k) or k == sw.s.player_iid():
				continue
			var from := str(sw._region_of.get(k, ""))
			if from.is_empty() or from == there:
				continue
			if sw._dia - int(sw.d.ultimos.get("atrai|" + k, -999)) < 120 or sw._dia - int(sw.d.ultimos.get("atrai_reg|" + from + "|" + subj, -999)) < 40:
				continue
			var t := sw.traits(k)
			var why := ""
			if is_hero(k) and is_villain(subj):
				why = "deter"
			elif float(t.amb) >= 0.65 and bool(t.forte):
				why = "desafio"
			elif not sw.d.mestres.has(k) and sw.rise.commoner(k) and sw.age(k) <= 30.0 and float(t.amb) >= 0.45 and not is_villain(subj):
				why = "mestre"
			if why.is_empty():
				continue
			if sw.rng.randf() >= 1.0 - pow(1.0 - clampf(ATRAI_POR_DIA * f, 0.0, 0.5), float(maxi(1, n))):
				continue
			sw.d.ultimos["atrai|" + k] = sw._dia
			sw.d.ultimos["atrai_reg|" + from + "|" + subj] = sw._dia
			sw.d.perseguicoes[k] = {"alvo": subj, "para": there, "de": from, "chega": sw._dia + sw._travel_days(from, there), "tipo": "poder", "motivo": why}
			sw.chron("perseguicao", sw.line("atraido_" + why, {"a": sw.nome(k), "b": sw.nome(subj), "de": sw.place_name(from), "lugar": sw.place_name(there)}, k + subj + why),
				[k, subj], from, {"de_longe": true, "por_poder": true, "motivo": why})
			sw.deed(k, "partiu_atras", {"b": sw.nome(subj)})


## Chegou de longe por causa de alguém poderoso: enfrenta, detém ou vira aprendiz.
func arrived(k: String, p: Dictionary) -> void:
	var b := str(p.get("alvo", ""))
	var rid := str(sw._region_of.get(k, ""))
	sw.chron("perseguicao", sw.line("chegou_poder", {"a": sw.nome(k), "b": sw.nome(b), "de": sw.place_name(str(p.get("de", ""))), "lugar": sw.place_name(rid)}, k + b + "cp"),
		[k, b], rid, {"de_longe": true, "por_poder": true, "chegou": true, "motivo": str(p.get("motivo", ""))})
	if not sw._alive_set.has(b) or str(sw._region_of.get(b, "")) != rid or not bool(sw._phys.get(b, false)):
		return
	match str(p.get("motivo", "")):
		"mestre":
			if sw.value(b, k, "ressentimento") < 30.0:
				sw.d.mestres[k] = b
				sw.change(k, b, {"admiracao": 20.0, "confianca": 10.0})
				sw.change(b, k, {"afeto": 8.0, "confianca": 8.0})
				sw.remember(b, k, "pediu_ajuda", "")
		"deter":
			var r := sw._confront(k, b, "duelo")
			if str(r.get("vencedor", "")) == k and d.has(b):
				drop(b, "derrubado", k)
		_:
			sw._confront(k, b, "duelo")
