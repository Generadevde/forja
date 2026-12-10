class_name PlanetRoute
extends RefCounted
## Rotas no PLANETA (Anexo VI §205): geodésicas (arcos de círculo máximo) entre pontos, desviando do
## que o meio de viagem não atravessa — mar para quem anda, terra para barco, áreas bloqueadas pelo
## universo para quem a área bloqueia. Grafo regional: as células de um nível da quadtree, escolhido
## pela distância (a viagem inteira cabe em ~80 células de lado); A* com a distância na esfera como
## estimativa e depois "puxar o fio" (tira os zigue-zagues onde o arco direto é livre). Devolve
## pontos (direções unitárias em precisão dupla) e o comprimento na superfície, em metros.

const MAX_EXPAND := 24000
const CELLS_ACROSS := 80.0
const MIN_EDGE_M := 120.0
const FOOT_MAX_ELEV := 6500.0    # acima disso, a pé não passa (cordilheiras altas)

var terrain: PlanetTerrain
var spec: PlanetSpec
var meio := "terra"              # terra | agua | ar
var blocks: Array = []           # [{centro: [x,y,z], raio_m, meios: [..]}]
var stats := {}
var _pass := {}
var _elev := {}


func _init(t: PlanetTerrain, p_meio: String = "terra", p_blocks: Array = []) -> void:
	terrain = t
	spec = t.spec
	meio = p_meio
	blocks = p_blocks.filter(func(b: Dictionary) -> bool: return p_meio in (b.get("meios", ["terra", "agua", "ar"]) as Array))


## Rota de `a` até `b` (direções). {ok, pontos: [[x,y,z]…], comprimento, nivel, expandidos} ou
## {ok: false, motivo}.
func plan(a: PackedFloat64Array, b: PackedFloat64Array) -> Dictionary:
	var R := spec.radius()
	var dist := PlanetMath.angle(a, b) * R
	stats = {"direta_m": dist}
	if dist < 1.0:
		return _result([a, b], -1, 0)
	if not _point_ok(b):
		return {"ok": false, "motivo": "sem_caminho", "destino_inacessivel": true}
	if _terrain_free(a, b, maxf(dist / 2000.0, 50.0)):
		# O arco direto serve (voo, planície); áreas bloqueadas pequenas são contornadas por fora.
		var direct := _detour([a, b])
		if not direct.is_empty():
			return _result(direct, -1, 0)
	var face_arc := R * PI * 0.5
	var edge := clampf(dist / CELLS_ACROSS, MIN_EDGE_M, face_arc / 4.0)
	var lvl := clampi(roundi(log(face_arc / edge) / log(2.0)), 2, PlanetQuadtree.MAX_NIVEL - 2)
	var last := {}
	for attempt in 4:
		var r := _astar(a, b, lvl - attempt)
		if bool(r.ok):
			return r
		if str(r.get("motivo", "")) == "sem_caminho":
			# Células grandes podem fechar um istmo estreito: confere duas vezes mais fino, se couber.
			var n := int(stats.get("expandidos", 0))
			if n * 16 < MAX_EXPAND and lvl - attempt + 2 <= PlanetQuadtree.MAX_NIVEL - 2:
				var fine := _astar(a, b, lvl - attempt + 2)
				if bool(fine.ok) or str(fine.get("motivo", "")) == "sem_caminho":
					return fine
			return r
		last = r
	return last


func _result(points: Array, lvl: int, expanded: int) -> Dictionary:
	var out := []
	var length := 0.0
	for k in points.size():
		out.append(PlanetMath.to_array(points[k]))
		if k > 0:
			length += PlanetMath.angle(points[k - 1], points[k]) * spec.radius()
	stats.nivel = lvl
	stats.expandidos = expanded
	return {"ok": true, "pontos": out, "comprimento": length, "nivel": lvl, "expandidos": expanded}


func _key(nd: Dictionary) -> int:
	return PlanetQuadtree.key(int(nd.face), int(nd.nivel), int(nd.x), int(nd.y))


