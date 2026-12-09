extends ForjaTest
## Anexo 04.1 — cânone autoral (T01): origens AUTORAL / GERADO / POPULAÇÃO / TESTE / EXEMPLO,
## exemplos escondidos, universo vazio sem heróis de demonstração, tirar exemplos de um universo
## sem tocar no que é seu, e remover fixtures de teste sem apagar autoral nem o que saves usam.

const ROOT := "user://teste_canone_universos"


func _ent(reg: ContentRegistry, nome: String, origem: String = "", poderes: Array = []) -> Dictionary:
	var d := DefTypes.new_def("entidade", nome)
	if origem.is_empty():
		d.erase("origem")
	else:
		d.origem = origem
	d.poderes = poderes
	d.corpo = {"altura": 1.8}
	d.propriedades = {}
	var r := reg.save_def(d)
	check(r.ok, "salvou %s" % nome)
	return r.def


func test_origens() -> void:
	var reg := make_registry()
	eq(reg.origem_de("base:entidade.jhon_black"), "autoral", "Jhon Black é referência autoral do dono")
	eq(reg.origem_de("base:entidade.vilg_bronze"), "autoral", "Vilg Bronze também")
	eq(reg.origem_de("base:poder.energia_vermelha"), "autoral", "a Energia Vermelha é do Jhon")
	eq(reg.origem_de("base:item.armadura_vilg"), "autoral", "a armadura é do Vilg")
	eq(reg.origem_de("base:entidade.gravitar"), "exemplo", "Gravitar é exemplo da FORJA")
	eq(reg.origem_de("base:entidade.aprendiz"), "exemplo", "Tavi é exemplo")
	eq(reg.origem_de("base:entidade.boneco"), "teste", "boneco de treino é fixture")
	eq(reg.origem_de("base:universo.exemplos"), "exemplo", "o universo de exemplos é exemplo")
	# Jhon e Vilg: nada canônico mudou (só ganharam a origem).
	var j := reg.get_def("base:entidade.jhon_black")
	eq(j.poderes, ["base:poder.energia_vermelha"], "Jhon mantém o poder")
	eq(str(j.nome), "Jhon Black", "Jhon mantém o nome")
	# Criado nos editores: autoral.
	var mine := _ent(reg, "Kaia")
	eq(reg.origem_de(mine.id), "autoral", "personagem novo é autoral")
	eq(str(DefTypes.new_def("item", "x").origem), "autoral", "new_def nasce autoral")
	# Marcação antiga "canon: teste" (padrão da Forja antiga) NÃO vira teste: era criação sua.
	var legacy := DefTypes.new_def("entidade", "Antigo")
	legacy.erase("origem")
	legacy.canon = "teste"
	eq(DefTypes.origin_of(legacy, false), "autoral", "canon teste antigo continua autoral")
	# Gerado e aceito.
	var gen := EntityGenerator.new().generate(ProcRng.new(42), {"papel": "heroi"})
	var gs := GeneratedContent.save_entity(reg, gen)
	check(gs.ok, "gerado salvo")
	eq(reg.origem_de(str(gs.entidade_id)), "gerado", "gerado aceito fica GERADO")
	for pid in gs.poderes:
		if not reg.is_base(str(pid)):
			eq(reg.origem_de(str(pid)), "gerado", "poder do gerado também")
	# Cópia de exemplo é sua; cópia de fixture continua fixture.
	var cp := reg.duplicate_def("base:entidade.gravitar")
	check(reg.save_def(cp).ok, "cópia salva")
	eq(reg.origem_de(cp.id), "autoral", "cópia de exemplo é AUTORAL")
	var t := _ent(reg, "Fixture", "teste")
	var cpt := reg.duplicate_def(t.id)
	eq(str(cpt.origem), "teste", "cópia de teste é teste")
	# Ninguém grava "exemplo" no que é do usuário.
	var fake := DefTypes.new_def("entidade", "Falso exemplo")
	fake.origem = "exemplo"
	fake.corpo = {}
	var fr := reg.save_def(fake)
	eq(str(fr.def.origem), "autoral", "exemplo gravado pelo usuário vira autoral")
	# Origem inválida é recusada.
	var bad := DefTypes.new_def("entidade", "Ruim")
	bad.origem = "oficial"
	check(not reg.save_def(bad).ok, "origem desconhecida recusada")
	eq(DefTypes.origin_label("populacao"), "POPULAÇÃO", "rótulo legível")
	# Recarregar do disco mantém as origens.
	var reg2 := ContentRegistry.new("res://content/base", reg.user_dir)
	reg2.load_all()
	eq(reg2.origem_de(mine.id), "autoral", "autoral sobrevive ao recarregar")
	eq(reg2.origem_de(str(gs.entidade_id)), "gerado", "gerado sobrevive ao recarregar")


