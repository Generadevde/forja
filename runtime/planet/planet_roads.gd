class_name PlanetRoads
extends RefCounted
## Estradas e caminhos do planeta (pedido de mundos, seção 13; Etapa 9, FM-10).
## - Geradas: grafo de vizinhança relativa entre os lugares habitados — dois lugares se ligam se
##   nenhum terceiro está mais perto dos dois do que eles um do outro, e se a distância cabe no
##   alcance do maior deles (aldeia 5 km … metrópole 20 km). É uma rede conexa onde há gente
##   bastante perto, sem atalhos que passam por cima de outra vila; onde o vazio é maior que o
##   alcance, não há estrada (vazio de propósito). Envolvendo cidade ou metrópole (e nenhuma aldeia)
##   é estrada; o resto é caminho de terra. O traçado escolhe, entre cinco curvas, a que sobe e desce menos e não entra
##   no mar (sem curva possível, não há estrada). Sempre o mesmo pela seed; nada é gravado.
## - Desenhadas no modo criador: `terrain.drawn_roads` (gravadas em `mundo.json`, `estradas`).
## - Viagem: `route(a, b)` acha o caminho pela rede (lugares + estradas desenhadas) — os viajantes
##   do universo passam a ir por elas quando sai mais rápido.

const LIGA_M := {"aldeia": 5000.0, "vila": 8000.0, "cidade": 14000.0, "metropole": 20000.0}
const LARGURA := {"estrada": 7.0, "caminho": 3.5}
const PASSO := 30.0
const PASSO_DESENHO := 6.0
const GRANDES := ["cidade", "metropole"]
const VELOCIDADE_MULT := 1.3          # na estrada se anda mais depressa
const LIGA_DESENHADA_M := 1500.0      # ponta de estrada desenhada a até isto de um lugar liga nele

var terrain: PlanetTerrain
var spec: PlanetSpec
var places: PlanetPlaces
var _links := {}                      # id do lugar -> [lugares vizinhos]
var _edges := {}                      # "idA|idB" -> estrada (ou {} = impossível)
var _mutex := Mutex.new()


func _init(t: PlanetTerrain, p_places: PlanetPlaces = null) -> void:
	terrain = t
	spec = t.spec
	places = p_places if p_places != null else PlanetPlaces.new(t)


## Raio da planta do lugar: dentro dele as ruas são as da cidade (a estrada começa na borda).
static func _foot(p: Dictionary) -> float:
	return float(CityPlan.PERFIS.get(str(p.tipo), CityPlan.PERFIS.get("vila", {"raio": 300.0})).get("raio", 300.0))


static func _reach(tipo: String) -> float:
	return float(LIGA_M.get(tipo, 4000.0))


## As ligações de um lugar que cabem no alcance DELE (grafo de vizinhança relativa: ninguém no
## meio do caminho). Uma ligação existe se aparece na lista de qualquer uma das duas pontas.
func links_of(p: Dictionary) -> Array:
	var id := str(p.id)
	_mutex.lock()
	var got: Variant = _links.get(id)
	_mutex.unlock()
	if got != null:
		return got
	var R := spec.radius()
	var pd := PlanetMath.of(p.dir)
	var reach := _reach(str(p.tipo))
	var cands := []
	for q in places.near(pd, reach, 800):
		if str(q.id) != id:
			cands.append([R * PlanetMath.angle(pd, PlanetMath.of(q.dir)), q, PlanetMath.of(q.dir)])
	var out := []
	for c in cands:
		var dq := float(c[0])
		var blocked := false
		for o in cands:
			if o == c or float(o[0]) >= dq:
				continue
			if R * PlanetMath.angle(c[2], o[2]) < dq:
				blocked = true
				break
		if not blocked:
			out.append(c[1])
	_mutex.lock()
	_links[id] = out
	_mutex.unlock()
	return out


## Existe estrada gerada entre os dois?
func linked(a: Dictionary, b: Dictionary) -> bool:
	return links_of(a).any(func(x: Dictionary) -> bool: return str(x.id) == str(b.id)) or links_of(b).any(func(x: Dictionary) -> bool: return str(x.id) == str(a.id))


func _edge_key(a: Dictionary, b: Dictionary) -> String:
	return "%s|%s" % ([str(a.id), str(b.id)] if str(a.id) < str(b.id) else [str(b.id), str(a.id)])


