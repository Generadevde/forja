class_name CreatureBuilder
extends RefCounted
## Corpos não humanoides (Etapa 7, CO-01): quadrúpede, alado, serpente, multípede e amorfo.
## Mesma técnica do humanoide: peças low-poly penduradas em articulações com nome; o BodyBaker
## junta tudo numa malha só. Tudo é montado com altura 1 e o ActorVisual escala para a altura real.
## O colosso é um bípede: usa o corpo humanoide com proporções pesadas (ActorVisual.build).

const FORMS := ["quadrupede", "alado", "serpente", "multipede", "amorfo"]


static func build(av: ActorVisual, form: String, corpo: Dictionary, cores: Dictionary) -> void:
	var skin := Style.mat(Color.html(str(cores.get("pele", "#6a6a70"))), 0.85)
	var dark := Style.mat(Color.html(str(cores.get("pele", "#6a6a70"))).darkened(0.35), 0.9)
	var detail := Style.mat(Color.html(str(cores.get("detalhe", "#d8d4c8"))), 0.6)
	var eye := av._glow(Color.html(str(cores.get("olhos", cores.get("emissao", "#e8c84a")))), 1.6)
	var w := float(corpo.get("largura", 1.0))
	match form:
		"quadrupede": _quadruped(av, corpo, w, skin, dark, detail, eye)
		"alado": _winged(av, corpo, w, skin, dark, detail, eye)
		"serpente": _serpent(av, corpo, w, skin, dark, detail, eye)
		"multipede": _multiped(av, corpo, w, skin, dark, detail, eye)
		_: _amorph(av, corpo, w, skin, dark, detail, eye)


static func _head(av: ActorVisual, parent: Node3D, pos: Vector3, size: float, skin: Material, detail: Material, eye: Material, snout: float, ears: bool) -> Node3D:
	var head := av._jn("cabeca", parent, pos)
	head.add_child(Style.mesh_node(Style.low_box(Vector3(size, size * 0.85, size * 1.05)), skin))
	head.add_child(Style.mesh_node(Style.low_box(Vector3(size * 0.6, size * 0.4, snout)), skin, Vector3(0, -size * 0.12, -size * 0.5 - snout * 0.5)))
	var jaw := av._jn("mandibula", head, Vector3(0, -size * 0.36, -size * 0.45))
	jaw.add_child(Style.mesh_node(Style.low_box(Vector3(size * 0.52, size * 0.14, snout)), detail, Vector3(0, 0, -snout * 0.5)))
	for sx in [-1.0, 1.0]:
		head.add_child(Style.mesh_node(Style.low_sphere(size * 0.09, 5, 3), eye, Vector3(sx * size * 0.3, size * 0.12, -size * 0.5)))
		if ears:
			head.add_child(Style.mesh_node(Style.low_prism(Vector3(size * 0.22, size * 0.36, size * 0.1)), skin, Vector3(sx * size * 0.32, size * 0.55, size * 0.2)))
	return head


