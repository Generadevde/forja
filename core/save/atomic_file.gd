class_name AtomicFile
extends RefCounted
## Escrita atômica com verificação, backup rotativo e checksum.
##
## Formato em disco (texto):
##   linha 1: cabeçalho JSON {"forja_envelope":1,"sha256":...,"bytes":...,"salvo_em":...}
##   resto  : conteúdo JSON exatamente como foi verificado
## O checksum cobre o texto do conteúdo byte a byte, então arquivo truncado
## ou editado pela metade é detectado e o backup mais novo válido é usado.

const ENVELOPE_VERSION := 1
const BACKUPS := 3
const MAX_BYTES := 64 * 1024 * 1024


static func write_json(path: String, payload: Variant) -> Error:
	var body := JSON.stringify(payload, "\t", false)
	return write_text(path, body)


static func write_text(path: String, body: String) -> Error:
	var dir := path.get_base_dir()
	var err := DirAccess.make_dir_recursive_absolute(dir)
	if err != OK and not DirAccess.dir_exists_absolute(dir):
		return err
	var header := {
		"forja_envelope": ENVELOPE_VERSION,
		"sha256": body.sha256_text(),
		"bytes": body.to_utf8_buffer().size(),
		"salvo_em": Time.get_datetime_string_from_system(true),
	}
	var text := JSON.stringify(header) + "\n" + body
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(text)
	f.flush()
	f.close()
	# Verifica o temporário antes de tocar no arquivo válido.
	var check := _read_envelope(tmp)
	if not check.ok:
		DirAccess.remove_absolute(tmp)
		return ERR_FILE_CORRUPT
	# Backup rotativo do último arquivo válido (cópia: o principal nunca some).
	if FileAccess.file_exists(path) and _read_envelope(path).ok:
		for i in range(BACKUPS - 1, 0, -1):
			var older := "%s.bak%d" % [path, i]
			if FileAccess.file_exists(older):
				DirAccess.copy_absolute(older, "%s.bak%d" % [path, i + 1])
		DirAccess.copy_absolute(path, path + ".bak1")
	# rename() substitui atomicamente no Linux.
	err = DirAccess.rename_absolute(tmp, path)
	if err != OK:
		DirAccess.remove_absolute(tmp)
	return err


## JSON simples (sem cabeçalho), para arquivos que o jogador pode abrir e editar à mão (perfis,
## plantas): escreve num temporário e troca de uma vez, como `write_text`.
static func write_plain_json(path: String, payload: Variant) -> Error:
	var dir := path.get_base_dir()
	var err := DirAccess.make_dir_recursive_absolute(dir)
	if err != OK and not DirAccess.dir_exists_absolute(dir):
		return err
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(payload, "\t", false))
	f.flush()
	f.close()
	err = DirAccess.rename_absolute(tmp, path)
	if err != OK:
		DirAccess.remove_absolute(tmp)
	return err


## Lê com recuperação. Retorna {ok, data, path_usado, recuperado, erro}.
static func read_json(path: String) -> Dictionary:
	var candidates: Array[String] = [path]
	for i in range(1, BACKUPS + 1):
		candidates.append("%s.bak%d" % [path, i])
	var first_error := ""
	for c in candidates:
		if not FileAccess.file_exists(c):
			continue
		var r := _read_envelope(c)
		if r.ok:
			return {"ok": true, "data": r.data, "path_usado": c, "recuperado": c != path, "erro": first_error}
		if first_error.is_empty():
			first_error = "%s: %s" % [c.get_file(), r.erro]
	if first_error.is_empty():
		first_error = "arquivo não existe"
	return {"ok": false, "data": null, "path_usado": "", "recuperado": false, "erro": first_error}


## Lê JSON simples (sem envelope) — usado para conteúdo base escrito à mão.
static func read_plain_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"ok": false, "data": null, "erro": "não abriu (%d)" % FileAccess.get_open_error()}
	if f.get_length() > MAX_BYTES:
		return {"ok": false, "data": null, "erro": "arquivo grande demais"}
	var text := f.get_as_text()
	f.close()
	var parser := JSON.new()
	if parser.parse(text) != OK:
		return {"ok": false, "data": null, "erro": "JSON inválido na linha %d: %s" % [parser.get_error_line(), parser.get_error_message()]}
	return {"ok": true, "data": parser.data, "erro": ""}


static func _read_envelope(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"ok": false, "erro": "não abriu"}
	if f.get_length() > MAX_BYTES:
		f.close()
		return {"ok": false, "erro": "arquivo grande demais"}
	var text := f.get_as_text()
	f.close()
	var nl := text.find("\n")
	if nl < 0:
		return {"ok": false, "erro": "sem cabeçalho (truncado?)"}
	var header: Variant = JSON.parse_string(text.substr(0, nl))
	if typeof(header) != TYPE_DICTIONARY or not header.has("forja_envelope"):
		return {"ok": false, "erro": "cabeçalho inválido"}
	var body := text.substr(nl + 1)
	if body.sha256_text() != str(header.get("sha256", "")):
		return {"ok": false, "erro": "checksum não confere (arquivo corrompido ou truncado)"}
	var parser := JSON.new()
	if parser.parse(body) != OK:
		return {"ok": false, "erro": "JSON inválido: %s" % parser.get_error_message()}
	return {"ok": true, "data": parser.data}