## A estrada gerada entre dois lugares (traçado calculado na primeira vez). {} = impossível.
func edge(a: Dictionary, b: Dictionary) -> Dictionary:
	var k := _edge_key(a, b)
	_mutex.lock()
	var got: Variant = _edges.get(k)
	_mutex.unlock()
	if got != null:
		return got
	var p := a if str(a.id) < str(b.id) else b
	var q := b if p == a else a
	var tipo := "estrada" if str(p.tipo) in GRANDES and str(q.tipo) in GRANDES or (str(p.tipo) in GRANDES or str(q.tipo) in GRANDES) and not ("aldeia" in [str(p.tipo), str(q.tipo)]) else "caminho"
	var pts := _trace(PlanetMath.of(p.dir), PlanetMath.of(q.dir), k)
	var out := {}
	if not pts.is_empty():
		out = {"id": "rd_" + k, "tipo": tipo, "largura": float(LARGURA[tipo]), "pontos": pts, "de": str(p.id), "para": str(q.id), "pe": [_foot(p), _foot(q)],
			"comprimento": PlanetRoute.length_of(spec, pts), "gerada": true}
	_mutex.lock()
	_edges[k] = out
	_mutex.unlock()
	return out


## Traçado: cinco curvas candidatas (reta e desvios para os dois lados); fica a que menos sobe e
## desce, sem entrar na água. Um pouco de sinuosidade natural pela seed.
func _trace(a: PackedFloat64Array, b: PackedFloat64Array, key: String) -> Array:
	var R := spec.radius()
	var dist := R * PlanetMath.angle(a, b)
	var n := maxi(2, int(ceil(dist / PASSO)))
	var side := PlanetMath.normalized(PlanetMath.cross(PlanetMath.normalized(PlanetMath.add(a, b)), PlanetMath.sub(b, a)))
	var rng := ProcRng.new(terrain.seed_value).sub("estrada:" + key)
	var wob := rng.range_f(0.0, TAU)
	var best: Array = []
	var best_cost := INF
	for off in [0.0, 0.12, -0.12, 0.25, -0.25]:
		var amp := clampf(float(off) * dist, -1500.0, 1500.0)
		var pts := []
		var cost := 0.0
		var prev_h := NAN
		var ok := true
		var steep := false
		for i in n + 1:
			var u := float(i) / float(n)
			var bump := sin(u * PI) * amp + sin(u * PI * 3.0 + wob) * minf(dist * 0.015, 60.0) * sin(u * PI)
			var d := PlanetMath.normalized(PlanetMath.mad(PlanetMath.slerp(a, b, u), side, bump / R))
			var h := terrain.height_dir(d)
			if i > 0 and i < n and h < 0.3:
				ok = false                     # mar no caminho (rio e lago do criador viram ponte)
				break
			if not is_nan(prev_h):
				var dh := absf(h - prev_h)
				cost += dh + (40.0 if dh / PASSO > 0.18 else 0.0)
				steep = steep or dh / PASSO > 0.18
			prev_h = h
			pts.append(PlanetMath.to_array(d))
		if not ok:
			continue
		cost += absf(amp) * 0.02
		if cost < best_cost:
			best_cost = cost
			best = pts
		if off == 0.0 and not steep:
			break                              # a reta já é boa: sem ladeira forte nem mar
	return best


## Estradas (geradas e desenhadas) com algum trecho a até `r` metros de `d`.
func near(d: PackedFloat64Array, r: float) -> Array:
	var R := spec.radius()
	var out := []
	var seen := {}
	for p in places.near(d, r + LIGA_M.metropole, 2000):
		if PlanetMath.angle(PlanetMath.of(p.dir), d) * R > r + _reach(str(p.tipo)):
			continue
		for q in links_of(p):
			var k := _edge_key(p, q)
			if seen.has(k):
				continue
			seen[k] = true
			if PlanetRoute.arc_distance(PlanetMath.of(p.dir), PlanetMath.of(q.dir), d) * R > r + 1600.0:
				continue
			var e := edge(p, q)
			if not e.is_empty():
				out.append(e)
	for rd in terrain.drawn_roads:
		var pts: Array = rd.pontos
		for i in range(0, pts.size(), 4):
			if R * PlanetMath.angle(PlanetMath.of(pts[i]), d) < r + 30.0:
				out.append(rd)
				break
	return out


