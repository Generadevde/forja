class_name BodyBaker
extends RefCounted
## Corpo por peças → UMA malha com esqueleto (EG 2; Anexo IV §89, §94–95; P-062/P-075 das chamadas
## de desenho). O ActorVisual continua montando o corpo com juntas (Node3D) e peças; depois disso,
## as peças opacas comuns viram uma malha só, presa a um Skeleton3D cujos ossos são as juntas (a
## anatomia por identificadores: quadril, coluna, peito, cabeça, ombro_d…). Cor, rugosidade,
## metalicidade e emissão de cada peça vão nos vértices, com UM shader compartilhado por todos os
## corpos; por personagem só muda o brilho. As juntas continuam existindo (sem malha) e a animação
## procedural segue mexendo nelas — a cada quadro as poses vão para os ossos. Peças especiais
## (dupla face, transparentes, sem luz) ficam como estão, presas à junta, e acompanham do mesmo jeito.

const SHADER := """
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform float glow = 1.0;
// Forward+/Mobile iluminam em espaço linear (converte a cor sRGB); o renderizador de compatibilidade
// trabalha em sRGB (usa a cor como está) — igual ao que o StandardMaterial3D faz em cada um.
uniform bool linear_space = true;
varying vec4 v_pbr;
varying vec3 v_col;
vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}
void vertex() {
	v_pbr = CUSTOM0;
	v_col = linear_space ? to_linear(CUSTOM1.rgb) : CUSTOM1.rgb;
}
void fragment() {
	ALBEDO = v_col;
	ROUGHNESS = v_pbr.r;
	METALLIC = v_pbr.g;
	EMISSION = v_col * v_pbr.b * (v_pbr.a > 0.5 ? glow : 1.0);
}
"""

static var _shader: Shader


static func shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	return _shader


## A peça pode entrar na malha única? (material comum, opaco, com luz, uma face)
static func bakeable(mi: MeshInstance3D) -> bool:
	if mi.mesh == null or not mi.visible:
		return false
	var m := mi.material_override as StandardMaterial3D
	if m == null:
		return false
	return m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and m.cull_mode == BaseMaterial3D.CULL_BACK \
		and m.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL and m.albedo_texture == null


## Monta o esqueleto e a malha única a partir de `root` (o nó "pose" do ActorVisual). `glow_mats`:
## materiais cujo brilho anda com o poder (viram brilho dinâmico no shader). Devolve
## {skeleton, mesh_instance, material, bones: [[nó, osso]], pecas, vertices} ou {} se não houver o que juntar.
static func bake(owner: Node3D, root: Node3D, glow_mats: Array) -> Dictionary:
	var nodes: Array[Node3D] = []
	var index := {}
	_collect(root, nodes, index)
	var pieces: Array[MeshInstance3D] = []
	for n in nodes:
		for c in n.get_children():
			if c is MeshInstance3D and bakeable(c):
				pieces.append(c)
	if pieces.is_empty():
		return {}
	var sk := Skeleton3D.new()
	sk.name = "Esqueleto"
	for n in nodes:
		var b := sk.add_bone(String(n.name))
		var parent := n.get_parent()
		if index.has(parent):
			sk.set_bone_parent(b, int(index[parent]))
		sk.set_bone_rest(b, n.transform if n != root else root.transform)
	var glow_set := {}
	for m in glow_mats:
		glow_set[m] = true
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedFloat32Array()      # cor sRGB (canal próprio: igual em qualquer renderizador)
	var custom := PackedFloat32Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var idx := PackedInt32Array()
	for mi in pieces:
		var holder := mi.get_parent() as Node3D
		var bone := int(index[holder])
		# Posição no espaço do esqueleto (= do ActorVisual) na pose de descanso.
		var to_model := _rest_global(holder, root) * mi.transform
		var nb := to_model.basis.inverse().transposed()
		var m := mi.material_override as StandardMaterial3D
		var lin := m.albedo_color          # sRGB; o shader converte
		var emis := 0.0
		var dyn := 0.0
		if m.emission_enabled:
			emis = m.emission_energy_multiplier
			if glow_set.has(m):
				dyn = 1.0
				lin = m.emission
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			var pv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var pn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
			var pi: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var base := verts.size()
			for k in pv.size():
				verts.append(to_model * pv[k])
				norms.append((nb * (pn[k] if k < pn.size() else Vector3.UP)).normalized())
				cols.append_array([lin.r, lin.g, lin.b, 1.0])
				custom.append_array([m.roughness, m.metallic, emis, dyn])
				bones.append_array([bone, 0, 0, 0])
				weights.append_array([1.0, 0.0, 0.0, 0.0])
			if pi.is_empty():
				for k in pv.size():
					idx.append(base + k)
			else:
				for k in pi:
					idx.append(base + k)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_CUSTOM0] = custom
	arrays[Mesh.ARRAY_CUSTOM1] = cols
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
		(Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT))
	var mat := ShaderMaterial.new()
	mat.shader = shader()
	mat.set_shader_parameter("linear_space", RenderingServer.get_current_rendering_method() != "gl_compatibility")
	owner.add_child(sk)
	var body := MeshInstance3D.new()
	body.name = "Corpo"
	body.mesh = mesh
	body.material_override = mat
	sk.add_child(body)
	body.skeleton = NodePath("..")
	body.skin = sk.create_skin_from_rest_transforms()
	var n_pieces := pieces.size()
	for mi in pieces:
		mi.get_parent().remove_child(mi)
		mi.free()
	var pairs := []
	for n in nodes:
		pairs.append([n, int(index[n])])
	return {"skeleton": sk, "mesh_instance": body, "material": mat, "bones": pairs, "pecas": n_pieces, "vertices": verts.size()}


## As juntas (Node3D que não são malha) de `root` para baixo, na ordem de pai antes de filho.
static func _collect(n: Node3D, out: Array[Node3D], index: Dictionary) -> void:
	index[n] = out.size()
	out.append(n)
	for c in n.get_children():
		if c is Node3D and not c is MeshInstance3D and not c is GPUParticles3D and not c is CPUParticles3D and not c is Light3D:
			_collect(c, out, index)


## Transformação da junta até o espaço do esqueleto (o pai de `root`), na pose atual dos nós.
static func _rest_global(n: Node3D, root: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur := n
	while cur != null:
		t = cur.transform * t
		if cur == root:
			break
		cur = cur.get_parent() as Node3D
	return t


## Poses das juntas → ossos (a cada quadro).
static func sync(baked: Dictionary) -> void:
	var sk: Skeleton3D = baked.skeleton
	for pr in baked.bones:
		var n: Node3D = pr[0]
		var b: int = pr[1]
		var t := n.transform
		sk.set_bone_pose_position(b, t.origin)
		sk.set_bone_pose_rotation(b, t.basis.get_rotation_quaternion())
		sk.set_bone_pose_scale(b, t.basis.get_scale())
