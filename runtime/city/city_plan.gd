class_name CityPlan
extends RefCounted
## Cidade hierárquica (anexo II §47–48; Projeto Júpiter §200; resposta 8.5): território →
## distritos → vias → quadras → lotes → edifícios → pavimentos → moradores. Plano local em metros
## em volta do centro (x e z no referencial tangente do lugar; y = altura do chão), determinístico
## pela seed do lugar. Quadras e edifícios são gerados por LADRILHO (TILE m) sob demanda: uma
## metrópole de 5 km de raio nunca é gerada inteira de uma vez.
##
## Malha principal ortogonal (alinhada ao referencial local — as colisões dos prédios são caixas
## exatas), avenidas a cada 4 ruas, avenidas radiais e anéis viários cortando a malha; cada
## distrito muda o tamanho dos lotes, o tipo e a altura dos prédios, a riqueza e a densidade.
## Lugares marcantes (hospital, escola, estação, sede do governo…) têm cota pela população e
## quadras reservadas desde o começo. Identidade estável: "<lugar>:<i>:<j>:<k>".

const TILE := 256.0
const RUA := 10.0
const AVENIDA := 24.0
const VIA_EXPRESSA := 30.0
const CALCADA_M := 2.0                 # faixa da calçada dentro da quadra

## Perfis por tipo de lugar: raio do território, número de distritos, quadra (passo da malha, m),
## andares máximos, avenidas radiais e anéis.
const PERFIS := {
	"aldeia": {"raio": 110.0, "distritos": 1, "quadra": 70.0, "andares": 2, "radiais": 0, "aneis": 0},
	"vila": {"raio": 240.0, "distritos": 2, "quadra": 80.0, "andares": 4, "radiais": 2, "aneis": 0},
	"cidade": {"raio": 650.0, "distritos": 5, "quadra": 100.0, "andares": 14, "radiais": 4, "aneis": 1},
	"metropole": {"raio": 3000.0, "distritos": 16, "quadra": 120.0, "andares": 85, "radiais": 8, "aneis": 3},
}

## População para a qual o raio do perfil foi pensado (o território cresce com a raiz dela).
const POP_REF := {"aldeia": 90, "vila": 700, "cidade": 6000, "metropole": 900000}

## Distritos: riqueza e densidade (0–1), faixa de altura (fração dos andares máximos), lotes por
## lado da quadra e o uso (peso de cada tipo de edifício).
const DISTRITOS := {
	"centro": {"rotulo": "centro", "riqueza": 0.75, "densidade": 1.0, "altura": [0.45, 1.0], "lotes": [1, 2],
		"uso": {"torre_escritorios": 5.0, "residencial_alto": 2.0, "comercio": 1.5, "praca": 0.3}},
	"historico": {"rotulo": "centro histórico", "riqueza": 0.6, "densidade": 0.75, "altura": [0.04, 0.12], "lotes": [3, 4],
		"uso": {"sobrado": 6.0, "comercio": 3.0, "templo": 0.4, "praca": 0.5}},
	"residencial_rico": {"rotulo": "bairro nobre", "riqueza": 0.92, "densidade": 0.45, "altura": [0.08, 0.4], "lotes": [2, 3],
		"uso": {"residencial_alto": 2.0, "casa_grande": 5.0, "parque": 0.4}},
	"residencial": {"rotulo": "bairro residencial", "riqueza": 0.5, "densidade": 0.65, "altura": [0.04, 0.22], "lotes": [2, 4],
		"uso": {"residencial_medio": 4.0, "casa": 4.0, "comercio": 1.2, "praca": 0.2}},
	"periferia": {"rotulo": "periferia", "riqueza": 0.2, "densidade": 0.8, "altura": [0.02, 0.06], "lotes": [3, 5],
		"uso": {"casa_simples": 8.0, "comercio": 1.0}},
	"industrial": {"rotulo": "zona industrial", "riqueza": 0.35, "densidade": 0.3, "altura": [0.02, 0.06], "lotes": [1, 2],
		"uso": {"fabrica": 4.0, "armazem": 4.0}},
	"parque": {"rotulo": "parque", "riqueza": 0.6, "densidade": 0.0, "altura": [0.0, 0.0], "lotes": [1, 1], "uso": {"parque": 1.0}},
	"porto": {"rotulo": "porto", "riqueza": 0.4, "densidade": 0.3, "altura": [0.02, 0.05], "lotes": [1, 2], "uso": {"armazem": 5.0, "fabrica": 1.0}},
}

