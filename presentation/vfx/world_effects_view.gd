class_name WorldEffectsView
extends Node3D
## Mostra o que a simulação já decidiu: campos, portais, estados, telecinese e os efeitos
## pontuais das operações da Fase 2 (invocar, transformar, copiar, teleporte, cura…).
## Só lê o SimWorld; trocar este nó por uma versão caprichada não muda nenhuma regra.
## Visual PROVISÓRIO de propósito (formas simples e cores do dado) — cap. 29.

var w: SimWorld
var _fields: Dictionary = {}      # uid -> Node3D
var _portals: Dictionary = {}     # chave -> Node3D
var _status: Dictionary = {}      # "uid:estado" -> Node3D
var _holds: Dictionary = {}       # uid alvo -> MeshInstance3D
var _held_items: Dictionary = {}  # uid do item -> Node3D (item na mão)
var _t := 0.0
# No espaço do osso da mão do corpo novo: para onde a lâmina aponta e onde fica a palma (metros).
static var HAND_DIR_R := Vector3(1, 0, 0)
static var HAND_DIR_L := Vector3(-1, 0, 0)
static var HAND_PALM_R := Vector3(0, 0.08, 0)
static var HAND_PALM_L := Vector3(0, 0.08, 0)


func setup(world: SimWorld) -> void:
	var dbg := OS.get_environment("FORJA_MAO")       # ajuste de quem desenvolve: "x,y,z;px,py,pz"
	if not dbg.is_empty():
		var a := dbg.split(";")
		var d := a[0].split_floats(",")
		HAND_DIR_R = Vector3(d[0], d[1], d[2]).normalized()
		HAND_DIR_L = HAND_DIR_R * Vector3(-1, 1, 1)
		if a.size() > 1:
			var q := a[1].split_floats(",")
			HAND_PALM_R = Vector3(q[0], q[1], q[2])
			HAND_PALM_L = HAND_PALM_R
	w = world
	w.bus.fx.connect(_on_fx)
	if w.items != null:
		w.items.material_changed.connect(func(it: ItemInstance, _ch: Array) -> void: _show_material(it))


func _process(delta: float) -> void:
	if w == null:
		return
	_t += delta
	_sync_fields()
	_sync_portals()
	_sync_status()
	_sync_holds()
	_sync_held_items()


func _mat(c: Color, a: float, emit: float = 1.2) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c.r, c.g, c.b, a)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = emit
	return m


func _torus(r: float, thick: float, c: Color, a: float) -> MeshInstance3D:
	var t := TorusMesh.new()
	t.inner_radius = maxf(0.01, r - thick)
	t.outer_radius = r
	t.rings = 24
	t.ring_segments = 6
	var mi := MeshInstance3D.new()
	mi.mesh = t
	mi.material_override = _mat(c, a)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _field_color(f: Dictionary) -> Color:
	var owner: EntityState = f.get("dono")
	if str(f.modo) == "estado":
		var st: Dictionary = w.universe.get("estados", {}).get(str(f.get("estado", "")), {})
		if st.has("cor"):
			return Color.html(str(st.cor))
	if owner != null and owner.power() != null:
		return owner.power().color()
	return Color(0.6, 0.5, 1.0)


func _sync_fields() -> void:
	var seen := {}
	for f in w.effects.fields:
		var uid := int(f.uid)
		seen[uid] = true
		var node: Node3D = _fields.get(uid)
		var r := float(f.raio)
		if node == null:
			node = Node3D.new()
			var c := _field_color(f)
			var sph := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 1.0
			sm.height = 2.0
			sm.radial_segments = 20
			sm.rings = 10
			sph.mesh = sm
			sph.material_override = _mat(c, 0.08 if str(f.modo) != "tempo" else 0.14, 0.6)
			sph.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			sph.name = "esfera"
			node.add_child(sph)
			var ring := _torus(1.0, 0.04, c, 0.7)
			ring.name = "anel"
			node.add_child(ring)
			add_child(node)
			_fields[uid] = node
		node.global_position = f.centro
		var sph2: MeshInstance3D = node.get_node("esfera")
		sph2.scale = Vector3.ONE * r
		var ring2: MeshInstance3D = node.get_node("anel")
		var pulse := 0.85 + 0.15 * sin(_t * (6.0 if str(f.modo) == "atrair" else 3.0))
		ring2.scale = Vector3(r * pulse, 1.0, r * pulse)
		ring2.position.y = -float(f.centro.y) + 0.05
	for uid in _fields.keys():
		if not seen.has(uid):
			(_fields[uid] as Node3D).queue_free()
			_fields.erase(uid)


