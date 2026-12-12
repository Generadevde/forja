class_name CombatAI
extends RefCounted
## IA de combate por utilidade. Não tem lista própria de golpes: lê os verbos do poder
## (papel declarado no grafo: carregar, ataque_distancia, fortalecer, defesa_area, explosao…)
## e produz o MESMO ControlIntent que o teclado. Pensa em intervalos escalonados.
## Sem onisciência: só "vê" alvos dentro do alcance de percepção.
##
## Dicas genéricas lidas do campo "ia" do grafo (e sobrescritas pelo verbo no poder):
##   papel   — o que o verbo faz (tabela UTIL abaixo); verbos sem papel conhecido são ignorados
##   alcance — [mín, máx] de distância até o alvo em que vale usar
##   alvo    — inimigo | proprio | ponto (perto do alvo) | objeto_ou_inimigo (agarra objeto solto se houver)
##   quando  — ferido | ferido_recente | perto | longe | sem_copia | invocados_perto | sem_portal | portal_pendente
##   segurar — segundos segurando o comando
##   peso    — multiplica a vontade de usar
## Nenhum personagem tem script: um arquétipo novo feito na Forja é jogado pela IA pelos mesmos dados.

## Papéis tratados pela camada genérica (os demais seguem as regras clássicas abaixo).
const UTIL := {
	"ataque_distancia": 0.5, "controle_area": 0.62, "investida": 0.62, "agarrar": 0.58,
	"invocar": 0.78, "explosao": 0.85, "transformar": 0.72, "copiar": 0.82, "potencializar": 0.52,
	"mobilidade": 0.42, "cura": 0.9, "dreno": 0.62, "defesa_area": 0.5, "portal": 0.4,
}

var rng := RandomNumberGenerator.new()


func _init(seed_value: int = 1) -> void:
	rng.seed = seed_value


## Quem segue alguém (recrutado no universo, VS-12) fica por perto quando não há luta.
func _follow(e: EntityState, w: SimWorld) -> bool:
	if not e.memory.has("segue_uid"):
		return false
	var lead := w.find(int(e.memory.segue_uid))
	if lead == null or not lead.is_active():
		return false
	var to := lead.position - e.position
	to.y = 0.0
	var it := e.intent
	it.channel_held = false
	it.move_basis_yaw = 0.0
	if to.length() <= 5.0:
		it.move = Vector2.ZERO
		it.sprint = false
		return true
	var want := _avoid_statics(e, w, to.normalized())
	it.move = Vector2(want.x, -want.z).limit_length(1.0)
	it.sprint = to.length() > 12.0
	return true


