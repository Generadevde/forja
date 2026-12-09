extends ForjaTest
## FORJA Cinema — Etapa 1 (anexo V): produção como definição da biblioteca, trilhas e clipes
## (edição, encaixe, validação), interpolação, câmera/luz/textos avaliáveis em qualquer ordem,
## direção de atores pelas mesmas intenções do jogador, busca temporal sem repetir lógica,
## elenco congelado e isolamento do cânone.


func _prod(reg: ContentRegistry) -> Dictionary:
	var p := CinemaModel.new_project("Teste do Cinema")
	CinemaModel.template_scene("vazia", p, [reg.get_def("base:entidade.jhon_black"), reg.get_def("base:entidade.vilg_bronze")])
	return p


func test_producao_na_biblioteca() -> void:
	var reg := make_registry()
	var p := _prod(reg)
	eq(DefTypes.validate(p), PackedStringArray(), "a produção é uma definição válida")
	eq(CinemaModel.validate(p, reg), PackedStringArray(), "e um projeto de cinema válido")
	eq(str(p.tipo), "cinematica", "tipo cinematica")
	eq(str(p.origem), "autoral", "sua")
	check(bool(reg.save_def(p).ok), "salva na biblioteca")
	var back := reg.get_def(str(p.id))
	eq(JSON.stringify(back.cenas), JSON.stringify(p.cenas), "volta igual (cenas, trilhas, clipes)")
	check(reg.list("cinematica").any(func(d: Dictionary) -> bool: return str(d.id) == str(p.id)), "listada como cinematográfica")
	var copy := reg.duplicate_def(str(p.id), "Cópia")
	check(not copy.is_empty() and str(copy.id) != str(p.id), "duplicar produção")
	eq(DefTypes.references(p), PackedStringArray(["base:universo.exemplos"]), "só o universo é referência dura (o elenco é congelado)")


func test_validacao_aponta_o_lugar() -> void:
	var reg := make_registry()
	var p := _prod(reg)
	var sc: Dictionary = p.cenas[0]
	var tr := CinemaModel.add_track(sc, "ator")
	CinemaModel.add_clip(tr, {"inicio": 8.0, "duracao": 5.0, "ator": "ninguem", "acao": "voar_alto"})
	var cut := CinemaModel.add_track(sc, "corte")
	CinemaModel.add_clip(cut, {"inicio": 0.0, "duracao": 2.0, "camera": "sem_camera"})
	var e := CinemaModel.validate(p, reg)
	var all := "\n".join(e)
	check("passa do fim da cena" in all, "clipe além do fim")
	check("ator ausente" in all, "ator ausente")
	check("ação desconhecida" in all, "ação desconhecida")
	check("câmera que não existe" in all, "corte para câmera inexistente")
	check(all.contains("cena \"Cena\""), "diz em qual cena")
	p.config.fps = 500
	check("quadros por segundo" in "\n".join(CinemaModel.validate(p, reg)), "fps fora do intervalo")


