class_name CinemaTimelineView
extends Control
## Timeline do estúdio (§143): régua com tempo e marcadores, trilhas com nome e controles
## (travar, silenciar, isolar), clipes (arrastar move, borda direita redimensiona) e
## quadros-chave (losangos, arrastar muda o tempo). Edita o MESMO dicionário da cena pelas
## funções do CinemaModel; avisa o estúdio antes (ponto de desfazer) e depois de mudar.

signal seek(t: float)
signal selected(kind: String, track_id: String, item_id: String)
signal about_to_change()
signal changed()
signal add_at(track_id: String, t: float)

const HEADER_W := 168.0
const RULER_H := 22.0
const ROW_H := 26.0
const TYPE_COLOR := {"camera": Color("#54CDE6"), "corte": Color("#9fb3c8"), "ator": Color("#FF598C"), "dialogo": Color("#E5BB69"), "texto": Color("#c8b8ff"), "luz": Color("#ffd27a")}

var scene: Dictionary = {}
var time := 0.0
var px_per_s := 60.0
var scroll_s := 0.0
var snap := true
var sel_track := ""
var sel_item := ""
var _drag := ""                     # "", "cursor", "mover", "redim", "chave", "rolar"
var _drag_track: Dictionary = {}
var _drag_item: Dictionary = {}
var _drag_off := 0.0
var _pressed_change := false


var _user_zoom := false


func _ready() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_CLICK
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(func() -> void:
		if not _user_zoom:
			fit()
		queue_redraw())


func set_scene(sc: Dictionary) -> void:
	var same := str(sc.get("id", "")) == str(scene.get("id", "-"))
	scene = sc
	if not same or not _user_zoom:
		_user_zoom = false
		fit()
	queue_redraw()


## Zoom para a cena inteira caber.
func fit() -> void:
	_user_zoom = false
	var w := maxf(size.x - HEADER_W - 12.0, 200.0)
	px_per_s = clampf(w / maxf(float(scene.get("duracao", 10.0)), 1.0), 4.0, 400.0)
	scroll_s = 0.0


func t_to_x(t: float) -> float:
	return HEADER_W + (t - scroll_s) * px_per_s


func x_to_t(x: float) -> float:
	return clampf(scroll_s + (x - HEADER_W) / px_per_s, 0.0, float(scene.get("duracao", 10.0)))


func _tracks() -> Array:
	return scene.get("trilhas", [])


func content_height() -> float:
	return RULER_H + ROW_H * _tracks().size() + 8.0


func _row_y(i: int) -> float:
	return RULER_H + ROW_H * i