func test_exemplos_escondidos() -> void:
	var reg := make_registry()
	var mine := _ent(reg, "Kaia")
	var hidden := reg.listed("entidade", false)
	var ids := hidden.map(func(d: Dictionary) -> String: return str(d.id))
	check(mine.id in ids, "o seu aparece")
	check("base:entidade.jhon_black" in ids and "base:entidade.vilg_bronze" in ids, "Jhon e Vilg (autorais) aparecem")
	check(not "base:entidade.gravitar" in ids, "exemplo escondido por padrão")
	check(not "base:entidade.boneco" in ids, "teste escondido por padrão")
	check("base:entidade.gravitar" in reg.listed("entidade", true).map(func(d: Dictionary) -> String: return str(d.id)), "ligando, o exemplo aparece")
	check("base:entidade.gravitar" in reg.listed("entidade", false, "base:entidade.gravitar").map(func(d: Dictionary) -> String: return str(d.id)), "o que está aberto não some")
	# Editores: os seus primeiro, exemplos depois (como modelos).
	var ordered := reg.list_by_origin("entidade")
	var first_demo := -1
	var last_mine := -1
	for i in ordered.size():
		if reg.is_demo(str(ordered[i].id)):
			if first_demo < 0:
				first_demo = i
		else:
			last_mine = i
	check(first_demo > last_mine, "nos editores os exemplos vêm depois dos seus")
	eq(reg.label_with_origin(reg.get_raw("base:entidade.gravitar")), "Gravitar · EXEMPLO", "rótulo mostra a origem")
	eq(reg.label_with_origin(mine), "Kaia", "o seu não precisa de rótulo")
	# Default das configurações: esconder.
	eq(Forja.DEFAULT_SETTINGS.get("mostrar_exemplos"), false, "padrão: exemplos escondidos")


func test_confrontos_sem_exemplos() -> void:
	var reg := make_registry()
	var gen := EncounterGenerator.new(reg)
	var pool_hidden := gen.library_pool()
	gen._include_examples = false
	pool_hidden = gen.library_pool()
	for id in pool_hidden:
		check(not reg.is_demo(str(id)), "sem exemplo no elenco: %s" % id)
	check("base:entidade.jhon_black" in pool_hidden, "Jhon (autoral) pode entrar")
	# "Minhas criações" sem exemplos: ninguém de demonstração entra no confronto.
	for sd in [3, 17, 99]:
		var r := gen.generate(sd, {"modo": "batalha", "fonte": "minhas", "exemplos": false})
		check(r.ok, "confronto gerado (seed %d)" % sd)
		for en in r.encontro.inimigos:
			var did := str(en.def.get("id", ""))
			check(not reg.has(did) or not reg.is_demo(did), "inimigo não é exemplo (seed %d): %s" % [sd, en.def.get("nome", "")])
	# Com exemplos ligados, o comportamento antigo continua (mesma seed, mesmo elenco).
	var a := gen.generate(5, {"modo": "batalha", "fonte": "mistura"})
	var b := gen.generate(5, {"modo": "batalha", "fonte": "mistura", "exemplos": true})
	eq(a.encontro.inimigos.map(func(e: Dictionary) -> String: return str(e.def.nome)), b.encontro.inimigos.map(func(e: Dictionary) -> String: return str(e.def.nome)), "sem a opção = exemplos ligados (determinismo antigo)")


