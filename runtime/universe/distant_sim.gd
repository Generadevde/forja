class_name DistantSim
extends RefCounted
## Simulação distante (cap. 32, seção 30): quem não está na região carregada continua vivendo.
## Cada região distante é montada num mundo SEM física (os mesmos sistemas de evolução, itens e
## vida), avança em blocos de dias e volta para o universo. Dois níveis fora da região carregada:
## simplificada (personagens importantes: dia a dia) e abstrata (os outros: semanas). Achados e
## disputas dependem do que cada um sabe, quer e consegue — não só de sorte.

const DAY := 86400.0

var s: UniverseSession
var rng := RandomNumberGenerator.new()
var report := {"instancias": {}, "achados": [], "disputas": []}
var _day_now := 1.0                     # dia do universo no bloco que está sendo simulado


func _init(session: UniverseSession, seed_value: int) -> void:
	s = session
	rng.seed = seed_value


func run(target_time: float) -> Dictionary:
	for r in s.regions():
		var rid := str(r.get("id", ""))
		if rid == s.loaded_region:
			continue                     # a região carregada vive na simulação completa
		if s.instances_in(rid).is_empty():
			continue
		_region(rid, target_time)
	return report


## Uma região só (a simulação em escalas chama uma por vez enquanto se joga).
func run_region(rid: String, target_time: float) -> Dictionary:
	if rid != s.loaded_region and not s.instances_in(rid).is_empty():
		_region(rid, target_time)
	return report


func _region(rid: String, target_time: float) -> void:
	var w := SimWorld.new(s.registry, s.universe_id)
	w.evolution.rng.seed = rng.randi()
	var by_iid := s.load_region(w, rid, false)
	var max_days := 0
	for iid in by_iid:
		var rec: Dictionary = s.instances()[iid]
		var days := int(floor((target_time - float(rec.get("sim_ate", s.now()))) / DAY))
		(by_iid[iid] as EntityState).memory.dias_pendentes = maxi(0, days)
		max_days = maxi(max_days, days)
	var before := {}
	for iid in by_iid:
		before[iid] = _snap(by_iid[iid])
	# Granularidade: importantes (heróis, vilões) dia a dia em períodos curtos e por semana em
	# longos; os outros (abstratos) por mês. O resultado vem dos mesmos sistemas, em blocos.
	var block := 1 if max_days <= 60 else (7 if max_days <= 800 else 30)
	var done := 0
	while done < max_days:
		var n := mini(block, max_days - done)
		_day_now = float(s.day() + done)
		for iid in by_iid:
			var e: EntityState = by_iid[iid]
			if int(e.memory.dias_pendentes) <= 0 or e.state == "morto":
				continue
			var abstract := not bool(s.instances()[iid].get("importante", false))
			if abstract and int(e.memory.dias_pendentes) > 30 and (done / maxi(1, block)) % maxi(1, 30 / block) != 0:
				continue                 # abstrato: só a cada ~30 dias, somando o período
			var nn := mini(n if not abstract else maxi(n, 30), int(e.memory.dias_pendentes))
			e.memory.dias_pendentes = int(e.memory.dias_pendentes) - nn
			if e.state == "incapacitado":
				e.state = "ativo"            # fora da luta, quem caiu se recupera com o tempo
				e.props.set_base(w.combat.integrity_key(), e.props.max_value(w.combat.integrity_key()) * 0.5)
			var important := not abstract
			w.evolution.advance_days(e, nn, routine_for(w, e, by_iid), nn)
			_discover(w, e, nn, important)
			_mentor(w, e, by_iid, nn)
			var rep: Dictionary = report.instancias.get(iid, {"dias": 0})
			rep.dias = int(rep.dias) + nn
			report.instancias[iid] = rep
		_disputes(w, by_iid, n)
		done += n
	if max_days > 0:
		_summary(w, rid, by_iid, before, max_days)
	for iid in by_iid:
		(by_iid[iid] as EntityState).memory.sim_ate = target_time
	s.save_region(w, rid)
	for iid in by_iid:
		s.instances()[iid].sim_ate = target_time
	w.dispose()


const RESUMO_KEYS := {"forca": "força", "tecnica": "técnica", "velocidade": "velocidade", "resistencia": "resistência"}


static func _snap(e: EntityState) -> Dictionary:
	var out := {}
	for k in RESUMO_KEYS:
		if e.props.has(k):
			out[k] = e.props.num(k)
	var m := 0.0
	for pid in e.evo.get("maestria", {}):
		m += float(e.evo.maestria[pid])
	out.maestria = m
	var pend := 0
	for pid in e.evo.get("pendentes", {}):
		pend += (e.evo.pendentes[pid] as Array).size()
	out.pendentes = pend
	var apps := 0
	for pid in e.evo.get("aplicacoes", {}):
		apps += (e.evo.aplicacoes[pid] as Array).size()
	out.aplicacoes = apps
	return out


