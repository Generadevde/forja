class_name InteriorView
extends Node3D
## Um prédio por dentro, montado só nos pavimentos perto de quem entrou (o de agora, o de baixo e o
## de cima). Paredes internas com vãos de porta, casca interna das paredes de fora (porta da rua
## no térreo), lajes com o vão da escada, escada em dois lances (vai e volta) com patamares, teto
## no último andar e luz nos pavimentos. Colisão de verdade (corpos do Godot) e caixas para a
## simulação. Coordenadas do prédio → cidade: (b.x + x, piso0 + y, b.z + z).

const ESP := 0.18                     # espessura das paredes
const LAJE := 0.25
const LANCE_W := 1.4
const PATAMAR := InteriorPlan.PATAMAR
## Por dentro a luz do céu entra pouco (janelas e porta): o ambiente é atenuado e as luminárias
## é que iluminam; um pouco de emissão evita o preto total nos cantos.
const SHADER := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform bool linear_space = true;
uniform float ambiente = 0.28;
vec3 to_lin(vec3 c) { return linear_space ? mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045))) : c; }
void fragment() {
	vec3 base = to_lin(COLOR.rgb);
	ALBEDO = base;
	ROUGHNESS = 0.86;
	SPECULAR = 0.12;
	AO = ambiente;
	AO_LIGHT_AFFECT = 0.0;
	EMISSION = base * 0.035;
}
"""
const COR_PAREDE := Color("#d8d1c3")
const COR_TETO := Color("#e6e3dc")

var plan: InteriorPlan
var ip: Dictionary
var b: Dictionary
var base_y := 0.0
var floors_built := Vector2i(-1, -1)
var cur_floor := 0
var world: SimWorld
var key := ""
var city_xf := Transform3D.IDENTITY   # cidade → física (para as caixas da simulação)
var door_ground := NAN                # chão da rua na porta (para a escadinha de entrada)
var _body: StaticBody3D
var _mesh: MeshInstance3D
var _lights: Array = []
var _mat: Material


func setup(p_b: Dictionary, p_ip: Dictionary, mat: Material, w: SimWorld, xf: Transform3D, p_door_ground: float = NAN) -> void:
	door_ground = p_door_ground
	b = p_b
	ip = p_ip
	_mat = mat
	world = w
	city_xf = xf
	key = "interior:" + str(b.id)
	base_y = float(b.chao_alto) + 0.05
	position = Vector3(float(b.x), base_y, float(b.z))
	name = "Interior_" + str(b.id).replace(":", "_")


## (Re)monta tudo (a transformação cidade → física mudou).
func rebuild() -> void:
	floors_built = Vector2i(-1, -1)
	show_floor(cur_floor)


## (Re)monta os pavimentos em volta de `f`.
func show_floor(f: int) -> void:
	cur_floor = f
	var lo := maxi(f - 1, 0)
	var hi := mini(f + 1, int(ip.andares) - 1)
	if floors_built == Vector2i(lo, hi):
		return
	floors_built = Vector2i(lo, hi)
	if _mesh != null:
		_mesh.queue_free()
	if _body != null:
		_body.queue_free()
	for l in _lights:
		(l as Node).queue_free()
	_lights.clear()
	if world != null:
		world.remove_statics(key)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_body = StaticBody3D.new()
	_body.name = "ColisaoInterior"
	add_child(_body)
	var w := float(ip.w)
	var d := float(ip.d)
	var fh := float(ip.andar_m)
	var core := Rect2(float(ip.nucleo[0]), float(ip.nucleo[1]), float(ip.nucleo[2]), float(ip.nucleo[3]))
	var floor_col := _floor_color()
	for fl in range(lo, hi + 1):
		var y0 := fl * fh
		var piso: Dictionary = ip.pisos[fl]
		# piso (no térreo inteiro; nos de cima, sem o vão da escada — fica o patamar da frente)
		var hole := Rect2(core.position.x, core.position.y + PATAMAR, core.size.x, core.size.y - PATAMAR) if core.size.x > 0.0 and fl > 0 else Rect2()
		for r in _minus(Rect2(-w * 0.5, -d * 0.5, w, d), hole):
			_slab(st, r, y0 - LAJE, LAJE, floor_col, COR_TETO)
		# casca interna das paredes de fora (porta da rua no térreo)
		var inset := ESP * 0.5 + 0.05
		var front := []
		if fl == 0:
			InteriorPlan._wall_with_door(front, Vector2(-w * 0.5 + inset, -d * 0.5 + inset), Vector2(w * 0.5 - inset, -d * 0.5 + inset), Vector2(0.0, -d * 0.5 + inset))
		else:
			front.append([Vector2(-w * 0.5 + inset, -d * 0.5 + inset), Vector2(w * 0.5 - inset, -d * 0.5 + inset)])
		var shell := front + [[Vector2(w * 0.5 - inset, -d * 0.5 + inset), Vector2(w * 0.5 - inset, d * 0.5 - inset)],
			[Vector2(w * 0.5 - inset, d * 0.5 - inset), Vector2(-w * 0.5 + inset, d * 0.5 - inset)], [Vector2(-w * 0.5 + inset, d * 0.5 - inset), Vector2(-w * 0.5 + inset, -d * 0.5 + inset)]]
		for seg in shell + (piso.paredes as Array):
			_wall(st, seg[0], seg[1], y0, fh - LAJE, COR_PAREDE)
		if core.size.x > 0.0 and fl < int(ip.andares) - 1:
			_stairs(st, core, y0, fh, floor_col.darkened(0.15))
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(0.0, y0 + fh - 0.6, 0.0)
		lamp.omni_range = maxf(w, d) * 0.8
		lamp.light_energy = 1.6 if fl == f else 0.7
		lamp.light_color = Color(1.0, 0.9, 0.76)
		lamp.omni_attenuation = 0.8
		lamp.shadow_enabled = false
		add_child(lamp)
		_lights.append(lamp)
	# escadinha da porta da rua, se o térreo fica acima da calçada (terreno em declive)
	if lo == 0 and not is_nan(door_ground):
		var diff := base_y - door_ground
		if diff > 0.12:
			var L := clampf(diff / tan(deg_to_rad(30.0)), 0.6, 14.0)
			_flight(st, 0.0, InteriorPlan.PORTA * 2.0 + 0.4, -d * 0.5 - L, -d * 0.5, -diff, 0.0, Color("#8c8983"))
	# teto do último pavimento montado (fecha a vista para cima; com o vão da escada se o prédio
	# continua — o andar de cima é montado quando se chega nele)
	var top_hole := Rect2(core.position.x, core.position.y + PATAMAR, core.size.x, core.size.y - PATAMAR) if core.size.x > 0.0 and hi + 1 < int(ip.andares) else Rect2()
	for r in _minus(Rect2(-w * 0.5, -d * 0.5, w, d), top_hole):
		_slab(st, r, (hi + 1) * fh - LAJE, LAJE, COR_TETO, COR_TETO)
	_mesh = MeshInstance3D.new()
	_mesh.mesh = st.commit()
	_mesh.material_override = _mat
	add_child(_mesh)


func _floor_color() -> Color:
	match str(b.tipo):
		"torre_escritorios", "sede_governo", "delegacia", "estacao", "universidade":
			return Color("#8c8f93")
		"hospital", "escola":
			return Color("#c3c9cc")
		"fabrica", "armazem", "bombeiros", "mercado":
			return Color("#77736c")
	return Color("#8d6e52")


## Retângulo menos um buraco (até 4 tiras).
static func _minus(r: Rect2, hole: Rect2) -> Array:
	if hole.size.x <= 0.0 or not r.intersects(hole):
		return [r]
	var h := r.intersection(hole)
	var out := []
	if h.position.y > r.position.y:
		out.append(Rect2(r.position.x, r.position.y, r.size.x, h.position.y - r.position.y))
	if h.end.y < r.end.y:
		out.append(Rect2(r.position.x, h.end.y, r.size.x, r.end.y - h.end.y))
	if h.position.x > r.position.x:
		out.append(Rect2(r.position.x, h.position.y, h.position.x - r.position.x, h.size.y))
	if h.end.x < r.end.x:
		out.append(Rect2(h.end.x, h.position.y, r.end.x - h.end.x, h.size.y))
	return out


func _slab(st: SurfaceTool, r: Rect2, y: float, t: float, top_c: Color, bottom_c: Color) -> void:
	var c := Vector3(r.get_center().x, y + t * 0.5, r.get_center().y)
	var size := Vector3(r.size.x, t, r.size.y)
	_box_mesh(st, c, size, top_c, bottom_c)
	_collider(c, size, Vector3.ZERO)


func _wall(st: SurfaceTool, a: Vector2, b2: Vector2, y0: float, h: float, col: Color) -> void:
	var L := a.distance_to(b2)
	if L < 0.05:
		return
	var c := Vector3((a.x + b2.x) * 0.5, y0 + h * 0.5, (a.y + b2.y) * 0.5)
	var along_x := absf(b2.x - a.x) >= absf(b2.y - a.y)
	var size := Vector3(L + ESP, h, ESP) if along_x else Vector3(ESP, h, L + ESP)
	_box_mesh(st, c, size, col, col)
	_collider(c, size, Vector3.ZERO)


## Dois lances: o primeiro sobe da frente para os fundos pela esquerda até o patamar do meio; o
## segundo volta pela direita até o patamar da frente do pavimento de cima.
func _stairs(st: SurfaceTool, core: Rect2, y0: float, fh: float, col: Color) -> void:
	var z_front := core.position.y + PATAMAR
	var z_back := core.end.y - PATAMAR
	var run := z_back - z_front
	var half := fh * 0.5
	var mid_y := y0 + half
	# patamar do meio (nos fundos do núcleo)
	_slab(st, Rect2(core.position.x, z_back, core.size.x, PATAMAR), mid_y - LAJE, LAJE, col, COR_TETO)
	for k in 2:
		var x := core.position.x + LANCE_W * 0.5 if k == 0 else core.end.x - LANCE_W * 0.5
		var ya := y0 if k == 0 else mid_y
		var yb := mid_y if k == 0 else y0 + fh
		var za := z_front if k == 0 else z_back
		var zb := z_back if k == 0 else z_front
		_flight(st, x, LANCE_W, za, zb, ya, yb, col)


## Um lance: degraus (só desenho) sobre uma laje inclinada; a colisão é a rampa que passa pelo meio
## dos degraus (o corpo sobe deslizando, sem tropeçar em quina).
func _flight(st: SurfaceTool, x: float, width: float, za: float, zb: float, ya: float, yb: float, col: Color) -> void:
	var run := absf(zb - za)
	var rise := yb - ya
	var n := maxi(1, int(round(rise / 0.18)))
	var tread := run / n
	var sgn := signf(zb - za)
	for i in n:
		var z0 := za + sgn * tread * i
		var top := ya + rise * float(i + 1) / n
		var hgt := minf(rise / n * 2.0, top - ya + 0.01)
		_box_mesh(st, Vector3(x, top - hgt * 0.5, z0 + sgn * tread * 0.5), Vector3(width, hgt, tread), col.lightened(0.06), col)
	var length := Vector2(run, rise).length()
	var pitch := atan2(rise, run) * sgn
	var basis := Basis(Vector3.RIGHT, -pitch)
	var lift := rise / n * 0.5
	var c := Vector3(x, (ya + yb) * 0.5 - 0.1 + lift * 0.5, (za + zb) * 0.5)
	var size := Vector3(width, 0.2, length)
	_box_mesh(st, Vector3(x, (ya + yb) * 0.5 - 0.25, (za + zb) * 0.5), Vector3(width, 0.2, length), col.darkened(0.1), COR_TETO, basis)
	_collider(c, size, Vector3(-pitch, 0.0, 0.0))


func _collider(c: Vector3, size: Vector3, rot: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position = c
	cs.rotation = rot
	_body.add_child(cs)
	if world != null and rot == Vector3.ZERO:
		var aabb := AABB()
		var first := true
		for sx in [-0.5, 0.5]:
			for sy in [-0.5, 0.5]:
				for sz in [-0.5, 0.5]:
					var p: Vector3 = city_xf * (position + c + Vector3(size.x * sx, size.y * sy, size.z * sz))
					if first:
						aabb = AABB(p, Vector3.ZERO)
						first = false
					else:
						aabb = aabb.expand(p)
		world.add_static_box(aabb, key)


func _box_mesh(st: SurfaceTool, c: Vector3, size: Vector3, top_c: Color, bottom_c: Color, basis: Basis = Basis.IDENTITY) -> void:
	var h := size * 0.5
	var faces := [
		[Vector3(0, 1, 0), top_c], [Vector3(0, -1, 0), bottom_c], [Vector3(1, 0, 0), top_c.darkened(0.05)],
		[Vector3(-1, 0, 0), top_c.darkened(0.05)], [Vector3(0, 0, 1), top_c.darkened(0.08)], [Vector3(0, 0, -1), top_c.darkened(0.08)]]
	for f in faces:
		var n: Vector3 = f[0]
		var u := Vector3(n.y, n.z, n.x) if n.x == 0.0 else Vector3(0, 1, 0)
		if n.y != 0.0:
			u = Vector3(1, 0, 0)
		var v := n.cross(u)
		var center := n * h
		var eu := u * Vector3(h.x, h.y, h.z).dot(u.abs())
		var ev := v * Vector3(h.x, h.y, h.z).dot(v.abs())
		var p0 := c + basis * (center - eu - ev)
		var p1 := c + basis * (center + eu - ev)
		var p2 := c + basis * (center + eu + ev)
		var p3 := c + basis * (center - eu + ev)
		var nn := basis * n
		var order := [p0, p1, p2, p0, p2, p3] if (p1 - p0).cross(p2 - p0).dot(nn) < 0.0 else [p0, p2, p1, p0, p3, p2]
		for p in order:
			st.set_normal(nn)
			st.set_color(f[1])
			st.set_uv(Vector2.ZERO)
			st.set_uv2(Vector2.ZERO)
			st.add_vertex(p)


func dispose() -> void:
	if world != null:
		world.remove_statics(key)
