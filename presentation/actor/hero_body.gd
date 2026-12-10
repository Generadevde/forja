class_name HeroBody
extends Node3D
## Corpo humanoide feito por artista (pedido "Personagens low poly heroicos"): os pacotes CC0 do
## Quaternius — corpo base, cabelo, traje em peças e biblioteca de animações, todos no mesmo
## esqueleto de 65 ossos. Só apresentação: colisão, alcance e regras continuam os da simulação.
##
## Montagem (como o teste do pedido mostrou): o esqueleto do traje manda; do corpo base fica só a
## cabeça (os triângulos presos aos ossos Head e neck_01); cabelo, sobrancelha, olhos e barba vão
## com o osso da cabeça; cada peça de traje é uma malha presa ao mesmo esqueleto. As animações
## entram pelos giros dos ossos, mais a altura da bacia em proporção.
##
## `corpo` (da ficha) — campos novos, todos opcionais (ficha antiga abre com os padrões):
##   base: "m" | "f"            cabelo_modelo: id de CABELOS      barba: bool
##   traje: {tronco, bracos, pernas, pes: "ranger" | "peasant"; capuz, ombreira: bool}
##   cores: pele, cabelo, olhos (como antes) + tecido, couro, metal

const DIR := "res://assets/quaternius/"
const CABELOS := {
	"partido": {"rotulo": "Curto partido", "arq": "Hair_SimpleParted"},
	"raspado": {"rotulo": "Raspado", "arq": "Hair_Buzzed"},
	"longo": {"rotulo": "Longo", "arq": "Hair_Long"},
	"coques": {"rotulo": "Dois coques", "arq": "Hair_Buns"},
	"careca": {"rotulo": "Sem cabelo", "arq": ""},
}
## Penteados antigos (corpo de blocos) → os novos.
const CABELO_ANTIGO := {"espetado": "partido", "curto": "partido", "raspado": "raspado", "longo": "longo", "coque": "coques"}
const TRAJES := {"ranger": "Ranger", "peasant": "Peasant"}
const REGIOES := {"tronco": "Body", "bracos": "Arms", "pernas": "Legs", "pes": "Feet"}
const PELE_REF := Color(0.80, 0.56, 0.42)      # tom médio da textura de pele original (para retingir)

static var _scene_cache: Dictionary = {}
static var _head_cache: Dictionary = {}
static var _lib_cache: Dictionary = {}

var skeleton: Skeleton3D
var player: AnimationPlayer
var sex := "m"
var _torso := "ranger"
var _anim := ""
var _parts: Dictionary = {}            # região -> [MeshInstance3D]
var _head_node: Node3D                 # BoneAttachment da cabeça (cabelo, sobrancelha, olhos, barba)
var _face: BoneAttachment3D
var _brow_pivots: Array = []
var _eye_pivots: Array = []
var _expr := Vector3(0.0, 0.0, 1.0)
var _mats: Dictionary = {}
var ground_offset := 0.0


static func available() -> bool:
	return ResourceLoader.exists(DIR + "corpos/Superhero_Male_FullBody.gltf") and ResourceLoader.exists(DIR + "trajes/Male_Ranger_Body.gltf")


static func _scene(path: String) -> PackedScene:
	if not _scene_cache.has(path):
		_scene_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return _scene_cache[path]


static func sex_of(corpo: Dictionary, def: Dictionary = {}) -> String:
	var b := str(corpo.get("base", ""))
	if b in ["m", "f"]:
		return b
	return "f" if str(def.get("identidade", {}).get("genero", "")) == "f" else "m"


static func _prefix(sx: String) -> String:
	return "Female" if sx == "f" else "Male"


static func _part_file(sx: String, traje: String, regiao: String) -> String:
	var t := str(TRAJES.get(traje, "Ranger"))
	var name := "%s_%s_%s" % [_prefix(sx), t, str(REGIOES.get(regiao, regiao))]
	if name == "Male_Ranger_Feet":
		name = "Male_Ranger_Feet_Boots"
	return DIR + "trajes/" + name + ".gltf"


