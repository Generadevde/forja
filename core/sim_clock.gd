class_name SimClock
extends RefCounted
## O ÚNICO relógio de simulação. UI e câmera usam tempo real; a lógica usa este.
## Escala efetiva = escala_global × (hitstop ? 0 : 1) × câmera-lenta do menu radial.

var time := 0.0
var tick := 0
var scale := 1.0            # escala global (diretor/laboratório)
var menu_slow := 1.0        # desaceleração opcional do menu radial
var paused := false
var hitstop_left := 0.0     # em tempo real


func step(real_dt: float) -> float:
	if paused:
		return 0.0
	if hitstop_left > 0.0:
		hitstop_left = maxf(0.0, hitstop_left - real_dt)
		return 0.0
	var dt := real_dt * scale * menu_slow
	time += dt
	tick += 1
	return dt


func hitstop(seconds: float) -> void:
	hitstop_left = maxf(hitstop_left, seconds)


func to_dict() -> Dictionary:
	return {"time": time, "tick": tick, "scale": scale}


func from_dict(d: Dictionary) -> void:
	time = float(d.get("time", 0.0))
	tick = int(d.get("tick", 0))
	scale = float(d.get("scale", 1.0))