func test_universo_vazio() -> void:
	wipe(ROOT)
	var reg := make_registry()
	var r := UniverseSession.create_empty(reg, "Terra de Arn", "base:universo.exemplos", "Vila de Arn", "bosque")
	check(r.ok, "universo vazio criado")
	eq(reg.origem_de(str(r.id)), "autoral", "o universo é seu")
	var u := reg.get_def(str(r.id))
	eq((u.regioes as Array).size(), 1, "começa com um lugar só")
	eq(str(u.regioes[0].nome), "Vila de Arn", "com o nome que você deu")
	eq(u.regras, reg.get_def("base:universo.exemplos").regras, "regras copiadas (a simulação funciona igual)")
	check(not UniverseSession.create_empty(reg, "  ").ok, "sem nome não cria")
	var s := UniverseSession.open(reg, str(r.id), ROOT)
	eq(s.instances().size(), 0, "nenhum personagem")
	eq(s.items().size(), 0, "nenhum item")
	eq(s.demo_count(), {"personagens": 0, "itens": 0}, "nenhum exemplo")
	# Passar um ano não faz herói famoso aparecer.
	s.advance(8760.0, 7)
	eq(s.instances().size(), 0, "um ano depois, continua vazio")
	eq(s.save(), OK, "salva")
	var s2 := UniverseSession.open(reg, str(r.id), ROOT)
	eq(s2.instances().size(), 0, "reabre vazio")
	eq(str(s2.state.data.get("universo", "")), str(r.id), "o save diz de qual universo é")
	# Lugar novo no seu; no de exemplos, não.
	var nr := s2.add_region("Pedreira", "ruinas")
	check(nr.ok, "lugar novo criado")
	eq(s2.regions().size(), 2, "agora são dois lugares")
	check(not s2.add_region("Pedreira", "ruinas").get("id", "") == "pedreira", "nome repetido ganha id próprio")
	var ex := UniverseSession.open(reg, "base:universo.exemplos", ROOT)
	check(not ex.add_region("Outro", "bosque").ok, "universo de exemplos é somente leitura")
	# Você põe só quem quiser; a região roda com ele.
	var mine := _ent(reg, "Kaia")
	var iid := s2.add_instance(mine.id, str(u.regioes[0].id), Vector3.ZERO)
	check(not iid.is_empty(), "personagem seu no universo")
	eq(s2.instance_origin(iid), "autoral", "instância lembra a origem")
	var w := make_world(reg)
	var by := s2.load_region(w, str(u.regioes[0].id))
	eq(by.size(), 1, "a região tem só ele")
	s2.save_region(w)
	eq(s2.instance_origin(iid), "autoral", "origem sobrevive ao salvar a região")
	w.dispose()


func test_tirar_exemplos_do_universo() -> void:
	wipe(ROOT)
	var reg := make_registry()
	var s := UniverseSession.open(reg, "base:universo.exemplos", ROOT)
	var jhon := s.add_instance("base:entidade.jhon_black", "varn", Vector3(1, 0, 0))
	var grav := s.add_instance("base:entidade.gravitar", "varn", Vector3(4, 0, 2))
	var tavi := s.add_instance("base:entidade.aprendiz", "ruinas_kael", Vector3(2, 0, 3))
	# Um item SEU com o Tavi (exemplo); um item de exemplo com o Jhon (seu); exemplo no chão.
	var my_item := DefTypes.new_def("item", "Faca de Kaia")
	my_item.dano = 5
	check(reg.save_def(my_item).ok, "item seu salvo")
	var it_mine := s.place_item(my_item.id, "ruinas_kael", Vector3.ZERO)
	s.items()[it_mine].portador_inst = tavi
	s.items()[it_mine].estado = "mao"
	var it_demo := s.place_item("base:item.espada_simples", "varn", Vector3.ZERO)
	s.items()[it_demo].portador_inst = jhon
	s.items()[it_demo].estado = "mao"
	var floor_demo := s.place_item("base:item.coracao_kael", "ruinas_kael", Vector3(5, 0, 5))
	eq(s.demo_count(), {"personagens": 2, "itens": 2}, "dois exemplos e dois itens de exemplo")
	var rep := s.remove_demo()
	eq(s.instances().keys(), [jhon], "só o Jhon ficou")
	check(not s.items().has(floor_demo), "item de exemplo no chão saiu")
	check(s.items().has(it_demo), "item de exemplo com alguém seu continua com ele")
	eq(str(s.items()[it_demo].get("portador_inst", "")), jhon, "...na mão do Jhon")
	check(s.items().has(it_mine), "item seu não some")
	check(not s.items()[it_mine].has("portador_inst"), "caiu do Tavi")
	eq(str(s.items()[it_mine].estado), "chao", "está no chão")
	eq(str(s.items()[it_mine].regiao), "ruinas_kael", "onde o Tavi estava")
	eq(rep.personagens.size(), 2, "relatório lista quem saiu")
	check("Faca de Kaia" in rep.itens_soltos, "relatório diz o que caiu no chão")
	check(grav not in s.instances() and tavi not in s.instances(), "Gravitar e Tavi fora")
	# A biblioteca não mudou.
	check(reg.has("base:entidade.gravitar") and reg.has("base:entidade.aprendiz"), "biblioteca intacta")
	eq(s.save(), OK, "salva")
	var s2 := UniverseSession.open(reg, "base:universo.exemplos", ROOT)
	var w := make_world(reg)
	s2.load_region(w, "ruinas_kael")
	eq(w.items.items.size(), 1, "a faca está no chão das ruínas ao carregar")
	eq(w.entities.size(), 0, "ninguém nas ruínas")
	w.dispose()


