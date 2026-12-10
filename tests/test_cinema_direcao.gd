extends ForjaTest
## FORJA Cinema — Etapa 2 (anexo V §145–149, §159): direção de personagens. Rosto e pose como
## clipes (avaliáveis em qualquer instante, sem simular), emoção e gesto na fala, objetos de verdade
## (pegar, entregar, soltar pelo ItemSystem), voo de verdade, e as duas entregas da etapa: uma cena
## narrativa e uma demonstração de poder.


func _two(reg: ContentRegistry, a_id: String = "base:entidade.aprendiz", b_id: String = "base:entidade.habitante") -> Dictionary:
	var p := CinemaModel.new_project("Direção")
	CinemaModel.template_scene("vazia", p, [reg.get_def(a_id), reg.get_def(b_id)])
	return p


func test_rosto_e_pose_no_tempo() -> void:
	var reg := make_registry()
	var p := _two(reg)
	var sc: Dictionary = p.cenas[0]
	var a := str(sc.atores[0].id)
	var b := str(sc.atores[1].id)
	var tr := CinemaModel.add_track(sc, "ator")
	CinemaModel.add_clip(tr, {"inicio": 1.0, "duracao": 3.0, "ator": a, "acao": "expressao", "emocao": "medo"})
	CinemaModel.add_clip(tr, {"inicio": 2.0, "duracao": 2.0, "ator": a, "acao": "pose", "pose": "maos_na_cabeca"})
	var dl := CinemaModel.add_track(sc, "dialogo")
	CinemaModel.add_clip(dl, {"inicio": 3.0, "duracao": 3.0, "ator": a, "para": b, "texto": "x", "emocao": "alegria", "gesto": "acenar"})
	eq(CinemaModel.validate(p, reg), PackedStringArray(), "válido")
	eq(CinemaModel.visual_at(sc, 0.5), {}, "antes: nada imposto (o rosto segue o estado)")
	eq(CinemaModel.visual_at(sc, 1.5)[a], {"emocao": "medo"}, "1,5 s: medo")
	eq(CinemaModel.visual_at(sc, 2.5)[a], {"emocao": "medo", "pose": "maos_na_cabeca"}, "2,5 s: medo e mãos na cabeça")
	eq(CinemaModel.visual_at(sc, 3.5)[a], {"emocao": "medo", "pose": "maos_na_cabeca"}, "o clipe explícito vence a fala")
	eq(CinemaModel.visual_at(sc, 4.5)[a], {"emocao": "alegria", "pose": "acenar"}, "depois, a emoção e o gesto da fala")
	check(not CinemaModel.visual_at(sc, 6.5).has(a), "acabou a fala: nada imposto")
	eq(CinemaModel.visual_at(sc, 2.5), CinemaModel.visual_at(sc, 2.5), "avaliável de novo, igual (sem estado)")
	CinemaModel.add_clip(tr, {"inicio": 6.0, "duracao": 1.0, "ator": a, "acao": "pose", "pose": "dancar"})
	check("pose desconhecida" in "\n".join(CinemaModel.validate(p, reg)), "pose que não existe é apontada")


func test_objetos_de_verdade() -> void:
	var reg := make_registry()
	var p := _two(reg)
	var sc: Dictionary = p.cenas[0]
	var a := str(sc.atores[0].id)
	var b := str(sc.atores[1].id)
	var tr := CinemaModel.add_track(sc, "ator")
	CinemaModel.add_clip(tr, {"inicio": 0.5, "duracao": 0.5, "ator": a, "acao": "pegar_item"})
	CinemaModel.add_clip(tr, {"inicio": 1.5, "duracao": 2.5, "ator": a, "acao": "caminhar_ate", "alvo_ator": b, "parar_a": 1.0})
	CinemaModel.add_clip(tr, {"inicio": 4.5, "duracao": 0.5, "ator": a, "acao": "entregar_item", "alvo_ator": b})
	CinemaModel.add_clip(tr, {"inicio": 5.5, "duracao": 0.5, "ator": b, "acao": "soltar_item"})
	CinemaModel.add_clip(tr, {"inicio": 6.5, "duracao": 0.5, "ator": a, "acao": "soltar_item"})
	eq(CinemaModel.validate(p, reg), PackedStringArray(), "válido")
	var pb := CinemaPlayback.new(reg, p, 0)
	pb.reset()
	var ea: EntityState = pb.actors[a]
	var eb: EntityState = pb.actors[b]
	var potion := pb.world.items.create("base:item.pocao_vital", ea.position + Vector3(0.5, 0.3, 0.0))
	check(potion != null, "uma poção perto de quem vai pegar")
	pb.simulate_to(1.2)
	eq(pb.world.items.in_hand(ea), potion, "pegou (o mesmo pegar do jogador)")
	pb.simulate_to(5.2)
	eq(pb.world.items.in_hand(eb), potion, "entregou na mão do outro")
	pb.simulate_to(7.2)
	check(pb.world.items.in_hand(eb) == null and potion.portador == null, "o outro soltou no chão")
	var ends := pb.director.log.filter(func(l: Dictionary) -> bool: return str(l.evento) == "fim")
	var last: Dictionary = ends[-1]
	eq(str(last.acao), "soltar_item", "o último clipe")
	eq(str(last.resultado), "falha", "soltar sem nada na mão: falha registrada (%s)" % last.detalhe)
	pb.dispose()


