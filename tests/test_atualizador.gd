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


func _sha(t: String) -> String:
	return ForjaUpdater.sha256_hex(t.to_utf8_buffer())


## P-051 (resposta 9.4): apaga só o que saiu do repositório E está igual a uma versão que a FORJA
## instalou; o resto fica. Preparo antes de tocar no projeto; desfazer devolve os apagados.
func test_apaga_so_o_que_saiu_e_ninguem_mudou() -> void:
	var root := ProjectSettings.globalize_path(tmp_dir.path_join("upd_manifesto"))
	wipe(tmp_dir.path_join("upd_manifesto"))
	var proj := root.path_join("projeto")
	for pair in [["velho.gd", "class_name Velho"], ["mudado.gd", "class_name Mudado # editei"], ["mods/meu.gd", "mod"], ["fica.txt", "fica"], ["a.txt", "antigo"]]:
		DirAccess.make_dir_recursive_absolute(proj.path_join(str(pair[0])).get_base_dir())
		var f := FileAccess.open(proj.path_join(str(pair[0])), FileAccess.WRITE)
		f.store_string(str(pair[1]))
		f.close()
	var files := {"project.godot": "config/name=\"FORJA\"", "versao.json": "{\"versao\": \"9.9.9\"}", "a.txt": "novo", "b.txt": "b"}
	var man := {"forja_manifesto": 1, "versao": "9.9.9", "arquivos": {}, "removidos": {
		"velho.gd": [_sha("class_name Velho")], "mudado.gd": [_sha("class_name Mudado")], "mods/meu.gd": [_sha("mod")], "sumido.gd": [_sha("x")]}}
	for k in files:
		man.arquivos[k] = _sha(str(files[k]))
	var zf := {}
	for k in files:
		zf["forja-main/" + k] = files[k]
	zf["forja-main/manifesto.json"] = JSON.stringify(man)
	var zip := root.path_join("pacote.zip")
	_make_zip(zip, zf)
	var r := ForjaUpdater.apply_zip(zip, proj, root.path_join("copia.zip"))
	check(r.ok, "instalou: %s" % r.get("erro", ""))
	check(not FileAccess.file_exists(proj.path_join("velho.gd")), "script que saiu do repositório (igual ao instalado) foi apagado")
	check(FileAccess.file_exists(proj.path_join("mudado.gd")), "o que você mudou fica")
	check(FileAccess.file_exists(proj.path_join("mods/meu.gd")), "mods nunca são apagados")
	check(FileAccess.file_exists(proj.path_join("fica.txt")), "arquivo que não é da FORJA fica")
	eq(int(r.apagados), 1, "um apagado")
	eq(r.mantidos, ["mudado.gd"], "o mantido é informado")
	eq(FileAccess.get_file_as_string(proj.path_join("a.txt")), "novo", "trocou o que mudou")
	check(not DirAccess.dir_exists_absolute(root.path_join("copia_preparo")), "pasta de preparo limpa")
	var back := ForjaUpdater.restore_backup(root.path_join("copia.zip"), proj)
	check(back.ok, "desfez")
	eq(FileAccess.get_file_as_string(proj.path_join("velho.gd")), "class_name Velho", "desfazer devolve o apagado")
	eq(FileAccess.get_file_as_string(proj.path_join("a.txt")), "antigo", "e o trocado")
	check(not FileAccess.file_exists(proj.path_join("b.txt")), "e tira o novo")
	# Pacote corrompido (não bate com o manifesto): recusado sem tocar em nada.
	zf["forja-main/a.txt"] = "adulterado"
	_make_zip(root.path_join("ruim.zip"), zf)
	var r2 := ForjaUpdater.apply_zip(root.path_join("ruim.zip"), proj, root.path_join("copia2.zip"))
	check(not r2.ok and str(r2.erro).contains("não confere"), "pacote que não confere com o manifesto é recusado")
	eq(FileAccess.get_file_as_string(proj.path_join("a.txt")), "antigo", "nada mudou")
	check(FileAccess.file_exists(proj.path_join("velho.gd")), "nada foi apagado")


## O manifesto do repositório acompanha a versão e confere com os arquivos (gerado antes de publicar).
func test_manifesto_do_repositorio() -> void:
	var m: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://manifesto.json"))
	check(typeof(m) == TYPE_DICTIONARY, "manifesto.json existe")
	if typeof(m) != TYPE_DICTIONARY:
		return
	eq(str(m.versao), Forja.VERSION, "manifesto da versão atual (rode tools/gerar_manifesto.py antes de publicar)")
	var bad := []
	for rel in ["core/forja.gd", "core/updater.gd", "runtime/world/sim_world.gd", "project.godot"]:
		if not (m.arquivos as Dictionary).has(rel):
			bad.append(rel + " (ausente)")
		elif FileAccess.get_sha256("res://" + rel) != str(m.arquivos[rel]):
			bad.append(rel + " (diferente)")
	eq(bad, [], "arquivos principais conferem com o manifesto")
	for rel in m.removidos:
		check(not (m.arquivos as Dictionary).has(rel), "%s não está nos dois lados" % rel)
		check(not ForjaUpdater.protected(str(rel)), "nada protegido na lista de apagar (%s)" % rel)
