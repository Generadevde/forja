extends ForjaTest
## Tutoriais (cap. 32, seção 37): os passos são conferidos pelo que existe ou aconteceu de verdade.

func test_dados_dos_tutoriais() -> void:
	var all := TutorialChecks.all()
	eq(all.size(), 13, "os 12 tutoriais da seção 37 + universo só seu (anexo 04.1)")
	var kinds := ["marca", "item_salvo", "entidade_salva", "transformacao_salva", "universo_seu"]
	for t in all:
		check(not (t.get("passos", []) as Array).is_empty(), "%s tem passos" % t.id)
		for st in t.passos:
			if st.has("abrir"):
				check(ResourceLoader.exists(str(st.abrir)), "%s: tela %s existe" % [t.id, st.abrir])
			if st.has("verifica"):
				check(str(st.verifica.tipo) in kinds, "%s: verificação conhecida" % t.id)


func test_conferencia_pelo_que_existe() -> void:
	wipe("user://teste_lib_tut")
	var reg := make_registry("lib_tut")
	var t := TutorialChecks.find("espada")
	var step: Dictionary = t.passos[1].verifica
	check(not TutorialChecks.done(step, reg, {}), "sem espada salva: não conta (os exemplos base não valem)")
	var m := ObjectModel.blank("Minha espada")
	m.set_section("arma", true)
	m.set_prop_field("dano", "base", 25.0)
	check(reg.save_def(m.to_def()).ok, "salva a espada feita na oficina")
	check(TutorialChecks.done(step, reg, {}), "espada salva: passo cumprido")
	var bag := ObjectModel.blank("Minha mochila")
	bag.set_section("recipiente", true)
	check(not TutorialChecks.done(TutorialChecks.find("mochila").passos[0].verifica, reg, {}), "sem costas: não é mochila")
	bag.set_section("equipavel", true)
	bag.set_field("equipavel.regioes", ["costas"])
	reg.save_def(bag.to_def())
	check(TutorialChecks.done(TutorialChecks.find("mochila").passos[0].verifica, reg, {}), "mochila nas costas salva")
	var ev := EvolutionModel.from_def(reg.get_raw("base:entidade.habitante"))
	ev.simple_rule("ao_sobreviver", "fogo", "resistencia_fogo", 1.0, false, 50.0, 5.0, true)
	ev.set_evolving("forca", true)
	var d := ev.to_def()
	d.id = ForjaUUID.v4()
	d.vida = {"objetivos": [{"tipo": "ficar_mais_forte", "prioridade": 1.0}]}
	check(ev.validate(reg).is_empty(), "válido")
	reg.save_def(d)
	for id in ["evolucao_fisica", "adaptacao"]:
		check(TutorialChecks.done(TutorialChecks.find(id).passos[0].verifica, reg, {}), "%s cumprido pelo personagem salvo" % id)
	check(TutorialChecks.done(TutorialChecks.find("npc_treina").passos[0].verifica, reg, {}), "vida própria salva")
	check(not TutorialChecks.done(TutorialChecks.find("npc_treina").passos[1].verifica, reg, {}), "ver treinar exige ter acontecido")
	check(TutorialChecks.done(TutorialChecks.find("npc_treina").passos[1].verifica, reg, {"companhia_treinou": 1}), "marca da partida conta")
	wipe("user://teste_lib_tut")
