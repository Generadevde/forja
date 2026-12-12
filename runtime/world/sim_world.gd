class_name SimWorld
extends RefCounted
## Uma simulação: relógio único, barramento, entidades, massas, combate e VM de poderes.
## Não depende de cena: roda headless nos testes e com corpos físicos na arena.

signal entity_added(e: EntityState)
signal entity_removed(e: EntityState)
signal mass_added(m: EnergyMass)
signal mass_removed(m: EnergyMass, reason: String)
signal entity_changed(e: EntityState)          # transformação, troca de poder (apresentação reconstrói)
signal terrain_impact(pos: Vector3, radius: float, depth: float, cause: String)  # cratera pedida por poder/universo

var clock := SimClock.new()
var bus: EventBus
var vm := PowerVM.new()
var combat: CombatResolver
var motion := MotionController.new()
var ai := CombatAI.new(1)
var effects: WorldEffects
var status: StatusSystem
var events: EventDirector
var items: ItemSystem
var evolution: EvolutionSystem
var life: NpcLife
var sound: SoundWorld                   # eventos sonoros do universo (Anexo VIII): existem sem áudio tocando
var weather_sys: WeatherSystem          # clima básico (resposta 5.8): o tempo do lugar no relógio do universo
var weather: Dictionary = {}            # o tempo agora, em volta da origem física
var world_time := -1.0                  # relógio do universo (s); quem tem universo atualiza; senão, meio-dia + tempo de jogo
var _weather_t := 99.0
var _weather_over := {}                 # tempo imposto por acontecimento: {tipo, ate}
var team_rel: Dictionary = {}           # "a|b" -> hostil | aliado | neutro (padrão: equipes diferentes são hostis)
var shelters: Array[Vector3] = []       # pontos de abrigo do cenário (civis em perigo correm para cá)
var rng := RandomNumberGenerator.new()
var spatial := SpatialHash.new(4.0)
var registry: ContentRegistry
var universe: Dictionary = {}
var rules: Dictionary = {}
var entities: Array[EntityState] = []
var masses: Array[EnergyMass] = []
var statics: Array[Dictionary] = []     # {tipo:"caixa", aabb} | {tipo:"cilindro", base, raio, altura}
var arena_radius := 38.0
var ground_y := 0.0
## Mundo Principal: com terreno, o chão vem dele (em metros locais relativos a `origin`, a posição
## global do zero local). Sem terreno (arenas, testes), o chão é plano em ground_y.
var terrain: GroundSource = null
var interactions: PowerInteraction          # choque entre poderes e defesas contra manifestações
var beams: BeamSystem                       # feixes contínuos e confrontos prolongados (§230)
var origin := Vector2.ZERO
var max_active_masses := 120
var trace_powers := false
var _uid := 0
var _event_depth := 0
var _restoring := false                 # carregando instante: itens iniciais vêm do save


func _init(p_registry: ContentRegistry, universe_id: String = "base:universo.exemplos") -> void:
	registry = p_registry
	bus = EventBus.new(clock)
	combat = CombatResolver.new(self)
	interactions = PowerInteraction.new(self)
	beams = BeamSystem.new(self)
	effects = WorldEffects.new(self)
	status = StatusSystem.new(self)
	universe = registry.get_def(universe_id) if registry != null else {}
	rules = universe.get("regras", {})
	events = EventDirector.new(self)
	items = ItemSystem.new(self)
	evolution = EvolutionSystem.new(self)
	sound = SoundWorld.new(self)
	weather_sys = WeatherSystem.new(int(rules.get("semente_clima", 1)))
	life = NpcLife.new(self)


## "itens_iniciais": [{"item": id, "local": "chao"|"equipado"|"mao"|"bolsa", "deslocamento": [x,y,z]}]
func _initial_items(e: EntityState, d: Dictionary) -> void:
	for spec in d.get("itens_iniciais", []):
		var off: Array = spec.get("deslocamento", [0.6, 0, 0.6])
		# "item_def": item ainda não gravado (ficha do gerador testada no Laboratório).
		var src: Variant = spec.get("item_def") if spec.get("item_def") is Dictionary else str(spec.get("item", ""))
		var it := items.create(src, e.position + Vector3(float(off[0]), float(off[1]), float(off[2])))
		if it == null:
			continue
		var where := str(spec.get("local", "chao"))
		if where == "chao":
			continue
		var body := it.entidade
		it.entidade = null
		remove_entity(body)
		it.portador = e
		it.estado = "inventario"
		if where == "mao" and Species.has_hands(e.anatomy):      # quem não tem mãos carrega na bolsa
			it.estado = "mao"
			it.mao = "mao_d"
		elif where == "equipado":
			items.equip(e, it)
		# Poder concedido pelo item (na mão, equipado ou só carregado) vale desde o começo.
		items._sync_powers(it)


func set_relation(a: int, b: int, kind: String) -> void:
	team_rel["%d|%d" % [mini(a, b), maxi(a, b)]] = kind


func allied(a: int, b: int) -> bool:
	return a == b or str(team_rel.get("%d|%d" % [mini(a, b), maxi(a, b)], "")) == "aliado"


## Quem é inimigo de quem: mesma equipe nunca; relações definidas por eventos; senão, hostis.
func hostile(a: int, b: int) -> bool:
	if a == b or a < 0 or b < 0:
		return false
	return str(team_rel.get("%d|%d" % [mini(a, b), maxi(a, b)], "hostil")) == "hostil"


## Chão sob (x, z) locais: o mesmo para corpos, projéteis, itens, invocações e efeitos.
func ground_at(x: float, z: float) -> float:
	if terrain == null:
		return ground_y
	return terrain.surface_at(origin.x + x, origin.y + z)


## Superfície da água sob (x, z) locais (mar, lago, rio); -INF = seco.
func water_at(x: float, z: float) -> float:
	if terrain == null:
		return -INF
	return terrain.water_at(origin.x + x, origin.y + z)


## Relógio do universo em segundos (o tempo do clima, a hora do dia).
## O dia do universo começa às 8 h (o relógio do universo conta desde aí); sem universo, meio-dia.
const DAY_START_S := 8.0 * 3600.0


func universe_time() -> float:
	return world_time + DAY_START_S if world_time >= 0.0 else 12.0 * 3600.0 + clock.time


## O tempo (clima) em volta da origem física, a cada segundo de simulação; um acontecimento pode
## impor outro por um tempo (ação "clima").
func _tick_weather(dt: float) -> void:
	_weather_t += dt
	if _weather_t < 1.0 and not weather.is_empty():
		return
	_weather_t = 0.0
	refresh_weather()


func refresh_weather() -> void:
	var place: Dictionary = terrain.place_climate(origin.x, origin.y) if terrain != null else rules.get("clima_lugar", {"t": 16.0, "umidade": 0.5, "elev": 0.0})
	var base := weather_sys.at(place, place.get("onde", Vector3.ZERO), universe_time())
	if terrain == null and not rules.has("clima_lugar"):
		# Arena: o céu é o do cenário (limpo), a não ser que um acontecimento imponha outro.
		base = WeatherSystem.imposed("limpo", base)
		base.erase("imposto")
	if not _weather_over.is_empty() and clock.time < float(_weather_over.get("ate", 0.0)):
		base = WeatherSystem.imposed(str(_weather_over.tipo), base)
	elif not _weather_over.is_empty():
		_weather_over = {}
	# FM-07: o lugar tem clima e luz do criador (um acontecimento ainda manda mais, por um tempo).
	if place.has("imposto") and _weather_over.is_empty():
		base = WeatherSystem.imposed(str(place.imposto), base)
	if place.has("hora_fixa"):
		base.hora = float(place.hora_fixa)
		base.hora_fixa = true
	var was := str(weather.get("descricao", ""))
	weather = base
	if not was.is_empty() and was != str(weather.descricao):
		bus.narrative.emit("tempo_mudou", {"antes": was, "agora": weather.descricao})


## Impõe um tempo (acontecimento): "limpo", "chuva", "tempestade", "neve", "ceu_escuro", "cinzas"…
func impose_weather(kind: String, seconds: float = 600.0) -> void:
	_weather_over = {"tipo": kind, "ate": clock.time + seconds}
	refresh_weather()


## Material do chão (som dos passos): do terreno, ou pedra na arena.
func ground_material(x: float, z: float) -> String:
	if terrain == null:
		return str(rules.get("material_chao", "pedra"))
	return terrain.material_at(origin.x + x, origin.y + z)


func set_terrain(t: GroundSource, origin_global: Vector2) -> void:
	terrain = t
	origin = origin_global
	if sound != null:
		sound.clear_cache()
	arena_radius = 1.0e9          # sem borda de arena: o limite é o do mundo


## Origem flutuante (planeta): leva TUDO o que tem posição para o novo referencial com a mesma
## transformação rígida — corpos, velocidades, olhares, investidas, projéteis de energia, campos,
## portais, histórico de retorno no tempo e o que a vida própria lembra de lugares. A posição
## verdadeira no planeta não muda (Anexo VI, §195).
func rebase(t: Transform3D) -> void:
	var b := t.basis
	sound.clear_cache()
	for ev in sound.log:
		ev.pos = t * (ev.pos as Vector3)
	for e2 in entities:
		if e2.memory.has("ouviu"):
			e2.memory.ouviu.pos = t * (e2.memory.ouviu.pos as Vector3)
	for e in entities:
		e.position = t * e.position
		e.prev_position = t * e.prev_position
		e.velocity = b * e.velocity
		e.facing = (b * e.facing).normalized()
		e.aim_dir = (b * e.aim_dir).normalized()
		if e.aim_point != Vector3.ZERO:
			e.aim_point = t * e.aim_point
		e.dash_dir = b * e.dash_dir
		e.intent.aim_dir = b * e.intent.aim_dir
		if e.intent.aim_point != Vector3.ZERO:
			e.intent.aim_point = t * e.intent.aim_point
		if e.charge.has("dir"):
			e.charge.dir = b * (e.charge.dir as Vector3)
		for h in e.history:
			h.pos = t * (h.pos as Vector3)
			h.vel = b * (h.vel as Vector3)
		if e.body != null and is_instance_valid(e.body):
			(e.body as Node3D).global_position = e.position
		if not e.life.is_empty():
			for group in ["itens", "lugares"]:
				var known: Dictionary = e.life.get("conhecido", {}).get(group, {})
				for k in known:
					var p: Array = known[k].get("pos", [])
					if p.size() == 3:
						var q := t * Vector3(float(p[0]), float(p[1]), float(p[2]))
						known[k].pos = [q.x, q.y, q.z]
	for m in masses:
		m.position = t * m.position
		m.velocity = b * m.velocity
		m.orient = (b * m.orient).normalized()
		if m.steer_target is Vector3:
			m.steer_target = t * (m.steer_target as Vector3)
	for bm in beams.list:
		bm.origin = t * bm.origin
		bm.end = t * bm.end
		bm.dir = (b * bm.dir).normalized()
	for c in beams.clashes:
		c.point = t * c.point
	effects.rebase(t)
	spatial.clear()
	for e in entities:
		spatial.insert(e)


