class_name StoryThreads
extends RefCounted
## Fios de história (GP-08 a GP-11): situações em aberto, derivadas do estado do universo — não
## são roteiro e não têm desfecho fixo. Cada fio tem título, envolvidos, lugar, urgência, o que
## pode mudar e quem encarnar. Fontes desta etapa: vingança jurada, rivais na mesma cidade,
## artefato largado ou cobiçado, perseguições e viagens com motivo, mestre e aprendiz, Estados
## (guerra, crise de regime, eleição) e acontecimentos agendados ou em andamento.
##
## Ciclo: um fio abre quando a situação aparece no estado; resolve quando ela some (o desfecho é a
## entrada da crônica que a encerrou, feita por você ou pelos NPCs); expira se ninguém mexe nela
## por tempo demais. Fica em `state.data.fios` (abertos e um histórico curto dos encerrados).
## Títulos por frases-modelo (content/procgen/gameplay.json → fios), escolhidas pela semente.

var s: UniverseSession
var d: Dictionary                     # state.data.fios: {abertos: {id: fio}, encerrados: [fio]}
var live_events: Array = []           # acontecimentos em andamento no mundo de corpo inteiro (quem chama preenche)


func _init(session: UniverseSession) -> void:
	s = session
	if not s.state.data.has("fios"):
		s.state.data.fios = {"abertos": {}, "encerrados": []}
	d = s.state.data.fios
	if not d.has("abertos"):
		d.abertos = {}
	if not d.has("encerrados"):
		d.encerrados = []
	if not d.has("expirados"):
		d.expirados = {}                  # id -> assinatura de quando expirou (não reabre enquanto for a mesma)
		for c in d.encerrados:
			if str(c.get("status", "")) == "expirado":
				d.expirados[str(c.id)] = str(c.get("assinatura", ""))


static func cfg() -> Dictionary:
	return Ambitions.data().get("fios", {})


func _alive(iid: String) -> bool:
	return s.instances().has(iid) and str(s.instances()[iid].get("estado", "ativo")) != "morto"


func _nome(iid: String) -> String:
	return str(s.instances().get(iid, {}).get("def", {}).get("nome", "?"))


func _lugar(rid: String) -> String:
	return str(s.region(rid).get("nome", rid)) if not rid.is_empty() else "algum lugar"


func _title(kind: String, key: String, vars: Dictionary) -> String:
	var opts: Array = cfg().get("tipos", {}).get(kind, {}).get("titulo", [])
	if opts.is_empty():
		return kind
	var i := absi(hash(str(s.social().d.get("semente", 0)) + kind + key)) % opts.size()
	return Ambitions._fill(str(opts[i]), vars)


func _thread(kind: String, key: String, vars: Dictionary, people: Array, rid: String, urg: int, suggest: Array, extra: Dictionary = {}) -> Dictionary:
	var t := {"id": kind + "|" + key, "tipo": kind, "titulo": _title(kind, key, vars),
		"muda": Ambitions._fill(str(cfg().get("tipos", {}).get(kind, {}).get("muda", "")), vars),
		"envolvidos": people, "lugar": rid, "lugar_nome": _lugar(rid) if not rid.is_empty() else "", "urgencia": urg,
		"sugestoes": suggest.filter(func(x: String) -> bool: return _alive(x) and s.social().can_fight(x))}
	t.merge(extra, true)
	return t


