class_name NpcLife
extends RefCounted
## Vida própria dos NPCs (cap. 32, parte IV). Uma camada acima da IA de combate, só para quem tem
## "vida" na definição: objetivos individuais → atividade (treinar, descansar, buscar item,
## explorar, procurar mestre, proteger) → as MESMAS intenções do jogador (andar, pegar, golpear) e
## os mesmos sistemas (itens, evolução). Sem onisciência: o NPC só sabe dos itens e lugares que
## viu. Quando há ameaça, a IA de combate assume. Cronologia individual e versões comparáveis.
##
## "vida": {
##   "objetivos": [{"tipo": "ficar_mais_forte"|"dominar_poder"|"encontrar_artefato"|"encontrar_mentor"|
##                  "proteger"|"explorar"|"sobreviver"|"superar", "prioridade": 0..1, ...}],
##   "personalidade": {"disciplina", "curiosidade", "ambicao", "independencia", "disposicao_ensinar"} (0..1),
##   "percepcao": 30, "mestre": "<id da definição>" (opcional)
## }

const GOALS := ["ficar_mais_forte", "dominar_poder", "encontrar_artefato", "encontrar_mentor", "proteger", "explorar", "sobreviver", "superar"]
const THINK_EVERY := 1.0
const CHRONICLE_MAX := 400
const VERSION_KEYS := ["forca", "integridade_max", "resistencia", "energia_max", "velocidade", "tecnica"]

var w: SimWorld
var rng := RandomNumberGenerator.new()
var _tracked: Array[EntityState] = []


func _init(world: SimWorld) -> void:
	w = world
	rng.seed = 4242
	w.entity_added.connect(_on_added)
	w.entity_removed.connect(func(e: EntityState) -> void: _tracked.erase(e))
	w.bus.defeated.connect(_on_defeated)
	w.bus.struck.connect(_on_struck)
	w.items.changed.connect(_on_item_changed)


static func spec_of(e: EntityState) -> Dictionary:
	var d: Dictionary = e.base_def if not e.base_def.is_empty() else e.def
	return d.get("vida", {})


func _on_added(e: EntityState) -> void:
	if spec_of(e).is_empty() or e.memory.has("item_uid"):
		return
	if e.life.is_empty():
		e.life = {"conhecido": {"itens": {}, "lugares": {}}, "cronica": [], "versoes": [], "objetivo": "", "mestre": str(spec_of(e).get("mestre", "")),
			"visitados": [], "atividade": {}}
	if not e in _tracked:
		_tracked.append(e)


func restore(e: EntityState, d: Dictionary) -> void:
	if d.is_empty():
		return
	e.life = d.duplicate(true)
	if not e in _tracked:
		_tracked.append(e)


func to_dict(e: EntityState) -> Dictionary:
	return e.life.duplicate(true)


func minutes_per_second() -> float:
	if w.life_minutes_per_second >= 0.0:
		return w.life_minutes_per_second          # Meu Universo: a vida de perto segue a escala do tempo
	return float(w.rules.get("vida", {}).get("minutos_por_segundo", 1.0))


# ------------------------------------------------------------------ cronologia e versões

func chronicle(e: EntityState, kind: String, text: String, data: Dictionary = {}) -> void:
	if e.life.is_empty():
		return
	var entry := {"t": snappedf(w.clock.time, 0.01), "tipo": kind, "texto": text}
	entry.merge(data)
	(e.life.cronica as Array).append(entry)
	while (e.life.cronica as Array).size() > CHRONICLE_MAX:
		(e.life.cronica as Array).pop_front()


## Fotografia do personagem para comparar depois (seção 32).
func snapshot_version(e: EntityState, reason: String) -> void:
	if e.life.is_empty():
		return
	var props := {}
	for k in VERSION_KEYS:
		if e.props.has(k):
			props[k] = snappedf(e.props.num(k), 0.01)
	var pw := []
	for p in e.powers:
		if p.item_uid.is_empty():
			pw.append(str(p.def.get("id", "")))
	(e.life.versoes as Array).append({"t": snappedf(w.clock.time, 0.01), "motivo": reason, "props": props, "poderes": pw,
		"maestria": e.evo.get("maestria", {}).duplicate()})
	while (e.life.versoes as Array).size() > 50:
		(e.life.versoes as Array).pop_front()


