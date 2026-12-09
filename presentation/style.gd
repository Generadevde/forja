class_name Style
extends RefCounted
## Identidade visual da interface: escuro com vermelho da forja (referências do criador),
## legível em 1366×768. Tema criado em código para não depender de arquivos binários.

## Paleta da interface (Expansão Gráfica §84): ~70% base escura, ~20% complementares, ~10% destaque.
const BG := Color("#100D14")          # fundo principal
const PANEL := Color("#211B28e6")     # painéis
const PANEL_2 := Color("#302633")     # superfícies secundárias
const LINE := Color("#463850")
const ACCENT := Color("#FF365B")      # cor primária
const ACCENT_2 := Color("#FF598C")    # energia intensa
const ACCENT_DIM := Color("#6e1a2e")
const TEXT := Color("#FFF0F5")        # destaques claros
const TEXT_DIM := Color("#b4a6bc")
const OK := Color("#5fd38a")
const WARN := Color("#ffb347")
const PURPLE := Color("#7759B8")      # roxo dimensional
const CYAN := Color("#54CDE6")        # ciano tecnológico
const GOLD := Color("#E5BB69")        # dourado cósmico

static var _theme: Theme = null
static var _flat_cache: Dictionary = {}


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font_size = 15
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color("#6f6876"))
	t.set_color("font_color", "CheckBox", TEXT)
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_color", "OptionButton", TEXT)
	t.set_color("font_color", "ItemList", TEXT)
	t.set_color("font_color", "TextEdit", TEXT)
	t.set_stylebox("panel", "PanelContainer", box(PANEL, LINE, 1, 10))
	t.set_stylebox("panel", "Panel", box(PANEL, LINE, 1, 10))
	t.set_stylebox("normal", "Button", box(PANEL_2, LINE, 1, 8, 10))
	t.set_stylebox("hover", "Button", box(Color("#2e2834"), ACCENT, 1, 8, 10))
	t.set_stylebox("pressed", "Button", box(ACCENT_DIM, ACCENT_2, 2, 8, 10))
	t.set_stylebox("focus", "Button", box(Color(0, 0, 0, 0), ACCENT_2, 1, 8, 10))
	t.set_stylebox("disabled", "Button", box(Color("#18151c"), Color("#2a2530"), 1, 8, 10))
	for k in ["normal", "hover", "pressed", "focus", "disabled"]:
		t.set_stylebox(k, "OptionButton", t.get_stylebox(k, "Button"))
	t.set_stylebox("normal", "LineEdit", box(Color("#141118"), LINE, 1, 6, 8))
	t.set_stylebox("focus", "LineEdit", box(Color("#141118"), ACCENT, 1, 6, 8))
	t.set_stylebox("normal", "TextEdit", box(Color("#141118"), LINE, 1, 6, 8))
	t.set_stylebox("focus", "TextEdit", box(Color("#141118"), ACCENT, 1, 6, 8))
	t.set_stylebox("panel", "ItemList", box(Color("#141118"), LINE, 1, 6, 4))
	t.set_stylebox("panel", "PopupMenu", box(Color("#1b1820"), ACCENT_DIM, 1, 6, 6))
	t.set_stylebox("panel", "TabContainer", box(PANEL, LINE, 1, 8))
	var slider := box(Color("#2a2430"), Color(0, 0, 0, 0), 0, 3)
	slider.content_margin_top = 3
	slider.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", slider)
	var fill := box(ACCENT, Color(0, 0, 0, 0), 0, 3)
	fill.content_margin_top = 3
	fill.content_margin_bottom = 3
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	t.set_icon("grabber", "HSlider", _dot(14, ACCENT_2))
	t.set_icon("grabber_highlight", "HSlider", _dot(16, Color.WHITE))
	t.set_stylebox("background", "ProgressBar", box(Color("#0e0c11cc"), Color("#00000088"), 1, 3))
	t.set_stylebox("fill", "ProgressBar", box(ACCENT, Color(0, 0, 0, 0), 0, 3))
	t.set_color("font_color", "ProgressBar", TEXT)
	t.set_constant("separation", "VBoxContainer", 6)
	t.set_constant("separation", "HBoxContainer", 8)
	_theme = t
	return t