func update(e: EntityState, w: SimWorld, dt: float) -> void:
	var it := e.intent
	var st := e.ai_state
	if not e.is_active():
		it.channel_held = false
		it.app_held = false
		it.move = Vector2.ZERO
		st.erase("plano")
		return
	_item_tactics(e, w)
	var beh := str(st.get("comportamento", "civil" if "civil" in e.tags else ""))
	if beh in ["civil", "fugir", "abrigar", "pedir_ajuda", "observar", "abrigado"]:
		if beh == "civil" and str(st.get("comportamento", "")).is_empty() and _follow(e, w):
			return
		_civilian(e, w, dt, beh)
		return
	if beh == "intervir":
		_decide_intervention(e, w)
	var pers: Dictionary = e.def.get("personalidade", {})
	var aggr := float(pers.get("agressividade", 0.6))
	var caut := float(pers.get("cautela", 0.4))
	var pac := float(pers.get("paciencia", 0.5))
	var target := _pick_target(e, w, float(pers.get("percepcao", 45.0)), str(st.get("comportamento", "")))
	if target == null:
		it.channel_held = false
		if e.flying and float(st.get("voo_troca", 0.0)) <= w.clock.time:
			it.fly_toggle = true          # sem alvo, o alado pousa
			st.voo_troca = w.clock.time + 1.5
		if _follow(e, w) or _investigate(e, w) or _roam(e, w):
			return
		it.move = Vector2.ZERO
		return
	var to := target.center() - e.center()
	var dist := Vector2(to.x, to.z).length()
	# Corpos grandes (Etapa 7): a distância que conta é entre as superfícies, não entre os centros —
	# senão um colosso nunca "chega perto". Para gente (raio até 0,6 m, mesmo a mais larga) nada muda.
	if e.radius > 0.6 or target.radius > 0.6:
		dist = maxf(0.3, dist - maxf(0.0, e.radius - 0.6) - maxf(0.0, target.radius - 0.6))
	# --- mira com antecipação simples (erra um pouco de propósito)
	var p := e.power()
	var spd := 34.0
	if p != null:
		spd = float(p.param("projetar", {}, "velocidade", 34.0))
	var lead := target.velocity * clampf(dist / maxf(spd, 1.0), 0.0, 0.8) * float(st.get("precisao", 0.7))
	var noise := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.3, 0.3), rng.randf_range(-1, 1)) * (1.0 - float(st.get("precisao", 0.7))) * 0.9
	var aim_pt := target.center() + lead + noise
	if target.def.has("tita"):
		aim_pt = _titan_aim(e, target) + noise          # mira numa parte (de preferência um ponto fraco inteiro)
	it.aim_point = aim_pt
	it.aim_dir = (aim_pt - e.socket("mao_d")).normalized()
	it.move_basis_yaw = 0.0
	if not st.has("precisao"):
		st.precisao = clampf(0.55 + pac * 0.35 + rng.randf_range(-0.1, 0.1), 0.3, 0.95)
	# --- decide de tempos em tempos
	st.pensar = float(st.get("pensar", 0.0)) - dt
	var plan: Dictionary = st.get("plano", {})
	if st.pensar <= 0.0 or plan.is_empty():
		st.pensar = rng.randf_range(0.16, 0.32)
		plan = _decide(e, w, target, dist, aggr, caut, pac, plan)
		st.plano = plan
	_execute(e, w, target, dist, plan, dt)
	# Alado: levanta voo para alcançar quem está longe, mergulha no alvo e pousa para lutar de perto.
	if e.anatomy == "alado" and e.props.has("voo") and e.props.num("voo") > 0.5:
		if (dist > 9.0) != e.flying and float(st.get("voo_troca", 0.0)) <= w.clock.time:
			it.fly_toggle = true
			st.voo_troca = w.clock.time + 1.5
		if e.flying:
			it.look_dir = (target.center() + Vector3.UP * 0.6 - e.center()).normalized()
			it.move = Vector2(0.0, 1.0)
			it.sprint = false


## Bicho sem alvo (Etapa 7): vai para onde o mandaram (`rumo`) ou fica rondando a casa (`casa`,
## `casa_raio`). Sem nenhum dos dois, não faz nada.
func _roam(e: EntityState, w: SimWorld) -> bool:
	var it := e.intent
	var dest := Vector3.ZERO
	var has := false
	if e.memory.has("rumo"):
		dest = e.memory.rumo
		has = true
		if Vector2(dest.x - e.position.x, dest.z - e.position.z).length() < maxf(4.0, e.radius * 1.5):
			e.memory.erase("rumo")
			has = false
	if not has and e.memory.has("casa"):
		var home: Vector3 = e.memory.casa
		var r := float(e.memory.get("casa_raio", 18.0))
		var st := e.ai_state
		if Vector2(home.x - e.position.x, home.z - e.position.z).length() > r:
			dest = home
			has = true
		else:
			# Ronda: de vez em quando escolhe um ponto dentro do território e anda até lá.
			if float(st.get("ronda_t", 0.0)) <= w.clock.time:
				st.ronda_t = w.clock.time + rng.randf_range(4.0, 10.0)
				var a := rng.randf() * TAU
				st.ronda = home + Vector3(cos(a), 0.0, sin(a)) * rng.randf_range(2.0, r * 0.8)
			if st.has("ronda"):
				dest = st.ronda
				has = Vector2(dest.x - e.position.x, dest.z - e.position.z).length() > 2.0
	if not has:
		return false
	var to := Vector3(dest.x - e.position.x, 0.0, dest.z - e.position.z)
	var want := _avoid_statics(e, w, to.normalized())
	it.move_basis_yaw = 0.0
	it.move = Vector2(want.x, -want.z).limit_length(1.0) * (0.55 if not e.memory.has("rumo") else 0.8)
	it.sprint = false
	it.aim_dir = to.normalized()
	return true


