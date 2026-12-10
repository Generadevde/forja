class_name PowerInstance
extends RefCounted
## Um poder concedido a UMA entidade: definição compartilhada + estado próprio.
## Verbos e aplicações vêm dos dados. Nada aqui sabe o que "condensar" significa.

const TRACE_MAX := 80
static var _compile_cache: Dictionary = {}

var def: Dictionary = {}
var owner: EntityState = null
var world: SimWorld = null
var verbs: Dictionary = {}            # id -> {id, nome, icone, programa, params, grafo_params, ia, erros, avisos}
var verb_order: Array[String] = []
var apps: Array[Dictionary] = []
var active_verb: String = ""
var vars: Dictionary = {}
var held_mass: EnergyMass = null
var intensity: float = 1.0
var channel: Dictionary = {}
var trace_enabled: bool = false
var trace: Array[Dictionary] = []
var report: Array[Dictionary] = []    # problemas de compilação por verbo
var expires_in: float = -1.0          # poderes temporários (cópias)
var uses: Dictionary = {}             # verbo -> vezes acionado com sucesso (depurador, testes de IA)
var _interval_t: Dictionary = {}
var item_uid := ""                    # poder concedido por um item (Etapa C): não vai no snapshot da entidade
var reserve_owner: PropertySet = null # reserva fora do portador (a do próprio item); null = a do portador
var mastery_mult: Dictionary = {}     # aspecto da maestria -> multiplicador (EvolutionSystem)


static func build(p_def: Dictionary, registry: ContentRegistry, p_owner: EntityState) -> PowerInstance:
	var p := PowerInstance.new()
	p.def = p_def
	p.owner = p_owner
	var allowed: Array = p_def.get("operacoes_permitidas", [])
	for v in p_def.get("verbos", []):
		var graph: Dictionary = {}
		var gkey := ""
		if v.has("grafo_embutido"):
			graph = v.grafo_embutido
			gkey = "emb:%s:%s" % [p_def.get("id", ""), JSON.stringify(graph).sha256_text()]
		elif registry != null:
			graph = registry.get_def(str(v.grafo))
			gkey = "%s@%s" % [v.grafo, graph.get("revision", 0)]
		var entry := {"id": v.id, "nome": v.get("nome", v.id), "icone": v.get("icone", ""),
			"params": v.get("params", {}), "grafo_params": {}, "ia": {}, "programa": {}, "erros": [], "avisos": []}
		if graph.is_empty():
			entry.erros = [{"no": "", "msg": "grafo '%s' não encontrado" % v.get("grafo", "?")}]
		else:
			for pn in graph.get("parametros", {}):
				entry.grafo_params[pn] = graph.parametros[pn].get("padrao") if typeof(graph.parametros[pn]) == TYPE_DICTIONARY else graph.parametros[pn]
			entry.ia = graph.get("ia", {}).duplicate(true)
			entry.ia.merge(v.get("ia", {}), true)
			var ck := "%s|%s" % [gkey, ",".join(PackedStringArray(allowed))]
			if not _compile_cache.has(ck):
				_compile_cache[ck] = PowerCompiler.new().compile(graph, allowed)
			entry.programa = _compile_cache[ck]
			entry.erros = entry.programa.erros
			entry.avisos = entry.programa.avisos
		if not entry.erros.is_empty() or not entry.avisos.is_empty():
			p.report.append({"verbo": v.id, "erros": entry.erros, "avisos": entry.avisos})
		p.verbs[v.id] = entry
		p.verb_order.append(v.id)
	for a in p_def.get("aplicacoes", []):
		p.apps.append(a)
	p.active_verb = str(p_def.get("verbo_padrao", p.verb_order[0] if not p.verb_order.is_empty() else ""))
	p.intensity = clampf(float(p_def.get("intensidade_inicial", 0.6)), intensity_min(p_def), intensity_max(p_def))
	return p


static func clear_cache() -> void:
	_compile_cache.clear()


static func intensity_min(d: Dictionary) -> float:
	return float(d.get("intensidade_min", 0.1))


static func intensity_max(d: Dictionary) -> float:
	return float(d.get("intensidade_max", 1.0))


