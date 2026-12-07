class_name PieceBuilder
extends RefCounted
## Corpo montado por peças (cap. 32, seção 03): primitivas com posição, rotação, escala e
## material, em metros reais. É o mesmo formato que a Oficina de Objetos edita — o jogo e a
## oficina desenham com esta mesma função. Propriedades visuais não decidem física.

const SHAPES := ["cubo", "esfera", "cilindro", "cone", "capsula", "plano", "prisma"]
const POINT_KINDS := ["empunhadura", "encaixe", "origem_projetil", "emissao", "impacto", "articulacao", "efeito"]


static func mesh_for(forma: String) -> Mesh:
	match forma:
		"esfera": return Style.low_sphere(0.5, 10, 7)
		"cilindro": return Style.low_cyl(0.5, 0.5, 1.0, 12)
		"cone": return Style.low_cyl(0.0, 0.5, 1.0, 12)
		"capsula":
			var c := CapsuleMesh.new()
			c.radius = 0.25
			c.height = 1.0
			c.radial_segments = 10
			c.rings = 3
			return c
		"plano": return Style.low_box(Vector3(1.0, 0.02, 1.0))
		"prisma": return Style.low_prism(Vector3.ONE)
	return Style.low_box(Vector3.ONE)


static func material_for(p: Dictionary) -> StandardMaterial3D:
	var c := Color.html(str(p.get("cor", "#9a9aa2")))
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = clampf(float(p.get("rugosidade", 0.8)), 0.0, 1.0)
	m.metallic = clampf(float(p.get("metal", 0.0)), 0.0, 1.0)
	var em := float(p.get("emissao", 0.0))
	if em > 0.0:
		m.emission_enabled = true
		m.emission = Color.html(str(p.get("cor_emissao", p.get("cor", "#ffffff"))))
		m.emission_energy_multiplier = em
	var a := clampf(float(p.get("alfa", 1.0)), 0.05, 1.0)
	if a < 0.999:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color.a = a
	return m


static func v3(a: Variant, d: Vector3) -> Vector3:
	if typeof(a) == TYPE_ARRAY and (a as Array).size() >= 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return d


static func make_piece(p: Dictionary) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh_for(str(p.get("forma", "cubo")))
	mi.material_override = material_for(p)
	mi.position = v3(p.get("pos"), Vector3.ZERO)
	var r := v3(p.get("rot"), Vector3.ZERO)
	mi.rotation = Vector3(deg_to_rad(r.x), deg_to_rad(r.y), deg_to_rad(r.z))
	mi.scale = v3(p.get("escala"), Vector3.ONE * 0.2)
	return mi


## Monta todas as peças sob "root". Grupos ("grupo": nome) ficam sob um nó com esse nome.
static func build(root: Node3D, pecas: Array) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for p in pecas:
		if typeof(p) != TYPE_DICTIONARY:
			continue
		var mi := make_piece(p)
		root.add_child(mi)
		out.append(mi)
		if bool(p.get("espelhar_x", false)):
			var q: Dictionary = (p as Dictionary).duplicate(true)
			var pos := v3(q.get("pos"), Vector3.ZERO)
			var rot := v3(q.get("rot"), Vector3.ZERO)
			q.pos = [-pos.x, pos.y, pos.z]
			q.rot = [rot.x, -rot.y, -rot.z]
			var mj := make_piece(q)
			root.add_child(mj)
			out.append(mj)
	return out


## Caixa de uma peça já girada (a mesma transformação do desenho).
static func piece_aabb(p: Dictionary, mirrored: bool = false) -> AABB:
	var s := v3(p.get("escala"), Vector3.ONE * 0.2).abs()
	var pos := v3(p.get("pos"), Vector3.ZERO)
	var r := v3(p.get("rot"), Vector3.ZERO)
	if mirrored:
		pos.x = -pos.x
		r = Vector3(r.x, -r.y, -r.z)
	var basis := Basis.from_euler(Vector3(deg_to_rad(r.x), deg_to_rad(r.y), deg_to_rad(r.z)))
	return Transform3D(basis, pos) * AABB(-s * 0.5, s)


## Caixa que envolve as peças (para altura/largura do corpo físico e prévia de colisão).
static func bounds(pecas: Array) -> AABB:
	var box := AABB()
	var first := true
	for p in pecas:
		if typeof(p) != TYPE_DICTIONARY:
			continue
		var b := piece_aabb(p)
		if first:
			box = b
			first = false
		else:
			box = box.merge(b)
		if bool(p.get("espelhar_x", false)):
			box = box.merge(piece_aabb(p, true))
	return box