## Estrada desenhada: reamostra o caminho a cada PASSO_DESENHO metros.
static func make_drawn(t: PlanetTerrain, id: String, caminho: Array, tipo: String) -> Dictionary:
	var R := t.spec.radius()
	var pts := []
	for i in caminho.size():
		var a := PlanetMath.of(caminho[i])
		if pts.is_empty():
			pts.append(a)
			continue
		var last: PackedFloat64Array = pts[pts.size() - 1]
		var dist := R * PlanetMath.angle(last, a)
		var n := int(floor(dist / PASSO_DESENHO))
		for k in range(1, n + 1):
			pts.append(PlanetMath.slerp(last, a, float(k) * PASSO_DESENHO / dist))
		if dist - float(n) * PASSO_DESENHO > PASSO_DESENHO * 0.4:
			pts.append(a)
	if pts.size() < 2:
		return {}
	var tp := tipo if LARGURA.has(tipo) else "caminho"
	var arr := pts.map(func(p: PackedFloat64Array) -> Array: return PlanetMath.to_array(p))
	return {"id": id, "tipo": tp, "largura": float(LARGURA[tp]), "pontos": arr, "comprimento": PlanetRoute.length_of(t.spec, arr), "gerada": false}


# ------------------------------------------------------------------ viagem pela rede

## Caminho pela rede de estradas de `a` até `b` (direções): {ok, pontos, comprimento, trechos} ou
## {ok: false}. Parte do lugar mais perto de `a` (até 3 km) e chega no lugar mais perto de `b`.
func route(a: PackedFloat64Array, b: PackedFloat64Array, max_m: float = 60000.0) -> Dictionary:
	var R := spec.radius()
	var direct := R * PlanetMath.angle(a, b)
	if direct > max_m or direct < 500.0:
		return {"ok": false}
	var sa := _nearest_place(a, 3000.0)
	var sb := _nearest_place(b, 3000.0)
	if sa.is_empty() or sb.is_empty() or str(sa.id) == str(sb.id):
		return {"ok": false}
	var limit := direct * 1.6 + 8000.0
	for attempt in 6:
		var path := _dijkstra(sa, sb, a, b, limit)
		if path.is_empty():
			return {"ok": false}
		var pts := []
		var broken := false
		for i in path.size() - 1:
			var seg := _segment(path[i], path[i + 1])
			if seg.is_empty():
				_mutex.lock()
				_edges[_edge_key(path[i], path[i + 1])] = {}
				_mutex.unlock()
				broken = true
				break
			if not pts.is_empty():
				seg = seg.slice(1)
			pts.append_array(seg)
		if broken:
			continue
		if R * PlanetMath.angle(a, PlanetMath.of(pts[0])) > 1.0:
			pts.push_front(PlanetMath.to_array(a))
		if R * PlanetMath.angle(b, PlanetMath.of(pts[pts.size() - 1])) > 1.0:
			pts.append(PlanetMath.to_array(b))
		return {"ok": true, "pontos": pts, "comprimento": PlanetRoute.length_of(spec, pts), "trechos": path.size() - 1}
	return {"ok": false}


func _nearest_place(d: PackedFloat64Array, r: float) -> Dictionary:
	var ps := places.near(d, r, 400)
	return ps[0] if not ps.is_empty() else {}


## Nós do grafo: lugares ({id, dir, tipo}) e pontas de estradas desenhadas ({id: "d:<estrada>:0|1"}).
func _neighbors(n: Dictionary) -> Array:
	var R := spec.radius()
	var out := []                         # [vizinho, custo estimado]
	if str(n.id).begins_with("d:"):
		var parts := str(n.id).split(":")
		for rd in terrain.drawn_roads:
			if str(rd.id) == parts[1]:
				var other := 1 - int(parts[2])
				var pts: Array = rd.pontos
				out.append([{"id": "d:%s:%d" % [parts[1], other], "dir": pts[0 if other == 0 else pts.size() - 1], "estrada": rd}, float(rd.comprimento) / VELOCIDADE_MULT])
		for p in places.near(PlanetMath.of(n.dir), LIGA_DESENHADA_M, 200):
			out.append([p, R * PlanetMath.angle(PlanetMath.of(n.dir), PlanetMath.of(p.dir))])
		return out
	# As ligações do próprio lugar e as dos lugares de alcance maior que apontam para ele.
	var nid := str(n.id)
	var seen := {}
	for q in links_of(n):
		seen[str(q.id)] = true
		out.append([q, R * PlanetMath.angle(PlanetMath.of(n.dir), PlanetMath.of(q.dir)) * 1.15 / VELOCIDADE_MULT])
	for q2 in _back_links(n):
		if not seen.has(str(q2.id)):
			out.append([q2, R * PlanetMath.angle(PlanetMath.of(n.dir), PlanetMath.of(q2.dir)) * 1.15 / VELOCIDADE_MULT])
	for rd2 in terrain.drawn_roads:
		var pts2: Array = rd2.pontos
		for end in 2:
			var ed := PlanetMath.of(pts2[0 if end == 0 else pts2.size() - 1])
			var dd := R * PlanetMath.angle(PlanetMath.of(n.dir), ed)
			if dd < LIGA_DESENHADA_M:
				out.append([{"id": "d:%s:%d" % [str(rd2.id), end], "dir": pts2[0 if end == 0 else pts2.size() - 1], "estrada": rd2}, dd])
	return out