## Ouviu algo (Anexo VIII §321) e não vê ninguém: vai ver o que foi — som de inimigo, ou alto
## demais para ignorar. Chegando lá sem achar nada, esquece.
func _investigate(e: EntityState, w: SimWorld) -> bool:
	if w.sound == null:
		return false
	var h := w.sound.heard(e)
	if h.is_empty():
		return false
	var team := int(h.get("equipe", -1))
	if not (float(h.nivel) >= SoundWorld.LOUD_DB or (team >= 0 and w.hostile(e.team, team))):
		return false
	var to: Vector3 = (h.pos as Vector3) - e.position
	var flat := Vector3(to.x, 0.0, to.z)
	if flat.length() < 3.0:
		e.memory.erase("ouviu")
		e.ai_state.erase("investigando")
		return false
	var dir := flat.normalized()
	var it := e.intent
	it.move_basis_yaw = 0.0
	it.move = Vector2(dir.x, -dir.z) * 0.85
	it.aim_dir = dir
	if not e.ai_state.has("investigando"):
		e.ai_state.investigando = true
		w.bus.record("reacao", e.nome, "%s ouviu %s e foi ver" % [e.nome, SoundProfiles.ROTULO.get(str(h.natureza), str(h.natureza))], {"uid": e.uid, "nivel": h.nivel})
	return true


## Desvio local de pilares e blocos (sem malha de navegação na arena).
func _avoid_statics(e: EntityState, w: SimWorld, want: Vector3) -> Vector3:
	if want.length_squared() < 0.0001:
		return want
	var dir := want.normalized()
	var out := want
	for c in w.statics_near(AABB(e.position - Vector3(6, 4, 6), Vector3(12, 8, 12))):
		var center: Vector3
		var r := 0.0
		if c.tipo == "cilindro":
			center = c.base
			r = float(c.raio)
		else:
			center = c.aabb.get_center()
			r = maxf(c.aabb.size.x, c.aabb.size.z) * 0.5
		var d := Vector3(e.position.x - center.x, 0.0, e.position.z - center.z)
		var gap := d.length() - r - e.radius
		if gap > 2.2 or d.length() < 0.001:
			continue
		var toward := -d.normalized()
		if dir.dot(toward) <= 0.1:
			continue
		var tangent := Vector3(-toward.z, 0.0, toward.x)
		if tangent.dot(dir) < 0.0:
			tangent = -tangent
		var k := clampf(1.0 - gap / 2.2, 0.0, 1.0)
		out += tangent * 1.4 * k - toward * 0.6 * k
	return out


## Alvo: o hostil mais próximo, pesado pelo comportamento e pelas relações da cronologia.
##   explorar — vilão oportunista: prefere quem está mais fraco (inclusive civis)
##   proteger — herói protetor: prefere quem ameaça civis e aliados
##   rival    — rivalidade registrada no universo puxa o alvo (memória de eventos passados)
func _pick_target(e: EntityState, w: SimWorld, perception: float, beh: String = "") -> EntityState:
	var best: EntityState = null
	var bd := INF
	var protect: Array[EntityState] = []
	if beh == "proteger":
		for o in w.entities:
			if o != e and o.is_active() and ("civil" in o.tags) and not w.hostile(o.team, e.team):
				protect.append(o)
	for o in w.entities:
		if o == e or not w.hostile(e.team, o.team) or not o.is_active() or "objeto" in o.tags or "crianca" in o.tags:
			continue                     # criança nunca é alvo de combate (FG-03)
		var d := o.position.distance_to(e.position)
		# Corpo grande enxerga (e é visto) a partir da superfície: um titã de 120 m tem 34 m de raio
		# e, medindo centro a centro, não via ninguém (revisão da Etapa 7, P-339).
		if maxf(0.0, d - (e.radius if e.is_big() else 0.0) - (o.radius if o.is_big() else 0.0)) > perception:
			continue
		var score := d
		if beh == "explorar" and o.props.has("integridade"):
			score *= 0.3 + o.props.num("integridade") / maxf(1.0, o.props.max_value("integridade"))
		if not protect.is_empty():
			var near_c := INF
			for c in protect:
				near_c = minf(near_c, c.position.distance_to(o.position))
			score = score * 0.4 + near_c
		if w.events != null and not e.def_id.is_empty() and w.events.state.relation(e.def_id, o.def_id) == "rival":
			score *= 0.5
		# Revide: quem me feriu por último chama a atenção (heróis "seguram" a ameaça).
		if o.uid == e.last_attacker_uid:
			score *= 0.45
		if score < bd:
			bd = score
			best = o
	return best


