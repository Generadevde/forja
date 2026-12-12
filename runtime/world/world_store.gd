class_name WorldStore
extends RefCounted
## Persistência do Mundo Principal de um universo (Era dos Universos Vivos, §35): particionada e
## esparsa, ao lado do estado do universo. Nunca um arquivo gigante:
##   mundo/mundo.json          seed, tamanho, versão, chunks alterados, posições salvas
##   mundo/chunks/<cx>_<cz>.json  só os chunks que alguém alterou (terreno; depois construções)
## Escrita atômica com backups (AtomicFile), como todo save da FORJA.

const VERSION := 1
const GEOGRAFIA := ["relevo", "oceanos", "raio_m"]     # o que do perfil mexe no chão já pisado

var dir := ""
var meta: Dictionary = {}
var terrain: TerrainGenerator
var planet: PlanetTerrain = null      # formato "planeta" (Projeto Júpiter); null no mundo plano
var _dirty_grids := {}                # chunks mexidos pelo pincel e ainda não gravados
var _builds: WorldBuilds = null


static func dir_for(universe_id: String, root: String = "user://forja/universos") -> String:
	return UniverseState.dir_for(universe_id, root).path_join("mundo")


static func exists(universe_id: String, root: String = "user://forja/universos") -> bool:
	return FileAccess.file_exists(dir_for(universe_id, root).path_join("mundo.json"))


## Abre o mundo do universo; se não existir, cria com a seed e o tamanho dados (nada é gerado
## antes de ser preciso: só os metadados vão para o disco).
static func open(universe_id: String, root: String = "user://forja/universos", seed_value: int = 0, preset: String = "epico", formato: String = "plano") -> WorldStore:
	var s := WorldStore.new()
	s.dir = dir_for(universe_id, root)
	var r := AtomicFile.read_json(s.dir.path_join("mundo.json"))
	if r.ok and typeof(r.data) == TYPE_DICTIONARY:
		s.meta = r.data
	else:
		var sd := seed_value if seed_value != 0 else absi(hash(universe_id)) % 1000000 + 1
		s.meta = {"forja_mundo": VERSION, "seed": sd, "tamanho": preset, "chunks_por_eixo": int(WorldCoords.PRESETS.get(preset, 512)),
			"criado_em": DefTypes.now_iso(), "chunks_alterados": [], "posicoes": {}}
		# Mundo novo: planeta do tamanho de Júpiter (Anexo VI) ou plano (formato opcional).
		if formato == "planeta":
			s.meta.formato = "planeta"
			s.meta.planeta = PlanetSpec.jupiter().to_dict()
	s.terrain = TerrainGenerator.new(int(s.meta.seed), int(s.meta.chunks_por_eixo))
	if s.is_planet():
		var prof := WorldProfile.from_meta(s.meta)
		var aguas: Variant = s.meta.get("aguas", [])
		s.planet = PlanetTerrain.new(PlanetSpec.new(prof.apply_to_spec(s.meta.get("planeta", {}))), int(s.meta.seed))
		s.planet.set_profile(prof)
		s.planet.water.set_bodies(aguas if aguas is Array else [])
		var rds: Variant = s.meta.get("estradas", [])
		s.planet.drawn_roads = (rds as Array).filter(func(r: Variant) -> bool: return r is Dictionary and r.get("pontos") is Array and (r.pontos as Array).size() >= 2) if rds is Array else []
		s._apply_cities()
		var cls: Variant = s.meta.get("climas_lugar", [])
		s.planet.climates = (cls as Array).filter(func(c: Variant) -> bool: return c is Dictionary and c.get("dir") is Array) if cls is Array else []
	for k in s.meta.get("chunks_alterados", []):
		var cr := AtomicFile.read_json(s.dir.path_join("chunks").path_join("%s.json" % k))
		if cr.ok and typeof(cr.data) == TYPE_DICTIONARY:
			if s.planet != null:
				if not (cr.data.get("terreno", []) as Array).is_empty():
					s.planet.edits[int(str(k))] = cr.data.get("terreno", [])
				var gr: Variant = cr.data.get("grade", [])
				if gr is Array and (gr as Array).size() == (PlanetTerrain.GRID + 1) * (PlanetTerrain.GRID + 1):
					s.planet.grids[int(str(k))] = PackedFloat32Array(gr)
				var pin: Variant = cr.data.get("pintura", {})
				if pin is Dictionary:
					var layers := {}
					for layer in pin:
						if not str(layer) in PlanetTerrain.CAMADAS or typeof(pin[layer]) != TYPE_STRING:
							continue
						var raw := Marshalls.base64_to_raw(str(pin[layer]))
						if raw.size() == (PlanetTerrain.GRID + 1) * (PlanetTerrain.GRID + 1):
							layers[str(layer)] = raw
					if not layers.is_empty():
						s.planet.paints[int(str(k))] = layers
			else:
				s.terrain.edits[str(k)] = cr.data.get("terreno", [])
	return s


