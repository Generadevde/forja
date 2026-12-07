extends SceneTree
## Carrega todos os .gd do projeto para revelar erros de análise de uma vez.
func _initialize() -> void:
	var n := 0
	for f in _scan("res://"):
		var s = ResourceLoader.load(f, "", ResourceLoader.CACHE_MODE_IGNORE)
		n += 1
		if s == null:
			print("FALHOU: ", f)
	print("scripts verificados: ", n)
	quit()

func _scan(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	var d := DirAccess.open(dir)
	if d == null:
		return out
	for sub in d.get_directories():
		if sub.begins_with(".") or sub == "addons":
			continue
		out.append_array(_scan(dir.path_join(sub)))
	for f in d.get_files():
		if f.ends_with(".gd") and f != "check_scripts.gd":
			out.append(dir.path_join(f))
	return out