func test_remover_fixtures() -> void:
	wipe(ROOT)
	var reg := make_registry()
	var fixture_power := DefTypes.new_def("poder", "Poder de teste")
	fixture_power.origem = "teste"
	fixture_power.verbos = []
	check(reg.save_def(fixture_power).ok, "poder fixture salvo")
	var author := _ent(reg, "Autoral que usa fixture", "", [fixture_power.id])
	var gerado := _ent(reg, "Gerado aceito", "gerado")
	var pop := _ent(reg, "Moleiro", "populacao")
	var loose := _ent(reg, "Fixture solta", "teste")
	var in_save := _ent(reg, "Fixture num save", "teste")
	var dep_power := DefTypes.new_def("poder", "Poder da fixture do save")
	dep_power.origem = "teste"
	dep_power.verbos = []
	check(reg.save_def(dep_power).ok, "poder 2 salvo")
	in_save.poderes = [dep_power.id]
	check(reg.save_def(in_save).ok, "fixture do save usa o poder 2")
	# Um universo salvo usa a fixture.
	var s := UniverseSession.open(reg, "base:universo.exemplos", ROOT)
	check(not s.add_instance(in_save.id, "varn").is_empty(), "fixture posta num universo")
	eq(s.save(), OK, "universo salvo")
	var protect := reg.ids_in_saves([ROOT])
	check(protect.has(in_save.id), "o scanner acha a fixture no save")
	check(protect.has("base:universo.exemplos"), "e o universo do save")
	var rep := reg.remove_test_content(protect)
	check(not reg.has(loose.id), "fixture solta foi para a lixeira")
	check(reg.has(fixture_power.id), "fixture que um autoral usa ficou")
	check(reg.has(in_save.id), "fixture usada por save ficou")
	check(reg.has(dep_power.id), "o que a fixture mantida usa também ficou")
	check(reg.has(author.id) and reg.has(gerado.id) and reg.has(pop.id), "autoral, gerado e população intocados")
	check(reg.has("base:entidade.boneco"), "teste base não é apagado (vem com a FORJA)")
	eq(Array(rep.removidos), ["Fixture solta"], "relatório: removida")
	eq(rep.mantidos.size(), 3, "relatório: três mantidas com motivo")
	for k in rep.mantidos:
		check(not str(k.motivo).is_empty(), "motivo de %s" % k.nome)
	# Na lixeira (recuperável), não apagada de vez.
	var trash := DirAccess.get_files_at(ProjectSettings.globalize_path(reg.trash_dir))
	var found := false
	for f in trash:
		if loose.id in f or f.ends_with(ForjaUUID.file_name(loose.id)):
			found = true
	check(found, "o arquivo da fixture está na lixeira")
	# O save continua abrindo com a fixture (dependência preservada).
	var reg2 := ContentRegistry.new("res://content/base", reg.user_dir)
	reg2.load_all()
	var s2 := UniverseSession.open(reg2, "base:universo.exemplos", ROOT)
	var w := make_world(reg2)
	eq(s2.load_region(w, "varn").size(), 1, "save abre com a fixture que ele usa")
	w.dispose()