## O perfil do mundo (identidade e densidades). Sem perfil gravado, é o padrão.
func profile() -> WorldProfile:
	return planet.profile if planet != null else WorldProfile.from_meta(meta)


## Troca o perfil e grava. O planeta precisa ser reaberto (`WorldStore.open`) para a geração
## valer; o que foi feito à mão (terreno alterado, regiões ancoradas, posições) não é tocado.
## A GEOGRAFIA (relevo, parte de mar, tamanho) só troca enquanto o mundo está intocado: depois
## disso há lugares ancorados e posições salvas que dependem dela, e o perfil novo fica com a
## geografia de antes. Densidades, clima e cores trocam sempre.
func set_profile(p: WorldProfile) -> Error:
	if planet != null and not can_resize():
		var old := profile()
		for k in GEOGRAFIA:
			if old.data.identidade.has(k):
				p.data.identidade[k] = old.data.identidade[k]
			else:
				p.data.identidade.erase(k)
	meta.perfil = p.to_dict()
	if planet != null and p.data.identidade.has("raio_m"):
		(meta.planeta as Dictionary)["raio_m"] = float(p.data.identidade.raio_m)
	return save_meta()


## Dá para trocar o tamanho do mundo? Só enquanto ninguém mexeu nele (as alterações do terreno e
## as posições salvas dependem do raio).
func can_resize() -> bool:
	if int(meta.get("construcoes", 0)) > 0 or not (meta.get("cidades_criador", []) as Array).is_empty():
		return false
	return (meta.get("chunks_alterados", []) as Array).is_empty() and (meta.get("posicoes", {}) as Dictionary).is_empty() and (meta.get("regioes_planeta", {}) as Dictionary).is_empty()


## Mundos antigos (sem "formato") são planos e continuam como estão.
func is_planet() -> bool:
	return str(meta.get("formato", "plano")) == "planeta"


func save_meta() -> Error:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	return AtomicFile.write_json(dir.path_join("mundo.json"), meta)


## Alteração do terreno que fica: grava só os chunks tocados.
func edit_terrain(e: Dictionary) -> Error:
	if planet != null:
		return _edit_planet(e)
	var touched := terrain.add_edit(e)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir.path_join("chunks")))
	var list: Array = meta.get("chunks_alterados", [])
	for k in touched:
		var err := AtomicFile.write_json(dir.path_join("chunks").path_join("%s.json" % k), {"forja_chunk": VERSION, "chave": k, "terreno": terrain.edits[k]})
		if err != OK:
			return err
		if not k in list:
			list.append(k)
	meta.chunks_alterados = list
	return save_meta()


## Planeta: a alteração vale nos chunks que toca (chave de 64 bits), mesmo nunca carregados.
func _edit_planet(e: Dictionary) -> Error:
	var touched := planet.add_edit(e)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir.path_join("chunks")))
	var list: Array = meta.get("chunks_alterados", [])
	for k in touched:
		var err := _write_planet_chunk(int(k))
		if err != OK:
			return err
		if not str(k) in list:
			list.append(str(k))
	meta.chunks_alterados = list
	meta.ultimas_chaves = touched
	return save_meta()


## Grava o que alguém mudou num chunk do planeta: as alterações (crateras…) e a grade do pincel.
func _write_planet_chunk(k: int) -> Error:
	var data := {"forja_chunk": VERSION, "chave": k, "terreno": planet.edits.get(k, [])}
	if planet.grids.has(k):
		data["grade"] = Array(planet.grids[k])
	var pl := planet.paint_layers(k)
	if not pl.is_empty():
		var enc := {}
		for layer in pl:
			enc[layer] = Marshalls.raw_to_base64(pl[layer])
		data["pintura"] = enc
	return AtomicFile.write_json(dir.path_join("chunks").path_join("%d.json" % k), data)


