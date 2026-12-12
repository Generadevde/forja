class_name WorldPreview
extends RefCounted
## Prévia de um mundo para a Forja de Mundos (pedido de mundos, seção 19): monta o planeta com um
## perfil ainda não salvo, desenha o mapa do mundo e o de uma amostra (biomas, densidades,
## regiões) e conta o que há na amostra. Só dados: quem mostra é a tela.

const PONTO_COR := {"pequeno": Color("#cfd6c4"), "medio": Color("#f2c14e"), "grande": Color("#f26b3a"), "extraordinario": Color("#d05cff")}
const VIEWS := [["biomas", "Biomas e lugares"], ["pontos", "Pontos de interesse (amostra de 6 km)"], ["construcoes", "Densidade de construções"], ["vegetacao", "Densidade de vegetação"], ["regioes", "Regiões e caráter"], ["qualidade", "Qualidade (depois de analisar)"]]
const BIOMA_ROTULO := {"oceano": "mar", "praia": "praia", "campo": "campo", "floresta": "floresta", "pantano": "pântano", "deserto": "deserto", "geleira": "geleira", "neve": "neve", "montanha": "montanha", "vulcanico": "terra vulcânica"}
const CAR_COR := {"coracao": Color("#d8b24a"), "fronteira": Color("#7fa8c8"), "selvagem": Color("#3f8a4a"), "ermo": Color("#8a7f72"), "ruinas": Color("#9a5fa8")}


## O planeta como ficaria com este perfil (nada é gravado).
static func terrain_for(meta: Dictionary, profile: WorldProfile) -> PlanetTerrain:
	var spec: Dictionary = (meta.get("planeta", PlanetSpec.jupiter().to_dict()) as Dictionary).duplicate(true)
	if profile.data.identidade.has("raio_m"):
		spec["raio_m"] = float(profile.data.identidade.raio_m)
	var t := PlanetTerrain.new(PlanetSpec.new(profile.apply_to_spec(spec)), int(meta.get("seed", 1)))
	t.set_profile(profile)
	return t


## Ponto de terra firme número `k` (0 = a entrada do mundo), para olhar amostras diferentes.
static func sample_center(t: PlanetTerrain, meta: Dictionary, k: int) -> PackedFloat64Array:
	if k <= 0:
		var c0: Dictionary = meta.get("centro_planeta", {})
		if c0.has("dir"):
			return PlanetMath.of(c0.dir)
		return t.find_spawn(t.start_direction()).direction(t.spec)
	var found := 0
	for q in 4000:
		var d := PlanetGenerator.fibonacci_dir((q * 61 + 17) % 4000, 4000)
		var e := t.gen.elevation(d)
		if e > 20.0 and e < 2000.0:
			found += 1
			if found == k:
				return d
	return t.find_spawn(t.start_direction()).direction(t.spec)


static func _heat(f: float) -> Color:
	var k := clampf(f / 2.4, 0.0, 1.0)
	if f <= 0.0:
		return Color("#15151c")
	return Color("#243046").lerp(Color("#e8c24a"), k) if k < 0.6 else Color("#e8c24a").lerp(Color("#e85a3a"), (k - 0.6) / 0.4)


## Mapa do mundo inteiro (latitude × longitude), cor do bioma.
static func world_map(t: PlanetTerrain, w: int = 240, h: int = 120) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in h:
		var lat := (0.5 - (float(y) + 0.5) / float(h)) * PI
		for x in w:
			var lon := ((float(x) + 0.5) / float(w) - 0.5) * TAU
			var d := PackedFloat64Array([cos(lat) * sin(lon), sin(lat), cos(lat) * cos(lon)])
			var e := t.gen.elevation(d)
			var c := t.color_at(d, e, 0.0, t.gen.climate(d)) if e >= 0.0 else Color("#1f4f78").darkened(clampf(-e / 9000.0, 0.0, 0.5))
			img.set_pixel(x, y, c)
	return img


## Mapa de uma amostra quadrada de `km` de lado em volta de `center`, na vista pedida.
static func sample_map(t: PlanetTerrain, center: PackedFloat64Array, km: float, px: int, view: String) -> Image:
	var img := Image.create(px, px, false, Image.FORMAT_RGB8)
	var fr := LocalFrame.at_global(t.spec, center)
	var half := km * 500.0
	for y in px:
		for x in px:
			var off := Vector3((float(x) + 0.5) / float(px) * 2.0 - 1.0, 0.0, (float(y) + 0.5) / float(px) * 2.0 - 1.0) * half
			var d := PlanetMath.normalized(fr.to_global(off))
			var e := t.gen.elevation(d)
			var c: Color
			if e < 0.0:
				c = Color("#1f4f78")
			elif view == "construcoes" or view == "vegetacao":
				c = _heat(t.density_at(d, view))
			elif view == "pontos":
				c = t.color_at(d, e, 0.0, t.gen.climate(d)).darkened(0.45)
			elif view == "regioes":
				var r := t.hierarchy.region_of(d)
				var s := t.hierarchy.subregion_of(d)
				c = (CAR_COR.get(str(r.carater), Color.GRAY) as Color).darkened(0.25 * float(absi(hash(str(s.id))) % 4) / 3.0)
			else:
				c = t.color_at(d, e, 0.0, t.gen.climate(d))
			img.set_pixel(x, y, c)
	if view == "pontos":
		var pts := WorldPoints.new(t)
		var found := pts.near(center, half * 1.42, [], 30000)
		found.reverse()
		for p in found:
			var lpp := fr.to_local(PlanetMath.scale(PlanetMath.of(p.dir), t.spec.radius()))
			var px2 := int((lpp.x / half + 1.0) * 0.5 * px)
			var py2 := int((lpp.z / half + 1.0) * 0.5 * px)
			var rr: int = {"pequeno": 0, "medio": 1, "grande": 2, "extraordinario": 4}.get(str(p.escala), 0)
			for a2 in range(-rr, rr + 1):
				for b2 in range(-rr, rr + 1):
					if a2 * a2 + b2 * b2 <= rr * rr and px2 + a2 >= 0 and px2 + a2 < px and py2 + b2 >= 0 and py2 + b2 < px:
						img.set_pixel(px2 + a2, py2 + b2, PONTO_COR[str(p.escala)])
	if (view == "biomas" or view == "construcoes" or view == "pontos") and km <= 90.0:
		for pl in PlanetPlaces.new(t).near(center, half * 1.42, 2600):
			var lp := fr.to_local(PlanetMath.scale(PlanetMath.of(pl.dir), t.spec.radius()))
			var mx := int((lp.x / half + 1.0) * 0.5 * px)
			var my := int((lp.z / half + 1.0) * 0.5 * px)
			var r2: int = {"aldeia": 1, "vila": 2, "cidade": 3, "metropole": 5}.get(str(pl.tipo), 1)
			for a in range(-r2, r2 + 1):
				for b in range(-r2, r2 + 1):
					if a * a + b * b <= r2 * r2 and mx + a >= 0 and mx + a < px and my + b >= 0 and my + b < px:
						img.set_pixel(mx + a, my + b, Color("#fff4d8") if a * a + b * b < r2 * r2 or r2 == 1 else Color("#3a2a18"))
	return img


