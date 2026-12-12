class_name WorldQuality
extends RefCounted
## Análise de qualidade do mundo (pedido de mundos, seção 22): olha uma área do mundo salvo e
## aponta o que está estranho — regiões vazias ou congestionadas, pontos de interesse sobrepostos,
## pontos em chão torto (que pareceriam flutuar ou afundar), lugares sem estrada, repetição demais,
## mudança brusca de bioma, peso de desenho, e conflitos de regra (cidade dentro d'água, perfil sem
## construções com cidades ancoradas). Cada achado diz onde, quanto e se tem correção automática.
## O que for marcado como intencional (em `mundo.json`, `intencional`) não aparece mais.
## Só lê; quem corrige é `fix` (pelo WorldStore, que grava).

const CELULA_M := 2000.0
const TIPOS := {
	"vazio": {"rotulo": "Região vazia", "gravidade": "baixa", "dica": "Nada para achar nem lugar habitado. Se é deserto de propósito, marque como intencional; senão, suba a densidade."},
	"congestionado": {"rotulo": "Região congestionada", "gravidade": "media", "dica": "Lugares e pontos demais juntos. Baixe a densidade de construções ou de pontos de interesse."},
	"sobreposto": {"rotulo": "Pontos sobrepostos", "gravidade": "media", "dica": "Dois pontos de interesse um em cima do outro. Correção: esconder o menor."},
	"torto": {"rotulo": "Ponto em chão torto", "gravidade": "baixa", "dica": "O chão sob o ponto sobe e desce demais: peças podem flutuar ou afundar. Correção: aplainar o chão sob ele."},
	"isolado": {"rotulo": "Lugar sem estrada", "gravidade": "media", "dica": "Nenhuma estrada chega a este lugar. Correção: desenhar um caminho até o lugar ligado mais perto."},
	"repeticao": {"rotulo": "Repetição", "gravidade": "baixa", "dica": "O mesmo tipo de ponto aparece vezes demais perto. Correção: esconder os excedentes."},
	"transicao": {"rotulo": "Transição brusca", "gravidade": "baixa", "dica": "Dois biomas que não combinam encostados (deserto com neve, floresta com deserto). Pinte uma faixa de transição ou marque como intencional."},
	"pesado": {"rotulo": "Região pesada", "gravidade": "media", "dica": "Muita coisa para desenhar junta (árvores, pedras, pontos). Pode pesar em computador modesto; baixe a vegetação ou as rochas ali."},
	"alagado": {"rotulo": "Lugar dentro d'água", "gravidade": "alta", "dica": "Um lago ou rio do criador cobre um lugar habitado. Correção: apagar essa água."},
	"conflito_perfil": {"rotulo": "Perfil × lugares", "gravidade": "baixa", "dica": "O perfil diz construções = nada, mas há lugares ancorados pelo universo. Eles continuam (é o combinado); só para saber."},
}
const BIOMAS_RUINS := [["deserto", "neve"], ["deserto", "geleira"], ["floresta", "deserto"], ["pantano", "deserto"], ["vulcanico", "neve"], ["praia", "neve"]]

var store: WorldStore
var terrain: PlanetTerrain
var places: PlanetPlaces
var points: WorldPoints
var roads: PlanetRoads


func _init(s: WorldStore) -> void:
	store = s
	terrain = s.planet
	places = PlanetPlaces.new(terrain)
	places.set_fixed(s.meta.get("regioes_planeta", {}))
	points = WorldPoints.new(terrain, places)
	points.hidden = s.hidden_points()
	roads = PlanetRoads.new(terrain, places)


static func label(tipo: String) -> String:
	return str(TIPOS.get(tipo, {}).get("rotulo", tipo))


