class_name RoutePlanner
extends RefCounted
## Rotas no Mundo Principal (Era dos Universos Vivos §15, Etapa 2): navegação hierárquica, nunca
## uma malha de navegação do continente inteiro. Entre dois lugares: A* numa grade grossa (CELL m)
## só no corredor entre eles, custo pela inclinação, água e montanha intransitáveis a pé. O
## caminho resultante é uma lista de pontos globais; perto do personagem, ele anda de ponto em
## ponto (o desvio fino é da física de sempre).

const CELL := 160.0
const MAX_NODES := 60000

var terrain: TerrainGenerator


func _init(t: TerrainGenerator) -> void:
	terrain = t


## Dá para pisar a pé nesta célula?
func walkable(x: float, z: float) -> bool:
	var h := terrain.surface_at(x, z)
	if h < 0.3:
		return false
	var s := absf(terrain.surface_at(x + 24.0, z) - h) + absf(terrain.surface_at(x, z + 24.0) - h)
	return s < 22.0 and h < 650.0


func _cost(a: Vector2i, b: Vector2i) -> float:
	var pa := Vector2(a) * CELL
	var pb := Vector2(b) * CELL
	var climb := absf(terrain.surface_at(pb.x, pb.y) - terrain.surface_at(pa.x, pa.y))
	return pa.distance_to(pb) + climb * 6.0


## Rota a pé de `from` a `to` (posições globais x,z). Vazio = não há caminho a pé no corredor.
func route(from: Vector2, to: Vector2, margin: float = 4000.0) -> Array:
	var s := Vector2i(roundi(from.x / CELL), roundi(from.y / CELL))
	var g := Vector2i(roundi(to.x / CELL), roundi(to.y / CELL))
	var lo := Vector2i(mini(s.x, g.x) - int(margin / CELL), mini(s.y, g.y) - int(margin / CELL))
	var hi := Vector2i(maxi(s.x, g.x) + int(margin / CELL), maxi(s.y, g.y) + int(margin / CELL))
	var heap: Array = [[0.0, s]]        # fila de prioridade (min-heap) com remoção preguiçosa
	var came := {}
	var gscore := {s: 0.0}
	var closed := {}
	var expanded := 0
	var ok_cache := {}
	while not heap.is_empty() and expanded < MAX_NODES:
		var cur: Vector2i = _pop(heap)[1]
		if closed.has(cur):
			continue
		if cur == g:
			return _smooth(_path(came, cur, from, to))
		closed[cur] = true
		expanded += 1
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				if dx == 0 and dz == 0:
					continue
				var n := Vector2i(cur.x + dx, cur.y + dz)
				if n.x < lo.x or n.y < lo.y or n.x > hi.x or n.y > hi.y or closed.has(n):
					continue
				if not ok_cache.has(n):
					ok_cache[n] = n == g or walkable(n.x * CELL, n.y * CELL)
				if not bool(ok_cache[n]):
					continue
				var tg := float(gscore[cur]) + _cost(cur, n)
				if tg < float(gscore.get(n, INF)):
					came[n] = cur
					gscore[n] = tg
					_push(heap, [tg + Vector2(n - g).length() * CELL, n])
	return []


func _push(h: Array, item: Array) -> void:
	h.append(item)
	var i := h.size() - 1
	while i > 0:
		var p := (i - 1) / 2
		if float(h[p][0]) <= float(h[i][0]):
			break
		var t: Array = h[p]
		h[p] = h[i]
		h[i] = t
		i = p


func _pop(h: Array) -> Array:
	var top: Array = h[0]
	var last: Array = h.pop_back()
	if not h.is_empty():
		h[0] = last
		var i := 0
		while true:
			var l := i * 2 + 1
			var r := l + 1
			var m := i
			if l < h.size() and float(h[l][0]) < float(h[m][0]):
				m = l
			if r < h.size() and float(h[r][0]) < float(h[m][0]):
				m = r
			if m == i:
				break
			var t: Array = h[m]
			h[m] = h[i]
			h[i] = t
			i = m
	return top


func _path(came: Dictionary, cur: Vector2i, from: Vector2, to: Vector2) -> Array:
	var pts := [to]
	var c := cur
	while came.has(c):
		c = came[c]
		pts.push_front(Vector2(c) * CELL)
	pts[0] = from
	return pts


## Junta trechos retos (menos pontos para guardar e seguir).
func _smooth(pts: Array) -> Array:
	if pts.size() <= 2:
		return pts.map(func(p: Vector2) -> Array: return [p.x, p.y])
	var out := [pts[0]]
	for i in range(1, pts.size() - 1):
		var a: Vector2 = out[-1]
		var b: Vector2 = pts[i]
		var c: Vector2 = pts[i + 1]
		if absf((b - a).normalized().dot((c - b).normalized())) < 0.995:
			out.append(b)
	out.append(pts[-1])
	return out.map(func(p: Vector2) -> Array: return [p.x, p.y])


static func length(rota: Array) -> float:
	var t := 0.0
	for i in range(1, rota.size()):
		t += Vector2(float(rota[i][0]), float(rota[i][1])).distance_to(Vector2(float(rota[i - 1][0]), float(rota[i - 1][1])))
	return t


## Ponto da rota depois de `dist` metros e o índice do próximo ponto.
static func point_at(rota: Array, dist: float) -> Dictionary:
	var left := maxf(dist, 0.0)
	for i in range(1, rota.size()):
		var a := Vector2(float(rota[i - 1][0]), float(rota[i - 1][1]))
		var b := Vector2(float(rota[i][0]), float(rota[i][1]))
		var seg := a.distance_to(b)
		if left <= seg:
			return {"pos": a.lerp(b, left / maxf(seg, 0.001)), "proximo": i}
		left -= seg
	var last: Array = rota[-1]
	return {"pos": Vector2(float(last[0]), float(last[1])), "proximo": rota.size() - 1}


## Distância ao longo da rota do ponto mais próximo de `p` (para continuar de onde o corpo parou).
static func progress_of(rota: Array, p: Vector2) -> float:
	var best := INF
	var best_d := 0.0
	var acc := 0.0
	for i in range(1, rota.size()):
		var a := Vector2(float(rota[i - 1][0]), float(rota[i - 1][1]))
		var b := Vector2(float(rota[i][0]), float(rota[i][1]))
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		var d := q.distance_to(p)
		if d < best:
			best = d
			best_d = acc + a.distance_to(q)
		acc += a.distance_to(b)
	return best_d


## Conduz um corpo pela rota (intenção de andar, como a do jogador): mira 30 m à frente no
## caminho. `walk_ms` > 0: anda nessa velocidade (a mesma da viagem em dados, para o corpo não
## andar mais rápido que o dado). Devolve o progresso atualizado (nunca volta para trás).
static func steer(e: EntityState, w: SimWorld, rota: Array, progresso: float, walk_ms: float = 0.0) -> float:
	var eg := w.to_global(e.position)
	var prog := maxf(progresso, progress_of(rota, Vector2(eg.x, eg.z)))
	var tgt: Vector2 = point_at(rota, prog + 30.0).pos
	var tl := w.to_local(Vector3(tgt.x, 0.0, tgt.y))
	var dir := Vector3(tl.x - e.position.x, 0.0, tl.z - e.position.z).normalized()
	var it := e.intent
	it.move_basis_yaw = 0.0
	var mag := 1.0
	if walk_ms > 0.0:
		mag = clampf(walk_ms / maxf(e.props.num("velocidade", 6.0), 0.1), 0.15, 1.0)
	it.move = Vector2(dir.x, -dir.z) * mag
	it.sprint = false
	it.aim_dir = dir
	return prog