## Monta o corpo. Devolve falso se os modelos não estão no projeto (quem chama usa o corpo antigo).
func build(corpo: Dictionary, def: Dictionary = {}) -> bool:
	for c in get_children():
		c.queue_free()
	_parts.clear()
	_mats.clear()
	if not available():
		return false
	sex = sex_of(corpo, def)
	var traje: Dictionary = default_outfit(corpo, def)
	# O esqueleto do tronco do traje é o mestre.
	var base := _scene(_part_file(sex, str(traje.tronco), "tronco")).instantiate() as Node3D
	base.name = "modelo"
	add_child(base)
	var arm := base.get_node("Armature") as Node3D
	skeleton = arm.get_node("Skeleton3D") as Skeleton3D
	_parts["tronco"] = _meshes_of(skeleton)
	for reg in ["bracos", "pernas", "pes"]:
		_parts[reg] = _graft(_part_file(sex, str(traje[reg]), reg))
	if bool(traje.get("capuz", false)):
		_parts["capuz"] = _graft(DIR + "trajes/%s_Ranger_Head_Hood.gltf" % _prefix(sex))
	if bool(traje.get("ombreira", false)):
		_parts["ombreira"] = _graft(DIR + "trajes/%s_Ranger_Acc_%s.gltf" % [_prefix(sex), "Pauldrons" if sex == "f" else "Pauldron"])
	_torso = str(traje.tronco)
	_build_head(corpo, bool(traje.get("capuz", false)))
	_tint(corpo, traje)
	_proportions(corpo)
	# Animações: biblioteca única por sexo (giros dos ossos + altura da bacia em proporção).
	player = AnimationPlayer.new()
	player.name = "anim"
	base.add_child(player)
	player.root_node = player.get_path_to(base)
	player.add_animation_library("", _library(sex, skeleton))
	player.playback_default_blend_time = 0.15
	play("Idle")
	# O modelo olha para +Z; a FORJA anda para −Z.
	base.rotation.y = PI
	return true


## Traje padrão coerente com a ficha, quando ela ainda não diz o que veste.
static func default_outfit(corpo: Dictionary, def: Dictionary = {}) -> Dictionary:
	var t: Dictionary = (corpo.get("traje", {}) as Dictionary).duplicate()
	var tags: Array = def.get("tags", [])
	var fighter: bool = "heroi" in tags or "vilao" in tags or not (def.get("poderes", []) as Array).is_empty()
	var kind := "ranger" if fighter else "peasant"
	for reg in REGIOES:
		if not str(t.get(reg, "")) in TRAJES:
			t[reg] = kind
	if not t.has("ombreira"):
		t.ombreira = bool(corpo.get("ombreiras", false))
	if not t.has("capuz"):
		t.capuz = false
	return t


func _meshes_of(sk: Skeleton3D) -> Array:
	var out := []
	for c in sk.get_children():
		if c is MeshInstance3D:
			out.append(c)
	return out


## Traz as malhas de outra peça para o esqueleto mestre (mesmos 65 ossos, mesma ordem: basta trocar de pai).
func _graft(path: String) -> Array:
	var ps := _scene(path)
	if ps == null:
		return []
	var inst := ps.instantiate()
	var sk := inst.find_child("Skeleton3D", true, false) as Skeleton3D
	var out := []
	if sk != null:
		for c in sk.get_children():
			if c is MeshInstance3D:
				sk.remove_child(c)
				skeleton.add_child(c)
				(c as MeshInstance3D).skeleton = NodePath("..")
				out.append(c)
	inst.free()
	return out


# ------------------------------------------------------------------ cabeça

