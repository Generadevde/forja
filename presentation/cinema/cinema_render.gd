extends Node3D
## Ponto de entrada da exportação (§177): roda numa instância SEPARADA da FORJA, aberta com
## --write-movie e --fixed-fps. Carrega só o palco do Cinema (nada de menus nem editores),
## lê o trabalho (cópia da produção feita na hora de exportar), mostra cada cena em
## sequência — um quadro por passo fixo — e grava o progresso para a tela do estúdio.
##
## Quadro i mostra o instante i/fps da produção (o primeiro quadro é o instante zero).

var stage: CinemaStage
var job: Dictionary = {}
var _scenes: Array = []
var _cur := -1
var _frame := 0
var _scene_frame := 0
var _scene_frames := 0
var _fps := 30
var _t0 := 0


func _ready() -> void:
	_t0 = Time.get_ticks_msec()
	var args := OS.get_cmdline_user_args()
	var i := args.find("--forja-cinema")
	var path := str(args[i + 1]) if i >= 0 and i + 1 < args.size() else CinemaExport.JOB
	var r := AtomicFile.read_json(path)
	if not r.ok or typeof(r.data) != TYPE_DICTIONARY:
		_fail("trabalho de renderização não encontrado (%s)" % path)
		return
	job = r.data
	var reg: ContentRegistry = get_node("/root/Forja").get("registry")
	var problems := CinemaModel.validate(job.projeto, reg)
	if not problems.is_empty():
		_fail("a produção tem problemas: " + "; ".join(problems))
		return
	_fps = int(job.get("fps", 30))
	_scenes = job.get("cenas", [0])
	stage = CinemaStage.new()
	add_child(stage)
	stage.setup(reg)
	stage.placeholders = false
	_next_scene()
	stage.apply_quality(str(job.get("qualidade", "final")))
	_progress("renderizando")


func _next_scene() -> bool:
	_cur += 1
	if _cur >= _scenes.size():
		return false
	stage.load_scene(job.projeto, int(_scenes[_cur]))
	stage.apply_quality(str(job.get("qualidade", "final")))
	_scene_frame = 0
	_scene_frames = roundi(stage.playback.duration() * _fps)
	return true


func _process(_delta: float) -> void:
	if stage == null or _cur >= _scenes.size():
		return
	# O primeiro quadro de cada cena é o instante zero; depois, um passo de 1/fps por quadro.
	if _scene_frame > 0:
		stage.advance(1.0 / float(_fps))
	_scene_frame += 1
	_frame += 1
	if _frame % 15 == 0:
		_progress("renderizando")
	if _scene_frame >= _scene_frames:
		if not _next_scene():
			_progress("concluido")
			stage = null
			get_tree().quit()


func _progress(estado: String, erro: String = "") -> void:
	AtomicFile.write_json(CinemaExport.PROGRESS, {"estado": estado, "quadro": _frame, "total": int(job.get("quadros", 0)),
		"cena": _cur, "cenas": _scenes.size(), "saida": str(job.get("saida", "")), "erro": erro,
		"segundos": (Time.get_ticks_msec() - _t0) / 1000.0})


func _fail(msg: String) -> void:
	push_error("FORJA Cinema: " + msg)
	_progress("erro", msg)
	get_tree().quit(1)
