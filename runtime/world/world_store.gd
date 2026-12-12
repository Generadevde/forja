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
		s.planet = PlanetTerrain.new(PlanetSpec.new(prof.apply_to_spec(s.meta.get("planeta", {}))), int(s.meta.seed))
		s.planet.set_profile(prof)
	for k in s.meta.get("chunks_alterados", []):
		var cr := AtomicFile.read_json(s.dir.path_join("chunks").path_join("%s.json" % k))
		if cr.ok and typeof(cr.data) == TYPE_DICTIONARY:
			if s.planet != null:
				s.planet.edits[int(str(k))] = cr.data.get("terreno", [])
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
		var err := AtomicFile.write_json(dir.path_join("chunks").path_join("%d.json" % int(k)), {"forja_chunk": VERSION, "chave": int(k), "terreno": planet.edits[int(k)]})
		if err != OK:
			return err
		if not str(k) in list:
			list.append(str(k))
	meta.chunks_alterados = list
	meta.ultimas_chaves = touched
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