## A célula pode ser atravessada por este meio?
func passable(nd: Dictionary) -> bool:
	var k := _key(nd)
	if _pass.has(k):
		return _pass[k]
	var c := PlanetQuadtree.center_dir(nd)
	var edge := PlanetQuadtree.edge_m(spec, nd)
	var ok := _point_ok(c, edge * 0.5, edge * 0.5)
	_pass[k] = ok
	return ok


## O ponto serve a este meio? `min_r`: só conta área bloqueada desse raio para cima (as menores
## que uma célula são contornadas depois, pela geometria).
func _point_ok(d: PackedFloat64Array, pad: float = 0.0, min_r: float = 0.0) -> bool:
	if meio != "ar":
		var e := terrain.gen.elevation(d)
		if meio == "terra" and (e < 0.0 or e > FOOT_MAX_ELEV):
			return false
		if meio == "agua" and e >= 0.0:
			return false
	for bl in blocks:
		if float(bl.raio_m) < min_r:
			continue
		if PlanetMath.angle(d, PlanetMath.of(bl.centro)) * spec.radius() < float(bl.raio_m) + pad:
			return false
	return true


func _cost_factor(nd: Dictionary) -> float:
	if meio != "terra":
		return 1.0
	var k := _key(nd)
	if not _elev.has(k):
		_elev[k] = terrain.gen.elevation(PlanetQuadtree.center_dir(nd))
	return 1.0 + maxf(float(_elev[k]) - 1800.0, 0.0) / 2500.0


## O arco de `a` a `b` está livre? Áreas bloqueadas: conta exata (distância do centro ao arco);
## terreno (mar, cordilheira): amostras a cada `step` metros.
func _segment_free(a: PackedFloat64Array, b: PackedFloat64Array, step: float, min_r: float = 0.0) -> bool:
	for bl in blocks:
		if float(bl.raio_m) >= min_r and arc_distance(a, b, PlanetMath.of(bl.centro)) * spec.radius() < float(bl.raio_m):
			return false
	return _terrain_free(a, b, step)


## Só o terreno (mar para quem anda, terra para barco, cordilheira alta).
func _terrain_free(a: PackedFloat64Array, b: PackedFloat64Array, step: float) -> bool:
	if meio == "ar":
		return true
	var L := PlanetMath.angle(a, b) * spec.radius()
	var n := clampi(int(ceil(L / maxf(step, 1.0))), 1, 4000)
	for k in n + 1:
		var d := PlanetMath.slerp(a, b, float(k) / n)
		var e := terrain.gen.elevation(d)
		if meio == "terra" and (e < 0.0 or e > FOOT_MAX_ELEV):
			return false
		if meio == "agua" and e >= 0.0:
			return false
	return true


## Menor ângulo entre o ponto `c` e o arco (menor) de `a` a `b`.
static func arc_distance(a: PackedFloat64Array, b: PackedFloat64Array, c: PackedFloat64Array) -> float:
	var u := _closest_u(a, b, c)
	return PlanetMath.angle(PlanetMath.slerp(a, b, u), c)


## Parâmetro (0..1) do ponto do arco a→b mais perto de c.
static func _closest_u(a: PackedFloat64Array, b: PackedFloat64Array, c: PackedFloat64Array) -> float:
	var ab := PlanetMath.angle(a, b)
	if ab < 1e-12:
		return 0.0
	var n := PlanetMath.cross(a, b)
	var nl := PlanetMath.length(n)
	if nl < 1e-15:
		return 0.0
	n = PlanetMath.scale(n, 1.0 / nl)
	var p := PlanetMath.sub(c, PlanetMath.scale(n, PlanetMath.dot(c, n)))
	if PlanetMath.length(p) < 1e-15:
		return 0.0
	var q := PlanetMath.normalized(p)
	var aq := PlanetMath.angle(a, q)
	var qb := PlanetMath.angle(q, b)
	if absf(aq + qb - ab) < 1e-9:
		return aq / ab
	return 0.0 if PlanetMath.angle(c, a) <= PlanetMath.angle(c, b) else 1.0


