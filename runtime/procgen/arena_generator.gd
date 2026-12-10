class_name ArenaGenerator
extends RefCounted
## Gera arenas com identidade (bioma → paleta, tipos de obstáculo, luz) e simetria
## rotacional para justiça. Valida acessibilidade (preenchimento numa grade), área livre,
## spawns fora de obstáculos e orçamento de colisores/decoração.

const MAX_COLLIDERS := 40
const MAX_DECOR := 220
const CELL := 1.0

var lib: ProcLibrary


func _init(p_lib: ProcLibrary = null) -> void:
	lib = p_lib if p_lib != null else ProcLibrary.shared()


func generate(rng: ProcRng, opts: Dictionary = {}) -> Dictionary:
	var biomas := lib.section("biomas")
	var bid := str(opts.get("bioma", ""))
	if not biomas.has(bid):
		bid = str(rng.pick(biomas.keys()))
	var b: Dictionary = biomas[bid]
	var R := snappedf(rng.range_f(26.0, 34.0), 0.5)
	var center_free := rng.range_f(8.0, 11.0)
	var sym := int(rng.pick([2, 3, 4]))
	var per_sector := rng.range_i(2, 4)
	var spawn_a := rng.range_f(0, TAU)
	var spawns := _spawns({"raio": R, "spawn_angulo": spawn_a}, 8)
	var obstacles := []
	var types: Array = b.get("obstaculos", ["pilar"])
	for i in per_sector:
		var kind := str(rng.pick(types))
		var spec := _obstacle(kind, rng)
		var footprint := _footprint(spec)
		# Tenta posições até nenhuma réplica simétrica cair sobre um ponto de entrada.
		for attempt in 10:
			var ang := rng.range_f(0.0, TAU / sym)
			var dist := rng.range_f(center_free + 2.0, R - 4.0)
			var reps := []
			var clear := true
			for k in sym:
				var a := ang + TAU * k / sym
				var pos := Vector2(cos(a) * dist, sin(a) * dist)
				for sp in spawns:
					if pos.distance_to(Vector2(sp[0], sp[2])) < footprint + 3.2:
						clear = false
						break
				for o in obstacles:
					if pos.distance_to(Vector2(o.pos[0], o.pos[2])) < footprint + _footprint(o) + 2.0:
						clear = false
						break
				if not clear:
					break
				var o := spec.duplicate(true)
				o.pos = [pos.x, 0.0, pos.y]
				o.rot = a + float(spec.get("rot", 0.0))
				reps.append(o)
			if clear:
				obstacles.append_array(reps)
				break
	# Anel externo de rochas (visual + limite).
	var rim := []
	var n_rim := int(R * 1.1)
	for i in n_rim:
		var a := TAU * i / n_rim + rng.range_f(-0.05, 0.05)
		# A rocha (raio = escala, meio enterrada) começa logo depois do limite: quem luta encostado na
		# borda não entra dentro dela (antes, as maiores invadiam ~1,3 m da área de luta).
		var esc := rng.range_f(1.2, 3.2)
		var rr := R + 0.9 + esc
		rim.append({"pos": [cos(a) * rr, 0.0, sin(a) * rr], "escala": esc, "rot": rng.range_f(0, TAU)})
	var decor := []
	var dtypes: Array = b.get("decoracao", ["rocha"])
	var n_decor := rng.range_i(40, 90)
	for i in n_decor:
		var a := rng.range_f(0, TAU)
		var d := sqrt(rng.f()) * (R - 1.0)
		decor.append({"tipo": str(rng.pick(dtypes)), "pos": [cos(a) * d, 0.0, sin(a) * d], "escala": rng.range_f(0.5, 1.4), "rot": rng.range_f(0, TAU)})
	var lugar := str(rng.pick(lib.data.get("lugares", ["Lugar"])))
	var nome := lib.fill(str(rng.pick(b.get("nomes", ["Arena de {lugar}"]))), {"lugar": lugar})
	var arena := {
		"seed": rng.seed_value, "bioma": bid, "rotulo_bioma": b.get("rotulo", bid), "nome": nome, "lugar": lugar, "piso": str(b.get("piso", "natural")),
		"raio": R, "centro_livre": center_free, "simetria": sym,
		"cores": {"chao": b.chao, "chao2": b.get("chao2", b.chao), "rocha": b.rocha, "detalhe": b.detalhe, "grama": b.get("grama", "#557733"),
			"ceu_topo": b.ceu_topo, "ceu_horizonte": b.ceu_horizonte, "neblina": b.neblina, "sol": b.sol},
		"sol": {"altura": rng.range_f(28.0, 58.0), "azimute": rng.range_f(0.0, 360.0)},
		"obstaculos": obstacles, "borda": rim, "decoracao": decor,
		"spawn_angulo": spawn_a,
	}
	arena.spawns = spawns
	return arena