static func _quadruped(av: ActorVisual, corpo: Dictionary, w: float, skin: Material, dark: Material, detail: Material, eye: Material) -> void:
	var len := 1.25
	var body := av._jn("peito", av._body_root, Vector3(0, 0.62, 0))
	body.add_child(Style.mesh_node(Style.low_box(Vector3(0.42 * w, 0.4, len * 0.55)), skin, Vector3(0, 0.02, -len * 0.18)))
	body.add_child(Style.mesh_node(Style.low_box(Vector3(0.36 * w, 0.34, len * 0.5)), skin, Vector3(0, -0.02, len * 0.26)))
	body.add_child(Style.mesh_node(Style.low_box(Vector3(0.1 * w, 0.1, len * 0.9)), dark, Vector3(0, 0.22, 0.04)))
	var neck := av._jn("pescoco", body, Vector3(0, 0.14, -len * 0.44))
	neck.add_child(Style.mesh_node(Style.low_box(Vector3(0.24 * w, 0.26, 0.3)), skin, Vector3(0, 0.06, -0.1), Vector3(-0.5, 0, 0)))
	_head(av, neck, Vector3(0, 0.2, -0.3), 0.3, skin, detail, eye, 0.24, true)
	var legs := {"perna_fd": Vector3(0.17 * w, -0.14, -len * 0.36), "perna_fe": Vector3(-0.17 * w, -0.14, -len * 0.36),
		"perna_td": Vector3(0.16 * w, -0.14, len * 0.42), "perna_te": Vector3(-0.16 * w, -0.14, len * 0.42)}
	for k in legs:
		var hip := av._jn(k, body, legs[k])
		hip.add_child(Style.mesh_node(Style.low_cyl(0.075, 0.06, 0.26, 5), skin, Vector3(0, -0.12, 0)))
		var knee := av._jn(k + "_b", hip, Vector3(0, -0.25, 0))
		knee.add_child(Style.mesh_node(Style.low_cyl(0.05, 0.045, 0.22, 5), dark, Vector3(0, -0.1, 0)))
		knee.add_child(Style.mesh_node(Style.low_box(Vector3(0.11, 0.05, 0.14)), detail, Vector3(0, -0.2, -0.02)))
	var tail := av._jn("cauda", body, Vector3(0, 0.1, len * 0.5))
	tail.add_child(Style.mesh_node(Style.low_cyl(0.03, 0.06, 0.42, 5), dark, Vector3(0, -0.06, 0.18), Vector3(1.1, 0, 0)))


static func _winged(av: ActorVisual, corpo: Dictionary, w: float, skin: Material, dark: Material, detail: Material, eye: Material) -> void:
	var body := av._jn("peito", av._body_root, Vector3(0, 0.55, 0))
	body.add_child(Style.mesh_node(Style.low_cyl(0.2 * w, 0.14 * w, 0.5, 6), skin, Vector3(0, 0, 0.05), Vector3(0.9, 0, 0)))
	body.add_child(Style.mesh_node(Style.low_box(Vector3(0.2 * w, 0.16, 0.2)), detail, Vector3(0, -0.06, -0.14)))
	var neck := av._jn("pescoco", body, Vector3(0, 0.2, -0.2))
	neck.add_child(Style.mesh_node(Style.low_cyl(0.06, 0.08, 0.22, 5), skin, Vector3(0, 0.08, -0.03), Vector3(-0.3, 0, 0)))
	var head := av._jn("cabeca", neck, Vector3(0, 0.22, -0.08))
	head.add_child(Style.mesh_node(Style.low_sphere(0.12, 6, 4), skin))
	head.add_child(Style.mesh_node(Style.low_prism(Vector3(0.07, 0.07, 0.2)), detail, Vector3(0, -0.02, -0.18), Vector3(PI / 2, 0, 0)))
	var jaw := av._jn("mandibula", head, Vector3(0, -0.06, -0.1))
	jaw.add_child(Style.mesh_node(Style.low_box(Vector3(0.05, 0.02, 0.14)), detail, Vector3(0, 0, -0.07)))
	for sx in [-1.0, 1.0]:
		head.add_child(Style.mesh_node(Style.low_sphere(0.025, 5, 3), eye, Vector3(sx * 0.08, 0.03, -0.09)))
		var side := "d" if sx > 0.0 else "e"
		var wing := av._jn("asa_" + side, body, Vector3(sx * 0.16 * w, 0.14, 0.0))
		wing.add_child(Style.mesh_node(Style.low_box(Vector3(0.55, 0.03, 0.34)), skin, Vector3(sx * 0.28, 0, 0.04)))
		var tip := av._jn("asa_" + side + "_b", wing, Vector3(sx * 0.55, 0, 0))
		tip.add_child(Style.mesh_node(Style.low_prism(Vector3(0.6, 0.03, 0.3)), dark, Vector3(sx * 0.28, 0, 0.06), Vector3(0, 0, 0)))
		var leg := av._jn("perna_" + side, body, Vector3(sx * 0.09 * w, -0.2, 0.08))
		leg.add_child(Style.mesh_node(Style.low_cyl(0.035, 0.03, 0.32, 4), detail, Vector3(0, -0.16, 0)))
		leg.add_child(Style.mesh_node(Style.low_box(Vector3(0.1, 0.03, 0.16)), detail, Vector3(0, -0.33, -0.04)))
	var tail := av._jn("cauda", body, Vector3(0, -0.08, 0.3))
	tail.add_child(Style.mesh_node(Style.low_prism(Vector3(0.26, 0.03, 0.34)), dark, Vector3(0, 0, 0.16), Vector3(PI / 2, 0, 0)))


