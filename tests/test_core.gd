extends ForjaTest


func test_uuid() -> void:
	var a := ForjaUUID.v4()
	var b := ForjaUUID.v4()
	check(a != b, "UUIDs diferentes")
	eq(a.length(), 36, "tamanho do UUID")
	eq(a.substr(14, 1), "4", "versão 4")
	check(ForjaUUID.is_valid(a), "UUID válido")
	check(ForjaUUID.is_valid("base:poder.energia_vermelha"), "id legível válido")
	check(not ForjaUUID.is_valid("../etc/passwd"), "rejeita caminho")
	check(not ForjaUUID.is_valid("Com Espaço"), "rejeita espaço")


func test_atomic_write_and_recovery() -> void:
	var dir := tmp_dir.path_join("atomic")
	wipe(dir)
	var path := dir.path_join("x.json")
	eq(AtomicFile.write_json(path, {"v": 1}), OK, "grava v1")
	eq(AtomicFile.write_json(path, {"v": 2}), OK, "grava v2")
	eq(AtomicFile.write_json(path, {"v": 3}), OK, "grava v3")
	var r := AtomicFile.read_json(path)
	check(r.ok and int(r.data.v) == 3, "lê a versão mais nova")
	check(FileAccess.file_exists(path + ".bak1"), "backup 1 existe")
	check(not FileAccess.file_exists(path + ".tmp"), "temporário removido")
	# Corrompe o principal (truncado no meio).
	var f := FileAccess.open(path, FileAccess.READ)
	var text := f.get_as_text()
	f.close()
	f = FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text.substr(0, text.length() - 4))
	f.close()
	r = AtomicFile.read_json(path)
	check(r.ok, "recupera de arquivo truncado")
	check(r.recuperado, "marca como recuperado")
	eq(int(r.data.v), 2, "recupera o último válido (backup)")
	# Edição manual que não bate com o checksum.
	f = FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text.replace("3", "9"))
	f.close()
	r = AtomicFile.read_json(path)
	check(r.recuperado and int(r.data.v) == 2, "checksum detecta edição corrompida")
	# Crash durante gravação: só sobrou o .tmp lixo; o principal válido continua.
	AtomicFile.write_json(path, {"v": 4})
	f = FileAccess.open(path + ".tmp", FileAccess.WRITE)
	f.store_string("lixo parcial")
	f.close()
	r = AtomicFile.read_json(path)
	check(r.ok and not r.recuperado and int(r.data.v) == 4, "tmp órfão não afeta leitura")
	eq(AtomicFile.write_json(path, {"v": 5}), OK, "grava por cima de tmp órfão")
	check(not AtomicFile.read_json(dir.path_join("nao_existe.json")).ok, "arquivo inexistente falha sem crash")


func test_registry_base_content_valid() -> void:
	var reg := make_registry()
	eq(reg.load_errors.size(), 0, "conteúdo base sem erros: %s" % ", ".join(reg.load_errors))
	check(reg.has("base:poder.energia_vermelha"), "energia vermelha carregada")
	check(reg.has("base:entidade.jhon_black"), "Jhon Black carregado")
	check(reg.list("grafo").size() >= 8, "8 grafos de verbo")
	var deps := reg.dependencies("base:entidade.jhon_black")
	check("base:grafo.condensar" in deps.ids, "dependência transitiva até o grafo")
	check(not deps.ciclo, "sem ciclo")