func to_global(p: Vector3) -> Vector3:
	return Vector3(p.x + origin.x, p.y, p.z + origin.y)


func to_local(g: Vector3) -> Vector3:
	return Vector3(g.x - origin.x, g.y, g.z - origin.y)


## Segmento contra o chão (plano ou terreno): fração do segmento no contato, ou -1.
func ground_hit(p0: Vector3, p1: Vector3, r: float) -> float:
	if terrain == null:
		return Sweep.vs_ground(p0, p1, r, ground_y)
	var a := p0.y - r - ground_at(p0.x, p0.z)
	var b := p1.y - r - ground_at(p1.x, p1.z)
	if a < 0.0:
		return 0.0
	if b >= 0.0:
		# Segmento longo passando por cima de um morro: confere o meio também.
		var pm := (p0 + p1) * 0.5
		if (p1 - p0).length() > 6.0 and pm.y - r < ground_at(pm.x, pm.z):
			return 0.5
		return -1.0
	return a / (a - b)


func next_uid() -> int:
	_uid += 1
	return _uid


# ------------------------------------------------------------------ entidades

## Instancia uma entidade a partir da definição (por id ou dicionário já resolvido).
func spawn(def_or_id: Variant, pos: Vector3, team: int, controller: String = "nenhum") -> EntityState:
	var d: Dictionary = registry.get_def(def_or_id) if typeof(def_or_id) == TYPE_STRING else def_or_id
	if d.is_empty():
		push_error("SimWorld.spawn: definição não encontrada: %s" % def_or_id)
		return null
	var e := EntityState.new()
	e.uid = next_uid()
	e.def_id = str(d.get("id", ""))
	e.def = d
	e.nome = str(d.get("nome", "?"))
	e.team = team
	e.controller = controller
	e.tags = PackedStringArray(d.get("tags", []))
	e.position = pos
	e.base_def = d
	var power_defs := _apply_body_and_props(e, d)
	for pd in power_defs:
		var pi := PowerInstance.build(pd, registry, e)
		pi.world = self
		pi.trace_enabled = trace_powers
		e.powers.append(pi)
		e.memory["historico_s"] = maxf(float(e.memory.get("historico_s", 0.0)), float(pd.get("historico_s", 0.0)))
	# Titã (Etapa 7, TI-03): cada parte tem a sua fatia da vida; a luta é por partes.
	if d.has("tita"):
		var tp := {}
		var mx := e.props.max_value(combat.integrity_key()) if e.props.has(combat.integrity_key()) else 1000.0
		for part in d.tita.get("partes", []):
			tp[str(part.id)] = mx * float(part.get("vida", 0.2))
		e.memory["tita_partes"] = tp
	var f := Vector3(-pos.x, 0, -pos.z)
	e.facing = f.normalized() if f.length() > 0.1 else Vector3.FORWARD
	e.aim_dir = e.facing
	e.aim_point = e.center() + e.facing * 10.0
	entities.append(e)
	entity_added.emit(e)
	if not _restoring and items != null:
		_initial_items(e, d)
	bus.record("entrada", e.nome, "%s entrou na arena" % e.nome, {"equipe": team})
	return e


## Corpo + propriedades: padrão do universo → propriedades concedidas pelos poderes → overrides.
## Usado na criação e nas transformações (mesmo caminho, sem duplicar regras).
func _apply_body_and_props(e: EntityState, d: Dictionary) -> Array[Dictionary]:
	var corpo: Dictionary = d.get("corpo", {})
	# Etapa 7: a anatomia (da forma do corpo ou da espécie) decide o tamanho da colisão, os golpes
	# naturais e parte do movimento. Humanoide fica exatamente como sempre foi.
	var sp := Species.of(registry, d)
	# Corpo feito de um material (Etapa 8): pedra, metal, cristal… — sente cada tipo de dano conforme o material.
	var body_mat := Materials.get_def(registry, str(corpo.get("material", "")))
	if body_mat.is_empty():
		e.memory.erase("material_corpo")
	else:
		e.memory["material_corpo"] = body_mat
	e.anatomy = Species.anatomy_of(registry, d)
	var an := Species.anatomy(e.anatomy)
	var living := e.anatomy in Species.ANATOMIAS
	var big := living and e.anatomy != "humanoide"
	e.height = clampf(float(corpo.get("altura", 1.8)), 0.25 if big else 0.4, 250.0 if big else 12.0)
	if big:
		e.radius = clampf(float(an.get("raio", 0.3)) * float(corpo.get("largura", 1.0)) * e.height, 0.15, 60.0)
	else:
		e.radius = clampf(0.42 * float(corpo.get("largura", 1.0)) * e.height / 1.8, 0.15, 4.0)   # a conta de sempre, bit a bit
	e.natural = an.get("golpes", []) if living else []
	e.props = PropertySet.new()
	var preset := str(d.get("preset_propriedades", "humanoide"))
	var defaults: Dictionary = universe.get("propriedades_padrao", {}).get(preset, {})
	for k in defaults:
		e.props.define(k, defaults[k])
	if living:
		_species_props(e, an.get("props", {}))
		_species_props(e, sp.get("propriedades", {}))
	var power_defs: Array[Dictionary] = []
	var plist: Array = d.get("poderes", [])
	if not (sp.get("poderes", []) as Array).is_empty():
		# Poderes inatos da espécie vêm antes dos do personagem (sem repetir).
		plist = (sp.poderes as Array).duplicate()
		for p0 in d.get("poderes", []):
			if not p0 in plist:
				plist.append(p0)
	for pid in plist:
		var pd := registry.get_def(str(pid)) if typeof(pid) == TYPE_STRING else (pid as Dictionary)
		if pd.is_empty():
			bus.record("aviso", e.nome, "poder ausente: %s" % pid)
			continue
		power_defs.append(pd)
		for k in pd.get("propriedades_concedidas", {}):
			if not e.props.has(k):
				e.props.define(k, pd.propriedades_concedidas[k])
	for k in d.get("propriedades", {}):
		var over: Variant = d.propriedades[k]
		if typeof(over) == TYPE_DICTIONARY:
			var merged := e.props.get_def(k).duplicate(true)
			merged.merge(over, true)
			e.props.define(k, merged)
		elif not e.props.has(k):
			e.props.define(k, {"tipo": "float", "base": over})
		else:
			var dd := e.props.get_def(k).duplicate(true)
			dd.base = over
			e.props.define(k, dd)
	return power_defs


## Propriedades padrão de uma anatomia ou espécie: {"chave": {"mult": x}} multiplica a base do
## universo; {"chave": {"base": v, ...}} define ou troca a base. A ficha do personagem ainda ganha.
func _species_props(e: EntityState, table: Dictionary) -> void:
	for k in table:
		var v: Variant = table[k]
		if typeof(v) != TYPE_DICTIONARY:
			v = {"base": v}
		var spec: Dictionary = v
		var cur := e.props.get_def(k).duplicate(true) if e.props.has(k) else {"tipo": "float", "base": 0.0}
		if spec.has("mult") and e.props.has(k):
			cur.base = float(cur.get("base", 0.0)) * float(spec.mult)
		for kk in spec:
			if kk != "mult":
				cur[kk] = spec[kk]
		e.props.define(k, cur)


# ------------------------------------------------------------------ transformação e poderes

## Troca de forma preservando identidade: proporções de recursos (integridade, energia),
## modificadores ativos e poderes continuam. A forma vem dos dados do poder ("formas_corpo").
func transform_entity(e: EntityState, form_id: String, overlay: Dictionary, duration: float) -> bool:
	if overlay.is_empty():
		return false
	var base := e.base_def
	var target := ContentRegistry.deep_merge(base, overlay)
	target.poderes = base.get("poderes", [])
	_swap_def(e, target)
	e.form = form_id
	e.form_timer = duration
	bus.fx.emit("transformar", e.center(), e.height, e.power().color() if e.power() else Color.WHITE, {"dono": e.uid})
	bus.record("transformacao", e.nome, "%s assumiu a forma %s" % [e.nome, overlay.get("rotulo", form_id)], {})
	evolution.notify(e, "ao_mudar_forma", {"forma": form_id})
	return true


func revert_form(e: EntityState) -> bool:
	if e.form.is_empty():
		return false
	_swap_def(e, e.base_def)
	bus.record("transformacao", e.nome, "%s voltou à forma original" % e.nome, {})
	e.form = ""
	e.form_timer = -1.0
	bus.fx.emit("transformar", e.center(), e.height, Color.WHITE, {"dono": e.uid})
	return true