## Analisa um quadrado de `km` de lado em volta de `centro`. Devolve {achados: [...], resumo: {tipo: n}, celulas, ms}.
func analyze(centro: PackedFloat64Array, km: float = 16.0) -> Dictionary:
	var t0 := Time.get_ticks_msec()
	var R := terrain.spec.radius()
	var half := km * 500.0
	var fr := LocalFrame.at_global(terrain.spec, centro)
	var out := []
	var pls := places.near(centro, half * 1.42, 3000)
	var big := points.near(centro, half * 1.42, ["medio", "grande", "extraordinario"], 60000)
	# Células: vazio, congestionado, pesado, transição.
	var n := int(ceil(km * 1000.0 / CELULA_M))
	var cells := []
	for iy in n:
		for ix in n:
			var off := Vector3((float(ix) + 0.5) * CELULA_M - half, 0.0, (float(iy) + 0.5) * CELULA_M - half)
			var d := PlanetMath.normalized(fr.to_global(off))
			var h := terrain.height_dir(d)
			var cell := {"dir": d, "terra": h > 0.0, "lugares": 0, "pontos": 0, "arvores": 0.0}
			cells.append(cell)
	var cidx := func(d: PackedFloat64Array) -> int:
		var lp := fr.to_local(PlanetMath.scale(d, R))
		var ix := int(floor((lp.x + half) / CELULA_M))
		var iy := int(floor((lp.z + half) / CELULA_M))
		return iy * n + ix if ix >= 0 and iy >= 0 and ix < n and iy < n else -1
	for p in pls:
		var k: int = cidx.call(PlanetMath.of(p.dir))
		if k >= 0:
			cells[k].lugares = int(cells[k].lugares) + (4 if str(p.tipo) in ["cidade", "metropole"] else 1)
	for q in big:
		var k2: int = cidx.call(PlanetMath.of(q.dir))
		if k2 >= 0:
			cells[k2].pontos = int(cells[k2].pontos) + 1
	for cell in cells:
		if not bool(cell.terra):
			continue
		var d2: PackedFloat64Array = cell.dir
		if int(cell.lugares) == 0 and int(cell.pontos) == 0:
			out.append(_issue("vazio", d2, CELULA_M * 0.5, "Nenhum lugar nem ponto de interesse em %d × %d km." % [int(CELULA_M / 1000.0), int(CELULA_M / 1000.0)]))
		elif int(cell.lugares) >= 4 and int(cell.pontos) >= 6 or int(cell.lugares) >= 6:
			out.append(_issue("congestionado", d2, CELULA_M * 0.5, "%d lugar(es) (cidade conta 4) e %d pontos médios ou maiores numa célula de %d km." % [int(cell.lugares), int(cell.pontos), int(CELULA_M / 1000.0)]))
		var b := terrain.gen.biome(d2)
		var dens := terrain.density_at(d2, "vegetacao") * float(PlanetTerrain.ARVORES_DENSIDADE.get(b, 0.0)) + terrain.density_at(d2, "rochas") * float(PlanetTerrain.ROCHAS_DENSIDADE.get(b, 0.0))
		if dens > 0.7:
			out.append(_issue("pesado", d2, CELULA_M * 0.5, "Cerca de %d árvores e pedras por hectare (%s)." % [int(round(dens * 156.0)), b]))
		for o in [[CELULA_M * 0.5, 0.0], [0.0, CELULA_M * 0.5]]:
			var e1 := PlanetMath.normalized(PlanetMath.cross(d2, PlanetMath.perpendicular(d2)))
			var e2 := PlanetMath.cross(d2, e1)
			var q2 := PlanetMath.normalized(PlanetMath.mad(PlanetMath.mad(d2, e1, float(o[0]) / R), e2, float(o[1]) / R))
			var b2 := terrain.gen.biome(q2)
			for pair in BIOMAS_RUINS:
				if (b == pair[0] and b2 == pair[1]) or (b == pair[1] and b2 == pair[0]):
					out.append(_issue("transicao", PlanetMath.slerp(d2, q2, 0.5), 300.0, "%s encostado em %s." % [b, b2]))
	# Pontos sobrepostos, em chão torto e repetição.
	var pts_all := big + points.near(centro, minf(half, 1500.0), ["pequeno"], 4000)
	for i in big.size():
		var a: Dictionary = big[i]
		var da := PlanetMath.of(a.dir)
		for j in range(i + 1, big.size()):
			var c: Dictionary = big[j]
			var dist := R * PlanetMath.angle(da, PlanetMath.of(c.dir))
			if dist < (float(a.raio) + float(c.raio)) * 0.8:
				var small: Dictionary = a if float(a.raio) <= float(c.raio) else c
				var it := _issue("sobreposto", da, maxf(float(a.raio), float(c.raio)), "%s e %s a %d m um do outro." % [str(a.rotulo), str(c.rotulo), int(dist)])
				it["corrigir"] = {"acao": "esconder_ponto", "id": str(small.id)}
				out.append(it)
		var relief := _relief(da, float(a.raio))
		if relief > maxf(4.0, float(a.raio) * 0.35):
			var it2 := _issue("torto", da, float(a.raio), "%s: o chão sobe e desce %d m sob ele." % [str(a.rotulo), int(relief)])
			it2["corrigir"] = {"acao": "aplainar", "dir": PlanetMath.to_array(da), "raio": float(a.raio) * 1.3}
			out.append(it2)
	var by_type := {}
	for q3 in pts_all:
		if str(q3.escala) == "pequeno":
			continue
		var key := str(q3.tipo)
		if not by_type.has(key):
			by_type[key] = []
		(by_type[key] as Array).append(q3)
	for key2 in by_type:
		var list: Array = by_type[key2]
		for q4 in list:
			var close := list.filter(func(x: Dictionary) -> bool: return x != q4 and R * PlanetMath.angle(PlanetMath.of(x.dir), PlanetMath.of(q4.dir)) < 2000.0)
			if close.size() >= 4:
				var extra := close.slice(3)
				var it3 := _issue("repeticao", PlanetMath.of(q4.dir), 2000.0, "%d × %s em 2 km." % [close.size() + 1, str(q4.rotulo)])
				it3["corrigir"] = {"acao": "esconder_varios", "ids": extra.map(func(x: Dictionary) -> String: return str(x.id))}
				out.append(it3)
				break
	# Lugares: sem estrada, dentro d'água, perfil.
	var anchored := 0
	for pl in pls:
		var dp := PlanetMath.of(pl.dir)
		var lp2 := fr.to_local(PlanetMath.scale(dp, R))
		if absf(lp2.x) > half or absf(lp2.z) > half:
			continue
		if str(pl.get("id", "")).begins_with("pl_") and (store.meta.get("regioes_planeta", {}) as Dictionary).values().any(func(v: Dictionary) -> bool: return str(v.get("id", "")) == str(pl.id)):
			anchored += 1
		if roads.links_of(pl).is_empty() and roads._back_links(pl).is_empty() and not _drawn_reaches(dp):
			var it4 := _issue("isolado", dp, 300.0, "%s (%s) não tem estrada." % [str(pl.nome), PlanetPlaces.TIPOS[str(pl.tipo)].rotulo])
			var near_one := _nearest_linked(pl)
			if not near_one.is_empty():
				it4["corrigir"] = {"acao": "caminho", "de": pl.dir, "para": near_one.dir, "para_nome": str(near_one.nome)}
			out.append(it4)
		var hh := terrain.height_dir(dp)
		var wl := terrain.water.level_at(dp, hh) if terrain.water != null else NAN
		if not is_nan(wl) and wl > hh + 0.5:
			var body := terrain.water.body_at(dp)
			var it5 := _issue("alagado", dp, 300.0, "%s está %.1f m debaixo d'água." % [str(pl.nome), wl - hh])
			if not body.is_empty():
				it5["corrigir"] = {"acao": "apagar_agua", "id": str(body.id)}
			out.append(it5)
	if terrain.profile.density("construcoes") <= 0.0 and anchored > 0:
		out.append(_issue("conflito_perfil", centro, half, "%d lugar(es) ancorado(s) com construções em \"nada\"." % anchored))
	# Intencional: some.
	var marks := store.intentional_marks()
	out = out.filter(func(it: Dictionary) -> bool:
		for m in marks:
			if (str(m.tipo) == str(it.tipo) or str(m.tipo) == "tudo") and R * PlanetMath.angle(PlanetMath.of(m.dir), PlanetMath.of(it.dir)) < float(m.raio):
				return false
		return true)
	var rank := {"alta": 0, "media": 1, "baixa": 2}
	out.sort_custom(func(a2: Dictionary, b2: Dictionary) -> bool: return int(rank[a2.gravidade]) < int(rank[b2.gravidade]))
	var summary := {}
	for it6 in out:
		summary[str(it6.tipo)] = int(summary.get(str(it6.tipo), 0)) + 1
	return {"achados": out, "resumo": summary, "celulas": cells.size(), "ms": Time.get_ticks_msec() - t0}