static func _serpent(av: ActorVisual, corpo: Dictionary, w: float, skin: Material, dark: Material, detail: Material, eye: Material) -> void:
	# Altura 1 = grossura do corpo erguido; o comprimento passa de 6 alturas.
	var n := int(corpo.get("segmentos", 9))
	var seg_len := 0.62
	var parent := av._jn("seg_0", av._body_root, Vector3(0, 0.3, 0.6))
	for i in n:
		var r := lerpf(0.3, 0.1, float(i) / float(n)) * w
		parent.add_child(Style.mesh_node(Style.low_cyl(r * 0.92, r, seg_len, 6), skin if i % 2 == 0 else dark, Vector3(0, 0, seg_len * 0.5), Vector3(PI / 2, 0, 0)))
		if i < n - 1:
			parent = av._jn("seg_%d" % (i + 1), parent, Vector3(0, 0, seg_len))
	# Pescoço erguido e cabeça, a partir do primeiro segmento.
	var first: Node3D = av.j["seg_0"]
	var neck := av._jn("pescoco", first, Vector3(0, 0.0, 0.0))
	neck.add_child(Style.mesh_node(Style.low_cyl(0.26 * w, 0.3 * w, 0.75, 6), skin, Vector3(0, 0.3, -0.22), Vector3(-0.6, 0, 0)))
	av._jn("peito", neck, Vector3(0, 0.3, -0.2))
	_head(av, neck, Vector3(0, 0.66, -0.5), 0.42 * w, skin, detail, eye, 0.3, false)


static func _multiped(av: ActorVisual, corpo: Dictionary, w: float, skin: Material, dark: Material, detail: Material, eye: Material) -> void:
	var body := av._jn("peito", av._body_root, Vector3(0, 0.55, 0))
	body.add_child(Style.mesh_node(Style.low_sphere(0.3 * w, 6, 4), skin, Vector3(0, 0, -0.2), Vector3.ZERO, Vector3(1, 0.7, 1.1)))
	body.add_child(Style.mesh_node(Style.low_sphere(0.42 * w, 7, 4), dark, Vector3(0, 0.1, 0.5), Vector3.ZERO, Vector3(1, 0.8, 1.2)))
	body.add_child(Style.mesh_node(Style.low_box(Vector3(0.12, 0.03, 0.3)), detail, Vector3(0, 0.42, 0.5)))
	var head := av._jn("cabeca", body, Vector3(0, -0.02, -0.5))
	for sx in [-1.0, 1.0]:
		var jaw := av._jn("mandibula" if sx > 0.0 else "mandibula_e", head, Vector3(sx * 0.07, -0.06, -0.02))
		jaw.add_child(Style.mesh_node(Style.low_prism(Vector3(0.05, 0.05, 0.2)), detail, Vector3(0, 0, -0.1), Vector3(PI / 2, 0, 0)))
		for k in 3:
			head.add_child(Style.mesh_node(Style.low_sphere(0.03 - k * 0.006, 5, 3), eye, Vector3(sx * (0.06 + k * 0.05), 0.08 + k * 0.03, 0.02 + k * 0.03)))
	var n := int(corpo.get("pernas", 8)) / 2
	for i in n:
		var z := lerpf(-0.42, 0.12, float(i) / maxf(1.0, float(n - 1)))
		for sx in [-1.0, 1.0]:
			var name := "pata_%d_%s" % [i, "d" if sx > 0.0 else "e"]
			var hip := av._jn(name, body, Vector3(sx * 0.22 * w, 0.0, z))
			hip.add_child(Style.mesh_node(Style.low_cyl(0.03, 0.04, 0.5, 4), dark, Vector3(sx * 0.2, 0.14, 0), Vector3(0, 0, -sx * 0.95)))
			var knee := av._jn(name + "_b", hip, Vector3(sx * 0.4, 0.28, 0))
			knee.add_child(Style.mesh_node(Style.low_cyl(0.015, 0.03, 0.85, 4), skin, Vector3(sx * 0.12, -0.41, 0), Vector3(0, 0, sx * 0.28)))