## Mapa da análise de qualidade: os biomas da área e um círculo em cada achado (vermelho grave,
## laranja médio, amarelo leve).
static func quality_map(t: PlanetTerrain, center: PackedFloat64Array, km: float, px: int, achados: Array) -> Image:
	var img := sample_map(t, center, km, px, "biomas")
	var fr := LocalFrame.at_global(t.spec, center)
	var half := km * 500.0
	var cols := {"alta": Color("#ff4a3a"), "media": Color("#ffa63a"), "baixa": Color("#ffe14a")}
	for it in achados:
		var lp := fr.to_local(PlanetMath.scale(PlanetMath.of(it.dir), t.spec.radius()))
		var cx := (lp.x / half + 1.0) * 0.5 * px
		var cy := (lp.z / half + 1.0) * 0.5 * px
		var rr := maxf(2.0, float(it.raio) / (half * 2.0) * px)
		var col: Color = cols.get(str(it.gravidade), Color.WHITE)
		for k in 48:
			var a := TAU * float(k) / 48.0
			var x := int(cx + cos(a) * rr)
			var y := int(cy + sin(a) * rr)
			if x >= 0 and y >= 0 and x < px and y < px:
				img.set_pixel(x, y, col)
	return img


## Pontos de interesse numa amostra: quantos de cada escala e de cada tipo, e o ritmo a pé
## (de quantos em quantos segundos algo novo entra na vista, andando 8 km em linha reta).
static func points_stats(t: PlanetTerrain, center: PackedFloat64Array, km: float) -> Dictionary:
	var pts := WorldPoints.new(t)
	var by_scale := {"pequeno": 0, "medio": 0, "grande": 0, "extraordinario": 0}
	var by_type := {}
	for p in pts.near(center, km * 500.0, [], 30000):
		by_scale[str(p.escala)] = int(by_scale[str(p.escala)]) + 1
		if str(p.escala) != "pequeno":
			by_type[str(p.rotulo)] = int(by_type.get(str(p.rotulo), 0)) + 1
	var rh := pts.travel_rhythm(center, 0.7, 8000.0)
	return {"escalas": by_scale, "tipos": by_type, "ritmo": {"pequeno": float(rh.pequeno.mediana_s), "medio": float(rh.medio.mediana_s), "grande": float(rh.grande.mediana_s)}}


## O que há na amostra: lugares por tipo, gente, biomas, densidades e os nomes da hierarquia.
static func sample_stats(t: PlanetTerrain, center: PackedFloat64Array, km: float) -> Dictionary:
	var half := km * 500.0
	var places := PlanetPlaces.new(t).near(center, half, 2600)
	var kinds := {"aldeia": 0, "vila": 0, "cidade": 0, "metropole": 0}
	var pop := 0
	for pl in places:
		kinds[str(pl.tipo)] = int(kinds.get(str(pl.tipo), 0)) + 1
		pop += int(pl.populacao)
	var fr := LocalFrame.at_global(t.spec, center)
	var biomes := {}
	var regs := {}
	var veg := 0.0
	var n := 0
	for a in range(-6, 7):
		for b in range(-6, 7):
			var d := PlanetMath.normalized(fr.to_global(Vector3(a, 0, b) * (half / 6.5)))
			var bi := t.gen.biome(d)
			biomes[bi] = int(biomes.get(bi, 0)) + 1
			if bi != "oceano":
				regs[str(t.hierarchy.region_of(d).nome)] = str(t.hierarchy.region_of(d).carater_rotulo)
				veg += t.density_at(d, "vegetacao")
				n += 1
	var h := t.hierarchy.at(center)
	return {"lugares": places.size(), "tipos": kinds, "gente": pop, "biomas": biomes, "regioes": regs, "vegetacao_media": veg / maxf(1.0, float(n)),
		"onde": t.hierarchy.describe(center), "continente": h.continente, "regiao": h.regiao, "subregiao": h.subregiao,
		"nomes": places.slice(0, 6).map(func(p: Dictionary) -> String: return "%s (%s)" % [str(p.nome), str(PlanetPlaces.TIPOS[str(p.tipo)].rotulo)])}
