extends Node
## Raiz de composição (autoload "Forja"): biblioteca, configurações, sessão e navegação.
## Propositalmente fino — lógica de jogo mora nos módulos, não aqui.

const VERSION := "0.9.31"
const SETTINGS_PATH := "user://forja/configuracoes.json"
const SESSION_PATH := "user://forja/sessao.json"

signal library_changed

var registry: ContentRegistry
var settings: Dictionary = {}
var session: Dictionary = {}
var nav: Dictionary = {}            # parâmetros passados entre telas
var _last_scene := ""

const DEFAULT_SETTINGS := {
	"sensibilidade_mouse": 0.0025,
	"inverter_y": false,
	"camera_lenta_radial": true,
	"tremor_camera": 1.0,
	"reduzir_flashes": false,
	"volume_mestre": 0.8,
	"volume_combate": 1.0,
	"volume_interface": 0.8,
	"volume_mundo": 0.9,                 # passos, quedas, objetos (Anexo VIII §324)
	"volume_ambiente": 0.8,
	"volume_musica": 0.7,
	"volume_voz": 1.0,
	"legendas_sons": false,              # acessibilidade (§326): legenda do que soa e de onde
	"audio_mono": false,
	"escala_ui": 1.0,
	"escala_render_3d": 1.0,
	"mostrar_fps": true,
	"segurar_para_canalizar": true,
	# Anexo 04.1: os exemplos que vêm com a FORJA não enchem as listas nem o seu universo.
	# Ficam no Laboratório de demonstração e voltam às listas quando você liga isto.
	"mostrar_exemplos": false,
	"menu_3d": true,                     # cena 3D do menu (desligar = fundo estático)
	# Replays (Cinema, anexo V §165–167): F7 grava; momentos importantes só se você ligar.
	"replay_qualidade": "equilibrada",
	"replay_limite_mb": 300.0,
	"replay_max_min": 10.0,
	"replay_momentos": false,
	"cenario_menu": "camara_cosmica",
}

const INPUTS := {
	"mover_frente": [KEY_W], "mover_tras": [KEY_S], "mover_esquerda": [KEY_A], "mover_direita": [KEY_D],
	"saltar": [KEY_SPACE], "correr": [KEY_SHIFT], "esquivar": [KEY_CTRL, KEY_C],
	"menu_radial": [KEY_Q], "travar_alvo": [KEY_R], "trocar_personagem": [KEY_TAB],
	"favorito_1": [KEY_1], "favorito_2": [KEY_2], "favorito_3": [KEY_3], "favorito_4": [KEY_4], "favorito_5": [KEY_5],
	"cancelar_poder": [KEY_X], "pausar": [KEY_ESCAPE], "ajuda": [KEY_F1], "trace": [KEY_F3],
	"salvar_rapido": [KEY_F5], "carregar_rapido": [KEY_F9], "reiniciar": [KEY_F8], "modo_espectador": [KEY_F2],
	"proximo_poder": [KEY_G], "evento_surpresa": [KEY_F6], "gravar_replay": [KEY_F7],
	"pegar": [KEY_E], "soltar": [KEY_Z], "arremessar_item": [KEY_T], "usar_item": [KEY_U],
	"inventario": [KEY_I], "cronica": [KEY_K], "mapa": [KEY_M], "depuracao_mundo": [KEY_F4],
	"voar": [KEY_V], "painel_universo": [KEY_J], "descansar": [KEY_B], "encarnar": [KEY_N], "conversar": [KEY_F],
	"modo_criador": [KEY_F10],
}
const MOUSE_INPUTS := {
	"acao_primaria": MOUSE_BUTTON_LEFT, "canal_poder": MOUSE_BUTTON_RIGHT,
	"intensidade_mais": MOUSE_BUTTON_WHEEL_UP, "intensidade_menos": MOUSE_BUTTON_WHEEL_DOWN,
}


func _ready() -> void:
	_setup_inputs()
	_load_settings()
	registry = ContentRegistry.new()
	registry.load_all()
	registry.changed.connect(func(): library_changed.emit())
	var r := AtomicFile.read_json(SESSION_PATH)
	session = r.data if r.ok and typeof(r.data) == TYPE_DICTIONARY else {}
	for e in registry.load_errors:
		push_warning("Biblioteca: " + e)
	_apply_settings()
	KeyBindings.apply(bindings())
	if not str(tutorial_state().get("ativo", "")).is_empty():
		_ensure_overlay.call_deferred()


