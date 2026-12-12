class_name ForjaHUD
extends Control
## HUD de jogo (layout das referências do criador, docs/referencias/02_arena_hud_radial.png):
## retrato hexagonal e barras à esquerda, bússola no topo, título/modo e minimapa à direita,
## atalhos à esquerda, ações no canto inferior esquerdo, favoritos no centro inferior e
## a roda de verbos do poder no canto inferior direito (ampliada no centro com Q).
## As barras vêm das propriedades marcadas como visíveis: não existe "HP" fixo.

var world: SimWorld
var runner: EncounterRunner
var controlled: EntityState
var cam: Camera3D
var lock_target: EntityState
var radial_open := false
var radial_vec := Vector2.ZERO
var radial_items: Array[String] = []
var show_help := false
var show_trace := false
var spectator := false
var fps := 0.0
var item_line := ""
var state_line := ""                  # o que está prendendo/segurando o personagem, e como sair
var font: Font
var _toasts: Array = []
var _t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = ThemeDB.fallback_font


func toast(text: String, color: Color = Style.TEXT, dur: float = 3.0) -> void:
	_toasts.append({"text": text, "t": 0.0, "dur": dur, "cor": color})
	if _toasts.size() > 4:
		_toasts.pop_front()


func radial_selection() -> String:
	if radial_items.is_empty() or radial_vec.length() < 24.0:
		return ""
	var a := fposmod(radial_vec.angle() + PI / 2.0, TAU)
	var n := radial_items.size()
	var idx := int(round(a / (TAU / n))) % n
	return radial_items[idx]


func _process(delta: float) -> void:
	_t += delta
	fps = lerpf(fps, 1.0 / maxf(delta, 0.0001), 0.05)
	for t in _toasts:
		t.t += delta
	_toasts = _toasts.filter(func(x): return x.t < x.dur)
	queue_redraw()