func test_edicao_de_clipes() -> void:
	var reg := make_registry()
	var p := _prod(reg)
	var sc: Dictionary = p.cenas[0]
	var tr := CinemaModel.add_track(sc, "texto")
	var c := CinemaModel.add_clip(tr, {"inicio": 1.0, "duracao": 4.0, "texto": "Título", "estilo": "titulo"})
	var b := CinemaModel.split_clip(tr, c, 2.5)
	check(not b.is_empty(), "dividir")
	near(float(c.duracao), 1.5, 0.001, "primeira parte")
	near(float(b.inicio), 2.5, 0.001, "segunda começa no corte")
	near(CinemaModel.clip_end(b), 5.0, 0.001, "e termina onde terminava")
	var d := CinemaModel.duplicate_clip(sc, tr, b)
	near(float(d.inicio), 5.0, 0.001, "duplicata logo depois")
	CinemaModel.move_clip(sc, tr, d, 20.0)
	near(CinemaModel.clip_end(d), float(sc.duracao), 0.001, "mover não passa do fim")
	CinemaModel.add_marker(sc, 7.3, "explosão")
	CinemaModel.move_clip(sc, tr, d, 7.2, true)
	near(float(d.inicio), 7.3, 0.001, "encaixa no marcador")
	CinemaModel.resize_clip(sc, tr, c, 0.0)
	check(float(c.duracao) >= 0.05, "duração mínima")
	tr.bloqueada = true
	CinemaModel.move_clip(sc, tr, c, 3.0)
	near(float(c.inicio), 1.0, 0.001, "trilha bloqueada não mexe")
	check(not CinemaModel.remove_clip(tr, c), "nem apaga")
	tr.bloqueada = false
	check(CinemaModel.remove_clip(tr, c), "desbloqueada apaga")
	tr.silenciada = true
	check(not tr in CinemaModel.audible_tracks(sc), "silenciada não toca")
	tr.silenciada = false
	var cam: Dictionary = CinemaModel.tracks_of(sc, "camera")[0]
	cam.isolada = true
	eq(CinemaModel.audible_tracks(sc), [cam], "isolar deixa só ela")


func test_interpolacao_e_camera() -> void:
	eq(CinemaTimeline.curve(0.5, "constante"), 0.0, "constante segura o valor")
	near(CinemaTimeline.curve(0.5, "linear"), 0.5, 0.0001, "linear")
	near(CinemaTimeline.curve(0.5, "suave"), 0.5, 0.0001, "suave no meio")
	check(CinemaTimeline.curve(0.25, "entrada") < 0.25 and CinemaTimeline.curve(0.25, "saida") > 0.25, "entrada devagar, saída rápida")
	near(CinemaTimeline.curve(1.0, "entrada_saida"), 1.0, 0.0001, "termina em 1")
	var reg := make_registry()
	var p := _prod(reg)
	var sc: Dictionary = p.cenas[0]
	var cam: Dictionary = CinemaModel.tracks_of(sc, "camera")[0]
	CinemaModel.add_key(cam, {"t": 4.0, "pos": [10.0, 2.2, 7.0], "alvo": [0.0, 1.1, 0.0], "fov": 30.0, "interp": "linear"})
	CinemaModel.add_key(cam, {"t": 0.0, "pos": [0.0, 2.2, 7.0], "alvo": [0.0, 1.1, 0.0], "fov": 50.0, "interp": "linear"})
	eq((cam.chaves as Array).size(), 2, "chave no mesmo instante substitui")
	var none := func(_a: String) -> Dictionary: return {}
	var mid := CinemaTimeline.camera_at(sc, 2.0, none)
	near((mid.pos as Vector3).x, 5.0, 0.001, "posição no meio")
	near(float(mid.fov), 40.0, 0.001, "fov no meio")
	near((CinemaTimeline.camera_at(sc, 9.0, none).pos as Vector3).x, 10.0, 0.001, "depois da última chave fica nela")
	# Mesma resposta em qualquer ordem de busca.
	var a := JSON.stringify(CinemaTimeline.camera_at(sc, 3.1, none))
	CinemaTimeline.camera_at(sc, 0.4, none)
	eq(JSON.stringify(CinemaTimeline.camera_at(sc, 3.1, none)), a, "avaliável em qualquer ordem")
	# Cortes escolhem a câmera.
	var cam2 := CinemaModel.add_track(sc, "camera", "Outra")
	CinemaModel.add_key(cam2, {"t": 0.0, "pos": [-9.0, 3.0, 0.0], "alvo": [0, 1, 0], "fov": 60.0})
	var cut := CinemaModel.add_track(sc, "corte")
	CinemaModel.add_clip(cut, {"inicio": 5.0, "duracao": 2.0, "camera": cam2.id})
	eq(str(CinemaTimeline.camera_at(sc, 6.0, none).camera), str(cam2.id), "no corte, a outra câmera")
	eq(str(CinemaTimeline.camera_at(sc, 7.5, none).camera), str(cam.id), "fora do corte, a primeira")
	# Câmera que mira um ator usa a posição dele naquele instante.
	var aid := str(sc.atores[0].id)
	CinemaModel.add_key(cam2, {"t": 0.0, "pos": [-9.0, 3.0, 0.0], "alvo_ator": aid, "altura_alvo": 0.5, "fov": 60.0})
	var at := func(x: String) -> Dictionary: return {"pos": Vector3(3, 0, 4), "altura": 2.0} if x == aid else {}
	eq(CinemaTimeline.camera_at(sc, 6.0, at).alvo, Vector3(3, 1, 4), "mira o ator (meia altura)")