## Só a cabeça do corpo base: os triângulos cujos vértices seguem Head ou neck_01. Feita uma vez por sexo.
# Quanto do colo fica por baixo da gola, por traje do tronco: [altura abaixo do pescoço, largura, largura da
# base do pescoço, quanto vai para trás] em "distâncias pescoço–cabeça". Gola aberta (camponês) mostra o colo; a fechada não.
static var TOPO := float(OS.get_environment("FORJA_TOPO")) if not OS.get_environment("FORJA_TOPO").is_empty() else 0.15
const COLO := {"peasant": [1.3, 1.3, 9.0, 0.3], "ranger": [0.8, 0.9, 0.62, 0.3]}
static var _colo_dbg := OS.get_environment("FORJA_COLO").split_floats(",") if not OS.get_environment("FORJA_COLO").is_empty() else PackedFloat64Array()


static func _head_mesh(sx: String, tronco: String = "ranger", sem_topo: bool = false) -> Dictionary:
	var ck := sx + "|" + tronco + ("|sem_topo" if sem_topo else "")
	if _head_cache.has(ck):
		return _head_cache[ck]
	var colo: Array = COLO.get(tronco, COLO.ranger) if _colo_dbg.size() < 4 else Array(_colo_dbg)
	var out := {}
	var ps := _scene(DIR + "corpos/Superhero_%s_FullBody.gltf" % _prefix(sx))
	if ps == null:
		_head_cache[ck] = out
		return out
	var inst := ps.instantiate()
	var sk := inst.find_child("Skeleton3D", true, false) as Skeleton3D
	var keep := {sk.find_bone("Head"): true, sk.find_bone("neck_01"): true}
	var head_rest := sk.get_bone_global_rest(sk.find_bone("Head"))
	for c in sk.get_children():
		var mi := c as MeshInstance3D
		if mi == null:
			continue
		var arrays := mi.mesh.surface_get_arrays(0)
		var mat := mi.mesh.surface_get_material(0)
		var nm := str(mi.name).to_lower()
		if nm.contains("eyebrow") or nm == "face":
			out["sobrancelha"] = {"arrays": arrays, "mat": mat}
		elif nm.contains("eye") or nm == "face_001":
			out["olhos"] = {"arrays": arrays, "mat": mat}
		else:
			# Corpo: filtra os triângulos da cabeça e do pescoço.
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var per := bones.size() / (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			# Corte reto na base do pescoço (um pouco abaixo do osso): o que desce para o ombro fica
			# por conta da gola do traje, sem pontas de pele por cima dela.
			var neck_y := sk.get_bone_global_rest(sk.find_bone("neck_01")).origin.y
			var d_neck := head_rest.origin.y - neck_y
			var cut_y := neck_y - d_neck * float(colo[0])
			# Com cabelo cheio, o alto do crânio some (na mulher ele atravessava o penteado curto).
			var top_y := -INF
			for vv in vs:
				top_y = maxf(top_y, vv.y)
			var cap_y := top_y - (top_y - head_rest.origin.y) * TOPO if sem_topo else INF
			var is_head := PackedByteArray()
			is_head.resize(vs.size())
			for v in is_head.size():
				var w := 0.0
				for k in per:
					if keep.has(bones[v * per + k]):
						w += weights[v * per + k]
				# Cabeça e pescoço pelo peso dos ossos; mais o colo (faixa estreita abaixo do pescoço), que
				# aparece nas golas abertas. O traje cobre o resto.
				var y := vs[v].y
				var ax := absf(vs[v].x)
				var pesc := w >= 0.5 and y >= neck_y and (y >= neck_y + d_neck * 0.45 or ax <= d_neck * float(colo[2]))
				if y > cap_y:
					is_head[v] = 0
					continue
				is_head[v] = 1 if pesc or (y >= cut_y and y < neck_y + d_neck * 0.3 and ax <= d_neck * float(colo[1]) and vs[v].z > -d_neck * float(colo[3])) else 0
			var nidx := PackedInt32Array()
			for t in range(0, idx.size(), 3):
				if is_head[idx[t]] + is_head[idx[t + 1]] + is_head[idx[t + 2]] >= 3:
					nidx.append(idx[t])
					nidx.append(idx[t + 1])
					nidx.append(idx[t + 2])
			var a2 := arrays.duplicate()
			a2[Mesh.ARRAY_INDEX] = nidx
			# O formato original vai junto (o corpo de mulher tem canais extras que só valem com as marcas dele).
			out["cabeca"] = {"arrays": a2, "mat": mat, "skin": mi.skin, "fmt": (mi.mesh as ArrayMesh).surface_get_format(0) if mi.mesh is ArrayMesh else 0}
	out["head_rest"] = head_rest
	inst.free()
	_head_cache[ck] = out
	return out


## As malhas de um arquivo como vetores soltos (sem pele), para peças rígidas.
static func _rigid_arrays(path: String) -> Dictionary:
	if _head_cache.has(path):
		return _head_cache[path]
	var out := {}
	var ps := _scene(path)
	if ps != null:
		var inst := ps.instantiate()
		for mi in inst.find_children("*", "MeshInstance3D", true, false):
			out = {"arrays": (mi as MeshInstance3D).mesh.surface_get_arrays(0), "mat": (mi as MeshInstance3D).mesh.surface_get_material(0)}
			break
		inst.free()
	_head_cache[path] = out
	return out


## Metade de uma malha (lado +X ou −X), sem pele, com o centro dela.
static func _half_mesh(arrays: Array, side: float) -> Dictionary:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var nidx := PackedInt32Array()
	var sum := Vector3.ZERO
	var n := 0
	for t in range(0, idx.size(), 3):
		var c := (verts[idx[t]] + verts[idx[t + 1]] + verts[idx[t + 2]]) / 3.0
		if c.x * side >= 0.0:
			nidx.append(idx[t])
			nidx.append(idx[t + 1])
			nidx.append(idx[t + 2])
			sum += c
			n += 1
	if n == 0:
		return {}
	var a2 := []
	a2.resize(Mesh.ARRAY_MAX)
	for ch in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_TEX_UV]:
		a2[ch] = arrays[ch]
	a2[Mesh.ARRAY_INDEX] = nidx
	return {"arrays": a2, "centro": sum / float(n)}