func _issue(tipo: String, d: PackedFloat64Array, raio: float, texto: String) -> Dictionary:
	var tp: Dictionary = TIPOS.get(tipo, {})
	return {"tipo": tipo, "rotulo": str(tp.get("rotulo", tipo)), "gravidade": str(tp.get("gravidade", "baixa")), "dica": str(tp.get("dica", "")),
		"dir": PlanetMath.to_array(d), "raio": raio, "texto": texto, "onde": terrain.hierarchy.describe(d)}


## Quanto o chão sobe e desce num círculo (centro e 8 pontos na borda).
func _relief(d: PackedFloat64Array, r: float) -> float:
	var R := terrain.spec.radius()
	var e1 := PlanetMath.normalized(PlanetMath.cross(d, PlanetMath.perpendicular(d)))
	var e2 := PlanetMath.cross(d, e1)
	var lo := terrain.height_dir(d)
	var hi := lo
	for k in 8:
		var a := TAU * float(k) / 8.0
		var q := PlanetMath.normalized(PlanetMath.mad(PlanetMath.mad(d, e1, cos(a) * r / R), e2, sin(a) * r / R))
		var h := terrain.height_dir(q)
		lo = minf(lo, h)
		hi = maxf(hi, h)
	return hi - lo


func _drawn_reaches(d: PackedFloat64Array) -> bool:
	var R := terrain.spec.radius()
	for rd in terrain.drawn_roads:
		var pts: Array = rd.pontos
		for p in [pts[0], pts[pts.size() - 1]]:
			if R * PlanetMath.angle(PlanetMath.of(p), d) < PlanetRoads.LIGA_DESENHADA_M:
				return true
	return false


