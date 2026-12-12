class_name WorldBuilds
extends RefCounted
## Construções do mundo feitas por peças (Etapa 9, CN-01 a CN-03): cada OBRA tem uma âncora no
## planeta (direção e altura) e peças no referencial tangente dela — parede, piso, telhado, porta,
## janela, escada, coluna, cerca, cubo, rampa — com posição, giro, escala, espelho, material e cor.
## Gravadas em `construcoes.json` na pasta do mundo (fora do mundo.json, que fica leve). As peças e
## as plantas prontas vêm de `content/procgen/construcao.json` e `plantas.json`; as plantas do
## jogador ficam em `user://forja/plantas.json`.
## Só dados e geometria (caixas para colisão e mira); quem desenha é a apresentação.

const ARQUIVO := "construcoes.json"
const PLANTAS_USUARIO := "user://forja/plantas.json"
const RAIO_OBRA := 40.0              # peça nova a até isto de uma obra entra nela

var path := ""
var spec: PlanetSpec
var obras: Array = []
var next_id := 1
var user_plants_path := PLANTAS_USUARIO


static func cfg() -> Dictionary:
	return ProcLibrary.shared().section("construcao")


static func pieces_def() -> Dictionary:
	return cfg().get("pecas", {})


static func open(world_dir: String, p_spec: PlanetSpec) -> WorldBuilds:
	var b := WorldBuilds.new()
	b.spec = p_spec
	b.path = world_dir.path_join(ARQUIVO) if not world_dir.is_empty() else ""
	if not b.path.is_empty():
		var r := AtomicFile.read_json(b.path)
		if r.ok and r.data is Dictionary:
			b.obras = ((r.data as Dictionary).get("obras", []) as Array).filter(func(o: Variant) -> bool: return o is Dictionary and o.get("dir") is Array)
			b.next_id = int((r.data as Dictionary).get("proxima", b.obras.size() + 1))
	return b


func save() -> Error:
	if path.is_empty():
		return OK
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	return AtomicFile.write_json(path, {"forja_construcoes": 1, "proxima": next_id, "obras": obras})


func is_empty() -> bool:
	return obras.is_empty()


func snapshot() -> Array:
	return obras.duplicate(true)


func restore(list: Array) -> void:
	obras = list.duplicate(true)


func get_obra(id: String) -> Dictionary:
	for o in obras:
		if str(o.id) == id:
			return o
	return {}


## A obra mais perto de `d` (até `raio` metros da âncora), ou vazio.
func obra_near(d: PackedFloat64Array, raio: float = RAIO_OBRA) -> Dictionary:
	var best := {}
	var bd := raio
	for o in obras:
		var dist := spec.radius() * PlanetMath.angle(d, PlanetMath.of(o.dir))
		if dist < bd:
			bd = dist
			best = o
	return best


func new_obra(d: PackedFloat64Array, altura: float, nome: String = "") -> Dictionary:
	var o := {"id": "obra_%d" % next_id, "nome": nome if not nome.is_empty() else "Obra %d" % next_id, "dir": PlanetMath.to_array(d), "altura": altura,
		"modo": "fisica", "funcao": "", "pecas": []}
	next_id += 1
	obras.append(o)
	return o


func remove_obra(id: String) -> bool:
	var n := obras.size()
	obras = obras.filter(func(o: Dictionary) -> bool: return str(o.id) != id)
	return obras.size() != n


## Referencial da obra: tangente na âncora, origem na altura da âncora.
func frame_of(o: Dictionary) -> LocalFrame:
	return LocalFrame.at_global(spec, PlanetMath.of(o.dir), float(o.get("altura", 0.0)))


static func make_piece(tipo: String, pos: Vector3, giro: float = 0.0, escala: Vector3 = Vector3.ONE, espelho: bool = false, material: String = "", cor: String = "") -> Dictionary:
	var p := {"tipo": tipo, "pos": [pos.x, pos.y, pos.z], "giro": giro, "escala": [escala.x, escala.y, escala.z]}
	if espelho:
		p["espelho"] = true
	if not material.is_empty():
		p["material"] = material
	if not cor.is_empty():
		p["cor"] = cor
	return p