func _draw() -> void:
	var font := get_theme_default_font()
	var dur := float(scene.get("duracao", 10.0))
	draw_rect(Rect2(Vector2.ZERO, size), Color("#15111a"))
	draw_rect(Rect2(0, 0, size.x, RULER_H), Color("#211B28"))
	# Régua: marca a cada 1/5/10 s conforme o zoom.
	var step := 1.0 if px_per_s >= 40.0 else (5.0 if px_per_s >= 10.0 else 10.0)
	var t0 := floorf(scroll_s / step) * step
	var tt := t0
	while tt <= dur + 0.001 and t_to_x(tt) < size.x:
		var x := t_to_x(tt)
		if x >= HEADER_W:
			draw_line(Vector2(x, RULER_H - 8), Vector2(x, size.y), Color(1, 1, 1, 0.06))
			draw_string(font, Vector2(x + 3, 14), _fmt(tt), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Style.TEXT_DIM)
		tt += step
	var end_x := t_to_x(dur)
	if end_x < size.x:
		draw_rect(Rect2(end_x, 0, size.x - end_x, size.y), Color(0, 0, 0, 0.35))
	for m in scene.get("marcadores", []):
		var mx := t_to_x(float(m.t))
		if mx >= HEADER_W:
			draw_colored_polygon(PackedVector2Array([Vector2(mx, RULER_H), Vector2(mx - 5, RULER_H - 8), Vector2(mx + 5, RULER_H - 8)]), Style.GOLD)
			draw_string(font, Vector2(mx + 6, RULER_H - 2), str(m.nome), HORIZONTAL_ALIGNMENT_LEFT, 120, 10, Style.GOLD)
	# Trilhas
	var tracks := _tracks()
	for i in tracks.size():
		var tr: Dictionary = tracks[i]
		var y := _row_y(i)
		var col: Color = TYPE_COLOR.get(str(tr.tipo), Style.TEXT_DIM)
		var muted := bool(tr.get("silenciada", false))
		draw_rect(Rect2(0, y, size.x, ROW_H), Color("#1b1620") if i % 2 == 0 else Color("#19141e"))
		if str(tr.id) == sel_track and sel_item.is_empty():
			draw_rect(Rect2(0, y, size.x, ROW_H), Color(col, 0.10))
		draw_rect(Rect2(0, y, HEADER_W - 2, ROW_H - 1), Color("#241d2b"))
		draw_rect(Rect2(0, y, 4, ROW_H - 1), col)
		var flags := ("T" if bool(tr.get("bloqueada", false)) else "") + (" M" if muted else "") + (" S" if bool(tr.get("isolada", false)) else "")
		draw_string(font, Vector2(9, y + 17), str(tr.nome), HORIZONTAL_ALIGNMENT_LEFT, HEADER_W - 50, 12, Style.TEXT if not muted else Style.TEXT_DIM)
		draw_string(font, Vector2(HEADER_W - 40, y + 17), flags, HORIZONTAL_ALIGNMENT_RIGHT, 36, 11, Style.WARN)
		for c in tr.get("clipes", []):
			var x0 := maxf(t_to_x(float(c.inicio)), HEADER_W)
			var x1 := t_to_x(CinemaModel.clip_end(c))
			if x1 < HEADER_W or x0 > size.x:
				continue
			var r := Rect2(x0, y + 3, maxf(x1 - x0, 3.0), ROW_H - 6)
			var is_sel := str(c.get("id", "")) == sel_item
			draw_rect(r, Color(col, 0.30 if not muted else 0.12))
			draw_rect(r, Color(col, 0.95) if is_sel else Color(col, 0.6), false, 2.0 if is_sel else 1.0)
			draw_string(font, r.position + Vector2(4, 13), _clip_label(tr, c), HORIZONTAL_ALIGNMENT_LEFT, maxf(r.size.x - 6, 1.0), 11, Style.TEXT)
		var keys: Array = tr.get("chaves", [])
		for k in keys.size():
			var kx := t_to_x(float(keys[k].t))
			if kx < HEADER_W - 1 or kx > size.x:
				continue
			var cy := y + ROW_H * 0.5
			var s := 6.0 if "%s#%d" % [tr.id, k] != sel_item else 8.0
			var poly := PackedVector2Array([Vector2(kx, cy - s), Vector2(kx + s, cy), Vector2(kx, cy + s), Vector2(kx - s, cy)])
			draw_colored_polygon(poly, col if "%s#%d" % [tr.id, k] != sel_item else Style.TEXT)
		if keys.size() > 1:
			draw_line(Vector2(maxf(t_to_x(float(keys[0].t)), HEADER_W), y + ROW_H * 0.5), Vector2(t_to_x(float(keys[-1].t)), y + ROW_H * 0.5), Color(col, 0.35), 1.0)
	# Cursor de tempo
	var cx := t_to_x(time)
	if cx >= HEADER_W:
		draw_line(Vector2(cx, 0), Vector2(cx, size.y), Style.ACCENT, 2.0)
		draw_colored_polygon(PackedVector2Array([Vector2(cx - 6, 0), Vector2(cx + 6, 0), Vector2(cx, 9)]), Style.ACCENT)
	if tracks.is_empty():
		draw_string(font, Vector2(HEADER_W + 12, RULER_H + 22), "Sem trilhas ainda — use os botões \"+\" à esquerda ou um assistente.", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Style.TEXT_DIM)


func _clip_label(tr: Dictionary, c: Dictionary) -> String:
	match str(tr.tipo):
		"ator":
			var a := CinemaModel.actor(scene, str(c.get("ator", "")))
			return "%s: %s" % [a.get("nome", "?"), CinemaModel.ACOES.get(str(c.get("acao", "")), {}).get("rotulo", c.get("acao", ""))]
		"dialogo":
			var a2 := CinemaModel.actor(scene, str(c.get("ator", "")))
			var tx := str(c.get("texto", ""))
			return "%s: %s" % [a2.get("nome", "?"), tx if not tx.is_empty() else "(fala vazia)"]
		"texto":
			return str(c.get("texto", ""))
		"corte":
			var cam := CinemaModel.track(scene, str(c.get("camera", "")))
			return "→ " + str(cam.get("nome", "?"))
	return ""


static func _fmt(t: float) -> String:
	return "%d:%02d" % [int(t) / 60, int(t) % 60] if t >= 60.0 else "%ds" % int(t)


# ------------------------------------------------------------------ mouse