## Diferença entre uma versão anterior e agora: {chave: [antes, agora]}.
func compare(e: EntityState, version_index: int) -> Dictionary:
	var vs: Array = e.life.get("versoes", [])
	if version_index < 0 or version_index >= vs.size():
		return {}
	var old: Dictionary = vs[version_index].props
	var out := {}
	for k in VERSION_KEYS:
		if e.props.has(k) or old.has(k):
			out[k] = [float(old.get(k, 0.0)), snappedf(e.props.num(k) if e.props.has(k) else 0.0, 0.01)]
	return out


func _on_defeated(t: EntityState, src: EntityState) -> void:
	if not t.life.is_empty():
		chronicle(t, "derrota", "%s foi derrotado%s" % [t.nome, (" por " + src.nome) if src != null else ""])
	if src != null and src != t and not src.life.is_empty():
		chronicle(src, "vitoria", "%s venceu %s" % [src.nome, t.nome])
		snapshot_version(src, "vitória sobre " + t.nome)


func _on_item_changed(it: ItemInstance, from: String, to: String) -> void:
	var who := it.portador
	if who != null and not who.life.is_empty() and from == "mundo" and to in ["mao", "inventario", "equipado"]:
		var cats: Array = it.def.get("categorias", [])
		chronicle(who, "artefato" if "artefato" in cats else "item", "%s pegou %s" % [who.nome, it.nome()], {"item": it.uid})
	if to == "equipado" and who != null and not who.life.is_empty():
		chronicle(who, "item", "%s equipou %s" % [who.nome, it.nome()], {"item": it.uid})


## Aprender observando (seção 29): ver um golpe de quem tem mais técnica ensina técnica marcial —
## nunca o poder de quem golpeia.
func _on_struck(a: EntityState, _t: EntityState, _force: float) -> void:
	if not a.props.has("tecnica") or a.props.num("tecnica") <= 0.0:
		return
	for o in _tracked:
		if o == a or not o.is_active() or not o.props.has("tecnica"):
			continue
		if o.props.num("tecnica") >= a.props.num("tecnica"):
			continue
		if o.position.distance_to(a.position) > float(spec_of(o).get("percepcao", 30.0)):
			continue
		var d := w.evolution.grow(o, "tecnica", 0.15 * (1.0 - o.props.num("tecnica") / maxf(1.0, a.props.num("tecnica"))), "observou " + a.nome, false)
		if d > 0.0 and not o.life.get("observou", {}).has(a.def_id):
			var obs: Dictionary = o.life.get("observou", {})
			obs[a.def_id] = true
			o.life.observou = obs
			chronicle(o, "aprendizado", "%s aprendeu observando %s lutar" % [o.nome, a.nome])


# ------------------------------------------------------------------ decisão

## Há ameaça perto? Então quem decide é a IA de combate.
func threat(e: EntityState) -> EntityState:
	var per := float(spec_of(e).get("percepcao", 30.0)) * 0.6
	var best: EntityState = null
	var bd := per
	for o in w.entities:
		if o == e or not o.is_active() or "objeto" in o.tags or not w.hostile(e.team, o.team):
			continue
		var d := o.position.distance_to(e.position)
		if d < bd:
			bd = d
			best = o
	return best


func wants_control(e: EntityState) -> bool:
	if e.life.is_empty() or not e.is_active():
		return false
	if str(e.ai_state.get("comportamento", "")) != "":
		return false                 # um acontecimento mandou reagir: a IA de combate cuida
	if w.sound != null and not w.sound.heard(e, SoundWorld.LOUD_DB).is_empty():
		return false                 # ouviu algo alto (luta, explosão): sai da rotina para ver
	# Olhar em volta custa: a cada ~0,3 s por NPC, escalonado (o resultado fica no cache de memória).
	if w.clock.time >= float(e.memory.get("_vida_olhar", -1.0)):
		e.memory["_vida_olhar"] = w.clock.time + 0.25 + rng.randf() * 0.1
		e.memory["_vida_livre"] = threat(e) == null
	return bool(e.memory.get("_vida_livre", true))