func test_registry_save_duplicate_delete() -> void:
	var reg := make_registry("lib_sdd")
	var base_save := reg.save_def(reg.get_raw("base:poder.energia_vermelha"))
	check(not base_save.ok, "base é somente leitura")
	var copy := reg.duplicate_def("base:poder.energia_vermelha", "Energia Azul")
	check(copy.id != "base:poder.energia_vermelha", "cópia com id novo")
	copy.cor = "#2a7bff"
	var res := reg.save_def(copy)
	check(res.ok, "salva cópia: %s" % res.get("erro", ""))
	var hero := DefTypes.new_def("entidade", "Teste Azul")
	hero.poderes = [copy.id]
	check(reg.save_def(hero).ok, "salva entidade")
	var del := reg.delete_def(copy.id)
	check(not del.ok and hero.id in del.get("referencias", []), "exclusão bloqueada por referência")
	# Recarrega do disco: tudo persiste.
	var reg2 := ContentRegistry.new("res://content/base", reg.user_dir)
	reg2.load_all()
	check(reg2.has(copy.id) and reg2.get_raw(copy.id).cor == "#2a7bff", "cópia persistiu")
	check(reg2.is_base("base:poder.energia_vermelha") and not reg2.is_base(copy.id), "origem correta")
	eq(int(reg2.get_raw(copy.id).revision), 1, "revisão inicial")
	reg2.save_def(reg2.get_raw(copy.id))
	eq(int(reg2.get_raw(copy.id).revision), 2, "revisão incrementa")
	check(reg2.delete_def(hero.id).ok, "exclui entidade")
	check(reg2.delete_def(copy.id).ok, "agora exclui poder")
	check(DirAccess.dir_exists_absolute(reg2.trash_dir), "foi para a lixeira")


func test_registry_inheritance_and_cycle() -> void:
	var reg := make_registry("lib_inh")
	var parent := DefTypes.new_def("entidade", "Pai")
	parent.corpo = {"altura": 2.0, "cores": {"pele": "#111111", "roupa": "#222222"}}
	reg.save_def(parent)
	var child := DefTypes.new_def("entidade", "Filho")
	child.herda = parent.id
	child.corpo = {"cores": {"roupa": "#ff0000"}}
	reg.save_def(child)
	var r := reg.get_def(child.id)
	eq(float(r.corpo.altura), 2.0, "herda altura")
	eq(r.corpo.cores.pele, "#111111", "herda cor da pele")
	eq(r.corpo.cores.roupa, "#ff0000", "sobrescreve roupa")
	parent.herda = child.id
	reg.save_def(parent)
	check(reg.dependencies(child.id).ciclo, "detecta ciclo de herança")
	check(not reg.get_def(child.id).is_empty(), "ciclo não trava get_def")


func test_package_export_import() -> void:
	var reg := make_registry("lib_pkg_a")
	var p := reg.duplicate_def("base:poder.energia_vermelha", "Energia Verde")
	p.cor = "#22ff66"
	reg.save_def(p)
	var h := DefTypes.new_def("entidade", "Herói Verde")
	h.poderes = [p.id]
	reg.save_def(h)
	var pkg_path := tmp_dir.path_join("pacote_verde.json")
	var ex := reg.export_package(h.id, pkg_path)
	check(ex.ok and ex.itens == 2, "exporta herói + poder (%s)" % ex)
	# Outra "instalação".
	var reg_b := make_registry("lib_pkg_b")
	var im := reg_b.import_package(pkg_path, "copia")
	check(im.ok, "importa sem problemas: %s" % ", ".join(im.problemas))
	check(reg_b.has(h.id) and reg_b.has(p.id), "ids preservados quando não há conflito")
	var w := SimWorld.new(reg_b)
	var e := w.spawn(h.id, Vector3.ZERO, 0)
	check(e != null and e.powers.size() == 1 and e.powers[0].has_verb("condensar"), "herói importado é jogável (poder compila)")
	# Importar de novo como cópia: ids novos, referências remapeadas.
	var im2 := reg_b.import_package(pkg_path, "copia")
	check(im2.ok and im2.remapeados.size() == 2, "conflito vira cópia com ids novos")
	var new_h: String = im2.remapeados[h.id]
	eq(reg_b.get_raw(new_h).poderes[0], im2.remapeados[p.id], "referência interna remapeada")
	# Pacote adulterado é rejeitado.
	var r := AtomicFile.read_json(pkg_path)
	r.data.itens[0].nome = "Adulterado"
	AtomicFile.write_json(pkg_path, r.data)
	var im3 := make_registry("lib_pkg_c").import_package(pkg_path, "copia")
	check(not im3.ok, "hash do manifesto detecta adulteração")