func _txt(pos: Vector2, text: String, size_px: int = 15, color: Color = Style.TEXT, align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	draw_string_outline(font, pos, text, align, width, size_px, 4, Color(0, 0, 0, 0.75 * color.a))
	draw_string(font, pos, text, align, width, size_px, color)


func _panel(r: Rect2, accent: Color = Color(1, 1, 1, 0.12)) -> void:
	draw_rect(r, Color(0.07, 0.06, 0.08, 0.72))
	draw_rect(r, accent, false, 1.0)


func _draw() -> void:
	if world == null:
		return
	_draw_overheads()
	_draw_compass()
	_draw_title_and_radar()
	_draw_objective()
	if controlled != null and not spectator:
		_draw_portrait()
		_draw_shortcuts()
		_draw_actions()
		_draw_crosshair()
		_draw_hotbar()
		if not state_line.is_empty():
			_txt(Vector2(size.x * 0.5 - 300, size.y - 282), state_line, 15, Color(1, 0.85, 0.5), HORIZONTAL_ALIGNMENT_CENTER, 600)
		if not item_line.is_empty():
			# Até duas linhas (estado / teclas), centradas e estreitas o bastante para não invadir a roda.
			var lines := item_line.split("\n")
			var w := minf(700.0, size.x - 640.0)
			for i in lines.size():
				_txt(Vector2(size.x * 0.5 - w * 0.5, size.y - 250 + i * 19), lines[i], 14, Color(1, 0.95, 0.85), HORIZONTAL_ALIGNMENT_CENTER, w)
		if controlled.power() != null:
			if radial_open:
				_draw_wheel(size * 0.5, 1.45, true)
			else:
				_draw_wheel(Vector2(size.x - 150, size.y - 150), 0.82, false)
	_draw_feed()
	if show_help:
		_draw_help()
	if show_trace:
		_draw_trace()
	var y := size.y * 0.3
	for t in _toasts:
		var a := clampf((t.dur - t.t) / 0.5, 0.0, 1.0)
		var c: Color = t.cor
		_txt(Vector2(0, y), t.text, 22, Color(c.r, c.g, c.b, a), HORIZONTAL_ALIGNMENT_CENTER, size.x)
		y += 30
	if Forja.settings.get("mostrar_fps", true):
		_txt(Vector2(size.x - 330, size.y - 8), "%d FPS" % roundi(fps), 12, Style.TEXT_DIM)


# ------------------------------------------------------------------ retrato e barras

func _hex(c: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 6:
		var a := PI / 6.0 + i * TAU / 6.0
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts


func _draw_portrait() -> void:
	var e := controlled
	var pc := e.power().color() if e.power() != null else Style.ACCENT
	var c := Vector2(58, 56)
	draw_colored_polygon(_hex(c, 44), Color(0.08, 0.07, 0.09, 0.95))
	draw_colored_polygon(_hex(c, 37), pc.darkened(0.6))
	# Silhueta simples do herói dentro do hexágono.
	var cores: Dictionary = e.def.get("corpo", {}).get("cores", {})
	var skin := Color.html(str(cores.get("pele", "#c4906c")))
	var hair := Color.html(str(cores.get("cabelo", "#121015")))
	draw_circle(c + Vector2(0, -4), 13, skin)
	draw_colored_polygon(PackedVector2Array([c + Vector2(-14, -10), c + Vector2(-8, -14), c + Vector2(0, -24), c + Vector2(8, -14), c + Vector2(14, -10)]), hair)
	draw_colored_polygon(PackedVector2Array([c + Vector2(-22, 30), c + Vector2(-16, 12), c + Vector2(16, 12), c + Vector2(22, 30)]), Color.html(str(cores.get("roupa", "#1b1820"))).lightened(0.1))
	draw_rect(Rect2(c + Vector2(-7, -6), Vector2(5, 2)), pc.lightened(0.4))
	draw_rect(Rect2(c + Vector2(2, -6), Vector2(5, 2)), pc.lightened(0.4))
	var hx := _hex(c, 44)
	hx.append(hx[0])
	draw_polyline(hx, pc, 3.0, true)
	_txt(Vector2(112, 34), e.nome, 22, Color.WHITE)
	if e.props.has("nivel"):
		_txt(Vector2(380, 34), "Nv. %d" % int(e.props.num("nivel")), 18, Color.WHITE)
	var keys := []
	for k in e.props.keys():
		var d: Dictionary = e.props.get_def(k)
		if d.get("barra", false):
			keys.append([int(d.get("ordem", 9)), k])
	keys.sort()
	var y := 44.0
	var i := 0
	for pair in keys:
		var k: String = pair[1]
		var d: Dictionary = e.props.get_def(k)
		var v := e.props.num(k)
		var mx := e.props.display_max(k)
		var col := Color.html(str(d.get("cor", "#e8394d")))
		var w := 330.0 - i * 40.0
		var h := 20.0 if i == 0 else (16.0 if i == 1 else 9.0)
		var skew := 10.0
		var frac := clampf(v / mx, 0.0, 1.0)
		var x0 := 108.0
		draw_colored_polygon(PackedVector2Array([Vector2(x0, y), Vector2(x0 + w + skew, y), Vector2(x0 + w, y + h), Vector2(x0, y + h)]), Color(0, 0, 0, 0.6))
		if frac > 0.001:
			draw_colored_polygon(PackedVector2Array([Vector2(x0, y), Vector2(x0 + w * frac + skew, y), Vector2(x0 + w * frac, y + h), Vector2(x0, y + h)]), col)
			draw_rect(Rect2(x0, y + 1, w * frac, h * 0.3), Color(1, 1, 1, 0.2))
		if i < 2:
			_txt(Vector2(x0 + w - 150, y + h - 3), "%s / %s" % [PropertySet.fmt(v), PropertySet.fmt(mx)], 14 if i == 0 else 12, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, 150)
			_txt(Vector2(x0 + 6, y + h - 3), str(d.get("rotulo", k)), 11, Color(1, 1, 1, 0.75))
		y += h + 5
		i += 1
	if not e.is_active():
		var msg := "Fora de combate"
		if e.state == "incapacitado":
			var pol: Dictionary = e.def.get("derrota", {})
			var cond := world.combat.describe_condition(pol.get("condicao", {}))
			msg = "Incapacitado — " + (("volta em %.0f s" % maxf(e.revive_timer, 0.0)) if cond.is_empty() or world.combat.condition_ok(e, pol.get("condicao", {})) else cond)
		_txt(Vector2(0, size.y * 0.42), msg, 26, Style.WARN, HORIZONTAL_ALIGNMENT_CENTER, size.x)


var universe_mode := false            # Meu Universo: sem instante/reiniciar/carregar (o universo é contínuo)
var creator_hints := false            # modo criador ligado: os comandos de baixo são os do pincel
var creator_build := false            # … na parte de construir


func _draw_shortcuts() -> void:
	var items := [["Ajuda", "F1"], ["Espectador", "F2"], ["Trace do poder", "F3"], ["Salvar instante", "F5"], ["Reiniciar", "F8"], ["Carregar", "F9"], ["Trocar personagem", "Tab"]]
	if universe_mode:
		items = [["Ajuda", "F1"], ["Espectador", "F2"], ["Painel do universo", Forja.key_of("painel_universo")], ["Mapa", Forja.key_of("mapa")],
			["Descansar", Forja.key_of("descansar")], ["Pegar / pedir", Forja.key_of("pegar")], ["Encarnar quem está perto", Forja.key_of("encarnar")], ["Conversar com quem está perto", Forja.key_of("conversar")], ["Salvar o universo", Forja.key_of("salvar_rapido")]]
	var r := Rect2(16, 150, 180, 12 + items.size() * 24)
	_panel(r)
	for i in items.size():
		var y := r.position.y + 24 + i * 24
		draw_circle(Vector2(r.position.x + 16, y - 5), 4, Style.ACCENT_2.darkened(0.2))
		_txt(Vector2(r.position.x + 28, y), "%s (%s)" % items[i], 13, Color(1, 1, 1, 0.9))


func _draw_actions() -> void:
	var p := controlled.power()
	var verb_name := "Poder"
	if p != null and p.verbs.has(p.active_verb):
		verb_name = str(p.verbs[p.active_verb].nome)
	var items := [["Golpe / lançar massa", "LMB"], [verb_name, "RMB"], ["Esquivar", "CTRL"], ["Saltar", "ESPAÇO"], ["Travar alvo", "R"], ["Verbos", "Q"]]
	if creator_hints and creator_build:
		items = [["Pôr (arraste: linha; Ctrl: área)", "LMB"], ["Tirar a peça", "RMB"], ["Peça / móvel / planta", "1–0 / SHIFT / P"], ["Escolher (Shift: obra)", "Q"], ["Copiar / mover / apagar", "CTRL+C / X / DEL"], ["Terreno", "TAB"]]
	elif creator_hints:
		items = [["Aplicar o pincel (segure)", "LMB"], ["Pegar a altura (Aplainar)", "RMB"], ["Tamanho / força", "RODA / SHIFT"], ["Ferramenta / opção / travar", "1–0 / R / L"], ["Desfazer / refazer", "CTRL+Z / Y"], ["Subir / descer", "ESPAÇO / CTRL"]]
	var r := Rect2(16, size.y - 22 - items.size() * 26, 250, items.size() * 26 + 8)
	_panel(r)
	for i in items.size():
		var y := r.position.y + 22 + i * 26
		var key: String = items[i][1]
		var kw := font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 12
		draw_rect(Rect2(r.position.x + 8, y - 14, kw, 18), Color(1, 1, 1, 0.12))
		draw_rect(Rect2(r.position.x + 8, y - 14, kw, 18), Color(1, 1, 1, 0.35), false, 1.0)
		_txt(Vector2(r.position.x + 14, y - 1), key, 11, Color.WHITE)
		_txt(Vector2(r.position.x + 16 + kw, y), items[i][0], 13, Color(1, 1, 1, 0.92))


func _draw_crosshair() -> void:
	var c := size * 0.5
	var col := Color(1, 1, 1, 0.85)
	var hit := world.raycast(cam.global_position, -cam.global_transform.basis.z, 80.0, controlled)
	if hit.entidade != null and hit.entidade.team != controlled.team:
		col = Style.ACCENT_2
	draw_arc(c, 9, 0, TAU, 20, Color(0, 0, 0, 0.5), 3.0, true)
	draw_arc(c, 9, 0, TAU, 20, col, 1.5, true)
	draw_circle(c, 1.8, col)
	if lock_target != null and not cam.is_position_behind(lock_target.center()):
		var p := cam.unproject_position(lock_target.center())
		draw_arc(p, 22, 0, TAU, 4, Style.ACCENT_2, 2.0)


# ------------------------------------------------------------------ poder

## Ícones vetoriais dos verbos (sem arquivos de imagem).
func _glyph(kind: String, c: Vector2, s: float, col: Color) -> void:
	var w := maxf(1.5, s * 0.09)
	match kind:
		"condensar":
			draw_arc(c, s * 0.42, 0, TAU, 20, col, w, true)
			draw_circle(c, s * 0.16, col)
			for i in 4:
				var a := i * TAU / 4.0 + PI / 4.0
				draw_line(c + Vector2(cos(a), sin(a)) * s * 0.75, c + Vector2(cos(a), sin(a)) * s * 0.5, col, w, true)
		"projetar":
			draw_line(c + Vector2(-s * 0.6, s * 0.25), c + Vector2(s * 0.55, -s * 0.2), col, w * 1.3, true)
			draw_colored_polygon(PackedVector2Array([c + Vector2(s * 0.7, -s * 0.28), c + Vector2(s * 0.3, -s * 0.38), c + Vector2(s * 0.45, 0.0)]), col)
			draw_circle(c + Vector2(-s * 0.55, s * 0.25), s * 0.14, col)
		"revestir":
			draw_circle(c + Vector2(0, -s * 0.38), s * 0.16, col)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.3, -s * 0.15), c + Vector2(s * 0.3, -s * 0.15), c + Vector2(s * 0.2, s * 0.55), c + Vector2(-s * 0.2, s * 0.55)]), col)
			draw_arc(c, s * 0.75, -PI * 0.9, -PI * 0.1, 12, col, w, true)
		"moldar":
			var hx := _hex(c, s * 0.62)
			hx.append(hx[0])
			draw_polyline(hx, col, w, true)
			draw_line(c, c + Vector2(0, s * 0.62), col, w)
			draw_line(c, c + Vector2(-s * 0.54, -s * 0.31), col, w)
			draw_line(c, c + Vector2(s * 0.54, -s * 0.31), col, w)
		"sustentar", "muralha":
			for row in 3:
				var yy := c.y + (row - 1) * s * 0.32
				draw_rect(Rect2(c.x - s * 0.6, yy - s * 0.13, s * 1.2, s * 0.26), col, false, w)
				var xx := c.x + (0.0 if row % 2 == 0 else -s * 0.3)
				draw_line(Vector2(xx, yy - s * 0.13), Vector2(xx, yy + s * 0.13), col, w)
		"redirecionar":
			draw_arc(c, s * 0.55, PI * 0.9, PI * 2.2, 16, col, w * 1.2, true)
			var tip := c + Vector2(cos(PI * 2.2), sin(PI * 2.2)) * s * 0.55
			draw_colored_polygon(PackedVector2Array([tip + Vector2(s * 0.25, 0), tip + Vector2(-s * 0.1, -s * 0.22), tip + Vector2(-s * 0.1, s * 0.22)]), col)
		"dissipar":
			for i in 7:
				var a := i * 0.9
				draw_circle(c + Vector2(cos(a), sin(a)) * s * (0.2 + 0.08 * i), s * (0.12 - i * 0.012), col)
		"detonar":
			for i in 8:
				var a := i * TAU / 8.0
				draw_line(c + Vector2(cos(a), sin(a)) * s * 0.2, c + Vector2(cos(a), sin(a)) * s * (0.75 if i % 2 == 0 else 0.5), col, w * 1.2, true)
			draw_circle(c, s * 0.18, col)
		"lanca":
			draw_line(c + Vector2(-s * 0.7, s * 0.55), c + Vector2(s * 0.5, -s * 0.45), col, w * 1.2, true)
			draw_colored_polygon(PackedVector2Array([c + Vector2(s * 0.75, -s * 0.7), c + Vector2(s * 0.3, -s * 0.5), c + Vector2(s * 0.55, -s * 0.25)]), col)
		_:
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s * 0.6), c + Vector2(s * 0.45, 0), c + Vector2(0, s * 0.6), c + Vector2(-s * 0.45, 0)]), col)


