class_name ActorVisual
extends Node3D
## Corpo low poly montado por peças a partir do "corpo" da definição (proporções e cores),
## com animação procedural lida do estado da simulação (andar, correr, saltar, golpear,
## canalizar, revestir, cair). Juntas usam os nomes do futuro esqueleto compartilhado.
## Idle estável de propósito: só respiração, sem oscilar o quadril.

var e: EntityState = null
var corpo: Dictionary = {}
var j: Dictionary = {}                 # juntas por nome
var glow_mats: Array[StandardMaterial3D] = []
var aura: CPUParticles3D = null
var phase := 0.0
var lie := 0.0
var _t := 0.0
var _yaw := 0.0
var _prev := Vector3.ZERO
var _spd_s := 0.0
var _cape: Array[Node3D] = []
var _body_root: Node3D
var _emit_color := Color(1, 0.2, 0.3)
var _form := "humanoide"
var preview_mode := false              # usado nas Forjas (sem simulação)
var bake_body := OS.get_environment("FORJA_SEM_FUSAO") != "1"   # junta as peças numa malha com esqueleto (EG 2)
var expression := "neutra"             # expressão do rosto agora (do estado real do personagem)
var preview_expression := ""           # forçada (Forjas, Cinema)
var _startle := 0.0
var _startle_seen := -1.0
var _was_air := false
var _fall_v := 0.0
var _land := 0.0
var _hip_drop := 0.0

## Poses e gestos de direção (Cinema, §147): alvos das juntas (rotação x; "_z" = abrir para o lado),
## "quadril" = quanto o quadril desce, "coluna" = inclinação do tronco. Só apresentação.
const POSES_CORPO := {
	"sentar": {"coxa_d": 1.5, "coxa_e": 1.45, "joelho_d": -1.5, "joelho_e": -1.45, "quadril": 0.55, "coluna": -0.05, "ombro_d": 0.25, "ombro_e": 0.25, "cotovelo_d": -0.6, "cotovelo_e": -0.6},
	"ajoelhar": {"coxa_d": -0.1, "joelho_d": -1.55, "coxa_e": 1.35, "joelho_e": -1.4, "quadril": 0.42, "coluna": 0.1},
	"bracos_cruzados": {"ombro_d": 0.65, "ombro_e": 0.65, "ombro_d_z": -0.35, "ombro_e_z": 0.35, "cotovelo_d": -2.0, "cotovelo_e": -2.0, "coluna": -0.05},
	"apontar": {"ombro_d": 1.55, "ombro_d_z": 0.05, "cotovelo_d": -0.05},
	"acenar": {"ombro_d": 0.2, "ombro_d_z": 2.5, "cotovelo_d": -0.7, "aceno": 1.0},
	"punho_erguido": {"ombro_d": 2.95, "ombro_d_z": 0.1, "cotovelo_d": -0.15, "coluna": -0.1},
	"maos_na_cabeca": {"ombro_d": 2.3, "ombro_e": 2.3, "ombro_d_z": 0.55, "ombro_e_z": -0.55, "cotovelo_d": -2.3, "cotovelo_e": -2.3, "coluna": 0.2},
	"heroica": {"ombro_d_z": 0.55, "ombro_e_z": -0.55, "ombro_d": -0.1, "ombro_e": -0.1, "cotovelo_d": -1.5, "cotovelo_e": -1.5, "coluna": -0.15, "coxa_d": 0.12, "coxa_e": -0.12},
	"reverencia": {"coluna": 0.95, "ombro_d": 0.3, "ombro_e": 0.3, "cotovelo_d": -0.2, "cotovelo_e": -0.2},
	"guarda": {"ombro_d": 1.25, "ombro_e": 1.1, "ombro_d_z": 0.1, "ombro_e_z": -0.1, "cotovelo_d": -1.85, "cotovelo_e": -1.9, "coxa_d": 0.3, "coxa_e": -0.15, "joelho_d": -0.35, "joelho_e": -0.3, "quadril": 0.06, "coluna": 0.08},
}

## Expressões (§90): sobrancelhas (giro do lado de dentro, altura) e boca (largura, abertura) e postura.
const EXPRESSOES := {
	"neutra": {"giro": 0.0, "alt": 0.0, "boca_l": 1.0, "boca_a": 1.0, "postura": 0.0},
	"alegria": {"giro": -0.12, "alt": 0.004, "boca_l": 1.4, "boca_a": 1.6, "postura": -0.04},
	"raiva": {"giro": 0.5, "alt": -0.006, "boca_l": 0.85, "boca_a": 1.2, "postura": 0.06},
	"medo": {"giro": -0.4, "alt": 0.009, "boca_l": 0.7, "boca_a": 3.0, "postura": 0.25},
	"pavor": {"giro": -0.6, "alt": 0.013, "boca_l": 0.9, "boca_a": 4.5, "postura": 0.4},
	"determinacao": {"giro": 0.28, "alt": -0.004, "boca_l": 1.0, "boca_a": 1.0, "postura": -0.03},
	"dor": {"giro": 0.35, "alt": -0.003, "boca_l": 1.25, "boca_a": 3.5, "postura": 0.2},
	"surpresa": {"giro": -0.15, "alt": 0.015, "boca_l": 0.6, "boca_a": 3.6, "postura": -0.05},
	"confianca": {"giro": 0.1, "alt": 0.0, "boca_l": 1.2, "boca_a": 1.0, "postura": -0.08},
	"tristeza": {"giro": -0.38, "alt": 0.003, "boca_l": 0.9, "boca_a": 1.0, "postura": 0.15},
	"concentracao": {"giro": 0.2, "alt": -0.003, "boca_l": 0.85, "boca_a": 1.0, "postura": 0.02},
}
var baked: Dictionary = {}             # {skeleton, mesh_instance, material, bones…} (BodyBaker)
var hero: HeroBody = null              # corpo feito por artista (pedido de personagens); null = corpo de blocos
var grip := Vector3.ZERO                # objeto: onde a mão segura (espaço do visual)
var grip_dir := Vector3.UP              # objeto: para onde aponta a partir da mão (lâmina)
var armed_until := -1.0                # até quando "tem arma na mão" vale (quem desenha os itens renova): muda o golpe
var armed: bool:
	get: return armed_until > _t


func clock() -> float:
	return _t

var use_hero := OS.get_environment("FORJA_CORPO_ANTIGO") != "1"
var _old_built := false                # o corpo de blocos (substituto de longe) já foi montado
var _lod_t := 0.0
var _far := false
var _strike_prev := 0.0
const LOD_LONGE := 55.0                # além disto o personagem usa o corpo leve (uma malha só)
static var _by_uid: Dictionary = {}    # uid da entidade -> ActorVisual (quem desenha itens acha a mão)


## O visual de uma entidade que está na cena agora (ou null).
static func of(ent: EntityState) -> ActorVisual:
	if ent == null:
		return null
	var v: Variant = _by_uid.get(ent.uid)
	if v == null or not is_instance_valid(v) or (v as ActorVisual).e != ent:
		return null
	return v


func _exit_tree() -> void:
	if e != null and _by_uid.get(e.uid) == self:
		_by_uid.erase(e.uid)

var _weak: Dictionary = {}             # partes do titã que aparecem no corpo: id -> marcador
var _glow_now := 1.0
var preview_pose := "idle"
var preview_def: Dictionary = {}       # nas Forjas (sem entidade): a ficha em edição (gênero, etiquetas → corpo base e traje padrão)


