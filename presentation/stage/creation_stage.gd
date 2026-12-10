class_name CreationStage
extends Node3D
## Palco de apresentação das criações (Expansão Gráfica §85–86): pedestal monumental, anéis,
## runas, cristais, monólitos e portal ao fundo, fragmentos flutuantes, planeta distante e poeira
## em suspensão, com luz principal, de preenchimento e de contorno. O pedestal REAGE à criação
## (fogo, eletricidade, tempo, cosmos, sombra, gelo, ancestral, energia ou neutro) — só aparência:
## nunca muda as propriedades reais. Cenários: câmara cósmica, templo ancestral, laboratório,
## oficina industrial e espaço neutro.

const CENARIOS := {"camara_cosmica": "Câmara cósmica", "templo": "Templo ancestral", "laboratorio": "Laboratório tecnológico",
	"oficina": "Oficina industrial", "neutro": "Espaço neutro"}
const REACOES := ["fogo", "eletrico", "temporal", "cosmico", "sombrio", "gelo", "ancestral", "energia", "comum"]

var cenario := "camara_cosmica"
var reacao := "comum"
var accent := Color("#FF365B")
var actor: ActorVisual
var _t := 0.0
var _rings: Array[MeshInstance3D] = []
var _fragments: Array[Node3D] = []
var _runes: Array[Node3D] = []
var _fx: CPUParticles3D
var _fx_light: OmniLight3D
var _ring_mat: StandardMaterial3D
var _env: Environment


func build(p_cenario: String = "camara_cosmica") -> void:
	cenario = p_cenario if CENARIOS.has(p_cenario) else "camara_cosmica"
	var pal := _palette()
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = pal.fundo
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = pal.ambiente
	_env.ambient_light_energy = 0.55
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.glow_enabled = true
	_env.glow_intensity = 0.85
	_env.glow_bloom = 0.07
	_env.glow_hdr_threshold = 1.05
	_env.fog_enabled = true
	_env.fog_light_color = pal.neblina
	_env.fog_density = 0.028
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)
	# Três luzes: principal (quente), preenchimento (suave) e contorno (roxo) — separa a figura do fundo.
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35, 40, 0)
	key.light_color = Color("#ffd9c4")
	key.light_energy = 0.85
	key.shadow_enabled = true
	add_child(key)
	var fill := OmniLight3D.new()
	fill.light_color = Color("#c8b8ff")
	fill.light_energy = 0.5
	fill.omni_range = 8.0
	fill.position = Vector3(2.6, 1.8, 3.2)
	add_child(fill)
	var rim := OmniLight3D.new()
	rim.light_color = Style.PURPLE.lightened(0.15)
	rim.light_energy = 2.2
	rim.omni_range = 9.0
	rim.position = Vector3(-2.5, 3.0, -2.0)
	add_child(rim)
	_fx_light = OmniLight3D.new()
	_fx_light.light_color = accent
	_fx_light.light_energy = 1.3
	_fx_light.omni_range = 5.0
	_fx_light.position = Vector3(0, 0.5, 1.6)
	add_child(_fx_light)
	_pedestal(pal)
	_background(pal)
	_dust()
	_fx = CPUParticles3D.new()
	_fx.position = Vector3(0, 0.4, 0)
	add_child(_fx)
	actor = ActorVisual.new()
	add_child(actor)
	actor.position = Vector3(0, 0.36, 0)


func _palette() -> Dictionary:
	match cenario:
		"templo":
			return {"fundo": Color("#140f0c"), "ambiente": Color("#5a4632"), "neblina": Color("#2a1c12"), "pedra": Color("#4a3e34"), "piso": Color("#221a14")}
		"laboratorio":
			return {"fundo": Color("#0b1116"), "ambiente": Color("#2f4a5a"), "neblina": Color("#0f2230"), "pedra": Color("#2c3640"), "piso": Color("#141c22")}
		"oficina":
			return {"fundo": Color("#121010"), "ambiente": Color("#4a3a30"), "neblina": Color("#24160e"), "pedra": Color("#3a3330"), "piso": Color("#1c1816")}
		"neutro":
			return {"fundo": Color("#1a1a1e"), "ambiente": Color("#4a4a52"), "neblina": Color("#202024"), "pedra": Color("#3a3a40"), "piso": Color("#26262a")}
	return {"fundo": Style.BG, "ambiente": Color("#5a3a5e"), "neblina": Color("#2a1420"), "pedra": Color("#2b2630"), "piso": Color("#1a161d")}


