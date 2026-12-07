class_name CameraRig
extends Node3D
## Câmera em terceira pessoa por cima do ombro: colisão (SpringArm3D), suavização,
## FOV que abre com a velocidade, travamento de alvo opcional, tremor breve e
## proporcional (nunca permanente) e modo espectador livre.

var target: EntityState = null
var lock_target: EntityState = null
var yaw := 0.0
var pitch := -0.18
var distance := 4.3
var shoulder := 0.55
var sensitivity := 0.0025
var invert_y := false
var shake_mult := 1.0
var free_mode := false
var _trauma := 0.0
var _t := 0.0
var arm: SpringArm3D
var cam: Camera3D
var _free_vel := Vector3.ZERO


func _ready() -> void:
	arm = SpringArm3D.new()
	arm.spring_length = distance
	arm.margin = 0.25
	arm.collision_mask = 1
	var shape := SphereShape3D.new()
	shape.radius = 0.25
	arm.shape = shape
	add_child(arm)
	cam = Camera3D.new()
	cam.fov = 70.0
	cam.near = 0.08
	cam.far = 400.0
	arm.add_child(cam)
	cam.current = true


func look(rel: Vector2) -> void:
	yaw -= rel.x * sensitivity
	pitch -= rel.y * sensitivity * (-1.0 if invert_y else 1.0)
	pitch = clampf(pitch, -1.25, 0.9)


func add_shake(amount: float) -> void:
	_trauma = clampf(_trauma + amount * shake_mult, 0.0, 1.0)


func _process(delta: float) -> void:
	_t += delta
	if free_mode:
		_free_fly(delta)
	elif target != null:
		var s := target.height / 1.8
		var focus := target.position + Vector3.UP * 1.55 * s
		if not target.is_active():
			focus = target.position + Vector3.UP * 0.6
		global_position = global_position.lerp(focus, clampf(delta * 14.0, 0.0, 1.0))
		arm.spring_length = lerpf(arm.spring_length, distance * clampf(s, 0.8, 3.0), clampf(delta * 4.0, 0.0, 1.0))
		if lock_target != null:
			if not lock_target.is_active():
				lock_target = null
			else:
				var to := lock_target.center() - global_position
				var want_yaw := atan2(-to.x, -to.z)
				yaw = lerp_angle(yaw, want_yaw, clampf(delta * 6.0, 0.0, 1.0))
				var flat := Vector2(to.x, to.z).length()
				pitch = lerpf(pitch, clampf(-atan2(-to.y, flat) * 0.6 - 0.12, -0.8, 0.5), clampf(delta * 4.0, 0.0, 1.0))
		var hv := Vector2(target.velocity.x, target.velocity.z).length()
		cam.fov = lerpf(cam.fov, 70.0 + clampf(hv - 6.0, 0.0, 20.0) * 0.6, clampf(delta * 3.0, 0.0, 1.0))
	rotation = Vector3(pitch, yaw, 0)
	arm.position = Vector3(shoulder, 0, 0)
	# Tremor breve que decai (redutível nas configurações).
	_trauma = maxf(0.0, _trauma - delta * 2.2)
	var sh := _trauma * _trauma
	cam.h_offset = sin(_t * 47.0) * 0.12 * sh
	cam.v_offset = cos(_t * 39.0) * 0.12 * sh


func _free_fly(delta: float) -> void:
	var dir := Vector3.ZERO
	if Input.is_action_pressed("mover_frente"):
		dir.z -= 1
	if Input.is_action_pressed("mover_tras"):
		dir.z += 1
	if Input.is_action_pressed("mover_esquerda"):
		dir.x -= 1
	if Input.is_action_pressed("mover_direita"):
		dir.x += 1
	if Input.is_action_pressed("saltar"):
		dir.y += 1
	if Input.is_action_pressed("esquivar"):
		dir.y -= 1
	var speed := 22.0 if Input.is_action_pressed("correr") else 9.0
	var b := Basis.from_euler(Vector3(pitch, yaw, 0))
	_free_vel = _free_vel.lerp(b * dir.normalized() * speed, clampf(delta * 6.0, 0.0, 1.0))
	global_position += _free_vel * delta
	arm.spring_length = 0.01


func forward_flat() -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))


## Raio do centro da tela.
func center_ray() -> Array:
	var vp := get_viewport()
	var c := vp.get_visible_rect().size * 0.5
	return [cam.project_ray_origin(c), cam.project_ray_normal(c)]