## Pincel do modo criador (FM-04): muda o chão agora e marca os chunks para gravar. A gravação
## acontece em `flush_grids` (no fim da pincelada), para não escrever arquivo a cada passada.
func brush_terrain(tipo: String, centro: PackedFloat64Array, raio: float, forca: float, alvo: float = 0.0) -> Dictionary:
	if planet == null:
		return {"chaves": [], "antes": {}}
	var r := planet.brush(tipo, centro, raio, forca, alvo, locks())
	for k in r.chaves:
		_dirty_grids[int(k)] = true
	return r


## Pintura do modo criador (FM-06); respeita as áreas travadas.
func paint_terrain(layer: String, valor: int, centro: PackedFloat64Array, raio: float) -> Dictionary:
	if planet == null:
		return {"chaves": [], "antes": {}}
	var r := planet.paint(layer, valor, centro, raio, locks())
	for k in r.chaves:
		_dirty_grids[int(k)] = true
	return r


## Restaurar o natural numa área (seção 18); respeita as áreas travadas.
func restore_terrain(centro: PackedFloat64Array, raio: float, forca: float = 10.0) -> Dictionary:
	if planet == null:
		return {"chaves": [], "antes": {}}
	var r := planet.restore_area(centro, raio, forca, locks())
	for k in r.chaves:
		_dirty_grids[int(k)] = true
	return r


## Repõe um retrato de chunks (desfazer e refazer de pincel, pintura e restaurar).
func restore_snapshot(map: Dictionary) -> void:
	if planet == null:
		return
	planet.restore_snapshot(map)
	for k in map:
		_dirty_grids[int(k)] = true


# ------------------------------------------------------------------ água do criador (FM-05)

## Lago: um círculo enchido até `nivel`; a borda baixa vira represa. Grava. Devolve {corpo, chaves, antes}.
func make_lake(centro: PackedFloat64Array, raio: float, nivel: float, nome: String = "") -> Dictionary:
	if planet == null:
		return {}
	var body := PlanetWater.make_lake(_water_id(), centro, raio, nivel, nome)
	var r := planet.dam_lake(body, locks())
	for k in r.chaves:
		_dirty_grids[int(k)] = true
	_add_water(body)
	flush_grids()
	r["corpo"] = body
	return r


## Rio pelo caminho desenhado (direções): a água desce do alto para o baixo e o leito é cavado.
## Grava. Devolve {corpo, chaves, antes} ou vazio se o caminho é curto demais.
func make_river(caminho: Array, largura: float, prof: float, nome: String = "") -> Dictionary:
	if planet == null:
		return {}
	var body := planet.water.plan_river(_water_id(), caminho, largura, prof, nome)
	if body.is_empty():
		return {}
	var r := planet.carve_river(body, locks())
	for k in r.chaves:
		_dirty_grids[int(k)] = true
	_add_water(body)
	flush_grids()
	r["corpo"] = body
	return r


## Tira uma água (o leito cavado e a represa ficam: o desfazer devolve tudo).
func remove_water(id: String) -> bool:
	var list: Array = (meta.get("aguas", []) as Array).filter(func(b: Dictionary) -> bool: return str(b.get("id", "")) != id)
	if list.size() == (meta.get("aguas", []) as Array).size():
		return false
	set_waters(list)
	return true


## Põe a lista inteira de águas (desfazer e refazer). Grava.
func set_waters(list: Array) -> void:
	meta.aguas = list.duplicate(true)
	if planet != null:
		planet.water.set_bodies(meta.aguas)
	save_meta()


func waters() -> Array:
	return (meta.get("aguas", []) as Array).duplicate(true)


func _add_water(body: Dictionary) -> void:
	var list: Array = meta.get("aguas", [])
	list.append(body)
	set_waters(list)


func _water_id() -> String:
	var n := int(meta.get("proxima_agua", 1))
	meta.proxima_agua = n + 1
	return "agua_%d" % n


# ------------------------------------------------------------------ estradas desenhadas (FM-10)

## Estrada ou caminho pelo caminho desenhado (direções). Fica por cima do chão (não mexe no
## terreno: numa malha de 8 m, assentar o chão enterrava a fita); sobre água vira ponte. Grava.
func make_road(caminho: Array, tipo: String = "estrada") -> Dictionary:
	if planet == null:
		return {}
	var n := int(meta.get("proxima_estrada", 1))
	meta.proxima_estrada = n + 1
	var body := PlanetRoads.make_drawn(planet, "estrada_%d" % n, caminho, tipo)
	if body.is_empty():
		return {}
	var list: Array = meta.get("estradas", [])
	list.append(body)
	set_roads(list)
	return {"chaves": [], "antes": {}, "corpo": body}


