class_name TutorialOverlay
extends CanvasLayer
## Painel do tutorial em andamento (fica por cima de qualquer tela, até sair). Mostra o passo,
## abre a tela certa e confere sozinho — a cada segundo — se o passo já foi feito de verdade.

var panel: PanelContainer
var _title: Label
var _text: Label
var _open: Button
var _state: Label
var _body: Control
var _acc := 0.0


func _ready() -> void:
	layer = 60
	panel = Style.panel(10)
	panel.theme = Style.theme()
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.custom_minimum_size = Vector2(330, 0)
	panel.position = Vector2(-346, 180)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)
	var v := VBoxContainer.new()
	panel.add_child(v)
	var top := HBoxContainer.new()
	_title = Style.label("", 14, Style.ACCENT_2)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_title)
	top.add_child(Style.button("–", func() -> void:
		_body.visible = not _body.visible
		panel.reset_size(), 24))
	v.add_child(top)
	_body = VBoxContainer.new()
	v.add_child(_body)
	v = _body
	_text = Style.label("", 13, Style.TEXT)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size.x = 310
	v.add_child(_text)
	_state = Style.label("", 12, Style.TEXT_DIM)
	v.add_child(_state)
	var h := HBoxContainer.new()
	_open = Style.button("Abrir", _go, 28)
	h.add_child(_open)
	h.add_child(Style.button("Conferir", func() -> void: _check(true), 28))
	h.add_child(Style.button("Sair", func() -> void: Forja.tutorial_stop(), 28))
	v.add_child(h)
	refresh()


func refresh() -> void:
	var t := TutorialChecks.find(str(Forja.tutorial_state().get("ativo", "")))
	if t.is_empty():
		visible = false
		return
	visible = true
	var i := int(Forja.tutorial_state().get("passo", 0))
	var steps: Array = t.get("passos", [])
	_title.text = "Tutorial: %s  (%d/%d)" % [t.titulo, mini(i + 1, steps.size()), steps.size()]
	_text.text = str(steps[mini(i, steps.size() - 1)].get("texto", "")) if not steps.is_empty() else ""
	_open.visible = i < steps.size() and steps[i].has("abrir")
	_state.text = "Quando você fizer, o passo é marcado sozinho."


func _go() -> void:
	var t := TutorialChecks.find(str(Forja.tutorial_state().get("ativo", "")))
	var i := int(Forja.tutorial_state().get("passo", 0))
	var steps: Array = t.get("passos", [])
	if i < steps.size() and steps[i].has("abrir"):
		Forja.goto(str(steps[i].abrir), {})


func _process(delta: float) -> void:
	if not visible:
		return
	_acc += delta
	if _acc >= 1.0:
		_acc = 0.0
		_check(false)


func _check(manual: bool) -> void:
	var t := TutorialChecks.find(str(Forja.tutorial_state().get("ativo", "")))
	if t.is_empty():
		return
	var i := int(Forja.tutorial_state().get("passo", 0))
	var steps: Array = t.get("passos", [])
	if i >= steps.size():
		return
	if TutorialChecks.done(steps[i].get("verifica", {}), Forja.registry, Forja.tutorial_state().get("marcas", {})):
		Forja.tutorial_advance()
		refresh()
	elif manual:
		_state.text = "Ainda não: faça o que o passo pede (e salve, se for uma criação)."