## As situações em aberto AGORA, pelo estado (sem guardar nada).
func derive() -> Array:
	var out := []
	var sw := s.social()
	var sd := sw.d
	var day := s.day()
	# Situações que o narrador abriu (Etapa 5) e planos de vilão em andamento.
	for sit in sw.narrator.open_list():
		var ppl: Array = sw.narrator._people(sit)
		var left := int(sit.amadurece) - day
		out.append({"id": "situacao|" + str(sit.id), "tipo": "situacao", "titulo": str(sit.titulo), "muda": str(sit.muda), "envolvidos": ppl,
			"lugar": str(sit.regiao), "lugar_nome": _lugar(str(sit.regiao)) if not str(sit.regiao).is_empty() else "",
			"urgencia": 3 if left <= 5 or str(sit.estado) == "madura" else 2, "sugestoes": ppl.filter(func(x: String) -> bool: return _alive(x) and sw.can_fight(x)),
			"padrao": str(sit.nome), "item": str(sit.get("item", "")), "situacao": str(sit.id)})
	for pl in sw.plans.active():
		var v := str(pl.vilao)
		var ppl2: Array = [v] + ([str(pl.alvo)] if pl.has("alvo") and _alive(str(pl.alvo)) else [])
		out.append({"id": "plano_vilao|" + v + "|" + str(pl.tipo), "tipo": "plano_vilao", "titulo": str(pl.titulo), "muda": str(pl.muda), "envolvidos": ppl2,
			"lugar": str(pl.regiao), "lugar_nome": _lugar(str(pl.regiao)) if not str(pl.regiao).is_empty() else "", "urgencia": 3 if int(pl.fase) >= 2 else 2,
			"sugestoes": ppl2.filter(func(x: String) -> bool: return _alive(x) and sw.can_fight(x)), "item": str(pl.get("item", "")), "fase": int(pl.fase)})
	for rid_d in sd.get("dominios", {}):
		var ruler := sw.plans.ruler_of(str(rid_d))
		if not ruler.is_empty():
			out.append({"id": "dominio|" + str(rid_d), "tipo": "plano_vilao", "titulo": "%s manda em %s" % [_nome(ruler), _lugar(str(rid_d))],
				"muda": "Enquanto ninguém derrubar %s, %s vive com medo. Um herói pode libertar o lugar." % [_nome(ruler), _lugar(str(rid_d))],
				"envolvidos": [ruler], "lugar": str(rid_d), "lugar_nome": _lugar(str(rid_d)), "urgencia": 3, "sugestoes": [ruler], "fase": 3})
	# Etapa 7: ninhos que já atacaram ou estão perigosos (MO-02) e titãs (dormindo, a caminho, na cidade).
	for nst in sw.monsters.nests():
		var nrid := str(nst.regiao)
		if sw.monsters._sp(nst).is_empty():
			continue                        # espécie apagada: sem fio "ninho de ?"
		var dang := sw.monsters.danger(nrid)
		if int(nst.get("ataques", 0)) <= 0 and dang < 0.25 and str(nst.get("senhor", "")).is_empty():
			continue
		var nv: Dictionary = sw.monsters._vars(nst)
		var npl: Array = [str(nst.senhor)] if not str(nst.get("senhor", "")).is_empty() and _alive(str(nst.senhor)) else []
		var fighters: Array = s.instances_in(nrid).filter(func(x: String) -> bool: return _alive(x) and sw.can_fight(x) and not bool(s.instances()[x].get("bicho", false)))
		fighters.sort_custom(func(a: String, b: String) -> bool: return sw.strength(a) > sw.strength(b) if sw.strength(a) != sw.strength(b) else a < b)
		out.append(_thread("ninho", str(nst.id), nv, npl, nrid, 3 if dang >= 0.55 or not npl.is_empty() else 2, fighters.slice(0, 3),
			{"ninho": str(nst.id), "especie": str(nst.especie), "perigo": dang, "ataques": int(nst.get("ataques", 0))}))
	for ti in sw.titans.all():
		var st := str(ti.estado)
		if st == "derrubado":
			continue
		var trid := str(ti.get("destino", ti.regiao)) if bool(ti.get("andando", false)) else str(ti.regiao)
		var tv := {"nome": str(ti.nome), "epiteto": str(ti.epiteto), "lugar": _lugar(trid)}
		if st == "dormindo":
			out.append(_thread("tita_dorme", str(ti.id), tv, [], trid, 1, [], {"tita": str(ti.id)}))
			continue
		var th_h: Array = s.instances_in(trid).filter(func(x: String) -> bool: return _alive(x) and sw.can_fight(x) and sw.plans.is_hero(x))
		th_h.sort()
		out.append(_thread("tita", str(ti.id), tv, (ti.get("enfrentou", []) as Array).filter(func(x: String) -> bool: return _alive(x)), trid, 3, th_h.slice(0, 3),
			{"tita": str(ti.id), "vida": float(ti.vida)}))
	# Grupos: segredo que vazou e guerra entre grupos (Etapa 6).
	for lk in sw.groups.leaked():
		var g: Dictionary = lk.grupo
		var sc: Dictionary = lk.segredo
		var gp: Array = [str(g.lider)] + ([str(sc.por)] if not str(sc.por).is_empty() and _alive(str(sc.por)) else [])
		out.append({"id": "segredo_grupo|" + str(sc.id), "tipo": "segredo_grupo", "titulo": "O segredo de %s veio à tona: %s" % [str(g.nome), str(sc.texto)],
			"muda": "Quem é de fora passa a desconfiar; membros podem sair; o grupo pode ir atrás de quem contou.", "envolvidos": gp.filter(func(x: String) -> bool: return _alive(x)),
			"lugar": str(g.territorio), "lugar_nome": _lugar(str(g.territorio)), "urgencia": 2, "sugestoes": gp.filter(func(x: String) -> bool: return _alive(x) and sw.can_fight(x)), "grupo": str(g.id)})
	for g2 in sw.groups.active():
		for og in (g2.guerra as Dictionary).keys():
			var o: Dictionary = sw.groups.get_group(str(og))
			if o.is_empty() or str(g2.id) > str(o.id):
				continue
			var wp: Array = [str(g2.lider), str(o.lider)]
			out.append({"id": "guerra_grupos|%s|%s" % [str(g2.id), str(o.id)], "tipo": "guerra_grupos", "titulo": "%s e %s estão em guerra" % [str(g2.nome), str(o.nome)],
				"muda": "Os membros se enfrentam até um lado ficar sem gente ou os dois se cansarem.", "envolvidos": wp.filter(func(x: String) -> bool: return _alive(x)),
				"lugar": str(g2.territorio), "lugar_nome": _lugar(str(g2.territorio)), "urgencia": 3, "sugestoes": wp.filter(func(x: String) -> bool: return _alive(x) and sw.can_fight(x))})
	# Vingança jurada.
	for a in sd.juras:
		var b := str(sd.juras[a].get("alvo", ""))
		if not _alive(str(a)) or not _alive(b):
			continue
		var ra := Ambitions.where_rid(s, str(a))
		var rb := Ambitions.where_rid(s, b)
		var guard := str(sd.protecoes.get(b, {}).get("por", "")) if int(sd.protecoes.get(b, {}).get("ate", 0)) >= day else ""
		var sug := [str(a), b]
		if _alive(guard):
			sug.append(guard)
		out.append(_thread("vinganca", str(a) + "|" + b, {"a": _nome(str(a)), "b": _nome(b), "motivo": str(sd.juras[a].get("motivo", ""))},
			[str(a), b], rb, 3 if ra == rb else 2, sug))
	# Perseguições (atrás de alguém ou de um item).
	for a in sd.perseguicoes:
		var p: Dictionary = sd.perseguicoes[a]
		if not _alive(str(a)):
			continue
		var to := str(p.get("para", ""))
		var item := str(p.get("item", ""))
		if not item.is_empty() and s.items().has(item):
			var h := str(s.items()[item].get("portador_inst", ""))
			out.append(_thread("busca_item", str(a) + "|" + item, {"a": _nome(str(a)), "item": sw.items.item_name(item), "lugar": _lugar(to)},
				[str(a)] + ([h] if _alive(h) else []), to, 2, [str(a)] + ([h] if _alive(h) else []), {"item": item}))
		elif _alive(str(p.get("alvo", ""))) and str(sd.juras.get(a, {}).get("alvo", "")) != str(p.alvo):
			out.append(_thread("perseguicao", str(a) + "|" + str(p.alvo), {"a": _nome(str(a)), "b": _nome(str(p.alvo)), "lugar": _lugar(to), "de": _lugar(str(p.get("de", "")))},
				[str(a), str(p.alvo)], to, 2, [str(a), str(p.alvo)]))
	# Rivais na mesma cidade.
	for key in sd.lacos:
		if str(sd.lacos[key].get("tipo", "")) != "rivais":
			continue
		var pr := str(key).split("|")
		if pr.size() != 2 or not _alive(pr[0]) or not _alive(pr[1]):
			continue
		var r0 := Ambitions.where_rid(s, pr[0])
		if r0.is_empty() or r0 != Ambitions.where_rid(s, pr[1]):
			continue
		if sw.narrator.open_list().any(func(x: Dictionary) -> bool: return str(x.get("c", "")).is_empty() and str(x.a) in pr and str(x.b) in pr and str(x.padrao) == "rivais_cidade"):
			continue                     # o narrador já abriu essa situação: um fio só
		if sd.juras.has(pr[0]) and str(sd.juras[pr[0]].get("alvo", "")) == pr[1] or sd.juras.has(pr[1]) and str(sd.juras[pr[1]].get("alvo", "")) == pr[0]:
			continue                     # já virou vingança
		out.append(_thread("rivais", str(key), {"a": _nome(pr[0]), "b": _nome(pr[1]), "lugar": _lugar(r0)}, [pr[0], pr[1]], r0, 2, [pr[0], pr[1]]))
	# Artefatos: largados no chão de uma região, ou com alguém e cobiçados por outra pessoa do lugar.
	for uid in s.items():
		var it: Dictionary = s.items()[uid]
		if not SocialWeb.notable_item(it):
			continue
		var h2 := str(it.get("portador_inst", ""))
		var nm := sw.items.item_name(str(uid))
		if h2.is_empty():
			var rid := str(it.get("regiao", ""))
			if rid.is_empty() or s.region(rid).is_empty() or not str(it.get("dentro", "")).is_empty():
				continue
			out.append(_thread("artefato_largado", str(uid), {"item": nm, "lugar": _lugar(rid)}, [], rid, 1,
				[Headlines.suggest(s, [], rid)], {"item": str(uid)}))
		elif _alive(h2):
			var rid2 := Ambitions.where_rid(s, h2)
			var best := ""
			var bc := 0.75
			for o in s.instances_in(rid2):
				if str(o) == h2 or not _alive(str(o)) or not sw.can_fight(str(o)):
					continue
				var c := sw.items.covet(str(o), str(uid))
				if c > bc:
					bc = c
					best = str(o)
			if not best.is_empty():
				out.append(_thread("artefato_cobicado", str(uid) + "|" + best, {"a": _nome(best), "b": _nome(h2), "item": nm, "lugar": _lugar(rid2)},
					[best, h2], rid2, 2, [best, h2], {"item": str(uid)}))
	# Mestre e aprendiz.
	for ap in sd.mestres:
		var m := str(sd.mestres[ap])
		if not _alive(str(ap)) or not s.instances().has(m):
			continue
		var rap := Ambitions.where_rid(s, str(ap))
		if not _alive(m):
			out.append(_thread("mestre_morto", str(ap) + "|" + m, {"a": _nome(str(ap)), "b": _nome(m)}, [str(ap), m], rap, 1, [str(ap)]))
		else:
			var mrec: Dictionary = s.instances()[m]
			var rm := Ambitions.where_rid(s, m)
			if rm != rap or mrec.has("viagem") or mrec.has("parado"):
				out.append(_thread("mestre_sumido", str(ap) + "|" + m, {"a": _nome(str(ap)), "b": _nome(m), "lugar": _lugar(rm), "de": _lugar(rap)},
					[str(ap), m], rm if not rm.is_empty() else rap, 1, [str(ap), m]))
	# Viagens com motivo (as que não são perseguição).
	for iid in s.instances():
		var rec: Dictionary = s.instances()[iid]
		if not rec.has("viagem") or not _alive(str(iid)) or sd.perseguicoes.has(iid):
			continue
		var why := str(rec.viagem.get("motivo", ""))
		if why.is_empty() or why == "mandado pelo criador":
			continue
		# Passeio de gente comum não é história: só a viagem de quem importa (ou do seu cânone) vira fio.
		if not bool(rec.get("importante", false)) and s.instance_origin(str(iid)) != "autoral" and not sd.mestres.has(iid) and not str(iid) in sd.mestres.values():
			continue
		var to2 := str(rec.viagem.get("para", ""))
		out.append(_thread("viagem", str(iid) + "|" + to2, {"a": _nome(str(iid)), "lugar": _lugar(to2), "motivo": why}, [str(iid)], to2, 1, [str(iid)]))
	# Estados: guerra, crise de regime, eleição chegando.
	var estados: Dictionary = s.state.data.get("estados", {})
	if s.civs != null:
		for pid in estados:
			var st: Dictionary = estados[pid]
			var b0 := s.civs.base(str(pid))
			if b0.is_empty():
				continue
			var rid3 := Headlines.region_in_state(s, str(pid))
			var who := Headlines.suggest(s, [], rid3)
			var lider := "%s %s" % [str(st.get("lider", {}).get("titulo", "")), str(st.get("lider", {}).get("nome", ""))]
			for nb in st.get("guerras", {}):
				if str(pid) < str(nb) or not estados.has(nb):
					out.append(_thread("guerra", "|".join([str(pid), str(nb)] if str(pid) < str(nb) else [str(nb), str(pid)]),
						{"a": str(b0.nome), "b": str(s.civs.base(str(nb)).get("nome", nb))}, [], rid3, 3, [who], {"estados": [str(pid), str(nb)]}))
			if int(st.get("crise_semanas", 0)) >= 3:
				out.append(_thread("crise", str(pid), {"a": str(b0.nome), "lider": lider}, [], rid3, 2, [who], {"estados": [str(pid)]}))
			var until := float(st.get("mandato_ate", -1.0))
			if until > 0.0 and until - s.now() <= 60.0 * SocialWeb.DAY and until >= s.now():
				out.append(_thread("eleicao", str(pid), {"a": str(b0.nome), "lider": lider}, [], rid3, 1, [who], {"estados": [str(pid)]}))
	# Acontecimentos agendados e em andamento.
	for sch in s.state.data.get("agendados", []):
		var eid := str(sch.get("evento", ""))
		var edef := s.registry.get_def(eid) if s.registry.has(eid) else {}
		out.append(_thread("evento", eid + "|" + str(int(sch.get("dia", 0))), {"evento": str(edef.get("nome", eid)), "dia": int(sch.get("dia", 0))},
			[], "", 3 if int(sch.get("dia", 0)) - day <= 2 else 1, [], {"evento": eid, "dia": int(sch.get("dia", 0))}))
	for ev in live_events:
		out.append(_thread("evento_agora", str(ev.get("id", "")), {"evento": str(ev.get("nome", "acontecimento"))}, ev.get("envolvidos", []),
			str(ev.get("regiao", "")), 3, ev.get("envolvidos", []), {"evento": str(ev.get("id", ""))}))
	# Um fio por id (o mesmo par pode aparecer por dois caminhos).
	var uniq := {}
	var res := []
	for t in out:
		if not uniq.has(t.id):
			uniq[t.id] = true
			res.append(t)
	return res