static func _amorph(av: ActorVisual, corpo: Dictionary, w: float, skin: Material, dark: Material, detail: Material, eye: Material) -> void:
	var mass := av._jn("peito", av._body_root, Vector3(0, 0.0, 0))
	mass.add_child(Style.mesh_node(Style.low_sphere(0.62 * w, 8, 5), skin, Vector3(0, 0.42, 0), Vector3.ZERO, Vector3(1, 0.72, 1)))
	var a := av._jn("bolha_a", mass, Vector3(0.3 * w, 0.3, 0.2))
	a.add_child(Style.mesh_node(Style.low_sphere(0.34 * w, 6, 4), dark))
	var b := av._jn("bolha_b", mass, Vector3(-0.34 * w, 0.26, -0.1))
	b.add_child(Style.mesh_node(Style.low_sphere(0.3 * w, 6, 4), dark))
	var c := av._jn("cabeca", mass, Vector3(0, 0.78, -0.12))
	c.add_child(Style.mesh_node(Style.low_sphere(0.26 * w, 6, 4), skin))
	c.add_child(Style.mesh_node(Style.low_sphere(0.06, 5, 3), eye, Vector3(0.1, 0.04, -0.22)))
	c.add_child(Style.mesh_node(Style.low_sphere(0.045, 5, 3), eye, Vector3(-0.08, 0.08, -0.22)))
	av._jn("mandibula", c, Vector3(0, -0.1, -0.2)).add_child(Style.mesh_node(Style.low_box(Vector3(0.2, 0.03, 0.06)), detail))


# ------------------------------------------------------------------ animação

