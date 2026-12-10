extends SceneTree
## Retrato das expressões (Anexo IV §90): seis cabeças lado a lado, cada uma com uma expressão.
## Uso: xvfb-run -a godot --path . --rendering-method gl_compatibility --resolution 1200x420 --script res://tools/expressoes.gd -- tools/_saida/expressoes.png

const LISTA := ["neutra", "alegria", "raiva", "medo", "dor", "surpresa"]
var _t := 0.0
var _out := "tools/_saida/expressoes.png"


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_out = args[0]
	var reg := ContentRegistry.new("res://content/base", "user://forja/biblioteca")
	reg.load_all()
	var corpo: Dictionary = reg.get_def("base:entidade.aprendiz").get("corpo", {})
	var env := WorldEnvironment.new()
	var en := Environment.new()
	en.background_mode = Environment.BG_COLOR
	en.background_color = Color("#2a2433")
	en.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	en.ambient_light_color = Color(0.7, 0.7, 0.75)
	en.ambient_light_energy = 0.6
	env.environment = en
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-25, 20, 0)
	root.add_child(sun)
	for i in LISTA.size():
		var av := ActorVisual.new()
		root.add_child(av)
		av.build(null, corpo)
		av.preview_expression = LISTA[i]
		av.position = Vector3((i - 2.5) * 0.5, 0, 0)
		av.rotation.y = PI
		var lb := Label3D.new()
		lb.text = LISTA[i]
		lb.font_size = 32
		lb.pixel_size = 0.0025
		lb.position = av.position + Vector3(0, 2.02, 0.3)
		lb.no_depth_test = true
		root.add_child(lb)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.72, 1.5)
	cam.fov = 40.0
	root.add_child(cam)
	cam.look_at(Vector3(0, 1.68, 0))


func _process(delta: float) -> bool:
	_t += delta
	if _t > 1.5:
		var img := root.get_viewport().get_texture().get_image()
		img.save_png(ProjectSettings.globalize_path("res://" + _out))
		print("expressões: ", _out)
		return true
	return false