func _pedestal(pal: Dictionary) -> void:
	var stone := Style.mat(pal.pedra, 0.85)
	_ring_mat = Style.glow_mat(accent, 3.0)
	add_child(Style.mesh_node(Style.low_cyl(1.7, 1.9, 0.35, 10), stone, Vector3(0, 0.17, 0)))
	add_child(Style.mesh_node(Style.low_cyl(2.3, 2.5, 0.18, 12), stone, Vector3(0, 0.09, 0)))
	var tor := TorusMesh.new()
	tor.inner_radius = 1.38
	tor.outer_radius = 1.46
	tor.rings = 32
	tor.ring_segments = 4
	add_child(Style.mesh_node(tor, _ring_mat, Vector3(0, 0.36, 0)))
	# Runas geométricas no degrau.
	for i in 8:
		var a := i * TAU / 8.0
		add_child(Style.mesh_node(Style.low_box(Vector3(0.5, 0.06, 0.12)), _ring_mat, Vector3(cos(a) * 2.05, 0.19, sin(a) * 2.05), Vector3(0, -a, 0)))
	for i in 3:
		var hr := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 1.25 + i * 0.05
		tm.outer_radius = 1.3 + i * 0.05
		tm.rings = 24
		tm.ring_segments = 3
		hr.mesh = tm
		hr.material_override = Style.glow_mat(accent, 2.0, 0.55)
		hr.position = Vector3(0, 2.7 + i * 0.12, 0)
		hr.name = "anel_%d" % i
		add_child(hr)
		_rings.append(hr)
	add_child(Style.mesh_node(Style.low_cyl(14, 14, 0.1, 16), Style.mat(pal.piso, 0.9), Vector3(0, -0.05, 0)))


## Camadas de profundidade: cristais perto, fragmentos flutuando, monólitos e portal ao fundo,
## planeta distante. Tudo malha simples com material compartilhado.
func _background(pal: Dictionary) -> void:
	var crystal := Style.mat(accent.darkened(0.25), 0.3, 0.0, 1.2)
	for i in 7:
		var a := i * 0.9 + 0.4
		add_child(Style.mesh_node(Style.low_cyl(0.0, 0.25 + (i % 3) * 0.1, 1.2 + (i % 2) * 0.8, 5), crystal, Vector3(cos(a) * (4.0 + i % 3), 0.5, sin(a) * (4.0 + i % 3) - 2.0), Vector3(0.1 * (i % 3), 0, -0.15)))
	var mono := Style.mat(pal.pedra.darkened(0.25), 0.9)
	for i in 5:
		var x := -9.0 + i * 4.5
		var h := 5.0 + float((i * 7) % 5)
		add_child(Style.mesh_node(Style.low_box(Vector3(1.1, h, 0.8)), mono, Vector3(x, h * 0.5 - 0.1, -11.0 - float(i % 2) * 2.0), Vector3(0, 0.2 * (i - 2), 0.03 * (i - 2))))
	var portal := MeshInstance3D.new()
	var pt := TorusMesh.new()
	pt.inner_radius = 2.4
	pt.outer_radius = 2.62
	pt.rings = 28
	pt.ring_segments = 5
	portal.mesh = pt
	portal.material_override = Style.glow_mat(Style.PURPLE, 1.6, 0.8)
	portal.position = Vector3(5.5, 3.4, -13.0)
	portal.rotation = Vector3(PI / 2, 0, 0.15)
	add_child(portal)
	var frag := Style.mat(pal.pedra.lightened(0.05), 0.85)
	for i in 6:
		var n := Node3D.new()
		var a := i * TAU / 6.0
		n.position = Vector3(cos(a) * 5.2, 2.2 + (i % 3) * 0.9, sin(a) * 5.2 - 1.5)
		n.add_child(Style.mesh_node(Style.low_prism(Vector3(0.6 + (i % 2) * 0.4, 0.5, 0.5), 0.3), frag))
		add_child(n)
		_fragments.append(n)
	var planet := Style.mesh_node(Style.low_sphere(3.2, 10, 6), Style.mat(Color("#2a2240"), 0.7, 0.0, 0.25), Vector3(-12.0, 9.0, -28.0))
	add_child(planet)
	var halo := MeshInstance3D.new()
	var ht := TorusMesh.new()
	ht.inner_radius = 4.0
	ht.outer_radius = 4.35
	ht.rings = 32
	ht.ring_segments = 3
	halo.mesh = ht
	halo.material_override = Style.glow_mat(Style.GOLD, 1.2, 0.6)
	halo.position = planet.position
	halo.rotation = Vector3(0.35, 0, 0.25)
	add_child(halo)