func _app_glyph(app: Dictionary) -> String:
	var steps: Array = app.get("passos", [])
	for s in steps:
		var f := str(s.get("params", {}).get("forma", ""))
		if f == "lanca" or f == "muralha":
			return f
	return str(steps.back().get("verbo", "")) if not steps.is_empty() else ""


func _draw_hotbar() -> void:
	var p := controlled.power()
	var cx := size.x * 0.5
	var y := size.y - 84
	var n := 5
	var sw := 62.0
	var gap := 10.0
	var total := n * sw + (n - 1) * gap
	var x0 := cx - total * 0.5 + 30
	# Ícone de corrida à esquerda (como na referência).
	var rc := Vector2(x0 - 52, y + sw * 0.5)
	draw_circle(rc, 27, Color(0.07, 0.06, 0.08, 0.8))
	draw_arc(rc, 27, 0, TAU, 24, Color(1, 1, 1, 0.5), 1.5, true)
	draw_circle(rc + Vector2(4, -12), 4, Color.WHITE)
	draw_line(rc + Vector2(2, -6), rc + Vector2(-3, 6), Color.WHITE, 3.0)
	draw_line(rc + Vector2(-3, 6), rc + Vector2(6, 15), Color.WHITE, 3.0)
	draw_line(rc + Vector2(-3, 6), rc + Vector2(-11, 13), Color.WHITE, 3.0)
	draw_line(rc + Vector2(1, -3), rc + Vector2(10, 1), Color.WHITE, 2.5)
	draw_line(rc + Vector2(1, -3), rc + Vector2(-9, -1), Color.WHITE, 2.5)
	var pc := p.color() if p != null else Style.ACCENT
	for i in n:
		var r := Rect2(x0 + i * (sw + gap), y, sw, sw)
		var has := p != null and i < p.apps.size()
		var active: bool = has and not p.channel.is_empty() and p.channel.get("tipo", "") == "app" and int(p.channel.get("app", -1)) == i
		draw_rect(r, pc.darkened(0.75) if has else Color(0.12, 0.11, 0.13, 0.7))
		if has:
			_glyph(_app_glyph(p.apps[i]), r.get_center(), sw * 0.42, pc.lightened(0.35) if not active else Color.WHITE)
		var border := Color.WHITE if active else (pc if has else Color(1, 1, 1, 0.15))
		draw_rect(r, border, false, 2.0 if has else 1.0)
		draw_circle(Vector2(r.get_center().x, r.end.y + 4), 10, Color(0.05, 0.05, 0.06, 0.9))
		_txt(Vector2(r.get_center().x - 10, r.end.y + 9), str(i + 1), 12, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 20)
		if has:
			_txt(Vector2(r.position.x - 10, r.position.y - 6), str(p.apps[i].get("nome", "")), 11, Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_CENTER, sw + 20)
	if p == null:
		return
	# Intensidade e massa na mão, acima da barra.
	var imax := PowerInstance.intensity_max(p.def)
	var iw := 200.0
	var ix := cx - iw * 0.5 + 30
	draw_rect(Rect2(ix, y - 30, iw, 5), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(ix, y - 30, iw * clampf(p.intensity / imax, 0.0, 1.0), 5), pc)
	_txt(Vector2(ix + iw + 6, y - 24), "intensidade %d%%" % roundi(p.intensity * 100.0), 11, Style.TEXT_DIM)
	if p.held_mass != null and not p.held_mass.removed:
		_txt(Vector2(ix - 170, y - 24), "na mão: %s (%s)" % [PropertySet.fmt(p.held_mass.amount), p.held_mass.shape_attr("rotulo", p.held_mass.shape)], 12, pc.lightened(0.45), HORIZONTAL_ALIGNMENT_RIGHT, 165)


