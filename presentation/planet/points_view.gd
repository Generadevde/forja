class_name PointsView
extends Node3D
## Os pontos de interesse do mundo desenhados em volta de quem joga (pedido de mundos, seções 9 e
## 11): cada ponto vira UMA malha, montada com as peças da sua composição assentadas no chão.
## Entram e saem pela distância de cada escala (o pequeno a ~300 m, o extraordinário a quilômetros);
## no máximo um ponto montado por quadro, do mais perto para o mais longe. Cada ponto tem o seu
## referencial tangente fixo no planeta, como as cidades.

var terrain: PlanetTerrain
var points: WorldPoints
var frame: LocalFrame
var stats := {"visiveis": 0, "fila": 0, "montados": 0, "triangulos": 0}
var _nodes := {}          # id -> {node, frame, ponto, tris}
var _queue: Array = []
var _t := 99.0
var _mat: Material
var zones_dirty := false      # entrou ou saiu um ponto médio ou maior: as zonas sem mato mudaram


func setup(t: PlanetTerrain, pts: WorldPoints, fr: LocalFrame) -> void:
	terrain = t
	points = pts
	frame = fr
	_mat = PlanetShading.material("disabled", false)


func update(focus: Vector3, dt: float, enabled: bool = true) -> void:
	_t += dt
	if _t >= 0.6:
		_t = 0.0
		var want := {}
		if enabled:
			var fd := PlanetMath.normalized(frame.to_global(focus))
			for e in WorldPoints.ESCALAS:
				for p in points.near(fd, float(points.scale_cfg(e).get("desenhar_m", 300.0)), [e], 2500):
					want[str(p.id)] = p
		for id in _nodes.keys():
			if not want.has(id):
				(_nodes[id].node as Node).queue_free()
				if str(_nodes[id].ponto.escala) != "pequeno":
					zones_dirty = true
				stats.triangulos = int(stats.triangulos) - int(_nodes[id].tris)
				_nodes.erase(id)
		_queue = []
		for id2 in want:
			if not _nodes.has(id2):
				_queue.append(want[id2])
		# `near` já devolve do mais perto ao mais longe dentro de cada escala; os grandes vêm depois,
		# mas são poucos. Monta primeiro o que está mais perto.
		var R := terrain.spec.radius()
		var fd2 := PlanetMath.normalized(frame.to_global(focus))
		_queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return PlanetMath.angle(PlanetMath.of(a.dir), fd2) * R - float(a.raio) < PlanetMath.angle(PlanetMath.of(b.dir), fd2) * R - float(b.raio))
	if not _queue.is_empty():
		_build(_queue.pop_front())
	stats.visiveis = _nodes.size()
	stats.fila = _queue.size()


## Monta já tudo o que está na fila (capturas e testes).
func flush() -> void:
	while not _queue.is_empty():
		_build(_queue.pop_front())
	stats.visiveis = _nodes.size()
	stats.fila = 0


func _build(p: Dictionary) -> void:
	var id := str(p.id)
	if _nodes.has(id):
		return
	var cf := LocalFrame.at_global(terrain.spec, PlanetMath.of(p.dir), float(p.get("altura", 0.0)))
	var pg := PlanetGround.new(terrain, cf)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 0
	for pc in WorldCompositions.expand(str(p.composicao), int(p.semente)):
		var x := float(pc.x)
		var z := float(pc.z)
		var y := pg.surface_at(x, z)
		if y < -float(p.get("altura", 0.0)) + 0.4:
			continue                       # caiu na água: essa peça não nasce
		PieceMeshes.append(st, str(pc.peca), Vector3(x, y, z), float(pc.rot), float(pc.s), terrain.tint_ground)
		n += 1
	if n == 0:
		_nodes[id] = {"node": Node3D.new(), "frame": cf, "ponto": p, "tris": 0}
		add_child(_nodes[id].node)
		return
	st.generate_normals()
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.name = id
	mi.mesh = mesh
	mi.material_override = _mat
	mi.transform = cf.rebase_transform(frame)
	add_child(mi)
	var tris := mesh.surface_get_array_len(0) / 3
	_nodes[id] = {"node": mi, "frame": cf, "ponto": p, "tris": tris}
	if str(p.escala) != "pequeno":
		zones_dirty = true
	stats.montados = int(stats.montados) + 1
	stats.triangulos = int(stats.triangulos) + tris


## O chão mudou (pincel do modo criador): desmonta tudo e monta de novo, assentado.
func reseat() -> void:
	for id in _nodes:
		(_nodes[id].node as Node).queue_free()
	_nodes.clear()
	stats.triangulos = 0
	_t = 99.0


## Zonas sem mato: [[direção, cosseno do raio]] dos pontos médios e maiores montados.
func tree_zones() -> Array:
	var out := []
	var R := terrain.spec.radius()
	for id in _nodes:
		var p: Dictionary = _nodes[id].ponto
		if str(p.escala) != "pequeno" and str(p.tipo) != "bosque_antigo" and str(p.tipo) != "arvore_colossal":
			out.append([PlanetMath.of(p.dir), cos(minf(float(p.raio) * 0.9 + 3.0, 120.0) / R)])
	return out


func rebase(nf: LocalFrame) -> void:
	frame = nf
	for id in _nodes:
		(_nodes[id].node as Node3D).transform = (_nodes[id].frame as LocalFrame).rebase_transform(nf)


## O ponto montado mais perto de uma posição local (para "o que é isto?"): {ponto, dist} ou vazio.
func nearest(local: Vector3) -> Dictionary:
	var best := {}
	var bd := INF
	for id in _nodes:
		var d := ((_nodes[id].node as Node3D).position - local).length() - float(_nodes[id].ponto.raio)
		if d < bd:
			bd = d
			best = {"ponto": _nodes[id].ponto, "dist": maxf(d, 0.0)}
	return best