func _dust() -> void:
	var p := CPUParticles3D.new()
	p.amount = 60
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(9, 3, 6)
	p.position = Vector3(0, 3, -2)
	p.gravity = Vector3(0, 0.02, 0)
	p.initial_velocity_min = 0.02
	p.initial_velocity_max = 0.08
	var qm := QuadMesh.new()
	qm.size = Vector2(0.035, 0.035)
	p.mesh = qm
	p.material_override = Style.particle_mat(Color(0.9, 0.75, 0.85), 0.9)
	add_child(p)


# ------------------------------------------------------------------ a criação no centro

## Mostra a criação (corpo) e escolhe a reação do pedestal pelos poderes dela.
func show_creation(d: Dictionary, registry: ContentRegistry) -> void:
	actor.preview_def = d
	actor.build(null, d.get("corpo", {}))
	actor.preview_pose = "idle"
	actor.aura.emitting = false
	reacao = preset_for(d, registry)
	accent = power_color(d, registry)
	_apply_reaction()


static func _first_power(d: Dictionary, registry: ContentRegistry) -> Dictionary:
	for p in d.get("poderes", []):
		if p is Dictionary:
			return p
		if registry != null and registry.has(str(p)):
			return registry.get_def(str(p))
	return {}


static func power_color(d: Dictionary, registry: ContentRegistry) -> Color:
	var p := _first_power(d, registry)
	if p.has("cor") and Color.html_is_valid(str(p.cor)):
		return Color.html(str(p.cor))
	var em := str(d.get("corpo", {}).get("cores", {}).get("emissao", ""))
	return Color.html(em) if Color.html_is_valid(em) and em != "#ffffff" else Color("#e8e0f0")


## Reação do pedestal pelos dados (nome, etiquetas, tema e arquétipo do poder; perfil da criação).
static func preset_for(d: Dictionary, registry: ContentRegistry) -> String:
	if "entidade_antiga" in d.get("tags", []) or str(d.get("identidade", {}).get("origem", "")) == "antigo":
		return "ancestral"
	var p := _first_power(d, registry)
	if p.is_empty():
		return "comum"
	var gp: Dictionary = p.get("gerado_por", {})
	var text := ("%s %s %s %s %s" % [p.get("nome", ""), ", ".join(PackedStringArray(p.get("tags", []))), gp.get("tema", ""), gp.get("arquetipo", ""), p.get("descricao", "")]).to_lower()
	for pair in [["fogo", ["brasa", "chama", "fogo", "fornalha", "labared", "elemental"]], ["eletrico", ["tempestade", "relâmpago", "relampago", "raio", "trov", "elétric", "eletric"]],
			["temporal", ["tempo", "relógio", "relogio", "ampulheta", "temporal"]], ["gelo", ["geada", "gelo", "inverno", "neve"]],
			["sombrio", ["sombra", "treva", "escur"]], ["cosmico", ["cósmic", "cosmic", "estrela", "fome", "nebulosa"]]]:
		for w in pair[1]:
			if text.contains(str(w)):
				return str(pair[0])
	return "energia"


