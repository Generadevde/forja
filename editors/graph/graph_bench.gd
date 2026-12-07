class_name GraphBench
extends RefCounted
## Bancada de teste do editor de grafo: roda o grafo como verbo de um poder descartável,
## num mundo de teste com um alvo à frente, e devolve o trace passo a passo + o que mudou.
## Nada é salvo. Usa o mesmo SimWorld/PowerVM do jogo (não existe simulação paralela).

var registry: ContentRegistry
var world: SimWorld
var caster: EntityState
var target: EntityState
var steps: Array[Dictionary] = []     # {t, evento, no, op, info, falha}
var report: Dictionary = {}


func _init(p_registry: ContentRegistry) -> void:
	registry = p_registry


## Monta um poder mínimo com este grafo como único verbo (e o poder de origem como base, se houver).
static func test_power(graph: Dictionary, base_power: Dictionary = {}) -> Dictionary:
	var p: Dictionary = base_power.duplicate(true) if not base_power.is_empty() else {
		"id": "teste:poder.bancada", "tipo": "poder", "schema_version": 1, "revision": 1, "nome": "Bancada",
		"cor": "#ffcc55", "reserva": "energia",
		"propriedades_concedidas": {"energia_max": {"tipo": "float", "base": 1000, "min": 1, "teto": "sem_teto"},
			"energia": {"tipo": "float", "base": 1000, "min": 0, "max_de": "energia_max", "regen": 50, "barra": true}},
		"formas": {"esfera": {"rotulo": "Esfera", "raio_base": 0.24, "raio_mult": 1.0, "dano_mult": 1.0, "velocidade_mult": 1.0, "visual": "esfera"},
			"lanca": {"rotulo": "Lança", "raio_base": 0.24, "raio_mult": 0.55, "dano_mult": 1.35, "velocidade_mult": 1.6, "perfura": 1, "visual": "lanca"},
			"muralha": {"rotulo": "Muralha", "raio_base": 0.24, "raio_mult": 1.0, "dano_mult": 0.5, "velocidade_mult": 0.6, "bloqueia": true, "largura": 3.2, "altura": 2.4, "visual": "muralha"}},
		"parametros": {"potencia": 1.0, "velocidade": 34, "duracao": 7},
		"intensidade_inicial": 1.0, "energia_referencia": 25, "massa_max": 400, "vida_projetil": 3.5,
	}
	p.id = "teste:poder.bancada"
	p.verbos = [{"id": "teste", "nome": str(graph.get("nome", "Teste")), "grafo_embutido": graph}]
	p.aplicacoes = []
	p.verbo_padrao = "teste"
	p.verbo_primario = "teste"
	p.verbo_impacto = "teste"
	return p


## Executa: pressionar, segurar 'hold' segundos, soltar, depois observa 'after' segundos.
func run(graph: Dictionary, hold: float = 0.5, after: float = 1.0, base_power: Dictionary = {}) -> Dictionary:
	dispose()
	PowerInstance.clear_cache()
	world = SimWorld.new(registry)
	world.trace_powers = true
	var hero: Dictionary = registry.get_def("base:entidade.jhon_black").duplicate(true)
	hero.poderes = [test_power(graph, base_power)]
	caster = world.spawn(hero, Vector3.ZERO, 0, "nenhum")
	target = world.spawn("base:entidade.jhon_black", Vector3(0, 0, -6), 1, "nenhum")
	target.facing = Vector3.BACK
	caster.facing = Vector3.FORWARD
	caster.intent.aim_dir = Vector3.FORWARD
	caster.intent.aim_point = target.center()
	var p := caster.power()
	# Sem regeneração na bancada: "energia gasta" mede o custo real do verbo.
	caster.props.add_modifier({"chave": "energia@regen", "op": "sobrescrever", "valor": 0, "fonte": "bancada"})
	var compile_errors := []
	for r in p.report:
		compile_errors.append_array(r.erros)
	var i0 := target.props.num("integridade")
	var e0 := caster.props.num("energia") if caster.props.has("energia") else 0.0
	var masses_max := 0
	var statuses := {}
	caster.intent.channel_pressed = true
	caster.intent.channel_held = hold > 0.0
	var n_hold := maxi(1, int(round(hold * 60.0)))
	for i in n_hold:
		caster.intent.channel_held = hold > 0.0
		world.step(world.clock.step(1.0 / 60.0))
		masses_max = maxi(masses_max, world.masses.size())
	caster.intent.channel_held = false
	caster.intent.channel_released = true
	world.step(world.clock.step(1.0 / 60.0))
	for i in int(round(after * 60.0)):
		world.step(world.clock.step(1.0 / 60.0))
		masses_max = maxi(masses_max, world.masses.size())
		for s in target.statuses:
			statuses[s] = true
	steps.clear()
	for tr in p.trace:
		for st in tr.passos:
			steps.append({"t": snappedf(float(tr.t), 0.001), "evento": str(tr.evento), "no": str(st.no), "op": str(st.op),
				"info": st.get("info", {}), "falha": st.get("falha", null)})
	report = {"erros_compilacao": compile_errors, "passos": steps.size(),
		"dano_no_alvo": snappedf(i0 - target.props.num("integridade"), 0.01),
		"energia_gasta": snappedf(e0 - (caster.props.num("energia") if caster.props.has("energia") else 0.0), 0.01),
		"massas_max": masses_max, "estados_no_alvo": statuses.keys(), "campos": world.effects.fields.size(),
		"invocados": world.effects.summons_of(caster).size(), "alvo_deslocado": snappedf(target.position.distance_to(Vector3(0, 0, -6)), 0.01),
		"falhas": steps.filter(func(s: Dictionary) -> bool: return s.falha != null).map(func(s: Dictionary) -> String: return "%s: %s" % [s.no, s.falha])}
	return report


func dispose() -> void:
	if world != null:
		world.dispose()
	world = null
	caster = null
	target = null