## Edifícios: quanto do lote ocupa, altura do pavimento (m), andares mínimos/máximos, telhado,
## vidro (fração da fachada em janelas), moradores por 100 m² de pavimento.
const EDIFICIOS := {
	"torre_escritorios": {"rotulo": "torre de escritórios", "ocupa": 0.5, "andar": 3.8, "min": 12, "max": 999, "telhado": "plano", "vidro": 0.8, "moradores": 0.0},
	"residencial_alto": {"rotulo": "prédio residencial", "ocupa": 0.45, "andar": 3.0, "min": 8, "max": 999, "telhado": "plano", "vidro": 0.45, "moradores": 2.6},
	"residencial_medio": {"rotulo": "prédio baixo", "ocupa": 0.65, "andar": 3.0, "min": 3, "max": 7, "telhado": "plano", "vidro": 0.4, "moradores": 2.6},
	"comercio": {"rotulo": "comércio", "ocupa": 0.85, "andar": 4.2, "min": 1, "max": 3, "telhado": "plano", "vidro": 0.55, "moradores": 0.3},
	"sobrado": {"rotulo": "sobrado", "ocupa": 0.9, "andar": 3.5, "min": 2, "max": 3, "telhado": "duas_aguas", "vidro": 0.35, "moradores": 1.8},
	"casa": {"rotulo": "casa", "ocupa": 0.45, "andar": 3.0, "min": 1, "max": 2, "telhado": "duas_aguas", "vidro": 0.3, "moradores": 2.0},
	"casa_grande": {"rotulo": "casa grande", "ocupa": 0.4, "andar": 3.3, "min": 2, "max": 3, "telhado": "duas_aguas", "vidro": 0.4, "moradores": 1.2},
	"casa_simples": {"rotulo": "casa simples", "ocupa": 0.6, "andar": 2.8, "min": 1, "max": 2, "telhado": "plano", "vidro": 0.2, "moradores": 3.5},
	"fabrica": {"rotulo": "fábrica", "ocupa": 0.7, "andar": 8.0, "min": 1, "max": 2, "telhado": "serrilhado", "vidro": 0.15, "moradores": 0.0},
	"armazem": {"rotulo": "armazém", "ocupa": 0.75, "andar": 7.0, "min": 1, "max": 1, "telhado": "plano", "vidro": 0.05, "moradores": 0.0},
	"templo": {"rotulo": "templo", "ocupa": 0.5, "andar": 9.0, "min": 1, "max": 2, "telhado": "cupula", "vidro": 0.1, "moradores": 0.0},
	"praca": {"rotulo": "praça", "ocupa": 0.0, "aberto": true},
	"parque": {"rotulo": "parque", "ocupa": 0.0, "aberto": true},
	# lugares marcantes (cota pela população; a quadra inteira)
	"hospital": {"rotulo": "hospital", "ocupa": 0.55, "andar": 3.8, "min": 4, "max": 14, "telhado": "plano", "vidro": 0.5, "moradores": 0.0, "marco": true},
	"escola": {"rotulo": "escola", "ocupa": 0.45, "andar": 3.6, "min": 2, "max": 3, "telhado": "plano", "vidro": 0.45, "moradores": 0.0, "marco": true},
	"universidade": {"rotulo": "universidade", "ocupa": 0.5, "andar": 4.0, "min": 3, "max": 8, "telhado": "plano", "vidro": 0.5, "moradores": 0.0, "marco": true},
	"estacao": {"rotulo": "estação", "ocupa": 0.6, "andar": 9.0, "min": 1, "max": 2, "telhado": "arco", "vidro": 0.6, "moradores": 0.0, "marco": true},
	"sede_governo": {"rotulo": "sede do governo", "ocupa": 0.45, "andar": 5.0, "min": 3, "max": 6, "telhado": "cupula", "vidro": 0.35, "moradores": 0.0, "marco": true},
	"delegacia": {"rotulo": "delegacia", "ocupa": 0.55, "andar": 3.6, "min": 2, "max": 4, "telhado": "plano", "vidro": 0.3, "moradores": 0.0, "marco": true},
	"bombeiros": {"rotulo": "quartel de bombeiros", "ocupa": 0.55, "andar": 4.5, "min": 2, "max": 3, "telhado": "plano", "vidro": 0.25, "moradores": 0.0, "marco": true},
	"estadio": {"rotulo": "estádio", "ocupa": 0.85, "andar": 7.0, "min": 3, "max": 4, "telhado": "estadio", "vidro": 0.0, "moradores": 0.0, "marco": true},
	"mercado": {"rotulo": "mercado", "ocupa": 0.75, "andar": 6.0, "min": 1, "max": 1, "telhado": "duas_aguas", "vidro": 0.3, "moradores": 0.0, "marco": true},
	"monumento": {"rotulo": "monumento", "ocupa": 0.08, "andar": 6.0, "min": 3, "max": 6, "telhado": "agulha", "vidro": 0.0, "moradores": 0.0, "marco": true},
}

