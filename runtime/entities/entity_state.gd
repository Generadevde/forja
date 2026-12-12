class_name EntityState
extends RefCounted
## Estado de UMA instância de entidade. A definição (JSON) é compartilhada e imutável;
## dois clones do mesmo herói têm PropertySet, memória e poderes próprios.

var uid: int = 0
var def_id: String = ""
var def: Dictionary = {}
var nome: String = ""
var team: int = 0
var tags: PackedStringArray = PackedStringArray()
var props: PropertySet = PropertySet.new()
var powers: Array[PowerInstance] = []
var active_power: int = 0

# Corpo e movimento (simulação; a apresentação só lê).
var position: Vector3 = Vector3.ZERO
var velocity: Vector3 = Vector3.ZERO
var facing: Vector3 = Vector3.FORWARD
var aim_dir: Vector3 = Vector3.FORWARD
var aim_point: Vector3 = Vector3.ZERO
var radius: float = 0.42
var height: float = 1.8
var on_ground: bool = true
var body: Node = null              # CharacterBody3D quando houver física; null em testes

# Estados de ação (janelas de animação, não cooldowns de RPG).
var state: String = "ativo"        # ativo | incapacitado | morto
var revive_timer: float = 0.0
var strike_timer: float = 0.0      # duração do golpe em andamento
var strike_hit_done: bool = false
var strike_combo: int = 0
var dash_timer: float = 0.0
var dash_dir: Vector3 = Vector3.ZERO
var hurt_timer: float = 0.0
var stagger: float = 0.0
var jump_held_time: float = 0.0
var last_attacker_uid: int = 0

# Fase 2: estados, tempo local, invocação, telecinese, transformação, histórico.
var statuses: Dictionary = {}       # estado -> {pilhas, restante, intensidade, fonte}
var time_scale: float = 1.0
var prev_position: Vector3 = Vector3.ZERO
var last_damage_time: float = -1.0e9
var summoner_uid: int = 0
var summon_timer: float = -1.0
var held_by_uid: int = 0
var thrown: Dictionary = {}
var charge: Dictionary = {}
var base_def: Dictionary = {}       # definição original (antes de transformações)
var form: String = ""
var evo: Dictionary = {}              # estado da evolução (progresso, maestria, regras, histórico) — EvolutionSystem
var life: Dictionary = {}             # vida própria (conhecimento, atividade, mestre, crônica, versões) — NpcLife
var form_timer: float = -1.0
var anatomy: String = "humanoide"   # anatomia do corpo (Etapa 7): decide colisão, golpes naturais e onde equipa
var natural: Array = []              # golpes naturais da anatomia (mordida, garra, cauda, investida); vazio = golpe comum
var flying: bool = false             # em voo (quem tem a propriedade de voo liga e desliga)
var history: Array = []

var intent: ControlIntent = ControlIntent.new()
var controller: String = "nenhum"   # jogador | ia | nenhum
var ai_state: Dictionary = {}
var memory: Dictionary = {}         # memória local (IA, poderes)


func is_active() -> bool:
	return state == "ativo"


func power() -> PowerInstance:
	if powers.is_empty():
		return null
	return powers[clampi(active_power, 0, powers.size() - 1)]


func center() -> Vector3:
	return position + Vector3.UP * height * 0.55


func right() -> Vector3:
	return facing.cross(Vector3.UP).normalized()


## Sockets calculados na simulação (determinísticos); a apresentação alinha o corpo a eles.
func socket(name: String) -> Vector3:
	var f := Vector3(facing.x, 0.0, facing.z).normalized()
	if f.length_squared() < 0.001:
		f = Vector3.FORWARD
	var r := f.cross(Vector3.UP).normalized()
	var s := height / 1.8
	match name:
		"mao_d": return position + Vector3.UP * 1.28 * s + r * 0.30 * s + f * 0.55 * s
		"mao_e": return position + Vector3.UP * 1.28 * s - r * 0.30 * s + f * 0.55 * s
		"peito": return position + Vector3.UP * 1.30 * s
		"cabeca": return position + Vector3.UP * 1.68 * s
		"pes": return position + Vector3.UP * 0.05
		"frente": return position + Vector3.UP * 1.1 * s + f * 1.2 * s
		"boca": return position + Vector3.UP * height * 0.78 + f * (radius + 0.25 * s)
		"cauda": return position + Vector3.UP * height * 0.45 - f * (radius + 0.6 * s)
		"dorso": return position + Vector3.UP * height
	return center()


## Segmento da cápsula de colisão (para varreduras analíticas).
## Corpo grande (colosso, titã): os testes de alcance medem até o EIXO do corpo na altura de quem
## pergunta, não até o centro lá no alto (revisão da Etapa 7: soco no pé de um titã de 40 m não pegava).
## Para gente e bichos comuns (até 5 m) nada muda: vale o centro de sempre.
const BIG_HEIGHT := 5.0


func is_big() -> bool:
	return height > BIG_HEIGHT


func center_for(p: Vector3) -> Vector3:
	if height <= BIG_HEIGHT:
		return center()
	return position + Vector3.UP * clampf(p.y - position.y, 0.0, height)


func capsule() -> Array:
	return [position + Vector3.UP * radius, position + Vector3.UP * maxf(radius, height - radius), radius]