## Lugares de alcance maior que o deste que se ligam a ele (a ligação que só aparece do lado do
## maior). Com memória por lugar.
func _back_links(n: Dictionary) -> Array:
	var key := "b" + str(n.id)
	_mutex.lock()
	var got: Variant = _links.get(key)
	_mutex.unlock()
	if got != null:
		return got
	var R := spec.radius()
	var nid := str(n.id)
	var my := _reach(str(n.tipo))
	var out := []
	if my < LIGA_M.metropole:
		for q2 in places.near(PlanetMath.of(n.dir), LIGA_M.metropole, 1200):
			if str(q2.id) == nid or _reach(str(q2.tipo)) <= my:
				continue
			if R * PlanetMath.angle(PlanetMath.of(n.dir), PlanetMath.of(q2.dir)) <= _reach(str(q2.tipo)) and links_of(q2).any(func(x: Dictionary) -> bool: return str(x.id) == nid):
				out.append(q2)
	_mutex.lock()
	_links[key] = out
	_mutex.unlock()
	return out


func _dijkstra(sa: Dictionary, sb: Dictionary, a: PackedFloat64Array, b: PackedFloat64Array, limit: float) -> Array:
	var R := spec.radius()
	var dist := {str(sa.id): 0.0}
	var prio := {str(sa.id): R * PlanetMath.angle(PlanetMath.of(sa.dir), b) / VELOCIDADE_MULT}
	var came := {}
	var nodes := {str(sa.id): sa}
	var open := [str(sa.id)]
	var closed := {}
	var expanded := 0
	while not open.is_empty() and expanded < 250:
		var bi := 0
		for i in open.size():
			if float(prio[open[i]]) < float(prio[open[bi]]):
				bi = i
		var cur: String = open[bi]
		open.remove_at(bi)
		if closed.has(cur):
			continue
		closed[cur] = true
		expanded += 1
		if cur == str(sb.id):
			var path := [nodes[cur]]
			while came.has(cur):
				cur = came[cur]
				path.push_front(nodes[cur])
			return path
		for nb in _neighbors(nodes[cur]):
			var q: Dictionary = nb[0]
			var qid := str(q.id)
			var qd := PlanetMath.of(q.dir)
			if R * (PlanetMath.angle(a, qd) + PlanetMath.angle(qd, b)) > limit:
				continue
			var nd := float(dist[cur]) + float(nb[1])
			if not dist.has(qid) or nd < float(dist[qid]):
				dist[qid] = nd
				prio[qid] = nd + R * PlanetMath.angle(qd, b) / VELOCIDADE_MULT      # A*: estimativa pela reta
				came[qid] = cur
				nodes[qid] = q
				open.append(qid)
	return []


## Os pontos de um trecho entre dois nós, na ordem de n1 para n2 ([] = sem estrada possível).
func _segment(n1: Dictionary, n2: Dictionary) -> Array:
	var i1 := str(n1.id)
	var i2 := str(n2.id)
	if i1.begins_with("d:") and i2.begins_with("d:") and i1.split(":")[1] == i2.split(":")[1]:
		var pts: Array = (n1.estrada as Dictionary).pontos.duplicate()
		if int(i1.split(":")[2]) == 1:
			pts.reverse()
		return pts
	if i1.begins_with("d:") or i2.begins_with("d:"):
		return [n1.dir, n2.dir]          # ligação curta de uma ponta desenhada a um lugar
	var e := edge(n1, n2)
	if e.is_empty():
		return []
	var p: Array = (e.pontos as Array).duplicate()
	if str(e.de) != i1:
		p.reverse()
	return p