func update(e: EntityState, dt: float) -> void:
	w.ai._item_tactics(e, w)          # ferido: usa o que cura (mesma regra da luta)
	var st: Dictionary = e.life
	st.pensar = float(st.get("pensar", rng.randf_range(0.0, THINK_EVERY))) - dt
	if st.pensar <= 0.0 or str((st.atividade as Dictionary).get("tipo", "")).is_empty():
		st.pensar = THINK_EVERY
		_perceive(e)                  # percebe quando pensa (uma vez por segundo), não a cada quadro
		var act := _choose(e)
		if str(act.get("tipo", "")) != str(st.atividade.get("tipo", "")) or act.get("alvo") != st.atividade.get("alvo"):
			_end_activity(e)
			st.atividade = act
			st.atividade.inicio = w.clock.time
			st.atividade.minutos = 0.0
	_perform(e, st.atividade, dt)


## Percepção sem onisciência: itens e lugares de treino dentro do alcance de visão.
func _perceive(e: EntityState) -> void:
	var per := float(spec_of(e).get("percepcao", 30.0))
	var known: Dictionary = e.life.conhecido
	for uid in w.items.items:
		var it: ItemInstance = w.items.items[uid]
		if it.estado != "mundo" or it.entidade == null:
			if known.itens.has(uid) and it.estado != "mundo":
				known.itens.erase(uid)   # alguém pegou: o NPC vê que sumiu do lugar (se estiver perto)
			continue
		var d := it.entidade.position.distance_to(e.position)
		if d > per:
			continue
		var pos := it.entidade.position
		if not known.itens.has(uid):
			known.itens[uid] = {"def": it.def_id, "pos": [pos.x, pos.y, pos.z], "cats": it.def.get("categorias", []), "t": w.clock.time}
		else:
			known.itens[uid].pos = [pos.x, pos.y, pos.z]
		if it.def.has("treino"):
			known.lugares[uid] = {"atividade": str(it.def.treino.get("atividade", "")), "pos": [pos.x, pos.y, pos.z]}


func _goals(e: EntityState) -> Array:
	return spec_of(e).get("objetivos", [])


func _has_goal(e: EntityState, kind: String) -> Dictionary:
	for g in _goals(e):
		if str(g.get("tipo", "")) == kind:
			return g
	return {}


## Escolhe a atividade por utilidade: necessidades primeiro, depois os objetivos e a personalidade.
func _choose(e: EntityState) -> Dictionary:
	var pers: Dictionary = spec_of(e).get("personalidade", {})
	var options: Array = []
	var fatigue := e.props.num("fadiga") if e.props.has("fadiga") else 0.0
	var hp := e.props.num("integridade") / maxf(1.0, e.props.max_value("integridade"))
	options.append({"tipo": "descansar", "u": clampf((fatigue - 55.0) / 45.0, 0.0, 1.0) * 1.2 + (0.6 if hp < 0.4 else 0.0)})
	# Item que serve: arma (se mãos vazias), artefato (se é objetivo), cura (se ferido).
	var want_item := _wanted_item(e, hp)
	if not want_item.is_empty():
		options.append({"tipo": "buscar_item", "alvo": want_item.uid, "u": float(want_item.u)})
	var strong := _has_goal(e, "ficar_mais_forte")
	if not strong.is_empty() and fatigue < 85.0:
		var place := _known_place(e, "musculacao")
		options.append({"tipo": "treinar", "atividade": "musculacao", "alvo": place, "u": 0.55 * float(strong.get("prioridade", 1.0)) * (0.7 + float(pers.get("disciplina", 0.6)) * 0.5)})
	var master := _has_goal(e, "dominar_poder")
	if not master.is_empty() and fatigue < 85.0:
		var cur := w.evolution.mastery(e, str(master.get("poder", "")))
		if cur < float(master.get("maestria", 60.0)):
			var place2 := _known_place(e, "controle_energetico")
			options.append({"tipo": "treinar", "atividade": "controle_energetico", "alvo": place2, "u": 0.5 * float(master.get("prioridade", 1.0))})
	var mentor_goal := _has_goal(e, "encontrar_mentor")
	if (not mentor_goal.is_empty() or not str(e.life.get("mestre", "")).is_empty()) and fatigue < 85.0:
		var m := _find_mentor(e)
		if m != null:
			# Treinar com quem sabe mais serve também a "ficar mais forte".
			var pm := float(mentor_goal.get("prioridade", 0.5)) + 0.5 * float(strong.get("prioridade", 0.0))
			options.append({"tipo": "treinar_com_mestre", "alvo": m.uid, "u": minf(1.0, 0.66 * pm)})
	var protect := _has_goal(e, "proteger")
	if not protect.is_empty():
		var who := _find_protected(e, protect)
		if who != null and who.position.distance_to(e.position) > 6.0:
			options.append({"tipo": "proteger", "alvo": who.uid, "u": 0.9 * float(protect.get("prioridade", 1.0))})
	# Quem segue alguém (recrutado no universo) fica por perto dele; ao lado, vive a própria vida.
	if e.memory.has("segue_uid"):
		var lead := w.find(int(e.memory.segue_uid))
		if lead != null and lead.is_active() and lead.position.distance_to(e.position) > 7.0:
			options.append({"tipo": "proteger", "alvo": lead.uid, "u": 1.4})
	var explore := 0.15 + float(pers.get("curiosidade", 0.4)) * 0.3
	if not _has_goal(e, "explorar").is_empty() or not _has_goal(e, "encontrar_artefato").is_empty():
		explore += 0.25
	options.append({"tipo": "explorar", "u": explore})
	var best: Dictionary = options[0]
	for o in options:
		if float(o.u) > float(best.u):
			best = o
	return best


