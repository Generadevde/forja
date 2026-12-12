class_name WorldHierarchy
extends RefCounted
## A hierarquia do mundo (pedido de mundos, seção 3): mundo → continente → região → sub-região →
## bioma → localidade. Cada nível tem nome e marca o que vem abaixo: o continente tem uma índole
## (terras antigas, novas, bravias) que pesa no caráter das regiões; a região tem um caráter
## (coração povoado, fronteira, terra selvagem, ermo, terra de ruínas) que multiplica as
## densidades; a sub-região tem uma feição (aberta, fechada, pedregosa) que ajusta o mato e as
## pedras. Nada é guardado: tudo sai da seed. As divisas são orgânicas (o ponto pertence ao
## centro sorteado mais próximo, não ao quadrado da célula).
## Só multiplica densidades quando o perfil do mundo pede regiões variadas.

var terrain: PlanetTerrain
var spec: PlanetSpec
var lib: ProcLibrary
var lv_cont := 2
var lv_reg := 5
var lv_sub := 8
var _cache := {}
var _owners := {}
var _mutex := Mutex.new()


func _init(t: PlanetTerrain, p_lib: ProcLibrary = null) -> void:
	terrain = t
	spec = t.spec
	lib = p_lib if p_lib != null else ProcLibrary.shared()
	var h: Dictionary = WorldProfile.cfg().get("hierarquia", {})
	var arc := spec.radius() * PI * 0.5
	lv_cont = _level(arc, float(h.get("continente_m", 4.0e6)), 1)
	lv_reg = maxi(_level(arc, float(h.get("regiao_m", 4.0e5)), 2), lv_cont + 1)
	lv_sub = maxi(_level(arc, float(h.get("subregiao_m", 4.0e4)), 3), lv_reg + 1)


static func _level(arc: float, size: float, lo: int) -> int:
	return clampi(roundi(log(arc / size) / log(2.0)), lo, PlanetQuadtree.MAX_NIVEL - 4)


func _cfg() -> Dictionary:
	return WorldProfile.cfg().get("hierarquia", {})


## A célula (de um nível) dona do ponto: a do centro sorteado mais perto, entre a própria e as
## vizinhas. Dá divisas tortas em vez de quadrados.
func _owner(d: PackedFloat64Array, level: int, salt: String) -> Dictionary:
	var nd := PlanetQuadtree.node_at(d, level)
	var cands := [nd]
	for k in 4:
		var nb := PlanetQuadtree.neighbor(nd, k)
		cands.append(nb)
		cands.append(PlanetQuadtree.neighbor(nb, (k + 1) % 4))
	var best := nd
	var ba := INF
	var seen := {}
	for c in cands:
		var key := PlanetQuadtree.key(int(c.face), int(c.nivel), int(c.x), int(c.y))
		if seen.has(key):
			continue
		seen[key] = true
		var a := PlanetMath.angle(_seed_dir(c, key, salt), d)
		if a < ba:
			ba = a
			best = c
	return best


func _seed_dir(nd: Dictionary, key: int, salt: String) -> PackedFloat64Array:
	var rng := ProcRng.new(terrain.seed_value).sub("%s:%d" % [salt, key])
	var b := PlanetQuadtree.bounds(nd)
	return PlanetMath.face_to_dir(int(nd.face), lerpf(b[0], b[2], rng.range_f(0.2, 0.8)), lerpf(b[1], b[3], rng.range_f(0.2, 0.8)))


func _weighted(rng: ProcRng, table: Dictionary, bias: Dictionary = {}) -> String:
	var ids: Array = table.keys()
	ids.sort()
	var total := 0.0
	var ws := []
	for id in ids:
		var w := float((table[id] as Dictionary).get("peso", 1.0)) * float(bias.get(id, 1.0))
		ws.append(w)
		total += w
	var r := rng.f() * total
	for q in ids.size():
		r -= float(ws[q])
		if r <= 0.0:
			return str(ids[q])
	return str(ids[ids.size() - 1]) if not ids.is_empty() else ""


func _name(rng: ProcRng, moldes: Array, cult: String) -> String:
	var n := lib.name_for(rng.sub("n"), cult)
	if moldes.is_empty():
		return n
	return str(rng.pick(moldes)).replace("{n}", n)


func _culture(nd: Dictionary) -> String:
	var cultures: Array = lib.section("culturas").keys()
	if cultures.is_empty():
		return ""
	cultures.sort()
	return str(cultures[absi(int(nd.x) * 7 + int(nd.y) * 13 + int(nd.face) * 31) % cultures.size()])


## Dono de um ponto, com memória: o resultado vale para a célula fina (1/8 de sub-região) em que
## o ponto cai. Sem isso, cada consulta refaz a conta dos nove centros vizinhos.
func _owner_cached(d: PackedFloat64Array, level: int, salt: String) -> Dictionary:
	var fine := PlanetQuadtree.node_at(d, mini(lv_sub + 3, PlanetQuadtree.MAX_NIVEL))
	var fk := "%s%d" % [salt, PlanetQuadtree.key(int(fine.face), int(fine.nivel), int(fine.x), int(fine.y))]
	_mutex.lock()
	var got: Variant = _owners.get(fk)
	_mutex.unlock()
	if got != null:
		return got
	var nd := _owner(PlanetQuadtree.center_dir(fine), level, salt)
	_mutex.lock()
	if _owners.size() > 200000:
		_owners.clear()
	_owners[fk] = nd
	_mutex.unlock()
	return nd


