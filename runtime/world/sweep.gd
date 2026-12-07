class_name Sweep
extends RefCounted
## Testes analíticos de varredura (CCD) para projéteis rápidos.
## Todas as funções retornam t em [0,1] ao longo de p0→p1, ou -1 sem contato.


## Esfera de raio r varrendo p0→p1 contra o plano y = ground.
static func vs_ground(p0: Vector3, p1: Vector3, r: float, ground: float) -> float:
	var a := p0.y - r - ground
	var b := p1.y - r - ground
	if a < 0.0:
		return 0.0
	if b >= 0.0:
		return -1.0
	return a / (a - b)


## Segmento contra AABB expandida pelo raio (método das lajes).
static func vs_aabb(p0: Vector3, p1: Vector3, r: float, box: AABB) -> float:
	var b := box.grow(r)
	var d := p1 - p0
	var tmin := 0.0
	var tmax := 1.0
	for i in 3:
		if absf(d[i]) < 1e-9:
			if p0[i] < b.position[i] or p0[i] > b.end[i]:
				return -1.0
		else:
			var inv := 1.0 / d[i]
			var t1 := (b.position[i] - p0[i]) * inv
			var t2 := (b.end[i] - p0[i]) * inv
			if t1 > t2:
				var tmp := t1
				t1 = t2
				t2 = tmp
			tmin = maxf(tmin, t1)
			tmax = minf(tmax, t2)
			if tmin > tmax:
				return -1.0
	return tmin


## Caixa orientada: centro, eixos (base ortonormal), meias-extensões.
static func vs_obb(p0: Vector3, p1: Vector3, r: float, center: Vector3, basis: Basis, half: Vector3) -> float:
	var inv := basis.inverse()
	var l0 := inv * (p0 - center)
	var l1 := inv * (p1 - center)
	return vs_aabb(l0, l1, r, AABB(-half, half * 2.0))


## Cilindro vertical (centro na base).
static func vs_cylinder(p0: Vector3, p1: Vector3, r: float, base_center: Vector3, radius: float, height: float) -> float:
	var R := radius + r
	var a2 := Vector2(p0.x - base_center.x, p0.z - base_center.z)
	var d2 := Vector2(p1.x - p0.x, p1.z - p0.z)
	var t := -1.0
	if a2.length() <= R:
		t = 0.0
	else:
		var A := d2.dot(d2)
		if A < 1e-12:
			return -1.0
		var B := 2.0 * a2.dot(d2)
		var C := a2.dot(a2) - R * R
		var disc := B * B - 4.0 * A * C
		if disc < 0.0:
			return -1.0
		t = (-B - sqrt(disc)) / (2.0 * A)
		if t < 0.0 or t > 1.0:
			return -1.0
	var y := lerpf(p0.y, p1.y, t)
	if y < base_center.y - r or y > base_center.y + height + r:
		return -1.0
	return t


## Esfera varrendo contra cápsula (seg c0→c1, raio cr). Aproximação: ponto mais próximo
## entre os dois segmentos; garante que nada atravessa mesmo em velocidade muito alta.
static func vs_capsule(p0: Vector3, p1: Vector3, r: float, c0: Vector3, c1: Vector3, cr: float) -> float:
	var res := closest_segments(p0, p1, c0, c1)
	if res.dist > r + cr:
		return -1.0
	# Recuo: volta ao longo do segmento até a superfície de contato.
	var seg_len := p0.distance_to(p1)
	if seg_len < 1e-6:
		return 0.0
	var pen: float = (r + cr) - float(res.dist)
	return clampf(float(res.s) - pen / seg_len, 0.0, 1.0)


## Pontos mais próximos entre segmentos (Ericson, Real-Time Collision Detection 5.1.9).
static func closest_segments(p1: Vector3, q1: Vector3, p2: Vector3, q2: Vector3) -> Dictionary:
	var d1 := q1 - p1
	var d2 := q2 - p2
	var r := p1 - p2
	var a := d1.dot(d1)
	var e := d2.dot(d2)
	var f := d2.dot(r)
	var s := 0.0
	var t := 0.0
	if a <= 1e-12 and e <= 1e-12:
		return {"s": 0.0, "t": 0.0, "dist": p1.distance_to(p2)}
	if a <= 1e-12:
		t = clampf(f / e, 0.0, 1.0)
	else:
		var c := d1.dot(r)
		if e <= 1e-12:
			s = clampf(-c / a, 0.0, 1.0)
		else:
			var b := d1.dot(d2)
			var denom := a * e - b * b
			s = clampf((b * f - c * e) / denom, 0.0, 1.0) if denom != 0.0 else 0.0
			t = (b * s + f) / e
			if t < 0.0:
				t = 0.0
				s = clampf(-c / a, 0.0, 1.0)
			elif t > 1.0:
				t = 1.0
				s = clampf((b - c) / a, 0.0, 1.0)
	var c1 := p1 + d1 * s
	var c2 := p2 + d2 * t
	return {"s": s, "t": t, "dist": c1.distance_to(c2)}