## O lugar mais perto (até 25 km) que tem estrada.
func _nearest_linked(pl: Dictionary) -> Dictionary:
	for q in places.near(PlanetMath.of(pl.dir), 25000.0, 2000):
		if str(q.id) != str(pl.id) and (not roads.links_of(q).is_empty() or not roads._back_links(q).is_empty()):
			return q
	return {}


# ------------------------------------------------------------------ correções e marcas

## Aplica a correção automática de um achado (se ele tem). Grava. Devolve o texto do que fez ou "".
func fix(issue: Dictionary) -> String:
	var c: Dictionary = issue.get("corrigir", {})
	match str(c.get("acao", "")):
		"esconder_ponto":
			store.hide_points([str(c.id)])
			return "Ponto escondido."
		"esconder_varios":
			store.hide_points(c.ids)
			return "%d pontos escondidos." % (c.ids as Array).size()
		"aplainar":
			var d := PlanetMath.of(c.dir)
			var r := float(c.raio)
			var R := terrain.spec.radius()
			var e1 := PlanetMath.normalized(PlanetMath.cross(d, PlanetMath.perpendicular(d)))
			var e2 := PlanetMath.cross(d, e1)
			var acc := terrain.height_dir(d)
			for k in 8:
				var a := TAU * float(k) / 8.0
				acc += terrain.height_dir(PlanetMath.normalized(PlanetMath.mad(PlanetMath.mad(d, e1, cos(a) * r * 0.6 / R), e2, sin(a) * r * 0.6 / R)))
			var target := acc / 9.0
			for q in 3:
				store.brush_terrain("aplainar", d, r, 10.0, target)
			store.flush_grids()
			return "Chão aplainado em %d m (altura %.1f m)." % [int(r), target]
		"caminho":
			var res := store.make_road([c.de, c.para], "caminho")
			return ("Caminho desenhado até %s." % str(c.para_nome)) if not res.is_empty() else ""
		"apagar_agua":
			return "Água apagada." if store.remove_water(str(c.id)) else ""
	return ""


## Marca um achado como intencional: esse tipo de achado não aparece mais naquela área.
func mark_intentional(issue: Dictionary) -> void:
	store.mark_intentional(str(issue.tipo), PlanetMath.of(issue.dir), float(issue.raio) * 1.2)