## Herói diante da ameaça: decide pela personalidade se enfrenta ou protege os civis.
func _decide_intervention(e: EntityState, w: SimWorld) -> void:
	var pers: Dictionary = e.def.get("personalidade", {})
	var courage := clampf(float(pers.get("coragem", 1.0 - float(pers.get("cautela", 0.4)) * 0.7)), 0.0, 1.0)
	var choice := "combater" if rng.randf() < courage else "proteger"
	e.ai_state.comportamento = choice
	w.bus.record("decisao", e.nome, "%s decide %s" % [e.nome, "enfrentar a ameaça" if choice == "combater" else "proteger os civis"], {"uid": e.uid})


## Civis: fogem da ameaça, correm para abrigos ou pedem ajuda a quem os protege.
func _civilian(e: EntityState, w: SimWorld, dt: float, beh: String) -> void:
	var it := e.intent
	it.channel_held = false
	it.app_held = false
	it.move_basis_yaw = 0.0
	var threat: EntityState = null
	var td := 24.0
	for o in w.entities:
		if o != e and o.is_active() and w.hostile(e.team, o.team) and not "objeto" in o.tags and not "civil" in o.tags:
			var d := o.position.distance_to(e.position)
			if d < td:
				td = d
				threat = o
	var want := Vector3.ZERO
	if beh == "abrigado":
		it.move = Vector2.ZERO
		return
	if threat == null:
		it.move = Vector2.ZERO
		it.sprint = false
		return
	var away := e.position - threat.position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else Vector3.BACK
	var mode := beh
	if mode == "civil":
		mode = "abrigar" if not w.shelters.is_empty() else "pedir_ajuda"
	match mode:
		"abrigar":
			var best := Vector3.INF
			for s in w.shelters:
				if best == Vector3.INF or s.distance_to(e.position) < best.distance_to(e.position):
					best = s
			if best != Vector3.INF:
				var to := best - e.position
				to.y = 0.0
				if to.length() < 1.5:
					e.ai_state.comportamento = "abrigado"
					# Dentro de casa: paredes absorvem boa parte do dano de área.
					e.props.add_modifier({"chave": "resistencia", "op": "somar", "valor": 80.0, "fonte": "abrigo"})
					w.bus.record("reacao", e.nome, "%s se abrigou" % e.nome, {"uid": e.uid})
				want = to.normalized() + away * 0.35
			else:
				want = away
		"pedir_ajuda":
			var hero: EntityState = null
			var hd := 30.0
			for o in w.entities:
				if o != e and o.is_active() and "heroi" in o.tags and not w.hostile(e.team, o.team):
					var d2 := o.position.distance_to(e.position)
					if d2 < hd:
						hd = d2
						hero = o
			if hero != null and hd > 2.5:
				var to2 := hero.position - e.position
				to2.y = 0.0
				want = to2.normalized() * 0.8 + away * 0.5
				if not e.ai_state.has("pediu"):
					e.ai_state.pediu = true
					w.bus.record("reacao", e.nome, "%s pede ajuda a %s" % [e.nome, hero.nome], {"uid": e.uid})
			else:
				want = away
		_:
			want = away
	want = _avoid_statics(e, w, want)
	it.sprint = td < 14.0
	it.move = Vector2(want.x, -want.z).limit_length(1.0)


func _app_with_role(p: PowerInstance, role: String) -> int:
	for i in p.apps.size():
		for s in p.apps[i].get("passos", []):
			var v := str(s.get("verbo", ""))
			if p.verbs.has(v) and str(p.verbs[v].ia.get("papel", "")) == role and p.has_verb(v):
				return i
	return -1