func _sync_portals() -> void:
	var want := {}
	for p in w.effects.portals:
		want["%d:a" % int(p.uid)] = p.a
		want["%d:b" % int(p.uid)] = p.b
	for k in w.effects.pending_portal:
		want["pend:%d" % int(k)] = w.effects.pending_portal[k]
	for key in want:
		var end: Dictionary = want[key]
		var node: Node3D = _portals.get(key)
		if node == null:
			var c := Color(0.62, 0.42, 1.0) if not str(key).begins_with("pend") else Color(0.5, 0.5, 0.7)
			node = _torus(float(end.raio), 0.12, c, 0.9)
			var disc := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = float(end.raio) * 0.92
			cm.bottom_radius = cm.top_radius
			cm.height = 0.02
			disc.mesh = cm
			disc.material_override = _mat(c.darkened(0.4), 0.35, 0.8)
			node.add_child(disc)
			add_child(node)
			_portals[key] = node
		node.global_position = end.pos
		var n: Vector3 = end.n
		node.look_at(node.global_position + n, Vector3.UP if absf(n.y) < 0.95 else Vector3.FORWARD)
		node.rotate_object_local(Vector3.RIGHT, PI * 0.5)
		node.rotate_object_local(Vector3.UP, _t * 1.5)
	for key in _portals.keys():
		if not want.has(key):
			(_portals[key] as Node3D).queue_free()
			_portals.erase(key)


func _sync_status() -> void:
	var seen := {}
	var defs: Dictionary = w.universe.get("estados", {})
	for e in w.entities:
		var i := 0
		for sid in e.statuses:
			var key := "%d:%s" % [e.uid, sid]
			seen[key] = true
			var node: Node3D = _status.get(key)
			if node == null:
				var c := Color.html(str(defs.get(sid, {}).get("cor", "#ffffff")))
				node = _torus(e.radius * 1.5, 0.05, c, 0.85)
				add_child(node)
				_status[key] = node
			var pil := float(e.statuses[sid].get("pilhas", 1))
			node.global_position = e.position + Vector3.UP * (0.15 + 0.35 * i + 0.1 * sin(_t * 4.0 + i))
			node.scale = Vector3.ONE * (1.0 + 0.12 * (pil - 1.0))
			i += 1
	for key in _status.keys():
		if not seen.has(key):
			(_status[key] as Node3D).queue_free()
			_status.erase(key)


func _sync_holds() -> void:
	var seen := {}
	for uid in w.effects.holds:
		var t := w.find(int(uid))
		var owner: EntityState = w.effects.holds[uid].dono
		if t == null or owner == null:
			continue
		seen[uid] = true
		var line: MeshInstance3D = _holds.get(uid)
		if line == null:
			line = MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.06, 0.06, 1.0)
			line.mesh = bm
			line.material_override = _mat(owner.power().color() if owner.power() else Color.WHITE, 0.6, 2.0)
			add_child(line)
			_holds[uid] = line
		var a := owner.socket("mao_d")
		var b := t.center()
		line.global_position = (a + b) * 0.5
		if a.distance_to(b) > 0.05:
			line.look_at(b, Vector3.UP if absf((b - a).normalized().y) < 0.95 else Vector3.FORWARD)
		line.scale = Vector3(1, 1, a.distance_to(b))
	for uid in _holds.keys():
		if not seen.has(uid):
			(_holds[uid] as Node3D).queue_free()
			_holds.erase(uid)