func build(entity: EntityState, p_corpo: Dictionary = {}) -> void:
	e = entity
	corpo = p_corpo if not p_corpo.is_empty() else (entity.def.get("corpo", {}) if entity else {})
	for c in get_children():
		c.queue_free()
	j.clear()
	glow_mats.clear()
	_cape.clear()
	_form = str(corpo.get("forma", entity.anatomy if entity != null else "humanoide"))
	if _form == "colosso":
		# Bípede gigante (Etapa 7): o corpo de gente com proporções pesadas — ombros largos, cabeça pequena.
		corpo = corpo.duplicate(true)
		corpo.musculatura = maxf(float(corpo.get("musculatura", 1.0)), 0.9)
		corpo.ombros = float(corpo.get("ombros", 1.0)) * 1.3
		corpo.cabeca = float(corpo.get("cabeca", 1.0)) * 0.72
		corpo.bracos = float(corpo.get("bracos", 1.0)) * 1.12
		corpo.largura = float(corpo.get("largura", 1.0)) * 1.15
		if not corpo.has("cabelo"):
			corpo.cabelo = "raspado"
		var cc: Dictionary = corpo.get("cores", {})
		if not cc.has("roupa") and cc.has("pele"):
			cc.roupa = Color.html(str(cc.pele)).darkened(0.25).to_html(false)
			cc.roupa2 = Color.html(str(cc.pele)).darkened(0.4).to_html(false)
			corpo.cores = cc
		_form = "humanoide"
	var cores: Dictionary = corpo.get("cores", {})
	_emit_color = Color.html(str(cores.get("emissao", "#ff2238")))
	if entity != null and entity.power() != null:
		_emit_color = entity.power().color()
	_body_root = Node3D.new()
	_body_root.name = "pose"
	add_child(_body_root)
	hero = null
	_old_built = false
	_far = false
	if entity != null:
		_by_uid[entity.uid] = self
	# Humanoide (e colosso, que é um bípede): o corpo feito por artista, se os modelos estão no projeto.
	if _form == "humanoide" and use_hero and not bool(corpo.get("corpo_antigo", false)) and HeroBody.available():
		var hb := HeroBody.new()
		hb.name = "heroi"
		add_child(hb)
		if hb.build(corpo, entity.def if entity != null else preview_def):
			hero = hb
		else:
			hb.queue_free()
	var real_size := _form in OBJECT_FORMS
	var creature := _form in CreatureBuilder.FORMS
	match _form:
		"armadura": _build_armor_stand(cores)
		"boneco": _build_dummy(cores)
		"artefato": _build_artifact(cores)
		_:
			if real_size:
				_build_object(_form, corpo, cores)
			elif creature:
				CreatureBuilder.build(self, _form, corpo, cores)
			elif hero != null:
				_build_aura()              # o corpo de blocos só é montado se o personagem ficar longe
			else:
				_build_humanoid(cores)
				_old_built = true
	var s := 1.0 if real_size else (float(corpo.get("altura", 1.0)) if creature else float(corpo.get("altura", 1.8)) / 1.8)
	_body_root.scale = Vector3.ONE * s
	_body_scale = s
	baked = BodyBaker.bake(self, _body_root, glow_mats) if bake_body and hero == null else {}
	# Item que já chega marcado (amassado, torto, rachado) aparece assim desde o primeiro quadro.
	if entity != null and entity.memory.has("item_uid") and entity.props != null and Materials.damaged(entity.props):
		set_material_look(Materials.state_of(entity.props))
	# Titã (Etapa 7, TI-03): os pontos fracos brilham no corpo; parte quebrada apaga.
	_weak.clear()
	if entity != null and entity.def.has("tita"):
		var unit := float(corpo.get("altura", 1.8)) / s
		for part in entity.def.tita.get("partes", []):
			var pp: Array = part.get("pos", [0, 0.5, 0])
			var weak := bool(part.get("fraco", false))
			var mk := Style.mesh_node(Style.low_sphere(float(part.get("raio", 0.08)) * unit * (0.55 if weak else 0.3), 7, 4),
				Style.glow_mat(_emit_color if weak else Color(0.75, 0.75, 0.8), 3.5 if weak else 0.6), Vector3(float(pp[0]), float(pp[1]), -float(pp[2]) - 0.09) * unit)
			_body_root.add_child(mk)
			_weak[str(part.id)] = mk
	if entity != null:
		_prev = entity.position
		_yaw = atan2(-entity.facing.x, -entity.facing.z)