func _astar(a: PackedFloat64Array, b: PackedFloat64Array, lvl: int) -> Dictionary:
	var R := spec.radius()
	var start := PlanetQuadtree.node_at(a, lvl)
	var goal := PlanetQuadtree.node_at(b, lvl)
	var ks := _key(start)
	var kg := _key(goal)
	var nodes := {ks: start}
	var g := {ks: 0.0}
	var came := {}
	var closed := {}
	var heap := Heap.new()
	heap.push(PlanetMath.angle(a, b) * R, ks)
	var expanded := 0
	while not heap.empty():
		var k: int = heap.pop()
		if closed.has(k):
			continue
		if k == kg:
			return _finish(a, b, k, came, nodes, lvl, expanded)
		closed[k] = true
		expanded += 1
		if expanded > MAX_EXPAND:
			stats.expandidos = expanded
			return {"ok": false, "motivo": "limite", "nivel": lvl}
		var nd: Dictionary = nodes[k]
		var c := PlanetQuadtree.center_dir(nd)
		for nb in _neighbors(nd):
			var kn := _key(nb)
			if closed.has(kn):
				continue
			if kn != kg and not passable(nb):
				continue
			var cn := PlanetQuadtree.center_dir(nb)
			var ng := float(g[k]) + PlanetMath.angle(c, cn) * R * _cost_factor(nb)
			if ng < float(g.get(kn, INF)):
				g[kn] = ng
				came[kn] = k
				nodes[kn] = nb
				heap.push(ng + PlanetMath.angle(cn, b) * R, kn)
	stats.expandidos = expanded
	return {"ok": false, "motivo": "sem_caminho", "nivel": lvl}


func _neighbors(nd: Dictionary) -> Array:
	var out := []
	var side := []
	for d in 4:
		var nb := PlanetQuadtree.neighbor(nd, d)
		side.append(nb)
		out.append(nb)
	# diagonais (8 vizinhos: menos zigue-zague antes de puxar o fio)
	for pair in [[0, 2], [0, 3], [1, 2], [1, 3]]:
		out.append(PlanetQuadtree.neighbor(side[pair[0]], pair[1]))
	return out


func _finish(a: PackedFloat64Array, b: PackedFloat64Array, kg: int, came: Dictionary, nodes: Dictionary, lvl: int, expanded: int) -> Dictionary:
	var cells := [kg]
	while came.has(cells[-1]):
		cells.append(came[cells[-1]])
	cells.reverse()
	var pts := [a]
	for i in range(1, cells.size() - 1):
		pts.append(PlanetQuadtree.center_dir(nodes[cells[i]]))
	pts.append(b)
	var edge := PlanetQuadtree.edge_m(spec, nodes[kg])
	var out := _detour(_pull(pts, edge * 0.25, edge * 0.5))
	if out.is_empty():
		return {"ok": false, "motivo": "sem_caminho", "nivel": lvl}
	return _result(out, lvl, expanded)


## Puxar o fio: de cada ponto, vai direto ao ponto mais adiante que se vê pelo arco livre.
func _pull(pts: Array, step: float, min_r: float) -> Array:
	if pts.size() <= 2:
		return pts
	var out := [pts[0]]
	var i := 0
	while i < pts.size() - 1:
		var j := i + 1
		while j + 1 < pts.size() and _segment_free(pts[i], pts[j + 1], step, min_r):
			j += 1
		out.append(pts[j])
		i = j
	return out