# ------------------------------------------------------------------ clima e luz por lugar (FM-07)

const TEMPOS_LUGAR := ["", "limpo", "nublado", "chuva", "tempestade", "neve", "neblina", "cinzas"]


## Fixa clima e/ou hora num círculo (direção, raio em m). `tempo` "" = o natural; `hora` < 0 = o
## ciclo do dia. Os dois naturais apagam o clima do lugar que contém o ponto. Devolve o registro.
func set_place_climate(d: PackedFloat64Array, raio: float, tempo: String, hora: float) -> Dictionary:
	if planet == null or not tempo in TEMPOS_LUGAR:
		return {}
	var list: Array = (meta.get("climas_lugar", []) as Array).duplicate(true)
	var R := planet.spec.radius()
	# O de raio menor que contém o ponto (para apagar) e, para trocar, só se o clique foi perto do
	# meio dele (até um quarto do raio): fora disso, um clima novo dentro do outro (o menor vale).
	var hit := -1
	var hr := INF
	for i in list.size():
		var c: Dictionary = list[i]
		if R * PlanetMath.angle(d, PlanetMath.of(c.dir)) <= float(c.raio) and float(c.raio) < hr:
			hr = float(c.raio)
			hit = i
	if hit >= 0 and not (tempo.is_empty() and hora < 0.0) and R * PlanetMath.angle(d, PlanetMath.of(list[hit].dir)) > float(list[hit].raio) * 0.25:
		hit = -1
	if tempo.is_empty() and hora < 0.0:
		if hit >= 0:
			var gone: Dictionary = list[hit]
			list.remove_at(hit)
			set_place_climates(list)
			return {"apagado": gone}
		return {}
	var n := int(meta.get("proximo_clima", 1))
	var rec := {"id": "clima_%d" % n, "dir": PlanetMath.to_array(d), "raio": clampf(raio, 20.0, 20000.0), "tempo": tempo, "hora": clampf(hora, -1.0, 23.99) if hora >= 0.0 else -1.0}
	if hit >= 0:
		rec.id = str(list[hit].id)
		rec.dir = list[hit].dir
		rec.raio = list[hit].raio
		list[hit] = rec
	else:
		meta.proximo_clima = n + 1
		list.append(rec)
	set_place_climates(list)
	return rec


func place_climates() -> Array:
	return (meta.get("climas_lugar", []) as Array).duplicate(true)


func set_place_climates(list: Array) -> void:
	meta.climas_lugar = list.duplicate(true)
	if planet != null:
		planet.climates = meta.climas_lugar
	save_meta()


# ------------------------------------------------------------------ cidades do criador (CN-06)