func _jn(name: String, parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = name
	n.position = pos
	parent.add_child(n)
	j[name] = n
	return n


func _glow(c: Color, energy: float) -> StandardMaterial3D:
	var m := Style.mat(c, 0.5, 0.0, energy)
	glow_mats.append(m)
	return m


func _build_humanoid(cores: Dictionary) -> void:
	var w := float(corpo.get("largura", 1.0))
	var mus := float(corpo.get("musculatura", 0.5))
	var arm_l := float(corpo.get("bracos", 1.0))
	var leg_l := float(corpo.get("pernas", 1.0))
	var head_s := float(corpo.get("cabeca", 1.0))
	var sh_w := float(corpo.get("ombros", 1.0))
	var hip_w := float(corpo.get("quadril", 1.0))
	var tronco := float(corpo.get("tronco", 1.0))
	var skin := Style.mat(Color.html(str(cores.get("pele", "#c4906c"))), 0.8)
	var cloth := Style.mat(Color.html(str(cores.get("roupa", "#1b1820"))), 0.75)
	var cloth2 := Style.mat(Color.html(str(cores.get("roupa2", "#34303b"))), 0.6, 0.25)
	var detail_c := Color.html(str(cores.get("detalhe", "#d0152d")))
	var detail := Style.mat(detail_c, 0.55, 0.2)
	var hair := Style.mat(Color.html(str(cores.get("cabelo", "#121015"))), 0.9)
	var glow := _glow(_emit_color, 1.2 * float(corpo.get("brilho", 1.0)))
	var th := 1.0 + mus * 0.45
	var hips := _jn("quadril", _body_root, Vector3(0, 0.98 * leg_l, 0))
	hips.add_child(Style.mesh_node(Style.low_box(Vector3(0.34 * w * hip_w, 0.2, 0.21)), cloth))
	hips.add_child(Style.mesh_node(Style.low_box(Vector3(0.37 * w * hip_w, 0.06, 0.23)), detail, Vector3(0, 0.08, 0)))
	var spine := _jn("coluna", hips, Vector3(0, 0.1, 0))
	spine.add_child(Style.mesh_node(Style.low_cyl(0.16 * w * th, 0.14 * w, 0.26, 6), cloth, Vector3(0, 0.12, 0), Vector3(0, PI / 6, 0), Vector3(1.0, 1, 0.7)))
	spine.scale.y = tronco
	var chest := _jn("peito", spine, Vector3(0, 0.24, 0))
	chest.add_child(Style.mesh_node(Style.low_cyl(0.26 * w * th * sh_w, 0.18 * w * th, 0.36, 4), cloth, Vector3(0, 0.16, 0), Vector3(0, PI / 4, 0), Vector3(1.0, 1, 0.62)))
	chest.add_child(Style.mesh_node(Style.low_cyl(0.2 * w * th, 0.15 * w, 0.2, 4), cloth2, Vector3(0, 0.22, -0.06), Vector3(0, PI / 4, 0), Vector3(1.0, 1, 0.5)))
	# Veias de energia no peito (visual das referências).
	chest.add_child(Style.mesh_node(Style.low_prism(Vector3(0.09, 0.14, 0.02)), glow, Vector3(0, 0.2, -0.16), Vector3(PI, 0, 0)))
	chest.add_child(Style.mesh_node(Style.low_box(Vector3(0.015, 0.22, 0.015)), glow, Vector3(0.09 * w, 0.12, -0.15), Vector3(0, 0, 0.35)))
	chest.add_child(Style.mesh_node(Style.low_box(Vector3(0.015, 0.22, 0.015)), glow, Vector3(-0.09 * w, 0.12, -0.15), Vector3(0, 0, -0.35)))
	var neck := _jn("pescoco", chest, Vector3(0, 0.34, 0))
	neck.add_child(Style.mesh_node(Style.low_cyl(0.055, 0.065, 0.1, 6), skin, Vector3(0, 0.03, 0)))
	var head := _jn("cabeca", neck, Vector3(0, 0.08, 0))
	head.scale = Vector3.ONE * head_s
	head.add_child(Style.mesh_node(Style.low_sphere(0.125, 6, 4), skin, Vector3(0, 0.12, 0), Vector3.ZERO, Vector3(0.92, 1.12, 1.0)))
	head.add_child(Style.mesh_node(Style.low_prism(Vector3(0.17, 0.09, 0.17)), skin, Vector3(0, 0.03, -0.015), Vector3(PI, 0, 0)))
	var eye_m := _glow(_emit_color.lightened(0.3), 1.3)
	head.add_child(Style.mesh_node(Style.low_box(Vector3(0.04, 0.014, 0.01)), eye_m, Vector3(0.045, 0.13, -0.118)))
	head.add_child(Style.mesh_node(Style.low_box(Vector3(0.04, 0.014, 0.01)), eye_m, Vector3(-0.045, 0.13, -0.118)))
	# Rosto (Anexo IV §90): sobrancelhas e boca são juntas próprias — as expressões mexem nelas.
	if bool(corpo.get("rosto", true)):
		var brow_m := Style.mat(Color.html(str(cores.get("cabelo", "#121015"))).darkened(0.15), 0.9)
		for side in [1.0, -1.0]:
			var bsfx := "_d" if side > 0 else "_e"
			var br := _jn("sobrancelha" + bsfx, head, Vector3(0.047 * side, 0.158, -0.124))
			br.add_child(Style.mesh_node(Style.low_box(Vector3(0.052, 0.013, 0.012)), brow_m))
		var mouth := _jn("boca", head, Vector3(0, 0.066, -0.117))
		mouth.add_child(Style.mesh_node(Style.low_box(Vector3(0.05, 0.011, 0.012)), Style.mat(Color(0.22, 0.07, 0.08), 0.9)))
	_build_hair(head, hair, str(corpo.get("cabelo", "curto")))
	for side in [1.0, -1.0]:
		var sfx := "_d" if side > 0 else "_e"
		var sh := _jn("ombro" + sfx, chest, Vector3(0.25 * w * sh_w * side * (1.0 + mus * 0.15), 0.27, 0))
		sh.add_child(Style.mesh_node(Style.low_sphere(0.085 * th, 6, 3), cloth, Vector3.ZERO))
		if bool(corpo.get("ombreiras", false)):
			sh.add_child(Style.mesh_node(Style.low_prism(Vector3(0.24, 0.12, 0.2), 0.5), cloth2, Vector3(0.03 * side, 0.07, 0), Vector3(0, 0, -0.35 * side)))
		sh.add_child(Style.mesh_node(Style.low_cyl(0.07 * th, 0.06 * th, 0.3 * arm_l, 6), cloth, Vector3(0, -0.15 * arm_l, 0)))
		var el := _jn("cotovelo" + sfx, sh, Vector3(0, -0.3 * arm_l, 0))
		el.add_child(Style.mesh_node(Style.low_cyl(0.06 * th, 0.05 * th, 0.27 * arm_l, 6), cloth2, Vector3(0, -0.135 * arm_l, 0)))
		el.add_child(Style.mesh_node(Style.low_box(Vector3(0.012, 0.2 * arm_l, 0.012)), glow, Vector3(0.0, -0.13 * arm_l, -0.055 * th)))
		var hand := _jn("mao" + sfx, el, Vector3(0, -0.29 * arm_l, 0))
		hand.add_child(Style.mesh_node(Style.low_box(Vector3(0.085, 0.1, 0.075)), cloth2, Vector3(0, -0.04, 0)))
	for side in [1.0, -1.0]:
		var sfx := "_d" if side > 0 else "_e"
		var hip := _jn("coxa" + sfx, hips, Vector3(0.105 * w * hip_w * side, -0.06, 0))
		hip.add_child(Style.mesh_node(Style.low_cyl(0.09 * th, 0.07 * th, 0.44 * leg_l, 6), cloth, Vector3(0, -0.22 * leg_l, 0)))
		var knee := _jn("joelho" + sfx, hip, Vector3(0, -0.44 * leg_l, 0))
		knee.add_child(Style.mesh_node(Style.low_cyl(0.07 * th, 0.058 * th, 0.42 * leg_l, 6), cloth2, Vector3(0, -0.21 * leg_l, 0)))
		knee.add_child(Style.mesh_node(Style.low_prism(Vector3(0.1, 0.1, 0.06)), detail, Vector3(0, -0.02, -0.06)))
		var foot := _jn("pe" + sfx, knee, Vector3(0, -0.43 * leg_l, 0))
		foot.add_child(Style.mesh_node(Style.low_box(Vector3(0.11, 0.08, 0.24)), cloth2, Vector3(0, -0.01, -0.05)))
	if bool(corpo.get("capa", false)):
		var cape_mat := Style.mat(detail_c.darkened(0.15), 0.8)
		cape_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var parent: Node3D = _jn("capa", chest, Vector3(0, 0.3, 0.13))
		for i in 4:
			var seg := _jn("capa_%d" % i, parent, Vector3(0, 0, 0) if i == 0 else Vector3(0, -0.3, 0))
			var wd := (0.48 + i * 0.07) * w
			seg.add_child(Style.mesh_node(Style.low_box(Vector3(wd, 0.31, 0.025)), cape_mat, Vector3(0, -0.15, 0)))
			if i == 3:
				for k in 3:
					seg.add_child(Style.mesh_node(Style.low_prism(Vector3(wd / 3.0, 0.16, 0.025), 0.5), cape_mat, Vector3((k - 1) * wd / 3.0, -0.38, 0), Vector3(PI, 0, 0)))
			_cape.append(seg)
			parent = seg
	_build_aura()


func _build_hair(head: Node3D, hair: Material, style: String) -> void:
	match style:
		"raspado":
			head.add_child(Style.mesh_node(Style.low_sphere(0.128, 6, 3), hair, Vector3(0, 0.15, 0.01), Vector3.ZERO, Vector3(0.94, 0.8, 1.0)))
		"longo":
			head.add_child(Style.mesh_node(Style.low_sphere(0.135, 6, 3), hair, Vector3(0, 0.17, 0.015), Vector3.ZERO, Vector3(1.0, 0.85, 1.05)))
			head.add_child(Style.mesh_node(Style.low_box(Vector3(0.24, 0.3, 0.06)), hair, Vector3(0, 0.02, 0.1), Vector3(0.12, 0, 0)))
		"coque":
			head.add_child(Style.mesh_node(Style.low_sphere(0.132, 6, 3), hair, Vector3(0, 0.17, 0.012), Vector3.ZERO, Vector3(0.97, 0.82, 1.03)))
			head.add_child(Style.mesh_node(Style.low_sphere(0.06, 5, 3), hair, Vector3(0, 0.27, 0.08)))
		"espetado":
			head.add_child(Style.mesh_node(Style.low_sphere(0.13, 6, 3), hair, Vector3(0, 0.17, 0.012), Vector3.ZERO, Vector3(0.96, 0.82, 1.03)))
			for i in 7:
				var a := -0.9 + i * 0.3
				head.add_child(Style.mesh_node(Style.low_cyl(0.0, 0.05, 0.16, 4), hair, Vector3(sin(a) * 0.08, 0.25 + cos(a * 1.3) * 0.02, 0.05 + absf(a) * 0.02), Vector3(0.7 + absf(a) * 0.2, 0, -a * 0.8)))
		"nenhum":
			pass
		_:
			head.add_child(Style.mesh_node(Style.low_sphere(0.131, 6, 3), hair, Vector3(0, 0.165, 0.012), Vector3.ZERO, Vector3(0.96, 0.8, 1.03)))


func _build_aura() -> void:
	aura = CPUParticles3D.new()
	aura.amount = 48
	aura.lifetime = 0.9
	aura.local_coords = true
	aura.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	aura.emission_box_extents = Vector3(0.35, 0.85, 0.22)
	aura.position = Vector3(0, 1.0, 0)
	aura.direction = Vector3(0, 1, 0)
	aura.spread = 25.0
	aura.gravity = Vector3(0, 2.5, 0)
	aura.initial_velocity_min = 0.4
	aura.initial_velocity_max = 1.4
	aura.scale_amount_min = 0.06
	aura.scale_amount_max = 0.16
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	q.material = Style.particle_mat(_emit_color, 2.0)
	aura.mesh = q
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.2))
	curve.add_point(Vector2(0.3, 1.0))
	curve.add_point(Vector2(1, 0.0))
	aura.scale_amount_curve = curve
	aura.emitting = false
	_body_root.add_child(aura)


func _build_armor_stand(cores: Dictionary) -> void:
	var metal := Style.mat(Color.html(str(cores.get("roupa", "#b07a3a"))), 0.35, 0.8)
	var trim := Style.mat(Color.html(str(cores.get("detalhe", "#ffd27a"))), 0.3, 0.9)
	var glow := _glow(Color.html(str(cores.get("emissao", "#ffb347"))), 2.0)
	var wood := Style.mat(Color("#4a3322"), 0.9)
	_body_root.add_child(Style.mesh_node(Style.low_cyl(0.32, 0.38, 0.1, 6), wood, Vector3(0, 0.05, 0)))
	_body_root.add_child(Style.mesh_node(Style.low_cyl(0.04, 0.04, 1.1, 5), wood, Vector3(0, 0.6, 0)))
	var torso := _jn("peito", _body_root, Vector3(0, 1.1, 0))
	torso.add_child(Style.mesh_node(Style.low_cyl(0.3, 0.22, 0.5, 4), metal, Vector3.ZERO, Vector3(0, PI / 4, 0), Vector3(1, 1, 0.65)))
	torso.add_child(Style.mesh_node(Style.low_prism(Vector3(0.12, 0.16, 0.03)), glow, Vector3(0, 0.05, -0.17), Vector3(PI, 0, 0)))
	for side in [1.0, -1.0]:
		torso.add_child(Style.mesh_node(Style.low_prism(Vector3(0.26, 0.14, 0.22), 0.5), trim, Vector3(0.3 * side, 0.22, 0), Vector3(0, 0, -0.4 * side)))
	var helm := _jn("cabeca", _body_root, Vector3(0, 1.55, 0))
	helm.add_child(Style.mesh_node(Style.low_sphere(0.15, 6, 4), metal, Vector3.ZERO, Vector3.ZERO, Vector3(1, 1.15, 1.05)))
	helm.add_child(Style.mesh_node(Style.low_cyl(0.0, 0.04, 0.22, 4), trim, Vector3(0, 0.2, 0.02)))
	helm.add_child(Style.mesh_node(Style.low_box(Vector3(0.18, 0.025, 0.01)), glow, Vector3(0, 0.01, -0.15)))
	_build_aura()