## Item na mão: a mesma forma do item, menor, presa ao ponto da mão (provisório até o esqueleto).
func _sync_held_items() -> void:
	var seen := {}
	for uid in w.items.items:
		var it: ItemInstance = w.items.items[uid]
		if it.portador == null or not it.estado in ["mao", "equipado"]:
			continue
		if it.estado == "equipado":
			_sync_worn(it, seen)
			continue
		seen[uid] = true
		var node: Node3D = _held_items.get(uid)
		if node != null and _dying(node):
			if is_instance_valid(node) and not node.is_queued_for_deletion():
				node.queue_free()
			node = null                               # o corpo foi refeito e levou junto o que estava na mão
		if node == null:
			var corpo: Dictionary = it.def.get("corpo", {})
			var vis := ActorVisual.new()
			vis.build(null, corpo)
			node = Node3D.new()
			node.add_child(vis)
			vis.rotation = Vector3(-PI * 0.5, 0, 0) if str(corpo.get("forma", "")) == "espada" else Vector3.ZERO
			node.scale = Vector3.ONE * 0.8
			add_child(node)
			_held_items[uid] = node
			if it.props != null and Materials.damaged(it.props):
				vis.set_material_look(Materials.state_of(it.props))
		var p := it.portador
		var av := ActorVisual.of(p)
		if av != null and it.props.has("dano") and (it.mao.is_empty() or it.mao == "mao_d"):
			av.armed_until = av.clock() + 0.4       # tem arma na mão agora: o golpe é de espada
		var anchor: Node3D = av.hero.bone_anchor("hand_l" if it.mao == "mao_e" else "hand_r") if av != null and av.hero != null and av.hero.visible else null
		if anchor != null:
			# Corpo novo: o item fica preso ao osso da mão (acompanha a animação no mesmo quadro),
			# com o cabo na palma e a lâmina atravessada aos dedos.
			if node.get_parent() != anchor:
				node.get_parent().remove_child(node)
				anchor.add_child(node)
			var vis2 := node.get_child(0) as ActorVisual
			var gs := maxf(0.0001, anchor.global_basis.get_scale().y)
			var k := 0.8 * maxf(0.4, p.height / 1.8) / gs
			var left := it.mao == "mao_e"
			var rot := Basis(Quaternion((vis2.basis * vis2.grip_dir).normalized(), HAND_DIR_L if left else HAND_DIR_R))
			var palm := (HAND_PALM_L if left else HAND_PALM_R) * maxf(0.4, p.height / 1.8) / gs
			node.transform = Transform3D(rot.scaled(Vector3.ONE * k), palm - rot * (vis2.basis * vis2.grip) * k)
		else:
			if node.get_parent() != self:
				node.get_parent().remove_child(node)
				add_child(node)
			node.global_position = p.socket(it.mao if not it.mao.is_empty() else "mao_d") + Vector3(0, -0.15, 0)
			node.rotation = Vector3(0, atan2(-p.facing.x, -p.facing.z), 0)
			node.scale = Vector3.ONE * 0.8
	for uid in _held_items.keys():
		if not seen.has(uid):
			if is_instance_valid(_held_items[uid]):
				(_held_items[uid] as Node).queue_free()
			_held_items.erase(uid)


## O estado do material aparece no item, esteja ele no chão ou na mão (MT-05).
func _show_material(it: ItemInstance) -> void:
	if it == null or it.props == null:
		return
	var st := Materials.state_of(it.props)
	if it.entidade != null:
		var av := ActorVisual.of(it.entidade)
		if av != null:
			av.set_material_look(st)
	var held: Node3D = _held_items.get(it.uid)
	if held != null and is_instance_valid(held) and held.get_child_count() > 0 and held.get_child(0) is ActorVisual:
		(held.get_child(0) as ActorVisual).set_material_look(st)


## O nó (ou algum pai dele, até aqui) já foi ou vai ser apagado?
func _dying(node: Node) -> bool:
	if not is_instance_valid(node):
		return true
	var n := node
	while n != null and n != self:
		if n.is_queued_for_deletion():
			return true
		n = n.get_parent()
	return false