func _reserve_frac(e: EntityState, p: PowerInstance) -> float:
	var k := p.reserve_key()
	var rp := p.reserve_props(e)
	return rp.num(k) / maxf(1.0, rp.max_value(k)) if rp.has(k) else 0.0


func _incoming(e: EntityState, w: SimWorld) -> EnergyMass:
	for m in w.masses:
		if m.removed or m.state != "projetil" or m.owner == e or m.owner.team == e.team:
			continue
		var to := e.center() - m.position
		if to.length() < 9.0 and m.velocity.normalized().dot(to.normalized()) > 0.85:
			return m
	return null


func _decide(e: EntityState, w: SimWorld, target: EntityState, dist: float, aggr: float, caut: float, pac: float, prev: Dictionary) -> Dictionary:
	var p := e.power()
	var integ_frac := e.props.num("integridade") / maxf(1.0, e.props.max_value("integridade"))
	# Canal em andamento continua até o tempo planejado.
	if prev.get("acao", "") in ["carregar", "revestir", "defender", "habilidade"] and float(prev.get("t", 0.0)) > 0.0 and p != null and not p.channel.is_empty():
		return prev
	var threat := _incoming(e, w)
	var options: Array[Dictionary] = []
	if threat != null:
		options.append({"acao": "esquivar", "u": 0.5 + caut * 0.6 + rng.randf() * 0.2})
	if p != null:
		var reserve := _reserve_frac(e, p)
		var held := p.held_mass != null and not p.held_mass.removed
		var carregar := p.verbs_with_role("carregar")
		var fortalecer := p.verbs_with_role("fortalecer")
		var defesa := p.verbs_with_role("defesa_area")
		var explosao: Array[String] = []
		for v in p.verbs_with_role("explosao"):
			if not p.verbs[v].ia.has("quando"):
				explosao.append(v)
		var has_primary := not str(p.def.get("verbo_primario", "")).is_empty()
		if held and has_primary and dist < 40.0:
			var want := lerpf(15.0, 90.0, pac) * p.intensity
			var ready := p.held_mass.amount >= want or reserve < 0.08
			options.append({"acao": "disparar", "u": (0.95 if ready else 0.25) + aggr * 0.2})
		var ranged_cap := not p.verbs_with_role("ataque_distancia").is_empty() and has_primary
		if not held and not carregar.is_empty() and reserve > 0.2 and ((ranged_cap and dist > 3.5) or (not explosao.is_empty() and dist < 7.0)):
			options.append({"acao": "carregar", "verbo": carregar[0], "t": lerpf(0.35, 1.3, pac) * rng.randf_range(0.7, 1.2), "u": 0.55 + aggr * 0.25 + reserve * 0.2})
		if not fortalecer.is_empty() and dist < 7.0 and e.props.num("revestimento") < 25.0 and reserve > 0.35:
			options.append({"acao": "revestir", "verbo": fortalecer[0], "t": rng.randf_range(0.4, 0.8), "u": 0.45 + aggr * 0.35})
		var def_app := _app_with_role(p, "defesa_area")
		if def_app >= 0 and threat != null and caut > 0.4 and reserve > 0.25:
			options.append({"acao": "defender", "slot": def_app, "t": rng.randf_range(0.2, 0.4), "u": 0.62 + caut * 0.4})
		if not explosao.is_empty():
			var near := 0
			for m in w.masses_of(p, ["ancorada", "projetil", "na_mao"]):
				if m.position.distance_to(target.center()) < 3.5:
					near += 1
			if near > 0 or (e.props.num("revestimento") > 40.0 and dist < 3.5):
				options.append({"acao": "detonar", "verbo": explosao[0], "u": 0.8 + aggr * 0.2})
	if p != null:
		_generic_options(e, w, p, target, dist, aggr, caut, integ_frac, options)
	# Vários poderes (Anomalia, copiados, de itens): os verbos dos outros também concorrem;
	# escolher um deles troca o poder ativo antes de usar.
	for pi in e.powers.size():
		if pi == e.active_power or e.powers[pi].item_uid != "":
			continue
		var before := options.size()
		_generic_options(e, w, e.powers[pi], target, dist, aggr, caut, integ_frac, options)
		for k in range(before, options.size()):
			options[k].poder = pi
			options[k].u = float(options[k].u) - 0.05     # trocar custa um instante
	# Alcance do golpe: o de gente, ou o do golpe natural mais curto do corpo (Etapa 7).
	var nat_reach := _natural_reach(e)
	if dist < (2.6 if nat_reach <= 0.0 else nat_reach + 0.3):
		options.append({"acao": "golpear", "u": 0.6 + aggr * 0.5})
	options.append({"acao": "posicionar", "u": 0.3})
	if integ_frac < 0.25 and caut > 0.5:
		options.append({"acao": "recuar", "u": 0.7 + caut * 0.3})
	var best: Dictionary = options[0]
	for o in options:
		if float(o.u) > float(best.u):
			best = o
	best = best.duplicate()
	best.inicio = true
	if best.get("acao", "") == "habilidade":
		var cds: Dictionary = e.ai_state.get("recarga", {})
		cds[str(best.get("cd", best.verbo))] = w.clock.time + float(best.recarga)
		e.ai_state.recarga = cds
	if not best.has("t"):
		best.t = 0.25
	# Distância preferida: corpo a corpo sem poder de distância (ou revestido), média com ele.
	var ranged := p != null and not p.verbs_with_role("ataque_distancia").is_empty() and not str(p.def.get("verbo_primario", "")).is_empty()
	best.dist_pref = 1.6 if (not ranged or e.props.num("revestimento") > 30.0) else lerpf(6.0, 13.0, caut)
	if not ranged and p != null:
		var mid := _preferred_from_hints(p)
		if mid > 0.0:
			best.dist_pref = lerpf(mid * 0.8, mid * 1.1, caut)
	if nat_reach > 0.0 and float(best.dist_pref) <= 1.7:
		best.dist_pref = nat_reach * 0.9 - 1.0     # fica onde a mordida alcança
	best.lado = -1.0 if rng.randf() < 0.5 else 1.0
	return best


