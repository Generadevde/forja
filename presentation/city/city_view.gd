class_name CityView
extends Node3D

signal opened(b: Dictionary)
signal closed(b: Dictionary)
## Uma cidade na tela (Júpiter §200, anexo II §48, resposta 8.5). Perto do foco, ladrilhos com
## prédio por prédio — fachada com janelas por pavimento (no shader, sem geometria a mais), térreo
## de loja com marquise, telhado plano, de duas águas, cúpula, arco, serrilhado ou agulha —, ruas e
## calçadas seguindo o chão, praças e parques com árvores, e colisão de verdade (caixas exatas no
## referencial da cidade). Mais longe, a silhueta por quadra, refeita só em volta da área
## detalhada. Toda a geometria fica no referencial local da cidade: o nó carrega a transformação
## cidade → física (muda com a origem flutuante).

const SHADER := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform bool linear_space = true;
uniform float night = 0.0;
varying vec2 facade;
varying vec2 par;
varying float vdist;
vec3 to_lin(vec3 c) { return linear_space ? mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045))) : c; }
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() {
	facade = UV;
	par = UV2;
	vdist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}
void fragment() {
	vec3 base = to_lin(COLOR.rgb);
	float win = 0.0;
	float fh = par.x;
	if (fh > 0.0) {
		float glass = par.y;
		float fl = floor(facade.y / fh);
		float fy = fract(facade.y / fh);
		float colw = 3.2;
		float fx = fract(facade.x / colw);
		float hw = clamp(glass, 0.08, 0.92) * 0.5;
		float wy = step(0.24, fy) * step(fy, 0.84);
		float wx = step(0.5 - hw, fx) * step(fx, 0.5 + hw);
		win = wy * wx;
		if (fl < 0.5 && facade.y < fh) {
			win = step(0.08, fy) * step(fy, 0.9) * step(0.06, fx) * step(fx, 0.94) * step(0.3, glass);
		}
		win *= 1.0 - smoothstep(320.0, 1100.0, vdist);
		float lit = step(0.55, hash(vec2(floor(facade.x / colw), fl) + par * 13.0));
		EMISSION = vec3(1.0, 0.82, 0.5) * win * lit * night * 2.2;
	}
	vec3 glass_c = to_lin(vec3(0.16, 0.2, 0.25));
	ALBEDO = mix(base, glass_c, win);
	ROUGHNESS = mix(0.92, 0.12, win);
	SPECULAR = mix(0.08, 0.5, win);
	METALLIC = 0.0;
}
"""

const PALETAS := [
	[Color("#b8b2a6"), Color("#a8987e"), Color("#a35b3e"), Color("#d4cbb8"), Color("#7d858c"), Color("#8a4b3a"), Color("#c2a57a")],   # concreto, arenito, terracota, creme, cinza, tijolo, ocre
	[Color("#5c6b7c"), Color("#435466"), Color("#8e9aa6"), Color("#6d8296"), Color("#b4bcc4"), Color("#3e4a52")],     # vidro e aço (torres)
]
const COR_RUA := Color("#3d3f44")
const COR_CALCADA := Color("#8c8983")
const COR_PRACA := Color("#9d9483")
const COR_GRAMA := Color("#5f8a44")
const COR_TELHA := Color("#8e4a35")

var plan: CityPlan
var detail_m := 700.0               # ladrilhos com prédio por prédio
var collide_m := 360.0              # ladrilhos com colisão
var world: SimWorld                 # opcional: caixas para projéteis e mira
var state: CityState = null         # prédios danificados/destruídos (persistentes)
var _mat: ShaderMaterial
var _tiles := {}                    # Vector2i -> {node, body?}
var _sky := {}                      # supertile (4×4 ladrilhos) -> MeshInstance3D
var _sky_data := {}                 # supertile -> [massas]
var _focus_tile := Vector2i(999999, 999999)
var _pending: Array = []            # ladrilhos a gerar (no máximo 2 por quadro)
var _tree_mesh: Mesh
var built_tiles := 0
## Interiores (anexo II §48): perto da porta, o prédio abre — a caixa sólida sai, entra o miolo.
var _bshape := {}                    # id do prédio -> CollisionShape3D da caixa sólida
var _bstatic := {}                   # id do prédio -> caixa da simulação
var _interior: InteriorView = null
var _interior_b: Dictionary = {}
var _interior_t := Vector2i.ZERO
var _imat: ShaderMaterial
const ABRE_M := 9.0                  # distância da porta para abrir
const FECHA_M := 30.0


var arquitetura: Dictionary = {}      # {parede, telhado}: cultura da espécie do lugar (vazio = padrão)


func setup(p: CityPlan, w: SimWorld = null) -> void:
	plan = p
	world = w
	name = "Cidade_" + plan.id
	var sh := Shader.new()
	sh.code = SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_mat.set_shader_parameter("linear_space", RenderingServer.get_current_rendering_method() != "gl_compatibility")
	_tree_mesh = _make_tree()
	for m in plan.skyline():
		var st := Vector2i(floori(float(m.x) / (CityPlan.TILE * 4.0)), floori(float(m.z) / (CityPlan.TILE * 4.0)))
		if not _sky_data.has(st):
			_sky_data[st] = []
		_sky_data[st].append(m)


func set_night(v: float) -> void:
	if _mat != null:
		_mat.set_shader_parameter("night", clampf(v, 0.0, 1.0))


## Foco no referencial da cidade (o jogador ou a câmera).
func update(focus: Vector3) -> void:
	_update_interior(focus)
	var ft := plan.tile_of(focus.x, focus.z)
	if ft != _focus_tile:
		_focus_tile = ft
		_retarget(focus)
	for i in 2:
		if _pending.is_empty():
			break
		var t: Vector2i = _pending.pop_front()
		if not _tiles.has(t) and _tile_dist(t, focus) <= detail_m:
			_build_tile(t, focus)
	# colisão entra e sai com a distância (ladrilhos já desenhados)
	for t in _tiles:
		var rec: Dictionary = _tiles[t]
		var want := _tile_dist(t, focus) <= collide_m
		if want and rec.get("body") == null:
			rec.body = _make_body(t)
		elif not want and rec.get("body") != null:
			(rec.body as Node).queue_free()
			rec.body = null
			if world != null:
				world.remove_statics("cidade:%s:%d:%d" % [plan.id, t.x, t.y])


func _tile_dist(t: Vector2i, focus: Vector3) -> float:
	var c := Vector2((t.x + 0.5) * CityPlan.TILE, (t.y + 0.5) * CityPlan.TILE)
	return maxf(c.distance_to(Vector2(focus.x, focus.z)) - CityPlan.TILE * 0.71, 0.0)


func _retarget(focus: Vector3) -> void:
	var r := plan.tile_range()
	_pending.clear()
	var want := {}
	for x in range(r.position.x, r.end.x):
		for y in range(r.position.y, r.end.y):
			var t := Vector2i(x, y)
			if _tile_dist(t, focus) <= detail_m:
				want[t] = true
	for t in _tiles.keys():
		if not want.has(t):
			_drop_tile(t)
	var order: Array = want.keys().filter(func(t: Vector2i) -> bool: return not _tiles.has(t))
	order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _tile_dist(a, focus) < _tile_dist(b, focus))
	_pending = order
	_rebuild_skyline(focus)


func _drop_tile(t: Vector2i) -> void:
	var rec: Dictionary = _tiles[t]
	(rec.node as Node).queue_free()
	if rec.get("body") != null:
		(rec.body as Node).queue_free()
	if world != null:
		world.remove_statics("cidade:%s:%d:%d" % [plan.id, t.x, t.y])
	_tiles.erase(t)


## Silhueta: massas por quadra, fora da área detalhada (refeita só nos supertiles perto dela).
func _rebuild_skyline(focus: Vector3) -> void:
	var detailed := func(m: Dictionary) -> bool:
		var t := plan.tile_of(float(m.x), float(m.z))
		return _tile_dist(t, focus) <= detail_m
	for st in _sky_data:
		var c := Vector2((st.x + 0.5) * CityPlan.TILE * 4.0, (st.y + 0.5) * CityPlan.TILE * 4.0)
		var near := c.distance_to(Vector2(focus.x, focus.z)) < detail_m + CityPlan.TILE * 4.0
		if _sky.has(st) and not near:
			continue
		if _sky.has(st):
			(_sky[st] as Node).queue_free()
			_sky.erase(st)
		var st_tool := SurfaceTool.new()
		st_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		var n := 0
		for m in _sky_data[st]:
			if detailed.call(m):
				continue
			var col := _wall_color(float(m.matiz), float(m.riqueza), float(m.h) > 40.0)
			_box(st_tool, Vector3(float(m.x), float(m.base), float(m.z)), float(m.w), float(m.h), float(m.d), col, 3.3, 0.5)
			n += 1
		if n == 0:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = st_tool.commit()
		mi.material_override = _mat
		mi.name = "Silhueta_%d_%d" % [st.x, st.y]
		add_child(mi)
		_sky[st] = mi


# ------------------------------------------------------------------ ladrilho detalhado

var last_tile_ms := 0.0


func _build_tile(t: Vector2i, _focus: Vector3) -> void:
	var t0 := Time.get_ticks_usec()
	var data := plan.tile(t)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trees := []
	for q in data.quadras:
		var r: Array = q.rect
		_ground_patch(st, Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3])), COR_CALCADA, 0.18)
	for o in data.abertos:
		var r2: Array = o.rect
		var rect := Rect2(float(r2[0]), float(r2[1]), float(r2[2]), float(r2[3])).grow(-1.5)
		_ground_patch(st, rect, COR_GRAMA if str(o.tipo) == "parque" else COR_PRACA, 0.26)
		var rng := ProcRng.new(plan.seed_value).sub("arvores:" + str(o.id))
		var nt := int(rect.get_area() / (90.0 if str(o.tipo) == "parque" else 260.0))
		for k in mini(nt, 40):
			var px := rng.range_f(rect.position.x + 2.0, rect.end.x - 2.0)
			var pz := rng.range_f(rect.position.y + 2.0, rect.end.y - 2.0)
			trees.append(Vector4(px, plan.height(px, pz), pz, rng.range_f(0.8, 1.35)))
	for road in plan.roads_in_tile(t):
		_road(st, road.a, road.b, float(road.largura))
	for b in data.edificios:
		_building(st, b)
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.material_override = _mat
	node.name = "Ladrilho_%d_%d" % [t.x, t.y]
	add_child(node)
	if not trees.is_empty():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = false
		mm.mesh = _tree_mesh
		mm.instance_count = trees.size()
		for k in trees.size():
			var tv: Vector4 = trees[k]
			mm.set_instance_transform(k, Transform3D(Basis().scaled(Vector3.ONE * tv.w), Vector3(tv.x, tv.y, tv.z)))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		node.add_child(mmi)
	_tiles[t] = {"node": node, "body": null, "n": data.edificios.size()}
	built_tiles += 1
	last_tile_ms = (Time.get_ticks_usec() - t0) / 1000.0


func _make_body(t: Vector2i) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Colisao_%d_%d" % [t.x, t.y]
	var key := "cidade:%s:%d:%d" % [plan.id, t.x, t.y]
	for b in plan.tile(t).edificios:
		if state != null and state.removed(str(b.id)):
			continue                              # apagado pelo criador (CN-06)
		var size := Vector3(float(b.tam[0]), _live_height(b) + float(b.chao_alto) - float(b.base), float(b.tam[2]))
		var center := Vector3(float(b.x), float(b.base) + size.y * 0.5, float(b.z))
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		cs.shape = box
		cs.position = center
		cs.set_meta("cidade", plan.id)          # a mira do modo criador acha o prédio (CN-06)
		cs.set_meta("edificio", str(b.id))
		body.add_child(cs)
		_bshape[str(b.id)] = cs
		if not _interior_b.is_empty() and str(_interior_b.id) == str(b.id):
			cs.disabled = true
		if world != null:
			# Projéteis e mira: caixa envolvente no referencial da física (conservadora se a cidade
			# estiver girada em relação a ele — ver PROBLEMAS P-003).
			var aabb := AABB()
			var first := true
			for sx in [-0.5, 0.5]:
				for sy in [-0.5, 0.5]:
					for sz in [-0.5, 0.5]:
						var p: Vector3 = transform * (center + Vector3(size.x * sx, size.y * sy, size.z * sz))
						if first:
							aabb = AABB(p, Vector3.ZERO)
							first = false
						else:
							aabb = aabb.expand(p)
			var st := {"tipo": "caixa", "aabb": aabb, "chave": key, "ed": str(b.id)}
			_bstatic[str(b.id)] = st
			if _interior_b.is_empty() or str(_interior_b.id) != str(b.id):
				world.add_static(st)
	add_child(body)
	return body


# ------------------------------------------------------------------ interiores

## O prédio cuja porta está perto do foco (ou em que o foco está dentro) abre; os outros fecham.
func _update_interior(focus: Vector3) -> void:
	if not _interior_b.is_empty():
		var ib := _interior_b
		var inside := _inside_b(ib, focus, 1.0)
		var door := Vector2(float(ib.x), float(ib.z) - float(ib.tam[2]) * 0.5)
		if not inside and door.distance_to(Vector2(focus.x, focus.z)) > FECHA_M:
			_close_interior()
		else:
			_interior.show_floor(InteriorPlan.floor_at(_interior.ip, focus.y - _interior.base_y))
			return
	var t := plan.tile_of(focus.x, focus.z)
	var best := {}
	var best_t := Vector2i.ZERO
	var bd := ABRE_M
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			var tt: Vector2i = t + Vector2i(dx, dz)
			if not _tiles.has(tt):
				continue
			for b in plan.tile(tt).edificios:
				if state != null and str(state.state_of(str(b.id)).get("estado", "")) in ["destruido", "removido"]:
					continue
				var dd := 1.0e9
				if _inside_b(b, focus, 0.0):
					dd = 0.0
				elif absf(focus.y - float(b.chao_alto)) < 6.0:
					dd = Vector2(float(b.x), float(b.z) - float(b.tam[2]) * 0.5).distance_to(Vector2(focus.x, focus.z))
				if dd < bd:
					bd = dd
					best = b
					best_t = tt
	if not best.is_empty():
		_open_interior(best, best_t, focus)


func _inside_b(b: Dictionary, p: Vector3, margin: float) -> bool:
	return absf(p.x - float(b.x)) <= float(b.tam[0]) * 0.5 + margin and absf(p.z - float(b.z)) <= float(b.tam[2]) * 0.5 + margin \
		and p.y >= float(b.base) - 2.0 and p.y <= float(b.chao_alto) + float(b.tam[1]) + 2.0


func _open_interior(b: Dictionary, t: Vector2i, focus: Vector3) -> void:
	var live := _live_height(b)
	if live < float(b.tam[1]) - 0.5:
		# danificado: só os andares que sobraram
		b = b.duplicate()
		b.andares = maxi(1, int(floor(live / maxf(float(b.andar_m), 1.0))))
	var ip := InteriorPlan.make(b, plan.seed_value)
	if ip.is_empty():
		return
	_interior_b = b
	_interior_t = t
	var bid := str(b.id)
	if _bshape.has(bid) and is_instance_valid(_bshape[bid]):
		(_bshape[bid] as CollisionShape3D).disabled = true
	if world != null and _bstatic.has(bid):
		world.remove_static(_bstatic[bid])
	if _imat == null:
		var sh := Shader.new()
		sh.code = InteriorView.SHADER
		_imat = ShaderMaterial.new()
		_imat.shader = sh
		_imat.set_shader_parameter("linear_space", _mat.get_shader_parameter("linear_space"))
	_interior = InteriorView.new()
	_interior.setup(b, ip, _imat, world, transform, plan.height(float(b.x), float(b.z) - float(b.tam[2]) * 0.5 - 1.0))
	add_child(_interior)
	_interior.show_floor(InteriorPlan.floor_at(ip, focus.y - _interior.base_y))
	opened.emit(b)


func _close_interior() -> void:
	if _interior == null:
		return
	var bid := str(_interior_b.id)
	_interior.dispose()
	_interior.queue_free()
	_interior = null
	if _bshape.has(bid) and is_instance_valid(_bshape[bid]):
		(_bshape[bid] as CollisionShape3D).disabled = false
	var b := _interior_b
	_interior_b = {}
	# a caixa sólida da simulação volta (se o ladrilho ainda tem colisão)
	if world != null and _bstatic.has(bid) and _tiles.has(_interior_t) and _tiles[_interior_t].get("body") != null:
		world.add_static(_bstatic[bid])
	closed.emit(b)


func interior_info() -> Dictionary:
	if _interior == null:
		return {}
	return {"id": str(_interior_b.id), "tipo": str(_interior_b.tipo), "andares": int(_interior.ip.andares), "montados": _interior.floors_built}


## A transformação cidade → física mudou (origem flutuante): as caixas da simulação são refeitas.
func set_frame_transform(t: Transform3D) -> void:
	transform = t
	if _interior != null:
		# quem está lá dentro continua lá dentro: o interior só refaz as caixas da simulação
		_interior.city_xf = t
		_interior.rebuild()
	for tk in _tiles:
		var rec: Dictionary = _tiles[tk]
		if rec.get("body") != null:
			(rec.body as Node).queue_free()
			rec.body = null
			if world != null:
				world.remove_statics("cidade:%s:%d:%d" % [plan.id, tk.x, tk.y])
	_focus_tile = Vector2i(999999, 999999)


## Prédios mudaram (dano, destruição): redesenha e refaz a colisão dos ladrilhos deles.
## Um prédio da cidade (dados do plano) pelo id, ou vazio.
func building_data(bid: String) -> Dictionary:
	var bl := CityState.block_of(bid)
	var c := plan.block_rect(bl.x, bl.y).get_center()
	for b in plan.tile(plan.tile_of(c.x, c.y)).edificios:
		if str(b.id) == bid:
			return b
	return {}


func refresh_buildings(ids: Array) -> void:
	if _interior != null and str(_interior_b.id) in ids.map(func(x: Variant) -> String: return str(x)):
		_close_interior()                 # danificado/destruído: reabre (com o que sobrou) no próximo quadro
	var tiles := {}
	for bid in ids:
		var bl := CityState.block_of(str(bid))
		var c := plan.block_rect(bl.x, bl.y).get_center()
		tiles[plan.tile_of(c.x, c.y)] = true
	for t in tiles:
		if not _tiles.has(t):
			continue
		var had_body: bool = _tiles[t].get("body") != null
		_drop_tile(t)
		_build_tile(t, Vector3.ZERO)
		if had_body:
			_tiles[t].body = _make_body(t)


func clear_statics() -> void:
	if world == null:
		return
	for tk in _tiles:
		world.remove_statics("cidade:%s:%d:%d" % [plan.id, tk.x, tk.y])


# ------------------------------------------------------------------ geometria

func _wall_color(matiz: float, riqueza: float, tower: bool) -> Color:
	var pal: Array = PALETAS[1] if tower else PALETAS[0]
	var c: Color = pal[int(matiz * pal.size()) % pal.size()]
	c = c.darkened(0.25 * (1.0 - riqueza)).lerp(Color(0.6, 0.58, 0.55), 0.15 * (1.0 - riqueza))
	# Cidade de um povo (Etapa 7, ES-05): as paredes puxam para o material da cultura dele.
	var wall := str(arquitetura.get("parede", ""))
	return c.lerp(Color.html(wall), 0.72) if not wall.is_empty() else c


## Cor das telhas: a da arquitetura do povo do lugar, ou a de sempre.
func _roof_color() -> Color:
	var r := str(arquitetura.get("telhado", ""))
	return Color.html(r) if not r.is_empty() else COR_TELHA


## Tamanho que vale agora (destruído = entulho baixo; danificado = andares de cima perdidos).
func _live_height(b: Dictionary) -> float:
	var h := float(b.tam[1])
	if state == null:
		return h
	var s := state.state_of(str(b.id))
	match str(s.get("estado", "")):
		"destruido":
			return minf(h, 2.0 + minf(float(b.tam[0]), float(b.tam[2])) * 0.12)
		"danificado":
			return maxf(h * (0.45 + 0.55 * float(s.get("integridade", 1.0))), 3.0)
	return h


func _building(st: SurfaceTool, b: Dictionary) -> void:
	var w := float(b.tam[0])
	var h := _live_height(b)
	var d := float(b.tam[2])
	var base := Vector3(float(b.x), float(b.base), float(b.z))
	var cond := str(state.state_of(str(b.id)).get("estado", "")) if state != null else ""
	if cond == "removido":
		return
	if cond == "destruido":
		var rub := Color("#6e6a64")
		var rng := ProcRng.new(plan.seed_value).sub("entulho:" + str(b.id))
		for k in 5:
			var ox := rng.range_f(-w * 0.3, w * 0.3)
			var oz := rng.range_f(-d * 0.3, d * 0.3)
			_box(st, base + Vector3(ox, 0.0, oz), w * rng.range_f(0.3, 0.6), h * rng.range_f(0.4, 1.0) + float(b.chao_alto) - float(b.base), d * rng.range_f(0.3, 0.6), rub.darkened(rng.range_f(0.0, 0.3)), 0.0, 0.0)
		return
	var tower := str(b.tipo) in ["torre_escritorios", "residencial_alto"]
	var col := _wall_color(float(b.matiz), float(b.riqueza), tower and str(b.tipo) == "torre_escritorios")
	if bool(b.marco):
		col = col.lerp(Color("#efe6d2"), 0.45)
	var roof := str(b.telhado)
	if cond == "danificado":
		col = col.darkened(0.35)
		roof = "plano"                      # o telhado foi junto com os andares de cima
	var body_h := h - (1.2 if roof == "duas_aguas" else 0.4)
	# Paredes começam no chão mais baixo (fundação) — o térreo conta a partir do chão mais alto.
	var extra := float(b.chao_alto) - float(b.base)
	_box(st, base, w, body_h + extra, d, col, float(b.andar_m), float(b.vidro), extra)
	var top := base.y + body_h + extra
	match roof:
		"duas_aguas":
			_gable(st, Vector3(base.x, top, base.z), w, minf(w, d) * 0.32, d, _roof_color())
		"cupula":
			_dome(st, Vector3(base.x, top, base.z), minf(w, d) * 0.38, col.lightened(0.15))
		"arco":
			_vault(st, Vector3(base.x, top, base.z), w, d, Color("#9fb3c4"))
		"serrilhado":
			for k in 4:
				var zz := base.z - d * 0.5 + d * (k + 0.5) / 4.0
				_gable(st, Vector3(base.x, top, zz), w, 2.4, d / 4.0, col.darkened(0.2), true)
		"agulha":
			_box(st, Vector3(base.x, top, base.z), w * 0.35, h * 1.5, d * 0.35, col.lightened(0.2), 0.0, 0.0)
		"estadio":
			_ground_patch(st, Rect2(base.x - w * 0.35, base.z - d * 0.35, w * 0.7, d * 0.7), COR_GRAMA, extra + 0.6, false)
		_:
			_box(st, Vector3(base.x, top, base.z), w * 1.01, 0.5, d * 1.01, col.darkened(0.15), 0.0, 0.0)   # platibanda
	if not str(b.tipo) in ["estadio", "monumento"]:
		# Porta da rua (dá para entrar: o interior abre quando alguém chega perto).
		var fz := base.z - d * 0.5 - 0.04
		var fy := float(b.chao_alto)
		_quad(st, Vector3(base.x - InteriorPlan.PORTA, fy, fz), Vector3(base.x + InteriorPlan.PORTA, fy, fz), Vector3(base.x + InteriorPlan.PORTA, fy + 2.4, fz),
			Vector3(base.x - InteriorPlan.PORTA, fy + 2.4, fz), Vector3(0, 0, -1), Color("#3a2a20"), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	if str(b.tipo) in ["comercio", "mercado"]:
		# Marquise na frente (lado de z menor, a rua).
		_box(st, Vector3(base.x, base.y + extra + 3.1, base.z - d * 0.5 - 0.8), w * 0.96, 0.25, 1.6, Color("#5b5f66"), 0.0, 0.0)


## Caixa com paredes de fachada (UV = metros ao longo da fachada × altura; UV2 = pavimento,
## vidro) e teto. y0 = deslocamento do térreo (paredes que descem até a fundação).
func _box(st: SurfaceTool, base: Vector3, w: float, h: float, d: float, col: Color, floor_h: float, glass: float, y0: float = 0.0) -> void:
	var x0 := base.x - w * 0.5
	var x1 := base.x + w * 0.5
	var z0 := base.z - d * 0.5
	var z1 := base.z + d * 0.5
	var ya := base.y
	var yb := base.y + h
	var faces := [
		[Vector3(x0, 0, z0), Vector3(x1, 0, z0), w],   # frente (z0)
		[Vector3(x1, 0, z0), Vector3(x1, 0, z1), d],
		[Vector3(x1, 0, z1), Vector3(x0, 0, z1), w],
		[Vector3(x0, 0, z1), Vector3(x0, 0, z0), d],
	]
	for f in faces:
		var a: Vector3 = f[0]
		var b: Vector3 = f[1]
		var L: float = f[2]
		var p0 := Vector3(a.x, ya, a.z)
		var p1 := Vector3(b.x, ya, b.z)
		var p2 := Vector3(b.x, yb, b.z)
		var p3 := Vector3(a.x, yb, a.z)
		var n := (b - a).cross(Vector3.UP).normalized() * -1.0
		_quad(st, p0, p1, p2, p3, n, col, Vector2(0, -y0), Vector2(L, h - y0), Vector2(floor_h, glass))
	_quad(st, Vector3(x0, yb, z1), Vector3(x1, yb, z1), Vector3(x1, yb, z0), Vector3(x0, yb, z0), Vector3.UP, col.darkened(0.35), Vector2.ZERO, Vector2(w, d), Vector2.ZERO)


## Quadrilátero com a face da frente virada para `n` (Godot: frente em sentido horário — a ordem
## dos vértices é acertada aqui, quem chama só diz para onde a face olha).
func _quad(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, n: Vector3, col: Color, uv0: Vector2, uv1: Vector2, par: Vector2) -> void:
	var uvs := [Vector2(uv0.x, uv0.y), Vector2(uv1.x, uv0.y), Vector2(uv1.x, uv1.y), Vector2(uv0.x, uv1.y)]
	var ps := [p0, p1, p2, p3]
	var order := [0, 1, 2, 0, 2, 3] if (p1 - p0).cross(p2 - p0).dot(n) < 0.0 else [0, 2, 1, 0, 3, 2]
	for idx in order:
		st.set_normal(n)
		st.set_color(col)
		st.set_uv(uvs[idx])
		st.set_uv2(par)
		st.add_vertex(ps[idx])


func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color) -> void:
	var vs := [a, b, c] if (b - a).cross(c - a).dot(n) < 0.0 else [a, c, b]
	for v in vs:
		st.set_normal(n)
		st.set_color(col)
		st.set_uv(Vector2.ZERO)
		st.set_uv2(Vector2.ZERO)
		st.add_vertex(v)


func _gable(st: SurfaceTool, c: Vector3, w: float, rise: float, d: float, col: Color, saw: bool = false) -> void:
	# Cumeeira ao longo de z: duas águas e as duas empenas.
	var x0 := c.x - w * 0.5
	var x1 := c.x + w * 0.5
	var z0 := c.z - d * 0.5
	var z1 := c.z + d * 0.5
	var ridge_x := c.x if not saw else x0
	var top := c.y + rise
	_quad(st, Vector3(x0, c.y, z1), Vector3(x0, c.y, z0), Vector3(ridge_x, top, z0), Vector3(ridge_x, top, z1), Vector3(-1, 1, 0).normalized(), col, Vector2.ZERO, Vector2.ONE, Vector2.ZERO)
	_quad(st, Vector3(x1, c.y, z0), Vector3(x1, c.y, z1), Vector3(ridge_x, top, z1), Vector3(ridge_x, top, z0), Vector3(1, 1, 0).normalized(), col, Vector2.ZERO, Vector2.ONE, Vector2.ZERO)
	for zz in [z0, z1]:
		_tri(st, Vector3(x0, c.y, zz), Vector3(ridge_x, top, zz), Vector3(x1, c.y, zz), Vector3(0, 0, -1 if zz == z0 else 1), col.lightened(0.1))


func _dome(st: SurfaceTool, c: Vector3, r: float, col: Color) -> void:
	var seg := 10
	var rings := 4
	for i in rings:
		var a0 := PI * 0.5 * i / rings
		var a1 := PI * 0.5 * (i + 1) / rings
		for k in seg:
			var b0 := TAU * k / seg
			var b1 := TAU * (k + 1) / seg
			var q := func(a: float, b: float) -> Vector3: return c + Vector3(cos(a) * cos(b) * r, sin(a) * r, cos(a) * sin(b) * r)
			var p0: Vector3 = q.call(a0, b0)
			var p1: Vector3 = q.call(a0, b1)
			var p2: Vector3 = q.call(a1, b1)
			var p3: Vector3 = q.call(a1, b0)
			_quad(st, p0, p3, p2, p1, (p0 - c).normalized(), col, Vector2.ZERO, Vector2.ONE, Vector2.ZERO)


func _vault(st: SurfaceTool, c: Vector3, w: float, d: float, col: Color) -> void:
	var seg := 8
	var r := w * 0.5
	for k in seg:
		var a0 := PI * k / seg
		var a1 := PI * (k + 1) / seg
		var p0 := c + Vector3(cos(a0) * r, sin(a0) * r * 0.6, -d * 0.5)
		var p1 := c + Vector3(cos(a1) * r, sin(a1) * r * 0.6, -d * 0.5)
		var p2 := c + Vector3(cos(a1) * r, sin(a1) * r * 0.6, d * 0.5)
		var p3 := c + Vector3(cos(a0) * r, sin(a0) * r * 0.6, d * 0.5)
		_quad(st, p0, p3, p2, p1, Vector3(cos((a0 + a1) * 0.5), sin((a0 + a1) * 0.5), 0), col, Vector2.ZERO, Vector2.ONE, Vector2.ZERO)


## Piso que acompanha o chão (grade de 4×4), um pouco acima dele.
func _ground_patch(st: SurfaceTool, r: Rect2, col: Color, lift: float, follow: bool = true) -> void:
	var n := 4
	var hs := []
	for i in n + 1:
		for j in n + 1:
			var x := r.position.x + r.size.x * i / n
			var z := r.position.y + r.size.y * j / n
			hs.append(float(plan.height(x, z)) + lift if follow else lift)
	for i in n:
		for j in n:
			var xa := r.position.x + r.size.x * i / n
			var xb := r.position.x + r.size.x * (i + 1) / n
			var za := r.position.y + r.size.y * j / n
			var zb := r.position.y + r.size.y * (j + 1) / n
			var y00: float = hs[i * (n + 1) + j]
			var y10: float = hs[(i + 1) * (n + 1) + j]
			var y11: float = hs[(i + 1) * (n + 1) + j + 1]
			var y01: float = hs[i * (n + 1) + j + 1]
			_quad(st, Vector3(xa, y01, zb), Vector3(xb, y11, zb), Vector3(xb, y10, za), Vector3(xa, y00, za), Vector3.UP, col, Vector2.ZERO, Vector2.ONE, Vector2.ZERO)


func _road(st: SurfaceTool, a: Vector2, b: Vector2, width: float) -> void:
	var dir := (b - a).normalized()
	var side := Vector2(-dir.y, dir.x) * width * 0.5
	var ya := float(plan.height(a.x, a.y)) + 0.12
	var yb := float(plan.height(b.x, b.y)) + 0.12
	_quad(st, Vector3(a.x - side.x, ya, a.y - side.y), Vector3(b.x - side.x, yb, b.y - side.y), Vector3(b.x + side.x, yb, b.y + side.y), Vector3(a.x + side.x, ya, a.y + side.y), Vector3.UP, COR_RUA, Vector2.ZERO, Vector2.ONE, Vector2.ZERO)


func _make_tree() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st, Vector3.ZERO, 0.35, 2.4, 0.35, Color("#5a4030"), 0.0, 0.0)
	_dome(st, Vector3(0, 2.0, 0), 1.9, Color("#3f6f35"))
	_dome(st, Vector3(0, 2.6, 0), 1.3, Color("#4c7d3d"))
	var m := st.commit()
	m.surface_set_material(0, _mat)
	return m
