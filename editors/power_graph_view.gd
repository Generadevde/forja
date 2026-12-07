class_name PowerGraphView
extends Control
## Visão do poder como grafo (referências 06 e 11): núcleo ao centro ligado aos verbos.
## Clique num verbo para editar; "+" adiciona um verbo da biblioteca. O modelo é o
## mesmo JSON que a VM executa — esta vista não guarda nada próprio.

signal verb_selected(id: String)
signal add_requested
signal core_selected

var power: Dictionary = {}
var selected := ""
var problems: Dictionary = {}     # verbo -> [mensagens]
var roles: Dictionary = {}        # verbo -> papel
var font: Font
var _rects: Dictionary = {}       # id -> Rect2
var _add_rect := Rect2()
var _core_rect := Rect2()
var _t := 0.0
var _hover := ""


func _ready() -> void:
	font = ThemeDB.fallback_font
	mouse_filter = Control.MOUSE_FILTER_STOP


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hover = ""
		for id in _rects:
			if _rects[id].has_point(event.position):
				_hover = id
		if _add_rect.has_point(event.position):
			_hover = "+"
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for id in _rects:
			if _rects[id].has_point(event.position):
				selected = id
				verb_selected.emit(id)
				return
		if _add_rect.has_point(event.position):
			add_requested.emit()
			return
		if _core_rect.has_point(event.position):
			selected = ""
			core_selected.emit()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(0.06, 0.05, 0.07, 0.85))
	# grade de fundo
	var step := 28.0
	var gx := 0.0
	while gx < size.x:
		draw_line(Vector2(gx, 0), Vector2(gx, size.y), Color(1, 1, 1, 0.035), 1.0)
		gx += step
	var gy := 0.0
	while gy < size.y:
		draw_line(Vector2(0, gy), Vector2(size.x, gy), Color(1, 1, 1, 0.035), 1.0)
		gy += step
	draw_rect(r, Color(1, 1, 1, 0.1), false, 1.0)
	if power.is_empty():
		return
	var pc := Color.html(str(power.get("cor", "#ff2238")))
	var c := size * 0.5
	var verbs: Array = power.get("verbos", [])
	var n := verbs.size() + 1
	var positions := []
	var left_n := int(ceil(verbs.size() / 2.0))
	var right_n := verbs.size() - left_n
	for i in verbs.size():
		var on_left := i < left_n
		var k := i if on_left else i - left_n
		var count := left_n if on_left else right_n
		var y := size.y * (0.14 + 0.72 * (k + 0.5) / maxf(1.0, count))
		var x := size.x * (0.17 if on_left else 0.83)
		positions.append(Vector2(x, y))
	positions.append(Vector2(c.x, size.y * 0.9))
	_rects.clear()
	# ligações animadas
	for i in verbs.size():
		var p: Vector2 = positions[i]
		var col := pc if problems.get(verbs[i].id, []).is_empty() else Style.WARN
		draw_line(c, p, Color(col.r, col.g, col.b, 0.55), 3.0, true)
		var k := fposmod(_t * 0.6 + i * 0.13, 1.0)
		draw_circle(c.lerp(p, k), 3.5, col.lightened(0.4))
	# núcleo
	var core_r := 46.0
	_core_rect = Rect2(c - Vector2(core_r, core_r), Vector2(core_r, core_r) * 2.0)
	draw_circle(c, core_r + 10, Color(pc.r, pc.g, pc.b, 0.12 + 0.05 * sin(_t * 2.0)))
	draw_circle(c, core_r, pc.darkened(0.55))
	draw_arc(c, core_r, 0, TAU, 40, pc.lightened(0.2), 3.0, true)
	for j in 3:
		var a0 := _t * (1.2 + j * 0.4) + j
		draw_arc(c, core_r * (0.3 + j * 0.18), a0, a0 + PI * 1.2, 16, pc.lightened(0.3 + j * 0.1), 2.0, true)
	var nm := str(power.get("nome", "Poder")).split(" (")[0]
	draw_string_outline(font, c + Vector2(-90, core_r + 26), nm, HORIZONTAL_ALIGNMENT_CENTER, 180, 15, 4, Color(0, 0, 0, 0.8))
	draw_string(font, c + Vector2(-90, core_r + 26), nm, HORIZONTAL_ALIGNMENT_CENTER, 180, 15, Color.WHITE)
	# nós dos verbos
	var nw := minf(150.0, size.x * 0.3)
	var nh := 50.0
	for i in verbs.size():
		var v: Dictionary = verbs[i]
		var p: Vector2 = positions[i]
		var rect := Rect2(p - Vector2(nw, nh) * 0.5, Vector2(nw, nh))
		_rects[v.id] = rect
		var sel: bool = v.id == selected
		var bad: bool = not problems.get(v.id, []).is_empty()
		var fill := Color(0.16, 0.08, 0.12, 0.96) if not sel else pc.darkened(0.45)
		draw_rect(rect, fill)
		var border := Style.WARN if bad else (Color.WHITE if sel else (pc.lightened(0.15) if _hover == v.id else pc.darkened(0.1)))
		draw_rect(rect, border, false, 2.0)
		draw_rect(Rect2(rect.position, Vector2(4, nh)), pc)
		_glyph_small(str(v.get("icone", v.id)), rect.position + Vector2(24, nh * 0.5), 16.0, Color.WHITE)
		var label := str(v.get("nome", v.id))
		draw_string(font, rect.position + Vector2(44, 22), label, HORIZONTAL_ALIGNMENT_LEFT, nw - 50, 15, Color.WHITE)
		var sub := str(roles.get(v.id, ""))
		if bad:
			sub = "⚠ " + str(problems[v.id][0])
		draw_string(font, rect.position + Vector2(44, 40), sub, HORIZONTAL_ALIGNMENT_LEFT, nw - 50, 11, Style.WARN if bad else Style.TEXT_DIM)
	# nó "+"
	var pa: Vector2 = positions[n - 1]
	_add_rect = Rect2(pa - Vector2(26, 26), Vector2(52, 52))
	var dash_col := Color(1, 1, 1, 0.5 if _hover == "+" else 0.3)
	draw_rect(_add_rect, dash_col, false, 1.5)
	draw_line(pa - Vector2(10, 0), pa + Vector2(10, 0), dash_col, 2.0)
	draw_line(pa - Vector2(0, 10), pa + Vector2(0, 10), dash_col, 2.0)