## Até que distância (entre superfícies, como a IA mede) o golpe natural mais curto alcança. 0 = corpo de gente.
## Em que parte do titã mirar: o ponto fraco inteiro mais próximo; sem ponto fraco, a parte inteira
## mais próxima; tudo quebrado, o peito.
func _titan_aim(e: EntityState, t: EntityState) -> Vector3:
	var state: Dictionary = t.memory.get("tita_partes", {})
	var best := t.center()
	var bs := INF
	for p in t.def.get("tita", {}).get("partes", []):
		if float(state.get(str(p.id), 0.0)) <= 0.0:
			continue
		var wp := CombatResolver.titan_part_position(t, p)
		var sc := wp.distance_to(e.center()) * (0.5 if bool(p.get("fraco", false)) else 1.0)
		if sc < bs:
			bs = sc
			best = wp
	return best


func _natural_reach(e: EntityState) -> float:
	if e.natural.is_empty():
		return 0.0
	var a := 1.0e9
	for g in e.natural:
		a = minf(a, float(g.get("alcance", 1.0)))
	return a * clampf(e.height / 1.8, 0.7, 6.0) + minf(e.radius, 0.6) + 0.38


func _execute(e: EntityState, w: SimWorld, target: EntityState, dist: float, plan: Dictionary, dt: float) -> void:
	var it := e.intent
	var p := e.power()
	var to := target.position - e.position
	to.y = 0.0
	var fwd := to.normalized() if to.length() > 0.01 else Vector3.FORWARD
	var side := fwd.cross(Vector3.UP) * float(plan.get("lado", 1.0))
	var want := Vector3.ZERO
	var pref := float(plan.get("dist_pref", 8.0))
	if dist > pref + 1.0:
		want = fwd
	elif dist < pref - 1.5:
		want = -fwd * 0.8
	want += side * 0.45
	it.sprint = dist > pref + 8.0
	var first := bool(plan.get("inicio", false))
	plan.inicio = false
	plan.t = float(plan.get("t", 0.0)) - dt
	it.channel_held = false
	it.app_held = false
	match str(plan.get("acao", "")):
		"esquivar":
			if first:
				it.dash_pressed = true
			want = side * 1.0
		"carregar", "revestir":
			if first and p != null:
				it.select_verb = str(plan.verbo)
				it.channel_pressed = true
			it.channel_held = float(plan.t) > 0.0
			if not it.channel_held:
				plan.t = 0.0
		"disparar":
			if first:
				it.primary_pressed = true
		"defender":
			if first and p != null:
				it.app_slot = int(plan.slot)
				it.app_pressed = true
			it.app_held = float(plan.t) > 0.0
			it.aim_point = e.center() + fwd * 3.5
		"detonar":
			if first and p != null:
				it.select_verb = str(plan.verbo)
				it.channel_pressed = true
		"habilidade":
			if first and plan.has("poder") and int(plan.poder) != e.active_power:
				it.select_power = int(plan.poder)
			if first and p != null:
				it.select_verb = str(plan.verbo)
				it.channel_pressed = true
			plan.segurar = float(plan.get("segurar", 0.0)) - dt
			it.channel_held = float(plan.segurar) > 0.0
			if not it.channel_held:
				plan.t = 0.0
			match str(plan.get("alvo", "inimigo")):
				"proprio":
					it.aim_point = e.center() + fwd * 2.0
				"ponto":
					it.aim_point = target.center() - fwd * 2.2
				"objeto_ou_inimigo":
					if first and plan.has("objeto"):
						it.aim_point = plan.objeto
			if it.aim_point.distance_to(e.socket("mao_d")) > 0.05:
				it.aim_dir = (it.aim_point - e.socket("mao_d")).normalized()
		"golpear":
			if first or e.strike_timer < CombatResolver.STRIKE_TIME * 0.35:
				it.primary_pressed = true
			want = fwd * 0.4
		"recuar":
			want = -fwd + side * 0.5
			it.sprint = true
		_:
			pass
	want = _avoid_statics(e, w, want)
	if e.strike_timer > 0.0:
		want *= 0.3
	it.move = Vector2(want.x, -want.z).limit_length(1.0)
	# Pula às vezes quando o alvo está no ar ou para variar.
	if target.position.y - e.position.y > 1.5 and e.on_ground and rng.randf() < 0.05:
		it.jump_pressed = true
		it.jump_held = true
	else:
		it.jump_held = false


