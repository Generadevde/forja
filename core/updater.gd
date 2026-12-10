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
## Nunca apagados pelo atualizador, nem que um dia tenham vindo no pacote (resposta 9.4: saves, lore,
## configurações e mods ficam como estão). O que é do jogador mora em user:// — isto é proteção a mais.
const PROTECTED_PREFIXES := [".git/", ".godot/", "tools/_saida/", "build/", "docs/privado/", "mods/", "saves/", "lore/",
	"user/", "biblioteca/", "configuracoes/"]
const PROTECTED_FILES := ["project.godot", "export_presets.cfg", "override.cfg", "versao.json", "manifesto.json"]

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
	_http.timeout = 900.0      # o pacote cresceu (modelos dos personagens): 15 minutos para conexão lenta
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


## SHA-256 (hex) de bytes.
static func sha256_hex(data: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(data)
	return ctx.finish().hex_encode()


static func protected(rel: String) -> bool:
	if rel in PROTECTED_FILES:
		return true
	for p in PROTECTED_PREFIXES:
		if rel.begins_with(p):
			return true
	return false


## O que apagar: arquivos que já saíram do repositório (manifesto "removidos"), só se a cópia local
## for exatamente uma versão que a FORJA instalou (mesmo SHA-256) — se você mudou o arquivo, ele fica.
static func deletion_plan(manifest: Dictionary, target_dir: String, new_files: Dictionary) -> Dictionary:
	var del: Array[String] = []
	var kept: Array[String] = []
	var gone: Dictionary = manifest.get("removidos", {})
	for rel in gone:
		var safe := safe_rel_path("x/" + str(rel))
		if safe.is_empty() or protected(safe) or new_files.has(safe):
			continue
		var dst := target_dir.path_join(safe)
		if not FileAccess.file_exists(dst):
			continue
		if FileAccess.get_sha256(dst) in (gone[rel] as Array):
			del.append(safe)
		else:
			kept.append(safe)
	return {"apagar": del, "mantidos": kept}


## Instala o zip em target_dir, em quatro passos (resposta 9.4):
## 1. confere o pacote (é a FORJA? cada arquivo bate com o SHA-256 do manifesto?);
## 2. prepara tudo numa pasta de preparo (nada do projeto é tocado até aqui);
## 3. guarda a cópia de segurança do que vai ser trocado ou apagado;
## 4. troca os arquivos e apaga os que saíram do repositório (só os que a FORJA instalou e ninguém
##    mudou). Se algo falhar no meio, desfaz sozinho pela cópia de segurança.
static func apply_zip(zip_path: String, target_dir: String, backup_zip: String) -> Dictionary:
	var reader := ZIPReader.new()
	if reader.open(zip_path) != OK:
		return {"ok": false, "erro": "arquivo baixado não é um zip válido"}
	var entries := reader.get_files()
	var plan: Array[Array] = []
	var has_project := false
	var version := ""
	var manifest := {}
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
		elif rel == "manifesto.json":
			var m: Variant = JSON.parse_string(reader.read_file(entry).get_string_from_utf8())
			manifest = m if typeof(m) == TYPE_DICTIONARY else {}
	if not has_project or version.is_empty():
		reader.close()
		return {"ok": false, "erro": "o pacote baixado não é a FORJA (faltam project.godot ou versao.json)"}
	if not manifest.is_empty() and str(manifest.get("versao", "")) != version:
		reader.close()
		return {"ok": false, "erro": "o manifesto do pacote é de outra versão (%s, pacote %s)" % [manifest.get("versao", "?"), version]}
	# 2. Preparo: extrai e confere tudo antes de mexer no projeto.
	var hashes: Dictionary = manifest.get("arquivos", {})
	var staging := backup_zip.get_basename() + "_preparo"
	_wipe_dir(staging)
	DirAccess.make_dir_recursive_absolute(staging)
	var new_files := {}
	for pr in plan:
		var data := reader.read_file(pr[0])
		if hashes.has(pr[1]) and sha256_hex(data) != str(hashes[pr[1]]):
			reader.close()
			_wipe_dir(staging)
			return {"ok": false, "erro": "arquivo do pacote não confere com o manifesto: %s (download corrompido?)" % pr[1]}
		var st := staging.path_join(pr[1])
		DirAccess.make_dir_recursive_absolute(st.get_base_dir())
		var f := FileAccess.open(st, FileAccess.WRITE)
		if f == null:
			reader.close()
			_wipe_dir(staging)
			return {"ok": false, "erro": "não consegui preparar %s (%s)" % [pr[1], error_string(FileAccess.get_open_error())]}
		f.store_buffer(data)
		f.close()
		new_files[pr[1]] = true
	reader.close()
	var dp := deletion_plan(manifest, target_dir, new_files)
	# 3. Cópia de segurança do que vai ser trocado ou apagado (e a lista do que é novo).
	DirAccess.make_dir_recursive_absolute(backup_zip.get_base_dir())
	var packer := ZIPPacker.new()
	if packer.open(backup_zip) != OK:
		_wipe_dir(staging)
		return {"ok": false, "erro": "não consegui criar a cópia de segurança"}
	var news: Array[String] = []
	for rel in new_files:
		var dst := target_dir.path_join(rel)
		if FileAccess.file_exists(dst):
			packer.start_file(rel)
			packer.write_file(FileAccess.get_file_as_bytes(dst))
			packer.close_file()
		else:
			news.append(rel)
	for rel in dp.apagar:
		packer.start_file(rel)
		packer.write_file(FileAccess.get_file_as_bytes(target_dir.path_join(rel)))
		packer.close_file()
	packer.start_file("manifesto_atualizacao.json")
	packer.write_file(JSON.stringify({"novos": news, "apagados": dp.apagar, "versao_instalada": version}).to_utf8_buffer())
	packer.close_file()
	packer.close()
	# 4. Troca e apaga; qualquer falha desfaz tudo.
	var written := 0
	for rel in new_files:
		var dst2 := target_dir.path_join(rel)
		DirAccess.make_dir_recursive_absolute(dst2.get_base_dir())
		var tmp := dst2 + ".novo"
		var ok := DirAccess.copy_absolute(staging.path_join(rel), tmp) == OK
		if ok and FileAccess.file_exists(dst2):
			ok = DirAccess.remove_absolute(dst2) == OK
		if ok:
			ok = DirAccess.rename_absolute(tmp, dst2) == OK
		if not ok:
			var back := restore_backup(backup_zip, target_dir)
			_wipe_dir(staging)
			return {"ok": false, "erro": "falhou ao instalar %s; tudo voltou como estava (%s)" % [rel, "desfeito" if back.ok else "ATENÇÃO: desfazer falhou: " + str(back.get("erro", ""))]}
		written += 1
	var removed := 0
	for rel in dp.apagar:
		if DirAccess.remove_absolute(target_dir.path_join(rel)) == OK:
			removed += 1
	_wipe_dir(staging)
	return {"ok": true, "escritos": written, "novos": news.size(), "apagados": removed, "mantidos": dp.mantidos, "backup": backup_zip, "versao": version}


static func _wipe_dir(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	var d := DirAccess.open(path)
	if d == null:
		return
	for sub in d.get_directories():
		_wipe_dir(path.path_join(sub))
	for f in d.get_files():
		DirAccess.remove_absolute(path.path_join(f))
	DirAccess.remove_absolute(path)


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