## O que cada um fez na região nesse tempo, numa linha da crônica do universo (o que os outros
## fizeram enquanto você estava longe).
func _summary(w: SimWorld, rid: String, by_iid: Dictionary, before: Dictionary, days: int) -> void:
	var parts := []
	for iid in by_iid:
		var e: EntityState = by_iid[iid]
		if e.state == "morto":
			continue
		var a: Dictionary = before.get(iid, {})
		var b := _snap(e)
		var gains := []
		for k in RESUMO_KEYS:
			if b.has(k) and a.has(k) and absf(float(b[k]) - float(a[k])) >= 0.05:
				gains.append("%s %+.1f" % [RESUMO_KEYS[k], float(b[k]) - float(a[k])])
		if float(b.maestria) - float(a.get("maestria", 0.0)) >= 0.05:
			gains.append("maestria %+.1f" % (float(b.maestria) - float(a.get("maestria", 0.0))))
		var what := ""
		var routine := routine_for(w, e, by_iid)
		if not routine.is_empty():
			what = "treinou" + ((" (" + ", ".join(gains) + ")") if not gains.is_empty() else "")
		elif not gains.is_empty():
			what = "mudou (" + ", ".join(gains) + ")"
		if int(b.pendentes) > int(a.get("pendentes", 0)):
			what += ("; " if not what.is_empty() else "") + "descobriu uma técnica (espera a sua aprovação)"
		elif int(b.aplicacoes) > int(a.get("aplicacoes", 0)):
			what += ("; " if not what.is_empty() else "") + "aprendeu uma técnica nova"
		if not what.is_empty():
			parts.append("%s %s" % [e.nome, what])
	if parts.is_empty():
		return
	s.state.add_chronicle({"dia": s.day(), "tipo": "rotina", "regiao": rid, "texto": "%s, %s: %s" % [s.region(rid).get("nome", rid),
		("%d dia" % days) if days == 1 else ("%d dias" % days), "; ".join(parts)]})


## Rotina diária a partir dos objetivos (a mesma lista de atividades do universo).
func routine_for(w: SimWorld, e: EntityState, by_iid: Dictionary) -> Array:
	var spec := NpcLife.spec_of(e)
	var pers: Dictionary = spec.get("personalidade", {})
	var disc := float(pers.get("disciplina", 0.5))
	var out := []
	for g in spec.get("objetivos", []):
		match str(g.get("tipo", "")):
			"ficar_mais_forte":
				out.append({"atividade": "musculacao", "horas": 1.0 + 2.0 * disc * float(g.get("prioridade", 1.0))})
			"dominar_poder":
				if w.evolution.mastery(e, str(g.get("poder", ""))) < float(g.get("maestria", 60.0)):
					out.append({"atividade": "controle_energetico", "horas": 0.5 + 1.5 * float(g.get("prioridade", 1.0))})
			"explorar", "encontrar_artefato":
				out.append({"atividade": "corrida", "horas": 1.0})
	if not out.is_empty():
		out.append({"atividade": "descanso", "horas": 8.0})
	return out


## Achar itens na própria região: chance por dia pela curiosidade e pelo que ele quer.
func _discover(w: SimWorld, e: EntityState, days: int, important: bool) -> void:
	var spec := NpcLife.spec_of(e)
	if spec.is_empty():
		return
	var wants_art := false
	for g in spec.get("objetivos", []):
		if str(g.get("tipo", "")) in ["encontrar_artefato", "explorar"]:
			wants_art = true
	var cur := float(spec.get("personalidade", {}).get("curiosidade", 0.4))
	for uid in w.items.items:
		var it: ItemInstance = w.items.items[uid]
		if it.estado != "mundo" or it.entidade == null or not w.items.allowed(e, it):
			continue
		var cats: Array = it.def.get("categorias", [])
		var interesting := ("artefato" in cats and wants_art) or ("arma" in cats and w.items.in_hand(e, "mao_d") == null)
		if not interesting:
			continue
		var p_day := 0.04 * (0.5 + cur) * (1.5 if wants_art and "artefato" in cats else 1.0) * (1.2 if important else 1.0)
		e.position = Vector3.ZERO if e.position.length() > 1000.0 else e.position
		var p := 1.0 - pow(1.0 - clampf(p_day, 0.0, 0.9), days)
		if rng.randf() >= p:
			continue
		e.position = it.entidade.position + Vector3(0.5, 0, 0)       # foi até lá
		if w.items.pick_up(e, it).is_empty():
			if it.props.has("dano"):
				it.mao = "mao_d"
			var where := str(s.region(str(s.instances().get(str(e.memory.get("inst_id", "")), {}).get("regiao", ""))).get("nome", ""))
			w.life.chronicle(e, "artefato" if "artefato" in cats else "item", "%s encontrou %s%s" % [e.nome, it.nome(), (" em " + where) if not where.is_empty() else ""])
			report.achados.append({"quem": e.nome, "item": it.nome(), "dia": int(_day_now)})
			if "artefato" in cats:
				s.state.add_chronicle({"dia": int(_day_now), "tipo": "artefato", "texto": "%s encontrou %s" % [e.nome, it.nome()]})
			return


