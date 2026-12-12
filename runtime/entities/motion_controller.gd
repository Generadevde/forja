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
	# --- voo (Anexo VI §203–204): quem tem a propriedade de voo liga e desliga
	var fly_key := str(w.rules.get("propriedade_voo", "voo"))
	var can_fly: bool = (p.has(fly_key) and p.num(fly_key) > 0.5) or e.memory.get("modo_criador", false) == true   # modo criador: voo livre (FM-01)
	if it.fly_toggle and e.is_active() and can_fly:
		e.flying = not e.flying
		w.bus.fx.emit("salto" if e.flying else "salto_ar", e.position, 1.2, Color(1, 1, 1), {"dono": e.uid})
	if e.flying and (not can_fly or not e.is_active() or suspended):
		e.flying = false
	if e.flying:
		_fly(e, dt, w, control)
		return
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
	var vy_before := vy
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
	# --- água (FM-05): nadar ou afundar, pelas leis do universo
	_swim(e, dt, w, it, speed, vy_before)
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
	elif e.velocity.length() * dt > 1.5:
		# Rápido demais para o corpo físico (queda de grande altura, arremesso forte): varre o
		# caminho contra o chão em vez de atravessá-lo.
		integrate_swept(e, dt, w, 0.0)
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


## Voo: sem gravidade, segue o olhar para frente, saltar sobe, esquivar desce, correr = turbo.
## Velocidade pela propriedade `velocidade_voo` (m/s; sem teto: supersônico, hipersônico,
## "cósmico" por poderes) e `voo_turbo` (multiplicador).
func _fly(e: EntityState, dt: float, w: SimWorld, control: float) -> void:
	var p := e.props
	var it := e.intent
	var base := p.num("velocidade_voo", 24.0) if p.has("velocidade_voo") else 24.0
	var turbo := p.num("voo_turbo", 8.0) if p.has("voo_turbo") else 8.0
	var speed := base * (turbo if it.sprint else 1.0)
	var look := it.look_dir if it.look_dir.length_squared() > 0.01 else it.aim_dir
	look = look.normalized() if look.length_squared() > 0.01 else e.facing
	var yaw := it.move_basis_yaw
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var mv := it.move.limit_length(1.0)
	var wish := look * mv.y + right * mv.x
	wish += Vector3.UP * ((1.0 if it.jump_held else 0.0) - (1.0 if it.descend_held else 0.0))
	if wish.length_squared() > 1.0:
		wish = wish.normalized()
	var target := wish * speed * control
	var accel := maxf(speed * 2.5, 30.0)
	e.velocity = e.velocity.move_toward(target, accel * dt)
	integrate_swept(e, dt, w, 0.08)
	var hv := Vector3(e.velocity.x, 0.0, e.velocity.z)
	var face := hv if hv.length() > 0.5 else Vector3(look.x, 0.0, look.z)
	if face.length_squared() > 0.0001:
		e.facing = face.normalized()
	e.memory["saltos"] = int(p.num("saltos_extras", 0.0))


## Integração livre com varredura contra o chão (sem "tunelar" em velocidades altas):
## só amostra o chão quando ele pode ser alcançado neste passo — um terreno não sobe mais
## de ~3 m por metro andado, então com folga maior que isso não há contato possível.
static func integrate_swept(e: EntityState, dt: float, w: SimWorld, clearance: float) -> void:
	var p0 := e.position
	var step := e.velocity * dt
	var p1 := p0 + step
	var gy0 := w.ground_at(p0.x, p0.z)
	var horiz := Vector2(step.x, step.z).length()
	var landed := false
	if p0.y - gy0 > horiz * 3.0 + maxf(-step.y, 0.0) + 1.0:
		e.position = p1
	else:
		# Amostra o caminho e segue o relevo: onde o caminho entra no chão, ele é levantado até
		# a superfície (desliza por cima do morro em vez de atravessá-lo ou parar).
		var n := clampi(int(ceil(step.length() / 4.0)), 1, 128)
		var lift := 0.0
		for k in range(1, n + 1):
			var q := p0.lerp(p1, float(k) / n)
			q.y += lift
			var gy := w.ground_at(q.x, q.z)
			if q.y < gy + clearance:
				lift += gy + clearance - q.y
				q.y = gy + clearance
				landed = true
			e.position = q
		if landed:
			e.velocity.y = maxf(e.velocity.y, 0.0)
	var gy1 := w.ground_at(e.position.x, e.position.z)
	if e.position.y < gy1 + clearance:
		e.position.y = gy1 + clearance
		e.velocity.y = maxf(e.velocity.y, 0.0)
		landed = true
	e.on_ground = landed or e.position.y - gy1 < clearance + 0.05
	if e.velocity.length() < 40.0 and e.position.y - gy1 < 6.0:
		w.resolve_static_overlap(e)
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


## Na água até o peito: nada (cabeça fora, mais lento; saltar sobe, esquivar mergulha) ou afunda
## devagar — pelas leis do universo `agua.nado` (0 ninguém, 1 quem tem a propriedade "nado",
## 2 todos) e `agua.afunda_massa` (quem tem massa acima disso afunda; 0 = ninguém).
func _swim(e: EntityState, dt: float, w: SimWorld, it: ControlIntent, speed: float, vy_before: float) -> void:
	var wy := w.water_at(e.position.x, e.position.z)
	if wy < -1.0e30 or e.flying or wy - e.position.y < e.height * 0.55:
		if e.memory.has("nadando"):
			e.memory.erase("nadando")
			e.memory.erase("afundando")
		return
	e.memory["nadando"] = true
	var ag: Dictionary = w.rules.get("agua", {}) if w.rules.get("agua") is Dictionary else {}
	var nado := int(round(float(ag.get("nado", 2.0))))
	var can := nado >= 2 or (nado == 1 and e.props.has("nado") and e.props.num("nado") > 0.5)
	var lim := float(ag.get("afunda_massa", 0.0))
	var sinks := not can or (lim > 0.0 and e.props.has("massa") and e.props.num("massa") > lim)
	var hv := Vector3(e.velocity.x, 0.0, e.velocity.z).limit_length(speed * (0.3 if sinks else 0.55))
	var vy := vy_before                 # na água a gravidade não puxa: o empuxo e o nado decidem
	if sinks:
		e.memory["afundando"] = true
		vy = move_toward(vy, -2.2, 8.0 * dt)
	else:
		e.memory.erase("afundando")
		var want := clampf((wy - e.height * 0.72 - e.position.y) * 2.5, -2.5, 2.5)
		if it.jump_held:
			want = 3.2
		elif it.descend_held:
			want = -2.5
		vy = move_toward(vy, want, 14.0 * dt)
	e.velocity = Vector3(hv.x, vy, hv.z)
