class_name AudioRuntime
extends Node3D
## Reprodução do FORJA Audio (Anexo VIII §297, §324, §326, §333). Toca SÓ o que o SoundWorld da
## simulação emite: cada evento vira uma voz 3D (som sintetizado, canal do mixer pelo tipo), com o
## volume calculado pelo nível que chega ao ouvido (câmera), panorâmica pela posição e um limite de
## vozes com prioridade. Na troca de origem do planeta as vozes vão junto. Legendas opcionais dizem o
## que soou e de onde.

const MAX_VOICES := 24
const BUS := {"mundo": "Mundo", "combate": "Combate", "ambiente": "Ambiente", "musica": "Musica", "voz": "Voz", "interface": "Interface"}
const CAPTION_MIN_DB := 30.0

var sound: SoundWorld
var cam: Camera3D
var captions := false
var mono := false
var stats := {"tocados": 0, "virtuais": 0, "roubados": 0, "sem_vaga": 0}
var _players: Array[AudioStreamPlayer3D] = []
var _voices: Array = []
var _time := 0.0
var _caption_box: VBoxContainer
var _warm := -1


func setup(w: SimWorld, camera: Camera3D, ui_layer: CanvasLayer = null) -> void:
	sound = w.sound
	cam = camera
	captions = bool(Forja.settings.get("legendas_sons", false))
	mono = bool(Forja.settings.get("audio_mono", false))
	for i in MAX_VOICES:
		var p := AudioStreamPlayer3D.new()
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		p.panning_strength = 0.0 if mono else 1.0
		add_child(p)
		_players.append(p)
		_voices.append({})
	sound.emitted.connect(_on_sound)
	_warm = WorkerThreadPool.add_task(AudioSynth.warm_up, false, "sons da FORJA")
	if ui_layer != null:
		_caption_box = VBoxContainer.new()
		_caption_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		_caption_box.custom_minimum_size = Vector2(520, 0)
		_caption_box.position = Vector2(-260, -250)
		_caption_box.alignment = BoxContainer.ALIGNMENT_END
		_caption_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ui_layer.add_child(_caption_box)


func _exit_tree() -> void:
	if _warm >= 0:
		WorkerThreadPool.wait_for_task_completion(_warm)
		_warm = -1


func _process(delta: float) -> void:
	_time += delta
	if _warm >= 0 and WorkerThreadPool.is_task_completed(_warm):
		WorkerThreadPool.wait_for_task_completion(_warm)
		_warm = -1
	if _caption_box != null:
		for c in _caption_box.get_children():
			var l := c as Label
			var left := float(l.get_meta("ate", 0.0)) - _time
			if left <= 0.0:
				l.queue_free()
			else:
				l.modulate.a = clampf(left / 0.6, 0.0, 1.0)


func _on_sound(ev: Dictionary) -> void:
	if cam == null or not is_instance_valid(cam):
		return
	var at := cam.global_position
	var lvl := SoundWorld.level_at(ev, at.distance_to(ev.pos as Vector3))
	if captions and lvl >= CAPTION_MIN_DB and str(ev.natureza) != "passo":
		_caption(ev, at)
	if not VoicePool.audible(lvl):
		stats.virtuais = int(stats.virtuais) + 1
		return
	var slot := VoicePool.pick_slot(_voices, int(ev.prio), lvl, _time)
	if slot < 0:
		stats.sem_vaga = int(stats.sem_vaga) + 1
		return
	if not (_voices[slot] as Dictionary).is_empty() and _time < float(_voices[slot].get("ate", 0.0)):
		stats.roubados = int(stats.roubados) + 1
	var p := _players[slot]
	p.stop()
	p.stream = AudioSynth.stream(str(ev.preset), int(ev.id))
	p.position = ev.pos
	p.bus = BUS.get(str(ev.canal), "Mundo")
	p.volume_db = VoicePool.mix_db(lvl)
	p.pitch_scale = 1.0 + (float(int(ev.id) % 7) - 3.0) * 0.012
	p.play()
	_voices[slot] = {"prio": int(ev.prio), "nivel": lvl, "ate": _time + (p.stream as AudioStreamWAV).get_length() + 0.05, "ev": ev}
	stats.tocados = int(stats.tocados) + 1


func _caption(ev: Dictionary, at: Vector3) -> void:
	if _caption_box == null:
		return
	var what: String = SoundProfiles.ROTULO.get(str(ev.natureza), str(ev.natureza).replace("_", " "))
	var where := VoicePool.direction_text(at, -cam.global_basis.z, ev.pos)
	var l := Style.label("[%s — %s]" % [what, where], 13, Color(0.85, 0.88, 0.95))
	l.add_theme_color_override("font_shadow_color", Color.BLACK)
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.set_meta("ate", _time + 2.6)
	_caption_box.add_child(l)
	while _caption_box.get_child_count() > 3:
		_caption_box.get_child(0).free()


## A origem física mudou (planeta): as vozes tocando vão junto.
func rebase(t: Transform3D) -> void:
	for p in _players:
		if p.playing:
			p.position = t * p.position


func playing_count() -> int:
	var n := 0
	for v in _voices:
		if not (v as Dictionary).is_empty() and _time < float(v.get("ate", 0.0)):
			n += 1
	return n