## Cota de marcos: [mínimo de habitantes para existir, um a cada N habitantes, distritos onde cabe].
const MARCOS := {
	"sede_governo": [2000, 0, ["centro", "historico", "residencial"]],
	"monumento": [500, 0, ["historico", "centro", "residencial"]],
	"escola": [200, 12000, ["residencial", "periferia", "residencial_rico", "historico"]],
	"hospital": [2500, 80000, ["residencial", "centro", "residencial_rico"]],
	"delegacia": [2500, 70000, ["residencial", "periferia", "centro", "historico"]],
	"bombeiros": [8000, 120000, ["residencial", "industrial", "periferia"]],
	"mercado": [300, 60000, ["historico", "residencial", "periferia"]],
	"estacao": [60000, 250000, ["centro", "residencial", "industrial"]],
	"universidade": [150000, 900000, ["residencial_rico", "residencial", "centro"]],
	"estadio": [300000, 0, ["residencial", "periferia"]],
}

var id := ""
var tipo := "cidade"
var nome := ""
var cultura := ""
var populacao := 0
var seed_value := 0
var raio := 650.0
var passo := 100.0                    # passo da malha (quadra + rua)
var andares_max := 14
var districts: Array = []             # [{tipo, x, z, riqueza, densidade, altura:[a,b], lotes:[a,b], cor}]
var radials: Array = []               # ângulos (rad) das avenidas radiais
var rings: Array = []                 # raios (m) dos anéis viários
var landmarks: Dictionary = {}        # Vector2i (quadra) -> tipo de marco
var ground: Callable                  # (x, z) -> altura do chão (m, local)
var water: Callable                   # (x, z) -> é água?
var _edge_noise := []                 # contorno irregular do território
var poly := PackedVector2Array()      # contorno desenhado pelo criador (CN-06), em metros; vazio = o de sempre
var _hcache: Dictionary = {}          # altura do chão numa grade de GRADE_H m (bilinear entre os pontos)
var _wcache: Dictionary = {}
const GRADE_H := 8.0
var _tiles: Dictionary = {}           # Vector2i -> ladrilho gerado (cache)