## Atualiza os fios guardados: abre os novos, registra o que mudou, encerra os que se resolveram
## (com o desfecho que a crônica registrou) e expira os que ficaram parados. Devolve o que mudou.
func refresh() -> Dictionary:
	var day := s.day()
	var now_list := derive()
	var open: Dictionary = d.abertos
	var seen := {}
	var rep := {"abertos": [], "resolvidos": [], "expirados": []}
	var closed_ids: Dictionary = d.expirados
	var now_ids := {}
	for t0 in now_list:
		now_ids[str(t0.id)] = true
	for id0 in closed_ids.keys():
		if not now_ids.has(id0):
			closed_ids.erase(id0)         # a situação sumiu de vez: se voltar um dia, é fio novo
	for t in now_list:
		var sig := _signature(t)
		seen[t.id] = true
		if open.has(t.id):
			var cur: Dictionary = open[t.id]
			if str(cur.get("assinatura", "")) != sig:
				cur.mudou_dia = day
			var keep := {"aberto_dia": cur.aberto_dia, "aberto_relogio": cur.get("aberto_relogio", 0.0), "mudou_dia": cur.mudou_dia}
			open[t.id] = t
			t.merge(keep, true)
			t.assinatura = sig
			t.status = "aberto"
		else:
			if closed_ids.has(t.id) and closed_ids[t.id] == sig:
				continue                 # expirou e nada mudou: não reabre
			t.aberto_dia = day
			t.aberto_relogio = s.now()
			t.mudou_dia = day
			t.assinatura = sig
			t.status = "aberto"
			open[t.id] = t
			rep.abertos.append(t)
	for id in open.keys():
		var t2: Dictionary = open[id]
		if not seen.has(id):
			t2.status = "resolvido"
			t2.fechado_dia = day
			t2.desfecho = _outcome(t2)
			open.erase(id)
			d.encerrados.append(t2)
			rep.resolvidos.append(t2)
		elif day - int(t2.get("mudou_dia", day)) > int(cfg().get("tipos", {}).get(str(t2.tipo), {}).get("expira_dias", 180)):
			t2.status = "expirado"
			d.expirados[str(id)] = str(t2.get("assinatura", ""))
			t2.fechado_dia = day
			t2.desfecho = str(cfg().get("expirou", "Expirou."))
			open.erase(id)
			d.encerrados.append(t2)
			rep.expirados.append(t2)
	var mx := int(cfg().get("historico_max", 60))
	while d.encerrados.size() > mx:
		d.encerrados.pop_front()
	return rep


