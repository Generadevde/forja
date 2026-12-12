class_name PlanetWater
extends RefCounted
## Água feita pelo criador (Etapa 9, FM-05): lagos e rios por cima da semente. O mar continua o de
## sempre (onde o chão fica abaixo da altura 0); quem abaixa o terreno abaixo de 0 faz mar.
## - Lago: um círculo e uma altura; vira água onde o chão está abaixo dela ("encher uma área até um
##   nível"). Ao criar, a borda que ficaria abaixo do nível ganha uma margem (represa), para a água
##   não terminar numa parede.
## - Rio: um caminho desenhado; a água SEMPRE desce: o caminho é posto do ponto mais alto para o mais
##   baixo, o nível de cada ponto nunca sobe e, onde o chão sobe, o leito é cavado. Onde o nível cai
##   mais que QUEDA_MIN de um ponto para o seguinte, há uma cachoeira.
## Gravado em `mundo.json` (`aguas`). Consultas usam a altura de um ponto (dada por quem pergunta),
## para o chão da física não ter de recalcular o ruído.

const RIO_PASSO := 8.0
const QUEDA_MIN := 2.5
const MARGEM := 0.6

var terrain: PlanetTerrain
var bodies: Array = []
var _rivers: Array = []          # cache: {id, frame, pts2: PackedVector2Array, niveis, largura, centro, alcance}


func _init(t: PlanetTerrain, list: Array = []) -> void:
	terrain = t
	set_bodies(list)


func set_bodies(list: Array) -> void:
	bodies = []
	_rivers = []
	for b in list:
		if not b is Dictionary:
			continue
		var it: Dictionary = (b as Dictionary).duplicate(true)
		if str(it.get("tipo", "")) == "lago" and it.get("dir") is Array and (it.dir as Array).size() == 3:
			bodies.append(it)
		elif str(it.get("tipo", "")) == "rio" and it.get("pontos") is Array and (it.pontos as Array).size() >= 2 and (it.get("niveis", []) as Array).size() == (it.pontos as Array).size():
			bodies.append(it)
			_rivers.append(_river_cache(it))


func to_list() -> Array:
	return bodies.duplicate(true)


func is_empty() -> bool:
	return bodies.is_empty()


func _river_cache(b: Dictionary) -> Dictionary:
	var spec := terrain.spec
	var pts: Array = b.pontos
	var mid := PlanetMath.of(pts[pts.size() / 2])
	var fr := LocalFrame.at_global(spec, mid)
	var p2 := PackedVector2Array()
	var reach := 0.0
	for p in pts:
		var lp := fr.to_local(PlanetMath.scale(PlanetMath.of(p), spec.radius()))
		p2.append(Vector2(lp.x, lp.z))
		reach = maxf(reach, Vector2(lp.x, lp.z).length())
	return {"id": str(b.get("id", "")), "frame": fr, "pts2": p2, "niveis": PackedFloat32Array(b.niveis), "largura": float(b.get("largura", 6.0)),
		"centro": mid, "alcance": reach + float(b.get("largura", 6.0)) * 2.0}


## O nível da água do criador num ponto (lagos e rios; NAN = nenhuma). `h` é a altura do chão ali.
func level_at(d: PackedFloat64Array, h: float) -> float:
	if bodies.is_empty():
		return NAN
	var R := terrain.spec.radius()
	var best := NAN
	for b in bodies:
		if str(b.tipo) == "lago":
			var nv := float(b.nivel)
			if h < nv and R * PlanetMath.angle(d, PlanetMath.of(b.dir)) < float(b.raio):
				best = nv if is_nan(best) else maxf(best, nv)
	for rc in _rivers:
		var hit := river_hit(rc, d)
		if not hit.is_empty() and h < float(hit.nivel) + 0.05:
			best = float(hit.nivel) if is_nan(best) else maxf(best, float(hit.nivel))
	return best