func continent_of(d: PackedFloat64Array) -> Dictionary:
	var nd := _owner_cached(d, lv_cont, "hc")
	var key := PlanetQuadtree.key(int(nd.face), int(nd.nivel), int(nd.x), int(nd.y))
	var ck := "c%d" % key
	_mutex.lock()
	var got: Variant = _cache.get(ck)
	_mutex.unlock()
	if got != null:
		return got
	var h := _cfg()
	var rng := ProcRng.new(terrain.seed_value).sub("cont:%d" % key)
	var cult := _culture(nd)
	var ind := _weighted(rng.sub("i"), h.get("indoles", {}))
	var out := {"id": "cont_%d" % key, "nome": _name(rng, h.get("nomes_continente", []), cult), "mar": _name(rng.sub("mar"), h.get("nomes_mar", []), cult),
		"indole": ind, "indole_rotulo": str(h.get("indoles", {}).get(ind, {}).get("rotulo", "")), "cultura": cult}
	_mutex.lock()
	_cache[ck] = out
	_mutex.unlock()
	return out


func region_of(d: PackedFloat64Array) -> Dictionary:
	var nd := _owner_cached(d, lv_reg, "hr")
	var key := PlanetQuadtree.key(int(nd.face), int(nd.nivel), int(nd.x), int(nd.y))
	var ck := "r%d" % key
	_mutex.lock()
	var got: Variant = _cache.get(ck)
	_mutex.unlock()
	if got != null:
		return got
	var h := _cfg()
	var cont := continent_of(_seed_dir(nd, key, "hr"))
	var rng := ProcRng.new(terrain.seed_value).sub("reg:%d" % key)
	var cars: Dictionary = h.get("carateres", {})
	var bias: Dictionary = h.get("indoles", {}).get(str(cont.indole), {}).get("carateres", {})
	var car := _weighted(rng.sub("c"), cars, bias)
	var out := {"id": "reg_%d" % key, "nome": _name(rng, h.get("nomes_regiao", {}).get(car, []), str(cont.cultura)), "carater": car,
		"carater_rotulo": str(cars.get(car, {}).get("rotulo", "")), "mods": cars.get(car, {}).get("mods", {}), "continente": str(cont.id)}
	_mutex.lock()
	_cache[ck] = out
	_mutex.unlock()
	return out


func subregion_of(d: PackedFloat64Array) -> Dictionary:
	var nd := _owner_cached(d, lv_sub, "hs")
	var key := PlanetQuadtree.key(int(nd.face), int(nd.nivel), int(nd.x), int(nd.y))
	var ck := "s%d" % key
	_mutex.lock()
	var got: Variant = _cache.get(ck)
	_mutex.unlock()
	if got != null:
		return got
	var h := _cfg()
	var rng := ProcRng.new(terrain.seed_value).sub("sub:%d" % key)
	var fs: Dictionary = h.get("feicoes", {})
	var fe := _weighted(rng.sub("f"), fs)
	var reg := region_of(_seed_dir(nd, key, "hs"))
	var cont := continent_of(d)
	var out := {"id": "sub_%d" % key, "nome": _name(rng, h.get("nomes_subregiao", []), str(cont.cultura)), "feicao": fe,
		"feicao_rotulo": str(fs.get(fe, {}).get("rotulo", "")), "mods": fs.get(fe, {}).get("mods", {}), "regiao": str(reg.id)}
	_mutex.lock()
	if _cache.size() > 60000:
		_cache.clear()
	_cache[ck] = out
	_mutex.unlock()
	return out


## Tudo de um ponto: {continente, regiao, subregiao, bioma, mar}. No mar, o nome é o do mar do
## continente mais próximo.
func at(d: PackedFloat64Array) -> Dictionary:
	var e := terrain.gen.elevation(d)
	return {"continente": continent_of(d), "regiao": region_of(d), "subregiao": subregion_of(d), "bioma": terrain.gen.biome(d, e), "mar": e < 0.0}


## Linha para a interface: "Baixada de X, Ermo de Y (ermo), Terras de Z".
func describe(d: PackedFloat64Array) -> String:
	var a := at(d)
	if bool(a.mar):
		return str(a.continente.mar)
	return "%s, %s, %s" % [str(a.subregiao.nome), str(a.regiao.nome), str(a.continente.nome)]


## O multiplicador da hierarquia para uma categoria neste ponto (1 se o mundo não varia por região).
func modifier(d: PackedFloat64Array, cat: String) -> float:
	if not terrain.profile.varied():
		return 1.0
	return float(region_of(d).mods.get(cat, 1.0)) * float(subregion_of(d).mods.get(cat, 1.0))
