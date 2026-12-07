class_name EventBus
extends RefCounted
## Barramento de eventos de UMA simulação (não é global): cada mundo tem o seu.
## Também mantém o registro estruturado que alimentará História/Cânone (cap. 18).

signal damaged(target: EntityState, amount: float, source: EntityState, cause: String)
## Depois de resolver um dano: tipo e se o alvo continua de pé (evolução adaptativa, sobreviver).
signal hit_resolved(target: EntityState, amount: float, source: EntityState, tipo: String, cause: String, survived: bool)
signal defeated(target: EntityState, source: EntityState)
signal revived(target: EntityState)
signal struck(attacker: EntityState, target: EntityState, force: float)
signal mass_hit(mass: EnergyMass, target: EntityState, point: Vector3)
signal fx(kind: String, pos: Vector3, scale: float, color: Color, extra: Dictionary)
signal logged(entry: Dictionary)
## Acontecimentos → apresentação: anuncio, fala, clima, fenomeno, camera, musica, tremor, etapa,
## objetivo, reacao, lei, evento_inicio, evento_fim. A simulação nunca depende de quem escuta.
signal narrative(kind: String, data: Dictionary)

const LOG_MAX := 400
var log: Array[Dictionary] = []
var _clock: SimClock


func _init(clock: SimClock = null) -> void:
	_clock = clock


## Registro estruturado: quem, o quê, em quem, quanto, causa. Nunca inventa.
func record(kind: String, who: String, text: String, data: Dictionary = {}) -> void:
	var entry := {"t": _clock.time if _clock else 0.0, "tipo": kind, "quem": who, "texto": text}
	entry.merge(data)
	log.append(entry)
	if log.size() > LOG_MAX:
		log.pop_front()
	logged.emit(entry)