func test_enquadramento_le_o_tamanho() -> void:
	var small := CinemaModel.frame_key("close", Vector3.ZERO, 1.8, 0.0, 0.0)
	var giant := CinemaModel.frame_key("close", Vector3.ZERO, 9.0, 0.0, 0.0)
	var ds := CinemaTimeline.v3(small.pos).distance_to(CinemaTimeline.v3(small.alvo))
	var dg := CinemaTimeline.v3(giant.pos).distance_to(CinemaTimeline.v3(giant.alvo))
	near(dg / ds, 5.0, 0.01, "gigante: close cinco vezes mais longe")
	check(CinemaTimeline.v3(giant.alvo).y > 7.0, "mira o alto do corpo do gigante, não 1,6 m")
	var front := CinemaModel.frame_key("medio", Vector3.ZERO, 1.8, 0.0, 0.0)
	check(CinemaTimeline.v3(front.pos).z < 0.0, "de frente (o ator olha para -z)")
	var up := CinemaModel.frame_key("contra_plongee", Vector3.ZERO, 1.8, 0.0, 0.0)
	check(CinemaTimeline.v3(up.pos).y < CinemaTimeline.v3(up.alvo).y, "contra-plongée: câmera abaixo do alvo")


func test_textos_falas_e_legendas() -> void:
	var reg := make_registry()
	var p := CinemaModel.new_project("Conversa")
	var sc := CinemaModel.template_scene("conversa", p, [reg.get_def("base:entidade.jhon_black"), reg.get_def("base:entidade.vilg_bronze")])
	eq(CinemaModel.validate(p, reg), PackedStringArray(), "assistente de conversa gera cena válida")
	var falas: Array = CinemaModel.tracks_of(sc, "dialogo")[0].clipes
	check(falas.all(func(c: Dictionary) -> bool: return str(c.texto).is_empty() and bool(c.provisorio)), "falas vazias e marcadas: nada de diálogo inventado")
	var ts := CinemaTimeline.texts_at(sc, 4.0)
	eq(ts.size(), 1, "uma fala em 4 s")
	eq(str(ts[0].texto), "(escreva a fala)", "lugar para escrever")
	eq(str(ts[0].quem), "Jhon Black", "quem fala")
	falas[0].texto = "Linha escrita pelo autor."
	var srt := CinemaTimeline.to_srt(sc)
	check(srt.begins_with("1\n00:00:03,200 --> 00:00:05,800\nJhon Black: Linha escrita pelo autor."), "SRT: %s" % srt.substr(0, 80))
	check(not "escreva" in srt, "fala vazia não vai para a legenda")
	near(float(CinemaTimeline.texts_at(sc, 3.25)[0].alpha), 0.0 + (3.25 - 3.2) / 0.35, 0.01, "entra com fade")


