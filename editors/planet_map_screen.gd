extends Control
## Mapa planetário (Anexo VI, §207, §212; Projeto Júpiter etapa 2): o planeta inteiro como um
## globo, com zoom progressivo do planeta ao local, camadas (biomas, relevo, temperatura,
## umidade, oceanos), clique para ver o ponto (latitude, longitude, face, chunk, elevação, bioma,
## clima) e medir distâncias pela superfície. Planeta do tamanho de Júpiter por padrão; outros
## tamanhos para comparar.

const MENU := "res://scenes/main_menu.tscn"
const PRESETS := [["Júpiter (Mundo Principal)", 69911000.0], ["Terra", 6371000.0], ["Mundo pequeno", 1000000.0]]
const LAYERS := [["biomas", "Biomas"], ["relevo", "Relevo"], ["temperatura", "Temperatura"], ["umidade", "Umidade"], ["oceanos", "Oceanos e terras"]]

var spec: PlanetSpec
var gen: PlanetGenerator
var globe: GlobeView
var cam: Camera3D
var seed_value := 2026
var lat := 12.0
var lon := 20.0
var alt := 0.0                   # metros acima da superfície (altitude da câmera)
var _vp: SubViewport
var _info: Label
var _pick: Label
var _scale_lbl: Label
var _last_pick := PackedFloat64Array()
var _prev_pick := PackedFloat64Array()
var _dragging := false
var _marker: MeshInstance3D


func _ready() -> void:
	theme = Style.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var nav: Dictionary = Forja.nav
	seed_value = int(nav.get("seed", 2026))
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	root.add_child(bar)
	bar.add_child(Style.label(" Mapa planetário", 18, Style.ACCENT_2))
	var preset := OptionButton.new()
	for p in PRESETS:
		preset.add_item(str(p[0]))
	preset.item_selected.connect(func(i: int) -> void: _make_planet(float(PRESETS[i][1])))
	bar.add_child(preset)
	bar.add_child(Style.label("Seed", 13, Style.TEXT_DIM))
	var sd := LineEdit.new()
	sd.text = str(seed_value)
	sd.custom_minimum_size.x = 90
	sd.text_submitted.connect(func(s: String) -> void:
		seed_value = int(s) if s.is_valid_int() else absi(hash(s))
		_make_planet(spec.radius()))
	bar.add_child(sd)
	var lay := OptionButton.new()
	for l in LAYERS:
		lay.add_item(str(l[1]))
	lay.item_selected.connect(func(i: int) -> void: globe.set_layer(str(LAYERS[i][0])))
	bar.add_child(lay)
	bar.add_child(Style.label("Relevo ×", 13, Style.TEXT_DIM))
	var ex := SpinBox.new()
	ex.min_value = 1
	ex.max_value = 200
	ex.value = 30
	ex.tooltip_text = "Exagero do relevo no globo (montanhas de 7 km somem num planeta de 140 mil km de diâmetro)."
	ex.value_changed.connect(func(v: float) -> void: globe.set_exaggeration(v))
	bar.add_child(ex)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(sp)
	bar.add_child(Style.button("Ajuda (F1)", func() -> void: HelpCenter.open(self, "mapa_planetario"), 32))
	bar.add_child(Style.button("Voltar", func() -> void: Forja.goto(MENU), 32))
	var hb := HBoxContainer.new()
	hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(hb)
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 300
	hb.add_child(side)
	_info = Style.label("", 12, Style.TEXT_DIM)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size.x = 290
	side.add_child(_info)
	_scale_lbl = Style.label("", 16, Style.GOLD)
	side.add_child(_scale_lbl)
	ForgeCommon.section(side, "Ponto escolhido")
	_pick = Style.label("Clique no globo.", 13, Style.TEXT)
	_pick.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pick.custom_minimum_size.x = 290
	side.add_child(_pick)
	var help := Style.label("Arraste para girar • roda do mouse para aproximar (do planeta ao local) • clique para ver um ponto; dois cliques seguidos medem a distância pela superfície.", 12, Style.TEXT_DIM)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.custom_minimum_size.x = 290
	side.add_child(help)
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	svc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	svc.mouse_filter = Control.MOUSE_FILTER_STOP
	svc.gui_input.connect(_input_globe)
	hb.add_child(svc)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_2X
	svc.add_child(_vp)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#06050a")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.55, 0.62)
	e.ambient_light_energy = 0.9
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	_vp.add_child(env)
	cam = Camera3D.new()
	cam.near = 0.01
	cam.far = 20000.0
	cam.fov = 50.0
	_vp.add_child(cam)
	# Luz presa à câmera (de cima e da esquerda): o lado que você olha está sempre iluminado.
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-30, -35, 0)
	sun.light_energy = 0.9
	cam.add_child(sun)
	cam.current = true
	globe = GlobeView.new()
	_vp.add_child(globe)
	_marker = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	_marker.mesh = sm
	_marker.material_override = Style.glow_mat(Style.ACCENT, 3.0)
	_marker.visible = false
	_vp.add_child(_marker)
	_make_planet(float(PRESETS[0][1]))


