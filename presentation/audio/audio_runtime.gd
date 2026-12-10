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
var world: SimWorld
var cam: Camera3D
var listener_speed := 0.0          # velocidade de quem joga (vento no ouvido quando voa)
var listener_alt := 0.0            # altura sobre o chão
var _wind: AudioStreamPlayer
var _rainp: AudioStreamPlayer
var _bird: AudioStreamPlayer
var _bird_t := 3.0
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
	world = w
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
	_wind = _bed("Ambiente")
	_rainp = _bed("Ambiente")
	_bird = _bed("Ambiente")
	_warm = WorkerThreadPool.add_task(AudioSynth.warm_up, false, "sons da FORJA")
	if ui_layer != null:
		_caption_box = VBoxContainer.new()
		_caption_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		_caption_box.custom_minimum_size = Vector2(520, 0)
		_caption_box.position = Vector2(-260, -250)
		_caption_box.alignment = BoxContainer.ALIGNMENT_END
		_caption_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ui_layer.add_child(_caption_box)


func _bed(bus_name: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus_name
	p.volume_db = -80.0
	add_child(p)
	return p


## Fundo de ambiente pelo tempo: vento (mais forte voando rápido ou alto), chuva e, em dia calmo
## com grama por perto, pássaros. Volumes mudam devagar.
func _ambience(delta: float) -> void:
	if world == null or _warm >= 0:
		return
	var w := world.weather
	if w.is_empty():
		return
	if _wind.stream == null:
		_wind.stream = AudioSynth.loop("vento")
		_rainp.stream = AudioSynth.loop("chuva")
		_wind.play()
		_rainp.play()
	var wind := float(w.get("vento", 0.0)) + listener_speed * 0.35 + listener_alt / 200.0
	var wind_db := clampf(-40.0 + 20.0 * log(1.0 + wind) / log(10.0) * 1.4, -60.0, -2.0)
	_wind.volume_db = lerpf(_wind.volume_db, wind_db, clampf(delta * 2.0, 0.0, 1.0))
	_wind.pitch_scale = clampf(0.8 + wind / 80.0, 0.8, 1.6)
	var rain := float(w.get("chuva", 0.0))
	var rain_db := -80.0 if rain < 0.05 or bool(w.get("neve", false)) else clampf(-30.0 + 12.0 * log(1.0 + rain) / log(10.0), -40.0, -4.0)
	_rainp.volume_db = lerpf(_rainp.volume_db, rain_db, clampf(delta * 1.5, 0.0, 1.0))
	_bird_t -= delta
	var hour := float(w.get("hora", 12.0))
	if _bird_t <= 0.0:
		_bird_t = randf_range(4.0, 14.0)
		if rain < 0.05 and float(w.get("vento", 0.0)) < 9.0 and hour > 5.0 and hour < 19.5 and listener_alt < 60.0 and cam != null:
			var mat := world.ground_material(cam.global_position.x, cam.global_position.z) if world.terrain != null else "pedra"
			if mat == "grama":
				_bird.stream = AudioSynth.stream("passaro", randi() % AudioSynth.VARIANTES)
				_bird.volume_db = randf_range(-26.0, -16.0)
				_bird.pitch_scale = randf_range(0.9, 1.15)
				_bird.play()


func _exit_tree() -> void:
	if _warm >= 0:
		WorkerThreadPool.wait_for_task_completion(_warm)
		_warm = -1


func _process(delta: float) -> void:
	_time += delta
	_ambience(delta)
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