## Roda de verbos: círculos em volta do núcleo do poder (referência 02).
func _draw_wheel(c: Vector2, k: float, selecting: bool) -> void:
	var p := controlled.power()
	var pc := p.color()
	var n := radial_items.size()
	if n == 0:
		return
	var dist := 92.0 * k
	var rb := 33.0 * k
	var rcore := 42.0 * k
	var sel := radial_selection() if selecting else ""
	if selecting:
		draw_circle(c, dist + rb + 16, Color(0, 0, 0, 0.45))
	for i in n:
		var a := -PI / 2.0 + i * TAU / n
		var dirv := Vector2(cos(a), sin(a))
		draw_line(c + dirv * rcore, c + dirv * (dist - rb), Color(pc.r, pc.g, pc.b, 0.5), 2.0, true)
	for i in n:
		var a := -PI / 2.0 + i * TAU / n
		var bc := c + Vector2(cos(a), sin(a)) * dist
		var id := radial_items[i]
		var is_sel := id == sel
		var is_act := id == p.active_verb
		var glow := (0.5 + 0.5 * sin(_t * 6.0)) if (is_act and not p.channel.is_empty()) else 0.0
		var fill := Color(0.1, 0.08, 0.1, 0.92)
		if is_sel:
			fill = pc.darkened(0.15)
		elif is_act:
			fill = pc.darkened(0.45 - glow * 0.2)
		draw_circle(bc, rb + 3, Color(0, 0, 0, 0.55))
		draw_circle(bc, rb, fill)
		draw_arc(bc, rb, 0, TAU, 28, Color.WHITE if is_sel else pc.lightened(0.2), 2.0 if (is_sel or is_act) else 1.2, true)
		var icon := str(p.verbs[id].get("icone", id))
		_glyph(icon if not icon.is_empty() else id, bc + Vector2(0, -rb * 0.18), rb * 0.55, Color.WHITE)
		_txt(Vector2(bc.x - 60, bc.y + rb * 0.68), str(p.verbs[id].nome), int(12 * k) if k > 1.0 else 11, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 120)
	draw_circle(c, rcore + 4, Color(0, 0, 0, 0.6))
	draw_circle(c, rcore, pc.darkened(0.35))
	draw_arc(c, rcore, 0, TAU, 36, pc.lightened(0.3), 2.5, true)
	draw_arc(c, rcore - 5, 0, TAU, 36, Color(1, 1, 1, 0.25), 1.0, true)
	var title := str(p.def.get("nome", "")).split(" (")[0]
	var words := title.split(" ")
	if words.size() >= 2:
		_txt(Vector2(c.x - rcore, c.y - 2), words[0], int(14 * k), Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, rcore * 2)
		_txt(Vector2(c.x - rcore, c.y + 14 * k), " ".join(words.slice(1)), int(14 * k), Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, rcore * 2)
	else:
		_txt(Vector2(c.x - rcore, c.y + 5), title, int(14 * k), Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, rcore * 2)