func test_direcao_caminhar_e_virar() -> void:
	var reg := make_registry()
	var p := _prod(reg)
	var sc: Dictionary = p.cenas[0]
	var a0 := str(sc.atores[0].id)
	var a1 := str(sc.atores[1].id)
	var tr := CinemaModel.add_track(sc, "ator")
	CinemaModel.add_clip(tr, {"inicio": 0.5, "duracao": 4.5, "ator": a0, "acao": "caminhar_ate", "destino": [-1.0, 0.0, 5.0]})
	CinemaModel.add_clip(tr, {"inicio": 5.0, "duracao": 1.5, "ator": a0, "acao": "virar_para", "alvo_ator": a1})
	CinemaModel.add_clip(tr, {"inicio": 6.5, "duracao": 0.8, "ator": a1, "acao": "correr_ate", "destino": [30.0, 0.0, -30.0]})
	var pb := CinemaPlayback.new(reg, p, 0)
	pb.reset()
	var e0: EntityState = pb.actors[a0]
	var e1: EntityState = pb.actors[a1]
	check(e0 != null and e1 != null, "atores no mundo de laboratório")
	eq(e0.controller, "cinema", "controlados pelo diretor")
	pb.simulate_to(2.0)
	var v := Vector2(e0.velocity.x, e0.velocity.z).length()
	check(v > 1.0 and v < 2.2, "caminha no passo de caminhada (%.2f m/s)" % v)
	pb.simulate_to(5.0)
	check(Vector2(e0.position.x + 1.0, e0.position.z - 5.0).length() < 0.8, "chegou ao destino")
	pb.simulate_to(6.5)
	var to1 := Vector3(e1.position.x - e0.position.x, 0, e1.position.z - e0.position.z).normalized()
	check(Vector3(e0.facing.x, 0, e0.facing.z).normalized().dot(to1) > 0.95, "virou para o outro")
	pb.simulate_to(7.5)
	var ends := pb.director.log.filter(func(l: Dictionary) -> bool: return str(l.evento) == "fim")
	eq(ends.size(), 3, "três clipes terminaram, cada um uma vez")
	eq(str(ends[0].resultado), "sucesso", "caminhada: sucesso")
	eq(str(ends[2].resultado), "falha", "corrida curta demais: falha registrada (%s)" % ends[2].get("detalhe", ""))
	check("não chegou" in str(ends[2].detalhe), "com o motivo")
	pb.dispose()


func test_busca_temporal_nao_repete_logica() -> void:
	var reg := make_registry()
	var p := CinemaModel.new_project("Poder")
	var sc := CinemaModel.template_scene("poder", p, [reg.get_def("base:entidade.jhon_black")])
	var aid := str(sc.atores[0].id)
	var pb := CinemaPlayback.new(reg, p, 0)
	pb.reset()
	var e: EntityState = pb.actors[aid]
	var en0 := e.props.num("energia")
	pb.simulate_to(3.4)
	var en1 := e.props.num("energia")
	check(en1 < en0 - 1.0, "o poder de verdade gastou energia (%.0f → %.0f)" % [en0, en1])
	var starts := pb.director.log.filter(func(l: Dictionary) -> bool: return str(l.evento) == "inicio").size()
	var pos_a := e.position
	var samples_n := pb.samples.size()
	# Arrastar o cursor para trás num trecho já simulado: só poses, nenhuma lógica.
	var pose := pb.pose_at(1.0)
	check(pose.has(aid), "pose amostrada em 1 s")
	eq(pb.director.log.filter(func(l: Dictionary) -> bool: return str(l.evento) == "inicio").size(), starts, "olhar o passado não dispara nada")
	near(e.props.num("energia"), en1, 0.001, "nem gasta energia")
	eq(pb.samples.size(), samples_n, "nem simula")
	# Ir para trás de verdade: remonta do começo (mundo novo) e chega ao mesmo lugar.
	var old_world := pb.world
	pb.simulate_to(1.0)
	check(pb.world != old_world, "mundo remontado (o antigo é descartado)")
	var e2: EntityState = pb.actors[aid]
	near(e2.props.num("energia"), en0, 0.5, "antes do poder, energia cheia")
	pb.simulate_to(3.4)
	eq(pb.director.log.filter(func(l: Dictionary) -> bool: return str(l.evento) == "inicio").size(), starts, "cada clipe começou uma vez neste mundo")
	near(e2.props.num("energia"), en1, 0.5, "mesmo gasto de energia")
	check(e2.position.distance_to(pos_a) < 0.05, "mesma posição (cena dirigida é reprodutível)")
	pb.dispose()