func _swap_def(e: EntityState, target: Dictionary) -> void:
	var fractions := {}
	for k in e.props.keys():
		var d: Dictionary = e.props.get_def(k)
		if d.has("max_de"):
			var mx := e.props.max_value(k)
			if mx > 0.0 and mx < PropertySet.SAFETY_LIMIT:
				fractions[k] = float(e.props.base[k]) / mx
	var keep_mods: Array[Dictionary] = []
	for m in e.props.modifiers:
		keep_mods.append(m)
	var base_keep := e.base_def
	_apply_body_and_props(e, target)
	e.base_def = base_keep
	e.def = target
	for k in fractions:
		if e.props.has(k):
			e.props.set_base(k, e.props.max_value(k) * float(fractions[k]))
	for m in keep_mods:
		if e.props.has(str(m.chave).trim_suffix("@regen")):
			e.props.modifiers.append(m)
	entity_changed.emit(e)


## Cópia temporária do poder ativo de outra entidade (sem recursão: verbos que copiam são removidos).
func copy_power(caster: EntityState, target: EntityState, duration: float) -> PowerInstance:
	var src := target.power()
	if src == null or not bool(src.def.get("copiavel", true)) or src.def.has("copia_de"):
		return null
	var d: Dictionary = src.def.duplicate(true)
	d.copia_de = str(src.def.get("id", ""))
	d.nome = "%s (cópia)" % str(src.def.get("nome", "poder"))
	var kept := []
	for v in d.get("verbos", []):
		var prog: Dictionary = src.verbs.get(str(v.id), {}).get("programa", {})
		var uses_copy := false
		for ev in prog.get("entradas", {}):
			for ins in prog.entradas[ev]:
				if str(ins.op) == "op.copiar_poder":
					uses_copy = true
		if not uses_copy:
			kept.append(v)
	d.verbos = kept
	for k in d.get("propriedades_concedidas", {}):
		if not caster.props.has(k):
			caster.props.define(k, d.propriedades_concedidas[k])
	for p in caster.powers.duplicate():
		if p.def.get("copia_de", "") == d.copia_de:
			caster.powers.erase(p)
	var pi := PowerInstance.build(d, registry, caster)
	pi.world = self
	pi.trace_enabled = trace_powers
	pi.expires_in = duration
	caster.powers.append(pi)
	caster.active_power = caster.powers.size() - 1
	entity_changed.emit(caster)
	bus.record("poder", caster.nome, "%s copiou %s de %s" % [caster.nome, src.def.get("nome", "?"), target.nome], {})
	bus.fx.emit("copiar", caster.center(), 1.4, src.color(), {"dono": caster.uid})
	return pi


func switch_power(e: EntityState, mode: String = "proximo") -> void:
	if e.powers.size() < 2:
		return
	var p := e.power()
	if p != null:
		p.cancel_channel()
	if mode == "original":
		e.active_power = 0
	else:
		e.active_power = (e.active_power + 1) % e.powers.size()
	entity_changed.emit(e)


func _tick_powers_and_form(e: EntityState, dt: float) -> void:
	for p in e.powers.duplicate():
		if e.is_active():
			p.tick_passive(dt)
		if p.expires_in > 0.0:
			p.expires_in -= dt
			if p.expires_in <= 0.0:
				p.cancel_channel()
				e.powers.erase(p)
				e.active_power = clampi(e.active_power, 0, maxi(0, e.powers.size() - 1))
				bus.record("poder", e.nome, "a cópia %s se desfez" % p.def.get("nome", "?"), {})
				entity_changed.emit(e)
	if e.form_timer > 0.0:
		e.form_timer -= dt
		if e.form_timer <= 0.0:
			revert_form(e)


func remove_entity(e: EntityState) -> void:
	for p in e.powers:
		for m in masses_of(p, ["na_mao", "projetil", "ancorada"]):
			remove_mass(m, "dono removido")
	entities.erase(e)
	entity_removed.emit(e)


func find(uid: int) -> EntityState:
	for e in entities:
		if e.uid == uid:
			return e
	return null


func select_sphere(center: Vector3, r: float, filtro: String, me: EntityState) -> Array:
	var out := []
	for e in spatial.query(center, r + 2.0):
		if e.state == "morto":
			continue
		match filtro:
			"outros":
				if e == me:
					continue
			"inimigos":
				if me != null and not hostile(e.team, me.team):
					continue
			"aliados":
				if e == me or (me != null and not allied(e.team, me.team)):
					continue
		if e.center_for(center).distance_to(center) <= r + e.radius:
			out.append(e)
	return out


func select_cone(origin: Vector3, dir: Vector3, reach: float, angle_deg: float, filtro: String, me: EntityState) -> Array:
	var out := []
	var d := dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
	var cos_a := cos(deg_to_rad(clampf(angle_deg, 1.0, 180.0)))
	for e in select_sphere(origin + d * reach * 0.5, reach * 0.5 + 1.0, filtro, me):
		var to: Vector3 = e.center_for(origin) - origin
		if to.length() > reach + e.radius:
			continue
		if to.length() < 0.5 or d.dot(to.normalized()) >= cos_a:
			out.append(e)
	return out


# ------------------------------------------------------------------ passo

func step(dt: float) -> void:
	if dt <= 0.0:
		return
	spatial.clear()
	for e in entities:
		e.prev_position = e.position
		spatial.insert(e)
	for e in entities:
		if e.controller == "ia":
			# Vida própria quando não há ameaça; com ameaça (ou reação a acontecimento), a IA de combate.
			if life.wants_control(e):
				life.update(e, dt)
			else:
				ai.update(e, self, dt)
	# Escala de tempo por entidade (campos de tempo, propriedade escala_tempo): um relógio só.
	for e in entities:
		e.time_scale = effects.entity_time_scale(e)
	for e in entities:
		if not _resting(e):
			_apply_intent(e, dt * e.time_scale)
	effects.tick_before_motion(dt)
	for e in entities:
		var ldt := dt * e.time_scale
		effects.apply_entity_forces(e, ldt)
		# Objeto parado no chão (item, rocha) não precisa de integração até algo mexer nele.
		if not _resting(e):
			motion.step(e, ldt, self)
	sound.step(dt)
	_tick_weather(dt)
	if not orgs.is_empty():
		OrgPresence.tick(self, dt)
	spatial.clear()
	for e in entities:
		spatial.insert(e)
	for e in entities.duplicate():
		var ldt: float = dt * e.time_scale
		if _resting(e) and e.statuses.is_empty():
			e.props.tick(ldt)
			continue
		status.tick(e, ldt)
		e.props.tick(ldt)
		_tick_temp_defenses(e, ldt)
		_tick_mind_control(e, ldt)
		combat.tick_entity(e, ldt)
		_tick_powers_and_form(e, ldt)
	effects.tick_after_motion(dt)
	beams.tick(dt)
	_tick_masses(dt)
	for k in shared_pools:
		(shared_pools[k] as PropertySet).tick(dt)
	items.tick(dt)
	evolution.tick(dt)
	events.tick(dt)
	for e in entities:
		e.intent.clear_edges()


## Reservas compartilhadas (§223): um PropertySet por chave (escopo + grupo + recurso).
var shared_pools: Dictionary = {}
## Organizações com membros neste mundo (os mesmos dicionários do estado do universo) e a âncora
## da reserva de cada uma (a sede, se ela fica aqui) — ver OrgPresence.
var orgs: Dictionary = {}
var org_anchor: Dictionary = {}
var org_listener: OrgPresence = null


static func pool_key(cfg: Dictionary, resource: String, caster: EntityState) -> String:
	var esc := str(cfg.get("escopo", "grupo"))
	match esc:
		"equipe": return "equipe:%d:%s" % [caster.team if caster != null else 0, resource]
		"mundo": return "mundo:%s" % resource
	return "grupo:%s:%s" % [str(cfg.get("grupo", "comum")), resource]


func shared_pool(cfg: Variant, resource: String, caster: EntityState) -> PropertySet:
	var c: Dictionary = cfg if cfg is Dictionary else {"escopo": "grupo", "grupo": str(cfg)}
	if str(c.get("escopo", "")) == "organizacao":
		# Reserva da organização: só quem tem direito agora (membro, cargo, alcance); senão, a própria.
		var oid := str(c.get("org", ""))
		if caster != null and orgs.has(oid) and OrgPresence.entitled(self, oid, caster):
			return OrgPresence.pool(self, oid)
		return caster.props if caster != null else PropertySet.new()
	var key := pool_key(c, resource, caster)
	if not shared_pools.has(key):
		var ps := PropertySet.new()
		var d := {"tipo": "float", "base": float(c.get("inicial", c.get("max", 100.0))), "min": 0.0}
		if str(c.get("max", "")) == "sem_teto":
			d["teto"] = "sem_teto"
		else:
			d["max"] = float(c.get("max", 100.0))
		if c.has("regen"):
			d["regen"] = float(c.regen)
		ps.define(resource, d)
		shared_pools[key] = ps
	return shared_pools[key]


## Fogo amigo (resposta 6.4): explosões ferem aliados? Regra do universo ("fogo_amigo", padrão
## sim), que o poder pode trocar ("fogo_amigo": true/false na definição).
func friendly_fire(pdef: Dictionary) -> bool:
	if pdef.has("fogo_amigo"):
		return bool(pdef.fogo_amigo)
	return bool(rules.get("fogo_amigo", true))