## Equipado aparece no corpo: armadura de tronco veste o personagem (mesma forma, na escala dele),
## mochila nas costas, elmo na cabeça, o resto na cintura. Provisório até o esqueleto (cap. 32, seção 11).
func _sync_worn(it: ItemInstance, seen: Dictionary) -> void:
	var key := it.uid + "#corpo"
	seen[key] = true
	var p := it.portador
	var corpo: Dictionary = it.def.get("corpo", {})
	var node: Node3D = _held_items.get(key)
	var torso := "tronco" in it.regioes
	# Corpo novo: o equipamento vira peça do traje no próprio corpo (segue os ossos; resolve P-069).
	var av := ActorVisual.of(p)
	if av != null and av.wear(it.uid, it.regioes, corpo.get("cores", {})):
		if node != null:
			node.visible = false
		return
	if node != null:
		node.visible = true
	if node == null:
		var vis := ActorVisual.new()
		vis.build(null, corpo)
		node = Node3D.new()
		node.add_child(vis)
		add_child(node)
		_held_items[key] = node
	var s := p.height / 1.8
	var f := Vector3(p.facing.x, 0, p.facing.z).normalized()
	if f.length_squared() < 0.001:
		f = Vector3.FORWARD
	if torso:
		node.scale = Vector3.ONE * (p.height / maxf(0.2, float(corpo.get("altura", 1.7)))) * 1.06
		node.global_position = p.position
	elif "costas" in it.regioes:
		node.scale = Vector3.ONE * 0.9
		node.global_position = p.position + Vector3.UP * 0.95 * s - f * (p.radius + 0.12)
	elif "cabeca" in it.regioes:
		node.scale = Vector3.ONE * 0.7
		node.global_position = p.socket("cabeca") - Vector3.UP * 0.15
	else:
		node.scale = Vector3.ONE * 0.6
		node.global_position = p.position + Vector3.UP * 0.9 * s + f.cross(Vector3.UP) * (p.radius + 0.1)
	node.rotation.y = atan2(-f.x, -f.z)


# ------------------------------------------------------------------ efeitos pontuais

func _on_fx(kind: String, pos: Vector3, scale_v: float, color: Color, extra: Dictionary) -> void:
	match kind:
		"invocar", "transformar", "copiar", "teleporte", "portal_travessia", "cura", "agarrar", "campo":
			_pop_ring(pos, color, maxf(0.6, scale_v), 0.45 if kind != "transformar" else 0.8)
			if kind in ["invocar", "transformar"]:
				_pillar(pos, color, scale_v)
		"campo_fim":
			_pop_ring(pos, color, maxf(1.0, scale_v), 0.35)
		"portal":
			if bool(extra.get("partida", false)):
				_pillar(pos, color, scale_v * 2.0)
		"estado":
			_pop_ring(pos, color, 0.8, 0.3)


func _pop_ring(pos: Vector3, c: Color, r: float, dur: float) -> void:
	var ring := _torus(r, 0.06, c, 0.9)
	add_child(ring)
	ring.global_position = pos
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3.ONE * 1.8, dur)
	tw.tween_property(ring.material_override, "albedo_color:a", 0.0, dur)
	tw.chain().tween_callback(ring.queue_free)


func _pillar(pos: Vector3, c: Color, h: float) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.5
	cm.bottom_radius = 0.9
	cm.height = maxf(2.0, h * 2.0)
	mi.mesh = cm
	mi.material_override = _mat(c, 0.5, 2.5)
	add_child(mi)
	mi.global_position = Vector3(pos.x, pos.y + cm.height * 0.3, pos.z)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(0.1, 1.4, 0.1), 0.6)
	tw.tween_property(mi.material_override, "albedo_color:a", 0.0, 0.6)
	tw.chain().tween_callback(mi.queue_free)


func clear_all() -> void:
	for d in [_fields, _portals, _status, _holds]:
		for k in d:
			if is_instance_valid(d[k]):
				(d[k] as Node).queue_free()
		d.clear()
