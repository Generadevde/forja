class_name GlyphIcon
extends Control
## Ícones vetoriais simples (sem arquivos de imagem, sem licenças de terceiros).

var kind := "pessoa"
var color := Color.WHITE


static func make(p_kind: String, p_color: Color, px: float = 40.0) -> GlyphIcon:
	var g := GlyphIcon.new()
	g.kind = p_kind
	g.color = p_color
	g.custom_minimum_size = Vector2(px, px)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return g


func _draw() -> void:
	var s := minf(size.x, size.y)
	var c := size * 0.5
	var col := color
	var w := maxf(2.0, s * 0.07)
	match kind:
		"pessoa":
			draw_circle(c + Vector2(0, -s * 0.2), s * 0.17, col)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.3, s * 0.4), c + Vector2(-s * 0.24, s * 0.05), c + Vector2(s * 0.24, s * 0.05), c + Vector2(s * 0.3, s * 0.4)]), col)
		"chama":
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s * 0.45), c + Vector2(s * 0.28, -s * 0.02), c + Vector2(s * 0.3, s * 0.2), c + Vector2(s * 0.12, s * 0.42), c + Vector2(-s * 0.14, s * 0.42), c + Vector2(-s * 0.3, s * 0.2), c + Vector2(-s * 0.22, -s * 0.12), c + Vector2(-s * 0.08, s * 0.02)]), col)
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, s * 0.02), c + Vector2(s * 0.12, s * 0.22), c + Vector2(0, s * 0.38), c + Vector2(-s * 0.12, s * 0.22)]), Color(1, 1, 1, 0.55))
		"montanha":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.45, s * 0.35), c + Vector2(-s * 0.1, -s * 0.3), c + Vector2(s * 0.05, -s * 0.05), c + Vector2(s * 0.18, -s * 0.2), c + Vector2(s * 0.45, s * 0.35)]), col)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.18, -s * 0.15), c + Vector2(-s * 0.1, -s * 0.3), c + Vector2(-s * 0.02, -s * 0.15)]), Color(1, 1, 1, 0.8))
		"espadas":
			draw_line(c + Vector2(-s * 0.35, -s * 0.35), c + Vector2(s * 0.3, s * 0.3), col, w * 1.4)
			draw_line(c + Vector2(s * 0.35, -s * 0.35), c + Vector2(-s * 0.3, s * 0.3), col, w * 1.4)
			draw_line(c + Vector2(s * 0.12, s * 0.28), c + Vector2(s * 0.28, s * 0.12), col, w * 1.6)
			draw_line(c + Vector2(-s * 0.12, s * 0.28), c + Vector2(-s * 0.28, s * 0.12), col, w * 1.6)
		"livro":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.42, -s * 0.28), c + Vector2(-s * 0.03, -s * 0.2), c + Vector2(-s * 0.03, s * 0.34), c + Vector2(-s * 0.42, s * 0.26)]), col)
			draw_colored_polygon(PackedVector2Array([c + Vector2(s * 0.42, -s * 0.28), c + Vector2(s * 0.03, -s * 0.2), c + Vector2(s * 0.03, s * 0.34), c + Vector2(s * 0.42, s * 0.26)]), col)
		"engrenagem":
			for i in 8:
				var a := i * TAU / 8.0
				draw_line(c + Vector2(cos(a), sin(a)) * s * 0.22, c + Vector2(cos(a), sin(a)) * s * 0.42, col, w * 2.2)
			draw_circle(c, s * 0.28, col)
			draw_circle(c, s * 0.12, Color(0.1, 0.08, 0.12))
		"play":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.25, -s * 0.35), c + Vector2(s * 0.35, 0), c + Vector2(-s * 0.25, s * 0.35)]), col)
		"claquete":
			draw_rect(Rect2(c + Vector2(-s * 0.38, -s * 0.05), Vector2(s * 0.76, s * 0.42)), col)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.4, -s * 0.12), c + Vector2(s * 0.34, -s * 0.34), c + Vector2(s * 0.38, -s * 0.2), c + Vector2(-s * 0.36, s * 0.0)]), col)
		"arena":
			draw_line(c + Vector2(-s * 0.35, -s * 0.35), c + Vector2(s * 0.3, s * 0.3), col, w * 1.4)
			draw_line(c + Vector2(s * 0.35, -s * 0.35), c + Vector2(-s * 0.3, s * 0.3), col, w * 1.4)
			draw_arc(c, s * 0.44, 0, TAU, 24, col, w * 0.7, true)
		"cristal":
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s * 0.48), c + Vector2(s * 0.28, -s * 0.1), c + Vector2(0, s * 0.48), c + Vector2(-s * 0.28, -s * 0.1)]), col)
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s * 0.48), c + Vector2(s * 0.28, -s * 0.1), c + Vector2(0, -s * 0.02)]), col.lightened(0.35))
		"caveira", "onda":
			for i in 3:
				draw_arc(c, s * (0.15 + i * 0.12), -PI * 0.8, -PI * 0.2, 12, col, w, true)
			draw_circle(c + Vector2(0, s * 0.2), s * 0.1, col)
		_:
			draw_circle(c, s * 0.3, col)