func _footprint(o: Dictionary) -> float:
	match str(o.get("forma", "")):
		"cilindro": return float(o.get("raio", 1.0))
		"caixa", "arco":
			var t: Array = o.get("tamanho", [2, 2, 2])
			return maxf(float(t[0]), float(t[2])) * 0.5
	return 1.0


func _obstacle(kind: String, rng: ProcRng) -> Dictionary:
	match kind:
		"pilar": return {"tipo": kind, "forma": "cilindro", "raio": rng.range_f(0.7, 1.0), "altura": rng.range_f(4.5, 7.0)}
		"pilar_quebrado": return {"tipo": kind, "forma": "cilindro", "raio": rng.range_f(0.75, 1.05), "altura": rng.range_f(1.4, 3.0)}
		"bloco": return {"tipo": kind, "forma": "caixa", "tamanho": [rng.range_f(2.0, 4.0), rng.range_f(1.2, 2.6), rng.range_f(1.6, 3.2)]}
		"arco": return {"tipo": kind, "forma": "arco", "tamanho": [rng.range_f(4.0, 5.5), rng.range_f(4.0, 5.0), 1.0]}
		"rocha_grande": return {"tipo": kind, "forma": "cilindro", "raio": rng.range_f(1.2, 2.2), "altura": rng.range_f(1.6, 3.2)}
		"espinho_gelo": return {"tipo": kind, "forma": "cilindro", "raio": rng.range_f(0.5, 0.9), "altura": rng.range_f(3.0, 6.0)}
		"arvore": return {"tipo": kind, "forma": "cilindro", "raio": rng.range_f(0.4, 0.6), "altura": rng.range_f(6.0, 9.0)}
		"predio": return {"tipo": kind, "forma": "caixa", "tamanho": [rng.range_f(3.5, 5.0), rng.range_f(6.0, 11.0), rng.range_f(3.5, 5.0)]}
		"casa": return {"tipo": kind, "forma": "caixa", "tamanho": [rng.range_f(3.0, 4.2), rng.range_f(2.6, 3.4), rng.range_f(3.0, 4.2)]}
	return {"tipo": "pilar", "forma": "cilindro", "raio": 0.8, "altura": 5.0}


## Colisores equivalentes (os mesmos que a simulação usa).
static func colliders(arena: Dictionary) -> Array:
	var out := []
	for o in arena.get("obstaculos", []):
		var p := Vector3(o.pos[0], o.pos[1], o.pos[2])
		match str(o.forma):
			"cilindro":
				out.append({"tipo": "cilindro", "base": p, "raio": float(o.raio), "altura": float(o.altura)})
			"caixa":
				var s := Vector3(o.tamanho[0], o.tamanho[1], o.tamanho[2])
				# AABB conservadora para caixas giradas.
				var half := maxf(s.x, s.z) * 0.5
				out.append({"tipo": "caixa", "aabb": AABB(p - Vector3(half, 0, half), Vector3(half * 2.0, s.y, half * 2.0))})
			"arco":
				var s := Vector3(o.tamanho[0], o.tamanho[1], o.tamanho[2])
				var side := Vector3(cos(float(o.rot) + PI / 2.0), 0, sin(float(o.rot) + PI / 2.0)) * (s.x * 0.5 - 0.5)
				out.append({"tipo": "cilindro", "base": p + side, "raio": 0.55, "altura": s.y})
				out.append({"tipo": "cilindro", "base": p - side, "raio": 0.55, "altura": s.y})
	return out


