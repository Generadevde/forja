extends SceneTree
## Executor de testes headless:
##   godot --headless --path . --script res://tests/run_tests.gd [-- filtro]
## Sai com código 1 se algum teste falhar. Grava tests/ultimo_resultado.txt.

func _initialize() -> void:
	var filter := ""
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		filter = args[0]
	var files: Array[String] = []
	var d := DirAccess.open("res://tests")
	for f in d.get_files():
		if f.begins_with("test_") and f.ends_with(".gd"):
			files.append(f)
	files.sort()
	var total := 0
	var failed := 0
	var checks := 0
	var lines: Array[String] = []
	var t0 := Time.get_ticks_msec()
	for f in files:
		var script: GDScript = load("res://tests/" + f)
		if script == null or not script.can_instantiate():
			lines.append("ERRO  %s não compilou" % f)
			failed += 1
			continue
		for m in script.get_script_method_list():
			var name: String = m.name
			if not name.begins_with("test_"):
				continue
			if not filter.is_empty() and not (f + "::" + name).contains(filter):
				continue
			var inst: ForjaTest = script.new()
			inst.tree = self
			var t1 := Time.get_ticks_msec()
			inst.call(name)
			ForjaUUID.clear_test_seed()      # a seed fixa de um teste não vaza para o próximo
			total += 1
			checks += inst.checks
			var ms := Time.get_ticks_msec() - t1
			if inst.checks == 0:
				inst.failures.append("nenhuma verificação executada — provável erro de script (veja a saída acima)")
			if inst.failures.is_empty():
				lines.append("ok    %s::%s (%d verificações, %d ms)" % [f, name, inst.checks, ms])
			else:
				failed += 1
				lines.append("FALHA %s::%s" % [f, name])
				for fl in inst.failures:
					lines.append("        - " + fl)
	var summary := "%d testes, %d verificações, %d falhas (%d ms) — Godot %s" % [total, checks, failed, Time.get_ticks_msec() - t0, Engine.get_version_info().string]
	lines.append(summary)
	for l in lines:
		print(l)
	var out := FileAccess.open("res://tests/ultimo_resultado.txt", FileAccess.WRITE)
	if out:
		out.store_string("\n".join(lines) + "\n")
		out.close()
	quit(1 if failed > 0 else 0)