func _build_dummy(cores: Dictionary) -> void:
	var straw := Style.mat(Color.html(str(cores.get("roupa", "#d8cbb0"))), 0.95)
	var red := Style.mat(Color.html(str(cores.get("roupa2", "#aa3333"))), 0.8)
	var wood := Style.mat(Color("#5a3e28"), 0.9)
	_body_root.add_child(Style.mesh_node(Style.low_cyl(0.06, 0.06, 1.0, 5), wood, Vector3(0, 0.5, 0)))
	var torso := _jn("peito", _body_root, Vector3(0, 1.15, 0))
	torso.add_child(Style.mesh_node(Style.low_cyl(0.22, 0.26, 0.6, 7), straw))
	torso.add_child(Style.mesh_node(Style.low_cyl(0.12, 0.12, 0.02, 7), red, Vector3(0, 0.05, -0.24), Vector3(PI / 2, 0, 0)))
	torso.add_child(Style.mesh_node(Style.low_cyl(0.05, 0.05, 1.0, 5), wood, Vector3(0, 0.18, 0), Vector3(0, 0, PI / 2)))
	var head := _jn("cabeca", _body_root, Vector3(0, 1.6, 0))
	head.add_child(Style.mesh_node(Style.low_sphere(0.15, 6, 4), straw))
	_build_aura()


const OBJECT_FORMS := ["rocha", "caixote", "torre", "espada", "pocao", "cristal", "escudo", "bau", "item", "pecas"]


## Objetos e itens (provisório, cap. 29): formas simples em METROS reais (altura/largura do corpo).
## O estado do material aparece no objeto (Etapa 8, MT-05): lâmina dobrada, peça amassada, rachaduras,
## chamuscado, ferrugem, geada, metal em brasa, gelo derretendo. `states` = {estado: nível 0..1}.
## Chamar com {} devolve o objeto ao normal. Guarda o que mostrou em `material_look` (para teste).
var material_look: Dictionary = {}
var _body_scale := 1.0


func set_material_look(states: Dictionary) -> void:
	if _body_root == null:
		return
	material_look = {}
	_body_root.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * _body_scale), _body_root.position)
	var meshes: Array = _body_root.find_children("*", "MeshInstance3D", true, false)
	if baked.has("mesh_instance") and is_instance_valid(baked.mesh_instance):
		meshes.append(baked.mesh_instance)        # corpo fundido numa malha só (armadura, boneco)
	for mi in meshes:
		(mi as MeshInstance3D).material_overlay = null
		if (mi as MeshInstance3D).has_meta("t0"):
			(mi as MeshInstance3D).transform = (mi as MeshInstance3D).get_meta("t0")      # desfaz a dobra anterior
	if states.is_empty():
		return
	var spec: Dictionary = Materials.states()
	var look := {}
	for e in states:
		var v := str(spec.get(e, {}).get("visual", ""))
		if not v.is_empty():
			look[v] = maxf(float(look.get(v, 0.0)), float(states[e]))
	material_look = look
	# Forma: dobrado (a ponta sai do eixo), amassado (achata e entorta), derretendo (encolhe e escorre).
	var b := Basis.IDENTITY
	if look.has("dobrado"):
		# A peça mais comprida (a lâmina) dobra a partir da ponta que encosta no resto (o cabo): fica
		# torta em relação ao punho, que é como se vê uma espada entortada.
		var longest: MeshInstance3D = null
		var best_len := 0.0
		var centre := Vector3.ZERO
		var count := 0
		for mx in meshes:
			var nm := mx as MeshInstance3D
			if nm == baked.get("mesh_instance", null):
				continue
			var gb: AABB = nm.transform * nm.get_aabb()
			centre += gb.get_center()
			count += 1
			if gb.get_longest_axis_size() > best_len:
				best_len = gb.get_longest_axis_size()
				longest = nm
		if longest != null and count > 1:
			centre /= float(count)
			if not longest.has_meta("t0"):
				longest.set_meta("t0", longest.transform)
			var t0: Transform3D = longest.get_meta("t0")
			var lb: AABB = t0 * longest.get_aabb()
			var axis := Vector3.ZERO
			axis[lb.get_longest_axis_index()] = 1.0
			var end_a := lb.get_center() - axis * best_len * 0.5
			var end_b := lb.get_center() + axis * best_len * 0.5
			var pivot := end_a if end_a.distance_to(centre) < end_b.distance_to(centre) else end_b
			var perp := Vector3.UP if absf(axis.y) < 0.5 else Vector3.RIGHT
			var bend := Transform3D(Basis(perp, float(look.dobrado) * 0.85), Vector3.ZERO)
			longest.transform = Transform3D(Basis.IDENTITY, pivot) * bend * Transform3D(Basis.IDENTITY, -pivot) * t0
		else:
			var k := float(look.dobrado) * 0.55
			b = Basis(Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(k, k * 0.35, 1.0)) * b
	if look.has("amassado"):
		var a := float(look.amassado)
		b = Basis(Vector3(1.0 - 0.14 * a, 0.06 * a, 0), Vector3(-0.09 * a, 1.0 - 0.08 * a, 0.05 * a), Vector3(0, 0, 1.0 + 0.05 * a)) * b
	if look.has("derretendo"):
		var m := float(look.derretendo)
		b = Basis(Vector3(1.0 + 0.3 * m, 0, 0), Vector3(0, 1.0 - 0.6 * m, 0), Vector3(0, 0, 1.0 + 0.3 * m)) * b
	_body_root.transform = Transform3D(b.scaled(Vector3.ONE * _body_scale), _body_root.position)
	# Marcas por cima da própria superfície (um material sobreposto): cor (chamuscado, ferrugem, geada,
	# em brasa), rachaduras/rasgos e covas de amassado. Seguem a forma da peça, qualquer que seja.
	var tint := Color(0, 0, 0, 0)
	var glow := Color(0, 0, 0)
	if look.has("chamuscado"):
		tint = Color(0.05, 0.04, 0.03, 0.75 * float(look.chamuscado))
	elif look.has("ferrugem"):
		tint = Color(0.55, 0.25, 0.08, 0.7 * float(look.ferrugem))
	elif look.has("geada"):
		tint = Color(0.85, 0.93, 1.0, 0.55 * float(look.geada))
	if look.has("incandescente"):
		tint = Color(1.0, 0.35, 0.05, 0.5 * float(look.incandescente))
		glow = Color(1.0, 0.4, 0.1) * 2.0 * float(look.incandescente)
	var lines := maxf(float(look.get("rachaduras", 0.0)), float(look.get("rasgos", 0.0)))
	var dents := float(look.get("amassado", 0.0))
	if tint.a <= 0.01 and lines <= 0.01 and dents <= 0.01:
		return
	for mi2 in meshes:
		var node := mi2 as MeshInstance3D
		var om := ShaderMaterial.new()
		om.shader = _marks_shader()
		om.set_shader_parameter("tint", tint)
		om.set_shader_parameter("glow", Vector3(glow.r, glow.g, glow.b))
		om.set_shader_parameter("cracks", lines)
		om.set_shader_parameter("dents", dents)
		om.set_shader_parameter("grain", 4.0 / maxf(0.12, node.get_aabb().get_longest_axis_size()))
		node.material_overlay = om
	if lines > 0.01:
		material_look["riscos"] = lines
	if dents > 0.01:
		material_look["covas"] = dents


static var _marks: Shader = null