func _build_head(corpo: Dictionary, hood: bool) -> void:
	var hid := str(corpo.get("cabelo_modelo", CABELO_ANTIGO.get(str(corpo.get("cabelo", "curto")), "partido")))
	var hm := _head_mesh(sex, _torso, sex == "f" and not hood and hid in ["partido", "longo", "coques"])
	if hm.is_empty():
		return
	# A cabeça continua presa ao esqueleto (pescoço dobra); o resto é rígido com o osso Head.
	var head := MeshInstance3D.new()
	head.name = "cabeca"
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, hm.cabeca.arrays, [], {}, int(hm.cabeca.get("fmt", 0)))
	am.surface_set_material(0, hm.cabeca.mat)
	head.mesh = am
	head.skin = hm.cabeca.skin
	skeleton.add_child(head)
	head.skeleton = NodePath("..")
	_parts["cabeca"] = [head]
	var hair_id := str(corpo.get("cabelo_modelo", CABELO_ANTIGO.get(str(corpo.get("cabelo", "curto")), "partido")))
	if not CABELOS.has(hair_id):
		hair_id = "partido"
	var extras := []
	var file := str(CABELOS[hair_id].arq)
	if file == "Hair_Buzzed" and sex == "f":
		file = "Hair_BuzzedFemale"
	if not file.is_empty() and not hood:
		extras.append_array(_graft(DIR + "cabelos/%s.gltf" % file))
	elif hood and not file.is_empty():
		pass                               # com capuz o cabelo fica por baixo (atravessaria o pano)
	if bool(corpo.get("barba", false)) and sex == "m":
		extras.append_array(_graft(DIR + "cabelos/Hair_Beard.gltf"))
	_parts["cabelo"] = extras
	# Sobrancelhas e olhos são rígidos com a cabeça: saem do esqueleto e vão para um anexo do osso
	# Head, cada lado com o seu eixo — é o que dá expressão ao rosto (subir, descer, inclinar, cerrar).
	_face = BoneAttachment3D.new()
	_face.name = "rosto"
	skeleton.add_child(_face)
	_face.bone_name = "Head"
	var inv: Transform3D = (hm.head_rest as Transform3D).affine_inverse()
	var hold := Node3D.new()
	hold.transform = inv
	_face.add_child(hold)
	_brow_pivots = []
	_eye_pivots = []
	_parts["sobrancelha"] = []
	_parts["olhos"] = []
	var brow_src := _rigid_arrays(DIR + "cabelos/%s.gltf" % ("Eyebrows_Female" if sex == "f" else "Eyebrows_Regular"))
	for pair in [["sobrancelha", brow_src, _brow_pivots], ["olhos", hm.get("olhos", {}), _eye_pivots]]:
		var src: Dictionary = pair[1]
		if src.is_empty():
			continue
		for side in [1.0, -1.0]:
			var half := _half_mesh(src.arrays, side)
			if half.is_empty():
				continue
			var am2 := ArrayMesh.new()
			am2.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, half.arrays)
			am2.surface_set_material(0, src.mat)
			var pivot := Node3D.new()
			pivot.position = half.centro
			hold.add_child(pivot)
			var mi := MeshInstance3D.new()
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF      # olho e sobrancelha não fazem sombra (menos desenhos por personagem)
			mi.mesh = am2
			mi.position = -(half.centro as Vector3)
			pivot.add_child(mi)
			pivot.set_meta("lado", side)
			pivot.set_meta("base", half.centro)
			(pair[2] as Array).append(pivot)
			(_parts[str(pair[0])] as Array).append(mi)
	set_expression(0.0, 0.0, 1.0, true)


