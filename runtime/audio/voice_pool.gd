class_name VoicePool
extends RefCounted
## Prioridade e virtualização das vozes (Anexo VIII §333): muitos sons existem no mundo, poucos
## tocam ao mesmo tempo. Um som baixo demais no ouvido não toca (continua existindo para os NPCs);
## sem vaga, o novo só entra no lugar do menos importante (prioridade, depois nível no ouvido).

const MIN_DB := 6.0              # abaixo disso no ouvido (dB SPL), não vale uma voz


static func audible(level_db: float, min_db: float = MIN_DB) -> bool:
	return level_db >= min_db


## Vaga para um som novo: índice da voz livre (acabou ou nunca tocou), da voz a roubar, ou −1.
## `voices`: [{prio, nivel, ate}] (ate = instante em que termina).
static func pick_slot(voices: Array, prio: int, level_db: float, now: float) -> int:
	var worst := -1
	var worst_score := INF
	for i in voices.size():
		var v: Dictionary = voices[i]
		if v.is_empty() or now >= float(v.get("ate", 0.0)):
			return i
		var sc := float(v.get("prio", 0)) * 1000.0 + float(v.get("nivel", 0.0))
		if sc < worst_score:
			worst_score = sc
			worst = i
	if worst >= 0 and float(prio) * 1000.0 + level_db > worst_score:
		return worst
	return -1


## Volume do tocador (dB de mixagem) para um nível no ouvido (dB SPL): 92 dB SPL = 0 dB; acima disso
## comprime (nada estoura), abaixo segue linear.
static func mix_db(level_db: float) -> float:
	var v := level_db - 92.0
	if v > 0.0:
		v = v * 0.25
	return clampf(v, -60.0, 6.0)


## Onde está o som para quem ouve: "à frente", "à direita"... e perto/longe.
static func direction_text(listener: Vector3, forward: Vector3, src: Vector3) -> String:
	var to := Vector3(src.x - listener.x, 0.0, src.z - listener.z)
	var d := to.length()
	if d < 2.0:
		return "aqui"
	var f := Vector3(forward.x, 0.0, forward.z).normalized()
	var r := f.cross(Vector3.UP)
	var a := atan2(to.normalized().dot(r), to.normalized().dot(f))
	var side := "à frente"
	if absf(a) > PI * 0.75:
		side = "atrás"
	elif a > PI * 0.25:
		side = "à direita"
	elif a < -PI * 0.25:
		side = "à esquerda"
	return "%s, %s" % [side, "perto" if d < 15.0 else ("longe" if d > 90.0 else "%.0f m" % d)]