## place: o lugar do mundo ({id, nome, tipo, populacao, cultura, raio?}). ground/water: amostras do
## chão no plano local da cidade (vazio = chão plano em zero, sem água).
func _init(place: Dictionary, p_ground: Callable = Callable(), p_water: Callable = Callable()) -> void:
	id = str(place.get("id", "cidade"))
	tipo = str(place.get("tipo", "cidade"))
	if not PERFIS.has(tipo):
		tipo = "cidade"
	nome = str(place.get("nome", ""))
	cultura = str(place.get("cultura", ""))
	populacao = int(place.get("populacao", 1000))
	seed_value = absi(hash(id + ":" + str(place.get("semente", ""))))
	ground = p_ground if p_ground.is_valid() else func(_x: float, _z: float) -> float: return 0.0
	water = p_water if p_water.is_valid() else func(_x: float, _z: float) -> bool: return false
	var pf: Dictionary = PERFIS[tipo]
	var rng := ProcRng.new(seed_value)
	raio = float(pf.raio) * rng.range_f(0.85, 1.15) * clampf(sqrt(float(populacao) / float(POP_REF[tipo])), 0.55, 1.7)
	if place.get("contorno") is Array and (place.contorno as Array).size() >= 3:
		var rmax := 0.0
		for v in place.contorno:
			var pv := Vector2(float(v[0]), float(v[1]))
			poly.append(pv)
			rmax = maxf(rmax, pv.length())
		raio = maxf(rmax, 30.0)
	passo = float(pf.quadra)
	andares_max = int(pf.andares)
	for i in 16:
		_edge_noise.append(rng.range_f(0.82, 1.0))
	_make_districts(rng.sub("distritos"), int(pf.distritos))
	for i in int(pf.radiais):
		radials.append(TAU * i / int(pf.radiais) + PI / int(pf.radiais) + rng.range_f(-0.12, 0.12))
	for i in int(pf.aneis):
		rings.append(raio * (0.3 + 0.55 * float(i + 1) / float(int(pf.aneis) + 1)) + rng.range_f(-30.0, 30.0))
	_place_landmarks(rng.sub("marcos"))


# ------------------------------------------------------------------ chão

## Altura do chão no plano da cidade, amostrada numa grade de 8 m e interpolada: cada ponto do
## planeta é consultado uma vez só (o ruído do terreno é caro), mesmo com milhares de lotes.
func height(x: float, z: float) -> float:
	var gx := x / GRADE_H
	var gz := z / GRADE_H
	var ix := floori(gx)
	var iz := floori(gz)
	var u := gx - ix
	var v := gz - iz
	var h00 := _hgrid(ix, iz)
	var h10 := _hgrid(ix + 1, iz)
	var h01 := _hgrid(ix, iz + 1)
	var h11 := _hgrid(ix + 1, iz + 1)
	return lerpf(lerpf(h00, h10, u), lerpf(h01, h11, u), v)


## Água no ponto (grade de 16 m, guardada).
func is_water(x: float, z: float) -> bool:
	var k := Vector2i(floori(x / 16.0), floori(z / 16.0))
	var w: Variant = _wcache.get(k)
	if w == null:
		if _wcache.size() > 120000:
			_wcache.clear()
		w = bool(water.call((k.x + 0.5) * 16.0, (k.y + 0.5) * 16.0))
		_wcache[k] = w
	return bool(w)


func _hgrid(ix: int, iz: int) -> float:
	var k := Vector2i(ix, iz)
	var h: Variant = _hcache.get(k)
	if h == null:
		if _hcache.size() > 250000:
			_hcache.clear()
		h = float(ground.call(ix * GRADE_H, iz * GRADE_H))
		_hcache[k] = h
	return float(h)


# ------------------------------------------------------------------ território e distritos

## Dentro do território (contorno irregular pelo ângulo)?
func inside(x: float, z: float) -> bool:
	if not poly.is_empty():
		return Geometry2D.is_point_in_polygon(Vector2(x, z), poly)
	var a := fposmod(atan2(z, x), TAU) / TAU * _edge_noise.size()
	var i := int(a)
	var u := a - i
	var k := lerpf(float(_edge_noise[i % _edge_noise.size()]), float(_edge_noise[(i + 1) % _edge_noise.size()]), u)
	return Vector2(x, z).length() <= raio * k


