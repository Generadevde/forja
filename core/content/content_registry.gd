class_name ContentRegistry
extends RefCounted
## Biblioteca de definições (base somente leitura + conteúdo do usuário).
## Nunca executa nada do que carrega: só JSON validado.

signal changed

var base_dir := "res://content/base"
var user_dir := "user://forja/biblioteca"
var trash_dir := "user://forja/lixeira"

var _defs: Dictionary = {}      # id -> definição crua
var _origin: Dictionary = {}    # id -> "base" | "usuario"
var _paths: Dictionary = {}     # id -> caminho do arquivo do usuário
var load_errors: PackedStringArray = PackedStringArray()
var load_notes: PackedStringArray = PackedStringArray()


func _init(p_base_dir: String = "", p_user_dir: String = "") -> void:
	if not p_base_dir.is_empty():
		base_dir = p_base_dir
	if not p_user_dir.is_empty():
		user_dir = p_user_dir
		trash_dir = p_user_dir.get_base_dir().path_join("lixeira")


func load_all() -> void:
	_defs.clear()
	_origin.clear()
	_paths.clear()
	load_errors.clear()
	load_notes.clear()
	for path in _scan(base_dir):
		var r := AtomicFile.read_plain_json(path)
		_ingest(r, path, "base")
	if DirAccess.dir_exists_absolute(user_dir):
		for path in _scan(user_dir):
			var r := AtomicFile.read_json(path)
			if not r.ok:
				# Aceita JSON simples também (arquivo colocado à mão).
				var plain := AtomicFile.read_plain_json(path)
				if plain.ok and typeof(plain.data) == TYPE_DICTIONARY and not plain.data.has("forja_envelope"):
					r = plain
			elif r.recuperado:
				load_notes.append("%s recuperado do backup (%s)" % [path.get_file(), r.erro])
			_ingest(r, path, "usuario")
	changed.emit()


func _ingest(r: Dictionary, path: String, origin: String) -> void:
	if not r.ok:
		load_errors.append("%s: %s" % [path.get_file(), r.erro])
		return
	var errs := DefTypes.validate(r.data)
	if not errs.is_empty():
		load_errors.append("%s: %s" % [path.get_file(), ", ".join(errs)])
		return
	var d: Dictionary = r.data
	if origin == "usuario" and _origin.get(d.id, "") == "base":
		load_errors.append("%s: id '%s' colide com conteúdo base; ignorado" % [path.get_file(), d.id])
		return
	_defs[d.id] = d
	_origin[d.id] = origin
	if origin == "usuario":
		_paths[d.id] = path


