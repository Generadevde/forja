class_name EnergyMass
extends RefCounted
## Uma manifestação física de energia no mundo (esfera na mão, lança em voo, muralha ancorada).
## A forma vem dos dados do poder; o motor só conhece atributos genéricos da forma.

var uid: int = 0
var owner: EntityState = null
var power: PowerInstance = null
var amount: float = 0.0
var shape: String = "esfera"
var state: String = "na_mao"          # na_mao | projetil | ancorada | orbitando | dissipando
var position: Vector3 = Vector3.ZERO
var velocity: Vector3 = Vector3.ZERO
var orient: Vector3 = Vector3.FORWARD  # frente da forma (lanças, muralhas)
var life: float = 8.0
var age: float = 0.0
var handler_verb: String = ""          # verbo cujo evento "acertar" trata contatos
var hit_set: Dictionary = {}           # deduplicação: uid -> true
var steer_target: Variant = null       # Vector3 ou null
var steer_rate: float = 0.0
var color: Color = Color(1, 0.1, 0.2)
var removed: bool = false
## Comportamento do projétil (§228), vindo da forma ou de op.comportamento_projetil:
## {"ricochetes": n, "perda": 0.2, "gravidade": 1.0, "retornar_apos": s, "restituicao": 0.8,
##  "perseguir": uid, "taxa": 4.0} — "voltando" é estado interno.
var behavior: Dictionary = {}
## Órbita (op.orbitar): {"centro": uid, "raio", "vel" (m/s na borda), "angulo", "altura"}.
var orbit: Dictionary = {}
## Traços trocados no caminho (op.alterar_massa): elemento, natureza.
var override: Dictionary = {}
## Massa de replay (Cinema, §165): sem poder por trás; a forma vem do que foi gravado
## (visual, raio_base, raio_mult, energia_referencia). Vazio em massas de verdade.
var replay_attrs: Dictionary = {}


func shape_attr(attr: String, default: Variant = 0.0) -> Variant:
	if not replay_attrs.is_empty():
		return replay_attrs.get(attr, default)
	if power == null:
		return default
	var formas: Dictionary = power.def.get("formas", {})
	var f: Dictionary = formas.get(shape, {})
	return f.get(attr, default)


## Raio de colisão cresce com a raiz cúbica da energia (volume ~ energia).
func radius() -> float:
	var base := float(shape_attr("raio_base", 0.22))
	var k := float(shape_attr("raio_mult", 1.0))
	var ref := 20.0
	if power != null:
		ref = float(power.def.get("energia_referencia", 20.0))
	elif not replay_attrs.is_empty():
		ref = float(replay_attrs.get("energia_referencia", 20.0))
	return clampf(base * k * pow(maxf(amount, 0.0) / ref, 1.0 / 3.0), 0.06, 6.0)


func blocks() -> bool:
	return bool(shape_attr("bloqueia", false)) and state == "ancorada"