func change_intensity(steps: int) -> void:
	if steps == 0:
		return
	var f := pow(1.2, steps)
	intensity = clampf(intensity * f, intensity_min(def), max_intensity())


## Teto de intensidade desta instância: a maestria (aspecto "intensidade") pode subir o teto.
func max_intensity() -> float:
	return intensity_max(def) * float(mastery_mult.get("intensidade", 1.0))


func color() -> Color:
	return Color.html(str(def.get("cor", "#ff2238")))


func reserve_key() -> String:
	return str(def.get("reserva", "energia"))


## Onde fica a reserva deste poder: no portador (padrão), no item que concede o poder ou numa
## reserva COMPARTILHADA (§223): `reserva_compartilhada` = {"escopo": "equipe"|"grupo"|"mundo",
## "grupo": "…", "max": 300, "inicial": 300, "regen": 5} — todos que usam a mesma chave gastam do
## mesmo poço (um culto que alimenta o mesmo ritual, uma equipe que divide a bateria).
func reserve_props(caster: EntityState) -> PropertySet:
	if reserve_owner != null:
		return reserve_owner
	if def.has("reserva_compartilhada") and caster != null and world != null:
		return world.shared_pool(def.reserva_compartilhada, reserve_key(), caster)
	return caster.props


func has_verb(id: String) -> bool:
	return verbs.has(id) and not verbs[id].programa.is_empty() and verbs[id].erros.is_empty()


## Verbo cujo papel de IA bate com o pedido (ex.: "ataque_distancia").
func verbs_with_role(role: String) -> Array[String]:
	var out: Array[String] = []
	for id in verb_order:
		if str(verbs[id].ia.get("papel", "")) == role and has_verb(id):
			out.append(id)
	return out


# ----------------------------------------------------------- canal de comando

func select_verb(id: String) -> void:
	if verbs.has(id) and id != active_verb:
		cancel_channel()
		active_verb = id


func press_verb(id: String = "") -> void:
	var v := id if not id.is_empty() else active_verb
	if not has_verb(v):
		return
	cancel_channel()
	channel = {"tipo": "verbo", "verbo": v, "tempo": 0.0, "step_params": {}}
	_count(v)
	run(v, "pressionar", {})


func hold(dt: float) -> void:
	if channel.is_empty():
		return
	channel.tempo += dt
	run(channel.verbo, "segurar", channel.step_params, {"dt": dt, "tempo": channel.tempo})


func release() -> void:
	if channel.is_empty():
		return
	var ch := channel
	# Toque rápido num verbo de segurar (anexo 09.3): vale como carga mínima, não como nada.
	# Sem isso, tocar a tecla da Lança lançava uma lança quase invisível que não fazia efeito.
	var min_hold := float(def.get("carga_minima", 0.3))
	if float(ch.get("tempo", 0.0)) < min_hold and verbs.has(str(ch.verbo)) \
			and (verbs[str(ch.verbo)].programa.get("entradas", {}) as Dictionary).has("segurar"):
		var missing := min_hold - float(ch.get("tempo", 0.0))
		ch.tempo = min_hold
		run(str(ch.verbo), "segurar", ch.get("step_params", {}), {"dt": missing, "tempo": min_hold})
	channel = {}
	run(ch.verbo, "soltar", ch.step_params, {"tempo": ch.tempo})
	if ch.tipo == "app":
		_continue_app(ch.app, ch.passo + 1)


func cancel_channel() -> void:
	if channel.is_empty():
		return
	var ch := channel
	channel = {}
	run(ch.verbo, "cancelar", ch.step_params, {"tempo": ch.tempo})


## Aplicação = macro de verbos existentes. Passos "segurar" ficam ativos até soltar.
func press_app(slot: int) -> void:
	if slot < 0 or slot >= apps.size():
		return
	cancel_channel()
	_continue_app(slot, 0)


