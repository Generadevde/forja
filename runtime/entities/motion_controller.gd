class_name MotionController
extends RefCounted
## Movimento autoritativo: aceleração, inércia, corrida, salto variável, saltos extras, dash.
## Capacidades e números são propriedades da entidade (permissões), não constantes.
## Com corpo físico usa move_and_slide; sem corpo (testes/headless) integra num plano.


func step(e: EntityState, dt: float, w: SimWorld) -> void:
	var p := e.props
	var g := float(w.rules.get("gravidade", 22.0))
	var it := e.intent
	var control := 1.0 - clampf(e.stagger * 1.6, 0.0, 0.85)
	if not e.is_active() or w.status.blocks(e, "mover"):
		control = 0.0
	var suspended := bool(e.memory.get("suspenso", false))
	if suspended:
		control = 0.0
	if e.props.has("gravidade_mult"):
		g *= maxf(0.0, p.num("gravidade_mult", 1.0))
	# --- direção desejada (relativa à câmera/olhar)
	var yaw := it.move_basis_yaw
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var mv := it.move.limit_length(1.0)
	var wish := (right * mv.x + fwd * mv.y)
	var speed := p.num("velocidade", 6.0) * (p.num("corrida_mult", 1.6) if it.sprint else 1.0)
	if e.strike_timer > 0.0:
		speed *= 0.45
	var pw := e.power()
	if pw != null and not pw.channel.is_empty():
		speed *= float(pw.def.get("lentidao_canalizando", 0.7))
	var hv := Vector3(e.velocity.x, 0.0, e.velocity.z)
	# --- dash (janela física de recuperação, não cooldown de RPG)
	if e.dash_timer > 0.0:
		e.dash_timer -= dt
	if it.dash_pressed and e.is_active() and e.dash_timer <= -0.25:
		var dd := wish if wish.length_squared() > 0.01 else Vector3(e.facing.x, 0, e.facing.z)
		e.dash_dir = dd.normalized()
		e.dash_timer = 0.18
		w.bus.fx.emit("dash", e.center(), 1.0, Color(1, 1, 1), {"dono": e.uid})
	if not e.charge.is_empty():
		hv = (e.charge.dir as Vector3) * float(e.charge.vel)
	elif suspended or (not e.thrown.is_empty() and not e.on_ground):
		hv = Vector3(e.velocity.x, 0.0, e.velocity.z)
	elif e.dash_timer > 0.0:
		hv = e.dash_dir * p.num("dash_velocidade", 19.0)
	else:
		var accel := p.num("aceleracao", 55.0) if e.on_ground else p.num("aceleracao_ar", 14.0)
		var target := wish * speed * control
		if wish.length_squared() < 0.01 and e.on_ground:
			accel = p.num("frenagem", 40.0)
		# Impulsos de knockback se dissipam pela frenagem, sem cortar instantaneamente.
		if hv.length() > speed * 1.3 and e.stagger > 0.0:
			accel *= 0.35
		hv = hv.move_toward(target, accel * dt)
	# --- salto
	var vy := e.velocity.y
	if e.on_ground:
		e.memory["saltos"] = int(p.num("saltos_extras", 0.0))
	if it.jump_pressed and e.is_active() and control > 0.3:
		if e.on_ground:
			vy = p.num("salto", 7.5)
			e.on_ground = false
			w.bus.fx.emit("salto", e.position, 1.0, Color(1, 1, 1), {"dono": e.uid})
		elif int(e.memory.get("saltos", 0)) > 0:
			e.memory["saltos"] = int(e.memory.get("saltos", 0)) - 1
			vy = p.num("salto", 7.5) * 0.9
			w.bus.fx.emit("salto_ar", e.position, 1.0, Color(1, 1, 1), {"dono": e.uid})
	var gmul := 1.0
	if vy > 0.0 and not it.jump_held:
		gmul = 2.3   # salto variável: soltar cedo = salto curto
	if vy < 0.0:
		gmul = 1.35  # queda um pouco mais pesada (sensação de peso)
	if suspended:
		vy = e.velocity.y
	elif not e.on_ground:
		vy -= g * gmul * dt
	e.velocity = Vector3(hv.x, vy, hv.z)
	# --- orientação
	var face_aim := (e.strike_timer > 0.0) or (pw != null and not pw.channel.is_empty()) or it.channel_held
	var target_face := e.facing
	if not e.charge.is_empty():
		target_face = e.charge.dir
	elif face_aim:
		target_face = Vector3(it.aim_dir.x, 0, it.aim_dir.z)
	elif hv.length() > 0.5:
		target_face = Vector3(hv.x, 0, hv.z)
	if target_face.length_squared() > 0.0001 and e.is_active():
		target_face = target_face.normalized()
		var cur := Vector3(e.facing.x, 0, e.facing.z).normalized()
		var ang := cur.signed_angle_to(target_face, Vector3.UP)
		var turn := clampf(ang, -14.0 * dt, 14.0 * dt) if not face_aim else ang
		e.facing = cur.rotated(Vector3.UP, turn)
	# --- integração
	# Em fase (intangível): atravessa cenário e corpos, mas não o chão (§ poderes incomuns).
	var phase_key := str(w.rules.get("propriedade_fase", "fase"))
	var phasing := e.props.has(phase_key) and e.props.num(phase_key) > 0.5
	if phasing:
		e.position += e.velocity * dt
		var gyp := w.ground_at(e.position.x, e.position.z)
		e.on_ground = e.position.y <= gyp + 0.02
		if e.position.y <= gyp:
			e.position.y = gyp
			e.velocity.y = maxf(e.velocity.y, 0.0)
		if e.body != null and is_instance_valid(e.body):
			(e.body as Node3D).global_position = e.position
	elif e.body != null and is_instance_valid(e.body) and e.body is CharacterBody3D:
		var b := e.body as CharacterBody3D
		b.velocity = e.velocity
		b.move_and_slide()
		e.position = b.global_position
		e.velocity = b.velocity
		e.on_ground = b.is_on_floor()
		if e.position.y < w.ground_at(e.position.x, e.position.z) - 30.0:
			_respawn_fall(e, w)
	else:
		e.position += e.velocity * dt
		var gy := w.ground_at(e.position.x, e.position.z)
		if e.position.y <= gy:
			e.position.y = gy
			if e.velocity.y < 0.0:
				e.velocity.y = 0.0
			e.on_ground = true
		else:
			e.on_ground = false
		w.resolve_static_overlap(e)
	var flat := Vector2(e.position.x, e.position.z)
	if flat.length() > w.arena_radius:
		flat = flat.normalized() * w.arena_radius
		e.position.x = flat.x
		e.position.z = flat.y
		if e.body != null and is_instance_valid(e.body):
			(e.body as Node3D).global_position = e.position


func _respawn_fall(e: EntityState, _w: SimWorld) -> void:
	if _w.terrain != null:
		# No mundo aberto, volta para cima do chão onde caiu (não para o centro de uma arena).
		e.position = Vector3(e.position.x, _w.ground_at(e.position.x, e.position.z) + 2.0, e.position.z)
		e.velocity = Vector3.ZERO
		if e.body != null and is_instance_valid(e.body):
			(e.body as Node3D).global_position = e.position
		return
	e.position = Vector3(0, 2, 0)
	e.velocity = Vector3.ZERO
	if e.body != null:
		(e.body as Node3D).global_position = e.position