## Onde um ponto cai num rio: {nivel, dist, t (0 = nascente, 1 = foz), queda} ou vazio se fora dele.
func river_hit(rc: Dictionary, d: PackedFloat64Array) -> Dictionary:
	var R := terrain.spec.radius()
	if R * PlanetMath.angle(d, rc.centro) > float(rc.alcance):
		return {}
	var fr: LocalFrame = rc.frame
	var lp := fr.to_local(PlanetMath.scale(d, R))
	var q := Vector2(lp.x, lp.z)
	var p2: PackedVector2Array = rc.pts2
	var nv: PackedFloat32Array = rc.niveis
	var bd := INF
	var bl := 0.0
	var bi := 0
	var bu := 0.0
	for i in p2.size() - 1:
		var a := p2[i]
		var ab := p2[i + 1] - a
		var u := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		var dist := (a + ab * u).distance_to(q)
		if dist < bd:
			bd = dist
			bi = i
			bu = u
			bl = lerpf(nv[i], nv[i + 1], u)
	if bd > float(rc.largura):
		return {}
	return {"nivel": bl, "dist": bd, "t": (float(bi) + bu) / float(maxi(p2.size() - 1, 1)), "queda": nv[bi] - nv[bi + 1] > QUEDA_MIN}


## Um lago novo (não grava: quem grava é o WorldStore).
static func make_lake(id: String, centro: PackedFloat64Array, raio: float, nivel: float, nome: String = "") -> Dictionary:
	return {"id": id, "tipo": "lago", "dir": PlanetMath.to_array(centro), "raio": clampf(raio, 4.0, 2000.0), "nivel": nivel, "nome": nome}


## Planeja um rio pelo caminho desenhado: reamostra a cada RIO_PASSO, põe do alto para o baixo e
## dá a cada ponto um nível que nunca sobe. `largura` em metros, `prof` profundidade do leito.
func plan_river(id: String, caminho: Array, largura: float, prof: float, nome: String = "") -> Dictionary:
	var spec := terrain.spec
	var R := spec.radius()
	var pts: Array = []
	for i in caminho.size():
		var a := PlanetMath.of(caminho[i])
		if pts.is_empty():
			pts.append(a)
			continue
		var last: PackedFloat64Array = pts[pts.size() - 1]
		var dist := R * PlanetMath.angle(last, a)
		var n := int(floor(dist / RIO_PASSO))
		for k in range(1, n + 1):
			pts.append(PlanetMath.slerp(last, a, float(k) * RIO_PASSO / dist))
		if dist - float(n) * RIO_PASSO > RIO_PASSO * 0.4:
			pts.append(a)
	if pts.size() < 2:
		return {}
	var hs := []
	for p in pts:
		hs.append(terrain.height_dir(p))
	if float(hs[0]) < float(hs[hs.size() - 1]):
		pts.reverse()
		hs.reverse()
	var lv := []
	var cur := INF
	for i in pts.size():
		cur = minf(cur, float(hs[i]) - 0.5)
		lv.append(cur)
	var quedas := 0
	for i2 in range(1, lv.size()):
		if float(lv[i2 - 1]) - float(lv[i2]) > QUEDA_MIN:
			quedas += 1
	return {"id": id, "tipo": "rio", "pontos": pts.map(func(p: PackedFloat64Array) -> Array: return PlanetMath.to_array(p)), "niveis": lv,
		"largura": clampf(largura, 2.0, 200.0), "prof": clampf(prof, 0.5, 30.0), "nome": nome, "quedas": quedas}


## Qual água está neste ponto (para apagar): o corpo ou vazio.
func body_at(d: PackedFloat64Array) -> Dictionary:
	var R := terrain.spec.radius()
	for b in bodies:
		if str(b.tipo) == "lago" and R * PlanetMath.angle(d, PlanetMath.of(b.dir)) < float(b.raio):
			return b
	for rc in _rivers:
		if not river_hit(rc, d).is_empty():
			for b2 in bodies:
				if str(b2.get("id", "")) == str(rc.id):
					return b2
	return {}
