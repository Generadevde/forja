class_name ReplayStore
extends RefCounted
## Gravações guardadas (§165–167): um arquivo comprimido por gravação em `user://forja/replays`
## mais um índice (título, data, duração, qualidade, motivo, tamanho, protegido). Escrita segura
## (arquivo temporário e troca). Limite de espaço: as mais antigas NÃO protegidas saem primeiro;
## uma gravação protegida nunca é apagada sozinha.

const DIR := "user://forja/replays"
const EXT := ".replay"

static var _cache: Dictionary = {}      # caminho -> dados (leitura repetida do Cinema)
static var base_dir := DIR              # os testes usam uma pasta própria


static func _dir(base: String) -> String:
	return base if not base.is_empty() else base_dir


static func path_of(id: String, base: String = "") -> String:
	return _dir(base).path_join(id + EXT)


## Guarda e devolve o id (vazio em falha). `limit_mb` > 0 aplica o limite de espaço depois.
static func save(data: Dictionary, base: String = "", limit_mb: float = 0.0) -> String:
	var d := _dir(base)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(d))
	var id := "%s_%s" % [Time.get_datetime_string_from_system(false, false).replace(":", "").replace("-", "").replace("T", "_"), ForjaUUID.v4().substr(0, 6)]
	var path := path_of(id, d)
	var tmp := path + ".tmp"
	var f := FileAccess.open_compressed(tmp, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return ""
	f.store_string(JSON.stringify(data))
	f.close()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(path)) != OK:
		return ""
	var h: Dictionary = data.get("cabecalho", {})
	var idx := _index(d)
	idx[id] = {"id": id, "titulo": str(h.get("titulo", "Replay")), "criado": str(h.get("criado", "")), "duracao": float(h.get("duracao", 0.0)),
		"qualidade": str(h.get("qualidade", "")), "motivo": str(h.get("motivo", "manual")), "origem": str(h.get("origem", "")),
		"versao_forja": str(h.get("versao_forja", "")), "bytes": _size(path), "protegido": false,
		"participantes": _names(data)}
	_write_index(d, idx)
	if limit_mb > 0.0:
		enforce_limit(limit_mb, d)
	return id


static func _names(data: Dictionary) -> Array:
	var out := []
	for k in data.get("entidades", {}):
		var e: Dictionary = data.entidades[k]
		if not "objeto" in (e.get("tags", []) as Array):
			out.append(str(e.get("nome", "?")))
	return out.slice(0, 8)


static func load_data(id: String, base: String = "") -> Dictionary:
	var path := path_of(id, _dir(base))
	if _cache.has(path):
		return _cache[path]
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	_cache[path] = parsed
	return parsed


static func player(id: String, base: String = "") -> ReplayPlayer:
	var d := load_data(id, base)
	return ReplayPlayer.new(d) if not d.is_empty() else null


static func has(id: String, base: String = "") -> bool:
	return FileAccess.file_exists(path_of(id, _dir(base)))


## Índice em ordem: mais recentes primeiro.
static func list(base: String = "") -> Array:
	var idx := _index(_dir(base))
	var out := []
	for id in idx:
		if has(str(id), base):
			out.append(idx[id])
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) > str(b.id))
	return out


static func set_protected(id: String, on: bool, base: String = "") -> bool:
	var d := _dir(base)
	var idx := _index(d)
	if not idx.has(id):
		return false
	idx[id].protegido = on
	_write_index(d, idx)
	return true


static func rename(id: String, titulo: String, base: String = "") -> bool:
	var d := _dir(base)
	var idx := _index(d)
	if not idx.has(id):
		return false
	idx[id].titulo = titulo
	_write_index(d, idx)
	return true


static func delete(id: String, base: String = "") -> bool:
	var d := _dir(base)
	var path := path_of(id, d)
	_cache.erase(path)
	var ok := not FileAccess.file_exists(path) or DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK
	var idx := _index(d)
	idx.erase(id)
	_write_index(d, idx)
	return ok


static func total_bytes(base: String = "") -> int:
	var n := 0
	for r in list(base):
		n += int(r.get("bytes", 0))
	return n


## Apaga as mais antigas não protegidas até caber em `limit_mb`. Devolve os ids apagados.
static func enforce_limit(limit_mb: float, base: String = "") -> Array:
	var d := _dir(base)
	var gone := []
	var items := list(d)
	items.reverse()                      # mais antigas primeiro
	var total := total_bytes(d)
	var limit := int(limit_mb * 1024.0 * 1024.0)
	for r in items:
		if total <= limit:
			break
		if bool(r.get("protegido", false)):
			continue
		if delete(str(r.id), d):
			total -= int(r.get("bytes", 0))
			gone.append(str(r.id))
	return gone


static func _index(d: String) -> Dictionary:
	var r := AtomicFile.read_json(d.path_join("indice.json"))
	return r.data if r.ok and typeof(r.data) == TYPE_DICTIONARY else {}


static func _write_index(d: String, idx: Dictionary) -> void:
	AtomicFile.write_json(d.path_join("indice.json"), idx)


static func _size(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 0
	var n := f.get_length()
	f.close()
	return n


static func clear_cache() -> void:
	_cache.clear()
