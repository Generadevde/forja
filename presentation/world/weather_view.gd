class_name WeatherView
extends Node3D
## O tempo na tela (resposta 5.8): chuva, neve e cinzas caindo em volta da câmera, céu e sol que
## escurecem com as nuvens, neblina, relâmpagos na tempestade (respeitando "reduzir flashes") e a
## linha do tempo na HUD (como está, temperatura, hora). Lê o `weather` do SimWorld: a simulação
## decide, isto só mostra.

var world: SimWorld
var cam: Camera3D
var env: Environment
var sun: DirectionalLight3D
var reduce_flashes := false
var _sky: ProceduralSkyMaterial
var _base := {}
var _rain: CPUParticles3D
var _snow: CPUParticles3D
var _ash: CPUParticles3D
var _label: Label
var _flash := 0.0
var _cur := {"nuvens": 0.0, "chuva": 0.0, "neblina": 0.0}
var _moon_dir := Vector3(0.3, 0.8, 0.5).normalized()
var _moon: DirectionalLight3D
const NIGHT_FOG := Color(0.16, 0.19, 0.28)
const NIGHT_TOP := Color(0.03, 0.05, 0.13)
const NIGHT_HOR := Color(0.12, 0.15, 0.25)
const DUSK_HOR := Color(0.85, 0.45, 0.3)
const NIGHT_AMBIENT := Color(0.32, 0.38, 0.55)


func setup(w: SimWorld, camera: Camera3D, p_env: Environment, p_sun: DirectionalLight3D, ui_layer: CanvasLayer) -> void:
	world = w
	cam = camera
	env = p_env
	sun = p_sun
	reduce_flashes = bool(Forja.settings.get("reduzir_flashes", false))
	if env != null:
		_base.fog = env.fog_density
		_base.fog_color = env.fog_light_color
		if env.sky != null and env.sky.sky_material is ProceduralSkyMaterial:
			_sky = env.sky.sky_material
			_base.top = _sky.sky_top_color
			_base.hor = _sky.sky_horizon_color
	if sun != null:
		_base.sun = sun.light_energy
		_base.sun_basis = sun.global_basis
	if env != null:
		_base.ambient = env.ambient_light_energy
		_base.sky_contrib = env.ambient_light_sky_contribution
		_base.ambient_color = env.ambient_light_color
	_rain = _particles(Color(0.75, 0.82, 0.95, 0.55), Vector3(0.012, 0.55, 0.012), 1600, Vector3(0, -14, 0), 1.6, 2.0)
	_snow = _particles(Color(1, 1, 1, 0.95), Vector3(0.08, 0.08, 0.08), 2400, Vector3(0, -1.3, 0), 10.0, 9.0)
	_ash = _particles(Color(0.35, 0.33, 0.32, 0.85), Vector3(0.07, 0.07, 0.07), 900, Vector3(0, -0.9, 0), 14.0, 9.0)
	_snow.set_meta("altura", 6.0)
	_ash.set_meta("altura", 6.0)
	_moon = DirectionalLight3D.new()
	_moon.light_color = Color(0.62, 0.72, 1.0)
	_moon.shadow_enabled = false
	_moon.visible = false
	add_child(_moon)
	_label = Style.label("", 13, Style.TEXT)
	_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_label.position = Vector2(-330, 172)
	_label.custom_minimum_size = Vector2(310, 0)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label.add_theme_color_override("font_shadow_color", Color.BLACK)
	_label.add_theme_constant_override("shadow_offset_x", 1)
	_label.add_theme_constant_override("shadow_offset_y", 1)
	ui_layer.add_child(_label)
	w.sound.emitted.connect(func(ev: Dictionary) -> void:
		if str(ev.natureza) == "trovao" and not reduce_flashes:
			_flash = 0.18)