func _continue_app(slot: int, from: int) -> void:
	var steps: Array = apps[slot].get("passos", [])
	for i in range(from, steps.size()):
		var s: Dictionary = steps[i]
		var v := str(s.get("verbo", ""))
		if not has_verb(v):
			continue
		var sp: Dictionary = s.get("params", {})
		_count(v)
		if str(s.get("modo", "uma_vez")) == "segurar":
			channel = {"tipo": "app", "app": slot, "passo": i, "verbo": v, "tempo": 0.0, "step_params": sp}
			run(v, "pressionar", sp)
			return
		run(v, "pressionar", sp)
		run(v, "soltar", sp, {"tempo": 0.0})


func _count(v: String) -> void:
	uses[v] = int(uses.get(v, 0)) + 1
	if world != null and world.evolution != null and owner != null:
		world.evolution.power_used(owner, self, v)


## Executa um evento de um verbo. extra: dt, tempo, massa, alvo, ponto.
func run(verb_id: String, event: String, step_params: Dictionary, extra: Dictionary = {}) -> Dictionary:
	if world == null or not verbs.has(verb_id):
		return {"ok": false}
	var v: Dictionary = verbs[verb_id]
	if v.programa.is_empty() or not v.erros.is_empty():
		return {"ok": false}
	var ctx := PowerContext.new()
	ctx.world = world
	ctx.power = self
	ctx.caster = owner
	ctx.verb_id = verb_id
	ctx.step_params = step_params
	ctx.dt = float(extra.get("dt", 0.0))
	ctx.hold_time = float(extra.get("tempo", 0.0))
	ctx.event_mass = extra.get("massa", null)
	ctx.event_target = extra.get("alvo", null)
	ctx.event_point = extra.get("ponto", Vector3.ZERO)
	ctx.event_amount = float(extra.get("quantidade", 0.0))
	ctx.event_source = extra.get("fonte", null)
	ctx.intensity = intensity
	if trace_enabled:
		ctx.trace = []
	var res := world.vm.run(v.programa, event, ctx)
	if trace_enabled and not ctx.trace.is_empty():
		trace.append({"t": world.clock.time, "verbo": verb_id, "evento": event, "passos": ctx.trace, "ok": res.ok, "erro": res.get("erro", "")})
		while trace.size() > TRACE_MAX:
			trace.pop_front()
	return res


## Dispara um evento reativo em todos os verbos que o tratam (receber_dano, derrotado…).
func fire_event(event: String, extra: Dictionary) -> void:
	for id in verb_order:
		if has_verb(id) and verbs[id].programa.get("entradas", {}).has(event):
			run(id, event, {}, extra)


## Verbos passivos com evento "intervalo" (regeneração, auras, armadilhas).
func tick_passive(dt: float) -> void:
	for id in verb_order:
		if not has_verb(id) or not verbs[id].programa.get("entradas", {}).has("intervalo"):
			continue
		var every := maxf(0.05, float(param(id, {}, "intervalo", 1.0)))
		_interval_t[id] = float(_interval_t.get(id, 0.0)) + dt
		if _interval_t[id] >= every:
			_interval_t[id] -= every
			run(id, "intervalo", {}, {"dt": every})


## Ordem de busca: passo da aplicação → verbo → poder → padrão do grafo → padrão do nó.
func param(verb_id: String, step_params: Dictionary, name: String, default: Variant) -> Variant:
	return _mastered(name, _param_raw(verb_id, step_params, name, default))


func _param_raw(verb_id: String, step_params: Dictionary, name: String, default: Variant) -> Variant:
	if step_params.has(name):
		return step_params[name]
	var v: Dictionary = verbs.get(verb_id, {})
	if v.get("params", {}).has(name):
		return v.params[name]
	var pp: Dictionary = def.get("parametros", {})
	if pp.has(name):
		return pp[name]
	if v.get("grafo_params", {}).has(name):
		return v.grafo_params[name]
	return default


## Maestria (cap. 32, seção 20): multiplica só os parâmetros numéricos dos aspectos escolhidos.
func _mastered(name: String, value: Variant) -> Variant:
	if mastery_mult.is_empty() or not (typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT):
		return value
	for aspect in mastery_mult:
		if name in EvolutionSystem.ASPECT_PARAMS.get(aspect, []):
			return float(value) * float(mastery_mult[aspect])
	return value


func shapes() -> Array:
	return def.get("formas", {}).keys()