## O que identifica o estado de um fio (se muda, o fio "andou" e o prazo de expirar recomeça).
static func _signature(t: Dictionary) -> String:
	return "%s|%s|%d|%s" % [str(t.titulo), str(t.lugar), int(t.urgencia), ",".join(PackedStringArray(t.sugestoes))]


## O desfecho de um fio que se resolveu: a última entrada da crônica, desde que ele abriu, que
## fala dos envolvidos (ou do item, ou dos Estados dele).
func _outcome(t: Dictionary) -> String:
	var cron: Array = s.state.data.get("cronologia", [])
	var people: Array = t.get("envolvidos", [])
	var item := str(t.get("item", ""))
	var from := float(t.get("aberto_relogio", 0.0))
	var need := mini(2, people.size())
	var states: Array = t.get("estados", [])
	for i in range(cron.size() - 1, -1, -1):
		var e: Dictionary = cron[i]
		if float(e.get("relogio", 0.0)) < from:
			break
		var hit := 0
		for x in Headlines.people_of(s, e):
			if x in people:
				hit += 1
		var ok := need > 0 and hit >= need
		if not item.is_empty() and str(e.get("item", "")) == item:
			ok = true
		if not states.is_empty() and str(e.get("estado", "")) in states and str(e.get("subtipo", "")) in ["paz", "regime", "eleicao", "sucessao", "guerra"]:
			ok = true
		if str(t.tipo) in ["evento", "evento_agora"] and e.has("evento") and str(e.get("evento", "")) == str(t.get("evento", "")):
			ok = true
		if ok and str(e.get("tipo", "")) not in ["jura", "rivalidade", "perseguicao"]:
			return Headlines.text_of(e)
	# Ninguém registrou os dois juntos: a morte de um envolvido encerra; senão, o último registro de qualquer um deles.
	for pass_n in 2:
		for i in range(cron.size() - 1, -1, -1):
			var e2: Dictionary = cron[i]
			if float(e2.get("relogio", 0.0)) < from:
				break
			if pass_n == 0 and str(e2.get("tipo", "")) != "morte":
				continue
			if str(e2.get("tipo", "")) in ["jura", "rivalidade", "perseguicao"]:
				continue
			var who2 := Headlines.people_of(s, e2)
			if people.any(func(x: Variant) -> bool: return str(x) in who2):
				return Headlines.text_of(e2)
	return str(cfg().get("desfecho_sem_registro", ""))