## t: tempo; phase: ciclo do passo; spd: 0–1 da velocidade; strike: 0–1 do golpe em andamento
## (0 = parado); golpe: mordida | garra | cauda | investida; down: caído; flying: em voo.
static func animate(av: ActorVisual, form: String, delta: float, st: Dictionary) -> void:
	var t := float(st.get("t", 0.0))
	var ph := float(st.get("phase", 0.0))
	var spd := float(st.get("spd", 0.0))
	var strike := float(st.get("strike", 0.0))
	var golpe := str(st.get("golpe", ""))
	var down := bool(st.get("down", false))
	var flying := bool(st.get("flying", false))
	var k := clampf(delta * 12.0, 0.0, 1.0)
	var hit := sin(strike * PI) if strike > 0.0 else 0.0
	var root := av._body_root
	root.rotation.z = lerpf(root.rotation.z, 1.45 if down and form != "amorfo" else 0.0, clampf(delta * 5.0, 0.0, 1.0))
	if down:
		if form == "amorfo":
			root.scale.y = lerpf(root.scale.y, root.scale.x * 0.25, clampf(delta * 3.0, 0.0, 1.0))
		return
	var bite := hit if golpe == "mordida" else 0.0
	_rot(av, "mandibula", Vector3(0.1 + bite * 0.9 + (0.06 * sin(t * 2.0) if spd < 0.1 else 0.0), 0, 0), k)
	match form:
		"quadrupede":
			var sw := 0.75 * spd
			_rot(av, "perna_fd", Vector3(sin(ph) * sw - (hit * 1.2 if golpe == "garra" else 0.0), 0, 0), k)
			_rot(av, "perna_fe", Vector3(sin(ph + PI) * sw, 0, 0), k)
			_rot(av, "perna_td", Vector3(sin(ph + PI) * sw, 0, 0), k)
			_rot(av, "perna_te", Vector3(sin(ph) * sw, 0, 0), k)
			for n in ["perna_fd", "perna_fe", "perna_td", "perna_te"]:
				_rot(av, n + "_b", Vector3(maxf(0.0, -sin(ph + (0.0 if n in ["perna_fd", "perna_te"] else PI))) * sw * 0.9, 0, 0), k)
			_rot(av, "peito", Vector3((0.05 * sin(ph * 2.0) * spd) - (hit * 0.25 if golpe == "investida" else 0.0), 0, 0), k)
			_rot(av, "pescoco", Vector3(-bite * 0.5 + 0.06 * sin(t * 1.3), 0.1 * sin(t * 0.7) * (1.0 - spd), 0), k)
			_rot(av, "cauda", Vector3(0.15 * sin(t * 2.2), 0.5 * sin(t * 3.0 + ph), 0), k)
		"alado":
			var flap := sin(t * (9.0 if flying else 3.0)) * (0.85 if flying else (0.12 + 0.5 * spd))
			var fold := 0.0 if flying or spd > 0.4 else 1.1
			_rot(av, "asa_d", Vector3(0, -fold * 0.9, -flap + fold * 0.3), k)
			_rot(av, "asa_e", Vector3(0, fold * 0.9, flap - fold * 0.3), k)
			_rot(av, "asa_d_b", Vector3(0, -fold * 1.2, -flap * 0.6), k)
			_rot(av, "asa_e_b", Vector3(0, fold * 1.2, flap * 0.6), k)
			_rot(av, "perna_d", Vector3((1.1 if flying else sin(ph) * 0.7 * spd) - (hit * 1.3 if golpe == "garra" else 0.0), 0, 0), k)
			_rot(av, "perna_e", Vector3((1.1 if flying else sin(ph + PI) * 0.7 * spd) - (hit * 1.3 if golpe == "garra" else 0.0), 0, 0), k)
			_rot(av, "peito", Vector3((-0.9 if flying else 0.0) - (hit * 0.5 if golpe == "investida" else 0.0), 0, 0), k)
			_rot(av, "pescoco", Vector3((0.8 if flying else 0.0) - bite * 0.6, 0.12 * sin(t * 0.9), 0), k)
		"serpente":
			var i := 0
			while av.j.has("seg_%d" % i):
				var amp := (0.16 + 0.22 * spd) * (1.0 if i > 0 else 0.4)
				var extra := hit * 1.1 if golpe == "cauda" and i >= 4 else 0.0
				_rot(av, "seg_%d" % i, Vector3(0, sin(t * (1.6 + 4.0 * spd) - i * 0.9) * amp + extra, 0), k)
				i += 1
			_rot(av, "pescoco", Vector3(0.12 * sin(t * 1.1) + bite * 0.9, 0.2 * sin(t * 0.6), 0), k)
		"multipede":
			var i2 := 0
			while av.j.has("pata_%d_d" % i2):
				for side in ["d", "e"]:
					var off := (i2 * PI * 0.5) + (0.0 if side == "d" else PI)
					var sgn := 1.0 if side == "d" else -1.0
					var grab := hit * 0.9 if golpe == "garra" and i2 == 0 else 0.0
					_rot(av, "pata_%d_%s" % [i2, side], Vector3(0, sin(ph * 1.6 + off) * 0.45 * spd * sgn - grab * sgn, maxf(0.0, sin(ph * 1.6 + off)) * 0.2 * spd * sgn), k)
				i2 += 1
			_rot(av, "peito", Vector3(0.03 * sin(t * 2.0) - bite * 0.2, 0, 0), k)
			_rot(av, "mandibula_e", Vector3(0, -0.1 - bite * 0.8, 0), k)
			_rot(av, "mandibula", Vector3(0, 0.1 + bite * 0.8, 0), k)
		_:
			var wob := 1.0 + 0.06 * sin(t * 2.4) + 0.1 * spd * sin(ph * 2.0)
			var m: Node3D = av.j.get("peito")
			if m != null:
				var grow := 1.0 + (hit * 0.35 if golpe == "investida" else 0.0)
				m.scale = m.scale.lerp(Vector3(grow * (2.0 - wob), wob, grow * (2.0 - wob)), k)
			for n2 in ["bolha_a", "bolha_b"]:
				var bn: Node3D = av.j.get(n2)
				if bn != null:
					bn.position.y = 0.28 + 0.06 * sin(t * 1.7 + (0.0 if n2 == "bolha_a" else 2.0))
					if golpe == "cauda" and n2 == "bolha_a":
						bn.position.z = lerpf(bn.position.z, 0.2 - hit * 0.9, k)


static func _rot(av: ActorVisual, name: String, r: Vector3, k: float) -> void:
	var n: Node3D = av.j.get(name)
	if n != null:
		n.rotation = n.rotation.lerp(r, k)