## Rachaduras (bordas de células), covas (manchas escuras) e cor por cima, no espaço da própria peça.
static func _marks_shader() -> Shader:
	if _marks == null:
		_marks = Shader.new()
		_marks.code = """shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, cull_back;
uniform vec4 tint : source_color = vec4(0.0);
uniform vec3 glow = vec3(0.0);
uniform float cracks = 0.0;
uniform float dents = 0.0;
uniform float grain = 6.0;
varying vec3 lp;
void vertex() { lp = VERTEX; }
vec3 h3(vec3 p) {
	p = vec3(dot(p, vec3(127.1, 311.7, 74.7)), dot(p, vec3(269.5, 183.3, 246.1)), dot(p, vec3(113.5, 271.9, 124.6)));
	return fract(sin(p) * 43758.5453);
}
vec3 cells(vec3 x) {
	vec3 p = floor(x);
	vec3 f = fract(x);
	float f1 = 8.0;
	float f2 = 8.0;
	float id = 0.0;
	for (int k = -1; k <= 1; k++) for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
		vec3 g = vec3(float(i), float(j), float(k));
		vec3 o = h3(p + g);
		vec3 r = g + o - f;
		float d = dot(r, r);
		if (d < f1) { f2 = f1; f1 = d; id = o.x; } else if (d < f2) { f2 = d; }
	}
	return vec3(sqrt(f1), sqrt(f2), id);
}
void fragment() {
	float mark = 0.0;
	if (cracks > 0.0) {
		vec3 c = cells(lp * grain * mix(0.8, 1.6, cracks));
		float line = 1.0 - smoothstep(0.0, 0.03 + 0.07 * cracks, c.y - c.x);
		mark = max(mark, line * smoothstep(0.0, 0.25, cracks));
	}
	if (dents > 0.0) {
		vec3 d = cells(lp * grain * 0.9 + vec3(7.3));
		float spot = (1.0 - smoothstep(0.12, 0.42 + 0.2 * dents, d.x)) * step(d.z, 0.25 + 0.6 * dents);
		mark = max(mark, spot * 0.8 * smoothstep(0.0, 0.2, dents));
	}
	vec3 col = mix(tint.rgb, vec3(0.03, 0.028, 0.025), mark);
	ALBEDO = col + glow * (1.0 - mark);
	ALPHA = max(tint.a, mark * 0.9);
}
"""
	return _marks


func _build_object(form: String, corpo: Dictionary, cores: Dictionary) -> void:
	var h := float(corpo.get("altura", 0.5))
	var wd := float(corpo.get("largura", 0.5))
	var main := Style.mat(Color.html(str(cores.get("roupa", "#8a8a8a"))), 0.8)
	var metal := Style.mat(Color.html(str(cores.get("roupa", "#b8bcc4"))), 0.35, 0.8)
	var detail := Style.mat(Color.html(str(cores.get("detalhe", "#5a3a22"))), 0.7)
	var glow_c := Color.html(str(cores.get("emissao", cores.get("detalhe", "#ffffff"))))
	match form:
		"pecas":
			# Montado na Oficina de Objetos (mesma função que a oficina usa para desenhar).
			PieceBuilder.build(_body_root, corpo.get("pecas", []))
		"rocha":
			_body_root.add_child(Style.mesh_node(Style.low_sphere(0.5, 6, 4), main, Vector3(0, h * 0.45, 0), Vector3(0.3, 0.7, 0.1), Vector3(wd, h * 0.9, wd * 0.9)))
		"caixote":
			_body_root.add_child(Style.mesh_node(Style.low_box(Vector3(wd, h, wd)), main, Vector3(0, h * 0.5, 0)))
			for y in [0.08, h - 0.08]:
				_body_root.add_child(Style.mesh_node(Style.low_box(Vector3(wd * 1.02, 0.08, wd * 1.02)), detail, Vector3(0, y, 0)))
		"torre":
			_body_root.add_child(Style.mesh_node(Style.low_cyl(wd * 0.35, wd * 0.5, h * 0.8, 6), main, Vector3(0, h * 0.4, 0)))
			_body_root.add_child(Style.mesh_node(Style.low_sphere(wd * 0.3, 5, 3), _glow(glow_c, 3.0), Vector3(0, h * 0.9, 0)))
		"espada":
			var g := Node3D.new()
			g.position = Vector3(0, 0.05, 0)
			g.rotation = Vector3(0, 0.6, 0)
			g.add_child(Style.mesh_node(Style.low_box(Vector3(0.07, 0.015, wd * 0.72)), metal, Vector3(0, 0, -wd * 0.12)))
			g.add_child(Style.mesh_node(Style.low_box(Vector3(0.26, 0.04, 0.05)), detail, Vector3(0, 0, wd * 0.25)))
			g.add_child(Style.mesh_node(Style.low_cyl(0.022, 0.022, wd * 0.2, 6), detail, Vector3(0, 0, wd * 0.36), Vector3(PI / 2, 0, 0)))
			if cores.has("emissao"):
				g.add_child(Style.mesh_node(Style.low_box(Vector3(0.02, 0.02, wd * 0.6)), _glow(glow_c, 2.5), Vector3(0, 0.012, -wd * 0.12)))
			_body_root.add_child(g)
			grip = g.transform * Vector3(0, 0, wd * 0.34)
			grip_dir = (g.basis * Vector3(0, 0, -1)).normalized()
		"pocao":
			_body_root.add_child(Style.mesh_node(Style.low_cyl(wd * 0.45, wd * 0.5, h * 0.65, 8), Style.glow_mat(glow_c, 1.8, 0.85), Vector3(0, h * 0.33, 0)))
			_body_root.add_child(Style.mesh_node(Style.low_cyl(wd * 0.18, wd * 0.2, h * 0.25, 6), main, Vector3(0, h * 0.78, 0)))
			_body_root.add_child(Style.mesh_node(Style.low_cyl(wd * 0.2, wd * 0.2, h * 0.08, 6), detail, Vector3(0, h * 0.94, 0)))
		"cristal":
			_body_root.add_child(Style.mesh_node(Style.low_sphere(0.5, 4, 3), _glow(glow_c, 3.0), Vector3(0, h * 0.5, 0), Vector3(0, 0.4, 0), Vector3(wd, h, wd)))
			var l := OmniLight3D.new()
			l.light_color = glow_c
			l.light_energy = 0.8
			l.omni_range = 3.0
			l.position = Vector3(0, h * 0.5, 0)
			_body_root.add_child(l)
		"escudo":
			_body_root.add_child(Style.mesh_node(Style.low_cyl(wd * 0.5, wd * 0.5, 0.06, 10), main, Vector3(0, wd * 0.5, 0), Vector3(PI / 2, 0, 0)))
			_body_root.add_child(Style.mesh_node(Style.low_cyl(wd * 0.14, wd * 0.14, 0.09, 8), metal, Vector3(0, wd * 0.5, 0.02), Vector3(PI / 2, 0, 0)))
		"bau":
			_body_root.add_child(Style.mesh_node(Style.low_box(Vector3(wd, h * 0.7, wd * 0.6)), main, Vector3(0, h * 0.35, 0)))
			_body_root.add_child(Style.mesh_node(Style.low_box(Vector3(wd * 1.02, h * 0.3, wd * 0.62)), detail, Vector3(0, h * 0.85, 0)))
		_:
			_body_root.add_child(Style.mesh_node(Style.low_box(Vector3(wd, h, wd)), main, Vector3(0, h * 0.5, 0)))


func _build_artifact(cores: Dictionary) -> void:
	var c := Color.html(str(cores.get("emissao", "#ffd27a")))
	var stone := Style.mat(Color.html(str(cores.get("roupa", "#2a2630"))), 0.8)
	_body_root.add_child(Style.mesh_node(Style.low_cyl(0.45, 0.6, 0.35, 6), stone, Vector3(0, 0.17, 0)))
	var core := _jn("peito", _body_root, Vector3(0, 1.1, 0))
	core.add_child(Style.mesh_node(Style.low_sphere(0.28, 5, 3), _glow(c, 3.0), Vector3.ZERO, Vector3.ZERO, Vector3(0.8, 1.3, 0.8)))
	for i in 2:
		var ring := Style.mesh_node(Style.low_cyl(0.55 + i * 0.12, 0.55 + i * 0.12, 0.03, 10), _glow(c.lightened(0.2), 1.5), Vector3.ZERO, Vector3(0.4 + i, i * 1.2, 0))
		core.add_child(ring)
	var light := OmniLight3D.new()
	light.light_color = c
	light.light_energy = 1.5
	light.omni_range = 5.0
	core.add_child(light)
	_build_aura()


## Junta nomeada (mesmos nomes do futuro esqueleto) para anexar efeitos/armas.
func get_socket(name: String) -> Node3D:
	var map := {"mao_d": "mao_d", "mao_e": "mao_e", "peito": "peito", "cabeca": "cabeca"}
	return j.get(map.get(name, name), self)


