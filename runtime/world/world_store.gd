class_name WorldStore
extends RefCounted
## Persistência do Mundo Principal de um universo (Era dos Universos Vivos, §35): particionada e
## esparsa, ao lado do estado do universo. Nunca um arquivo gigante:
##   mundo/mundo.json          seed, tamanho, versão, chunks alterados, posições salvas
##   mundo/chunks/<cx>_<cz>.json  só os chunks que alguém alterou (terreno; depois construções)
## Escrita atômica com backups (AtomicFile), como todo save da FORJA.

const VERSION := 1

var dir := ""
var meta: Dictionary = {}
var terrain: TerrainGenerator


static func dir_for(universe_id: String, root: String = "user://forja/universos") -> String:
	return UniverseState.dir_for(universe_id, root).path_join("mundo")


static func exists(universe_id: String, root: String = "user://forja/universos") -> bool:
	return FileAccess.file_exists(dir_for(universe_id, root).path_join("mundo.json"))


## Abre o mundo do universo; se não existir, cria com a seed e o tamanho dados (nada é gerado
## antes de ser preciso: só os metadados vão para o disco).
static func open(universe_id: String, root: String = "user://forja/universos", seed_value: int = 0, preset: String = "epico") -> WorldStore:
	var s := WorldStore.new()
	s.dir = dir_for(universe_id, root)
	var r := AtomicFile.read_json(s.dir.path_join("mundo.json"))
	if r.ok and typeof(r.data) == TYPE_DICTIONARY:
		s.meta = r.data
	else:
		var sd := seed_value if seed_value != 0 else absi(hash(universe_id)) % 1000000 + 1
		s.meta = {"forja_mundo": VERSION, "seed": sd, "tamanho": preset, "chunks_por_eixo": int(WorldCoords.PRESETS.get(preset, 512)),
			"criado_em": DefTypes.now_iso(), "chunks_alterados": [], "posicoes": {}}
	s.terrain = TerrainGenerator.new(int(s.meta.seed), int(s.meta.chunks_por_eixo))
	for k in s.meta.get("chunks_alterados", []):
		var cr := AtomicFile.read_json(s.dir.path_join("chunks").path_join("%s.json" % k))
		if cr.ok and typeof(cr.data) == TYPE_DICTIONARY:
			s.terrain.edits[str(k)] = cr.data.get("terreno", [])
	return s


func save_meta() -> Error:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	return AtomicFile.write_json(dir.path_join("mundo.json"), meta)


## Alteração do terreno que fica: grava só os chunks tocados.
func edit_terrain(e: Dictionary) -> Error:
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