func _glyph_small(kind: String, c: Vector2, s: float, col: Color) -> void:
	match kind:
		"condensar":
			draw_arc(c, s * 0.7, 0, TAU, 16, col, 2.0, true)
			draw_circle(c, s * 0.3, col)
		"projetar":
			draw_line(c - Vector2(s, -s * 0.4), c + Vector2(s * 0.8, -s * 0.3), col, 2.5)
			draw_colored_polygon(PackedVector2Array([c + Vector2(s, -s * 0.45), c + Vector2(s * 0.4, -s * 0.7), c + Vector2(s * 0.6, 0)]), col)
		"revestir":
			draw_circle(c - Vector2(0, s * 0.55), s * 0.3, col)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.5, -s * 0.2), c + Vector2(s * 0.5, -s * 0.2), c + Vector2(s * 0.35, s * 0.9), c + Vector2(-s * 0.35, s * 0.9)]), col)
		"detonar":
			for i in 8:
				var a := i * TAU / 8.0
				draw_line(c + Vector2(cos(a), sin(a)) * s * 0.3, c + Vector2(cos(a), sin(a)) * s, col, 2.0)
		"sustentar":
			for row in 3:
				draw_rect(Rect2(c.x - s, c.y - s * 0.75 + row * s * 0.5, s * 2.0, s * 0.42), col, false, 1.5)
		"moldar":
			draw_rect(Rect2(c - Vector2(s * 0.7, s * 0.7), Vector2(s * 1.4, s * 1.4)), col, false, 2.0)
			draw_line(c - Vector2(s * 0.7, s * 0.7), c + Vector2(s * 0.7, s * 0.7), col, 1.5)
		"redirecionar":
			draw_arc(c, s * 0.8, PI, TAU + 0.6, 12, col, 2.5, true)
		"dissipar":
			for i in 5:
				draw_circle(c + Vector2(cos(i * 1.3), sin(i * 1.3)) * s * (0.2 + i * 0.15), s * 0.15, col)
		_:
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s), c + Vector2(s * 0.7, 0), c + Vector2(0, s), c + Vector2(-s * 0.7, 0)]), col)