func _make_districts(rng: ProcRng, n: int) -> void:
	districts.clear()
	if n <= 1:
		districts.append(_district("residencial" if tipo != "aldeia" else "periferia", 0.0, 0.0, rng))
		return
	districts.append(_district("centro" if tipo in ["cidade", "metropole"] else "historico", 0.0, 0.0, rng))
	var golden := PI * (3.0 - sqrt(5.0))
	var start := rng.range_f(0.0, TAU)
	var industrial_dir := rng.range_f(0.0, TAU)
	var rich_dir := industrial_dir + PI + rng.range_f(-0.6, 0.6)
	for i in range(1, n):
		var r := raio * sqrt(float(i) / float(n)) * 0.92
		var a := start + i * golden
		var x := cos(a) * r
		var z := sin(a) * r
		var u := r / raio
		var kind := "residencial"
		if i == 1 and tipo in ["cidade", "metropole"]:
			kind = "historico"
		elif _angle_near(a, industrial_dir, 0.7) and u > 0.45:
			kind = "industrial"
		elif _angle_near(a, rich_dir, 0.8) and u < 0.75:
			kind = "residencial_rico"
		elif u > 0.72:
			kind = "periferia"
		elif rng.chance(0.12):
			kind = "parque"
		if is_water(x * 1.15, z * 1.15) and u > 0.4 and not "porto" in districts.map(func(d: Dictionary) -> String: return str(d.tipo)):
			kind = "porto"
		districts.append(_district(kind, x, z, rng))


static func _angle_near(a: float, b: float, tol: float) -> bool:
	return absf(wrapf(a - b, -PI, PI)) < tol


func _district(kind: String, x: float, z: float, rng: ProcRng) -> Dictionary:
	var d: Dictionary = DISTRITOS[kind]
	var tone := rng.range_f(-0.08, 0.08)
	return {"tipo": kind, "rotulo": str(d.rotulo), "x": x, "z": z, "riqueza": clampf(float(d.riqueza) + tone, 0.0, 1.0),
		"densidade": float(d.densidade), "altura": d.altura, "lotes": d.lotes, "uso": d.uso, "matiz": rng.range_f(0.0, 1.0)}


## Distrito do ponto (o mais perto, Voronoi).
func district_at(x: float, z: float) -> Dictionary:
	var best: Dictionary = districts[0]
	var bd := INF
	for d in districts:
		var dd := Vector2(x - float(d.x), z - float(d.z)).length_squared()
		if dd < bd:
			bd = dd
			best = d
	return best


# ------------------------------------------------------------------ vias

func _street_w(line: int) -> float:
	return AVENIDA if line % 4 == 0 else RUA


## Quadra (i, j): a área entre as ruas das linhas i, i+1 (x) e j, j+1 (z).
func block_rect(i: int, j: int) -> Rect2:
	var x0 := i * passo + _street_w(i) * 0.5
	var x1 := (i + 1) * passo - _street_w(i + 1) * 0.5
	var z0 := j * passo + _street_w(j) * 0.5
	var z1 := (j + 1) * passo - _street_w(j + 1) * 0.5
	return Rect2(x0, z0, x1 - x0, z1 - z0)


## As avenidas radiais começam fora do miolo (senão o centro inteiro vira cruzamento).
func radial_start() -> float:
	return raio * 0.14


## Distância do ponto à via radial ou ao anel mais perto (para tirar lotes do caminho).
func _diag_clearance(x: float, z: float) -> float:
	var best := INF
	var p := Vector2(x, z)
	for a in radials:
		var dir := Vector2(cos(a), sin(a))
		var along := p.dot(dir)
		if along > radial_start():
			best = minf(best, absf(p.cross(dir)))
	for r in rings:
		best = minf(best, absf(p.length() - float(r)))
	return best


# ------------------------------------------------------------------ marcos