## Controle da vontade (op.converter_lado): o alvo luta do lado de quem usa por um tempo.
## Defesas imune/atravessar no domínio (natureza, padrão "mental") protegem; objetos e mortos não.
func convert_side(t: EntityState, by: EntityState, duration: float, natureza: String, pdef: Dictionary, resist_after: float = -1.0) -> Dictionary:
	if t == null or by == null or t == by or t.state == "morto" or "objeto" in t.tags:
		return {"ok": false, "motivo": "alvo inválido"}
	if allied(t.team, by.team) and not t.memory.has("controle_mental"):
		return {"ok": false, "motivo": "já é aliado"}
	var info := {"natureza": natureza, "elemento": str(pdef.get("elemento", "")), "etiquetas": pdef.get("tags", []),
		"poder": str(pdef.get("id", "")), "tipo_dano": "", "absoluto": bool(pdef.get("absoluto", false))}
	# Quem acabou de recobrar a vontade resiste por um tempo (evita prender alguém para sempre).
	if clock.time < float(t.memory.get("vontade_resiste_ate", -1.0)):
		return {"ok": false, "motivo": "%s ainda resiste (acabou de se libertar)" % t.nome}
	var sh := DefenseRules.shields_from(t, info, by, rules, rng)
	if bool(sh.protegido):
		bus.record("defesa", t.nome, "%s resistiu ao controle de %s: %s" % [t.nome, by.nome, sh.motivo], {})
		return {"ok": false, "motivo": "protegido: %s" % sh.motivo}
	var cm: Dictionary = t.memory.get("controle_mental", {})
	if cm.is_empty():
		cm = {"lado": t.team, "controle": t.controller}
	cm.restante = duration
	cm.duracao = duration
	# Janela de resistência depois do controle: OPCIONAL (do poder ou da regra do universo).
	cm.resistencia = resist_after if resist_after >= 0.0 else float(rules.get("controle_mental_resistencia", 0.0))
	cm.fonte = by.uid
	t.memory["controle_mental"] = cm
	t.team = by.team
	if t.controller == "jogador" or t.controller == "nenhum":
		t.controller = "ia"
	t.last_attacker_uid = 0
	bus.fx.emit("revestir", t.center(), 1.2, Color(0.75, 0.45, 1.0), {"dono": t.uid})
	bus.record("poder", by.nome, "%s tomou a vontade de %s por %.0f s" % [by.nome, t.nome, duration], {})
	entity_changed.emit(t)
	return {"ok": true, "motivo": ""}


func _tick_mind_control(e: EntityState, dt: float) -> void:
	var cm: Dictionary = e.memory.get("controle_mental", {})
	if cm.is_empty():
		return
	cm.restante = float(cm.restante) - dt
	var src := find(int(cm.get("fonte", 0)))
	if float(cm.restante) <= 0.0 or src == null or src.state == "morto":
		e.team = int(cm.lado)
		e.controller = str(cm.controle)
		e.memory.erase("controle_mental")
		var win := float(cm.get("resistencia", 0.0))
		if win > 0.0:
			e.memory["vontade_resiste_ate"] = clock.time + float(cm.get("duracao", 6.0)) * win
		e.last_attacker_uid = 0
		bus.record("poder", e.nome, "%s recobrou a própria vontade" % e.nome, {})
		entity_changed.emit(e)


## Defesas temporárias (op.defesa): perdem tempo com o relógio da entidade.
func _tick_temp_defenses(e: EntityState, dt: float) -> void:
	var arr: Array = e.memory.get("defesas_temp", [])
	if arr.is_empty():
		return
	var keep: Array = []
	for d in arr:
		d["restante"] = float(d.get("restante", 0.0)) - dt
		if float(d.restante) > 0.0:
			keep.append(d)
	if keep.is_empty():
		e.memory.erase("defesas_temp")
	else:
		e.memory["defesas_temp"] = keep


## Em repouso: objeto sem controle, no chão, parado, sem estar preso, arremessado ou segurado.
func _resting(e: EntityState) -> bool:
	return e.controller == "nenhum" and e.powers.is_empty() and "objeto" in e.tags and e.on_ground \
		and e.velocity.length_squared() < 0.0004 and e.thrown.is_empty() and e.held_by_uid == 0 and e.state != "morto"


func _apply_intent(e: EntityState, dt: float) -> void:
	var it := e.intent
	e.aim_dir = it.aim_dir.normalized() if it.aim_dir.length_squared() > 0.0001 else e.facing
	e.aim_point = it.aim_point if it.aim_point != Vector3.ZERO else e.center() + e.aim_dir * 20.0
	if not e.is_active():
		return
	if it.next_power:
		switch_power(e)
	if it.select_power >= 0 and it.select_power < e.powers.size() and it.select_power != e.active_power:
		var cur := e.power()
		if cur != null:
			cur.cancel_channel()
		e.active_power = it.select_power
		entity_changed.emit(e)
	var p := e.power()
	var power_blocked := status.blocks(e, "poder")
	if p != null and power_blocked and not p.channel.is_empty():
		p.cancel_channel()
	if p != null and not power_blocked:
		if not it.select_verb.is_empty():
			p.select_verb(it.select_verb)
		p.change_intensity(it.intensity_steps)
		if it.cancel:
			p.cancel_channel()
		if it.channel_pressed:
			p.press_verb()
		elif it.app_pressed and it.app_slot >= 0:
			p.press_app(it.app_slot)
		if not p.channel.is_empty():
			var held := it.channel_held if p.channel.tipo == "verbo" else it.app_held
			var released := it.channel_released if p.channel.tipo == "verbo" else it.app_released
			if held and not released:
				p.hold(dt)
			elif released or not held:
				p.release()
	_item_intents(e, it)
	if it.primary_pressed:
		var prim := str(p.def.get("verbo_primario", "")) if p != null else ""
		if p != null and not power_blocked and not prim.is_empty() and p.held_mass != null and not p.held_mass.removed:
			p.press_verb(prim)
			p.release()
		elif not status.blocks(e, "golpe"):
			combat.begin_strike(e)


## Pegar, soltar, arremessar, usar: mesmas intenções para jogador e IA. A resposta (ou o motivo
## da recusa) fica em e.memory["item_msg"] para a interface mostrar.
func _item_intents(e: EntityState, it: ControlIntent) -> void:
	var msg := ""
	if it.pick_pressed:
		var target := items.nearest_reachable(e)
		if target != null:
			msg = items.pick_up(e, target)
		else:
			msg = _ask_for_item(e)
			if msg.is_empty():
				msg = "nada ao alcance para pegar"
	var held := items.in_hand(e, "mao_d")
	if held == null:
		held = items.in_hand(e, "mao_e")
	if it.drop_pressed:
		msg = items.drop(e, held) if held != null else "mãos vazias"
	elif it.throw_item_pressed:
		msg = items.throw(e, held, e.aim_dir) if held != null else "mãos vazias"
	elif it.use_item_pressed:
		msg = items.use(e, held) if held != null else "mãos vazias"
	if it.pick_pressed or it.drop_pressed or it.throw_item_pressed or it.use_item_pressed:
		e.memory["item_msg"] = msg


## Sem item no chão ao alcance: pede a quem está perto (não hostil, de pé, com algo na mão ou na
## bolsa). Quem decide é `ask_rule` (o Meu Universo pergunta à vida social); sem regra, dá o que
## não é artefato nem item com poder. Devolve a mensagem ("" se não há ninguém a quem pedir).
var ask_rule: Callable = Callable()
## Minutos de vida (NpcLife) por segundo de jogo; negativo = a regra `vida.minutos_por_segundo`.
var life_minutes_per_second := -1.0


func _ask_for_item(e: EntityState) -> String:
	var best: EntityState = null
	var bd := 2.8
	for o in entities:
		if o == e or not o.is_active() or hostile(e.team, o.team) or "objeto" in o.tags or o.memory.has("item_uid"):
			continue
		var d := o.position.distance_to(e.position)
		if d < bd and not _items_of(o).is_empty():
			bd = d
			best = o
	if best == null:
		return ""
	var it: ItemInstance = _items_of(best)[0]
	var willing: bool = not ("artefato" in it.def.get("categorias", []) or not (it.def.get("poderes", []) as Array).is_empty())
	if ask_rule.is_valid():
		willing = bool(ask_rule.call(best, e, it))
	if not willing:
		bus.record("item", best.nome, "%s não quis dar %s a %s" % [best.nome, it.nome(), e.nome], {"item": it.uid})
		return "%s não quis dar %s" % [best.nome, it.nome()]
	var err := items.give(best, it, e)
	return ("%s te deu %s" % [best.nome, it.nome()]) if err.is_empty() else err


## O que alguém carrega (mão direita, esquerda, depois a bolsa), sem o que está vestido.
func _items_of(o: EntityState) -> Array:
	var out := []
	for h in ["mao_d", "mao_e"]:
		var x := items.in_hand(o, h)
		if x != null:
			out.append(x)
	for uid in items.items:
		var x2: ItemInstance = items.items[uid]
		if x2.portador == o and x2.estado == "inventario" and not x2 in out:
			out.append(x2)
	return out


# ------------------------------------------------------------------ massas

func create_mass(owner: EntityState, power: PowerInstance, pos: Vector3, amount: float, shape: String, held: bool) -> EnergyMass:
	var shapes := power.shapes()
	if not shape in shapes and not shapes.is_empty():
		shape = str(shapes[0])
	if held and power.held_mass != null and not power.held_mass.removed:
		power.held_mass.amount += amount
		return power.held_mass
	_enforce_mass_budget()
	var m := EnergyMass.new()
	m.uid = next_uid()
	m.owner = owner
	m.power = power
	m.amount = amount
	m.shape = shape
	m.position = pos
	m.color = power.color()
	m.orient = owner.facing
	if held:
		m.state = "na_mao"
		power.held_mass = m
	else:
		m.state = "ancorada"
		m.life = float(power.def.get("parametros", {}).get("duracao", 6.0))
	masses.append(m)
	mass_added.emit(m)
	return m


func _enforce_mass_budget() -> void:
	if masses.size() < max_active_masses:
		return
	for m in masses:
		if m.state == "ancorada" and not m.removed:
			dissipate_mass(m, 0.0)
			return


func masses_of(power: PowerInstance, states: Array) -> Array:
	var out := []
	for m in masses:
		if m.power == power and not m.removed and m.state in states:
			out.append(m)
	return out


func reshape_mass(m: EnergyMass, forma: String) -> bool:
	var shapes := m.power.shapes()
	if shapes.is_empty():
		return false
	if forma.is_empty():
		var i := shapes.find(m.shape)
		m.shape = str(shapes[(i + 1) % shapes.size()])
	elif forma in shapes:
		m.shape = forma
	else:
		return false
	bus.fx.emit("moldar", m.position, m.radius(), m.color, {"massa": m.uid, "forma": m.shape})
	return true