func test_poder_e_troca_de_controle() -> void:
	var reg := make_registry()
	var p := CinemaModel.new_project("Batalha")
	var sc := CinemaModel.template_scene("batalha", p, [reg.get_def("base:entidade.jhon_black"), reg.get_def("base:entidade.vilg_bronze")])
	eq(CinemaModel.validate(p, reg), PackedStringArray(), "assistente de batalha válido")
	var tr: Dictionary = CinemaModel.tracks_of(sc, "ator")[0]
	var aid := str(sc.atores[0].id)
	# O diretor reassume aos 12 s: a IA larga, o estado fica.
	(tr.clipes[0] as Dictionary).duracao = 10.0
	var pb := CinemaPlayback.new(reg, p, 0)
	pb.reset()
	var e: EntityState = pb.actors[aid]
	pb.simulate_to(1.0)
	eq(e.controller, "cinema", "antes do clipe de IA, diretor")
	pb.simulate_to(6.0)
	eq(e.controller, "ia", "durante o clipe, a IA de combate de verdade")
	pb.simulate_to(11.9)
	var hp_ia := e.props.num("integridade")
	var pos_ia := e.position
	pb.simulate_to(12.1)
	eq(e.controller, "cinema", "depois, o diretor reassume")
	near(e.props.num("integridade"), hp_ia, 60.0, "a integridade continua a da luta (não reinicia)")
	check(e.position.distance_to(pos_ia) < 4.0, "e a posição também")
	pb.dispose()


func test_desaparecer_e_poder_que_nao_existe() -> void:
	var reg := make_registry()
	var p := CinemaModel.new_project("Sem poder")
	var sc := CinemaModel.template_scene("vazia", p, [reg.get_def("base:entidade.jhon_black"), reg.get_def("base:entidade.habitante")])
	var aid := str(sc.atores[0].id)
	var civ := str(sc.atores[1].id)
	var tr := CinemaModel.add_track(sc, "ator")
	CinemaModel.add_clip(tr, {"inicio": 0.2, "duracao": 1.0, "ator": aid, "acao": "usar_poder", "aplicacao": 0, "segurar": 0.5})
	CinemaModel.add_clip(tr, {"inicio": 0.2, "duracao": 1.0, "ator": civ, "acao": "usar_poder", "aplicacao": 0, "segurar": 0.5})
	CinemaModel.add_clip(tr, {"inicio": 2.0, "duracao": 1.0, "ator": aid, "acao": "desaparecer"})
	var pb := CinemaPlayback.new(reg, p, 0)
	pb.reset()
	pb.simulate_to(2.5)
	var fim: Array = pb.director.log.filter(func(l: Dictionary) -> bool: return str(l.evento) == "fim" and str(l.acao) == "usar_poder")
	eq(fim.size(), 2, "os dois terminaram")
	var by := {}
	for l in fim:
		by[str(l.ator)] = l
	eq(str(by[aid].resultado), "sucesso", "Jhon manifesta (%s)" % by[aid].detalhe)
	eq(str(by[civ].resultado), "falha", "quem não tem poder não manifesta nada (regra real, sem trapaça)")
	eq(str(by[civ].detalhe), "o personagem não tem poder", "com o motivo")
	check(bool(pb.pose_at(2.4)[aid][9] > 0.5), "oculto durante o clipe de desaparecer")
	pb.simulate_to(3.5)
	check(bool(pb.pose_at(3.4)[aid][9] < 0.5), "volta a aparecer")
	pb.dispose()