# ------------------------------------------------------------------ mundo

func _draw_compass() -> void:
	var cx := size.x * 0.5
	var w := 360.0
	var y := 22.0
	draw_line(Vector2(cx - w * 0.5, y), Vector2(cx + w * 0.5, y), Color(1, 1, 1, 0.35), 1.5)
	var yaw := cam.global_rotation.y
	var labels := {0: "N", 90: "O", 180: "S", 270: "L"}
	for deg in range(0, 360, 15):
		var rel := wrapf(deg - rad_to_deg(yaw), -180.0, 180.0)
		if absf(rel) > 60.0:
			continue
		var x := cx - rel / 60.0 * w * 0.5
		var a := 1.0 - absf(rel) / 60.0
		if labels.has(deg):
			_txt(Vector2(x - 10, y + 22), labels[deg], 18, Color(1, 1, 1, a), HORIZONTAL_ALIGNMENT_CENTER, 20)
			draw_line(Vector2(x, y - 6), Vector2(x, y + 6), Color(1, 1, 1, a), 2.0)
		else:
			draw_line(Vector2(x, y - 3), Vector2(x, y + 3), Color(1, 1, 1, a * 0.7), 1.0)
	if lock_target != null:
		var d := lock_target.position - cam.global_position
		var ang := wrapf(rad_to_deg(atan2(-d.x, -d.z) - yaw), -180.0, 180.0)
		if absf(ang) < 60.0:
			var x := cx - ang / 60.0 * w * 0.5
			draw_colored_polygon(PackedVector2Array([Vector2(x, y + 4), Vector2(x - 5, y + 12), Vector2(x + 5, y + 12)]), Style.ACCENT_2)