# ------------------------------------------------------------------ cores e medidas

const SHADER_TRAJE := """
shader_type spatial;
render_mode cull_back;
uniform sampler2D tex_albedo : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D tex_normal : hint_normal, filter_linear_mipmap;
uniform sampler2D tex_orm : filter_linear_mipmap;
uniform vec3 tecido : source_color = vec3(0.10, 0.11, 0.14);
uniform vec3 couro : source_color = vec3(0.23, 0.15, 0.10);
uniform vec3 metal : source_color = vec3(0.42, 0.42, 0.46);
uniform float usa_orm = 1.0;
void fragment() {
	vec3 c = texture(tex_albedo, UV).rgb;
	float lum = dot(c, vec3(0.299, 0.587, 0.114));
	float mx = max(c.r, max(c.g, c.b));
	float mn = min(c.r, min(c.g, c.b));
	float sat = mx - mn;
	// Pano (verde na textura original): vira a cor do tecido, guardando o claro-escuro pintado.
	float pano = smoothstep(0.02, 0.10, c.g - max(c.r, c.b));
	// Couro e madeira (marrons): tingidos. Metal (quase sem cor): tingido de leve.
	float marrom = (1.0 - pano) * smoothstep(0.04, 0.14, c.r - c.b);
	float cinza = (1.0 - pano) * (1.0 - marrom);
	vec3 pano_c = tecido * (0.35 + lum * 3.2);
	vec3 couro_c = couro * (0.30 + lum * 2.6);
	vec3 metal_c = metal * (0.25 + lum * 1.9);
	ALBEDO = pano * pano_c + marrom * couro_c + cinza * metal_c;
	vec3 orm = texture(tex_orm, UV).rgb;
	ROUGHNESS = mix(0.8, orm.g, usa_orm);
	METALLIC = mix(0.0, orm.b, usa_orm) * cinza;
	AO = mix(1.0, orm.r, usa_orm);
	NORMAL_MAP = texture(tex_normal, UV).rgb;
}
"""
static var _shader_traje: Shader