## Cidade pelo contorno (direções no planeta, em ordem): o centro é a média, o contorno fica em
## metros no referencial do centro; ocupa a célula de lugar do centro (no lugar do que a geração
## punha lá). `tamanho` = aldeia | vila | cidade | metropole; `estilo` (cores e material) e `cultura`
## (nomes) da tabela. Devolve o lugar ({} se o contorno não serve) e um `erro` quando recusa.
func make_city(contorno: Array, tamanho: String, estilo: String = "do_lugar", cultura: String = "", nome: String = "") -> Dictionary:
	if planet == null or contorno.size() < 3:
		return {"erro": "Desenhe o contorno com pelo menos três pontos."}
	var cc: Dictionary = WorldBuilds.cfg().get("cidades", {})
	var sum := PackedFloat64Array([0.0, 0.0, 0.0])
	for p in contorno:
		sum = PlanetMath.add(sum, PlanetMath.of(p))
	var centre := PlanetMath.normalized(sum)
	var fr := LocalFrame.at_global(planet.spec, centre)
	var poly := PackedVector2Array()
	var raio := 0.0
	for p in contorno:
		var l := fr.to_local(PlanetMath.scale(PlanetMath.of(p), planet.spec.radius()))
		poly.append(Vector2(l.x, l.z))
		raio = maxf(raio, Vector2(l.x, l.z).length())
	var area := 0.0
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		area += a.x * b.y - b.x * a.y
	area = absf(area) * 0.5
	if area < float(cc.get("area_minima_m2", 3000.0)):
		return {"erro": "Contorno pequeno demais para uma cidade (%.0f m²)." % area}
	if raio > float(cc.get("raio_maximo_m", 6000.0)):
		return {"erro": "Contorno grande demais (%.1f km do meio à borda)." % (raio / 1000.0)}
	if not Geometry2D.is_point_in_polygon(Vector2.ZERO, poly):
		return {"erro": "O meio do contorno ficou fora dele: desenhe uma forma mais cheia."}
	var k := PlanetPlaces.cell_key(centre)
	var list: Array = meta.get("cidades_criador", [])
	for o in list:
		if str(o.get("celula", "")) == str(k):
			return {"erro": "Já há uma cidade sua nesta área: apague-a (Ctrl+Z) ou desenhe mais longe."}
	var tams: Array = cc.get("tamanhos", ["vila"])
	if not tamanho in tams:
		tamanho = "vila"
	var lib := ProcLibrary.shared()
	if cultura.is_empty():
		var cults: Array = lib.section("culturas").keys()
		cults.sort()
		cultura = str(cults[absi(k) % cults.size()]) if not cults.is_empty() else ""
	var rng := ProcRng.new(absi(hash(str(k) + ":" + tamanho)))
	if nome.is_empty():
		nome = lib.name_for(rng.sub("nome"), cultura)
	var h := planet.height_dir(centre)
	var pop: Array = PlanetPlaces.TIPOS.get(tamanho, PlanetPlaces.TIPOS.vila).pop
	# "celula" em texto: a chave passa de 2^53 e o JSON perderia dígitos.
	var pl := {"id": "pl_%d" % k, "celula": str(k), "nome": nome, "tipo": tamanho, "cultura": cultura, "estilo": estilo, "criador": true,
		"dir": PlanetMath.to_array(centre), "planeta": PlanetCoord.from_global(planet.spec, PlanetMath.scale(centre, planet.spec.radius() + h)).to_dict(),
		"altura": h, "raio": raio, "populacao": int((int(pop[0]) + int(pop[1])) / 2), "bioma": planet.gen.biome(centre, h),
		"contorno": Array(poly).map(func(v: Vector2) -> Array: return [snappedf(v.x, 0.1), snappedf(v.y, 0.1)])}
	list.append(pl)
	set_cities(list)
	return pl


func cities() -> Array:
	return (meta.get("cidades_criador", []) as Array).duplicate(true)


func set_cities(list: Array) -> void:
	meta.cidades_criador = list.duplicate(true)
	_apply_cities()
	save_meta()


func remove_city(id: String) -> bool:
	var list: Array = (meta.get("cidades_criador", []) as Array).filter(func(o: Dictionary) -> bool: return str(o.get("id", "")) != id)
	if list.size() == (meta.get("cidades_criador", []) as Array).size():
		return false
	set_cities(list)
	return true


func _apply_cities() -> void:
	if planet == null:
		return
	planet.custom_places = {}
	for o in meta.get("cidades_criador", []):
		if o is Dictionary and str(o.get("celula", "")).is_valid_int() and o.get("dir") is Array:
			planet.custom_places[int(str(o.celula))] = o


func roads() -> Array:
	return (meta.get("estradas", []) as Array).duplicate(true)


func set_roads(list: Array) -> void:
	meta.estradas = list.duplicate(true)
	if planet != null:
		planet.drawn_roads = meta.estradas
	save_meta()


func remove_road(id: String) -> bool:
	var list: Array = (meta.get("estradas", []) as Array).filter(func(b: Dictionary) -> bool: return str(b.get("id", "")) != id)
	if list.size() == (meta.get("estradas", []) as Array).size():
		return false
	set_roads(list)
	return true


# ------------------------------------------------------------------ qualidade (seção 22)

## Pontos de interesse escondidos (id -> true).
func hidden_points() -> Dictionary:
	var out := {}
	for id in meta.get("pontos_ocultos", []):
		out[str(id)] = true
	return out


func hide_points(ids: Array) -> void:
	var list: Array = meta.get("pontos_ocultos", [])
	for id in ids:
		if not str(id) in list:
			list.append(str(id))
	meta.pontos_ocultos = list
	save_meta()


## Marcas de "é de propósito": [{tipo, dir, raio}] (tipo "tudo" vale para qualquer achado).
func intentional_marks() -> Array:
	return (meta.get("intencional", []) as Array).filter(func(m: Variant) -> bool: return m is Dictionary and m.get("dir") is Array)


func mark_intentional(tipo: String, d: PackedFloat64Array, raio: float) -> void:
	var list: Array = meta.get("intencional", [])
	list.append({"tipo": tipo, "dir": PlanetMath.to_array(d), "raio": raio})
	meta.intencional = list
	save_meta()


# ------------------------------------------------------------------ construções (CN-01..03)