func _draw_objective() -> void:
	if runner == null:
		return
	_txt(Vector2(0, 72), runner.objective_text(), 14, Style.WARN, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	var law: Dictionary = runner.enc.get("lei", {})
	if not law.is_empty():
		_txt(Vector2(0, 92), "Lei alternativa: %s" % law.get("rotulo", ""), 13, Style.PURPLE.lightened(0.3), HORIZONTAL_ALIGNMENT_CENTER, size.x)


func _draw_title_and_radar() -> void:
	var title := "Arena"
	var modo_id := ""
	if runner != null:
		title = str(runner.enc.get("titulo", "Arena"))
		modo_id = str(runner.enc.get("modo", ""))
	var modo: String = {"batalha": "Batalha épica", "sobrevivencia": "Sobrevivência", "laboratorio": "Criação e experimento"}.get(modo_id, "Jogo")
	_txt(Vector2(size.x - 570, 32), title, 20, Color("#ffd9a0"), HORIZONTAL_ALIGNMENT_RIGHT, 400)
	_txt(Vector2(size.x - 570, 52), "Modo: %s" % modo, 13, Color("#ffc36a"), HORIZONTAL_ALIGNMENT_RIGHT, 400)
	if runner != null:
		_txt(Vector2(size.x - 570, 72), "%02d:%02d" % [int(runner.elapsed) / 60, int(runner.elapsed) % 60], 14, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, 400)
	var c := Vector2(size.x - 84, 92)
	var R := 66.0
	draw_circle(c, R + 6, Color(0.05, 0.05, 0.06, 0.8))
	draw_circle(c, R, Color(0.25, 0.22, 0.2, 0.55))
	draw_arc(c, R + 4, 0, TAU, 48, Color(1, 1, 1, 0.55), 2.0, true)
	var center := controlled.position if controlled != null and not spectator else cam.global_position
	var yaw := cam.global_rotation.y
	var scale_r := R / 32.0
	for e in world.entities:
		if e.state == "morto":
			continue
		var d := e.position - center
		var v := Vector2(d.x, d.z).rotated(yaw) * scale_r
		if v.length() > R - 4:
			v = v.normalized() * (R - 4)
		if e == controlled and not spectator:
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -9), c + Vector2(6, 6), c + Vector2(0, 2), c + Vector2(-6, 6)]), Style.ACCENT_2)
			continue
		var col := Style.ACCENT_2 if e.team == 1 else (Style.OK if e.team == 0 else Color("#e0b060"))
		draw_circle(c + v, 4.0 if e.is_active() else 2.5, col)