func add_piece(o: Dictionary, p: Dictionary) -> int:
	if not pieces_def().has(str(p.get("tipo", ""))):
		return -1
	(o.pecas as Array).append(p)
	return (o.pecas as Array).size() - 1


func remove_piece(o: Dictionary, i: int) -> bool:
	if i < 0 or i >= (o.pecas as Array).size():
		return false
	(o.pecas as Array).remove_at(i)
	if (o.pecas as Array).is_empty():
		remove_obra(str(o.id))
	return true


# ------------------------------------------------------------------ plantas (CN-03)

## Plantas da FORJA e as suas: {id: {nome, modo, funcao, pecas}}.
func blueprints() -> Dictionary:
	var out: Dictionary = (ProcLibrary.shared().section("plantas").get("lista", {}) as Dictionary).duplicate(true)
	var r := AtomicFile.read_plain_json(user_plants_path)
	if r.ok and r.data is Dictionary:
		for k in (r.data as Dictionary).get("lista", {}):
			out[k] = r.data.lista[k]
	return out


## Põe uma planta inteira numa obra nova, girada `giro` graus. Devolve a obra.
func place_blueprint(planta: Dictionary, d: PackedFloat64Array, altura: float, giro: float = 0.0) -> Dictionary:
	var o := new_obra(d, altura, str(planta.get("nome", "")))
	o.modo = str(planta.get("modo", "fisica"))
	o.funcao = str(planta.get("funcao", ""))
	var basis := Basis(Vector3.UP, deg_to_rad(giro))
	for pc in planta.get("pecas", []):
		var p: Dictionary = (pc as Dictionary).duplicate(true)
		var v := basis * _v3(p.get("pos", [0, 0, 0]))
		p.pos = [v.x, v.y, v.z]
		p.giro = float(p.get("giro", 0.0)) + giro
		add_piece(o, p)
	return o


## Guarda uma obra como planta sua (aparece em `blueprints`). Devolve o id da planta.
func save_blueprint(o: Dictionary, nome: String) -> String:
	var r := AtomicFile.read_plain_json(user_plants_path)
	var data: Dictionary = r.data if r.ok and r.data is Dictionary else {}
	if typeof(data.get("lista")) != TYPE_DICTIONARY:
		data["lista"] = {}
	var id := "minha_" + nome.to_lower().replace(" ", "_").validate_filename()
	data.lista[id] = {"nome": nome, "modo": str(o.get("modo", "fisica")), "funcao": str(o.get("funcao", "")), "pecas": (o.pecas as Array).duplicate(true)}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(user_plants_path.get_base_dir()))
	AtomicFile.write_plain_json(user_plants_path, data)
	return id


# ------------------------------------------------------------------ geometria

static func _v3(a: Variant) -> Vector3:
	if a is Array and (a as Array).size() >= 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.ZERO


## Transformação da peça no referencial da obra (posição, giro, escala, espelho).
static func piece_transform(p: Dictionary) -> Transform3D:
	var sc := _v3(p.get("escala", [1, 1, 1]))
	if bool(p.get("espelho", false)):
		sc.x = -sc.x
	return Transform3D(Basis(Vector3.UP, deg_to_rad(float(p.get("giro", 0.0)))).scaled(sc), _v3(p.get("pos", [0, 0, 0])))


## Caixas de uma peça no referencial da obra: [[Transform3D, meia-medida Vector3]].
static func piece_boxes(p: Dictionary) -> Array:
	var def: Dictionary = pieces_def().get(str(p.get("tipo", "")), {})
	var xf := piece_transform(p)
	var out := []
	var skip: Array = def.get("sem_colisao", [])
	var prims: Array = def.get("prims", [])
	for k in prims.size():
		if k in skip or float(k) in skip:
			continue
		var pr: Array = prims[k]
		var kind := str(pr[0])
		var local: Transform3D
		var half: Vector3
		if kind == "b":
			local = Transform3D(Basis.from_euler(Vector3(0.0, deg_to_rad(float(pr[8])), deg_to_rad(float(pr[9])))), Vector3(pr[1], pr[2], pr[3]))
			half = Vector3(pr[4], pr[5], pr[6]) * 0.5
		elif kind == "bx":
			local = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(float(pr[8]))), Vector3(pr[1], pr[2], pr[3]))
			half = Vector3(pr[4], pr[5], pr[6]) * 0.5
		else:                                   # "c": a caixa em volta do tronco
			var rr := maxf(float(pr[4]), float(pr[5]))
			local = Transform3D(Basis.IDENTITY, Vector3(pr[1], float(pr[2]) + float(pr[6]) * 0.5, pr[3]))
			half = Vector3(rr, float(pr[6]) * 0.5, rr)
		out.append([xf * local, half])
	return out