func test_elenco_congelado_e_canone_intocado() -> void:
	var reg := make_registry()
	var jhon := reg.get_def("base:entidade.jhon_black").duplicate(true)
	jhon.id = ForjaUUID.v4()
	jhon.nome = "Jhon de teste"
	jhon.origem = "teste"
	check(bool(reg.save_def(jhon).ok), "personagem do usuário")
	var p := CinemaModel.new_project("Congelado")
	var sc := CinemaModel.template_scene("vazia", p, [reg.get_def(str(jhon.id))])
	var aid := str(sc.atores[0].id)
	var before := JSON.stringify(reg.get_def(str(jhon.id)))
	var h0 := float(reg.get_def(str(jhon.id)).corpo.altura)
	# Muda o personagem na biblioteca depois.
	var changed := reg.get_def(str(jhon.id)).duplicate(true)
	changed.corpo.altura = h0 + 1.0
	check(bool(reg.save_def(changed).ok), "personagem mudou na biblioteca")
	var pb := CinemaPlayback.new(reg, p, 0)
	pb.reset()
	near((pb.actors[aid] as EntityState).height, h0, 0.001, "o filme usa a versão congelada")
	eq(CinemaModel.outdated_cast(p, reg).size(), 1, "e avisa que há versão nova")
	check(CinemaModel.refresh_cast(p, reg, str(jhon.id)), "atualizar só quando pedido")
	pb.reset()
	near((pb.actors[aid] as EntityState).height, h0 + 1.0, 0.001, "agora com a nova")
	# Nada do que acontece na cena volta para a biblioteca.
	pb.simulate_to(3.0)
	(pb.actors[aid] as EntityState).props.set_base("integridade", 1.0)
	pb.dispose()
	eq(float(reg.get_def(str(jhon.id)).corpo.altura), h0 + 1.0, "biblioteca só muda pelo que você salvou")
	check(before != JSON.stringify(reg.get_def(str(jhon.id))), "(controle: a mudança foi a sua)")


func test_avi_inspecionado() -> void:
	# AVI mínimo (cabeçalho RIFF/avih/strh/strf) com 3 quadros MJPEG falsos: o leitor confere
	# quadros, tamanho e taxa sem precisar renderizar aqui.
	var path := "user://teste_cinema_min.avi"
	eq(CinemaExport.write_test_avi(path, 3, 320, 180, 24), OK, "AVI de teste gravado")
	var info := CinemaExport.inspect_avi(path)
	check(info.ok, "lido: %s" % info.get("erro", ""))
	eq(int(info.quadros), 3, "3 quadros")
	eq(int(info.largura), 320, "largura")
	eq(int(info.altura), 180, "altura")
	near(float(info.fps), 24.0, 0.01, "24 fps")
	var bad := CinemaExport.inspect_avi("user://nao_existe.avi")
	check(not bool(bad.ok), "arquivo ausente: erro honesto")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_palco_mostra_e_busca_sem_erros() -> void:
	# O palco de verdade (cenário, visuais, efeitos, câmera, textos) num nó da árvore.
	var reg := make_registry()
	var p := CinemaModel.new_project("Palco")
	var sc := CinemaModel.template_scene("poder", p, [reg.get_def("base:entidade.jhon_black")])
	var stage := CinemaStage.new()
	stage.effects = false          # o harness roda antes da árvore estar pronta (efeitos precisam dela)
	tree.root.add_child(stage)
	stage.setup(reg)
	stage.load_scene(p, 0)
	eq(stage._visuals.size(), stage.playback.world.entities.size(), "um visual por corpo")
	for i in 90:
		stage.advance(1.0 / 30.0)
	near(stage.time(), 3.0, 0.02, "3 s de reprodução em 90 quadros de 1/30")
	var cam_at_3 := stage.cam.position
	stage.scrub(1.0)
	near(stage.time(), 1.0, 0.001, "voltou o cursor")
	check(not stage.effects_visible(), "na amostra, efeitos escondidos (nada roda)")
	stage.scrub(3.0)
	check(stage.cam.position.distance_to(cam_at_3) < 0.01, "câmera no mesmo lugar no mesmo instante")
	stage.prepare_live()
	check(stage.effects_visible(), "ao reproduzir, efeitos de volta")
	near(stage.playback.t, 3.0, 0.02, "estado de verdade refeito até o cursor")
	var title := false
	for i in 30:
		stage.advance(1.0 / 30.0)
	stage.scrub(1.0)
	title = (stage._texts.local as Label).visible
	check(title, "texto de local visível em 1 s")
	stage.queue_free()