func _make_planet(radius_m: float) -> void:
	spec = PlanetSpec.new({"raio_m": radius_m, "nome": "Mundo Principal" if radius_m > 6.0e7 else ("Mundo do tamanho da Terra" if radius_m > 5.0e6 else "Mundo pequeno")})
	gen = PlanetGenerator.new(spec, seed_value)
	globe.setup(gen)
	globe.max_level = clampi(spec.chunk_level() - 6, 8, 14)
	alt = spec.radius() * 2.2
	_marker.visible = false
	_last_pick = PackedFloat64Array()
	_prev_pick = PackedFloat64Array()
	_pick.text = "Clique no globo."


func _process(_delta: float) -> void:
	if globe == null or gen == null:
		return
	_place_camera()
	globe.update_view(PlanetMath.dir_from_lat_lon(lat, lon), alt)
	var s: Dictionary = globe.stats
	_info.text = "%s\n\nNós visíveis: %d (nível mais fundo %d de %d do chunk)\nMalhas montando: %d • última em %.1f ms • total %d\nMemória estática: %.0f MB • %d FPS" % [
		spec.summary(), int(s.nos), int(s.nivel_max), spec.chunk_level(), int(s.pendentes), float(s.ms_ultimo), int(s.montados),
		OS.get_static_memory_usage() / 1048576.0, Engine.get_frames_per_second()]
	_scale_lbl.text = "%s • altitude %s" % [_scale_name(), _km(alt)]
	if _marker.visible and _last_pick.size() == 3:
		var r := GlobeView.VIEW_R * 1.001
		_marker.position = Vector3(_last_pick[0], _last_pick[1], _last_pick[2]) * r
		_marker.scale = Vector3.ONE * maxf(0.002, cam.position.distance_to(_marker.position) * 0.012)


func _scale_name() -> String:
	var r := spec.radius()
	if alt > r * 0.8:
		return "Planeta"
	if alt > r * 0.08:
		return "Continente"
	if alt > 400000.0:
		return "Região"
	if alt > 40000.0:
		return "Território"
	return "Local"


static func _km(m: float) -> String:
	return "%s km" % PlanetSpec._thousands(roundi(m / 1000.0)) if m >= 10000.0 else "%.1f km" % (m / 1000.0)


## Câmera sobre o ponto (lat, lon): de longe olha o centro; de perto inclina para o horizonte.
func _place_camera() -> void:
	var R := spec.radius()
	var k := GlobeView.VIEW_R / R
	var d := PlanetMath.dir_from_lat_lon(lat, lon)
	var up := Vector3(d[0], d[1], d[2])
	var north_d := PlanetMath.north_at(d)
	var north := Vector3(north_d[0], north_d[1], north_d[2])
	if north.length() < 0.5:
		north = Vector3(0, 0, -1)
	var near := clampf(1.0 - alt / (R * 0.5), 0.0, 1.0)
	var tilt := deg_to_rad(55.0) * near * near
	var surface := up * GlobeView.VIEW_R
	var a := alt * k
	var pos := surface + up * a * cos(tilt) - north * a * sin(tilt)
	cam.position = pos
	var target := surface if near > 0.0 else Vector3.ZERO
	cam.look_at(target, north if near < 0.999 else up)
	cam.near = maxf(0.0005, a * 0.05)
	cam.far = GlobeView.VIEW_R * 8.0


func _input_globe(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			alt = maxf(20000.0, alt * 0.85)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			alt = minf(spec.radius() * 4.0, alt / 0.85)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_dragging = false
			elif not _dragging:
				_do_pick(mb.position)
	elif ev is InputEventMouseMotion and ((ev as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		var r := (ev as InputEventMouseMotion).relative
		if r.length() > 1.0:
			_dragging = true
		# Quanto mais perto, mais devagar gira (em graus por pixel).
		var deg_px := rad_to_deg(alt / spec.radius()) * 0.0035 + 0.0002
		lat = clampf(lat + r.y * deg_px, -89.9, 89.9)
		lon = wrapf(lon - r.x * deg_px / maxf(cos(deg_to_rad(lat)), 0.05), -180.0, 180.0)


func _do_pick(mouse: Vector2) -> void:
	var from := cam.project_ray_origin(mouse)
	var dir := cam.project_ray_normal(mouse)
	var d := globe.pick(from, dir)
	if d.size() != 3:
		return
	_prev_pick = _last_pick
	_last_pick = d
	_marker.visible = true
	var s := gen.sample(d)
	var c := PlanetCoord.from_global(spec, PlanetMath.scale(d, spec.radius()))
	var ll := PlanetMath.lat_lon(d)
	var txt := "%.4f° %s, %.4f° %s\nFace %s • chunk %s, %s\nElevação: %s m\nBioma: %s\nTemperatura média: %.1f °C • umidade %.0f%%" % [
		absf(ll[0]), "N" if ll[0] >= 0.0 else "S", absf(ll[1]), "L" if ll[1] >= 0.0 else "O",
		PlanetMath.FACE_ROTULO[c.face], PlanetSpec._thousands(c.i), PlanetSpec._thousands(c.j),
		PlanetSpec._thousands(roundi(float(s.elevacao))), str(s.bioma), float(s.temperatura), float(s.umidade) * 100.0]
	if _prev_pick.size() == 3:
		var dist := spec.radius() * PlanetMath.angle(_prev_pick, d)
		txt += "\n\nDistância pela superfície até o ponto anterior: %s\n(a pé, 5 km/h: %s)" % [_km(dist), UniverseSession.duration_text(dist / 5000.0)]
	_pick.text = txt