func _outfit_material(src: Material, tecido: Color, couro: Color, metal: Color) -> Material:
	var sm := src as BaseMaterial3D
	if sm == null:
		return src
	if _shader_traje == null:
		_shader_traje = Shader.new()
		_shader_traje.code = SHADER_TRAJE
	var m := ShaderMaterial.new()
	m.shader = _shader_traje
	m.set_shader_parameter("tex_albedo", sm.albedo_texture)
	m.set_shader_parameter("tex_normal", sm.normal_texture)
	m.set_shader_parameter("tex_orm", sm.roughness_texture)
	m.set_shader_parameter("usa_orm", 1.0 if sm.roughness_texture != null else 0.0)
	m.set_shader_parameter("tecido", tecido)
	m.set_shader_parameter("couro", couro)
	m.set_shader_parameter("metal", metal)
	return m


func _skin_material(src: Material, pele: Color) -> Material:
	var sm := src as BaseMaterial3D
	if sm == null:
		return src
	var m := sm.duplicate() as BaseMaterial3D
	# Retinge a pele pintada: a cor pedida em relação ao tom médio da textura.
	m.albedo_color = Color(clampf(pele.r / PELE_REF.r, 0.0, 1.6), clampf(pele.g / PELE_REF.g, 0.0, 1.6), clampf(pele.b / PELE_REF.b, 0.0, 1.6))
	return m


func _tint(corpo: Dictionary, traje: Dictionary) -> void:
	var cores: Dictionary = corpo.get("cores", {})
	var pele := Color.html(str(cores.get("pele", "#c4906c")))
	var cabelo := Color.html(str(cores.get("cabelo", "#1a1512")))
	# Regras de estilo do pedido: sóbrio e escuro. Fichas antigas trazem "roupa"/"detalhe" — servem de tecido e couro.
	# Cores escolhidas na Forja nova (tecido, couro, metal) valem como estão; as herdadas das fichas antigas
	# (roupa, roupa2) passam pela regra de estilo: nada de cor viva nem clara.
	var tecido := Color.html(str(cores.tecido)) if cores.has("tecido") else sober(Color.html(str(cores.get("roupa", "#16171c"))), 0.30, 0.50)
	var couro := Color.html(str(cores.couro)) if cores.has("couro") else sober(Color.html(str(cores.get("roupa2", "#3a281c"))).lerp(Color("#3a281c"), 0.5), 0.34, 0.55)
	var metal := Color.html(str(cores.get("metal", "#6a6a72")))
	var olhos := Color.html(str(cores.get("olhos", "#6a4a2a")))
	var por_peca: Dictionary = corpo.get("cores_peca", {})
	for reg in _parts:
		# Cada peça pode ter a sua cor (Forja → Traje) — e o que está equipado tinge a região que cobre.
		var pc: Dictionary = por_peca.get(reg, {})
		var tec_r := Color.html(str(pc.tecido)) if pc.has("tecido") else tecido
		var cou_r := Color.html(str(pc.couro)) if pc.has("couro") else couro
		var met_r := Color.html(str(pc.metal)) if pc.has("metal") else metal
		for mi0 in _parts[reg]:
			var mi := mi0 as MeshInstance3D
			for s in mi.mesh.get_surface_count():
				var src := mi.mesh.surface_get_material(s)
				var nm := str(src.resource_name) if src != null else ""
				var m: Material = src
				if reg in ["cabelo", "sobrancelha"]:
					var hmat := (src as BaseMaterial3D).duplicate() as BaseMaterial3D
					hmat.albedo_color = cabelo.lightened(0.15) if reg == "cabelo" else cabelo.darkened(0.2)
					m = hmat
				elif reg == "olhos":
					var em := (src as BaseMaterial3D).duplicate() as BaseMaterial3D
					# A íris pintada é castanha: a cor pedida entra em relação a ela.
					em.albedo_color = Color(clampf(olhos.r / 0.42, 0.3, 1.8), clampf(olhos.g / 0.29, 0.3, 1.8), clampf(olhos.b / 0.16, 0.3, 2.2))
					m = em
				elif reg == "cabeca" or nm.contains("Regular") or nm.contains("Superhero"):
					m = _skin_material(src, pele)
				else:
					m = _outfit_material(src, tec_r, cou_r, met_r)
				mi.set_surface_override_material(s, m)