# ------------------------------------------------------------------ animação

func _process(delta: float) -> void:
	_animate_all(delta)
	if not baked.is_empty():
		BodyBaker.sync(baked)
		(baked.material as ShaderMaterial).set_shader_parameter("glow", _glow_now)


func _animate_all(delta: float) -> void:
	_t += delta
	if e == null:
		_animate_preview(delta)
		return
	var pos := e.position
	if is_inside_tree():
		global_position = pos
	else:
		position = pos
	var target_yaw := atan2(-e.facing.x, -e.facing.z)
	_yaw = lerp_angle(_yaw, target_yaw, clampf(delta * 18.0, 0.0, 1.0))
	rotation.y = _yaw
	var hv := Vector3(e.velocity.x, 0, e.velocity.z)
	var vmax := maxf(e.props.num("velocidade", 6.0), 0.1)
	_spd_s = lerpf(_spd_s, hv.length() / vmax, clampf(delta * 10.0, 0.0, 1.0))
	phase += hv.length() * delta / (0.95 * float(corpo.get("altura", 1.8)) / 1.8) * PI * 0.55
	_prev = pos
	# Brilho e aura acompanham o revestimento / canal.
	var coat := e.props.num("revestimento") if e.props.has("revestimento") else 0.0
	var pw := e.power()
	var channel := pw != null and not pw.channel.is_empty()
	var g := 1.0 + coat / 40.0 + (0.8 if channel else 0.0)
	if e.state == "morto":
		g = 0.1
	_glow_now = lerpf(_glow_now, g, clampf(delta * 6.0, 0.0, 1.0))
	for m in glow_mats:
		m.emission_energy_multiplier = _glow_now
	if not _weak.is_empty():
		var tp: Dictionary = e.memory.get("tita_partes", {})
		for wid in _weak:
			(_weak[wid] as Node3D).visible = float(tp.get(wid, 1.0)) > 0.0 and e.state != "morto"
	if aura:
		aura.emitting = coat > 2.0 or (channel and pw.active_verb == "revestir")
	match _form:
		"humanoide":
			if hero != null:
				_lod(delta)
			if hero != null and not _far:
				_animate_hero(delta)
			else:
				_animate_humanoid(delta)
		"quadrupede", "alado", "serpente", "multipede", "amorfo":
			var stp := 1.0 - e.strike_timer / CombatResolver.STRIKE_TIME if e.strike_timer > 0.0 else 0.0
			CreatureBuilder.animate(self, _form, delta, {"t": _t, "phase": phase, "spd": _spd_s, "strike": stp,
				"golpe": str(e.memory.get("ultimo_golpe", "")), "down": e.state != "ativo", "flying": e.flying})
		"artefato":
			if j.has("peito"):
				j.peito.rotation.y += delta * 1.4
				j.peito.position.y = 1.1 + sin(_t * 2.0) * 0.08
				visible = e.state != "morto"
		_:
			var down := e.state == "morto"
			_body_root.rotation.z = lerpf(_body_root.rotation.z, 1.4 if down else (sin(_t * 30.0) * 0.06 * e.hurt_timer * 4.0), clampf(delta * 6.0, 0.0, 1.0))


# ------------------------------------------------------------------ corpo feito por artista

## Longe da câmera o personagem troca para o corpo leve (o de blocos, uma malha só): um personagem
## vestido passa de 25 mil triângulos, e uma multidão deles pesa.
func _lod(delta: float) -> void:
	_lod_t -= delta
	if _lod_t > 0.0:
		return
	_lod_t = 0.4
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var far := cam != null and cam.global_position.distance_to(global_position) > LOD_LONGE * maxf(1.0, e.height / 1.8)
	set_far(far)


## Troca entre o corpo novo e o leve (quem mede a distância é `_lod`).
func set_far(far: bool) -> void:
	if far == _far or hero == null:
		return
	_far = far
	if far and not _old_built:
		_old_built = true
		_build_humanoid(corpo.get("cores", {}))
		_body_root.scale = Vector3.ONE * float(corpo.get("altura", 1.8)) / 1.8
		baked = BodyBaker.bake(self, _body_root, glow_mats) if bake_body else {}
	hero.visible = not far
	if hero.player != null:
		hero.player.active = not far
	_body_root.visible = far or baked.is_empty()
	if not baked.is_empty():
		(baked.mesh_instance as Node3D).visible = far
	for wid in _weak:
		(_weak[wid] as Node3D).visible = true


## Poses e gestos do Cinema no corpo novo: a animação da biblioteca que mais se parece com cada um.
const POSES_HEROI := {"sentar": "Sitting_Idle", "ajoelhar": "Fixing_Kneeling", "bracos_cruzados": "Idle_FoldArms", "apontar": "Pistol_Aim_Neutral",
	"acenar": "Yes", "punho_erguido": "Spell_Simple_Idle", "maos_na_cabeca": "Hit_Head", "heroica": "Idle_FoldArms", "reverencia": "Interact", "guarda": "Sword_Block"}

var _worn: Dictionary = {}             # o que está equipado agora: chave -> {regioes, cor, detalhe, t}
var _worn_sig := ""


## Quem desenha os itens avisa, a cada quadro, o que este personagem veste. No corpo novo o
## equipamento aparece como peça do traje (ombreira, capuz) e tinge a região que cobre — some
## quando é tirado. Devolve verdadeiro se o corpo novo cuidou disso (não precisa da cópia do item).
func wear(key: String, regioes: Array, cores: Dictionary) -> bool:
	if hero == null or _far:
		return false
	_worn[key] = {"regioes": regioes.duplicate(), "cor": str(cores.get("roupa", "#6a6a72")), "detalhe": str(cores.get("detalhe", cores.get("roupa", "#9a9aa2"))), "t": _t}
	return true


func _sync_worn_look() -> void:
	for k in _worn.keys():
		if _t - float(_worn[k].t) > 0.5:
			_worn.erase(k)
	var keys: Array = _worn.keys()
	keys.sort()
	var sig := ",".join(PackedStringArray(keys))
	if sig == _worn_sig:
		return
	_worn_sig = sig
	var c2 := corpo.duplicate(true)
	var traje: Dictionary = (c2.get("traje", {}) as Dictionary).duplicate()
	var por: Dictionary = (c2.get("cores_peca", {}) as Dictionary).duplicate(true)
	for k in keys:
		var w: Dictionary = _worn[k]
		var base := Color.html(str(w.cor))
		var look := {"tecido": HeroBody.sober(base, 0.32, 0.5).to_html(false), "couro": HeroBody.sober(base, 0.40, 0.5).to_html(false), "metal": HeroBody.sober(Color.html(str(w.detalhe)), 0.6, 0.42).to_html(false)}
		for r in w.regioes:
			match str(r):
				"cabeca":
					traje.capuz = true
					por["capuz"] = look
				"tronco", "ombros", "costas":
					traje.ombreira = true
					traje.tronco = "ranger"
					por["tronco"] = look
					por["ombreira"] = look
				"bracos", "maos":
					traje.bracos = "ranger"
					por["bracos"] = look
				"pernas":
					por["pernas"] = look
				"pes":
					traje.pes = "ranger"
					por["pes"] = look
	c2.traje = traje
	c2.cores_peca = por
	var was := hero.current()
	hero.build(c2, e.def if e != null else {})
	hero.play(was if not was.is_empty() else "Idle")


const GOLPES_MAO := ["Punch_Jab", "Punch_Cross", "Melee_Hook"]
const GOLPES_ARMA := ["Sword_Regular_A", "Sword_Regular_B", "Sword_Regular_C"]


