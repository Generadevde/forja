extends SceneTree
## Etapa G (cap. 32, seção 46): medição com 10, 50, 100 e 500 entidades, separando
##   registradas (instâncias do universo, simulação distante),
##   fisicamente ativas (no mundo, com IA de combate),
##   com vida própria (no mundo, sem ameaça: treinam, buscam itens),
##   itens (exemplares no chão e carregados).
## Uso: godot --headless --path . --script res://tools/benchmark_entidades.gd
## Sem renderização: mede só a simulação (CPU). Números de GPU vêm do benchmark.sh no hardware real.

var _done := false


## No primeiro quadro (o autoload Forja já carregou a biblioteca).
func _process(_delta: float) -> bool:
	if _done:
		return true
	_done = true
	_run()
	return true


func _run() -> void:
	var forja = root.get_node("Forja")
	var reg: ContentRegistry = forja.registry
	var lines := PackedStringArray()
	lines.append("FORJA %s — simulação (sem render) — %s" % [forja.VERSION, OS.get_processor_name()])
	for n in [10, 50, 100, 500]:
		lines.append(_registered(reg, n))
	for n in [10, 50, 100]:
		lines.append(_active(reg, n, false))
	for n in [10, 50, 100]:
		lines.append(_active(reg, n, true))
	for n in [100, 500]:
		lines.append(_items(reg, n))
	for l in lines:
		print(l)
	var f := FileAccess.open("user://benchmark_entidades.txt", FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(lines) + "\n")


func _registered(reg: ContentRegistry, n: int) -> String:
	var root_dir := "user://bench_universo"
	var s := UniverseSession.open(reg, "base:universo.exemplos", root_dir)
	var regions := s.regions()
	for i in n:
		var id := "base:entidade.aprendiz" if i % 3 != 0 else "base:entidade.habitante"
		s.add_instance(id, str(regions[i % regions.size()].id), Vector3(randf_range(-20, 20), 0, randf_range(-20, 20)), i % 3)
	s.loaded_region = ""
	var t0 := Time.get_ticks_usec()
	s.advance(24.0 * 30, 7)
	var month_ms := (Time.get_ticks_usec() - t0) / 1000.0
	t0 = Time.get_ticks_usec()
	s.advance(24.0 * 365, 8)
	var year_ms := (Time.get_ticks_usec() - t0) / 1000.0
	return "registradas %4d: 30 dias distantes %8.0f ms | 1 ano %8.0f ms" % [n, month_ms, year_ms]


func _active(reg: ContentRegistry, n: int, life: bool) -> String:
	var w := SimWorld.new(reg)
	w.arena_radius = 60.0
	for i in n:
		var a := float(i) / float(n) * TAU
		var pos := Vector3(cos(a), 0, sin(a)) * (8.0 + float(i % 7) * 4.0)
		if life:
			w.spawn("base:entidade.aprendiz", pos, 0, "ia")
		else:
			w.spawn("base:entidade.jhon_black" if i % 2 == 0 else "base:entidade.vilg_bronze", pos, i % 2, "ia")
	if life:
		for i in maxi(2, n / 10):
			w.items.create("base:item.saco_pancadas", Vector3(randf_range(-30, 30), 0, randf_range(-30, 30)))
			w.items.create("base:item.espada_simples", Vector3(randf_range(-30, 30), 0, randf_range(-30, 30)))
	var times: Array[float] = []
	for k in 300:
		var t0 := Time.get_ticks_usec()
		w.step(w.clock.step(1.0 / 60.0))
		times.append((Time.get_ticks_usec() - t0) / 1000.0)
	times.sort()
	w.dispose()
	return "%s %4d: passo p50 %6.2f ms | p99 %6.2f ms" % ["com vida própria" if life else "ativas (combate)", n, times[times.size() / 2], times[int(times.size() * 0.99)]]


func _items(reg: ContentRegistry, n: int) -> String:
	var w := SimWorld.new(reg)
	var holders: Array[EntityState] = []
	for i in 10:
		var e := w.spawn("base:entidade.jhon_black", Vector3(i * 3.0, 0, 0), 0, "nenhum")
		e.props.set_base("forca", 5000.0)
		e.def = e.def.duplicate(true)
		e.def.inventario = {"modo": "ilimitado"}
		holders.append(e)
	for i in n:
		var it := w.items.create("base:item.pocao_vital" if i % 2 == 0 else "base:item.cajado_chamas", Vector3(randf_range(-25, 25), 0, randf_range(-25, 25)))
		if i % 2 == 1:
			var h := holders[i % holders.size()]
			h.position = it.entidade.position + Vector3(0.3, 0, 0)
			w.items.pick_up(h, it)
	var times: Array[float] = []
	for k in 300:
		var t0 := Time.get_ticks_usec()
		w.step(w.clock.step(1.0 / 60.0))
		times.append((Time.get_ticks_usec() - t0) / 1000.0)
	times.sort()
	w.dispose()
	return "itens %4d (metade carregados): passo p50 %6.2f ms | p99 %6.2f ms" % [n, times[times.size() / 2], times[int(times.size() * 0.99)]]