func _setup_inputs() -> void:
	for action in INPUTS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for k in INPUTS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)
	for action in MOUSE_INPUTS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_INPUTS[action]
		InputMap.action_add_event(action, mb)


## Teclas atuais (padrão + trocas salvas). A interface de Configurações usa isto.
func bindings() -> Dictionary:
	return KeyBindings.merged(INPUTS, settings.get("teclas", {}))


## A tecla de agora de uma ação (a primeira, se houver várias), para os textos da tela.
func key_of(action: String) -> String:
	var keys: Array = bindings().get(action, [])
	return KeyBindings.key_name(int(keys[0])) if not keys.is_empty() else "—"


func set_binding(action: String, keys: Array) -> void:
	var t: Dictionary = settings.get("teclas", {})
	t[action] = keys
	settings["teclas"] = t
	save_settings()


func reset_bindings() -> void:
	settings.erase("teclas")
	save_settings()


func _load_settings() -> void:
	settings = DEFAULT_SETTINGS.duplicate(true)
	var r := AtomicFile.read_json(SETTINGS_PATH)
	if r.ok and typeof(r.data) == TYPE_DICTIONARY:
		settings.merge(r.data, true)


# ------------------------------------------------------------------ tutoriais (cap. 32, seção 37)

var _tutorial_overlay: Node


func tutorial_state() -> Dictionary:
	if not settings.has("tutorial"):
		settings["tutorial"] = {"ativo": "", "passo": 0, "concluidos": [], "marcas": {}}
	return settings["tutorial"]


func tutorial_start(id: String) -> void:
	var st := tutorial_state()
	st.ativo = id
	st.passo = 0
	save_settings()
	_ensure_overlay()


func tutorial_stop() -> void:
	tutorial_state().ativo = ""
	save_settings()
	if _tutorial_overlay != null:
		_tutorial_overlay.call("refresh")


func tutorial_advance() -> void:
	var st := tutorial_state()
	var t := TutorialChecks.find(str(st.ativo))
	st.passo = int(st.passo) + 1
	if int(st.passo) >= (t.get("passos", []) as Array).size():
		if not str(st.ativo) in st.concluidos:
			(st.concluidos as Array).append(str(st.ativo))
		st.ativo = ""
	save_settings()


## Marca algo que aconteceu de verdade numa partida (pegou arma, golpeou com ela, viu a crônica…).
func tutorial_mark(name: String) -> void:
	var st := tutorial_state()
	if (st.marcas as Dictionary).has(name):
		return
	st.marcas[name] = Time.get_unix_time_from_system()
	save_settings()


func _ensure_overlay() -> void:
	if _tutorial_overlay == null:
		_tutorial_overlay = TutorialOverlay.new()
		add_child(_tutorial_overlay)
	_tutorial_overlay.call("refresh")


## Exemplos e testes aparecem nas listas? (Configurações → "Mostrar exemplos")
func show_examples() -> bool:
	return bool(settings.get("mostrar_exemplos", false))


## Lista de definições para uma tela, respeitando "mostrar exemplos".
func listed(tipo: String, manter: String = "") -> Array[Dictionary]:
	return registry.listed(tipo, show_examples(), manter)


func save_settings() -> void:
	AtomicFile.write_json(SETTINGS_PATH, settings)
	_apply_settings()
	KeyBindings.apply(bindings())


## Canal do mixer → chave do volume nas configurações (Anexo VIII §324: uma fonte de verdade).
const BUS_VOLUMES := {"Master": "volume_mestre", "Combate": "volume_combate", "Interface": "volume_interface",
	"Mundo": "volume_mundo", "Ambiente": "volume_ambiente", "Musica": "volume_musica", "Voz": "volume_voz"}


func _apply_settings() -> void:
	for bus_name in BUS_VOLUMES:
		var bi := AudioServer.get_bus_index(bus_name)
		if bi >= 0:
			AudioServer.set_bus_volume_db(bi, linear_to_db(maxf(0.0001, float(settings.get(BUS_VOLUMES[bus_name], 1.0)))))
	if get_tree() and get_tree().root:
		get_tree().root.content_scale_factor = float(settings.escala_ui)
		get_tree().root.scaling_3d_scale = float(settings.escala_render_3d)


func save_session(data: Dictionary) -> void:
	session.merge(data, true)
	AtomicFile.write_json(SESSION_PATH, session)


func goto(scene: String, params: Dictionary = {}) -> void:
	nav = params
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false
	get_tree().call_deferred("change_scene_to_file", scene)