## Mestre na mesma região: técnica e maestria crescem com o tempo juntos (nunca o poder dele).
func _mentor(w: SimWorld, e: EntityState, by_iid: Dictionary, days: int) -> void:
	var mdef := str(e.life.get("mestre", ""))
	if mdef.is_empty():
		return
	for iid in by_iid:
		var m: EntityState = by_iid[iid]
		if m.def_id != mdef or m == e:
			continue
		if m.props.has("tecnica") and e.props.has("tecnica") and m.props.num("tecnica") > e.props.num("tecnica"):
			w.evolution.grow(e, "tecnica", days * 0.3 * (1.0 - e.props.num("tecnica") / maxf(1.0, m.props.num("tecnica"))), "treino com " + m.nome, false)
		return


## Poder de luta de alguém agora (para disputas fora da tela): força, técnica, arma, vida, maestria.
static func power_score(w: SimWorld, e: EntityState) -> float:
	var f := e.props.num("forca", 10.0) * (1.0 + clampf(e.props.num("tecnica") if e.props.has("tecnica") else 0.0, 0.0, 100.0) / 200.0)
	var weapon := w.items.in_hand(e, "mao_d")
	if weapon != null and weapon.props.has("dano"):
		f += weapon.props.num("dano")
	var best_m := 0.0
	for pid in e.evo.get("maestria", {}):
		best_m = maxf(best_m, float(e.evo.maestria[pid]))
	var powers := 1.0 + 0.25 * float(e.powers.size()) + 0.5 * best_m / 100.0
	return f * sqrt(maxf(1.0, e.props.max_value("integridade"))) * (1.0 + e.props.num("resistencia") / 100.0) * powers


## Disputa pelo artefato (Caso G): quem quer e é inimigo de quem tem, enfrenta. O resultado vem
## da capacidade de cada um com uma margem de acaso — não é decidido de antemão.
func _disputes(w: SimWorld, by_iid: Dictionary, days: int) -> void:
	for uid in w.items.items:
		var it: ItemInstance = w.items.items[uid]
		if not "artefato" in it.def.get("categorias", []) or it.portador == null:
			continue
		var holder := it.portador
		for iid in by_iid:
			var c: EntityState = by_iid[iid]
			if c == holder or c.state != "ativo" or not w.hostile(c.team, holder.team) or not _wants_artifacts(c):
				continue
			# Depois de uma disputa, cada um leva um tempo para tentar de novo (feridas, planos).
			if _day_now - float(c.memory.get("ultima_disputa", -999.0)) < 20.0:
				continue
			var aggr := float(c.def.get("personalidade", {}).get("agressividade", 0.5))
			var p := 1.0 - pow(1.0 - (0.03 + 0.07 * aggr), days)
			if rng.randf() >= p:
				continue
			c.memory.ultima_disputa = _day_now
			holder.memory.ultima_disputa = _day_now
			var a := power_score(w, c) * rng.randf_range(0.7, 1.3)
			var b := power_score(w, holder) * rng.randf_range(0.7, 1.3)
			var winner := c if a > b else holder
			var loser := holder if winner == c else c
			loser.state = "incapacitado"
			w.evolution.notify(winner, "ao_vencer", {"alvo": loser})
			w.evolution.notify(loser, "ao_perder", {"fonte": winner})
			w.life.chronicle(winner, "vitoria", "%s venceu %s na disputa por %s" % [winner.nome, loser.nome, it.nome()])
			w.life.chronicle(loser, "derrota", "%s perdeu para %s na disputa por %s" % [loser.nome, winner.nome, it.nome()])
			if winner == c:
				var moved := w.items.drop(holder, it)
				if moved.is_empty() and w.items.allowed(c, it):
					c.position = it.entidade.position + Vector3(0.4, 0, 0)
					w.items.pick_up(c, it)
				s.state.add_chronicle({"dia": int(_day_now), "tipo": "disputa", "texto": "%s tomou %s de %s" % [c.nome, it.nome(), holder.nome]})
			else:
				s.state.add_chronicle({"dia": int(_day_now), "tipo": "disputa", "texto": "%s defendeu %s de %s" % [holder.nome, it.nome(), c.nome]})
			report.disputas.append({"vencedor": winner.nome, "perdedor": loser.nome, "item": it.nome()})
			return


func _wants_artifacts(e: EntityState) -> bool:
	for g in NpcLife.spec_of(e).get("objetivos", []):
		if str(g.get("tipo", "")) == "encontrar_artefato":
			return true
	return false