## Regra de estilo: tom sóbrio — limita o quanto uma cor pode ser clara e viva.
static func sober(c: Color, max_v: float, max_s: float) -> Color:
	return Color.from_hsv(c.h, minf(c.s, max_s), minf(c.v, max_v))


## Medidas por escala nos ossos, dentro de limites que não deformam o modelo.
func _proportions(corpo: Dictionary) -> void:
	var h := clampf(float(corpo.get("altura", 1.8)) / 1.8, 0.4, 8.0)
	scale = Vector3.ONE * h
	var w := clampf(float(corpo.get("largura", 1.0)), 0.85, 1.25)
	var sh := clampf(float(corpo.get("ombros", 1.0)), 0.9, 1.2)
	var mus := clampf(float(corpo.get("musculatura", 0.5)), 0.0, 1.0)
	_bone_scale("spine_02", Vector3(lerpf(0.97, 1.08, mus) * w, 1.0, lerpf(0.97, 1.08, mus) * w))
	_bone_scale("clavicle_l", Vector3(1.0, sh, 1.0))
	_bone_scale("clavicle_r", Vector3(1.0, sh, 1.0))
	_bone_scale("upperarm_l", Vector3(lerpf(0.95, 1.12, mus), 1.0, lerpf(0.95, 1.12, mus)))
	_bone_scale("upperarm_r", Vector3(lerpf(0.95, 1.12, mus), 1.0, lerpf(0.95, 1.12, mus)))
	_bone_scale("Head", Vector3.ONE * clampf(float(corpo.get("cabeca", 1.0)), 0.9, 1.08))


func _bone_scale(bone: String, s: Vector3) -> void:
	var i := skeleton.find_bone(bone)
	if i >= 0:
		skeleton.set_bone_pose_scale(i, s)


# ------------------------------------------------------------------ animação

## Biblioteca de animações para este esqueleto: só os giros dos ossos, mais a altura da bacia em
## proporção (o manequim das animações tem outras medidas). Escalas dos ossos ficam livres para as medidas.
static func _library(sx: String, sk: Skeleton3D) -> AnimationLibrary:
	if _lib_cache.has(sx):
		return _lib_cache[sx]
	var lib := AnimationLibrary.new()
	var pelvis_h := sk.get_bone_rest(sk.find_bone("pelvis")).origin.length()
	for file in ["UAL1_Standard", "UAL2_Standard"]:
		var ps := _scene(DIR + "animacoes/%s.glb" % file)
		if ps == null:
			continue
		var inst := ps.instantiate()
		var ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var src_sk := inst.find_child("Skeleton3D", true, false) as Skeleton3D
		var src_h := src_sk.get_bone_rest(src_sk.find_bone("pelvis")).origin.length()
		var k := pelvis_h / maxf(0.01, src_h)
		for name in ap.get_animation_list():
			if lib.has_animation(name):
				continue
			var a := ap.get_animation(name).duplicate(true) as Animation
			for t in range(a.get_track_count() - 1, -1, -1):
				var path := str(a.track_get_path(t))
				var bone := path.get_slice(":", 1)
				match a.track_get_type(t):
					Animation.TYPE_SCALE_3D:
						a.remove_track(t)
					Animation.TYPE_POSITION_3D:
						if bone != "pelvis":
							a.remove_track(t)
						else:
							for key in a.track_get_key_count(t):
								a.track_set_key_value(t, key, (a.track_get_key_value(t, key) as Vector3) * k)
			a.loop_mode = Animation.LOOP_LINEAR if _loops(name) else Animation.LOOP_NONE
			lib.add_animation(name, a)
		inst.free()
	_lib_cache[sx] = lib
	return lib


