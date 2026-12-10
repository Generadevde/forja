extends ForjaTest
## Critério final do cap. 32 (seção 49), passo a passo, sem alterar código: só dados e os mesmos
## sistemas que a interface usa. Também: descoberta de técnicas (seção 21).

const ROOT := "user://teste_criterio"
const LIB := "lib_criterio"


func _find(w: SimWorld, iid: String) -> EntityState:
	for e in w.entities:
		if str(e.memory.get("inst_id", "")) == iid:
			return e
	return null


func _apps(e: EntityState, pid: String) -> Array:
	for p in e.powers:
		if str(p.def.get("id", "")) == pid:
			return p.apps.map(func(a: Dictionary) -> String: return str(a.get("id", "")))
	return []


func test_descoberta_de_tecnicas() -> void:
	var w := make_world()
	var j := w.spawn("base:entidade.jhon_black", Vector3.ZERO, 0, "nenhum")
	var p := j.power()
	var rng := RandomNumberGenerator.new()
	var seen := {}
	for k in 8:
		var app := TechniqueDiscovery.propose(p, rng, seen.values())
		if app.is_empty():
			break
		eq(TechniqueDiscovery.valid(p, app), "", "proposta %d é executável" % k)
		check(not seen.has(app.id), "proposta nova")
		seen[app.id] = app
		for st in app.passos:
			check(p.has_verb(str(st.verbo)), "só verbos que o poder tem")
	check(seen.size() >= 3, "várias técnicas possíveis (%d)" % seen.size())
	eq(TechniqueDiscovery.valid(p, {"passos": [{"verbo": "inventado"}]}).is_empty(), false, "verbo inexistente é recusado")
	eq(TechniqueDiscovery.valid(p, {"passos": [{"verbo": "moldar", "params": {"forma": "dragao"}}]}).is_empty(), false, "forma inexistente é recusada")
	# Automática (Jhon, a partir de maestria 60): aparece e fica.
	var n0 := p.apps.size()
	w.evolution.add_mastery(j, p, 200.0, "teste")
	check(p.apps.size() > n0, "descobriu ao passar da maestria mínima (%d → %d)" % [n0, p.apps.size()])
	# Para aprovação (Tavi): fica pendente até o criador decidir.
	var t := w.spawn("base:entidade.aprendiz", Vector3(3, 0, 0), 0, "nenhum")
	var tp := t.power()
	var a0 := tp.apps.size()
	w.evolution.add_mastery(t, tp, 400.0, "teste")
	eq(tp.apps.size(), a0, "sem aprovação, nada entra")
	check(not (t.evo.pendentes.get("base:poder.telecinese", []) as Array).is_empty(), "proposta esperando aprovação")
	w.dispose()


