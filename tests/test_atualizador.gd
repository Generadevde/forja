extends ForjaTest
## Atualizador: versões, caminhos seguros, instalação com cópia de segurança e desfazer.
## (A parte de rede não roda aqui: só as partes puras que decidem o que é escrito.)

func test_versoes_e_caminhos() -> void:
	eq(ForjaUpdater.compare_versions("0.2.10", "0.2.9"), 1, "0.2.10 > 0.2.9")
	eq(ForjaUpdater.compare_versions("0.2", "0.2.0"), 0, "partes ausentes valem 0")
	eq(ForjaUpdater.compare_versions("0.1.9", "0.2.0"), -1, "menor")
	eq(ForjaUpdater.safe_rel_path("forja-main/core/forja.gd"), "core/forja.gd", "tira a pasta do topo")
	eq(ForjaUpdater.safe_rel_path("forja-main/"), "", "pasta ignorada")
	eq(ForjaUpdater.safe_rel_path("forja-main/.git/config"), "", ".git ignorado")
	eq(ForjaUpdater.safe_rel_path("forja-main/.godot/x.cfg"), "", ".godot ignorado")
	eq(ForjaUpdater.safe_rel_path("forja-main/../../etc/passwd"), "", "subir pasta é recusado")
	eq(ForjaUpdater.safe_rel_path("/etc/passwd"), "", "caminho absoluto recusado")
	eq(ForjaUpdater.safe_rel_path("forja-main/C:/x"), "", "unidade do Windows recusada")
	var vj: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://versao.json"))
	eq(str(vj.versao), Forja.VERSION, "versao.json acompanha a versão do código")


func _make_zip(path: String, files: Dictionary) -> void:
	var p := ZIPPacker.new()
	p.open(path)
	for k in files:
		p.start_file(k)
		p.write_file(str(files[k]).to_utf8_buffer())
		p.close_file()
	p.close()


func test_instala_com_copia_e_desfaz() -> void:
	var root := ProjectSettings.globalize_path(tmp_dir.path_join("upd"))
	wipe(tmp_dir.path_join("upd"))
	var proj := root.path_join("projeto")
	DirAccess.make_dir_recursive_absolute(proj)
	var f := FileAccess.open(proj.path_join("a.txt"), FileAccess.WRITE)
	f.store_string("velho")
	f.close()
	var zip := root.path_join("pacote.zip")
	_make_zip(zip, {"forja-main/project.godot": "config/name=\"FORJA\"", "forja-main/versao.json": "{\"versao\": \"9.9.9\"}",
		"forja-main/a.txt": "novo", "forja-main/sub/b.txt": "b", "forja-main/.godot/lixo": "x", "forja-main/../fora.txt": "mal"})
	var r := ForjaUpdater.apply_zip(zip, proj, root.path_join("copia.zip"))
	check(r.ok, "instalou: %s" % r.get("erro", ""))
	eq(FileAccess.get_file_as_string(proj.path_join("a.txt")), "novo", "arquivo trocado")
	check(FileAccess.file_exists(proj.path_join("sub/b.txt")), "arquivo novo criado")
	check(not FileAccess.file_exists(proj.path_join(".godot/lixo")), ".godot não é escrito")
	check(not FileAccess.file_exists(root.path_join("fora.txt")), "nada escrito fora do projeto")
	eq(str(r.versao), "9.9.9", "versão do pacote")
	var back := ForjaUpdater.restore_backup(root.path_join("copia.zip"), proj)
	check(back.ok, "desfez")
	eq(FileAccess.get_file_as_string(proj.path_join("a.txt")), "velho", "arquivo antigo de volta")
	check(not FileAccess.file_exists(proj.path_join("sub/b.txt")), "arquivo criado pela atualização removido")
	# Pacote que não é a FORJA é recusado sem tocar em nada.
	_make_zip(root.path_join("outro.zip"), {"x-main/project.godot": "config/name=\"Outro\"", "x-main/a.txt": "invasor"})
	var r2 := ForjaUpdater.apply_zip(root.path_join("outro.zip"), proj, root.path_join("copia2.zip"))
	check(not r2.ok, "pacote estranho recusado")
	eq(FileAccess.get_file_as_string(proj.path_join("a.txt")), "velho", "nada mudou")