func _place_landmarks(rng: ProcRng) -> void:
	landmarks.clear()
	var order: Array = MARCOS.keys()
	for kind in order:
		var spec: Array = MARCOS[kind]
		if populacao < int(spec[0]):
			continue
		var n := 1 if int(spec[1]) == 0 else clampi(int(ceil(float(populacao) / float(spec[1]))), 1, 160)
		var ok_d: Array = spec[2]
		var placed := 0
		for tries in n * 40:
			if placed >= n:
				break
			var ang := rng.range_f(0.0, TAU)
			var rr := raio * sqrt(rng.f()) * (0.25 if kind in ["sede_governo", "monumento"] else 0.9)
			var x := cos(ang) * rr
			var z := sin(ang) * rr
			if not inside(x, z) or not str(district_at(x, z).tipo) in ok_d:
				continue
			var cell := Vector2i(floori(x / passo), floori(z / passo))
			if landmarks.has(cell):
				continue
			var rc := block_rect(cell.x, cell.y)
			var c := rc.get_center()
			if is_water(c.x, c.y) or _diag_clearance(c.x, c.y) < rc.size.x * 0.5:
				continue
			landmarks[cell] = kind
			placed += 1


# ------------------------------------------------------------------ ladrilhos sob demanda

func tile_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / TILE), floori(z / TILE))


## Ladrilhos que o território toca.
func tile_range() -> Rect2i:
	var a := tile_of(-raio, -raio)
	var b := tile_of(raio, raio)
	return Rect2i(a, b - a + Vector2i.ONE)


## Tudo o que fica no ladrilho: {edificios, abertos (praças/parques), quadras}. Um edifício
## pertence ao ladrilho do centro da sua quadra (nunca a dois).
func tile(t: Vector2i) -> Dictionary:
	if _tiles.has(t):
		return _tiles[t]
	var out := {"edificios": [], "abertos": [], "quadras": []}
	var i0 := floori(t.x * TILE / passo) - 1
	var i1 := ceili((t.x + 1) * TILE / passo) + 1
	var j0 := floori(t.y * TILE / passo) - 1
	var j1 := ceili((t.y + 1) * TILE / passo) + 1
	for i in range(i0, i1):
		for j in range(j0, j1):
			var rc := block_rect(i, j)
			var c := rc.get_center()
			if tile_of(c.x, c.y) != t or not inside(c.x, c.y):
				continue
			_block(i, j, rc, out)
	if _tiles.size() > 400:
		_tiles.clear()
	_tiles[t] = out
	return out


func _block(i: int, j: int, rc: Rect2, out: Dictionary) -> void:
	var c := rc.get_center()
	if is_water(c.x, c.y):
		return
	var dist := district_at(c.x, c.y)
	var rng := ProcRng.new(seed_value).sub("quadra:%d:%d" % [i, j])
	out.quadras.append({"i": i, "j": j, "rect": [rc.position.x, rc.position.y, rc.size.x, rc.size.y], "distrito": str(dist.tipo)})
	var cell := Vector2i(i, j)
	if landmarks.has(cell):
		var b := _building(str(landmarks[cell]), rc.grow(-CALCADA_M), dist, rng, "%s:%d:%d:0" % [id, i, j])
		if not b.is_empty():
			out.edificios.append(b)
		return
	# Calçada: faixa livre na borda da quadra (gente anda nela; nenhum prédio encosta na rua).
	rc = rc.grow(-CALCADA_M)
	var lots: Array = dist.lotes
	var n := rng.range_i(int(lots[0]), int(lots[1]))
	var nx := n
	var nz := maxi(1, int(round(n * rng.range_f(0.8, 1.6))))
	var lw := rc.size.x / nx
	var ld := rc.size.y / nz
	var k := 0
	for a in nx:
		for b2 in nz:
			k += 1
			# Só a borda da quadra tem lote (o miolo vira pátio), salvo quadras pequenas.
			if nx > 2 and nz > 2 and a > 0 and a < nx - 1 and b2 > 0 and b2 < nz - 1:
				continue
			var lot := Rect2(rc.position.x + a * lw, rc.position.y + b2 * ld, lw, ld)
			var lc := lot.get_center()
			if not inside(lc.x, lc.y) or is_water(lc.x, lc.y):
				continue
			if _diag_clearance(lc.x, lc.y) < VIA_EXPRESSA * 0.5 + maxf(lw, ld) * 0.5:
				continue
			var kind := str(rng.weighted(dist.uso))
			var bid := "%s:%d:%d:%d" % [id, i, j, k]
			if bool(EDIFICIOS[kind].get("aberto", false)):
				out.abertos.append({"id": bid, "tipo": kind, "rect": [lot.position.x, lot.position.y, lot.size.x, lot.size.y], "distrito": str(dist.tipo)})
				continue
			var bd := _building(kind, lot, dist, rng, bid)
			if not bd.is_empty():
				out.edificios.append(bd)