## Os fios abertos, dos mais urgentes para os menos. Filtros (GP-09): "de" (iid: do meu
## personagem), "perto" (rid: perto de mim — a região e as que ficam a até `perto_km`),
## "canone" (true: com gente AUTORAL).
func list(filters: Dictionary = {}) -> Array:
	var out := []
	var near := {}
	var prid := str(filters.get("perto", ""))
	if not prid.is_empty():
		near[prid] = true
		var pl := s.region_planet(prid)
		if pl.has("dir") and s.planet != null:
			var R: float = s.planet.planet.spec.radius()
			for r in s.regions():
				var p2 := s.region_planet(str(r.id))
				if p2.has("dir") and PlanetMath.angle(PlanetMath.of(pl.dir), PlanetMath.of(p2.dir)) * R <= float(cfg().get("perto_km", 60)) * 1000.0:
					near[str(r.id)] = true
	for id in d.abertos:
		var t: Dictionary = d.abertos[id]
		if filters.has("de") and not str(filters.de) in t.get("envolvidos", []):
			continue
		if not prid.is_empty() and not near.has(str(t.get("lugar", ""))):
			continue
		if bool(filters.get("canone", false)):
			var canon := false
			for x in t.get("envolvidos", []):
				canon = canon or s.instance_origin(str(x)) == "autoral"
			if not canon:
				continue
		out.append(t)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.urgencia) != int(b.urgencia):
			return int(a.urgencia) > int(b.urgencia)
		if int(a.get("mudou_dia", 0)) != int(b.get("mudou_dia", 0)):
			return int(a.get("mudou_dia", 0)) > int(b.get("mudou_dia", 0))
		return str(a.id) < str(b.id))
	return out


func closed(limit: int = 12) -> Array:
	var out: Array = d.encerrados.duplicate()
	out.reverse()
	return out.slice(0, limit)


func get_thread(id: String) -> Dictionary:
	return d.abertos.get(id, {})


static func urgency_text(u: int) -> String:
	return ["calmo", "em aberto", "esquentando", "urgente"][clampi(u, 0, 3)]