func launch_mass(m: EnergyMass, dir: Vector3, speed: float, verb: String) -> void:
	if m.power.held_mass == m:
		m.power.held_mass = null
	var d := dir.normalized() if dir.length_squared() > 0.0001 else m.owner.facing
	m.state = "projetil"
	m.velocity = d * speed * float(m.shape_attr("velocidade_mult", 1.0))
	m.orient = d
	m.life = float(m.power.def.get("vida_projetil", 4.0))
	m.handler_verb = verb
	m.hit_set.clear()
	m.position = m.owner.socket("mao_d") + d * 0.25
	# Comportamento padrão da forma (§228): ricochete, gravidade, retorno.
	m.behavior = {}
	for k in ["ricochetes", "perda", "gravidade", "retornar_apos", "restituicao"]:
		var v: Variant = m.shape_attr(k, null)
		if v != null:
			m.behavior[k] = v
	bus.fx.emit("lancar", m.position, m.radius(), m.color, {"massa": m.uid, "dono": m.owner.uid})
	bus.record("poder", m.owner.nome, "%s lançou %s de energia (%s)" % [m.owner.nome, PropertySet.fmt(m.amount), m.shape], {})


func anchor_mass(m: EnergyMass, pos: Vector3, duration: float, verb: String) -> void:
	if m.power.held_mass == m:
		m.power.held_mass = null
	m.state = "ancorada"
	m.velocity = Vector3.ZERO
	m.life = duration
	m.handler_verb = verb
	var f := Vector3(m.owner.facing.x, 0, m.owner.facing.z).normalized()
	m.orient = f
	if m.shape_attr("bloqueia", false):
		var hh := wall_half(m)
		pos.y = ground_at(pos.x, pos.z) + hh.y
	m.position = pos
	bus.fx.emit("ancorar", m.position, m.radius(), m.color, {"massa": m.uid})


func wall_half(m: EnergyMass) -> Vector3:
	var r := m.radius()
	return Vector3(r * float(m.shape_attr("largura", 3.0)), r * float(m.shape_attr("altura", 2.2)), maxf(0.18, r * 0.25))


