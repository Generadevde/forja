extends ForjaTest
## Etapa F (cap. 32, partes IV.30–32 e V): universo persistente com instâncias vivas, região em
## simulação completa, simulação distante, passagem do tempo, definição × instância, realidade
## alternativa e Caso G (guerra pelo artefato).

const ROOT := "user://teste_universos"


func _session() -> UniverseSession:
	return UniverseSession.open(make_registry(), "base:universo.exemplos", ROOT)


func _find(w: SimWorld, iid: String) -> EntityState:
	for e in w.entities:
		if str(e.memory.get("inst_id", "")) == iid:
			return e
	return null


func test_instancias_regiao_e_disco() -> void:
	wipe(ROOT)
	var s := _session()
	var tavi := s.add_instance("base:entidade.aprendiz", "ruinas_kael", Vector3(0, 0, 0))
	var jhon := s.add_instance("base:entidade.jhon_black", "varn", Vector3(3, 0, 0))
	var blade := s.place_item("base:item.lamina_faminta", "ruinas_kael", Vector3(1.0, 0, 0.5))
	check(not tavi.is_empty() and not jhon.is_empty() and not blade.is_empty(), "instâncias e item criados")
	eq(s.instances_in("ruinas_kael"), [tavi], "Tavi nas ruínas")
	eq(s.save(), OK, "salva (escrita atômica)")
	# Jogar a região: assumir o Tavi, pegar a espada, treinar.
	var s2 := _session()
	var w := make_world(s2.registry)
	s2.load_region(w, "ruinas_kael")
	var t := _find(w, tavi)
	check(t != null, "Tavi entra no mundo da região")
	eq(w.items.items.size(), 1, "a espada está no chão da região")
	var it: ItemInstance = w.items.items.values()[0]
	t.position = it.entidade.position + Vector3(0.4, 0, 0)
	eq(w.items.pick_up(t, it), "", "Tavi pega a espada")
	var f0 := t.props.num("forca")
	w.evolution.train(t, "musculacao", 3.0)
	check(t.props.num("forca") > f0, "treinou")
	s2.save_region(w)
	s2.add_played_time(3 * 3600.0)
	eq(s2.save(), OK, "salva o universo")
	w.dispose()
	# Fechar e reabrir.
	var s3 := _session()
	var rec: Dictionary = s3.instances()[tavi]
	check(float(rec.props.base.get("forca", 0.0)) >= 0.0, "registro da instância")
	var item_rec: Dictionary = s3.items()[blade]
	eq(str(item_rec.get("portador_inst", "")), tavi, "a espada está com o Tavi no disco")
	var w3 := make_world(s3.registry)
	s3.load_region(w3, "ruinas_kael")
	var t3 := _find(w3, tavi)
	near(t3.props.num("forca"), t.props.num("forca"), 0.01, "força preservada ao reabrir")
	var it3 := w3.items.get_item(blade)
	check(it3 != null and it3.portador == t3, "espada na mão do Tavi depois de reabrir")
	eq(w3.items.items.size(), 1, "nenhum item duplicado")
	w3.dispose()
	wipe(ROOT)


func test_tempo_distante_sem_contar_em_dobro() -> void:
	wipe(ROOT)
	var s := _session()
	var tavi := s.add_instance("base:entidade.aprendiz", "ruinas_kael", Vector3.ZERO)
	var f0 := float(s.instances()[tavi].props.base.get("forca", 12.0))
	# Tavi está na região carregada: a simulação distante não mexe nele.
	var w := make_world(s.registry)
	s.load_region(w, "ruinas_kael")
	var before := JSON.stringify(s.instances()[tavi].evolucao)
	s.advance(24.0 * 30)
	eq(JSON.stringify(s.instances()[tavi].evolucao), before, "na região carregada, não treina em dobro pela simulação distante")
	s.save_region(w)
	w.dispose()
	# Agora ele está longe: cinco anos passam.
	s.loaded_region = "varn"
	var rep := s.advance(24.0 * 365 * 5, 11)
	check(int(rep.instancias.get(tavi, {}).get("dias", 0)) >= 365 * 5 - 31, "cinco anos de vida para o Tavi (%s dias)" % rep.instancias.get(tavi, {}).get("dias", 0))
	var w2 := make_world(s.registry)
	s.load_region(w2, "ruinas_kael")
	var t := _find(w2, tavi)
	check(t.props.num("forca") > f0 * 3.0, "cinco anos de treino sozinho: força %.0f → %.0f" % [f0, t.props.num("forca")])
	check(t.props.num("idade") > 20.5, "envelheceu (%.1f)" % t.props.num("idade"))
	check(w2.evolution.mastery(t, "base:poder.telecinese") > 10.0, "maestria cresceu com o objetivo de dominar o poder")
	check(s.day() > 365 * 5, "o calendário do universo andou (dia %d)" % s.day())
	w2.dispose()
	wipe(ROOT)