func _wanted_item(e: EntityState, hp: float) -> Dictionary:
	var best := {}
	var art := _has_goal(e, "encontrar_artefato")
	for uid in e.life.conhecido.itens:
		var k: Dictionary = e.life.conhecido.itens[uid]
		var it := w.items.get_item(str(uid))
		if it == null or it.estado != "mundo" or not w.items.allowed(e, it):
			continue
		var cats: Array = k.get("cats", [])
		var u := 0.0
		if "arma" in cats and w.items.in_hand(e, "mao_d") == null and it.props.has("dano"):
			u = 0.7
		if "artefato" in cats and not art.is_empty():
			u = maxf(u, 0.95 * float(art.get("prioridade", 1.0)))
		if hp < 0.5 and not it.def.get("ao_consumir", []).is_empty():
			u = maxf(u, 0.85)
		if "treino" in cats or it.def.has("treino"):
			u = 0.0
		if w.items.carried_mass(e) + w.items.total_mass(it) > ItemSystem.carry_limit(e):
			u = 0.0
		if u > float(best.get("u", 0.0)):
			best = {"uid": str(uid), "u": u}
	return best


func _known_place(e: EntityState, activity: String) -> String:
	var best := ""
	var bd := INF
	for uid in e.life.conhecido.lugares:
		var pl: Dictionary = e.life.conhecido.lugares[uid]
		if str(pl.atividade) != activity:
			continue
		var d := SimWorld._v(pl.pos).distance_to(e.position)
		if d < bd:
			bd = d
			best = str(uid)
	return best


## Mestre: o definido, ou alguém visto que domina mais um poder que eu tenho (ou tem mais técnica).
func _find_mentor(e: EntityState) -> EntityState:
	var fixed := str(e.life.get("mestre", ""))
	var per := float(spec_of(e).get("percepcao", 30.0))
	# Recusa vale por um dia de vida (24 h); depois o aprendiz pode tentar de novo.
	var refused: Dictionary = e.life.get("recusado_por", {})
	for o in w.entities:
		if o == e or not o.is_active() or "objeto" in o.tags or w.hostile(e.team, o.team):
			continue
		if refused.has(o.def_id) and w.clock.time < float(refused[o.def_id]):
			continue
		if not fixed.is_empty():
			if o.def_id == fixed:
				return o
			continue
		if o.position.distance_to(e.position) > per:
			continue
		if _better_at_something(o, e):
			return o
	return null


func _better_at_something(m: EntityState, e: EntityState) -> bool:
	if m.props.has("tecnica") and e.props.has("tecnica") and m.props.num("tecnica") > e.props.num("tecnica") + 10.0:
		return true
	for p in e.powers:
		var pid := str(p.def.get("id", ""))
		if w.evolution.mastery(m, pid) > w.evolution.mastery(e, pid) + 10.0:
			return true
	return false


func _find_protected(e: EntityState, g: Dictionary) -> EntityState:
	for o in w.entities:
		if o == e or not o.is_active():
			continue
		if (g.has("entidade") and o.def_id == str(g.entidade)) or (g.has("tag") and str(g.tag) in o.tags):
			return o
	return null


# ------------------------------------------------------------------ execução (mesmas intenções do jogador)