func _particles(c: Color, size: Vector3, amount: int, vel: Vector3, life: float, box_h: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = m
	p.mesh = mesh
	p.amount = amount
	p.lifetime = life
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(22, box_h, 22)
	p.preprocess = life          # ao começar, o volume já está cheio (não "cai do céu" de uma vez)
	p.direction = vel.normalized()
	p.spread = 4.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = vel.length() * 0.85
	p.initial_velocity_max = vel.length() * 1.1
	p.local_coords = false
	p.emitting = false
	add_child(p)
	return p


func _process(delta: float) -> void:
	if world == null or cam == null or not is_instance_valid(cam):
		return
	var w := world.weather
	if w.is_empty():
		return
	# Suaviza: o céu não muda de uma vez.
	var k := clampf(delta * 0.6, 0.0, 1.0)
	for key in _cur:
		_cur[key] = lerpf(float(_cur[key]), float(w.get(key, 0.0)), k)
	var clouds := float(_cur.nuvens)
	var rain := float(_cur.chuva)
	var snow := bool(w.get("neve", false))
	var ash := bool(w.get("cinzas", false))
	for p in [_rain, _snow, _ash]:
		(p as CPUParticles3D).global_position = cam.global_position + Vector3(0, float((p as Node).get_meta("altura", 16.0)), 0)
	_rain.emitting = rain > 0.1 and not snow and not ash
	_snow.emitting = rain > 0.1 and snow
	_ash.emitting = ash
	if _rain.emitting:
		_set_amount(_rain, int(1600.0 * clampf(rain / 14.0, 0.08, 1.0)))
		var wind := float(w.get("vento", 0.0))
		var wd := float(w.get("vento_dir", 0.0))
		_rain.direction = Vector3(cos(wd) * wind * 0.05, -1.0, sin(wd) * wind * 0.05).normalized()
	if _snow.emitting:
		_set_amount(_snow, int(2400.0 * clampf(rain / 4.0, 0.2, 1.0)))
	var day := _sun_path(w)
	if env != null:
		var fog_base: float = env.get_meta("neblina_base", _base.get("fog", env.fog_density))
		var mult := 1.0 + clouds * 0.6 + clampf(rain / 10.0, 0.0, 1.5) + float(_cur.neblina) * 6.0 + (2.5 if ash else 0.0)
		env.fog_density = fog_base * mult
		var grey := Color(0.46, 0.49, 0.53) if not ash else Color(0.42, 0.38, 0.35)
		var night := 1.0 - day
		env.fog_light_color = (_base.get("fog_color", Color.WHITE) as Color).lerp(grey, clampf(clouds * 0.8 + (0.5 if ash else 0.0), 0.0, 1.0)).lerp(NIGHT_FOG, night * 0.8)
		# Noite de lua: escura, mas legível (azulada, com sombra suave do relevo).
		env.ambient_light_energy = float(_base.get("ambient", 0.5)) * (0.6 + 0.4 * day) + night * 0.35
		# O céu escuro não ilumina: à noite a luz ambiente vem da "luz da lua" (cor fixa azulada).
		env.ambient_light_sky_contribution = lerpf(float(_base.get("sky_contrib", 1.0)), 0.15, night)
		env.ambient_light_color = (_base.get("ambient_color", Color.WHITE) as Color).lerp(NIGHT_AMBIENT, night)
		if _sky != null:
			_sky.sky_top_color = (_base.top as Color).lerp(grey * 0.85, clouds * 0.85).lerp(NIGHT_TOP, night)
			_sky.sky_horizon_color = (_base.hor as Color).lerp(grey * 1.1, clouds * 0.7).lerp(NIGHT_HOR if day < 0.3 else DUSK_HOR, night * (1.0 if day < 0.3 else 0.6))
	if sun != null:
		_flash = maxf(_flash - delta, 0.0)
		sun.light_energy = float(_base.get("sun", 1.1)) * (1.0 - 0.7 * clouds) * day + (3.0 if _flash > 0.0 else 0.0)
		sun.shadow_enabled = day > 0.05
		# A lua entra aos poucos no crepúsculo (luz própria, sem sombra).
		var moon_e := 0.6 * clampf((1.0 - day) * 1.4 - 0.2, 0.0, 1.0) * (1.0 - 0.5 * clouds) if world.world_time >= 0.0 else 0.0
		_moon.visible = moon_e > 0.01
		if _moon.visible:
			_moon.global_basis = Basis.looking_at(-_moon_dir, Vector3.UP)
			_moon.light_energy = moon_e
	var hour := float(w.get("hora", 12.0))
	_label.text = "%s • %.0f °C • vento %.0f km/h • %02d:%02d" % [str(w.get("descricao", "")), float(w.get("temperatura", 0.0)), float(w.get("vento", 0.0)) * 3.6, int(hour), int(fmod(hour, 1.0) * 60.0)]


## Partículas na CPU não têm "proporção": trocar a quantidade reinicia o sistema, então só troca
## quando a intensidade muda de verdade (mais de 20%).
func _set_amount(p: CPUParticles3D, n: int) -> void:
	n = maxi(n, 16)
	if absf(float(n - p.amount)) > float(p.amount) * 0.2:
		p.amount = n


## Caminho do sol pela hora solar do lugar (só em mundo com universo: nas arenas o sol é o do
## cenário). Devolve quanto é dia (0 noite … 1 dia claro).
func _sun_path(w: Dictionary) -> float:
	if world.world_time < 0.0 or sun == null:
		return 1.0
	var enu := WeatherSystem.sun_enu(float(w.get("hora", 12.0)), float(w.get("lat", 35.0)))
	var north := world.terrain.north_at(world.origin.x, world.origin.y) if world.terrain != null else Vector3(0, 0, -1)
	if north.length_squared() < 0.01:
		north = Vector3(0, 0, -1)
	north = Vector3(north.x, 0.0, north.z).normalized()
	var east := north.cross(Vector3.UP)
	var dir := (east * enu.x + north * enu.y + Vector3.UP * enu.z).normalized()
	var to := -dir if enu.z > 0.02 else -Vector3(dir.x, 0.02, dir.z).normalized()
	# A lua (simples): do lado oposto do sol, nunca abaixo de 30° no céu.
	var md := -dir
	md.y = maxf(md.y, 0.5)
	_moon_dir = md.normalized()
	sun.global_basis = Basis.looking_at(to, Vector3.UP if absf(to.y) < 0.98 else Vector3.FORWARD)
	return clampf(enu.z * 5.0 + 0.15, 0.0, 1.0)

