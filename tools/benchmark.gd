extends SceneTree
## Benchmark real de quadros (rodar na máquina do criador, não no editor):
##   godot --path . --rendering-method mobile --script res://tools/benchmark.gd -- 10 20
## argumentos: número de combatentes, segundos de medição (após 3 s de aquecimento).
## Grava user://forja/benchmarks/<renderizador>_<n>.json com p50/p95/p99 do tempo de quadro.

var _n := 10
var _secs := 20.0
var _t := 0.0
var _times: Array[float] = []
var _started := false


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		_n = int(a[0])
	if a.size() > 1:
		_secs = float(a[1])


func _process(delta: float) -> bool:
	if not _started:
		_started = true
		var forja = root.get_node("Forja")
		var g := EncounterGenerator.new(forja.registry)
		var r := g.generate(4242, {"modo": "batalha", "fonte": "mistura"})
		var enc: Dictionary = r.encontro
		var extra := []
		for i in maxi(0, _n - 1 - enc.inimigos.size()):
			var src: Dictionary = enc.inimigos[i % enc.inimigos.size()]
			var e := src.duplicate(true)
			var ang := TAU * i / maxf(1.0, _n)
			e.pos = [cos(ang) * 14.0, 0.0, sin(ang) * 14.0]
			extra.append(e)
		enc.inimigos.append_array(extra)
		forja.nav = {"encontro": enc, "captura": true}
		change_scene_to_file("res://scenes/arena.tscn")
		return false
	_t += delta
	if _t > 3.0:
		_times.append(delta * 1000.0)
	if _t > 3.0 + _secs:
		_times.sort()
		var method := RenderingServer.get_current_rendering_method()
		var res := {
			"renderizador": method, "combatentes": _n, "amostras": _times.size(),
			"p50_ms": _times[_times.size() / 2], "p95_ms": _times[int(_times.size() * 0.95)], "p99_ms": _times[int(_times.size() * 0.99)],
			"gpu": RenderingServer.get_video_adapter_name(), "memoria_estatica_mb": OS.get_static_memory_usage() / 1048576.0,
			"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			"data": Time.get_datetime_string_from_system(),
		}
		var path := "user://forja/benchmarks/%s_%d.json" % [method, _n]
		AtomicFile.write_json(path, res)
		print("BENCHMARK ", JSON.stringify(res))
		print("salvo em ", ProjectSettings.globalize_path(path))
		return true
	return false