func _apply_reaction() -> void:
	_ring_mat.albedo_color = accent
	_ring_mat.emission = accent
	for r in _rings:
		var m := r.material_override as StandardMaterial3D
		m.albedo_color = Color(accent, m.albedo_color.a)
		m.emission = accent
	_fx_light.light_color = accent
	var p := _fx
	p.emitting = false
	p.local_coords = false
	p.one_shot = false
	p.explosiveness = 0.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = 1.5
	p.emission_ring_inner_radius = 0.9
	p.emission_ring_height = 0.1
	var qm := QuadMesh.new()
	qm.size = Vector2(1, 1)
	p.mesh = qm
	var col := accent
	match reacao:
		"fogo":
			_cfg(p, 90, 1.6, Vector3(0, 1.4, 0), 0.4, 1.3, 0.05, 0.12)
			col = accent.lerp(Color("#ff8a2a"), 0.4)
		"eletrico":
			_cfg(p, 40, 0.25, Vector3.ZERO, 2.5, 6.0, 0.02, 0.06)
			p.explosiveness = 0.6
			col = accent.lerp(Style.CYAN, 0.5)
		"temporal":
			_cfg(p, 50, 6.0, Vector3.ZERO, 0.0, 0.05, 0.04, 0.09)
			col = accent.lerp(Style.GOLD, 0.5)
		"cosmico":
			_cfg(p, 120, 5.0, Vector3(0, 0.15, 0), 0.05, 0.25, 0.015, 0.04)
			p.emission_ring_radius = 3.2
			col = Color("#e8e4ff")
		"sombrio":
			_cfg(p, 26, 3.5, Vector3(0, 0.25, 0), 0.1, 0.4, 0.5, 0.9)
			col = Color(0.12, 0.06, 0.16, 0.55)
		"gelo":
			_cfg(p, 60, 3.0, Vector3(0, -0.6, 0), 0.05, 0.2, 0.03, 0.07)
			p.position = Vector3(0, 3.2, 0)
			col = Color("#d8f0ff")
		"ancestral":
			_cfg(p, 14, 7.0, Vector3.ZERO, 0.0, 0.05, 0.12, 0.18)
			col = Style.GOLD
		"comum":
			_cfg(p, 20, 4.0, Vector3(0, 0.1, 0), 0.05, 0.2, 0.02, 0.04)
			col = Color("#f0ece8")
		_:
			_cfg(p, 60, 2.2, Vector3(0, 0.9, 0), 0.3, 0.9, 0.04, 0.09)
	if reacao != "gelo":
		p.position = Vector3(0, 0.4, 0)
	p.material_override = Style.particle_mat(col, 2.4 if reacao != "sombrio" else 0.0)
	if is_inside_tree():
		p.emitting = true
	_runes_set(reacao == "ancestral")


func _cfg(p: CPUParticles3D, amount: int, life: float, grav: Vector3, vmin: float, vmax: float, smin: float, smax: float) -> void:
	p.amount = amount
	p.lifetime = life
	p.gravity = grav
	p.direction = Vector3(0, 1, 0)
	p.spread = 35.0 if reacao != "eletrico" else 180.0
	p.initial_velocity_min = vmin
	p.initial_velocity_max = vmax
	# O material de partícula é billboard sem escala: o tamanho vai na malha.
	(p.mesh as QuadMesh).size = Vector2.ONE * (smin + smax) * 0.5
	p.scale_amount_min = 1.0
	p.scale_amount_max = 1.0


func _runes_set(on: bool) -> void:
	for r in _runes:
		r.queue_free()
	_runes.clear()
	if not on:
		return
	var m := Style.glow_mat(Style.GOLD, 2.0)
	for i in 6:
		var n := Node3D.new()
		n.add_child(Style.mesh_node(Style.low_box(Vector3(0.28, 0.4, 0.03)), m))
		n.add_child(Style.mesh_node(Style.low_box(Vector3(0.05, 0.25, 0.05)), m, Vector3(0, 0, 0.03), Vector3(0, 0, 0.8)))
		add_child(n)
		_runes.append(n)


func _ready() -> void:
	if _fx != null:
		_fx.emitting = true


func _process(delta: float) -> void:
	_t += delta
	if actor:
		actor.rotation.y = PI + sin(_t * 0.3) * 0.45 - 0.15
	var spin := -1.0 if reacao == "temporal" else 1.0
	for i in _rings.size():
		var tilt := 0.35 if reacao == "temporal" else 0.08
		_rings[i].rotation = Vector3(sin(_t * 0.7 + i) * tilt, spin * _t * (0.4 + i * 0.2), cos(_t * 0.5 + i) * tilt)
	for i in _fragments.size():
		var f := _fragments[i]
		f.position.y += sin(_t * 0.6 + i) * 0.002
		f.rotation = Vector3(_t * 0.1 + i, _t * 0.13 + i * 0.5, 0)
	for i in _runes.size():
		var a := _t * 0.5 + i * TAU / _runes.size()
		_runes[i].position = Vector3(cos(a) * 1.9, 1.4 + sin(_t + i) * 0.15, sin(a) * 1.9)
		_runes[i].rotation.y = -a
	if reacao == "eletrico" and _fx_light:
		_fx_light.light_energy = 1.0 + (1.6 if fposmod(_t * 7.3, 1.0) < 0.12 else 0.0)
	elif _fx_light:
		_fx_light.light_energy = 1.2 + sin(_t * 2.0) * 0.25


## Pausa quando a janela perde o foco (Expansão Gráfica §85: não gastar com cenário escondido).
func set_paused(on: bool) -> void:
	set_process(not on)
	for c in find_children("*", "CPUParticles3D", true, false):
		(c as CPUParticles3D).speed_scale = 0.0 if on else 1.0