func _draw_overheads() -> void:
	for e in world.entities:
		if e == controlled and not spectator:
			continue
		if e.state == "morto":
			continue
		var top := e.position + Vector3.UP * (e.height + 0.45)
		if cam.is_position_behind(top):
			continue
		var d := cam.global_position.distance_to(top)
		if d > 55.0:
			continue
		var p := cam.unproject_position(top)
		var a := clampf(1.2 - d / 55.0, 0.25, 1.0)
		var col := Style.ACCENT_2 if e.team == 1 else (Style.OK if e.team == 0 else Color("#e0b060"))
		var ik := world.combat.integrity_key()
		if e.props.has(ik):
			var f := clampf(e.props.num(ik) / maxf(1.0, e.props.max_value(ik)), 0.0, 1.0)
			draw_rect(Rect2(p.x - 45, p.y, 90, 7), Color(0, 0, 0, 0.65 * a))
			draw_rect(Rect2(p.x - 45, p.y, 90 * f, 7), Color(col.r, col.g, col.b, a))
		var label := e.nome if e.is_active() else "%s (caído)" % e.nome
		_txt(Vector2(p.x - 100, p.y - 4), label, 13, Color(1, 1, 1, a), HORIZONTAL_ALIGNMENT_CENTER, 200)


func _draw_feed() -> void:
	var y := size.y - 205
	var now := world.clock.time
	var shown := 0
	for i in range(world.bus.log.size() - 1, -1, -1):
		var entry: Dictionary = world.bus.log[i]
		var age := now - float(entry.t)
		if age > 7.0 or shown >= 4:
			break
		if entry.tipo in ["poder", "entrada"]:
			continue
		var a := clampf(1.0 - (age - 5.0) / 2.0, 0.0, 1.0)
		_txt(Vector2(20, y), str(entry.texto), 13, Color(1, 1, 1, 0.85 * a))
		y -= 18
		shown += 1