## Camada genérica: transforma as dicas "ia" dos verbos em opções de utilidade.
func _generic_options(e: EntityState, w: SimWorld, p: PowerInstance, target: EntityState, dist: float,
		aggr: float, caut: float, integ_frac: float, options: Array[Dictionary]) -> void:
	var cds: Dictionary = e.ai_state.get("recarga", {})
	var reserve_key := p.reserve_key()
	var rprops := p.reserve_props(e)
	var reserve := rprops.num(reserve_key) if rprops.has(reserve_key) else 0.0
	var has_charge := not p.verbs_with_role("carregar").is_empty()
	var primary := str(p.def.get("verbo_primario", ""))
	var since_hit := w.clock.time - e.last_damage_time
	for v in p.verb_order:
		if not p.has_verb(v):
			continue
		var ia: Dictionary = p.verbs[v].ia
		var role := str(ia.get("papel", ""))
		if not UTIL.has(role):
			continue
		# Regras clássicas já cuidam destes casos.
		if role == "ataque_distancia" and has_charge and v == primary:
			continue
		if role == "explosao" and not ia.has("quando"):
			continue
		if role == "defesa_area" and not ia.has("alcance"):
			continue
		if float(cds.get("%s/%s" % [p.def.get("id", ""), v], -1.0)) > w.clock.time:
			continue
		var rng_a: Array = ia.get("alcance", [0.0, 40.0])
		if rng_a.size() >= 2 and (dist < float(rng_a[0]) or dist > float(rng_a[1])):
			continue
		var cost := float(p.param(v, {}, "custo", 0.0))
		if cost > 0.0 and reserve < cost * 1.1:
			continue
		var u := float(UTIL[role]) * float(ia.get("peso", 1.0))
		match str(ia.get("quando", "")):
			"ferido":
				if integ_frac > 0.6:
					continue
				u += (0.6 - integ_frac) * 0.8
			"ferido_recente":
				if integ_frac > 0.7 or since_hit > 2.5:
					continue
			"perto":
				if dist > 5.0:
					continue
			"longe":
				if dist < 9.0:
					continue
			"sem_copia":
				if e.powers.size() > 1 or target.power() == null:
					continue
			"sem_portal":
				if w.effects.pending_portal.has(e.uid):
					continue
				var has_pair := false
				for pp in w.effects.portals:
					if pp.dono == e:
						has_pair = true
				if has_pair:
					continue
			"portal_pendente":
				if not w.effects.pending_portal.has(e.uid):
					continue
				u += 0.4
			"invocados_perto":
				var n := 0
				for s0 in w.effects.summons_of(e):
					if s0.center().distance_to(target.center()) < 4.0:
						n += 1
				if n == 0:
					continue
				u += 0.1 * n
		var rec := rng.randf_range(1.4, 3.2) * (1.4 - aggr * 0.6)
		match role:
			"cura":
				if integ_frac > 0.75 and str(ia.get("quando", "")) == "":
					continue
			"transformar":
				var forma := str(p.param(v, {}, "forma", ""))
				if forma == e.form:
					continue
				rec = rng.randf_range(6.0, 10.0)
			"invocar":
				if w.effects.summons_of(e).size() >= int(p.param(v, {}, "max_ativas", 3)):
					continue
				rec = rng.randf_range(4.0, 7.0)
			"potencializar", "mobilidade":
				rec = maxf(rec, float(p.param(v, {}, "duracao", 2.0)) + 0.5)
			"controle_area":
				rec = maxf(rec, float(p.param(v, {}, "duracao", 1.0)) * 0.8)
				u += aggr * 0.15
			"investida", "dreno", "ataque_distancia", "agarrar":
				u += aggr * 0.2
		u += rng.randf_range(-0.12, 0.12) - caut * 0.05
		var opt := {"acao": "habilidade", "verbo": v, "cd": "%s/%s" % [p.def.get("id", ""), v], "u": u, "recarga": rec,
			"segurar": float(ia.get("segurar", 0.0)), "alvo": str(ia.get("alvo", "inimigo"))}
		opt.t = maxf(0.25, float(opt.segurar) + 0.05)
		if opt.alvo == "objeto_ou_inimigo":
			var obj := _loose_object_near(e, w, float(rng_a[1]) if rng_a.size() >= 2 else 14.0)
			if obj != null:
				opt.objeto = obj.center()
		options.append(opt)