## Escolhe a animação pelo estado real do personagem (a simulação manda; aqui só se mostra).
func _animate_hero(delta: float) -> void:
	var down := not e.is_active()
	var hv := Vector2(e.velocity.x, e.velocity.z).length()
	var air := not e.on_ground and e.position.y > 0.05
	var pw := e.power()
	var channel := pw != null and not pw.channel.is_empty()
	var tilt := 0.0
	# Golpe: começa junto com o golpe da simulação e dura o mesmo tempo.
	if e.strike_timer > _strike_prev + 0.01 and not down:
		var set: Array = GOLPES_ARMA if armed else GOLPES_MAO
		var nm := str(set[e.strike_combo % set.size()])
		if hero.has(nm):
			hero.restart(nm, clampf(hero.player.get_animation(nm).length / (CombatResolver.STRIKE_TIME * 1.9), 0.8, 3.5))
	_strike_prev = e.strike_timer
	var pose := str(POSES_HEROI.get(str(e.memory.get("cinema_pose", "")), ""))
	_sync_worn_look()
	if down:
		hero.play("Death01")
	elif not pose.is_empty() and hero.has(pose) and e.strike_timer <= 0.0:
		hero.play(pose)
	elif e.strike_timer > 0.0 or (hero.current() in GOLPES_ARMA + GOLPES_MAO and hero.player.is_playing()):
		pass
	elif e.hurt_timer > 0.1:
		hero.play("Hit_Chest", 1.4, 0.05)
	elif e.dash_timer > 0.0:
		hero.play("Roll", 1.6, 0.05)
	elif e.flying:
		# Voo: pairando fica em pé, solto; em velocidade o corpo deita e vai de braços à frente.
		if Vector3(e.velocity.x, 0.0, e.velocity.z).length() > 4.0:
			hero.play("Swim_Fwd", 0.45, 0.25)
		else:
			hero.play("Swim_Idle", 0.6, 0.25)
	elif air:
		hero.play("Jump")
	elif channel:
		hero.play("Spell_Simple_Idle")
	elif hv > 0.35:
		if hv < 2.4:
			hero.play("Walk")
			hero.player.speed_scale = clampf(hv / 1.45, 0.5, 1.8)
		elif hv < 7.5:
			hero.play("Jog_Fwd")
			hero.player.speed_scale = clampf(hv / 4.2, 0.7, 1.7)
		else:
			hero.play("Sprint")
			hero.player.speed_scale = clampf(hv / 8.0, 0.8, 1.8)
	else:
		hero.play("Idle_Talking" if bool(e.memory.get("conversando", false)) else ("Sword_Idle" if armed else "Idle"))
	# Voando para a frente o corpo deita no ar (pose de herói).
	hero.rotation.x = lerp_angle(hero.rotation.x, tilt, clampf(delta * 6.0, 0.0, 1.0))
	# Rosto.
	var heard: Dictionary = e.memory.get("ouviu", {})
	if not heard.is_empty() and float(heard.get("t", -1.0)) > _startle_seen:
		_startle_seen = float(heard.get("t", -1.0))
		if float(heard.get("nivel", 0.0)) > SoundWorld.LOUD_DB:
			_startle = 1.2
	_startle = maxf(_startle - delta, 0.0)
	expression = preview_expression if not preview_expression.is_empty() else expression_for(e, _startle > 0.0)
	var x: Dictionary = EXPRESSOES.get(expression, EXPRESSOES.neutra)
	hero.set_expression(float(x.giro), float(x.alt), 1.0 + (float(x.boca_a) - 1.0) * 0.08 - maxf(0.0, float(x.giro)) * 0.35, false, delta * 10.0)


func _rx(name: String, v: float, k: float, delta: float) -> void:
	if j.has(name):
		j[name].rotation.x = lerpf(j[name].rotation.x, v, clampf(delta * k, 0.0, 1.0))


func _rz(name: String, v: float, k: float, delta: float) -> void:
	if j.has(name):
		j[name].rotation.z = lerpf(j[name].rotation.z, v, clampf(delta * k, 0.0, 1.0))


func _ry(name: String, v: float, k: float, delta: float) -> void:
	if j.has(name):
		j[name].rotation.y = lerpf(j[name].rotation.y, v, clampf(delta * k, 0.0, 1.0))


## A expressão que o estado real do personagem pede (§90: o medo aparece no rosto e na postura).
## `startled`: ouviu algo forte há pouco.
static func expression_for(ent: EntityState, startled: bool = false) -> String:
	if ent == null:
		return "neutra"
	if str(ent.memory.get("emocao", "")) in EXPRESSOES:
		return str(ent.memory.emocao)                # um acontecimento/fala pode impor
	if ent.state == "morto":
		return "neutra"
	if not ent.is_active() or ent.hurt_timer > 0.0:
		return "dor"
	var frac := 1.0
	if ent.props.has("integridade"):
		frac = ent.props.num("integridade") / maxf(ent.props.max_value("integridade"), 1.0)
	var beh := str(ent.ai_state.get("comportamento", ""))
	if beh in ["fugir", "abrigar", "abrigado", "pedir_ajuda"]:
		return "pavor" if frac < 0.3 else "medo"
	if startled:
		return "surpresa"
	var pw := ent.power()
	if pw != null and (not pw.channel.is_empty() or (pw.held_mass != null and not pw.held_mass.removed)):
		return "determinacao"
	if ent.strike_timer > 0.0:
		return "raiva"
	if not (ent.ai_state.get("plano", {}) as Dictionary).is_empty():
		return "concentracao" if frac > 0.4 else "medo"
	var act := str(ent.life.get("atividade", {}).get("tipo", "")) if not ent.life.is_empty() else ""
	if act in ["treinar", "treinar_mestre"]:
		return "concentracao"
	if frac < 0.3:
		return "tristeza"
	if "heroi" in ent.tags and frac > 0.8:
		return "confianca"
	return "neutra"


func _apply_expression(delta: float) -> void:
	var heard: Dictionary = e.memory.get("ouviu", {}) if e != null else {}
	if not heard.is_empty() and float(heard.get("t", -1.0)) > _startle_seen:
		_startle_seen = float(heard.get("t", -1.0))
		if float(heard.get("nivel", 0.0)) > SoundWorld.LOUD_DB:
			_startle = 1.2
	_startle = maxf(_startle - delta, 0.0)
	expression = preview_expression if not preview_expression.is_empty() else expression_for(e, _startle > 0.0)
	var x: Dictionary = EXPRESSOES.get(expression, EXPRESSOES.neutra)
	var k := clampf(delta * 10.0, 0.0, 1.0)
	for side in [1.0, -1.0]:
		var nm := "sobrancelha_d" if side > 0 else "sobrancelha_e"
		if j.has(nm):
			var b: Node3D = j[nm]
			b.rotation.z = lerpf(b.rotation.z, float(x.giro) * side, k)
			b.position.y = lerpf(b.position.y, 0.158 + float(x.alt), k)
	if j.has("boca"):
		var m: Node3D = j.boca
		m.scale = m.scale.lerp(Vector3(float(x.boca_l), float(x.boca_a), 1.0), k)


