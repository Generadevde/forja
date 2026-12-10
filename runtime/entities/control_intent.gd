class_name ControlIntent
extends RefCounted
## Intenções de controle de UM tick. Teclado e IA produzem exatamente esta estrutura:
## é assim que NPC e jogador usam as mesmas ações.

var move: Vector2 = Vector2.ZERO     # x = direita, y = frente (relativo à câmera/olhar)
var move_basis_yaw: float = 0.0      # yaw da câmera (jogador) ou do olhar (IA)
var aim_dir: Vector3 = Vector3.FORWARD
var aim_point: Vector3 = Vector3.ZERO
var sprint: bool = false
var jump_pressed: bool = false
var jump_held: bool = false
var dash_pressed: bool = false
var primary_pressed: bool = false     # ação física / verbo primário do poder
var channel_pressed: bool = false     # verbo ativo
var channel_held: bool = false
var channel_released: bool = false
var app_slot: int = -1                # aplicação favorita (0..4)
var app_pressed: bool = false
var app_held: bool = false
var app_released: bool = false
var select_verb: String = ""          # troca de verbo ativo (menu radial)
var intensity_steps: int = 0          # +1/-1 da roda do mouse
var next_power: bool = false          # alterna entre poderes (copiados, formas, múltiplos)
var select_power: int = -1            # vai direto a um poder (IA com vários poderes)
var fly_toggle: bool = false          # liga/desliga o voo
var descend_held: bool = false        # em voo: descer (subir = saltar segurado)
var look_dir: Vector3 = Vector3.ZERO  # para onde o olhar aponta (voo segue o olhar); vazio = mira
var pick_pressed: bool = false        # itens: pegar o mais próximo ao alcance
var drop_pressed: bool = false
var throw_item_pressed: bool = false
var use_item_pressed: bool = false
var cancel: bool = false


func clear_edges() -> void:
	jump_pressed = false
	dash_pressed = false
	primary_pressed = false
	channel_pressed = false
	channel_released = false
	app_pressed = false
	app_released = false
	select_verb = ""
	intensity_steps = 0
	cancel = false
	next_power = false
	select_power = -1
	fly_toggle = false
	pick_pressed = false
	drop_pressed = false
	throw_item_pressed = false
	use_item_pressed = false