static func box(bg: Color, border: Color, bw: int, radius: int, pad: int = 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.6
	s.content_margin_bottom = pad * 0.6
	s.anti_aliasing = true
	return s


static func _dot(size: int, c: Color) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var r := size * 0.5
	for x in size:
		for y in size:
			var d := Vector2(x + 0.5 - r, y + 0.5 - r).length()
			img.set_pixel(x, y, Color(c.r, c.g, c.b, clampf(r - d, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


static func label(text: String, size: int = 15, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func title(text: String, size: int = 22) -> Label:
	var l := label(text, size, TEXT)
	l.add_theme_color_override("font_outline_color", Color("#00000099"))
	l.add_theme_constant_override("outline_size", 4)
	return l


static func button(text: String, cb: Callable, min_h: int = 38) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, min_h)
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


static func accent_button(text: String, cb: Callable, min_h: int = 44) -> Button:
	var b := button(text, cb, min_h)
	b.add_theme_stylebox_override("normal", box(ACCENT_DIM, ACCENT, 2, 8, 12))
	b.add_theme_stylebox_override("hover", box(Color("#8a1a2c"), ACCENT_2, 2, 8, 12))
	b.add_theme_font_size_override("font_size", 17)
	return b


## Pergunta antes de algo que tira coisa do usuário (anexo 04.1: nada some sem confirmação).
## Devolve o diálogo (os testes apertam "confirmed" direto).
static func confirm(parent: Node, text: String, ok_text: String, cb: Callable) -> ConfirmationDialog:
	var d := ConfirmationDialog.new()
	d.title = "Confirmar"
	d.dialog_text = text
	d.dialog_autowrap = true
	d.ok_button_text = ok_text
	d.cancel_button_text = "Cancelar"
	d.min_size = Vector2i(520, 0)
	d.confirmed.connect(func() -> void:
		cb.call()
		d.queue_free())
	d.canceled.connect(func() -> void: d.queue_free())
	parent.add_child(d)
	d.popup_centered(Vector2i(540, 200))
	return d


static func panel(pad: int = 14) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(PANEL, LINE, 1, 12, pad))
	return p


# ------------------------------------------------------------------ materiais e malhas low poly

static func mat(c: Color, rough: float = 0.85, metal: float = 0.0, emission: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emission
	return m


## Material brilhante: sem luz, cor HDR (>1) para o glow pegar mesmo sem bloom forte.
static func glow_mat(c: Color, energy: float = 3.0, alpha: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var k := clampf(energy * 0.45, 0.6, 2.2)
	m.albedo_color = Color(c.r * k, c.g * k, c.b * k, alpha)
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.no_depth_test = false
	return m


static var _soft_tex: Texture2D = null


## Partícula suave (gradiente radial) com cor HDR: nada de quadrados brancos.
static func particle_mat(c: Color, energy: float = 2.0) -> StandardMaterial3D:
	if _soft_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.35, Color(1, 1, 1, 0.75))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		_soft_tex = t
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _soft_tex
	var k := clampf(energy * 0.6, 0.8, 2.5)
	m.albedo_color = Color(c.r * k, c.g * k, c.b * k, 1.0)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## Normais por face (facetas) a partir de qualquer malha primitiva: o visual low poly.
static func flat(mesh: Mesh) -> Mesh:
	var st := SurfaceTool.new()
	st.create_from(mesh, 0)
	st.deindex()
	st.generate_normals()
	return st.commit()


static func low_cyl(top: float, bottom: float, h: float, seg: int = 7) -> Mesh:
	var k := "cyl:%.3f:%.3f:%.3f:%d" % [top, bottom, h, seg]
	if not _flat_cache.has(k):
		var c := CylinderMesh.new()
		c.top_radius = top
		c.bottom_radius = bottom
		c.height = h
		c.radial_segments = seg
		c.rings = 1
		_flat_cache[k] = flat(c)
	return _flat_cache[k]


static func low_sphere(r: float, seg: int = 7, rings: int = 4) -> Mesh:
	var k := "sph:%.3f:%d:%d" % [r, seg, rings]
	if not _flat_cache.has(k):
		var s := SphereMesh.new()
		s.radius = r
		s.height = r * 2.0
		s.radial_segments = seg
		s.rings = rings
		_flat_cache[k] = flat(s)
	return _flat_cache[k]


static func low_box(size: Vector3) -> Mesh:
	var k := "box:%.3f:%.3f:%.3f" % [size.x, size.y, size.z]
	if not _flat_cache.has(k):
		var b := BoxMesh.new()
		b.size = size
		_flat_cache[k] = b
	return _flat_cache[k]


static func low_prism(size: Vector3, offset: float = 0.0) -> Mesh:
	var k := "pri:%.3f:%.3f:%.3f:%.2f" % [size.x, size.y, size.z, offset]
	if not _flat_cache.has(k):
		var p := PrismMesh.new()
		p.size = size
		p.left_to_right = offset
		_flat_cache[k] = flat(p)
	return _flat_cache[k]


static func mesh_node(mesh: Mesh, material: Material, pos: Vector3 = Vector3.ZERO, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	return mi