func _animate_humanoid(delta: float) -> void:
	_apply_expression(delta)
	var down := not e.is_active()
	lie = lerpf(lie, 1.0 if down else 0.0, clampf(delta * (5.0 if down else 3.0), 0.0, 1.0))
	_body_root.position = Vector3(0, lie * 0.22, lie * 0.55)
	var spd := clampf(_spd_s, 0.0, 1.8)
	var sw := sin(phase)
	var air := not e.on_ground and e.position.y > 0.05
	var k := 14.0
	# Pernas
	var thigh := sw * 0.75 * minf(spd, 1.4)
	var thigh_l := -thigh
	var knee_r := -maxf(0.0, -sin(phase + 0.6)) * 1.1 * minf(spd, 1.4)
	var knee_l := -maxf(0.0, sin(phase + 0.6)) * 1.1 * minf(spd, 1.4)
	if air:
		thigh = 0.55
		thigh_l = 0.2
		knee_r = -0.9
		knee_l = -0.5
	# Pouso: depois de uma queda forte, os joelhos dobram um instante.
	if _was_air and not air and _fall_v > 6.0:
		_land = clampf(_fall_v / 20.0, 0.2, 0.45)
	_was_air = air
	_fall_v = maxf(-e.velocity.y, 0.0) if air else 0.0
	_land = maxf(_land - delta, 0.0)
	if _land > 0.0 and not e.flying:
		thigh = 0.9
		thigh_l = 0.9
		knee_r = -1.5
		knee_l = -1.5
	# Tronco
	var lean := -0.12 * minf(spd, 1.6) - (0.25 if e.dash_timer > 0.0 else 0.0)
	lean += e.hurt_timer * 1.2
	lean += float((EXPRESSOES.get(expression, EXPRESSOES.neutra) as Dictionary).postura)
	var breathe := sin(_t * 2.1) * 0.012 if spd < 0.1 else 0.0
	# Braços
	var arm_r := -sw * 0.55 * minf(spd, 1.4)
	var arm_l := sw * 0.55 * minf(spd, 1.4)
	var el_r := -0.25 - 0.4 * minf(spd, 1.0)
	var el_l := -0.25 - 0.4 * minf(spd, 1.0)
	var twist := 0.0
	var arm_r_z := 0.08
	var arm_l_z := -0.08
	var pw := e.power()
	var holding := pw != null and pw.held_mass != null and not pw.held_mass.removed
	var channel := pw != null and not pw.channel.is_empty()
	if holding or (channel and pw.active_verb != "revestir"):
		arm_r = 1.35
		el_r = -0.2
		arm_l = 0.6
		el_l = -1.2
		twist = -0.25
	elif channel and pw.active_verb == "revestir":
		arm_r = 0.35
		arm_l = 0.35
		el_r = -1.9
		el_l = -1.9
		arm_r_z = 0.35
		arm_l_z = -0.35
		lean -= 0.1
	# Golpes (combo: direto, cruzado, chute)
	if e.strike_timer > 0.0:
		var p := 1.0 - e.strike_timer / CombatResolver.STRIKE_TIME
		var ext := clampf((p - 0.12) / 0.2, 0.0, 1.0) * (1.0 - clampf((p - 0.55) / 0.45, 0.0, 1.0))
		var wind := clampf(p / 0.15, 0.0, 1.0) * (1.0 - ext)
		match e.strike_combo:
			0:
				arm_r = lerpf(0.4, 1.6, ext) - wind * 0.4
				el_r = lerpf(-1.7, -0.05, ext)
				twist = lerpf(0.25, -0.45, ext)
			1:
				arm_l = lerpf(0.4, 1.6, ext) - wind * 0.4
				el_l = lerpf(-1.7, -0.05, ext)
				twist = lerpf(-0.25, 0.45, ext)
			2:
				thigh = lerpf(-0.3, 1.5, ext)
				knee_r = lerpf(-1.4, -0.05, ext)
				lean += 0.25 * ext
				arm_r = -0.4
				arm_l = 0.5
	# Voo (§92): rápido, o corpo deita na direção do voo com os braços à frente; parado no ar, de pé
	# com as pernas soltas, balançando de leve.
	var fly_pitch := 0.0
	if e.flying:
		var fv := e.velocity.length()
		var fast := clampf((fv - 4.0) / 26.0, 0.0, 1.0)
		fly_pitch = -fast * 1.25
		thigh = lerpf(0.25, 0.05, fast)
		thigh_l = lerpf(-0.1, 0.02, fast)
		knee_r = lerpf(-0.5, -0.05, fast)
		knee_l = lerpf(-0.3, -0.05, fast)
		if not holding and not channel and e.strike_timer <= 0.0:
			arm_r = lerpf(0.25, 2.9, fast)
			arm_l = lerpf(0.25, 2.9 if fast > 0.6 else 0.3, fast)
			el_r = lerpf(-0.4, -0.05, fast)
			el_l = lerpf(-0.4, -0.05, fast)
			arm_r_z = lerpf(0.3, 0.05, fast)
			arm_l_z = lerpf(-0.3, -0.05, fast)
		lean = lerpf(lean, 0.0, fast)
		if fast < 0.2:
			_body_root.position.y += sin(_t * 2.2) * 0.04
	_body_root.rotation.x = lerpf(_body_root.rotation.x, lie * 1.45 + fly_pitch, clampf(delta * 5.0, 0.0, 1.0)) if not down else lie * 1.45
	# Pose ou gesto de direção (Cinema): vence o procedural nas juntas que ela define.
	var hip_drop := 0.0
	var pz: Dictionary = POSES_CORPO.get(str(e.memory.get("cinema_pose", "")), {}) if not down else {}
	if not pz.is_empty():
		thigh = float(pz.get("coxa_d", thigh))
		thigh_l = float(pz.get("coxa_e", thigh_l))
		knee_r = float(pz.get("joelho_d", knee_r))
		knee_l = float(pz.get("joelho_e", knee_l))
		arm_r = float(pz.get("ombro_d", arm_r))
		arm_l = float(pz.get("ombro_e", arm_l))
		arm_r_z = float(pz.get("ombro_d_z", arm_r_z))
		arm_l_z = float(pz.get("ombro_e_z", arm_l_z))
		el_r = float(pz.get("cotovelo_d", el_r))
		el_l = float(pz.get("cotovelo_e", el_l))
		lean = float(pz.get("coluna", lean))
		hip_drop = float(pz.get("quadril", 0.0))
		if pz.has("aceno"):
			el_r += sin(_t * 9.0) * 0.45
	_hip_drop = lerpf(_hip_drop, hip_drop, clampf(delta * 8.0, 0.0, 1.0))
	_rx("coxa_d", thigh, k, delta)
	_rx("coxa_e", thigh_l, k, delta)
	_rx("joelho_d", knee_r, k, delta)
	_rx("joelho_e", knee_l, k, delta)
	_rx("coluna", lean, 10.0, delta)
	_ry("coluna", twist, 12.0, delta)
	_rx("ombro_d", arm_r, 16.0, delta)
	_rx("ombro_e", arm_l, 16.0, delta)
	_rz("ombro_d", arm_r_z, 10.0, delta)
	_rz("ombro_e", arm_l_z, 10.0, delta)
	_rx("cotovelo_d", el_r, 16.0, delta)
	_rx("cotovelo_e", el_l, 16.0, delta)
	if j.has("peito"):
		j.peito.scale = Vector3(1.0, 1.0 + breathe, 1.0 + breathe)
	if j.has("quadril"):
		j.quadril.position.y = 0.98 * float(corpo.get("pernas", 1.0)) - absf(sin(phase)) * 0.03 * minf(spd, 1.4) - _land * 0.5 - _hip_drop
	# Capa: balança com a velocidade e o vento.
	for i in _cape.size():
		var a := 0.12 + minf(spd, 1.6) * (0.45 + i * 0.12) + sin(_t * 3.0 + i) * 0.05 + (0.6 if air else 0.0)
		# Rotação negativa em X leva a ponta da capa para trás (+Z local).
		_cape[i].rotation.x = lerpf(_cape[i].rotation.x, -(a if i == 0 else a * 0.35), clampf(delta * 6.0, 0.0, 1.0))


## Pose de vitrine nas Forjas (sem simulação).
func _animate_preview(delta: float) -> void:
	if hero != null:
		# Vitrine das Forjas: parado respirando, ou a sequência de golpes.
		if preview_pose == "acao":
			var seq := ["Sword_Regular_A", "Sword_Regular_B", "Sword_Regular_C", "Punch_Jab", "Punch_Cross"]
			if not hero.player.is_playing() or not hero.current() in seq:
				hero.restart(str(seq[int(_t / 1.2) % seq.size()]))
		else:
			hero.play(preview_pose if hero.has(preview_pose) else "Idle")
		var px: Dictionary = EXPRESSOES.get(preview_expression if not preview_expression.is_empty() else "neutra", EXPRESSOES.neutra)
		hero.set_expression(float(px.giro), float(px.alt), 1.0 + (float(px.boca_a) - 1.0) * 0.08 - maxf(0.0, float(px.giro)) * 0.35, false, delta * 10.0)
		return
	if _form in CreatureBuilder.FORMS:
		phase += delta * (4.0 if preview_pose == "acao" else 0.0)
		var stp := fmod(_t, 1.6) / 0.5 if preview_pose == "acao" and fmod(_t, 1.6) < 0.5 else 0.0
		var gs: Array = Species.strikes(_form)
		var g := str(gs[int(_t / 1.6) % gs.size()].get("id", "")) if not gs.is_empty() else ""
		CreatureBuilder.animate(self, _form, delta, {"t": _t, "phase": phase, "spd": 0.6 if preview_pose == "acao" else 0.0, "strike": stp, "golpe": g})
		return
	if j.has("boca"):
		_apply_expression(delta)
	var breathe := sin(_t * 2.0) * 0.015
	if j.has("peito"):
		j.peito.scale = Vector3(1, 1.0 + breathe, 1.0 + breathe)
	match preview_pose:
		"acao":
			_rx("ombro_d", 1.35, 8.0, delta)
			_rx("cotovelo_d", -0.15, 8.0, delta)
			_rx("ombro_e", 0.6, 8.0, delta)
			_rx("cotovelo_e", -1.3, 8.0, delta)
			_rx("coxa_d", 0.35, 8.0, delta)
			_rx("coxa_e", -0.25, 8.0, delta)
			_rx("joelho_d", -0.4, 8.0, delta)
		_:
			_rz("ombro_d", 0.12, 8.0, delta)
			_rz("ombro_e", -0.12, 8.0, delta)
			_rx("cotovelo_d", -0.15, 8.0, delta)
			_rx("cotovelo_e", -0.15, 8.0, delta)
	for i in _cape.size():
		_cape[i].rotation.x = -(0.12 if i == 0 else 0.04) - sin(_t * 1.6 + i) * 0.03