func _scan(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	var da := DirAccess.open(dir)
	if da == null:
		return out
	da.list_dir_begin()
	var name := da.get_next()
	while name != "":
		var full := dir.path_join(name)
		if da.current_is_dir():
			if not name.begins_with("."):
				out.append_array(_scan(full))
		elif name.ends_with(".json"):
			out.append(full)
		name = da.get_next()
	da.list_dir_end()
	out.sort()
	return out


# ---------------------------------------------------------------- consulta

func has(id: String) -> bool:
	return _defs.has(id)


func origin(id: String) -> String:
	return _origin.get(id, "")


func is_base(id: String) -> bool:
	return _origin.get(id, "") == "base"


func get_raw(id: String) -> Dictionary:
	return _defs.get(id, {})


## Origem autoral da definição (anexo 04.1): autoral | gerado | populacao | teste | exemplo.
func origem_de(id: String) -> String:
	if not _defs.has(id):
		return ""
	return DefTypes.origin_of(_defs[id], is_base(id))


## Exemplo ou teste: some das listas quando "mostrar exemplos" está desligado.
func is_demo(id: String) -> bool:
	return origem_de(id) in DefTypes.ORIGENS_DEMONSTRACAO


## Lista para telas: sem exemplos/testes a menos que mostrar_exemplos. "manter" continua na lista
## mesmo sendo exemplo (o que já está aberto ou escolhido não desaparece de baixo do usuário).
func listed(tipo: String, mostrar_exemplos: bool, manter: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d in list(tipo):
		if mostrar_exemplos or not is_demo(str(d.id)) or str(d.id) == manter:
			out.append(d)
	return out


## Para os editores: o que é seu primeiro (autoral, gerado, população), depois exemplos e testes
## como modelos. Nos editores um exemplo abre como modelo/cópia — nunca entra no universo sozinho.
func list_by_origin(tipo: String) -> Array[Dictionary]:
	var mine: Array[Dictionary] = []
	var demo: Array[Dictionary] = []
	for d in list(tipo):
		if is_demo(str(d.id)):
			demo.append(d)
		else:
			mine.append(d)
	mine.append_array(demo)
	return mine


## Nome com a origem quando não é sua: "Gravitar · EXEMPLO".
func label_with_origin(d: Dictionary) -> String:
	var o := origem_de(str(d.get("id", "")))
	return str(d.get("nome", "?")) if o == "autoral" or o.is_empty() else "%s · %s" % [d.get("nome", "?"), DefTypes.origin_label(o)]


## Definição com herança aplicada (pai primeiro, filho sobrescreve).
func get_def(id: String) -> Dictionary:
	var chain: Array[String] = []
	var cur := id
	while not cur.is_empty():
		if cur in chain:
			push_warning("ContentRegistry: ciclo de herança em %s" % " -> ".join(chain))
			return _defs.get(id, {}).duplicate(true)
		if not _defs.has(cur):
			break
		chain.append(cur)
		cur = str(_defs[cur].get("herda", ""))
	if chain.is_empty():
		return {}
	var out: Dictionary = {}
	for i in range(chain.size() - 1, -1, -1):
		out = deep_merge(out, _defs[chain[i]])
	out.id = id
	return out


func list(tipo: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in _defs:
		if _defs[id].get("tipo", "") == tipo:
			out.append(_defs[id])
	out.sort_custom(func(a, b): return str(a.nome).naturalnocasecmp_to(str(b.nome)) < 0)
	return out


func search(text: String, tipo: String = "") -> Array[Dictionary]:
	var t := text.to_lower().strip_edges()
	var out: Array[Dictionary] = []
	for d in (list(tipo) if not tipo.is_empty() else _all_sorted()):
		if t.is_empty() or str(d.nome).to_lower().contains(t) or str(d.get("descricao", "")).to_lower().contains(t) \
				or t in ",".join(PackedStringArray(d.get("tags", []))).to_lower():
			out.append(d)
	return out


func _all_sorted() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in _defs:
		out.append(_defs[id])
	out.sort_custom(func(a, b): return str(a.nome).naturalnocasecmp_to(str(b.nome)) < 0)
	return out


## Quem referencia este id (exclusão segura).
func referrers(id: String) -> PackedStringArray:
	var out := PackedStringArray()
	for other in _defs:
		if id in DefTypes.references(_defs[other]):
			out.append(other)
	return out


## Fecho de dependências (inclui o próprio id). Detecta ciclos.
func dependencies(id: String) -> Dictionary:
	var st := {"seen": {}, "missing": [], "ciclo": false, "stack": []}
	_deps_visit(id, st)
	return {"ids": PackedStringArray(st.seen.keys()), "ausentes": PackedStringArray(st.missing), "ciclo": st.ciclo}


func _deps_visit(id: String, st: Dictionary) -> void:
	if id in st.stack:
		st.ciclo = true
		return
	if st.seen.has(id):
		return
	if not _defs.has(id):
		if not id in st.missing:
			st.missing.append(id)
		return
	st.seen[id] = true
	st.stack.append(id)
	for r in DefTypes.references(_defs[id]):
		_deps_visit(r, st)
	st.stack.pop_back()


# ---------------------------------------------------------------- escrita

## Salva no diretório do usuário. Conteúdo base não é sobrescrito.
func save_def(def: Dictionary) -> Dictionary:
	var d := def.duplicate(true)
	if is_base(str(d.get("id", ""))):
		return {"ok": false, "erro": "conteúdo base é somente leitura — duplique para editar"}
	if not d.has("schema_version"):
		d.schema_version = DefTypes.SCHEMA_VERSION
	var errs := DefTypes.validate(d)
	if not errs.is_empty():
		return {"ok": false, "erro": ", ".join(errs)}
	var old: Dictionary = _defs.get(d.id, {})
	d.revision = int(old.get("revision", d.get("revision", 0))) + 1 if not old.is_empty() else int(d.get("revision", 1))
	d.atualizado_em = DefTypes.now_iso()
	# "exemplo" é só o que vem com a FORJA: o que você grava é seu (ou gerado/população/teste).
	if not d.has("origem") or str(d.origem) == "exemplo":
		d.erase("origem")
		d.origem = DefTypes.origin_of(d, false)
	if not d.has("criado_em"):
		d.criado_em = d.atualizado_em
	var path: String = _paths.get(d.id, user_dir.path_join(DefTypes.TIPO_PASTA.get(d.tipo, "outros")).path_join(ForjaUUID.file_name(d.id)))
	var err := AtomicFile.write_json(path, d)
	if err != OK:
		return {"ok": false, "erro": "falha ao gravar (%s)" % error_string(err)}
	_defs[d.id] = d
	_origin[d.id] = "usuario"
	_paths[d.id] = path
	changed.emit()
	return {"ok": true, "def": d}


## Cópia profunda com novo id. Referências internas são mantidas (vinculada por id).
func duplicate_def(id: String, new_name: String = "") -> Dictionary:
	if not _defs.has(id):
		return {}
	var d: Dictionary = _defs[id].duplicate(true)
	var now := DefTypes.now_iso()
	d.id = ForjaUUID.v4()
	d.nome = new_name if not new_name.is_empty() else "%s (cópia)" % d.nome
	d.revision = 1
	d.criado_em = now
	d.atualizado_em = now
	d.copiado_de = id
	# A cópia é sua, mesmo quando o original era exemplo; uma cópia de fixture continua fixture.
	d.origem = "teste" if origem_de(id) == "teste" else "autoral"
	return d


## Exclui movendo para a lixeira. Bloqueia se houver referências (a menos que force).
func delete_def(id: String, force: bool = false) -> Dictionary:
	if not _defs.has(id):
		return {"ok": false, "erro": "não existe"}
	if is_base(id):
		return {"ok": false, "erro": "conteúdo base não pode ser excluído"}
	var refs := referrers(id)
	if not refs.is_empty() and not force:
		return {"ok": false, "erro": "usado por outros itens", "referencias": refs}
	var path: String = _paths.get(id, "")
	if not path.is_empty() and FileAccess.file_exists(path):
		DirAccess.make_dir_recursive_absolute(trash_dir)
		var dest := trash_dir.path_join("%d_%s" % [Time.get_unix_time_from_system(), path.get_file()])
		DirAccess.rename_absolute(path, dest)
		for i in range(1, AtomicFile.BACKUPS + 1):
			var bak := "%s.bak%d" % [path, i]
			if FileAccess.file_exists(bak):
				DirAccess.remove_absolute(bak)
	_defs.erase(id)
	_origin.erase(id)
	_paths.erase(id)
	changed.emit()
	return {"ok": true, "referencias": refs}


## Remove em lote as fixtures de teste DO USUÁRIO (anexo 04.1). Nunca toca em conteúdo base,
## autoral, gerado ou de população. Fica de fora (e é explicado) a fixture que:
##   - alguma definição que não é teste usa (o autoral continuaria funcionando sem ela? não);
##   - um save usa (ids em `protegidos`, vindos dos universos gravados).
## Tudo vai para a lixeira (recuperável), nunca é apagado de vez.
func remove_test_content(protegidos: Dictionary = {}) -> Dictionary:
	var candidates := {}
	for id in _defs:
		if not is_base(id) and origem_de(id) == "teste":
			candidates[id] = true
	var why := {}   # id -> motivo para ficar
	for id in candidates:
		if protegidos.has(id):
			why[id] = "usado por um universo salvo"
			continue
		var users := PackedStringArray()
		for r in referrers(id):
			if not candidates.has(r):
				users.append(str(_defs[r].get("nome", r)))
		if not users.is_empty():
			why[id] = "usado por " + ", ".join(users)
	# Fecho: o que uma fixture mantida usa também fica (senão ela quebraria).
	var grew := true
	while grew:
		grew = false
		for id in candidates:
			if why.has(id):
				continue
			for r in referrers(id):
				if why.has(r):
					why[id] = "usado por %s, que ficou" % str(_defs[r].get("nome", r))
					grew = true
					break
	var removed := PackedStringArray()
	var kept := []
	for id in candidates:
		if why.has(id):
			kept.append({"id": id, "nome": str(_defs[id].get("nome", id)), "motivo": str(why[id])})
		else:
			removed.append(str(_defs[id].get("nome", id)))
			delete_def(id, true)
	return {"removidos": removed, "mantidos": kept}


## Ids da biblioteca que algum save usa (universos gravados, snapshots). Varre os JSON das pastas
## dadas e recolhe todo texto que seja id de uma definição — não depende do formato de cada save.
func ids_in_saves(dirs: Array) -> Dictionary:
	var out := {}
	for dir in dirs:
		if not DirAccess.dir_exists_absolute(str(dir)):
			continue
		for path in _scan(str(dir)):
			var r := AtomicFile.read_json(path)
			if not r.ok:
				r = AtomicFile.read_plain_json(path)
			if r.ok:
				_collect_ids(r.data, out)
	return out


func _collect_ids(v: Variant, out: Dictionary) -> void:
	match typeof(v):
		TYPE_DICTIONARY:
			for k in v:
				_collect_ids(v[k], out)
		TYPE_ARRAY:
			for x in v:
				_collect_ids(x, out)
		TYPE_STRING:
			if _defs.has(v):
				out[v] = true


# ---------------------------------------------------------------- pacotes

## Exporta um item e todas as dependências do usuário (base fica referenciada).
func export_package(id: String, path: String) -> Dictionary:
	var deps := dependencies(id)
	if deps.ciclo:
		return {"ok": false, "erro": "ciclo de dependências"}
	var items := []
	var manifest := []
	var ids: Array = Array(deps.ids)
	ids.sort()
	for dep_id in ids:
		var d: Dictionary = _defs[dep_id]
		manifest.append({"id": dep_id, "tipo": d.tipo, "nome": d.nome, "base": is_base(dep_id), "sha256": canon_hash(d)})
		if not is_base(dep_id):
			items.append(d)
	var pkg := {
		"forja_pacote": 1, "raiz": id, "schema_version": DefTypes.SCHEMA_VERSION,
		"exportado_em": DefTypes.now_iso(), "manifesto": manifest, "itens": items,
		"ausentes": Array(deps.ausentes),
	}
	var err := AtomicFile.write_json(path, pkg)
	return {"ok": err == OK, "erro": "" if err == OK else error_string(err), "itens": items.size()}


## Importa pacote. conflito: "manter" | "substituir" | "copia".
func import_package(path: String, conflito: String = "copia") -> Dictionary:
	var r := AtomicFile.read_json(path)
	if not r.ok:
		return {"ok": false, "erro": r.erro}
	var pkg: Variant = r.data
	if typeof(pkg) != TYPE_DICTIONARY or int(pkg.get("forja_pacote", 0)) != 1:
		return {"ok": false, "erro": "não é um pacote da FORJA"}
	var by_id := {}
	for m in pkg.get("manifesto", []):
		by_id[str(m.get("id", ""))] = m
	var remap := {}
	var to_save: Array[Dictionary] = []
	var problems := PackedStringArray()
	for item in pkg.get("itens", []):
		var errs := DefTypes.validate(item)
		if not errs.is_empty():
			problems.append("%s: %s" % [item.get("id", "?"), ", ".join(errs)])
			continue
		var m: Dictionary = by_id.get(item.id, {})
		if m.is_empty() or canon_hash(item) != str(m.get("sha256", "")):
			problems.append("%s: hash não confere com o manifesto" % item.id)
			continue
		if _defs.has(item.id):
			if is_base(item.id) or conflito == "manter":
				continue
			if conflito == "copia":
				remap[item.id] = ForjaUUID.v4()
		to_save.append(item)
	for m in pkg.get("manifesto", []):
		if bool(m.get("base", false)) and not _defs.has(str(m.id)):
			problems.append("depende de conteúdo base ausente: %s" % m.id)
	var saved := 0
	for item in to_save:
		var d: Dictionary = _remap_ids(item, remap)
		if remap.has(item.id):
			d.nome = "%s (importado)" % d.nome
		var res := save_def(d)
		if res.ok:
			saved += 1
		else:
			problems.append("%s: %s" % [item.id, res.erro])
	return {"ok": problems.is_empty(), "salvos": saved, "problemas": problems, "remapeados": remap}


func _remap_ids(v: Variant, remap: Dictionary) -> Variant:
	match typeof(v):
		TYPE_DICTIONARY:
			var out := {}
			for k in v:
				out[k] = _remap_ids(v[k], remap)
			return out
		TYPE_ARRAY:
			var out := []
			for x in v:
				out.append(_remap_ids(x, remap))
			return out
		TYPE_STRING:
			return remap.get(v, v)
	return v


# ---------------------------------------------------------------- util

## Hash estável: normaliza números (int/float) passando por um ciclo JSON.
static func canon_hash(v: Variant) -> String:
	var once: Variant = JSON.parse_string(JSON.stringify(v, "", true))
	return JSON.stringify(once, "", true).sha256_text()


static func deep_merge(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := a.duplicate(true)
	for k in b:
		if typeof(b[k]) == TYPE_DICTIONARY and typeof(out.get(k)) == TYPE_DICTIONARY:
			out[k] = deep_merge(out[k], b[k])
		else:
			out[k] = b[k].duplicate(true) if typeof(b[k]) in [TYPE_DICTIONARY, TYPE_ARRAY] else b[k]
	return out
