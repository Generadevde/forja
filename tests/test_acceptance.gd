extends ForjaTest
## Critérios de aceitação do documento mestre (cap. 23), exercitados pela mesma API
## que as Forjas usam — sem nenhum GDScript específico de personagem.


func test_criterio_1_criar_salvar_reabrir_jogar() -> void:
	var dir := tmp_dir.path_join("aceite")
	wipe(dir)
	var reg := ContentRegistry.new("res://content/base", dir)
	reg.load_all()
	# 1) Poder novo por composição de verbos existentes (o que a Forja de Poderes grava).
	var p := DefTypes.new_def("poder", "Lâmina Azul")
	p.merge({
		"cor": "#2a9bff", "reserva": "energia", "verbo_padrao": "condensar", "verbo_primario": "projetar", "verbo_impacto": "projetar",
		"propriedades_concedidas": {
			"energia_max": {"tipo": "float", "base": 200, "min": 1},
			"energia": {"tipo": "float", "base": 200, "min": 0, "max_de": "energia_max", "regen": 30, "barra": true}},
		"formas": {"lamina": PowerGenerator.SHAPES.lamina.duplicate(true)},
		"parametros": {"potencia": 1.4, "velocidade": 40},
		"verbos": [
			{"id": "condensar", "nome": "Condensar", "grafo": "base:grafo.condensar", "params": {"taxa": 150, "forma": "lamina"}},
			{"id": "projetar", "nome": "Projetar", "grafo": "base:grafo.projetar"}],
		"aplicacoes": [{"id": "corte", "nome": "Corte", "passos": [{"verbo": "condensar", "modo": "segurar"}, {"verbo": "projetar"}]}],
	})
	check(reg.save_def(p).ok, "salva poder novo")
	# 2) Personagem novo com aparência própria.
	var h := DefTypes.new_def("entidade", "Aria Vento")
	h.merge({"universo": "base:universo.exemplos", "poderes": [p.id], "canon": "teste",
		"corpo": {"altura": 1.72, "quadril": 1.15, "ombros": 0.9, "cabelo": "longo", "cores": {"pele": "#e0ac7e", "emissao": "#2a9bff"}},
		"propriedades": {"forca": {"base": 22}}, "derrota": {"politica": "incapacitar", "segundos": 4}})
	check(reg.save_def(h).ok, "salva personagem novo")
	# 3) "Fecha e reabre": nova biblioteca lendo do disco.
	var reg2 := ContentRegistry.new("res://content/base", dir)
	reg2.load_all()
	eq(reg2.load_errors.size(), 0, "reabre sem erros")
	check(reg2.has(h.id) and reg2.has(p.id), "personagem e poder voltaram")
	# 4) Joga: entra na arena e acerta o boneco com o poder novo.
	var w := SimWorld.new(reg2)
	var hero := w.spawn(h.id, Vector3.ZERO, 0, "nenhum")
	var dummy := w.spawn("base:entidade.boneco", Vector3(0, 0, -9), 1)
	dummy.props.add_modifier({"chave": "integridade@regen", "op": "sobrescrever", "valor": 0, "fonte": "teste"})
	hero.facing = Vector3(0, 0, -1)
	var i0 := dummy.props.num("integridade")
	hero.intent.aim_point = dummy.center()
	hero.intent.aim_dir = (dummy.center() - hero.socket("mao_d")).normalized()
	hero.intent.app_slot = 0
	hero.intent.app_pressed = true
	run_for(w, 0.6, func(_i):
		hero.intent.app_held = true
		hero.intent.aim_point = dummy.center()
		hero.intent.aim_dir = (dummy.center() - hero.socket("mao_d")).normalized())
	hero.intent.app_held = false
	run_for(w, 1.0, func(_i):
		hero.intent.aim_point = dummy.center()
		hero.intent.aim_dir = (dummy.center() - hero.socket("mao_d")).normalized())
	check(dummy.props.num("integridade") < i0 - 20.0, "poder novo causou dano (%.0f → %.0f)" % [i0, dummy.props.num("integridade")])
	check(hero.powers[0].report.is_empty(), "poder novo compila sem erros")


func test_desempenho_simulacao_headless() -> void:
	# Não é meta de FPS (isso é medido no hardware real com tools/benchmark.sh):
	# só garante que 40 combatentes com IA e poderes cabem folgados no orçamento de CPU.
	var reg := make_registry("lib_perf")
	var w := SimWorld.new(reg)
	for i in 40:
		var a := TAU * i / 40.0
		w.spawn("base:entidade.jhon_black" if i % 2 == 0 else "base:entidade.vilg_bronze", Vector3(cos(a) * 18.0, 0, sin(a) * 18.0), i % 2, "ia")
	var times: Array[float] = []
	for k in 60 * 6:
		var t0 := Time.get_ticks_usec()
		w.step(w.clock.step(1.0 / 60.0))
		times.append((Time.get_ticks_usec() - t0) / 1000.0)
	times.sort()
	var p50 := times[times.size() / 2]
	var p99 := times[int(times.size() * 0.99)]
	print("    desempenho: 40 entidades IA — passo p50 %.2f ms, p99 %.2f ms, massas ativas %d" % [p50, p99, w.masses.size()])
	check(p50 < 16.0, "passo mediano da simulação abaixo de 16 ms com 40 entidades (%.2f ms)" % p50)