func _spawns(arena: Dictionary, n: int) -> Array:
	var R := float(arena.raio)
	var a0 := float(arena.spawn_angulo)
	var out := [[cos(a0) * R * 0.62, 0.0, sin(a0) * R * 0.62]]
	for i in n - 1:
		var spread := (float(i) - (n - 2) * 0.5) * 0.32
		var a := a0 + PI + spread
		var d := R * (0.55 + 0.08 * (i % 2))
		out.append([cos(a) * d, 0.0, sin(a) * d])
	return out


## Validação: spawns livres, todos alcançáveis a partir do jogador, área livre suficiente, orçamentos.
func validate(arena: Dictionary) -> PackedStringArray:
	var problems := PackedStringArray()
	var cols := colliders(arena)
	if cols.size() > MAX_COLLIDERS:
		problems.append("colisores demais (%d > %d)" % [cols.size(), MAX_COLLIDERS])
	if arena.get("decoracao", []).size() > MAX_DECOR:
		problems.append("decoração acima do orçamento")
	var R := float(arena.raio)
	var n := int(ceil(R / CELL))
	var size := n * 2 + 1
	var blocked := PackedByteArray()
	blocked.resize(size * size)
	var free := 0
	var inside := 0
	for ix in size:
		for iz in size:
			var p := Vector3((ix - n) * CELL, 0.5, (iz - n) * CELL)
			var idx := ix * size + iz
			if Vector2(p.x, p.z).length() > R - 0.6:
				blocked[idx] = 1
				continue
			inside += 1
			if _hits(cols, p, 0.55):
				blocked[idx] = 1
			else:
				free += 1
	if inside > 0 and float(free) / inside < 0.6:
		problems.append("área livre insuficiente (%.0f%%)" % (100.0 * free / inside))
	var spawns: Array = arena.get("spawns", [])
	if spawns.is_empty():
		problems.append("sem pontos de entrada")
		return problems
	for s in spawns:
		if _hits(cols, Vector3(s[0], 0.5, s[2]), 0.6):
			problems.append("spawn dentro de obstáculo em (%.1f, %.1f)" % [s[0], s[2]])
	# Preenchimento a partir do spawn do jogador.
	var start := _cell(spawns[0], n, size)
	if start < 0 or blocked[start] == 1:
		problems.append("spawn do jogador bloqueado")
		return problems
	var seen := PackedByteArray()
	seen.resize(size * size)
	var queue: Array[int] = [start]
	seen[start] = 1
	while not queue.is_empty():
		var c: int = queue.pop_back()
		var cx := c / size
		var cz := c % size
		for d in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
			var nx: int = cx + d[0]
			var nz: int = cz + d[1]
			if nx < 0 or nz < 0 or nx >= size or nz >= size:
				continue
			var ni := nx * size + nz
			if seen[ni] == 0 and blocked[ni] == 0:
				seen[ni] = 1
				queue.append(ni)
	for i in range(1, spawns.size()):
		var ci := _cell(spawns[i], n, size)
		if ci < 0 or seen[ci] == 0:
			problems.append("ponto de entrada %d inalcançável a pé" % i)
	return problems


func _cell(p: Array, n: int, size: int) -> int:
	var ix := int(round(float(p[0]) / CELL)) + n
	var iz := int(round(float(p[2]) / CELL)) + n
	if ix < 0 or iz < 0 or ix >= size or iz >= size:
		return -1
	return ix * size + iz


func _hits(cols: Array, p: Vector3, r: float) -> bool:
	for c in cols:
		if c.tipo == "cilindro":
			if Vector2(p.x - c.base.x, p.z - c.base.z).length() < float(c.raio) + r:
				return true
		elif c.tipo == "caixa":
			if c.aabb.grow(r).has_point(Vector3(p.x, c.aabb.position.y + 0.1, p.z)):
				return true
	return false