func _go_to(e: EntityState, target: Vector3, arrive: float) -> bool:
	var to := target - e.position
	to.y = 0.0
	var it := e.intent
	it.move_basis_yaw = 0.0
	if to.length() <= arrive:
		it.move = Vector2.ZERO
		it.sprint = false
		return true
	var want := w.ai._avoid_statics(e, w, to.normalized())
	it.move = Vector2(want.x, -want.z).limit_length(1.0)
	it.sprint = to.length() > 12.0
	return false


func _perform(e: EntityState, act: Dictionary, dt: float) -> void:
	var it := e.intent
	it.channel_held = false
	match str(act.get("tipo", "")):
		"descansar":
			it.move = Vector2.ZERO
			_session(e, act, "descanso", dt)
		"treinar":
			var place: Variant = null
			if not str(act.get("alvo", "")).is_empty():
				var pl: Dictionary = e.life.conhecido.lugares.get(str(act.alvo), {})
				if not pl.is_empty():
					place = SimWorld._v(pl.pos)
			if place != null and not _go_to(e, place as Vector3, 1.6):
				return
			it.move = Vector2.ZERO
			if place != null:
				var f := (place as Vector3) - e.position
				f.y = 0.0
				if f.length() > 0.05:
					it.aim_dir = f.normalized()
					e.facing = f.normalized()
				# Visível: golpeia o saco de vez em quando (o golpe é o mesmo do combate).
				if str(act.atividade) == "musculacao" and rng.randf() < dt * 0.9:
					it.primary_pressed = true
			_session(e, act, str(act.atividade), dt)
		"treinar_com_mestre":
			var m := w.find(int(act.get("alvo", 0)))
			if m == null:
				act.tipo = ""
				return
			if not _go_to(e, m.position, 2.5):
				return
			it.move = Vector2.ZERO
			_with_mentor(e, m, act, dt)
		"buscar_item":
			var item := w.items.get_item(str(act.get("alvo", "")))
			if item == null or item.estado != "mundo" or item.entidade == null:
				act.tipo = ""
				return
			if _go_to(e, item.entidade.position, ItemSystem.reach(e, item) * 0.8):
				var err := w.items.pick_up(e, item)
				if err.is_empty():
					_after_pick(e, item)
				else:
					e.life.conhecido.itens.erase(item.uid)
				act.tipo = ""
		"proteger":
			var who := w.find(int(act.get("alvo", 0)))
			if who != null:
				_go_to(e, who.position, 4.0)
		"explorar":
			var dest: Variant = act.get("destino")
			if dest == null:
				var a := rng.randf() * TAU
				var r := rng.randf_range(8.0, 22.0)
				var c: Vector3 = e.position + Vector3(cos(a), 0, sin(a)) * r
				var lim := float(w.rules.get("arena_raio", 45.0)) * 0.9
				c.x = clampf(c.x, -lim, lim)
				c.z = clampf(c.z, -lim, lim)
				act.destino = [c.x, 0.0, c.z]
				dest = act.destino
			if _go_to(e, SimWorld._v(dest), 1.5):
				act.erase("destino")
		_:
			it.move = Vector2.ZERO


## Item pego: arma vai para a mão direita; equipável é vestido; consumível de cura é usado se ferido.
func _after_pick(e: EntityState, item: ItemInstance) -> void:
	if item.def.has("equipavel") and not item.def.has("escudo") and not item.props.has("dano"):
		w.items.equip(e, item)
	elif item.props.has("dano") and item.mao != "mao_d":
		var other := w.items.in_hand(e, "mao_d")
		if other != null and other != item:
			w.items.stow(e, other)
		item.mao = "mao_d"
	var hp := e.props.num("integridade") / maxf(1.0, e.props.max_value("integridade"))
	if hp < 0.5 and not item.def.get("ao_consumir", []).is_empty():
		w.items.use(e, item)


## Treino como sessão: tempo de vida passa em "minutos por segundo" e o EvolutionSystem calcula.
func _session(e: EntityState, act: Dictionary, activity: String, dt: float) -> void:
	var minutes := dt * minutes_per_second()
	act.minutos = float(act.get("minutos", 0.0)) + minutes
	act.pendente = float(act.get("pendente", 0.0)) + minutes
	if float(act.pendente) >= 10.0:          # acumula 10 min de vida antes de calcular
		var h := float(act.pendente) / 60.0
		act.pendente = 0.0
		_add_gains(act, w.evolution.train(e, activity, h, 1.0, true))