func test_voo_de_verdade_na_cena() -> void:
	var reg := make_registry()
	var p := _two(reg, "base:entidade.cometa", "base:entidade.aprendiz")
	var sc: Dictionary = p.cenas[0]
	var a := str(sc.atores[0].id)
	var b := str(sc.atores[1].id)
	var tr := CinemaModel.add_track(sc, "ator")
	CinemaModel.add_clip(tr, {"inicio": 0.5, "duracao": 5.0, "ator": a, "acao": "voar_ate", "destino": [0.0, 0.0, -30.0], "altura": 8.0, "parar_a": 1.0})
	CinemaModel.add_clip(tr, {"inicio": 0.5, "duracao": 2.0, "ator": b, "acao": "voar_ate", "destino": [5.0, 0.0, 0.0]})
	var pb := CinemaPlayback.new(reg, p, 0)
	pb.reset()
	pb.simulate_to(6.0)
	var ea: EntityState = pb.actors[a]
	check(ea.flying, "ligou o voo de verdade")
	check(ea.position.distance_to(Vector3(0, 8, -30)) < 3.0, "chegou voando ao destino no ar (%.1f m)" % ea.position.distance_to(Vector3(0, 8, -30)))
	var res := {}
	for l in pb.director.log:
		if str(l.evento) == "fim":
			res[str(l.ator)] = l
	eq(str(res[a].resultado), "sucesso", "voo: sucesso")
	eq(str(res[b].resultado), "falha", "quem não voa: falha")
	check("não voa" in str(res[b].detalhe), "com o motivo (%s)" % res[b].detalhe)
	pb.dispose()


func test_entregas_da_etapa() -> void:
	var reg := make_registry()
	var p := CinemaModel.new_project("Etapa 2")
	var narr := CinemaModel.template_scene("narrativa", p, [reg.get_def("base:entidade.aprendiz"), reg.get_def("base:entidade.habitante")], "cidade")
	var pow := CinemaModel.template_scene("poder", p, [reg.get_def("base:entidade.rajada")], "ruinas")
	eq(CinemaModel.validate(p, reg), PackedStringArray(), "as duas cenas são válidas")
	var pb := CinemaPlayback.new(reg, p, 0)
	pb.reset()
	pb.simulate_to(float(narr.duracao))
	var walk := pb.director.log.filter(func(l: Dictionary) -> bool: return str(l.evento) == "fim" and str(l.acao) == "caminhar_ate")
	eq(walk.size(), 1, "a chegada aconteceu")
	eq(str(walk[0].resultado), "sucesso", "chegou até quem estava com medo")
	var other := str(narr.atores[1].id)
	eq(str(CinemaModel.visual_at(narr, 1.0)[other].get("emocao", "")), "medo", "começa com medo")
	eq(str(CinemaModel.visual_at(narr, 10.0)[other].get("emocao", "")), "alegria", "termina aliviado")
	pb.dispose()
	var pb2 := CinemaPlayback.new(reg, p, 1)
	pb2.reset()
	pb2.simulate_to(float(pow.duracao))
	var powers := pb2.director.log.filter(func(l: Dictionary) -> bool: return str(l.evento) == "fim" and str(l.acao) == "usar_poder")
	check(powers.size() == 2 and powers.all(func(l: Dictionary) -> bool: return str(l.resultado) == "sucesso"), "os dois poderes de verdade (%s)" % str(powers.map(func(l: Dictionary) -> String: return str(l.detalhe))))
	var hero := str(pow.atores[0].id)
	eq(str(CinemaModel.visual_at(pow, 0.5)[hero].get("pose", "")), "heroica", "abre na pose heroica")
	eq(str(CinemaModel.visual_at(pow, 7.0)[hero].get("pose", "")), "punho_erguido", "fecha com o punho erguido")
	pb2.dispose()


func test_pose_no_corpo() -> void:
	var reg := make_registry()
	var w := make_world(reg)
	var e := w.spawn("base:entidade.aprendiz", Vector3.ZERO, 0, "nenhum")
	var root := Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(root)
	var av := ActorVisual.new()
	root.add_child(av)
	av.use_hero = false        # este teste é do corpo leve (de blocos), que hoje aparece de longe
	av.build(e)
	var hip0 := (av.j.quadril as Node3D).position.y
	e.memory.cinema_pose = "sentar"
	for k in 40:
		av._process(1.0 / 30.0)
	check((av.j.quadril as Node3D).position.y < hip0 - 0.4, "sentado: o quadril desce (%.2f → %.2f)" % [hip0, (av.j.quadril as Node3D).position.y])
	check((av.j.coxa_d as Node3D).rotation.x > 1.3, "coxas à frente")
	e.memory.cinema_pose = "apontar"
	for k in 40:
		av._process(1.0 / 30.0)
	near((av.j.ombro_d as Node3D).rotation.x, 1.55, 0.05, "apontando: braço à frente")
	check((av.j.quadril as Node3D).position.y > hip0 - 0.1, "e de pé de novo")
	e.memory.erase("cinema_pose")
	for k in ActorVisual.POSES_CORPO:
		check(CinemaModel.POSES.has(k), "a pose %s está na lista do Cinema" % k)
	for k in CinemaModel.EMOCOES:
		check(ActorVisual.EXPRESSOES.has(k), "a emoção %s existe no rosto" % k)
	root.queue_free()
	w.dispose()
