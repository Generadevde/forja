class_name LineChart
extends Control
## Gráfico simples de linhas (curvas de evolução, bancada). Desenha com _draw, sem bibliotecas.
## series: [{"nome": String, "pontos": PackedVector2Array, "cor": Color}]

var series: Array = []
var x_label := ""
var y_label := ""
var title := ""
var font: Font


func _ready() -> void:
	font = ThemeDB.fallback_font
	custom_minimum_size = Vector2(320, 220)
	resized.connect(queue_redraw)


func set_series(s: Array, p_title: String = "", xl: String = "", yl: String = "") -> void:
	series = s
	title = p_title
	x_label = xl
	y_label = yl
	queue_redraw()


func _draw() -> void:
	if font == null:
		font = ThemeDB.fallback_font
	var r := Rect2(Vector2(58, 28), size - Vector2(78, 62))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.09, 0.08, 0.11))
	draw_string(font, Vector2(10, 18), title, HORIZONTAL_ALIGNMENT_LEFT, size.x - 20, 14, Style.TEXT)
	if series.is_empty() or r.size.x < 20 or r.size.y < 20:
		draw_string(font, r.position + Vector2(0, r.size.y * 0.5), "Sem dados para mostrar.", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Style.TEXT_DIM)
		return
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for s in series:
		for p in s.pontos:
			lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
			hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
	if hi.x - lo.x < 0.0001:
		hi.x = lo.x + 1.0
	if hi.y - lo.y < 0.0001:
		hi.y = lo.y + 1.0
	lo.y = minf(lo.y, 0.0) if lo.y >= 0.0 and lo.y < hi.y * 0.2 else lo.y
	for i in 5:
		var y := r.position.y + r.size.y * float(i) / 4.0
		draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(1, 1, 1, 0.07))
		var val := lerpf(hi.y, lo.y, float(i) / 4.0)
		draw_string(font, Vector2(4, y + 4), _fmt(val), HORIZONTAL_ALIGNMENT_RIGHT, 50, 11, Style.TEXT_DIM)
	for i in 5:
		var x := r.position.x + r.size.x * float(i) / 4.0
		draw_string(font, Vector2(x - 30, r.end.y + 16), _fmt(lerpf(lo.x, hi.x, float(i) / 4.0)), HORIZONTAL_ALIGNMENT_CENTER, 60, 11, Style.TEXT_DIM)
	draw_rect(r, Color(1, 1, 1, 0.18), false, 1.0)
	draw_string(font, Vector2(r.position.x, r.end.y + 32), x_label, HORIZONTAL_ALIGNMENT_LEFT, r.size.x, 12, Style.TEXT_DIM)
	var ly := r.position.y + 4
	for s in series:
		var pts := PackedVector2Array()
		for p in s.pontos:
			pts.append(Vector2(r.position.x + (p.x - lo.x) / (hi.x - lo.x) * r.size.x, r.end.y - (p.y - lo.y) / (hi.y - lo.y) * r.size.y))
		var c: Color = s.get("cor", Style.ACCENT_2)
		if pts.size() >= 2:
			draw_polyline(pts, c, 2.0, true)
		draw_string(font, Vector2(r.end.x - 160, ly + 10), str(s.get("nome", "")), HORIZONTAL_ALIGNMENT_RIGHT, 150, 12, c)
		ly += 16


static func _fmt(v: float) -> String:
	if absf(v) >= 10000.0:
		return "%.0fk" % (v / 1000.0)
	if absf(v) >= 100.0:
		return "%.0f" % v
	return "%.1f" % v