## Qual peça da obra um raio (no referencial da obra) acerta primeiro: {indice, dist} ou vazio.
static func pick(o: Dictionary, origin: Vector3, dir: Vector3, max_dist: float = 200.0) -> Dictionary:
	var best := {}
	var bd := max_dist
	var pcs: Array = o.get("pecas", [])
	for i in pcs.size():
		for bx in piece_boxes(pcs[i]):
			var t := _ray_box(origin, dir, bx[0], bx[1])
			if t >= 0.0 and t < bd:
				bd = t
				best = {"indice": i, "dist": t}
	return best


## Raio contra caixa orientada: distância ou -1.
static func _ray_box(o: Vector3, d: Vector3, xf: Transform3D, half: Vector3) -> float:
	var inv := xf.affine_inverse()
	var lo := inv * o
	var ld := inv.basis * d
	var tmin := -INF
	var tmax := INF
	for a in 3:
		if absf(ld[a]) < 1e-9:
			if lo[a] < -half[a] or lo[a] > half[a]:
				return -1.0
			continue
		var t1 := (-half[a] - lo[a]) / ld[a]
		var t2 := (half[a] - lo[a]) / ld[a]
		tmin = maxf(tmin, minf(t1, t2))
		tmax = minf(tmax, maxf(t1, t2))
	if tmax < maxf(tmin, 0.0):
		return -1.0
	# O parâmetro t é o mesmo nos dois referenciais (a transformação é afim).
	var t := tmin if tmin >= 0.0 else tmax
	return t if t >= 0.0 else -1.0


## Posições para repetir uma peça em linha de `a` até `b` (passo = largura da peça × escala).
static func line_positions(tipo: String, a: Vector3, b: Vector3, giro: float, escala: Vector3) -> Array:
	var def: Dictionary = pieces_def().get(tipo, {})
	var w := float(def.get("tamanho", [1, 1, 1])[0]) * absf(escala.x)
	var dv := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var n := maxi(1, int(round(dv.length() / maxf(w, 0.1))) + 1)
	var out := []
	for i in n:
		out.append(a + dv.normalized() * w * float(i) if dv.length() > 0.01 else a)
	return out.slice(0, 200)


## Giro (graus) que deita a peça ao longo da linha de `a` até `b` (o comprimento dela, eixo x,
## segue o arrasto): parede e cerca arrastadas ficam emendadas, não atravessadas.
static func line_giro(a: Vector3, b: Vector3, fallback: float = 0.0) -> float:
	var dv := Vector3(b.x - a.x, 0.0, b.z - a.z)
	if dv.length() < 0.5:
		return fallback
	return rad_to_deg(atan2(-dv.z, dv.x))


## Posições para preencher o retângulo de `a` a `b` com a peça (passo = largura × fundo).
static func fill_positions(tipo: String, a: Vector3, b: Vector3, escala: Vector3) -> Array:
	var def: Dictionary = pieces_def().get(tipo, {})
	var sz: Array = def.get("tamanho", [1, 1, 1])
	var w := maxf(float(sz[0]) * absf(escala.x), 0.1)
	var dz := maxf(float(sz[2]) * absf(escala.z), 0.1)
	var nx := int(floor(absf(b.x - a.x) / w)) + 1
	var nz := int(floor(absf(b.z - a.z) / dz)) + 1
	var sx := signf(b.x - a.x) if absf(b.x - a.x) > 0.01 else 1.0
	var sz2 := signf(b.z - a.z) if absf(b.z - a.z) > 0.01 else 1.0
	var out := []
	for iz in mini(nz, 40):
		for ix in mini(nx, 40):
			out.append(Vector3(a.x + sx * w * ix, a.y, a.z + sz2 * dz * iz))
	return out