## Divide massas conservando a energia (op.dividir, §227–228). Projéteis seguem voando em leque
## (no plano horizontal) ou em anel (cone em volta da direção); massas paradas viram um anel.
func split_masses(ms: Array, n: int, angle_deg: float, ring_r: float, mode: String) -> Array:
	var out := []
	n = clampi(n, 2, 32)
	for m in ms:
		if m.removed or m.blocks() or m.amount < n * 0.5:
			continue
		var part: float = m.amount / n
		var flying: bool = m.state == "projetil"
		var base: Vector3 = m.velocity.normalized() if flying and m.velocity.length_squared() > 0.0001 else m.orient.normalized()
		if base.length_squared() < 0.5:
			base = Vector3.FORWARD
		var speed: float = m.velocity.length() if flying else 0.0
		var up := Vector3.UP if absf(base.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
		var perp := base.cross(up).normalized()
		var ang := deg_to_rad(clampf(angle_deg, 0.0, 180.0))
		var origin: Vector3 = m.position
		if m.power.held_mass == m:
			m.power.held_mass = null
		remove_mass(m, "dividida")
		for i in n:
			var dir: Vector3
			if mode == "anel":
				var axis := perp.rotated(base, TAU * i / n)
				dir = base.rotated(axis, ang * 0.5)
			else:
				var k := -0.5 + float(i) / float(n - 1)
				dir = base.rotated(up, ang * k)
			var c := EnergyMass.new()
			c.uid = next_uid()
			c.owner = m.owner
			c.power = m.power
			c.amount = part
			c.shape = m.shape
			c.color = m.color
			c.handler_verb = m.handler_verb
			c.behavior = m.behavior.duplicate(true)
			c.override = m.override.duplicate(true)
			c.orient = dir
			if flying:
				c.state = "projetil"
				c.position = origin
				c.velocity = dir * speed
				c.life = m.life
				c.hit_set = m.hit_set.duplicate()
			else:
				c.state = "ancorada"
				var off := perp.rotated(base, TAU * i / n) * ring_r if mode == "anel" else dir * ring_r
				c.position = origin + off
				c.life = maxf(m.life, 4.0) if m.state == "ancorada" else float(m.power.def.get("parametros", {}).get("duracao", 6.0))
			masses.append(c)
			mass_added.emit(c)
			out.append(c)
		bus.fx.emit("moldar", origin, m.radius(), m.color, {"massa": m.uid, "dividir": n})
	return out


## Massas girando em volta de uma entidade (op.orbitar, §226).
func orbit_masses(ms: Array, center: EntityState, radius: float, speed: float, duration: float, height: float, verb: String) -> int:
	var live := []
	for m in ms:
		if not m.removed and not m.blocks():
			live.append(m)
	var n := live.size()
	for i in n:
		var m: EnergyMass = live[i]
		if m.power.held_mass == m:
			m.power.held_mass = null
		m.state = "orbitando"
		m.velocity = Vector3.ZERO
		m.life = duration
		m.hit_set.clear()
		if _has_entry(m.power, verb, "acertar"):
			m.handler_verb = verb
		m.orbit = {"centro": center.uid, "raio": maxf(radius, 0.3), "vel": speed, "angulo": TAU * i / maxf(n, 1), "altura": height, "toques": {}}
	return n


func steer_masses(ms: Array, point: Vector3, force: float, speed: float, verb: String) -> int:
	var n := 0
	for m in ms:
		if m.removed:
			continue
		if m.state == "projetil":
			m.steer_target = point
			m.steer_rate = force
			n += 1
		elif (m.state == "ancorada" or m.state == "orbitando") and not m.shape_attr("bloqueia", false):
			m.orbit = {}
			var dir: Vector3 = (point - m.position).normalized()
			m.state = "projetil"
			m.velocity = dir * speed
			m.orient = dir
			m.life = float(m.power.def.get("vida_projetil", 4.0))
			m.hit_set.clear()
			if not _has_entry(m.power, m.handler_verb, "acertar"):
				m.handler_verb = verb if _has_entry(m.power, verb, "acertar") else str(m.power.def.get("verbo_impacto", ""))
			bus.fx.emit("lancar", m.position, m.radius(), m.color, {"massa": m.uid})
			n += 1
	return n


func dissipate_mass(m: EnergyMass, restitution: float) -> float:
	if m.removed:
		return 0.0
	var back := 0.0
	if restitution > 0.0 and m.owner != null:
		var key := m.power.reserve_key()
		back = m.power.reserve_props(m.owner).add_base(key, m.amount * restitution)
	bus.fx.emit("dissipar", m.position, m.radius(), m.color, {"massa": m.uid})
	remove_mass(m, "dissipada")
	return back


func detonate_mass(m: EnergyMass, potencia: float, empurrao: float, raio_base: float, raio_pu: float, include_owner: bool) -> int:
	if m.removed:
		return 0
	var R := clampf(raio_base + m.amount * raio_pu, 0.5, 40.0)
	var hits := 0
	var pos := m.position
	var ff := friendly_fire(m.power.def)
	for t in select_sphere(pos, R, "todos", m.owner):
		if t == m.owner and not include_owner:
			continue
		if not ff and t != m.owner and m.owner != null and allied(t.team, m.owner.team):
			continue
		var d: float = maxf(0.0, t.center_for(pos).distance_to(pos) - (t.radius if t.is_big() else 0.0))
		var fall := clampf(1.0 - d / R * 0.6, 0.35, 1.0)
		if t.is_big() and m.owner != null:
			m.owner.memory["ultimo_impacto"] = pos
		combat.damage_from_power(t, m.amount * potencia * fall, m.owner, m.power.def, "explosao" if not (m.power.def.get("componentes_dano", {}) as Dictionary).size() else "", "poder:%s/detonar" % m.power.def.get("nome", "?"))
		var dir: Vector3 = t.center() - pos
		dir.y = absf(dir.y) + dir.length() * 0.45 + 0.4
		combat.push(t, dir.normalized() * m.amount * empurrao * fall)
		hits += 1
	# Choque com outras massas no raio: perdem energia (reação em cadeia limitada).
	for o in masses:
		if o != m and not o.removed and o.owner != m.owner and o.position.distance_to(pos) < R:
			o.amount -= m.amount * 0.5
			if o.amount <= 1.0:
				bus.fx.emit("dissipar", o.position, o.radius(), o.color, {"massa": o.uid})
				remove_mass(o, "anulada")
	bus.fx.emit("explosao", pos, R, m.color, {"massa": m.uid, "energia": m.amount, "chao": pos.y - ground_at(pos.x, pos.z) < R * 0.6})
	clock.hitstop(clampf(0.04 + m.amount / 3000.0, 0.04, 0.12))
	bus.record("poder", m.owner.nome, "%s detonou %s de energia (%d atingidos)" % [m.owner.nome, PropertySet.fmt(m.amount), hits], {})
	remove_mass(m, "detonada")
	return hits


func remove_mass(m: EnergyMass, reason: String) -> void:
	if m.removed:
		return
	m.removed = true
	if m.power != null and m.power.held_mass == m:
		m.power.held_mass = null
	mass_removed.emit(m, reason)


func _has_entry(p: PowerInstance, verb: String, entry: String) -> bool:
	return p.verbs.has(verb) and p.verbs[verb].programa.get("entradas", {}).has(entry)


func _tick_masses(dt: float) -> void:
	_mass_clashes(dt)
	var list := masses.duplicate()
	for m in list:
		if m.removed:
			continue
		m.age += dt
		match m.state:
			"na_mao":
				if m.owner == null or not m.owner.is_active():
					dissipate_mass(m, 0.0)
					continue
				m.position = m.owner.socket("mao_d") + m.owner.facing * m.radius() * 0.8
				m.orient = m.owner.aim_dir
				var decay := float(m.power.def.get("dissipacao_na_mao", 0.0))
				if decay > 0.0:
					m.amount -= m.amount * decay * dt
			"projetil":
				_tick_projectile(m, dt)
			"orbitando":
				_tick_orbit(m, dt)
			"ancorada":
				m.life -= dt
				if m.life <= 0.0:
					dissipate_mass(m, float(m.power.def.get("restituicao_expirar", 0.0)))
	var kept: Array[EnergyMass] = []
	for m in masses:
		if not m.removed:
			kept.append(m)
	masses = kept


## Projétil contra projétil (e contra manifestação ancorada que não é muralha): varredura do
## movimento RELATIVO no passo, para não atravessar em velocidades altas (Anexo VII, §229).
func _mass_clashes(dt: float) -> void:
	var active: Array[EnergyMass] = []
	for m in masses:
		if not m.removed and (m.state == "projetil" or m.state == "orbitando" or (m.state == "ancorada" and not m.blocks())):
			active.append(m)
	if active.size() < 2:
		return
	for i in active.size():
		var a := active[i]
		if a.removed:
			continue
		for j in range(i + 1, active.size()):
			var b := active[j]
			if b.removed or a.removed or a.owner == b.owner:
				continue
			if a.state != "projetil" and b.state != "projetil":
				continue
			var ra := a.radius() + b.radius()
			var rel := (a.velocity - b.velocity) * dt * effects.mass_time_scale(a)
			var gap := a.position.distance_to(b.position)
			if gap > rel.length() + ra + 0.05:
				continue
			var t := Sweep.vs_capsule(a.position, a.position + rel, 0.0, b.position, b.position, ra)
			if t < 0.0 and gap > ra:
				continue
			var hit := a.position.lerp(a.position + a.velocity * dt, maxf(t, 0.0))
			var res := interactions.resolve(a, b, hit)
			if bool(res.get("ignorar", false)):
				continue


func _tick_projectile(m: EnergyMass, dt_world: float) -> void:
	var dt := dt_world * effects.mass_time_scale(m)
	effects.apply_mass_forces(m, dt)
	m.life -= dt
	if m.life <= 0.0 or m.amount <= 0.5:
		dissipate_mass(m, 0.0)
		return
	if not m.behavior.is_empty():
		if _projectile_behavior(m, dt):
			return
	if m.steer_target != null:
		var want: Vector3 = ((m.steer_target as Vector3) - m.position).normalized()
		var spd := m.velocity.length()
		var cur := m.velocity.normalized()
		var nd := cur.slerp(want, clampf(m.steer_rate * dt, 0.0, 1.0)).normalized()
		m.velocity = nd * spd
		m.orient = nd
		if m.position.distance_to(m.steer_target) < 0.8:
			m.steer_target = null
	var p0 := m.position
	var p1 := p0 + m.velocity * dt
	var portal := effects.try_portal("m%d" % m.uid, p0, p1, m.velocity)
	if portal.ok:
		m.position = portal.pos
		m.velocity = portal.vel
		m.orient = m.velocity.normalized()
		m.hit_set.clear()
		return
	var r := m.radius()
	# Contato mais cedo ao longo do segmento (CCD analítico).
	var best_t := 2.0
	var best: Dictionary = {}
	var tg := ground_hit(p0, p1, r)
	if tg >= 0.0 and tg < best_t:
		best_t = tg
		best = {"tipo": "cenario", "chao": true}
	for s in statics_on_segment(p0, p1, r):
		var ts := -1.0
		if s.tipo == "caixa":
			ts = Sweep.vs_aabb(p0, p1, r, s.aabb)
		elif s.tipo == "cilindro":
			ts = Sweep.vs_cylinder(p0, p1, r, s.base, s.raio, s.altura)
		if ts >= 0.0 and ts < best_t:
			best_t = ts
			best = {"tipo": "cenario", "estatico": s}
	for o in masses:
		if o == m or o.removed or not o.blocks() or o.owner == m.owner:
			continue
		var basis := Basis.looking_at(o.orient if o.orient.length_squared() > 0.01 else Vector3.FORWARD, Vector3.UP)
		var tw := Sweep.vs_obb(p0, p1, r, o.position, basis, wall_half(o))
		if tw >= 0.0 and tw < best_t:
			best_t = tw
			best = {"tipo": "muralha", "massa": o}
	var seg_mid := (p0 + p1) * 0.5
	for e in spatial.query(seg_mid, p0.distance_to(p1) * 0.5 + r + 3.0):
		if e == m.owner or e.state == "morto" or m.hit_set.has(e.uid):
			continue
		var cap: Array = e.capsule()
		var te := Sweep.vs_capsule(p0, p1, r, cap[0], cap[1], cap[2])
		if te >= 0.0 and te < best_t:
			best_t = te
			best = {"tipo": "entidade", "alvo": e}
	if best.is_empty():
		m.position = p1
		return
	var hit_pos := p0.lerp(p1, best_t)
	m.position = hit_pos
	match best.tipo:
		"entidade":
			_mass_hits_entity(m, best.alvo, hit_pos)
		"muralha":
			var w: EnergyMass = best.massa
			# Regra explícita (do poder ou do universo) decide antes do desgaste genérico.
			if not interactions._rule(m, PowerInteraction.traits(m), w, PowerInteraction.traits(w)).is_empty():
				var rr := interactions.resolve(m, w, hit_pos)
				if bool(rr.get("ignorar", false)) and not m.removed:
					m.position = p1
				return
			var clash := minf(m.amount, w.amount)
			m.amount -= clash
			w.amount -= clash * float(w.shape_attr("absorcao", 0.6))
			bus.fx.emit("choque", hit_pos, maxf(m.radius(), 0.6) * 2.0, m.color, {"massa": m.uid})
			if w.amount <= 1.0:
				dissipate_mass(w, 0.0)
				if m.amount <= 1.0:
					remove_mass(m, "bloqueada")
				# muralha rompida: o que sobrou do projétil segue enfraquecido
			else:
				remove_mass(m, "bloqueada")
		"cenario":
			if int(m.behavior.get("ricochetes", 0)) > 0:
				_ricochet(m, hit_pos, best, r)
				return
			var col: Dictionary = m.power.def.get("colisao_cenario", {})
			if str(col.get("acao", "dissipar")) == "detonar":
				detonate_mass(m, float(col.get("potencia", 0.5)), float(col.get("empurrao", 0.2)), float(col.get("raio_base", 1.2)), float(col.get("raio_por_unidade", 0.03)), false)
			else:
				bus.fx.emit("impacto", hit_pos, m.radius() * 1.5, m.color, {"massa": m.uid, "chao": true})
				remove_mass(m, "cenario")


## Uma massa encontra uma entidade: defesa por domínio, evento "acertar" do verbo, e some
## (a não ser que perfure). Devolve true se a massa foi consumida/afetada pela defesa.
func _mass_hits_entity(m: EnergyMass, t: EntityState, hit_pos: Vector3) -> bool:
	# Defesa por domínio contra a manifestação (imune, absorver, refletir, desviar).
	if not DefenseRules.of(t).is_empty():
		var dres := interactions.on_entity_hit(t, m, hit_pos)
		if not dres.is_empty():
			return true
	m.hit_set[t.uid] = true
	if t.is_big() and m.owner != null:
		m.owner.memory["ultimo_impacto"] = hit_pos      # onde pegou: decide a parte do titã atingida
	bus.mass_hit.emit(m, t, hit_pos)
	var handler := m.handler_verb if _has_entry(m.power, m.handler_verb, "acertar") else str(m.power.def.get("verbo_impacto", ""))
	if _event_depth < vm.max_depth and _has_entry(m.power, handler, "acertar"):
		_event_depth += 1
		m.power.run(handler, "acertar", {}, {"massa": m, "alvo": t, "ponto": hit_pos})
		_event_depth -= 1
	if not m.removed and not bool(m.shape_attr("perfura", false)):
		bus.fx.emit("impacto", hit_pos, m.radius() * 2.0, m.color, {"massa": m.uid})
		remove_mass(m, "impacto")
		return true
	return false


## Gravidade, perseguição e retorno ao dono (§228). Devolve true se a massa saiu do mundo.
func _projectile_behavior(m: EnergyMass, dt: float) -> bool:
	var bh := m.behavior
	var g := float(bh.get("gravidade", 0.0))
	if g != 0.0:
		m.velocity.y -= float(rules.get("gravidade", 22.0)) * g * dt
	if bh.has("perseguir") and not bool(bh.get("voltando", false)):
		var tgt := find(int(bh.perseguir))
		if tgt != null and tgt.state != "morto":
			var spd := m.velocity.length()
			var want := (tgt.center() - m.position).normalized()
			m.velocity = turn_toward(m.velocity.normalized(), want, float(bh.get("taxa", 4.0)) * dt) * spd
	var back_after := float(bh.get("retornar_apos", 0.0))
	if back_after > 0.0 and not bool(bh.get("voltando", false)) and m.age >= back_after:
		bh.voltando = true
		m.hit_set.clear()
	if bool(bh.get("voltando", false)) and m.owner != null and m.owner.state != "morto":
		var to := m.owner.center() - m.position
		var spd2 := maxf(m.velocity.length(), 10.0)
		if to.length() < maxf(1.0, m.radius() + 0.6) or to.length() < spd2 * dt:
			var key := m.power.reserve_key()
			var back := m.power.reserve_props(m.owner).add_base(key, m.amount * float(bh.get("restituicao", 0.8)))
			bus.fx.emit("recolher", m.position, m.radius(), m.color, {"massa": m.uid, "dono": m.owner.uid})
			bus.record("poder", m.owner.nome, "%s recolheu o projétil (+%s)" % [m.owner.nome, PropertySet.fmt(back)], {})
			remove_mass(m, "voltou")
			return true
		m.velocity = turn_toward(m.velocity.normalized(), to.normalized(), 8.0 * dt) * spd2
		m.life = maxf(m.life, 1.0)
	if m.velocity.length_squared() > 0.0001:
		m.orient = m.velocity.normalized()
	return false


## Gira `cur` em direção a `want` no máximo `max_angle` radianos (funciona também com direções
## opostas, onde slerp não define o caminho: aí gira pelo lado de cima).
static func turn_toward(cur: Vector3, want: Vector3, max_angle: float) -> Vector3:
	var ang := cur.angle_to(want)
	if ang < 0.0001:
		return want
	var axis := cur.cross(want)
	if axis.length_squared() < 1e-8:
		axis = cur.cross(Vector3.UP) if absf(cur.dot(Vector3.UP)) < 0.98 else cur.cross(Vector3.RIGHT)
	return cur.rotated(axis.normalized(), minf(ang, max_angle)).normalized()


## Ricochete: reflete pela normal do que tocou, perde parte da energia.
func _ricochet(m: EnergyMass, hit_pos: Vector3, best: Dictionary, r: float) -> void:
	var n := Vector3.UP
	if best.has("estatico"):
		var st: Dictionary = best.estatico
		if st.tipo == "caixa":
			var box: AABB = st.aabb
			var c := box.get_center()
			var ext := box.size * 0.5 + Vector3.ONE * r
			var dd := hit_pos - c
			var rel := Vector3(absf(dd.x) / maxf(ext.x, 0.001), absf(dd.y) / maxf(ext.y, 0.001), absf(dd.z) / maxf(ext.z, 0.001))
			if rel.x >= rel.y and rel.x >= rel.z:
				n = Vector3(signf(dd.x), 0, 0)
			elif rel.y >= rel.z:
				n = Vector3(0, signf(dd.y), 0)
			else:
				n = Vector3(0, 0, signf(dd.z))
		else:
			var top: float = st.base.y + st.altura
			if hit_pos.y < top - r * 0.5:
				n = Vector3(hit_pos.x - st.base.x, 0, hit_pos.z - st.base.z).normalized()
	else:
		var x := hit_pos.x
		var z := hit_pos.z
		n = Vector3(ground_at(x - 0.5, z) - ground_at(x + 0.5, z), 1.0, ground_at(x, z - 0.5) - ground_at(x, z + 0.5)).normalized()
	if n.length_squared() < 0.5:
		n = Vector3.UP
	if m.velocity.dot(n) < 0.0:
		m.velocity = m.velocity.bounce(n)
	var loss := clampf(float(m.behavior.get("perda", 0.15)), 0.0, 0.95)
	m.velocity *= 1.0 - loss * 0.5
	m.amount *= 1.0 - loss
	m.behavior.ricochetes = int(m.behavior.get("ricochetes", 0)) - 1
	m.position = hit_pos + n * 0.05
	m.orient = m.velocity.normalized()
	m.hit_set.clear()
	bus.fx.emit("choque", hit_pos, maxf(m.radius(), 0.4) * 1.5, m.color, {"massa": m.uid, "ricochete": true})


## Massa em órbita: gira em volta do centro, bate em quem encostar (uma vez a cada 0,5 s por
## alvo) e bloqueia projéteis pelo choque entre massas.
func _tick_orbit(m: EnergyMass, dt_world: float) -> void:
	var dt := dt_world * effects.mass_time_scale(m)
	var c := find(int(m.orbit.get("centro", 0)))
	m.life -= dt
	if c == null or c.state == "morto" or m.life <= 0.0 or m.amount <= 0.5:
		dissipate_mass(m, float(m.power.def.get("restituicao_expirar", 0.0)))
		return
	var R := float(m.orbit.raio)
	m.orbit.angulo = float(m.orbit.angulo) + float(m.orbit.vel) / R * dt
	var a := float(m.orbit.angulo)
	var p0 := m.position
	var p1 := c.position + Vector3(cos(a) * R, float(m.orbit.altura), sin(a) * R)
	m.velocity = (p1 - p0) / maxf(dt, 0.0001)
	m.orient = m.velocity.normalized() if m.velocity.length_squared() > 0.0001 else m.orient
	m.position = p1
	if p0.distance_to(p1) > R * 1.5:
		return            # primeiro passo (saltou para a órbita): sem varredura
	var r := m.radius()
	var touches: Dictionary = m.orbit.toques
	for e in spatial.query(p1, r + 2.5):
		if e == m.owner or e == c or e.state == "morto" or (m.owner != null and allied(e.team, m.owner.team)):
			continue
		if clock.time - float(touches.get(e.uid, -10.0)) < 0.5:
			continue
		var cap: Array = e.capsule()
		var te := Sweep.vs_capsule(p0, p1, r, cap[0], cap[1], cap[2])
		if te < 0.0:
			continue
		touches[e.uid] = clock.time
		m.hit_set.erase(e.uid)
		if _mass_hits_entity(m, e, p0.lerp(p1, te)):
			return


# ------------------------------------------------------------------ cenário estático

func add_static_box(aabb: AABB, chave: String = "") -> void:
	statics.append({"tipo": "caixa", "aabb": aabb, "chave": chave})
	_sgrid_dirty = true


## Índice espacial do cenário estático (células de 64 m): uma cidade põe centenas de caixas, e
## projéteis, mira, desvio da IA e feixes só olham as das células que tocam. Refeito sozinho
## quando a lista muda (tamanho diferente ou alguém tirou/pôs pelas funções daqui).
const SGRID := 64.0
var _sgrid: Dictionary = {}
var _sgrid_n := -1
var _sgrid_dirty := true
var _sgrid_big: Array = []           # estáticos enormes (mais de 8×8 células): sempre testados


func _static_bounds(st: Dictionary) -> AABB:
	if st.tipo == "caixa":
		return st.aabb
	var b: Vector3 = st.base
	var r := float(st.raio)
	return AABB(Vector3(b.x - r, b.y, b.z - r), Vector3(r * 2.0, float(st.altura), r * 2.0))


func _rebuild_sgrid() -> void:
	_sgrid.clear()
	_sgrid_big.clear()
	for i in statics.size():
		var bb := _static_bounds(statics[i])
		var c0 := Vector2i(floori(bb.position.x / SGRID), floori(bb.position.z / SGRID))
		var c1 := Vector2i(floori(bb.end.x / SGRID), floori(bb.end.z / SGRID))
		if (c1.x - c0.x + 1) * (c1.y - c0.y + 1) > 64:
			_sgrid_big.append(i)
			continue
		for x in range(c0.x, c1.x + 1):
			for z in range(c0.y, c1.y + 1):
				var k := Vector2i(x, z)
				if not _sgrid.has(k):
					_sgrid[k] = []
				_sgrid[k].append(i)
	_sgrid_n = statics.size()
	_sgrid_dirty = false


## Estáticos que podem tocar a caixa (x, z) dada — os demais nem são olhados.
func statics_near(box: AABB) -> Array:
	if statics.size() < 24:
		return statics                     # arena comum: poucos, sem índice
	if _sgrid_dirty or _sgrid_n != statics.size():
		_rebuild_sgrid()
	var out := []
	var seen := {}
	var c0 := Vector2i(floori(box.position.x / SGRID), floori(box.position.z / SGRID))
	var c1 := Vector2i(floori(box.end.x / SGRID), floori(box.end.z / SGRID))
	if (c1.x - c0.x + 1) * (c1.y - c0.y + 1) > 400:
		return statics                     # consulta enorme: lista inteira
	for x in range(c0.x, c1.x + 1):
		for z in range(c0.y, c1.y + 1):
			for i in _sgrid.get(Vector2i(x, z), []):
				if not seen.has(i):
					seen[i] = true
					out.append(statics[i])
	for i in _sgrid_big:
		out.append(statics[i])
	return out


func statics_on_segment(a: Vector3, b: Vector3, r: float) -> Array:
	var box := AABB(a, Vector3.ZERO).expand(b).grow(r + 0.5)
	return statics_near(box)


## Mundo Principal: o cenário de um chunk sai junto com ele.
func remove_statics(chave: String) -> void:
	var kept: Array[Dictionary] = []
	for st in statics:
		if str(st.get("chave", "")) != chave:
			kept.append(st)
	statics = kept
	_sgrid_dirty = true


## Tira um estático específico (o mesmo dicionário que foi posto).
func remove_static(st: Dictionary) -> void:
	statics.erase(st)
	_sgrid_dirty = true


## Põe um estático já montado (devolve o próprio, para poder tirar depois).
func add_static(st: Dictionary) -> Dictionary:
	statics.append(st)
	_sgrid_dirty = true
	return st


func add_static_cylinder(base: Vector3, raio: float, altura: float) -> void:
	statics.append({"tipo": "cilindro", "base": base, "raio": raio, "altura": altura})
	_sgrid_dirty = true


## Sem corpo físico (headless): empurra a entidade para fora de pilares e caixas.
func resolve_static_overlap(e: EntityState) -> void:
	for s in statics_near(AABB(e.position - Vector3(2, 2, 2), Vector3(4, 4, 4))):
		if s.tipo == "cilindro":
			var d := Vector2(e.position.x - s.base.x, e.position.z - s.base.z)
			var min_d: float = s.raio + e.radius
			if d.length() < min_d and e.position.y < s.base.y + s.altura:
				var n := d.normalized() if d.length() > 0.001 else Vector2(1, 0)
				e.position.x = s.base.x + n.x * min_d
				e.position.z = s.base.z + n.y * min_d
		elif s.tipo == "caixa":
			var b: AABB = s.aabb.grow(e.radius)
			if b.has_point(e.position + Vector3.UP * 0.1):
				var c := b.get_center()
				var dx := (b.size.x * 0.5) - absf(e.position.x - c.x)
				var dz := (b.size.z * 0.5) - absf(e.position.z - c.z)
				if dx < dz:
					e.position.x = c.x + signf(e.position.x - c.x) * b.size.x * 0.5
				else:
					e.position.z = c.z + signf(e.position.z - c.z) * b.size.z * 0.5


## Raio contra cenário + entidades (mira). Retorna {pos, entidade}.
func raycast(from: Vector3, dir: Vector3, max_dist: float, ignore: EntityState) -> Dictionary:
	var to := from + dir.normalized() * max_dist
	var best_t := 2.0
	var hit_e: EntityState = null
	var tg := ground_hit(from, to, 0.0)
	if tg >= 0.0:
		best_t = tg
	for s in statics_on_segment(from, to, 0.0):
		var ts := Sweep.vs_aabb(from, to, 0.0, s.aabb) if s.tipo == "caixa" else Sweep.vs_cylinder(from, to, 0.0, s.base, s.raio, s.altura)
		if ts >= 0.0 and ts < best_t:
			best_t = ts
	for e in entities:
		if e == ignore or e.state == "morto":
			continue
		var cap := e.capsule()
		var te := Sweep.vs_capsule(from, to, 0.05, cap[0], cap[1], cap[2])
		if te >= 0.0 and te < best_t:
			best_t = te
			hit_e = e
	if best_t > 1.0:
		return {"pos": to, "entidade": null}
	return {"pos": from.lerp(to, best_t), "entidade": hit_e}


## Quebra referências cíclicas (entidade ↔ poder ↔ mundo) ao fechar a simulação.
func dispose() -> void:
	orgs = {}
	org_anchor = {}
	if org_listener != null:
		if bus != null and bus.defeated.is_connected(org_listener._on_defeated):
			bus.defeated.disconnect(org_listener._on_defeated)
		org_listener.w = null
		org_listener = null
	effects.clear()
	beams.clear()
	if evolution != null:
		evolution._tracked.clear()
	if life != null:
		life._tracked.clear()
	if items != null:
		items._disposing = true
		for uid in items.items:
			items.items[uid].portador = null
			items.items[uid].entidade = null
		items.items.clear()
	if events != null:
		events.active.clear()
		events.library.clear()
		events.generator = Callable()
	for m in masses:
		m.owner = null
		m.power = null
	masses.clear()
	for e in entities:
		for p in e.powers:
			p.world = null
			p.owner = null
			p.held_mass = null
		e.powers.clear()
		e.body = null
	entities.clear()
	statics.clear()
	# Os sistemas guardam o mundo e o mundo guarda os sistemas: sem cortar a volta, cada mundo
	# descartado (arena, cena do Cinema, teste) ficava inteiro na memória até o programa fechar.
	if combat != null:
		combat.world = null
	if status != null:
		status.world = null
	if sound != null:
		sound.world = null
	if effects != null:
		effects.w = null
	if events != null:
		events.w = null
	if items != null:
		items.w = null
	if evolution != null:
		evolution.w = null
	if life != null:
		life.w = null
	if interactions != null:
		interactions.w = null
	if beams != null:
		beams.w = null


# ------------------------------------------------------------------ snapshot

## Registro completo de uma entidade (o mesmo do instante salvo e das instâncias vivas do universo).
## embed_def: guarda a definição junto (instâncias vivas têm a própria cópia da definição).
func entity_record(e: EntityState, embed_def: bool = false) -> Dictionary:
	var pw := []
	for p in e.powers:
		if not p.item_uid.is_empty():
			continue                  # poder de item: volta com o item (ItemSystem)
		pw.append({"def_id": p.def.get("id", ""), "verbo": p.active_verb, "intensidade": p.intensity, "vars": p.vars.duplicate(true)})
	var src_def: Dictionary = e.base_def if not e.base_def.is_empty() else e.def
	return {
		"uid": e.uid, "def_id": e.def_id, "def": src_def if embed_def or e.def_id.is_empty() or not registry.has(e.def_id) else {},
		"equipe": e.team, "controle": e.controller,
		"pos": [e.position.x, e.position.y, e.position.z], "vel": [e.velocity.x, e.velocity.y, e.velocity.z],
		"frente": [e.facing.x, e.facing.y, e.facing.z], "estado": e.state, "retorno": e.revive_timer,
		"props": e.props.to_dict(), "poderes": pw, "estados": e.statuses.duplicate(true), "forma": e.form,
		"evolucao": evolution.to_dict(e), "vida": life.to_dict(e),
	}


## Recria uma entidade a partir do registro. prefer_embedded: usa a definição guardada no registro.
func restore_entity(ed: Dictionary, prefer_embedded: bool = false) -> EntityState:
	var embedded: Dictionary = ed.get("def", {})
	var src: Variant = embedded if prefer_embedded and not embedded.is_empty() else (ed.def_id if registry.has(str(ed.get("def_id", ""))) else embedded)
	if typeof(src) == TYPE_DICTIONARY and (src as Dictionary).is_empty():
		return null
	var was := _restoring
	_restoring = true
	var e := spawn(src, _v(ed.get("pos", [0, 0, 0])), int(ed.get("equipe", 0)), str(ed.get("controle", "nenhum")))
	_restoring = was
	if e == null:
		return null
	e.velocity = _v(ed.get("vel", [0, 0, 0]))
	e.facing = _v(ed.get("frente", [0, 0, -1]))
	e.state = str(ed.get("estado", "ativo"))
	e.revive_timer = float(ed.get("retorno", 0.0))
	e.props.from_dict(ed.get("props", {}))
	e.statuses = ed.get("estados", {}).duplicate(true)
	evolution.restore(e, ed.get("evolucao", {}))
	life.restore(e, ed.get("vida", {}))
	var pws: Array = ed.get("poderes", [])
	for i in mini(e.powers.size(), pws.size()):
		e.powers[i].active_verb = str(pws[i].get("verbo", e.powers[i].active_verb))
		e.powers[i].intensity = float(pws[i].get("intensidade", e.powers[i].intensity))
		e.powers[i].vars = pws[i].get("vars", {}).duplicate(true)
	return e


func to_snapshot() -> Dictionary:
	var ents := []
	for e in entities:
		if e.memory.has("item_uid"):
			continue                      # corpos de itens são recriados pelo ItemSystem
		ents.append(entity_record(e))
	var ms := []
	for m in masses:
		if m.removed:
			continue
		ms.append({
			"dono": m.owner.uid, "poder": m.owner.powers.find(m.power), "energia": m.amount, "forma": m.shape,
			"estado": m.state, "pos": [m.position.x, m.position.y, m.position.z], "vel": [m.velocity.x, m.velocity.y, m.velocity.z],
			"ori": [m.orient.x, m.orient.y, m.orient.z], "vida": m.life, "idade": m.age, "verbo": m.handler_verb,
			"poder_item": m.power.item_uid,
			"comportamento": m.behavior.duplicate(true), "orbita": _orbit_record(m), "troca": m.override.duplicate(true),
		})
	return {
		"tipo_snapshot": "arena", "schema_version": DefTypes.SCHEMA_VERSION, "universo": universe.get("id", ""),
		"relogio": clock.to_dict(), "entidades": ents, "massas": ms, "itens": items.to_dict(),
		"reservas_compartilhadas": _pools_to_dict(),
	}


func _orbit_record(m: EnergyMass) -> Dictionary:
	if m.orbit.is_empty():
		return {}
	var o := m.orbit.duplicate(true)
	o.erase("toques")
	return o


func _pools_to_dict() -> Dictionary:
	var out := {}
	for k in shared_pools:
		var ps: PropertySet = shared_pools[k]
		out[k] = ps.to_dict()
	return out


func from_snapshot(s: Dictionary) -> PackedStringArray:
	var problems := PackedStringArray()
	_restoring = true
	items.clear()
	for e in entities.duplicate():
		remove_entity(e)
	masses.clear()
	beams.clear()
	clock.from_dict(s.get("relogio", {}))
	shared_pools.clear()
	var pools: Dictionary = s.get("reservas_compartilhadas", {})
	for k in pools:
		var ps := PropertySet.new()
		ps.from_dict(pools[k])
		shared_pools[str(k)] = ps
	var by_uid := {}
	for ed in s.get("entidades", []):
		var e := restore_entity(ed)
		if e == null:
			problems.append("entidade ausente: %s" % ed.get("def_id", "?"))
			continue
		by_uid[int(ed.uid)] = e
	problems.append_array(items.from_dict(s.get("itens", []), by_uid))
	_restoring = false
	for md in s.get("massas", []):
		var owner: EntityState = by_uid.get(int(md.dono))
		var p: PowerInstance = null
		if owner != null and not str(md.get("poder_item", "")).is_empty():
			for op in owner.powers:
				if op.item_uid == str(md.poder_item):
					p = op
		elif owner != null and int(md.poder) >= 0 and int(md.poder) < owner.powers.size():
			p = owner.powers[int(md.poder)]
		if p == null:
			problems.append("massa sem dono")
			continue
		var m := create_mass(owner, p, _v(md.pos), float(md.energia), str(md.forma), str(md.estado) == "na_mao")
		m.state = str(md.estado)
		m.velocity = _v(md.vel)
		m.orient = _v(md.ori)
		m.life = float(md.vida)
		m.age = float(md.idade)
		m.handler_verb = str(md.verbo)
		m.override = (md.get("troca", {}) as Dictionary).duplicate(true)
		m.behavior = (md.get("comportamento", {}) as Dictionary).duplicate(true)
		if m.behavior.has("perseguir"):
			var tgt: EntityState = by_uid.get(int(m.behavior.perseguir))
			if tgt != null:
				m.behavior.perseguir = tgt.uid
			else:
				m.behavior.erase("perseguir")
		var ob: Dictionary = md.get("orbita", {})
		if not ob.is_empty():
			var center: EntityState = by_uid.get(int(ob.get("centro", 0)))
			if center != null:
				m.orbit = ob.duplicate(true)
				m.orbit.centro = center.uid
				m.orbit.toques = {}
	return problems


static func _v(a: Variant) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2])) if typeof(a) == TYPE_ARRAY and a.size() >= 3 else Vector3.ZERO
