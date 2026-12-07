class_name ForjaUpdater
extends Node
## Atualização pelo repositório público do projeto (github.com/Generadevde/forja).
## Só acessa a internet quando o jogador aperta o botão — nada roda sozinho em segundo plano.
## Passos: lê versao.json do repositório → compara com a versão instalada → baixa o zip do
## branch → confere que é mesmo a FORJA → guarda cópia de segurança dos arquivos que vão ser
## trocados → instala → reimporta → reinicia. "Desfazer" devolve a cópia de segurança.
## Conteúdo do jogador (user://) nunca é tocado. Só funciona rodando a partir da pasta do projeto.

const REPO := "Generadevde/forja"
const BRANCH := "main"
const VERSION_URL := "https://raw.githubusercontent.com/%s/%s/versao.json"
const ZIP_URL := "https://codeload.github.com/%s/zip/refs/heads/%s"
const DIR := "user://forja/atualizacoes"
const SKIP_PREFIXES := [".git/", ".godot/", "tools/_saida/", "build/"]

signal progress(text: String, frac: float)
signal checked(info: Dictionary)      # {ok, local, remota, nova, notas, erro}
signal installed(info: Dictionary)    # {ok, escritos, novos, backup, erro}

var busy := false
var _http: HTTPRequest
var _zip_path := ""
var _expected := ""


func _ready() -> void:
	_http = HTTPRequest.new()
	_http.max_redirects = 8
	_http.timeout = 120.0
	add_child(_http)


# ------------------------------------------------------------------ rede (só ao apertar)

func check() -> void:
	if busy:
		return
	busy = true
	progress.emit("Procurando atualização…", 0.0)
	_http.download_file = ""
	_http.request_completed.connect(_on_version, CONNECT_ONE_SHOT)
	var err := _http.request(VERSION_URL % [REPO, BRANCH])
	if err != OK:
		busy = false
		checked.emit({"ok": false, "erro": "não consegui iniciar a conexão (%s)" % error_string(err)})