func test_definicao_instancia_variante_e_realidade() -> void:
	wipe(ROOT)
	wipe("user://teste_lib_univ")
	var reg := make_registry("lib_univ")
	var mine := reg.duplicate_def("base:entidade.aprendiz")
	mine.nome = "Iko"
	reg.save_def(mine)
	var s := UniverseSession.open(reg, "base:universo.exemplos", ROOT)
	var iid := s.add_instance(str(mine.id), "varn")
	s.loaded_region = ""
	s.advance(24.0 * 200, 3)
	var grown := float(s.instances()[iid].evolucao.progresso.get("forca", 0.0))
	check(grown > 0.0, "instância evoluiu")
	var newer := reg.get_raw(str(mine.id))
	newer.corpo.cores.roupa = "#123456"
	reg.save_def(newer)
	check(s.outdated().has(iid), "a definição mudou: a instância é avisada, não sobrescrita")
	near(float(s.instances()[iid].evolucao.progresso.get("forca", 0.0)), grown, 0.001, "evolução intacta antes de aplicar")
	check(s.apply_definition(iid, ["corpo"]), "aplica só o corpo")
	eq(str(s.instances()[iid].def.corpo.cores.roupa), "#123456", "corpo novo na instância")
	near(float(s.instances()[iid].evolucao.progresso.get("forca", 0.0)), grown, 0.001, "anos de evolução preservados")
	check(not s.outdated().has(iid), "em dia depois de aplicar")
	var v := s.make_variant(iid, "Iko adulto")
	check(not v.is_empty() and reg.has(str(v.id)), "variante salva na biblioteca")
	var alt := s.fork("realidade_b", ROOT)
	alt.advance(24.0 * 100, 5)
	near(float(s.instances()[iid].evolucao.progresso.get("forca", 0.0)), grown, 0.001, "a realidade alternativa não mexe na original")
	check(alt.state.data.has("ancestral"), "realidade alternativa sabe de onde veio")
	wipe(ROOT)
	wipe("user://teste_lib_univ")


## Caso G (seção 44): artefato único, dois grupos querendo, resultado não predeterminado.
func test_caso_g_guerra_pelo_artefato() -> void:
	var holders := {}
	var disputes := 0
	var chron := [0]
	for seed_value in [1, 2, 3, 4, 5, 6, 7, 8]:
		wipe(ROOT)
		var s := _session()
		var a := s.add_instance("base:entidade.cacador_rubro", "ruinas_kael", Vector3(-6, 0, 0), 1)
		var b := s.add_instance("base:entidade.cacadora_cinza", "ruinas_kael", Vector3(6, 0, 0), 2)
		var art := s.place_item("base:item.coracao_kael", "ruinas_kael", Vector3(0, 0, 12))
		s.loaded_region = "varn"
		var rep := s.advance(24.0 * 365, seed_value)
		disputes += (rep.disputas as Array).size()
		if s.state.data.cronologia.any(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) in ["disputa", "artefato"]):
			chron[0] += 1
		var rec: Dictionary = s.items()[art]
		var who := str(rec.get("portador_inst", ""))
		holders[who] = true
		check(s.items().size() == 1, "o artefato continua único (seed %d)" % seed_value)
		if not who.is_empty():
			check(who in [a, b], "está com um dos caçadores")
	check(disputes > 0, "houve disputas pelo artefato (%d)" % disputes)
	check(holders.size() >= 2, "resultado não predeterminado: donos diferentes conforme a semente (%s)" % [holders.keys()])
	check(chron[0] > 0, "consequências na cronologia do universo (%d sementes)" % chron[0])
	wipe(ROOT)