static func _loops(name: String) -> bool:
	for k in ["Idle", "Walk", "Jog", "Sprint", "Crouch_Fwd", "Swim", "Dance", "Driving", "Sitting_Talking", "Zombie_Walk", "Farm_", "TreeChopping", "Fixing"]:
		if name.contains(k):
			return true
	return name in ["Jump", "Sword_Block", "Slide", "NinjaJump_Idle", "Push"]


func has(name: String) -> bool:
	return player != null and player.has_animation(name)


func play(name: String, speed: float = 1.0, blend: float = 0.15) -> void:
	if player == null or not player.has_animation(name):
		return
	if _anim != name:
		_anim = name
		player.play(name, blend, speed)
	else:
		player.speed_scale = 1.0
		if not player.is_playing() and player.get_animation(name).loop_mode != Animation.LOOP_NONE:
			player.play(name, blend, speed)


## Recomeça a animação mesmo que seja a mesma (um golpe depois do outro).
func restart(name: String, speed: float = 1.0, blend: float = 0.08) -> void:
	if player == null or not player.has_animation(name):
		return
	_anim = name
	player.stop()
	player.play(name, blend, speed)


func current() -> String:
	return _anim


## Expressão pelo rosto: `giro` inclina as sobrancelhas (positivo = cenho fechado, pontas de dentro
## para baixo), `alt` sobe ou desce (metros), `olho` abre ou cerra os olhos (1 = normal). O neutro já é
## o da regra de estilo: sobrancelha baixa e pesada, olho estreito.
func set_expression(giro: float, alt: float, olho: float, now: bool = false, k: float = 1.0) -> void:
	var want := Vector3(giro, alt, olho)
	_expr = want if now else _expr.lerp(want, clampf(k, 0.0, 1.0))
	for p in _brow_pivots:
		var pv := p as Node3D
		var side := float(pv.get_meta("lado"))
		pv.rotation.z = -(_expr.x * 0.55 + 0.10) * side
		pv.position = (pv.get_meta("base") as Vector3) + Vector3(0.0, _expr.y * 1.6 - 0.0035, 0.002)
	for p2 in _eye_pivots:
		(p2 as Node3D).scale = Vector3(1.0, clampf(_expr.z * 0.86, 0.3, 1.3), 1.0)


## Onde está a mão (ou outro osso) agora, no mundo: para a arma ir na mão de verdade.
func bone_global(bone: String) -> Transform3D:
	var i := skeleton.find_bone(bone) if skeleton != null else -1
	if i < 0:
		return global_transform
	return skeleton.global_transform * skeleton.get_bone_global_pose(i)


## Ponto preso a um osso (mão): o que for filho dele acompanha a animação no mesmo quadro.
func bone_anchor(bone: String) -> Node3D:
	if skeleton == null or skeleton.find_bone(bone) < 0:
		return null
	var nm := "Ancora_" + bone
	var a := skeleton.get_node_or_null(nm) as BoneAttachment3D
	if a == null:
		a = BoneAttachment3D.new()
		a.name = nm
		skeleton.add_child(a)
		a.bone_name = bone
	return a


func triangle_count() -> int:
	var n := 0
	for reg in _parts:
		for mi in _parts[reg]:
			var m := (mi as MeshInstance3D).mesh
			for s in m.get_surface_count():
				n += m.surface_get_array_index_len(s) / 3
	return n