func _building(kind: String, lot: Rect2, dist: Dictionary, rng: ProcRng, bid: String) -> Dictionary:
	var spec: Dictionary = EDIFICIOS[kind]
	var occ := float(spec.ocupa)
	var side := sqrt(occ)
	var w := lot.size.x * clampf(side * rng.range_f(0.9, 1.1), 0.15, 0.95)
	var d := lot.size.y * clampf(side * rng.range_f(0.9, 1.1), 0.15, 0.95)
	if kind in ["torre_escritorios", "residencial_alto"]:
		var s := minf(w, d)
		w = s * rng.range_f(0.85, 1.0)
		d = s * rng.range_f(0.85, 1.0)
	var c := lot.get_center()
	# Encostado na rua (frente) quando o tipo pede; recuado no meio do lote, nos demais.
	if kind in ["comercio", "sobrado", "casa_simples", "mercado"]:
		c.y = lot.position.y + d * 0.5 + 1.0
	var cx := c.x
	var cz := c.y
	var lo := INF
	var hi := -INF
	for q: Vector2 in [Vector2(-w, -d), Vector2(w, -d), Vector2(-w, d), Vector2(w, d), Vector2.ZERO]:
		var hh := height(cx + q.x * 0.5, cz + q.y * 0.5)
		lo = minf(lo, hh)
		hi = maxf(hi, hh)
	if hi - lo > maxf(4.0, minf(w, d) * 0.35):
		return {}                            # encosta forte demais para construir
	# Altura: faixa do distrito, mais alto perto do centro (metrópole e cidade).
	var hr: Array = dist.altura
	var frac := rng.range_f(float(hr[0]), float(hr[1]))
	if tipo in ["cidade", "metropole"] and str(dist.tipo) == "centro":
		var u := clampf(Vector2(cx, cz).length() / maxf(raio * 0.45, 1.0), 0.0, 1.0)
		frac *= lerpf(1.0, 0.35, u)
		if rng.chance(0.08):
			frac = minf(frac * 1.6, 1.0)        # alguns marcos de altura
	var floors := clampi(int(round(1.0 + frac * float(andares_max - 1))), int(spec.min), mini(int(spec.max), maxi(andares_max, int(spec.min))))
	var fh := float(spec.andar)
	var height := floors * fh + (1.2 if str(spec.telhado) == "duas_aguas" else 0.4)
	var area := w * d * floors
	var wealth := float(dist.riqueza)
	return {"id": bid, "tipo": kind, "rotulo": str(spec.rotulo), "x": cx, "z": cz, "base": lo - 0.6, "chao_alto": hi,
		"tam": [snappedf(w, 0.01), snappedf(height, 0.01), snappedf(d, 0.01)], "andares": floors, "andar_m": fh,
		"telhado": str(spec.telhado), "vidro": float(spec.vidro), "riqueza": wealth, "distrito": str(dist.tipo),
		"matiz": fposmod(float(dist.matiz) + rng.range_f(-0.06, 0.06), 1.0), "marco": bool(spec.get("marco", false)),
		"moradores": int(area / 100.0 * float(spec.moradores))}


# ------------------------------------------------------------------ vias para desenhar