func _draw_help() -> void:
	var lines := [
		"MOVIMENTO  WASD andar  •  Shift correr  •  Espaço saltar (de novo no ar)  •  Ctrl/C esquiva",
		"COMBATE    Botão esquerdo: golpe — ou lança a massa que está na mão",
		"PODER      Botão direito: verbo ativo (pressionar / segurar / soltar)",
		"           Roda do mouse: intensidade  •  Q segurado: roda de verbos no centro",
		"           1–5: aplicações favoritas (macros dos verbos)  •  X: cancelar canal  •  G: próximo poder",
		"CÂMERA     Mouse: olhar  •  R: travar alvo  •  F2: espectador",
		"ARENA      Tab: trocar de personagem  •  F5 salvar instante  •  F9 carregar  •  F8 reiniciar",
		"EVENTOS    F6: acontecimento surpresa aqui e agora  •  F2 assistir  •  Tab assumir outro participante",
		"DEPURAÇÃO  F3: trace do poder (nós executados, valores, falhas)",
	]
	var w := 780.0
	var h := 30.0 + lines.size() * 24.0
	var r := Rect2((size.x - w) * 0.5, size.y * 0.5 - h * 0.5, w, h)
	draw_rect(r, Color(0.06, 0.05, 0.07, 0.94))
	draw_rect(r, Style.ACCENT, false, 1.5)
	for i in lines.size():
		_txt(r.position + Vector2(18, 30 + i * 24), lines[i], 14, Color.WHITE)


func _draw_trace() -> void:
	var p := controlled.power() if controlled != null else null
	var r := Rect2(size.x - 480, 190, 460, 330)
	draw_rect(r, Color(0.05, 0.04, 0.06, 0.9))
	draw_rect(r, Style.PURPLE, false, 1.0)
	_txt(r.position + Vector2(12, 22), "TRACE DO PODER (F3)", 14, Style.PURPLE.lightened(0.4))
	if p == null:
		return
	var y := r.position.y + 44
	var recs := p.trace.slice(maxi(0, p.trace.size() - 7))
	recs.reverse()
	for rec in recs:
		if y > r.end.y - 24:
			break
		_txt(Vector2(r.position.x + 12, y), "t=%.1f  %s/%s %s" % [rec.t, rec.verbo, rec.evento, "" if rec.ok else "✗ " + str(rec.erro)], 13, Color.WHITE)
		y += 17
		for s in rec.passos.slice(0, 4):
			var info := ", ".join(PackedStringArray(s.info.keys().map(func(k): return "%s=%s" % [k, _short(s.info[k])])))
			var col := Style.WARN if s.falha != null else Style.TEXT_DIM
			_txt(Vector2(r.position.x + 24, y), "%s %s %s" % [s.op.trim_prefix("op."), info, ("— " + str(s.falha)) if s.falha != null else ""], 11, col)
			y += 14
		y += 4
	var st := world.vm.stats
	_txt(Vector2(r.position.x + 12, r.end.y - 10), "VM: %d execuções, %d instruções, %d abortos" % [st.execucoes, st.instrucoes, st.abortos], 11, Style.TEXT_DIM)


func _short(v: Variant) -> String:
	if typeof(v) == TYPE_FLOAT:
		return "%.1f" % v
	return str(v)