## Contorna por fora as áreas bloqueadas que um trecho atravessa: meia volta num círculo 1,5× maior,
## pelo lado de onde o trecho passa. Devolve [] se não der (áreas encavaladas, contorno no mar).
func _detour(pts: Array) -> Array:
	if blocks.is_empty():
		return pts
	var R := spec.radius()
	var out := pts.duplicate()
	var guard := 0
	var k := 0
	while k < out.size() - 1:
		var hit := {}
		for bl in blocks:
			if arc_distance(out[k], out[k + 1], PlanetMath.of(bl.centro)) * R < float(bl.raio_m):
				hit = bl
				break
		if hit.is_empty():
			k += 1
			continue
		guard += 1
		if guard > 24:
			return []
		var c := PlanetMath.of(hit.centro)
		var a: PackedFloat64Array = out[k]
		var b: PackedFloat64Array = out[k + 1]
		var q := PlanetMath.slerp(a, b, _closest_u(a, b, c))
		var along := _tangent(c, PlanetMath.sub(b, a))
		var side := _tangent(c, PlanetMath.sub(q, c))
		if PlanetMath.length(side) < 1e-12:
			side = PlanetMath.normalized(PlanetMath.cross(c, along))
		var ring := float(hit.raio_m) * 1.5 / R
		var around := []
		for step in 7:
			var th := deg_to_rad(-90.0 + 30.0 * step)
			var dirv := PlanetMath.normalized(PlanetMath.add(PlanetMath.scale(side, cos(th)), PlanetMath.scale(along, sin(th))))
			around.append(PlanetMath.normalized(PlanetMath.add(PlanetMath.scale(c, cos(ring)), PlanetMath.scale(dirv, sin(ring)))))
		# do lado de quem vem: só os pontos depois do mais perto de `a`, até o mais perto de `b`
		var ia := 0
		var ib := around.size() - 1
		for m in around.size():
			if PlanetMath.angle(around[m], a) < PlanetMath.angle(around[ia], a):
				ia = m
			if PlanetMath.angle(around[m], b) < PlanetMath.angle(around[ib], b):
				ib = m
		var ins := around.slice(mini(ia, ib), maxi(ia, ib) + 1)
		if ia > ib:
			ins.reverse()
		for m in ins.size():
			out.insert(k + 1 + m, ins[m])
	# Conferência final: nada atravessa área bloqueada e o contorno não caiu no mar (ou na terra).
	for m in out.size() - 1:
		if not _segment_free(out[m], out[m + 1], maxf(PlanetMath.angle(out[m], out[m + 1]) * R / 200.0, 50.0)):
			return []
	return out


## Componente de `v` no plano tangente em `c`, unitária (ou zero).
static func _tangent(c: PackedFloat64Array, v: PackedFloat64Array) -> PackedFloat64Array:
	var t := PlanetMath.sub(v, PlanetMath.scale(c, PlanetMath.dot(v, c)))
	var l := PlanetMath.length(t)
	return PlanetMath.scale(t, 1.0 / l) if l > 1e-15 else PackedFloat64Array([0.0, 0.0, 0.0])


# ------------------------------------------------------------------ andar na rota

## Ponto da rota a `d` metros do começo: {dir, seg, frente (direção do movimento, unitária)}.
static func point_at(spec: PlanetSpec, pontos: Array, d: float) -> Dictionary:
	var R := spec.radius()
	var acc := 0.0
	for k in range(1, pontos.size()):
		var p0 := PlanetMath.of(pontos[k - 1])
		var p1 := PlanetMath.of(pontos[k])
		var L := PlanetMath.angle(p0, p1) * R
		if acc + L >= d or k == pontos.size() - 1:
			var u := clampf((d - acc) / maxf(L, 1e-9), 0.0, 1.0)
			var p := PlanetMath.slerp(p0, p1, u)
			var ahead := PlanetMath.slerp(p0, p1, minf(u + maxf(1.0 / maxf(L, 1.0), 1e-9), 1.0)) if u < 1.0 else p1
			var fw := PlanetMath.sub(ahead, p)
			fw = PlanetMath.sub(fw, PlanetMath.scale(p, PlanetMath.dot(fw, p)))
			return {"dir": p, "seg": k - 1, "frente": PlanetMath.normalized(fw) if PlanetMath.length(fw) > 0.0 else PlanetMath.perpendicular(p)}
		acc += L
	var last := PlanetMath.of(pontos[-1]) if not pontos.is_empty() else PlanetMath.v(0, 1, 0)
	return {"dir": last, "seg": maxi(pontos.size() - 2, 0), "frente": PlanetMath.perpendicular(last)}