## As obras do mundo (arquivo à parte, `construcoes.json`).
func builds() -> WorldBuilds:
	if _builds == null:
		_builds = WorldBuilds.open(dir, planet.spec if planet != null else PlanetSpec.jupiter())
		var rg: Variant = meta.get("regras_construcao", {})
		_builds.regras = WorldBuilds.check_rules(rg).regras if rg is Dictionary else {}
	return _builds


## Regras de construção deste mundo (CN-10): confere, grava no mundo.json e passa a valer.
func set_build_rules(d: Dictionary) -> Dictionary:
	var r := WorldBuilds.check_rules(d)
	if not bool(r.ok):
		return r
	meta.regras_construcao = (r.regras as Dictionary).duplicate()
	builds().regras = (r.regras as Dictionary).duplicate()
	save_meta()
	return r


## Grava as obras e anota no mundo.json quantas há (mundo com obra conta como mexido).
func save_builds() -> Error:
	var b := builds()
	meta.construcoes = b.obras.size()
	save_meta()
	return b.save()


## Áreas travadas (seção 18): nem pincel, nem pintura, nem restaurar mexem dentro delas.
## Em `mundo.json` (`travas`: [{dir, raio, nome}]). Devolve [[direção, raio]].
func locks() -> Array:
	var out := []
	for lk in meta.get("travas", []):
		if lk is Dictionary and lk.get("dir") is Array and (lk.dir as Array).size() == 3:
			out.append([PlanetMath.of(lk.dir), float(lk.get("raio", 0.0))])
	return out


## Trava uma área nova ou, se o ponto já está numa travada, destrava aquela. Grava.
## Devolve {"travou": bool, "nome": String}.
func toggle_lock(d: PackedFloat64Array, raio: float, nome: String = "") -> Dictionary:
	var list: Array = meta.get("travas", [])
	for q in list.size():
		var lk: Dictionary = list[q]
		if planet != null and planet.spec.radius() * PlanetMath.angle(PlanetMath.of(lk.dir), d) < float(lk.raio):
			list.remove_at(q)
			meta.travas = list
			save_meta()
			return {"travou": false, "nome": str(lk.get("nome", ""))}
	list.append({"dir": PlanetMath.to_array(d), "raio": clampf(raio, 2.0, 5000.0), "nome": nome})
	meta.travas = list
	save_meta()
	return {"travou": true, "nome": nome}


## Repõe grades (desfazer e refazer) e marca para gravar.
func restore_grids(map: Dictionary) -> void:
	if planet == null:
		return
	planet.set_grids(map)
	for k in map:
		_dirty_grids[int(k)] = true


## Grava os chunks mexidos pelo pincel desde a última vez (FM-03).
func flush_grids() -> Error:
	if planet == null or _dirty_grids.is_empty():
		return OK
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir.path_join("chunks")))
	var list: Array = meta.get("chunks_alterados", [])
	for k in _dirty_grids:
		var err := _write_planet_chunk(int(k))
		if err != OK:
			return err
		if not str(k) in list:
			list.append(str(k))
	_dirty_grids.clear()
	meta.chunks_alterados = list
	return save_meta()


## Posição no planeta: coordenada de alta precisão + eixo do referencial + frente (globais).
func save_planet_position(who: String, c: PlanetCoord, ex: PackedFloat64Array, frente: PackedFloat64Array, extra: Dictionary = {}) -> Error:
	var p := {"planeta": c.to_dict(), "ex": PlanetMath.to_array(ex), "frente": PlanetMath.to_array(frente), "salvo_em": DefTypes.now_iso()}
	p.merge(extra, true)
	(meta.posicoes as Dictionary)[who] = p
	meta.ultimo = who
	return save_meta()


func has_planet_position(who: String) -> bool:
	return (meta.get("posicoes", {}).get(who, {}) as Dictionary).has("planeta")


## Posição de quem (instância do universo ou definição) em coordenadas persistentes.
func save_position(who: String, global_pos: Vector3, extra: Dictionary = {}) -> Error:
	var p := WorldCoords.to_persistent(global_pos)
	p.merge(extra, true)
	p.salvo_em = DefTypes.now_iso()
	(meta.posicoes as Dictionary)[who] = p
	meta.ultimo = who
	return save_meta()


func has_position(who: String) -> bool:
	return (meta.get("posicoes", {}) as Dictionary).has(who)


func position_of(who: String) -> Vector3:
	return WorldCoords.from_persistent(meta.get("posicoes", {}).get(who, {}))