func _loose_object_near(e: EntityState, w: SimWorld, reach: float) -> EntityState:
	var best: EntityState = null
	var bd := reach
	for o in w.entities:
		if not "solto" in o.tags or o.held_by_uid != 0 or o.state == "morto":
			continue
		var d := o.position.distance_to(e.position)
		if d < bd:
			bd = d
			best = o
	return best


## Distância de combate sugerida pelos alcances dos verbos ofensivos (0 = sem dica).
func _preferred_from_hints(p: PowerInstance) -> float:
	var total := 0.0
	var n := 0
	for v in p.verb_order:
		var ia: Dictionary = p.verbs[v].ia
		if not str(ia.get("papel", "")) in ["ataque_distancia", "controle_area", "agarrar"] or not ia.has("alcance"):
			continue
		var a: Array = ia.alcance
		total += (float(a[0]) + float(a[1])) * 0.5
		n += 1
	return clampf(total / n, 1.6, 14.0) if n > 0 else 0.0


## Itens no combate (mesmas regras do jogador): ferido, usa o que cura que estiver carregando.
func _item_tactics(e: EntityState, w: SimWorld) -> void:
	if w.items == null:
		return
	var hp := e.props.num("integridade") / maxf(1.0, e.props.max_value("integridade"))
	if hp >= 0.35 or w.clock.time - float(e.ai_state.get("ultimo_item", -99.0)) < 3.0:
		return
	for it in w.items.carried_by(e):
		var heals := false
		for a in it.def.get("ao_consumir", []):
			if str(a.get("acao", "")) == "curar":
				heals = true
		if not heals:
			continue
		if it.estado != "mao":
			if not w.items.hold(e, it).is_empty():
				continue
		e.ai_state.ultimo_item = w.clock.time
		var err := w.items.use(e, it)
		if err.is_empty():
			w.bus.record("item", e.nome, "%s usou %s no meio da luta" % [e.nome, it.nome()], {"item": it.uid})
		return

