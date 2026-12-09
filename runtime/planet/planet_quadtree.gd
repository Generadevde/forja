class_name PlanetQuadtree
extends RefCounted
## Quadtree de cada face da esfera cúbica (Anexo VI, §193). Um nó é (face, nível, x, y): no
## nível L a face tem 2^L × 2^L nós. Nada é alocado: o nó é um número (chave de 64 bits) e tudo
## é calculado — subdividir só onde precisa de detalhe é escolher quais nós olhar.
##
## Vizinhos atravessam as arestas entre faces (o parâmetro equiangular é o mesmo dos dois lados
## da aresta, então os nós de mesmo nível se encontram certinho).

const MAX_NIVEL := 26


static func key(face: int, level: int, x: int, y: int) -> int:
	return (face << 58) | (level << 52) | (x << 26) | y


static func unkey(k: int) -> Dictionary:
	return {"face": (k >> 58) & 7, "nivel": (k >> 52) & 63, "x": (k >> 26) & 0x3FFFFFF, "y": k & 0x3FFFFFF}


static func node(face: int, level: int, x: int, y: int) -> Dictionary:
	return {"face": face, "nivel": level, "x": x, "y": y}


## Nó do nível L que contém a direção d.
static func node_at(d: PackedFloat64Array, level: int) -> Dictionary:
	var fst := PlanetMath.dir_to_face(d)
	var n := 1 << level
	var x := clampi(int(floor((float(fst[1]) + 1.0) * 0.5 * n)), 0, n - 1)
	var y := clampi(int(floor((float(fst[2]) + 1.0) * 0.5 * n)), 0, n - 1)
	return node(int(fst[0]), level, x, y)


## Limites em (s, t): [s0, t0, s1, t1].
static func bounds(nd: Dictionary) -> PackedFloat64Array:
	var w := 2.0 / float(1 << int(nd.nivel))
	var s0 := -1.0 + w * int(nd.x)
	var t0 := -1.0 + w * int(nd.y)
	return PackedFloat64Array([s0, t0, s0 + w, t0 + w])


static func center_dir(nd: Dictionary) -> PackedFloat64Array:
	var b := bounds(nd)
	return PlanetMath.face_to_dir(int(nd.face), (b[0] + b[2]) * 0.5, (b[1] + b[3]) * 0.5)


static func contains(nd: Dictionary, d: PackedFloat64Array) -> bool:
	var fst := PlanetMath.dir_to_face(d)
	if int(fst[0]) != int(nd.face):
		return false
	var b := bounds(nd)
	return float(fst[1]) >= b[0] - 1e-12 and float(fst[1]) <= b[2] + 1e-12 and float(fst[2]) >= b[1] - 1e-12 and float(fst[2]) <= b[3] + 1e-12


## Tamanho aproximado do lado do nó na superfície (metros), medido entre os meios das arestas.
static func edge_m(spec: PlanetSpec, nd: Dictionary) -> float:
	var b := bounds(nd)
	var tm := (b[1] + b[3]) * 0.5
	var a := PlanetMath.face_to_dir(int(nd.face), b[0], tm)
	var c := PlanetMath.face_to_dir(int(nd.face), b[2], tm)
	return spec.radius() * PlanetMath.angle(a, c)


static func children(nd: Dictionary) -> Array:
	var l := int(nd.nivel) + 1
	var x := int(nd.x) * 2
	var y := int(nd.y) * 2
	return [node(nd.face, l, x, y), node(nd.face, l, x + 1, y), node(nd.face, l, x, y + 1), node(nd.face, l, x + 1, y + 1)]


static func parent(nd: Dictionary) -> Dictionary:
	if int(nd.nivel) == 0:
		return {}
	return node(nd.face, int(nd.nivel) - 1, int(nd.x) >> 1, int(nd.y) >> 1)


## Vizinho do mesmo nível: dir 0 = +s, 1 = −s, 2 = +t, 3 = −t. Na borda da face, cai na face
## vizinha (um ponto logo além do meio da aresta é localizado do outro lado).
static func neighbor(nd: Dictionary, dir: int) -> Dictionary:
	var n := 1 << int(nd.nivel)
	var x := int(nd.x) + (1 if dir == 0 else (-1 if dir == 1 else 0))
	var y := int(nd.y) + (1 if dir == 2 else (-1 if dir == 3 else 0))
	if x >= 0 and x < n and y >= 0 and y < n:
		return node(nd.face, nd.nivel, x, y)
	var b := bounds(nd)
	var w := b[2] - b[0]
	var eps := minf(w * 0.25, 1e-6)
	var s := (b[0] + b[2]) * 0.5
	var t := (b[1] + b[3]) * 0.5
	match dir:
		0: s = b[2] + eps
		1: s = b[0] - eps
		2: t = b[3] + eps
		3: t = b[1] - eps
	return node_at(PlanetMath.face_to_dir(int(nd.face), s, t), int(nd.nivel))


## Nós a mostrar em volta de um ponto: subdivide enquanto o nó for grande para a distância
## (lado > distância × fator) até o nível máximo pedido. Devolve as folhas.
static func select(spec: PlanetSpec, eye: PackedFloat64Array, max_level: int, factor: float = 1.0, budget: int = 4000, min_level: int = 0) -> Array:
	var out := []
	var stack := []
	for f in PlanetMath.FACES:
		stack.append(node(f, 0, 0, 0))
	while not stack.is_empty():
		var nd: Dictionary = stack.pop_back()
		var size := edge_m(spec, nd)
		var cdir := center_dir(nd)
		var cpos := PlanetMath.scale(cdir, spec.radius())
		var dist := maxf(PlanetMath.distance(eye, cpos) - size * 0.75, 1.0)
		if int(nd.nivel) < min_level or (int(nd.nivel) < max_level and size > dist * factor and out.size() + stack.size() < budget):
			for ch in children(nd):
				stack.append(ch)
		else:
			out.append(nd)
	return out