func _on_version(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	busy = false
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		checked.emit({"ok": false, "erro": "sem resposta do GitHub (resultado %d, código %d). Está sem internet?" % [result, code]})
		return
	var data: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(data) != TYPE_DICTIONARY or not data.has("versao"):
		checked.emit({"ok": false, "erro": "versao.json do repositório não é válido"})
		return
	var remote := str(data.versao)
	checked.emit({"ok": true, "local": Forja.VERSION, "remota": remote, "nova": compare_versions(remote, Forja.VERSION) > 0,
		"notas": data.get("notas", []), "data": data.get("data", "")})


func download_and_install(expected_version: String) -> void:
	if busy:
		return
	if not can_self_update():
		installed.emit({"ok": false, "erro": "a atualização automática só funciona rodando a partir da pasta do projeto (não num executável exportado)"})
		return
	busy = true
	_expected = expected_version
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	_zip_path = DIR.path_join("forja_%s.zip" % expected_version.validate_filename())
	_http.download_file = ProjectSettings.globalize_path(_zip_path)
	_http.request_completed.connect(_on_zip, CONNECT_ONE_SHOT)
	var err := _http.request(ZIP_URL % [REPO, BRANCH])
	if err != OK:
		busy = false
		installed.emit({"ok": false, "erro": "não consegui iniciar o download (%s)" % error_string(err)})
		return
	progress.emit("Baixando a versão %s…" % expected_version, 0.0)


func _process(_dt: float) -> void:
	if busy and _http != null and _http.get_http_client_status() == HTTPClient.STATUS_BODY:
		var total := _http.get_body_size()
		var got := _http.get_downloaded_bytes()
		progress.emit("Baixando… %.1f MB" % (got / 1048576.0), (float(got) / float(total)) if total > 0 else -1.0)


func _on_zip(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		busy = false
		installed.emit({"ok": false, "erro": "download falhou (resultado %d, código %d)" % [result, code]})
		return
	progress.emit("Instalando…", 1.0)
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	var backup := DIR.path_join("antes_de_%s_%s.zip" % [_expected.validate_filename(), stamp])
	var r := apply_zip(ProjectSettings.globalize_path(_zip_path), ProjectSettings.globalize_path("res://"), ProjectSettings.globalize_path(backup))
	busy = false
	if r.ok:
		Forja.settings["ultima_copia_atualizacao"] = backup
		Forja.save_settings()
	installed.emit(r)


static func can_self_update() -> bool:
	var root := ProjectSettings.globalize_path("res://")
	return not OS.has_feature("template") and FileAccess.file_exists(root.path_join("project.godot"))


## Reimporta (registra scripts novos) e abre a FORJA de novo.
func restart() -> void:
	var exe := OS.get_executable_path()
	var dir := ProjectSettings.globalize_path("res://")
	OS.execute(exe, ["--headless", "--path", dir, "--import"])
	OS.create_process(exe, ["--path", dir])
	get_tree().quit()


# ------------------------------------------------------------------ partes puras (testadas)

## -1, 0 ou 1. Aceita "0.2.10" > "0.2.9"; partes ausentes valem 0.
static func compare_versions(a: String, b: String) -> int:
	var pa := a.strip_edges().split(".")
	var pb := b.strip_edges().split(".")
	for i in maxi(pa.size(), pb.size()):
		var x := int(pa[i]) if i < pa.size() else 0
		var y := int(pb[i]) if i < pb.size() else 0
		if x != y:
			return 1 if x > y else -1
	return 0


## Caminho relativo seguro dentro do projeto, sem a pasta do topo do zip ("forja-main/").
## "" = ignorar (pasta, .git, .godot, saídas, ou caminho perigoso como "../" ou absoluto).
static func safe_rel_path(entry: String) -> String:
	var e := entry.replace("\\", "/")
	if e.begins_with("/") or e.contains(":"):
		return ""
	var slash := e.find("/")
	if slash < 0:
		return ""
	var rel := e.substr(slash + 1)
	if rel.is_empty() or rel.ends_with("/"):
		return ""
	for part in rel.split("/"):
		if part == ".." or part == "." or part.is_empty():
			return ""
	for p in SKIP_PREFIXES:
		if rel.begins_with(p):
			return ""
	return rel


## Instala o zip em target_dir. Antes, guarda em backup_zip os arquivos que serão trocados e
## a lista dos que não existiam (para desfazer). Recusa zip que não seja a FORJA.
static func apply_zip(zip_path: String, target_dir: String, backup_zip: String) -> Dictionary:
	var reader := ZIPReader.new()
	if reader.open(zip_path) != OK:
		return {"ok": false, "erro": "arquivo baixado não é um zip válido"}
	var entries := reader.get_files()
	var plan: Array[Array] = []
	var has_project := false
	var version := ""
	for entry in entries:
		var rel := safe_rel_path(entry)
		if rel.is_empty():
			continue
		plan.append([entry, rel])
		if rel == "project.godot":
			has_project = reader.read_file(entry).get_string_from_utf8().contains("config/name=\"FORJA\"")
		elif rel == "versao.json":
			var v: Variant = JSON.parse_string(reader.read_file(entry).get_string_from_utf8())
			version = str(v.get("versao", "")) if typeof(v) == TYPE_DICTIONARY else ""
	if not has_project or version.is_empty():
		reader.close()
		return {"ok": false, "erro": "o pacote baixado não é a FORJA (faltam project.godot ou versao.json)"}
	DirAccess.make_dir_recursive_absolute(backup_zip.get_base_dir())
	var packer := ZIPPacker.new()
	if packer.open(backup_zip) != OK:
		reader.close()
		return {"ok": false, "erro": "não consegui criar a cópia de segurança"}
	var news: Array[String] = []
	for pr in plan:
		var dst := target_dir.path_join(pr[1])
		if FileAccess.file_exists(dst):
			packer.start_file(pr[1])
			packer.write_file(FileAccess.get_file_as_bytes(dst))
			packer.close_file()
		else:
			news.append(pr[1])
	packer.start_file("manifesto_atualizacao.json")
	packer.write_file(JSON.stringify({"novos": news, "versao_instalada": version}).to_utf8_buffer())
	packer.close_file()
	packer.close()
	var written := 0
	for pr in plan:
		var dst2 := target_dir.path_join(pr[1])
		DirAccess.make_dir_recursive_absolute(dst2.get_base_dir())
		var tmp := dst2 + ".novo"
		var f := FileAccess.open(tmp, FileAccess.WRITE)
		if f == null:
			continue
		f.store_buffer(reader.read_file(pr[0]))
		f.close()
		if FileAccess.file_exists(dst2):
			DirAccess.remove_absolute(dst2)
		DirAccess.rename_absolute(tmp, dst2)
		written += 1
	reader.close()
	return {"ok": true, "escritos": written, "novos": news.size(), "backup": backup_zip, "versao": version}


## Devolve os arquivos da cópia de segurança e apaga os que a atualização criou.
static func restore_backup(backup_zip: String, target_dir: String) -> Dictionary:
	var reader := ZIPReader.new()
	if reader.open(backup_zip) != OK:
		return {"ok": false, "erro": "cópia de segurança não encontrada"}
	var restored := 0
	var removed := 0
	for entry in reader.get_files():
		if entry == "manifesto_atualizacao.json":
			var m: Variant = JSON.parse_string(reader.read_file(entry).get_string_from_utf8())
			for rel in (m.get("novos", []) if typeof(m) == TYPE_DICTIONARY else []):
				var safe := safe_rel_path("x/" + str(rel))
				if not safe.is_empty() and FileAccess.file_exists(target_dir.path_join(safe)):
					DirAccess.remove_absolute(target_dir.path_join(safe))
					removed += 1
			continue
		var rel2 := safe_rel_path("x/" + entry)
		if rel2.is_empty():
			continue
		var dst := target_dir.path_join(rel2)
		DirAccess.make_dir_recursive_absolute(dst.get_base_dir())
		var f := FileAccess.open(dst, FileAccess.WRITE)
		if f != null:
			f.store_buffer(reader.read_file(entry))
			f.close()
			restored += 1
	reader.close()
	return {"ok": true, "restaurados": restored, "removidos": removed}
