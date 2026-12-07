class_name ForjaTest
extends RefCounted
## Base mínima de teste: métodos test_* são executados pelo tests/run_tests.gd.

var failures: Array[String] = []
var checks := 0
var tree: SceneTree
var tmp_dir := "user://_testes"


func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures.append(msg)


func eq(a: Variant, b: Variant, msg: String) -> void:
	checks += 1
	if typeof(a) in [TYPE_FLOAT, TYPE_INT] and typeof(b) in [TYPE_FLOAT, TYPE_INT]:
		if absf(float(a) - float(b)) > 0.0001 * maxf(1.0, absf(float(b))):
			failures.append("%s (esperado %s, obtido %s)" % [msg, b, a])
	elif a != b:
		failures.append("%s (esperado %s, obtido %s)" % [msg, b, a])


func near(a: float, b: float, tol: float, msg: String) -> void:
	checks += 1
	if absf(a - b) > tol:
		failures.append("%s (esperado %s ± %s, obtido %s)" % [msg, b, tol, a])


## Registro com o conteúdo base real e uma biblioteca de usuário temporária.
func make_registry(sub: String = "lib") -> ContentRegistry:
	var dir := tmp_dir.path_join(sub)
	wipe(dir)
	var r := ContentRegistry.new("res://content/base", dir)
	r.load_all()
	return r


func make_world(reg: ContentRegistry = null) -> SimWorld:
	if reg == null:
		reg = make_registry()
	return SimWorld.new(reg)


func wipe(dir: String) -> void:
	var abs := ProjectSettings.globalize_path(dir)
	if DirAccess.dir_exists_absolute(abs):
		_rm(abs)


func _rm(path: String) -> void:
	var d := DirAccess.open(path)
	if d == null:
		return
	d.include_hidden = true
	d.list_dir_begin()
	var n := d.get_next()
	while n != "":
		var full := path.path_join(n)
		if d.current_is_dir():
			_rm(full)
		else:
			DirAccess.remove_absolute(full)
		n = d.get_next()
	d.list_dir_end()
	DirAccess.remove_absolute(path)


## Avança a simulação em passos fixos de 1/60 s.
func run_for(w: SimWorld, seconds: float, each: Callable = Callable()) -> void:
	var steps := int(round(seconds * 60.0))
	for i in steps:
		if each.is_valid():
			each.call(i)
		w.step(w.clock.step(1.0 / 60.0))