func _hit(pos: Vector2) -> Dictionary:
	if pos.y < RULER_H:
		return {"area": "regua"}
	var i := int((pos.y - RULER_H) / ROW_H)
	var tracks := _tracks()
	if i < 0 or i >= tracks.size():
		return {"area": "vazio"}
	var tr: Dictionary = tracks[i]
	if pos.x < HEADER_W:
		return {"area": "cabecalho", "trilha": tr}
	var keys: Array = tr.get("chaves", [])
	for k in keys.size():
		if absf(t_to_x(float(keys[k].t)) - pos.x) <= 7.0:
			return {"area": "chave", "trilha": tr, "indice": k}
	var clips: Array = tr.get("clipes", [])
	for ci in range(clips.size() - 1, -1, -1):
		var c: Dictionary = clips[ci]
		var x0 := t_to_x(float(c.inicio))
		var x1 := t_to_x(CinemaModel.clip_end(c))
		if pos.x >= x0 - 1.0 and pos.x <= x1 + 1.0:
			return {"area": "borda" if pos.x >= x1 - 6.0 else "clipe", "trilha": tr, "clipe": c}
	return {"area": "trilha", "trilha": tr}


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.pressed and mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var dir := 1.0 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0
			if mb.ctrl_pressed:
				_user_zoom = true
				var at := x_to_t(mb.position.x)
				px_per_s = clampf(px_per_s * (1.2 if dir > 0 else 1.0 / 1.2), 2.0, 600.0)
				scroll_s = maxf(0.0, at - (mb.position.x - HEADER_W) / px_per_s)
			else:
				scroll_s = clampf(scroll_s - dir * 40.0 / px_per_s, 0.0, maxf(float(scene.get("duracao", 10.0)) - 1.0, 0.0))
			queue_redraw()
			accept_event()
			return
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			grab_focus()
			var h := _hit(mb.position)
			_drag = ""
			_pressed_change = false
			match str(h.area):
				"regua", "vazio":
					_drag = "cursor"
					_set_time(x_to_t(mb.position.x))
				"cabecalho":
					sel_track = str(h.trilha.id)
					sel_item = ""
					selected.emit("trilha", sel_track, "")
				"chave":
					sel_track = str(h.trilha.id)
					sel_item = "%s#%d" % [h.trilha.id, int(h.indice)]
					selected.emit("chave", sel_track, sel_item)
					_drag = "chave"
					_drag_track = h.trilha
					_drag_item = (h.trilha.chaves as Array)[int(h.indice)]
				"clipe", "borda":
					sel_track = str(h.trilha.id)
					sel_item = str(h.clipe.get("id", ""))
					selected.emit("clipe", sel_track, sel_item)
					_drag = "redim" if str(h.area) == "borda" else "mover"
					_drag_track = h.trilha
					_drag_item = h.clipe
					_drag_off = x_to_t(mb.position.x) - float(h.clipe.inicio)
				"trilha":
					sel_track = str(h.trilha.id)
					sel_item = ""
					selected.emit("trilha", sel_track, "")
					if mb.double_click:
						add_at.emit(sel_track, x_to_t(mb.position.x))
					else:
						_drag = "cursor"
						_set_time(x_to_t(mb.position.x))
			queue_redraw()
		else:
			if _pressed_change:
				changed.emit()
			_drag = ""
			_pressed_change = false
	elif ev is InputEventMouseMotion and not _drag.is_empty():
		var mm := ev as InputEventMouseMotion
		var t := x_to_t(mm.position.x)
		match _drag:
			"cursor":
				_set_time(t)
			"mover":
				_begin_change()
				CinemaModel.move_clip(scene, _drag_track, _drag_item, t - _drag_off, snap and not mm.shift_pressed)
			"redim":
				_begin_change()
				CinemaModel.resize_clip(scene, _drag_track, _drag_item, t - float(_drag_item.inicio), snap and not mm.shift_pressed)
			"chave":
				if not bool(_drag_track.get("bloqueada", false)):
					_begin_change()
					_drag_item.t = snappedf(t, 0.05) if snap and not mm.shift_pressed else t
					(_drag_track.chaves as Array).sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.t) < float(b.t))
					sel_item = "%s#%d" % [_drag_track.id, (_drag_track.chaves as Array).find(_drag_item)]
		queue_redraw()


func _begin_change() -> void:
	if not _pressed_change:
		_pressed_change = true
		about_to_change.emit()


func _set_time(t: float) -> void:
	time = t
	seek.emit(t)
	queue_redraw()
