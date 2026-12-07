class_name PowerContext
extends RefCounted
## Contexto de uma execução: conjurador, alvo, origem, direção, intensidade, tempo, causa.

var world: SimWorld
var power: PowerInstance
var caster: EntityState
var verb_id: String = ""
var step_params: Dictionary = {}
var dt: float = 0.0
var hold_time: float = 0.0
var intensity: float = 1.0
var event_mass: EnergyMass = null
var event_target: EntityState = null
var event_point: Vector3 = Vector3.ZERO
var event_amount: float = 0.0
var event_source: EntityState = null
var regs: Array = []
var trace: Variant = null   # Array quando o trace está ligado
var depth: int = 0


func param(name: String, default: Variant) -> Variant:
	return power.param(verb_id, step_params, name, default)