## Segmentos de rua no ladrilho: [{a: Vector2, b: Vector2, largura}] (malha, radiais, anéis), só
## dentro do território. Amostrados para seguir o chão.
func roads_in_tile(t: Vector2i) -> Array:
	var out := []
	var x0 := t.x * TILE
	var z0 := t.y * TILE
	var x1 := x0 + TILE
	var z1 := z0 + TILE
	var step := 16.0
	# malha: linhas verticais (x constante) e horizontais
	for i in range(floori(x0 / passo), floori(x1 / passo) + 1):
		var x := i * passo
		if x < x0 or x >= x1:
			continue
		_line_runs(Vector2(x, z0), Vector2(x, z1), step, _street_w(i), out)
	for j in range(floori(z0 / passo), floori(z1 / passo) + 1):
		var z := j * passo
		if z < z0 or z >= z1:
			continue
		_line_runs(Vector2(x0, z), Vector2(x1, z), step, _street_w(j), out)
	var box := Rect2(x0, z0, TILE, TILE)
	for a in radials:
		var dir := Vector2(cos(a), sin(a))
		var p := radial_start()
		while p < raio:
			var q0 := dir * p
			var q1 := dir * (p + step)
			if box.has_point((q0 + q1) * 0.5) and inside(q1.x, q1.y):
				out.append({"a": q0, "b": q1, "largura": VIA_EXPRESSA})
			p += step
	for r in rings:
		var n := int(TAU * float(r) / step)
		for k in n:
			var a0 := TAU * k / n
			var a1 := TAU * (k + 1) / n
			var q0 := Vector2(cos(a0), sin(a0)) * float(r)
			var q1 := Vector2(cos(a1), sin(a1)) * float(r)
			var qm := (q0 + q1) * 0.5
			if box.has_point(qm) and (poly.is_empty() or inside(qm.x, qm.y)):     # contorno do criador: o anel não sai dele
				out.append({"a": q0, "b": q1, "largura": VIA_EXPRESSA})
	return out


func _line_runs(a: Vector2, b: Vector2, step: float, width: float, out: Array) -> void:
	var n := maxi(1, int(a.distance_to(b) / step))
	for k in n:
		var q0 := a.lerp(b, float(k) / n)
		var q1 := a.lerp(b, float(k + 1) / n)
		var m := (q0 + q1) * 0.5
		if inside(m.x, m.y) and not is_water(m.x, m.y):
			out.append({"a": q0, "b": q1, "largura": width})


# ------------------------------------------------------------------ resumo para ver de longe

## Massas por quadra para ver a cidade de longe (sem lotes): [{x, z, w, d, h}] — barato o bastante
## para a cidade inteira; a altura segue o distrito e a distância do centro.
func skyline() -> Array:
	var out := []
	var r := tile_range()
	var i0 := floori(float(r.position.x) * TILE / passo)
	var i1 := ceili(float(r.end.x) * TILE / passo)
	var j0 := floori(float(r.position.y) * TILE / passo)
	var j1 := ceili(float(r.end.y) * TILE / passo)
	for i in range(i0, i1):
		for j in range(j0, j1):
			var rc := block_rect(i, j)
			var c := rc.get_center()
			if not inside(c.x, c.y) or is_water(c.x, c.y):
				continue
			var dist := district_at(c.x, c.y)
			if float(dist.densidade) <= 0.0:
				continue
			var rng := ProcRng.new(seed_value).sub("massa:%d:%d" % [i, j])
			var hr: Array = dist.altura
			var frac := rng.range_f(float(hr[0]), float(hr[1]))
			if str(dist.tipo) == "centro":
				frac *= lerpf(1.0, 0.35, clampf(c.length() / maxf(raio * 0.45, 1.0), 0.0, 1.0))
			var h := (1.0 + frac * float(andares_max - 1)) * 3.3
			var g := height(c.x, c.y)
			out.append({"x": c.x, "z": c.y, "w": rc.size.x * 0.8, "d": rc.size.y * 0.8, "h": h, "base": g - 0.5, "matiz": float(dist.matiz), "riqueza": float(dist.riqueza)})
	return out


## Resumo (para a interface e os testes): distritos, marcos e uma estimativa de quadras.
func summary() -> Dictionary:
	var kinds := {}
	for d in districts:
		kinds[str(d.tipo)] = int(kinds.get(str(d.tipo), 0)) + 1
	var lm := {}
	for c in landmarks:
		lm[str(landmarks[c])] = int(lm.get(str(landmarks[c]), 0)) + 1
	return {"nome": nome, "tipo": tipo, "raio": raio, "distritos": kinds, "marcos": lm, "populacao": populacao}