## Soma o que a sessão rendeu (para a crônica resumir quando a atividade termina).
func _add_gains(act: Dictionary, r: Dictionary) -> void:
	var g: Dictionary = act.get("ganhos", {})
	for k in r.get("ganhos", {}):
		g[k] = float(g.get(k, 0.0)) + float(r.ganhos[k])
	for pid in r.get("maestria", {}):
		g["maestria"] = float(g.get("maestria", 0.0)) + float(r.maestria[pid])
	act.ganhos = g


func _with_mentor(e: EntityState, m: EntityState, act: Dictionary, dt: float) -> void:
	if not act.has("aceito"):
		# O mestre pode recusar; o aprendiz independente pode não querer.
		var mp: Dictionary = spec_of(m).get("personalidade", m.def.get("personalidade", {}))
		var will := float(mp.get("disposicao_ensinar", 0.8))
		act.aceito = rng.randf() < will
		if not act.aceito:
			var refused: Dictionary = e.life.get("recusado_por", {})
			refused[m.def_id] = w.clock.time + 24.0 * 60.0 / maxf(0.001, minutes_per_second())
			e.life.recusado_por = refused
			chronicle(e, "mestre", "%s recusou ensinar %s" % [m.nome, e.nome])
			act.tipo = ""
			return
		if str(e.life.get("mestre", "")) != m.def_id:
			e.life.mestre = m.def_id
			chronicle(e, "mestre", "%s passou a treinar com %s" % [e.nome, m.nome])
	var minutes := dt * minutes_per_second()
	act.minutos = float(act.get("minutos", 0.0)) + minutes
	act.pendente = float(act.get("pendente", 0.0)) + minutes
	if float(act.pendente) < 10.0:
		return
	var h := float(act.pendente) / 60.0
	act.pendente = 0.0
	# Com mestre rende mais; maestria só nos poderes que o aprendiz JÁ tem.
	_add_gains(act, w.evolution.train(e, "combate_alvos", h * 1.5, 1.0, true))
	if m.props.has("tecnica") and e.props.has("tecnica") and m.props.num("tecnica") > e.props.num("tecnica"):
		w.evolution.grow(e, "tecnica", h * 2.0 * (1.0 - e.props.num("tecnica") / maxf(1.0, m.props.num("tecnica"))), "treino com " + m.nome, false)
	for p in e.powers:
		var pid := str(p.def.get("id", ""))
		var mp2 := m.powers.filter(func(x: PowerInstance) -> bool: return str(x.def.get("id", "")) == pid)
		if mp2.is_empty():
			continue
		w.evolution.add_mastery(e, p, h * 1.2, "ensinado por " + m.nome)
		# Técnica que o mestre descobriu e o aprendiz pode usar (mesmo poder): ensinada.
		for app_id in m.evo.get("aplicacoes", {}).get(pid, []).map(func(a: Dictionary) -> String: return str(a.get("id", ""))):
			if not p.apps.any(func(a: Dictionary) -> bool: return str(a.get("id", "")) == app_id):
				w.events.act({"id": "ensino", "nome": m.nome, "papeis": {"eu": [e]}, "def": {}, "vars": {}, "centro": e.center(), "t": w.clock.time},
					{"acao": "desbloquear_aplicacao", "papel": "eu", "poder": pid, "aplicacao": app_id})
				chronicle(e, "tecnica", "%s aprendeu %s com %s" % [e.nome, app_id, m.nome])


func _end_activity(e: EntityState) -> void:
	var act: Dictionary = e.life.get("atividade", {})
	if act.is_empty():
		return
	var mins := float(act.get("minutos", 0.0))
	if mins >= 30.0 and str(act.get("tipo", "")) in ["treinar", "treinar_com_mestre"]:
		var parts := []
		var g: Dictionary = act.get("ganhos", {})
		for k in g:
			if absf(float(g[k])) >= 0.05:
				parts.append("%s %+.1f" % [k, float(g[k])])
		var what := str(act.get("atividade", "")) if act.has("atividade") else "com o mestre"
		chronicle(e, "treino", "%s treinou %s por %.1f h%s" % [e.nome, what, mins / 60.0, (": " + ", ".join(parts)) if not parts.is_empty() else ""])
		snapshot_version(e, "treino " + what)