func test_criterio_final_secao_49() -> void:
	wipe(ROOT)
	wipe("user://teste_" + LIB)
	var reg := make_registry(LIB)
	# 1. Personagem inicialmente fraco (cópia do Tavi com outro nome, mais fraco).
	var hero := reg.duplicate_def("base:entidade.aprendiz")
	hero.nome = "Nara"
	hero.propriedades.forca = {"base": 8}
	hero.tags = ["heroi"]
	# 2. Poder personalizado: verbos que já existem, formas próprias, descoberta automática.
	var pw := reg.duplicate_def("base:poder.energia_vermelha")
	pw.nome = "Brasa de Nara"
	pw.cor = "#ff9a3a"
	pw.verbos = (pw.verbos as Array).filter(func(v: Dictionary) -> bool: return str(v.id) in ["condensar", "moldar", "projetar"])
	pw.formas = {"esfera": pw.formas.esfera, "lanca": pw.formas.lanca}
	pw.aplicacoes = (pw.aplicacoes as Array).filter(func(a: Dictionary) -> bool: return str(a.id) in ["esfera", "lanca"])
	pw.erase("aplicacoes_bloqueadas")
	pw.verbo_padrao = "condensar"
	check(reg.save_def(pw).ok, "poder salvo")
	hero.poderes = [str(pw.id)]
	hero.evolucao.maestria = {str(pw.id): {"aspectos": {"custo": -0.3, "potencia": 0.5}, "max": 100, "por_uso": 1.0,
		"descoberta": {"modo": "automatica", "minima": 10, "a_cada": 10}}}
	check(reg.save_def(hero).ok, "personagem salvo")
	# 3. Espada sobrenatural (com evolução própria nos gatilhos).
	var sword := reg.duplicate_def("base:item.lamina_faminta")
	sword.nome = "Fio de Brasa"
	sword.regras = {}
	check(reg.save_def(sword).ok, "espada salva")
	# 4. Colocar a espada numa região; personagens no universo.
	var s := UniverseSession.open(reg, "base:universo.exemplos", ROOT)
	s.social().set_rule("mortes", false)          # o roteiro da seção 49 precisa dos dois vivos no fim
	var nara := s.add_instance(str(hero.id), "bosque_antigo", Vector3(0, 0, 0))
	var jhon := s.add_instance("base:entidade.jhon_black", "bosque_antigo", Vector3(-6, 0, 0))
	var blade := s.place_item(str(sword.id), "bosque_antigo", Vector3(5, 0, 2))
	# 6–7. Assumir o controle, encontrar, pegar, empunhar e usar a espada.
	var w := make_world(reg)
	s.load_region(w, "bosque_antigo")
	var n := _find(w, nara)
	n.controller = "jogador"
	var it := w.items.get_item(blade)
	n.position = it.entidade.position + Vector3(0.6, 0, 0)
	n.intent.pick_pressed = true
	w.step(w.clock.step(1.0 / 60.0))
	eq(it.portador, n, "pegou a espada (mesma intenção do teclado E)")
	eq(it.estado, "mao", "na mão")
	it.mao = "mao_d"
	var dummy := w.spawn("base:entidade.boneco", n.position + Vector3(0, 0, -1.5), 1, "nenhum")
	n.facing = Vector3.FORWARD
	var hp0 := dummy.props.num("integridade")
	n.intent.primary_pressed = true
	run_for(w, 0.6)
	check(dummy.props.num("integridade") < hp0, "golpeou com a espada")
	w.remove_entity(dummy)
	# 8. Treinar e descobrir aplicações do poder.
	var np := n.power()
	var apps0 := np.apps.size()
	for k in 60:
		np.press_verb("condensar")
		np.release()
	w.evolution.train(n, "musculacao", 4.0)
	check(np.apps.size() > apps0, "descobriu aplicações treinando (%d → %d)" % [apps0, np.apps.size()])
	var learned: Array = _apps(n, str(pw.id))
	# 9–10. Entregar à IA e assumir outro personagem.
	n.controller = "ia"
	var jj := _find(w, jhon)
	jj.controller = "jogador"
	run_for(w, 1.0)
	s.save_region(w)
	s.add_played_time(60.0)
	w.dispose()
	var force_then := float(s.instances()[nara].props.base.get("forca", 0.0))
	# 11. Avançar anos (os dois longe da região carregada).
	s.loaded_region = "varn"
	s.advance(24.0 * 365 * 3, 99)
	# Em três anos a vida (viagens, rumores, perseguições) pode ter levado o Jhon para outro lugar;
	# o reencontro do passo 13 é no bosque, então ele volta para lá (nos dados) se saiu.
	for who in [jhon, nara]:
		if str(s.instances()[who].get("regiao", "")) != "bosque_antigo" and str(s.instances()[who].get("estado", "")) != "morto":
			print("    %s estava em %s; volta ao bosque para o reencontro" % [s.instances()[who].def.nome, s.instances()[who].get("regiao", "viagem")])
			s.instances()[who].erase("viagem")
			s.instances()[who].regiao = "bosque_antigo"
			s.instances()[who].pos = [0.0, 0.0, 0.0]
	# 12. Reencontrar: histórico, capacidades e equipamento atualizados.
	var w2 := make_world(reg)
	s.load_region(w2, "bosque_antigo")
	var n2 := _find(w2, nara)
	check(n2 != null, "Nara continua no bosque")
	check(n2.props.num("forca") > n.props.num("forca"), "três anos depois está mais forte (%.1f → %.1f)" % [n.props.num("forca"), n2.props.num("forca")])
	for a in learned:
		check(a in _apps(n2, str(pw.id)), "técnica %s continua com ela" % a)
	var it2 := w2.items.get_item(blade)
	check(it2 != null and it2.portador == n2, "a espada continua com ela")
	check(n2.life.cronica.size() > 0 or n2.evo.hist.size() > 0, "tem histórico")
	# 13. Acontecimento envolvendo os dois: as instâncias vivas participam (ninguém é duplicado).
	var count0 := w2.entities.size()
	var ev := {"id": "teste:ev", "tipo": "evento", "nome": "Reencontro no bosque", "duracao": 5.0, "desfecho_tempo": "fim",
		"participantes": [{"papel": "nara", "entidade": str(hero.id)}, {"papel": "jhon", "entidade": "base:entidade.jhon_black"}],
		"inicio": ["a"], "etapas": [{"id": "a", "acoes": [{"acao": "anunciar", "texto": "Os dois se reencontram."}]}],
		"desfechos": [{"id": "fim", "texto": "Seguiram juntos."}]}
	var inst := w2.events.start(ev)
	eq(w2.entities.size(), count0, "nenhum personagem duplicado pelo acontecimento")
	check((inst.papeis.nara as Array).has(n2), "Nara (a instância) participa")
	run_for(w2, 6.0)
	check(bool(inst.fim), "o acontecimento terminou com os dois")
	# 14–16. Salvar, fechar, reabrir, conferir.
	s.save_region(w2)
	var forca_saved := n2.props.num("forca")
	var mastery_saved := w2.evolution.mastery(n2, str(pw.id))
	eq(s.save(), OK, "universo salvo")
	w2.dispose()
	var s3 := UniverseSession.open(reg, "base:universo.exemplos", ROOT)
	var w3 := make_world(reg)
	s3.load_region(w3, "bosque_antigo")
	var n3 := _find(w3, nara)
	near(n3.props.num("forca"), forca_saved, 0.01, "força igual depois de reabrir")
	near(w3.evolution.mastery(n3, str(pw.id)), mastery_saved, 0.01, "maestria igual")
	check(w3.items.get_item(blade).portador == n3, "espada com ela")
	eq(w3.items.items.size(), 1, "nenhum item duplicado")
	var pcount := n3.powers.filter(func(p: PowerInstance) -> bool: return str(p.def.get("id", "")) == str(pw.id)).size()
	eq(pcount, 1, "um poder só")
	check(force_then > 0.0, "registro anterior existia")
	w3.dispose()
	wipe(ROOT)
	wipe("user://teste_" + LIB)