## Progresso de quem está em `d` perto do progresso `prog` (projeção nos trechos dali em diante;
## nunca volta para trás).
static func progress_near(spec: PlanetSpec, pontos: Array, prog: float, d: PackedFloat64Array) -> float:
	var R := spec.radius()
	var acc := 0.0
	var best := prog
	var best_ang := INF
	var looked := 0
	for k in range(1, pontos.size()):
		var p0 := PlanetMath.of(pontos[k - 1])
		var p1 := PlanetMath.of(pontos[k])
		var L := PlanetMath.angle(p0, p1) * R
		if acc + L < prog:
			acc += L
			continue
		var u := _closest_u(p0, p1, d)
		var ang := PlanetMath.angle(PlanetMath.slerp(p0, p1, u), d)
		if ang < best_ang:
			best_ang = ang
			best = acc + u * L
		acc += L
		looked += 1
		if looked >= 3:
			break
	return maxf(prog, best)


static func length_of(spec: PlanetSpec, pontos: Array) -> float:
	var L := 0.0
	for k in range(1, pontos.size()):
		L += PlanetMath.angle(PlanetMath.of(pontos[k - 1]), PlanetMath.of(pontos[k])) * spec.radius()
	return L


## Distância ao longo da rota até a primeira entrada numa área bloqueada entre `from` e `to` (ou −1).
## Por trecho: ponto do arco mais perto do centro (conta exata) e bisseção até a borda.
static func first_block(spec: PlanetSpec, pontos: Array, from: float, to: float, bl: Dictionary) -> float:
	var R := spec.radius()
	var c := PlanetMath.of(bl.centro)
	var rad := float(bl.raio_m) / R
	var acc := 0.0
	for k in range(1, pontos.size()):
		var p0 := PlanetMath.of(pontos[k - 1])
		var p1 := PlanetMath.of(pontos[k])
		var ang := PlanetMath.angle(p0, p1)
		var L := ang * R
		if acc + L < from:
			acc += L
			continue
		if acc > to:
			break
		var u0 := clampf((from - acc) / maxf(L, 1e-9), 0.0, 1.0)
		var u1 := clampf((to - acc) / maxf(L, 1e-9), 0.0, 1.0)
		var sa := PlanetMath.slerp(p0, p1, u0)
		var sb := PlanetMath.slerp(p0, p1, u1)
		if PlanetMath.angle(sa, c) < rad:
			return acc + u0 * L          # já começa dentro
		var uc := _closest_u(sa, sb, c)
		var qc := PlanetMath.slerp(sa, sb, uc)
		if PlanetMath.angle(qc, c) < rad:
			var lo := 0.0
			var hi := uc
			for it in 48:
				var mid := (lo + hi) * 0.5
				if PlanetMath.angle(PlanetMath.slerp(sa, sb, mid), c) < rad:
					hi = mid
				else:
					lo = mid
			return acc + (u0 + hi * (u1 - u0)) * L
		acc += L
	return -1.0


## Fila de prioridade simples (heap binário) para o A*.
class Heap:
	var _k: Array[float] = []
	var _v: Array[int] = []

	func empty() -> bool:
		return _k.is_empty()

	func push(key: float, val: int) -> void:
		_k.append(key)
		_v.append(val)
		var i := _k.size() - 1
		while i > 0:
			var p := (i - 1) >> 1
			if _k[p] <= _k[i]:
				break
			_swap(i, p)
			i = p

	func pop() -> int:
		var top := _v[0]
		var n := _k.size() - 1
		_k[0] = _k[n]
		_v[0] = _v[n]
		_k.resize(n)
		_v.resize(n)
		var i := 0
		while true:
			var l := i * 2 + 1
			var r := l + 1
			var m := i
			if l < n and _k[l] < _k[m]:
				m = l
			if r < n and _k[r] < _k[m]:
				m = r
			if m == i:
				break
			_swap(i, m)
			i = m
		return top

	func _swap(a: int, b: int) -> void:
		var tk := _k[a]
		_k[a] = _k[b]
		_k[b] = tk
		var tv := _v[a]
		_v[a] = _v[b]
		_v[b] = tv
