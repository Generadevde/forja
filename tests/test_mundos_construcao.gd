extends ForjaTest
## Etapa 9, CN-01 a CN-03 (fatia M5a dos mundos): peças de construção, obras gravadas por cima da
## semente, repetir em linha e preencher área, plantas prontas e plantas do jogador.

const ROOT := "user://teste_mundos_construcao"
const SEED := 4242
const PLANTAS := "user://teste_mundos_construcao/plantas.json"


func _store(id: String) -> WorldStore:
	var s := WorldStore.open(id, ROOT, SEED, "epico", "planeta")
	s.save_meta()
	return s


func _land(t: PlanetTerrain) -> PackedFloat64Array:
	return t.find_spawn(t.start_direction()).direction(t.spec)


## As dez peças do pedido existem, com geometria e caixas de colisão.
func test_construcao_pecas_do_pedido() -> void:
	var defs := WorldBuilds.pieces_def()
	for t in ["parede", "piso", "telhado", "porta", "janela", "escada", "coluna", "cerca", "cubo", "rampa"]:
		check(defs.has(t), "peça %s existe" % t)
		var boxes := WorldBuilds.piece_boxes(WorldBuilds.make_piece(t, Vector3.ZERO))
		check(boxes.size() >= 1, "%s tem caixa(s) de colisão (%d)" % [t, boxes.size()])
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		BuildView.append_piece(st, WorldBuilds.make_piece(t, Vector3.ZERO))
		check(st.commit().get_surface_count() == 1, "%s tem malha" % t)
	# A porta tem passagem: um raio na altura do peito pelo meio não bate; pela lateral bate.
	var door := WorldBuilds.make_piece("porta", Vector3.ZERO)
	var o := {"id": "x", "pecas": [door]}
	check(WorldBuilds.pick(o, Vector3(0, 1.2, -3), Vector3(0, 0, 1)).is_empty(), "pela porta se passa")
	check(not WorldBuilds.pick(o, Vector3(1.4, 1.2, -3), Vector3(0, 0, 1)).is_empty(), "pela parede ao lado, não")
	var o2 := {"id": "y", "pecas": [WorldBuilds.make_piece("janela", Vector3.ZERO)]}
	check(not WorldBuilds.pick(o2, Vector3(0, 1.2, -3), Vector3(0, 0, 1)).is_empty(), "a janela tem vidro: o raio bate")
	# Girar, escalar e espelhar mudam as caixas.
	var w := WorldBuilds.make_piece("parede", Vector3(2, 0, 0), 90.0, Vector3(1, 2, 1))
	var bx: Array = WorldBuilds.piece_boxes(w)[0]
	var xf: Transform3D = bx[0]
	near((xf * Vector3(bx[1].x, 0, 0)).z, -2.0, 0.01, "girada 90°: o comprimento vai para o eixo z")
	near((xf * Vector3(0, bx[1].y, 0)).y - xf.origin.y, 3.0, 0.01, "escala 2 em altura: metade da altura = 3 m")
	var m := WorldBuilds.make_piece("escada", Vector3.ZERO, 0.0, Vector3.ONE, true)
	check(WorldBuilds.piece_transform(m).basis.determinant() < 0.0, "espelhada")


## CN-01: obra por cima da semente, peças postas e tiradas, gravada e reaberta; mira acha a peça.
func test_construcao_obra_gravada_e_mira() -> void:
	wipe(ROOT)
	var s := _store("teste:c_obra")
	var t := s.planet
	var c := _land(t)
	var b := s.builds()
	check(b.is_empty(), "mundo novo sem obras")
	var o := b.new_obra(c, t.height_dir(c), "Minha casa")
	eq(b.add_piece(o, WorldBuilds.make_piece("piso", Vector3.ZERO)), 0, "piso")
	b.add_piece(o, WorldBuilds.make_piece("parede", Vector3(0, 0.2, -2)))
	b.add_piece(o, WorldBuilds.make_piece("porta", Vector3(0, 0.2, 2)))
	eq(b.add_piece(o, WorldBuilds.make_piece("inventada", Vector3.ZERO)), -1, "peça desconhecida é recusada")
	eq(s.save_builds(), OK, "grava")
	check(not s.can_resize(), "mundo com obra conta como mexido")
	var s2 := WorldStore.open("teste:c_obra", ROOT)
	var b2 := s2.builds()
	eq(b2.obras.size(), 1, "a obra continua ao reabrir")
	var o2: Dictionary = b2.obras[0]
	eq(str(o2.nome), "Minha casa", "com o nome")
	eq((o2.pecas as Array).size(), 3, "e as três peças")
	check(b2.obra_near(c).size() > 0 and b2.obra_near(PlanetMath.normalized(LocalFrame.at_global(t.spec, c).to_global(Vector3(500, 0, 0)))).is_empty(), "obra perto se acha; longe, não")
	# Mira: de cima para baixo no meio acerta o piso; na parede de trás, a parede.
	var hit := WorldBuilds.pick(o2, Vector3(0, 10, 0), Vector3(0, -1, 0))
	eq(int(hit.get("indice", -1)), 0, "de cima, o piso")
	var hit2 := WorldBuilds.pick(o2, Vector3(0, 1.5, 0), Vector3(0, 0, -1))
	eq(int(hit2.get("indice", -1)), 1, "para trás, a parede")
	near(float(hit2.dist), 2.0 - 0.15, 0.01, "na distância certa")
	# Tirar peças; obra vazia some.
	check(b2.remove_piece(o2, 1), "tira a parede")
	eq((o2.pecas as Array).size(), 2, "sobram duas")
	b2.remove_piece(o2, 0)
	b2.remove_piece(o2, 0)
	eq(b2.obras.size(), 0, "obra sem peças some")
	# Desenho e corpo: uma caixa por parte, cada uma sabe de que peça é.
	var o3 := b2.new_obra(c, t.height_dir(c))
	b2.add_piece(o3, WorldBuilds.make_piece("porta", Vector3.ZERO))
	var body := BuildView.obra_body(o3)
	eq(body.get_child_count(), WorldBuilds.piece_boxes(o3.pecas[0]).size(), "uma forma de colisão por parte da peça")
	eq(str(body.get_child(0).get_meta("obra")), str(o3.id), "a forma sabe a obra")
	body.free()
	o3.modo = "decorativa"
	check(BuildView.obra_mesh(o3) != null, "decorativa tem malha")


## CN-01: repetir em linha e preencher área.
func test_construcao_linha_e_area() -> void:
	var line := WorldBuilds.line_positions("parede", Vector3.ZERO, Vector3(16, 0, 0.3), 0.0, Vector3.ONE)
	eq(line.size(), 5, "16 m de parede de 4 m: cinco peças (0, 4, 8, 12, 16)")
	near((line[4] as Vector3).x, 16.0, 0.2, "a última na ponta")
	var line2 := WorldBuilds.line_positions("cerca", Vector3.ZERO, Vector3(0, 0, 12), 90.0, Vector3.ONE)
	eq(line2.size(), 6, "cerca de 2,4 m em 12 m: seis")
	var lg := WorldBuilds.line_giro(Vector3.ZERO, Vector3(0, 0, 12))
	var ax := WorldBuilds.piece_transform(WorldBuilds.make_piece("cerca", Vector3.ZERO, lg)).basis.x
	near(absf(ax.z), 1.0, 0.001, "arrastada, a cerca deita ao longo da linha (emendada, não atravessada)")
	eq(WorldBuilds.line_giro(Vector3.ZERO, Vector3(0.2, 0, 0), 45.0), 45.0, "sem arrasto, fica o giro escolhido")
	var area := WorldBuilds.fill_positions("piso", Vector3.ZERO, Vector3(8, 0, -12), Vector3.ONE)
	eq(area.size(), 3 * 4, "piso 4×4 em 8 × 12 m: 3 × 4 peças")
	check(area.all(func(p: Vector3) -> bool: return p.x >= -0.01 and p.x <= 8.01 and p.z <= 0.01 and p.z >= -12.01), "todas dentro do retângulo")
	check(WorldBuilds.fill_positions("cubo", Vector3.ZERO, Vector3(500, 0, 500), Vector3.ONE).size() <= 1600, "área enorme tem limite")


## CN-03: plantas prontas da FORJA (casa, torre, muralha, ponte, templo, taverna) e plantas suas.
func test_construcao_plantas() -> void:
	wipe(ROOT)
	var s := _store("teste:c_plantas")
	var t := s.planet
	var c := _land(t)
	var b := s.builds()
	b.user_plants_path = PLANTAS
	var bps := b.blueprints()
	for id in ["casa_de_pedra", "torre_de_vigia", "muralha", "ponte", "templo", "taverna"]:
		check(bps.has(id) and (bps[id].pecas as Array).size() >= 4, "planta %s com peças" % id)
		for p in bps[id].pecas:
			check(WorldBuilds.pieces_def().has(str(p.tipo)), "%s usa peça que existe (%s)" % [id, str(p.tipo)])
			if not WorldBuilds.pieces_def().has(str(p.tipo)):
				break
	var o := b.place_blueprint(bps.casa_de_pedra, c, t.height_dir(c), 90.0)
	eq((o.pecas as Array).size(), (bps.casa_de_pedra.pecas as Array).size(), "a casa inteira de uma vez")
	eq(str(o.funcao), "casa", "com a função da planta")
	eq(str(o.modo), "habitavel", "e o modo")
	var wall0: Dictionary = bps.casa_de_pedra.pecas[1]
	var placed: Dictionary = o.pecas[1]
	near(float(placed.giro), float(wall0.get("giro", 0.0)) + 90.0, 0.001, "girada 90°")
	near(float(placed.pos[0]), float(wall0.pos[2]), 0.01, "posição girada junto (giro de 90°: x' = z)")
	# Planta sua.
	var o2 := b.new_obra(c, t.height_dir(c), "Barraca")
	b.add_piece(o2, WorldBuilds.make_piece("piso", Vector3.ZERO))
	b.add_piece(o2, WorldBuilds.make_piece("telhado", Vector3(0, 2.5, 0)))
	var id := b.save_blueprint(o2, "Barraca do Rio")
	check(b.blueprints().has(id), "a planta nova aparece na lista")
	eq((b.blueprints()[id].pecas as Array).size(), 2, "com as duas peças")
	var o3 := b.place_blueprint(b.blueprints()[id], PlanetMath.normalized(LocalFrame.at_global(t.spec, c).to_global(Vector3(60, 0, 0))), t.height_dir(c))
	eq((o3.pecas as Array).size(), 2, "e se põe em outro lugar")
	s.save_builds()
	eq(WorldStore.open("teste:c_plantas", ROOT).builds().obras.size(), 3, "três obras gravadas")


## Arquivos que o jogador edita (perfis, plantas) são JSON simples: quem lê sem cabeçalho consegue
## (antes o perfil guardado na Forja de Mundos não era lido pela biblioteca — erro achado aqui).
func test_construcao_arquivos_do_jogador_sao_json_simples() -> void:
	wipe(ROOT)
	var path := ROOT.path_join("perfis.json")
	eq(AtomicFile.write_plain_json(path, {"mundos": {"perfis": {"meu_teste": {"nome": "Teste"}}}}), OK, "grava")
	var r := AtomicFile.read_plain_json(path)
	check(bool(r.ok) and str(r.data.mundos.perfis.meu_teste.nome) == "Teste", "quem lê JSON simples lê (%s)" % str(r.get("erro", "")))
	check(not FileAccess.file_exists(path + ".tmp"), "sem temporário sobrando")
	var b := WorldBuilds.new()
	b.user_plants_path = PLANTAS
	var id := b.save_blueprint({"modo": "fisica", "funcao": "", "pecas": [WorldBuilds.make_piece("cubo", Vector3.ZERO)]}, "Bloco")
	check(bool(AtomicFile.read_plain_json(PLANTAS).ok), "planta do jogador em JSON simples")
	check(b.blueprints().has(id), "e volta na lista")


## O modo criador constrói: peça solta, linha arrastada, planta, tirar peça, modo da obra; tudo
## desfaz e refaz, grava e aparece no desenho (com colisão quando a obra é física).
func test_construcao_no_modo_criador() -> void:
	wipe(ROOT)
	var s := _store("teste:cn_criador")
	var t := s.planet
	var c := _land(t)
	var fr := LocalFrame.at_global(t.spec, c, t.height_dir(c))
	var gs := GDScript.new()
	gs.source_code = "extends Node\nvar store\nvar terrain\nvar frame\nvar build_view\nvar hud\nvar world\nvar player\n"
	eq(gs.reload(), OK, "planeta de mentira para o teste")
	var pm: Node = gs.new()
	pm.set("store", s)
	pm.set("terrain", t)
	pm.set("frame", fr)
	var bv := BuildView.new()
	bv.setup(t, fr, s.builds())
	pm.set("build_view", bv)
	var ui := CanvasLayer.new()
	var cm := CreatorMode.new()
	cm.setup(pm, ui)
	cm.set_active(true, null)
	cm.set_toolset("construir")
	check(cm.building(), "Tab leva às ferramentas de construir")
	var start := {"cf": LocalFrame.at_global(t.spec, c, t.height_dir(c)), "pos": Vector3.ZERO, "obra": "", "dir": c}
	# Uma parede solta.
	cm.b_piece = 0
	eq(cm.place_from(start, Vector3.ZERO, false), 1, "um clique, uma parede")
	var b := s.builds()
	eq(b.obras.size(), 1, "virou uma obra")
	var oid := str(b.obras[0].id)
	# Arrastar 12 m de cerca na mesma obra.
	cm.b_piece = 7
	var start2 := start.duplicate()
	start2.obra = oid
	start2.pos = Vector3(0, 0, 6)
	check(cm.place_from(start2, Vector3(12, 0, 6), false) >= 3, "arrastar repete a cerca em linha")
	var n_line := (b.get_obra(oid).pecas as Array).size()
	# Ctrl+arrastar: um piso em área.
	cm.b_piece = 1
	var start3 := start2.duplicate()
	start3.pos = Vector3(0, 0, -12)
	eq(cm.place_from(start3, Vector3(8, 0, -4), true), 9, "área 8×8 de piso de 4 m: 3×3 peças")
	var n_area := (b.get_obra(oid).pecas as Array).size()
	eq(n_area, n_line + 9, "tudo na mesma obra")
	# Uma planta longe: obra nova.
	cm.b_planta = "casa_de_pedra"
	var far := PlanetMath.normalized(LocalFrame.at_global(t.spec, c).to_global(Vector3(150, 0, 0)))
	var start4 := {"cf": LocalFrame.at_global(t.spec, far, t.height_dir(far)), "pos": Vector3.ZERO, "obra": "", "dir": far}
	check(cm.place_from(start4, Vector3.ZERO, false) >= 5, "a planta põe a casa inteira")
	eq(b.obras.size(), 2, "casa longe é outra obra")
	var house: Dictionary = b.obras[1]
	eq(str(house.modo), "habitavel", "a casa vem habitável")
	# O desenho tem as duas obras, com colisão.
	bv.update(fr.to_local(PlanetMath.scale(c, t.spec.radius() + t.height_dir(c))), 0.1)
	bv.flush(Vector3.ZERO)
	eq(bv.built_count(), 2, "as duas obras foram desenhadas")
	eq(bv.body_count(), 2, "obras físicas e habitáveis têm colisão")
	# Tirar uma peça; desfazer devolve.
	check(cm.remove_piece(oid, 0), "tira a primeira parede")
	eq((b.get_obra(oid).pecas as Array).size(), n_area - 1, "uma peça a menos")
	eq(cm.history.undo(), "Tirar peça", "desfazer")
	eq((b.get_obra(oid).pecas as Array).size(), n_area, "a peça voltou")
	# Desfazer a casa; refazer.
	cm.history.undo()
	cm.history.undo()
	cm.history.undo()
	cm.history.undo()
	eq(b.obras.size(), 0, "desfazendo tudo, nada sobra")
	cm.history.redo()
	cm.history.redo()
	cm.history.redo()
	cm.history.redo()
	eq(b.obras.size(), 2, "refazendo, as duas obras voltam")
	# O modo da obra: decorativa não tem colisão.
	cm._b_last = {"obra": str(b.obras[1].id)}
	cm._cycle_obra(true)
	eq(str(b.get_obra(str(b.obras[1].id)).modo), "decorativa", "H troca habitável → decorativa")
	bv.flush(Vector3.ZERO)
	eq(bv.body_count(), 1, "obra decorativa não bloqueia")
	# Tudo gravado: reabrindo o mundo, as obras estão lá e o mundo não troca de geografia.
	var s2 := WorldStore.open("teste:cn_criador", ROOT)
	eq(s2.builds().obras.size(), 2, "reabrindo, as obras continuam")
	eq((s2.builds().get_obra(oid).pecas as Array).size(), n_area, "com todas as peças")
	check(not s2.can_resize(), "mundo com construções não troca de geografia")
	cm.set_active(false, null)
	cm.free()
	bv.free()
	ui.free()
	pm.free()


func _fake_pm(s: WorldStore, c: PackedFloat64Array) -> Dictionary:
	var t := s.planet
	var fr := LocalFrame.at_global(t.spec, c, t.height_dir(c))
	var gs := GDScript.new()
	gs.source_code = "extends Node\nvar store\nvar terrain\nvar frame\nvar build_view\nvar hud\nvar world\nvar player\n"
	gs.reload()
	var pm: Node = gs.new()
	pm.set("store", s)
	pm.set("terrain", t)
	pm.set("frame", fr)
	var bv := BuildView.new()
	bv.setup(t, fr, s.builds())
	pm.set("build_view", bv)
	var ui := CanvasLayer.new()
	var cm := CreatorMode.new()
	cm.setup(pm, ui)
	cm.set_active(true, null)
	cm.set_toolset("construir")
	return {"pm": pm, "bv": bv, "ui": ui, "cm": cm, "fr": fr}


func _free_pm(k: Dictionary) -> void:
	(k.cm as CreatorMode).set_active(false, null)
	(k.cm as Node).free()
	(k.bv as Node).free()
	(k.ui as Node).free()
	(k.pm as Node).free()


func _gpos(b: WorldBuilds, o: Dictionary, i: int) -> PackedFloat64Array:
	return b.frame_of(o).to_global(WorldBuilds._v3(o.pecas[i].pos))


## CN-02: escolher várias peças, copiar, mover, apagar, agrupar, alinhar, trocar material e pintar.
func test_construcao_escolher_copiar_mover() -> void:
	wipe(ROOT)
	var s := _store("teste:cn_sel")
	var t := s.planet
	var c := _land(t)
	var b := s.builds()
	var o := b.new_obra(c, t.height_dir(c))
	for x in [0.0, 4.0, 8.0]:
		b.add_piece(o, WorldBuilds.make_piece("parede", Vector3(x, 0, 0)))
	var clip := b.copy_pieces([{"obra": o.id, "i": 0}, {"obra": o.id, "i": 2}])
	eq(clip.size(), 2, "copiou duas")
	near(float(clip[0].pos[0]), -4.0, 0.001, "posições relativas ao centro das escolhidas")
	near(float(clip[1].pos[0]), 4.0, 0.001, "…dos dois lados")
	eq((o.pecas as Array).size(), 3, "copiar não tira do lugar")
	# Agrupar: duas peças viram uma obra nova, sem sair do lugar no mundo.
	var g0 := _gpos(b, o, 0)
	var g1 := _gpos(b, o, 1)
	var grp := b.group_pieces([{"obra": o.id, "i": 0}, {"obra": o.id, "i": 1}], "Grupo")
	eq((grp.pecas as Array).size(), 2, "grupo com duas peças")
	eq((b.get_obra(str(o.id)).pecas as Array).size(), 1, "a obra de origem ficou com uma")
	check(PlanetMath.length(PlanetMath.sub(_gpos(b, grp, 0), g0)) < 0.05 and PlanetMath.length(PlanetMath.sub(_gpos(b, grp, 1), g1)) < 0.05, "as peças agrupadas não se mexeram no mundo")
	# Alinhar: a segunda vai para a base e o giro da primeira, na grade.
	grp.pecas[1].pos = [4.3, 0.7, 0.4]
	grp.pecas[1].giro = 33.0
	eq(b.align_pieces([{"obra": grp.id, "i": 0}, {"obra": grp.id, "i": 1}]), 1, "alinhou uma")
	near(float(grp.pecas[1].pos[1]), float(grp.pecas[0].pos[1]), 0.001, "mesma base")
	near(float(grp.pecas[1].giro), float(grp.pecas[0].get("giro", 0.0)), 0.001, "mesmo giro")
	near(float(grp.pecas[1].pos[0]), roundf(4.3), 0.001, "na grade")
	# Material e tinta.
	eq(b.restyle_pieces([{"obra": grp.id, "i": 0}], "base:material.madeira", "a33a2a"), 1, "trocou material e tinta")
	eq(str(grp.pecas[0].material), "base:material.madeira", "material novo")
	eq(str(grp.pecas[0].cor), "a33a2a", "tinta nova")
	b.restyle_pieces([{"obra": grp.id, "i": 0}], "", "")
	check(not grp.pecas[0].has("material") and not grp.pecas[0].has("cor"), "e volta ao da peça")
	# Apagar várias.
	eq(b.remove_pieces([{"obra": grp.id, "i": 1}, {"obra": grp.id, "i": 0}, {"obra": grp.id, "i": 0}]), 2, "apaga sem repetir")
	check(b.get_obra(str(grp.id)).is_empty(), "obra vazia some")
	# No modo criador, com desfazer.
	wipe(ROOT)
	var s2 := _store("teste:cn_sel2")
	var k := _fake_pm(s2, c)
	var cm: CreatorMode = k.cm
	var b2 := s2.builds()
	var start := {"cf": LocalFrame.at_global(t.spec, c, t.height_dir(c)), "pos": Vector3.ZERO, "obra": "", "dir": c}
	cm.b_piece = 0
	cm.place_from(start, Vector3(12, 0, 0), false)
	var oid := str(b2.obras[0].id)
	var n0 := (b2.get_obra(oid).pecas as Array).size()
	eq(n0, 4, "quatro paredes em linha")
	cm.select_piece(oid, 0)
	cm.select_piece(oid, 1)
	eq(cm.sel.size(), 2, "Q escolhe duas")
	cm.select_piece(oid, 1)
	eq(cm.sel.size(), 1, "Q de novo tira da escolha")
	cm.select_piece(oid, 0, true)
	eq(cm.sel.size(), n0, "Shift+Q escolhe a obra inteira")
	check(cm.pm.build_view.sel_mesh.mesh != null, "as escolhidas aparecem destacadas")
	cm.set_selection([{"obra": oid, "i": 0}, {"obra": oid, "i": 1}])
	eq(cm.copy_selection(false), 2, "Ctrl+C: duas na prancheta")
	var start2 := start.duplicate()
	start2.obra = oid
	start2.pos = Vector3(0, 0, 10)
	eq(cm.place_from(start2, Vector3(0, 0, 10), false), 2, "cada clique cola as duas")
	eq(cm.place_from(start2, Vector3(0, 0, 10), false), 2, "e cola de novo")
	eq((b2.get_obra(oid).pecas as Array).size(), n0 + 4, "as quatro coladas entraram na obra")
	cm.set_selection([{"obra": oid, "i": 3}])
	eq(cm.copy_selection(true), 1, "Ctrl+X leva uma")
	eq((b2.get_obra(oid).pecas as Array).size(), n0 + 3, "saiu do lugar")
	start2.pos = Vector3(20, 0, 20)
	eq(cm.place_from(start2, Vector3(20, 0, 20), false), 1, "e foi posta no lugar novo")
	check(cm.clip.is_empty(), "mover cola uma vez só")
	eq(cm.history.undo(), "Construir", "desfazer tira a colagem")
	eq(cm.history.undo(), "Mover (1 peças)", "desfazer devolve a peça levada")
	eq((b2.get_obra(oid).pecas as Array).size(), n0 + 4, "a peça voltou")
	cm.set_selection([{"obra": oid, "i": 0}, {"obra": oid, "i": 1}])
	eq(cm.delete_selection(), 2, "Del apaga as escolhidas")
	check(cm.sel.is_empty(), "e limpa a escolha")
	cm.set_selection([{"obra": oid, "i": 0}, {"obra": oid, "i": 1}])
	var g := cm.group_selection()
	eq((g.pecas as Array).size(), 2, "Ctrl+G faz um grupo")
	var s3 := WorldStore.open("teste:cn_sel2", ROOT)
	eq(s3.builds().obras.size(), b2.obras.size(), "tudo gravado")
	_free_pm(k)


## CN-05: móveis com malha e colisão; a função do cômodo vem dos móveis.
func test_construcao_moveis_e_funcao() -> void:
	var ids := WorldBuilds.furniture_ids()
	for m in ["cama", "mesa", "bigorna", "bau", "altar"]:
		check(m in ids, "%s é móvel" % m)
	for m in ids:
		check(WorldBuilds.is_furniture(m), "%s marcado como móvel" % m)
		check(WorldBuilds.piece_boxes(WorldBuilds.make_piece(m, Vector3.ZERO)).size() >= 1, "%s tem colisão" % m)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		BuildView.append_piece(st, WorldBuilds.make_piece(m, Vector3.ZERO))
		check(st.commit().get_surface_count() == 1, "%s tem malha" % m)
	var o := {"id": "x", "pecas": [WorldBuilds.make_piece("parede", Vector3.ZERO)], "funcao": ""}
	eq(WorldBuilds.infer_function(o), "", "sem móveis, sem função")
	o.pecas.append(WorldBuilds.make_piece("cama", Vector3(1, 0, 1)))
	eq(WorldBuilds.infer_function(o), "casa", "uma cama: casa")
	o.pecas.append(WorldBuilds.make_piece("bigorna", Vector3(2, 0, 1)))
	eq(WorldBuilds.infer_function(o), "ferraria", "bigorna: ferraria (vem antes da casa)")
	var o2 := {"id": "y", "pecas": [], "funcao": ""}
	for i in 4:
		o2.pecas.append(WorldBuilds.make_piece("cama", Vector3(i * 2, 0, 0)))
	eq(WorldBuilds.infer_function(o2), "quartel", "quatro camas: quartel")
	var o3 := {"id": "z", "pecas": [WorldBuilds.make_piece("mesa", Vector3.ZERO), WorldBuilds.make_piece("mesa", Vector3(3, 0, 0)), WorldBuilds.make_piece("barril", Vector3(5, 0, 0))], "funcao": ""}
	eq(WorldBuilds.infer_function(o3), "taverna", "mesas e barril: taverna")
	o3.funcao = "templo"
	eq(WorldBuilds.function_of(o3), "templo", "a função escolhida (U) vale mais que a dos móveis")
	var o4 := {"id": "w", "pecas": [WorldBuilds.make_piece("altar", Vector3.ZERO)], "funcao": ""}
	eq(WorldBuilds.function_of(o4), "templo", "altar: templo")
	o4.pecas[0]["ruina"] = true
	eq(WorldBuilds.infer_function(o4), "", "móvel em ruínas não conta")
	# A porta da lareira (fogo) não bloqueia; a lareira sim.
	var lar := WorldBuilds.piece_boxes(WorldBuilds.make_piece("lareira", Vector3.ZERO))
	eq(lar.size(), 4, "lareira: 4 caixas (o fogo não tem colisão)")


## CN-04: impacto quebra peças pela dureza; ruína fica gravada; decorativa não quebra; consertar.
func test_construcao_destruir_e_ruinas() -> void:
	wipe(ROOT)
	var s := _store("teste:cn_ruina")
	var t := s.planet
	var c := _land(t)
	var b := s.builds()
	var o := b.new_obra(c, t.height_dir(c), "Casa de teste")
	b.add_piece(o, WorldBuilds.make_piece("parede", Vector3(0, 0, 0), 0.0, Vector3.ONE, false, "base:material.pedra"))
	b.add_piece(o, WorldBuilds.make_piece("parede", Vector3(0, 0, 3), 0.0, Vector3.ONE, false, "base:material.madeira"))
	b.add_piece(o, WorldBuilds.make_piece("telhado", Vector3(0, 3, 1.5), 0.0, Vector3.ONE, false, "base:material.madeira"))
	var deco := b.new_obra(PlanetMath.normalized(b.frame_of(o).to_global(Vector3(30, 0, 0))), t.height_dir(c), "Enfeite")
	deco.modo = "decorativa"
	b.add_piece(deco, WorldBuilds.make_piece("cubo", Vector3.ZERO, 0.0, Vector3.ONE, false, "base:material.vidro"))
	var hard := func(m: String) -> float: return {"base:material.pedra": 70.0, "base:material.madeira": 35.0, "base:material.vidro": 30.0}.get(m, 50.0)
	var roof_y := WorldBuilds.piece_center(o.pecas[2]).y
	# Explosão no meio da casa: madeira quebra, pedra só racha; o enfeite longe não é tocado.
	var at := b.frame_of(o).to_global(Vector3(0, 1.5, 1.5))
	var r := b.damage_at(at, 6.0, 200.0, hard)
	eq(r.quebradas, 2, "a parede e o telhado de madeira viraram ruína (%s)" % str(r))
	eq(r.danificadas, 1, "a de pedra só rachou")
	check(bool(o.pecas[1].get("ruina", false)) and bool(o.pecas[2].get("ruina", false)) and not bool(o.pecas[0].get("ruina", false)), "quem quebrou é a madeira")
	check(float(o.pecas[0].dano) > 0.5 and float(o.pecas[0].dano) < 1.0, "pedra com dano (%.2f)" % float(o.pecas[0].dano))
	eq((r.arruinadas as Array), [str(o.id)], "a casa passou da metade em ruínas (vai para a crônica)")
	check(WorldBuilds.piece_center(o.pecas[2]).y < roof_y - 2.0, "o telhado caiu no chão")
	var wall_h: float = (WorldBuilds.piece_boxes(o.pecas[1])[0][0] as Transform3D).basis.y.length()
	check(wall_h < 0.5, "ruína é baixa (%.2f)" % wall_h)
	# A explosão perto do enfeite decorativo não faz nada.
	var r2 := b.damage_at(b.frame_of(deco).to_global(Vector3(0, 0.5, 0)), 6.0, 5000.0, hard)
	check(not (r2.obras as Array).has(str(deco.id)), "decorativa não quebra")
	# Segunda explosão termina a pedra.
	b.damage_at(at, 6.0, 200.0, hard)
	check(bool(o.pecas[0].get("ruina", false)), "a pedra cai na segunda")
	near(WorldBuilds.ruin_fraction(o), 1.0, 0.001, "casa toda em ruínas")
	# Gravado: reabrindo, as ruínas continuam (P-024 para as obras do criador).
	eq(s.save_builds(), OK, "grava")
	var s2 := WorldStore.open("teste:cn_ruina", ROOT)
	var o2 := s2.builds().get_obra(str(o.id))
	near(WorldBuilds.ruin_fraction(o2), 1.0, 0.001, "reabrindo, as ruínas estão lá")
	# Ruína desenhada mais escura e com colisão baixa.
	var bv := BuildView.new()
	var fr := LocalFrame.at_global(t.spec, c, t.height_dir(c))
	bv.setup(t, fr, s2.builds())
	bv.flush(Vector3.ZERO)
	eq(bv.body_count(), 1, "a casa em ruínas ainda tem colisão (os restos)")
	bv.free()
	# Consertar.
	eq(WorldBuilds.repair(o2), 3, "conserta as três")
	near(WorldBuilds.ruin_fraction(o2), 0.0, 0.001, "nada em ruínas")
	check(not o2.pecas[0].has("dano"), "e sem dano")


## CN-04: a crônica do universo registra a construção que caiu.
func test_construcao_ruina_na_cronica() -> void:
	wipe(ROOT)
	var reg := make_registry("mundos_construcao")
	ForjaUUID.set_test_seed(43)
	var r := UniverseSession.create_empty(reg, "Mundo das ruínas", "user://teste_mundos_construcao_lib", "Vila", "cidade")
	var us := UniverseSession.open(reg, str(r.id), ROOT)
	var ws := WorldStore.open(str(r.id), ROOT, SEED, "epico", "planeta")
	ws.save_meta()
	us.attach_planet(ws)
	var c := _land(ws.planet)
	var text := us.record_ruin("A torre de vigia", c)
	var lugar := str(ws.planet.hierarchy.subregion_of(c).nome)
	check(text.contains("A torre de vigia") and not text.contains("{") and text.contains("em " + lugar), "frase da ruína com o lugar (%s)" % text)
	var cron := (us.state.data.cronologia as Array).filter(func(x: Dictionary) -> bool: return str(x.get("tipo", "")) == "destruicao")
	eq(cron.size(), 1, "foi para a crônica")
	eq(us.record_ruin("A torre de vigia", c), text, "mesma obra, mesmo lugar: mesma frase (determinístico)")


## CN-07: as caixas das obras entram na simulação (tiros, mira, desvio da IA) e só a obra mexida muda.
func test_construcao_colisao_na_simulacao() -> void:
	wipe(ROOT)
	var reg := make_registry("mundos_construcao_sim")
	var w := make_world(reg)
	var s := _store("teste:cn_sim")
	var t := s.planet
	var c := _land(t)
	var b := s.builds()
	var fr := LocalFrame.at_global(t.spec, c, t.height_dir(c))
	var o1 := b.new_obra(c, t.height_dir(c), "Muro")
	b.add_piece(o1, WorldBuilds.make_piece("parede", Vector3(0, 0, 0)))
	b.add_piece(o1, WorldBuilds.make_piece("parede", Vector3(4, 0, 0)))
	var far := PlanetMath.normalized(fr.to_global(Vector3(0, 0, 60)))
	var o2 := b.new_obra(far, t.height_dir(far), "Outro")
	b.add_piece(o2, WorldBuilds.make_piece("cubo", Vector3.ZERO))
	var o3 := b.new_obra(PlanetMath.normalized(fr.to_global(Vector3(-60, 0, 0))), t.height_dir(c), "Enfeite")
	o3.modo = "decorativa"
	b.add_piece(o3, WorldBuilds.make_piece("cubo", Vector3.ZERO))
	var bv := BuildView.new()
	bv.setup(t, fr, b, w)
	bv.flush(Vector3.ZERO)
	var by_key := func() -> Dictionary:
		var out := {}
		for st in w.statics:
			var k := str(st.get("chave", ""))
			out[k] = int(out.get(k, 0)) + 1
		return out
	var n0: Dictionary = by_key.call()
	check(int(n0.get(BuildView.static_key(str(o1.id)), 0)) >= 2, "o muro entrou na simulação (%s)" % str(n0))
	check(int(n0.get(BuildView.static_key(str(o2.id)), 0)) >= 1, "o cubo também")
	eq(int(n0.get(BuildView.static_key(str(o3.id)), 0)), 0, "a decorativa não")
	# Um tiro que atravessa o muro vê as caixas dele; um que passa longe, não.
	var wall_p := fr.to_local(b.frame_of(o1).to_global(Vector3(0, 1.5, 0)))
	var hits := w.statics_on_segment(wall_p + Vector3(0, 0, -5), wall_p + Vector3(0, 0, 5), 0.2).filter(func(st: Dictionary) -> bool: return str(st.get("chave", "")) == BuildView.static_key(str(o1.id)))
	check(not hits.is_empty(), "o tiro que cruza o muro acha a caixa dele")
	var box: AABB = hits[0].aabb
	check(box.grow(0.3).has_point(wall_p), "a caixa está onde a parede está")
	# Mexer só no muro: o cubo continua com as mesmas caixas.
	b.remove_piece(o1, 1)
	bv.changed(str(o1.id))
	bv.flush(Vector3.ZERO)
	var n1: Dictionary = by_key.call()
	check(int(n1.get(BuildView.static_key(str(o1.id)), 0)) < int(n0.get(BuildView.static_key(str(o1.id)), 0)), "tirar uma parede tira as caixas dela")
	eq(int(n1.get(BuildView.static_key(str(o2.id)), 0)), int(n0.get(BuildView.static_key(str(o2.id)), 0)), "o resto não muda")
	# Origem nova: as caixas acompanham.
	var nf := LocalFrame.at_global(t.spec, PlanetMath.normalized(fr.to_global(Vector3(200, 0, 0))), t.height_dir(c))
	bv.rebase(nf)
	var wall_p2 := nf.to_local(b.frame_of(o1).to_global(Vector3(0, 1.5, 0)))
	var hits2 := w.statics_on_segment(wall_p2 + Vector3(0, 0, -5), wall_p2 + Vector3(0, 0, 5), 0.2).filter(func(st: Dictionary) -> bool: return str(st.get("chave", "")) == BuildView.static_key(str(o1.id)))
	check(not hits2.is_empty() and (hits2[0].aabb as AABB).grow(0.3).has_point(wall_p2), "trocando a origem, as caixas vão junto")
	bv.clear_statics()
	eq(int((by_key.call() as Dictionary).size()), 0, "e saem todas ao sair")
	bv.free()
	w.dispose()


func _planet_session(seed_uuid: int) -> Dictionary:
	var reg := make_registry("mundos_construcao_vida")
	ForjaUUID.set_test_seed(seed_uuid)
	var r := UniverseSession.create_empty(reg, "Vale das Obras", "user://teste_mundos_construcao_lib", "Vila do Vale", "cidade")
	var us := UniverseSession.open(reg, str(r.id), ROOT)
	var ws := WorldStore.open(str(r.id), ROOT, SEED, "epico", "planeta")
	ws.save_meta()
	us.attach_planet(ws)
	var rid := str(us.regions()[0].id)
	var people := []
	for i in 30:
		people.append(us.add_instance("base:entidade.habitante", rid, Vector3(i * 2.0, 0, 0)))
	var sw := us.social()
	sw.set_rule("titas", "nunca")
	sw.set_rule("fios_por_regiao", 0)
	sw.set_rule("surgimento", "nunca")
	us.loaded_region = ""
	us.advance(1.0, 1)
	sw.begin_now()
	for x in people:
		sw.d.idade[x] = 30.0
	sw.end_now()
	return {"reg": reg, "us": us, "ws": ws, "rid": rid, "people": people, "uid": str(r.id)}


## Uma obra perto do lugar da região, com as peças dadas.
func _near_place(k: Dictionary, nome: String, pieces: Array, ahead: float = 60.0) -> Dictionary:
	var us: UniverseSession = k.us
	var ws: WorldStore = k.ws
	var pl := us.region_planet(str(k.rid))
	var fr := LocalFrame.at_global(ws.planet.spec, PlanetMath.of(pl.dir))
	var d := PlanetMath.normalized(fr.to_global(Vector3(ahead, 0, 0)))
	var b := ws.builds()
	var o := b.new_obra(d, ws.planet.height_dir(d), nome)
	for p in pieces:
		b.add_piece(o, p)
	return o


## CN-09: gente do lugar mora nas casas do criador (2 por cama), sai pela porta; a crônica conta.
func test_construcao_moradores() -> void:
	wipe(ROOT)
	var k := _planet_session(931)
	var us: UniverseSession = k.us
	var rid := str(k.rid)
	eq(us.assign_homes(rid), {}, "sem casa do criador, ninguém muda")
	var casa := _near_place(k, "Casa nova", [WorldBuilds.make_piece("piso", Vector3.ZERO), WorldBuilds.make_piece("porta", Vector3(0, 0, 2)),
		WorldBuilds.make_piece("parede", Vector3(0, 0, -2)), WorldBuilds.make_piece("cama", Vector3(-1, 0.2, 0)), WorldBuilds.make_piece("cama", Vector3(1, 0.2, 0))])
	eq(WorldBuilds.function_of(casa), "casa", "camas fazem casa")
	var homes := us.assign_homes(rid)
	eq(homes.size(), 4, "duas camas: quatro moradores")
	check(homes.values().all(func(v: Variant) -> bool: return str(v) == str(casa.id)), "todos nessa casa")
	var cron := (us.state.data.cronologia as Array).filter(func(x: Dictionary) -> bool: return str(x.get("tipo", "")) == "mudanca" and str(x.get("obra", "")) == str(casa.id))
	eq(cron.size(), 4, "quatro mudanças na crônica")
	check(not str(cron[0].texto).contains("{") and str(cron[0].texto).contains("Vila do Vale"), "frase da mudança (%s)" % str(cron[0].texto))
	eq(us.assign_homes(rid), homes, "chamar de novo não muda ninguém")
	eq((us.state.data.cronologia as Array).filter(func(x: Dictionary) -> bool: return str(x.get("tipo", "")) == "mudanca").size(), 4, "nem repete na crônica")
	# A porta: do lado de fora da casa.
	var door := us.home_door(str(casa.id))
	var b := (k.ws as WorldStore).builds()
	var lp := b.frame_of(casa).to_local(door)
	check(lp.z > 2.5, "quem mora sai do lado de fora da porta (%.1f m)" % lp.z)
	# A presença do planeta põe quem mora em frente à porta.
	var w := make_world(k.reg)
	var fr := LocalFrame.at_global((k.ws as WorldStore).planet.spec, door)
	var pres := PlanetPresence.new(us, w, fr)
	var by := {}
	for iid in homes:
		by[iid] = w.spawn("base:entidade.habitante", Vector3(500, 0, 500), 0)
	pres._place_residents(rid, by)
	for iid in by:
		var e: EntityState = by[iid]
		check(Vector2(e.position.x, e.position.z).length() < 2.5, "%s apareceu na porta (%.1f m)" % [iid, Vector2(e.position.x, e.position.z).length()])
		eq(str(e.memory.get("casa", "")), str(casa.id), "e sabe onde mora")
	w.dispose()
	# Casa em ruínas: a moradia acaba.
	for p in casa.pecas:
		p["ruina"] = true
	eq(us.assign_homes(rid), {}, "casa caída, ninguém mora mais")
	# Grava com o universo.
	us.save()
	var us2 := UniverseSession.open(k.reg, str(k.uid), ROOT)
	check(us2.state.data.has("moradias"), "as moradias são gravadas")


## CN-09: o ferreiro usa a ferraria do criador — o conserto demora menos e a crônica diz onde foi.
func test_construcao_ferreiro_usa_a_ferraria() -> void:
	wipe(ROOT)
	var k := _planet_session(932)
	var us: UniverseSession = k.us
	var reg: ContentRegistry = k.reg
	var rid := str(k.rid)
	var sw := us.social()
	sw.begin_now()
	var ferreiros := sw.crafts.crafters(rid, "ferreiro")
	var dono := ""
	for x in k.people:
		if sw.crafts.craft_of(str(x)) != "ferreiro":
			dono = str(x)
			break
	sw.end_now()
	check(not ferreiros.is_empty(), "há ferreiro no lugar")
	if ferreiros.is_empty():
		return
	var it_def := Materials.sample_item(reg.get_def("base:material.ferro"), "armadura")
	it_def.id = ForjaUUID.v4()
	reg.save_def(it_def)
	var uid := us.place_item(str(it_def.id), rid, Vector3.ZERO)
	sw.begin_now()
	sw.items._give(dono, uid)
	sw.end_now()
	var rec: Dictionary = us.items()[uid]
	if not rec.has("props") or (rec.props as Dictionary).is_empty():
		rec.props = {"defs": {}, "base": {}}
	Materials.react(reg, it_def, rec.props, "impacto", 900.0)
	sw.begin_now()
	sw.crafts.step(1)
	var wait0 := int(rec.conserto_em) - int(sw._dia)
	sw.end_now()
	check(wait0 >= 2, "sem ferraria, espera %d dias" % wait0)
	check(not rec.has("conserto_oficina"), "e não foi em oficina")
	rec.erase("conserto_em")
	rec.erase("conserto_por")
	var fer := _near_place(k, "Ferraria do vale", [WorldBuilds.make_piece("piso", Vector3.ZERO), WorldBuilds.make_piece("parede", Vector3(0, 0, -2)), WorldBuilds.make_piece("bigorna", Vector3(0, 0.2, 0)), WorldBuilds.make_piece("lareira", Vector3(1.5, 0.2, -1.5))])
	eq(WorldBuilds.function_of(fer), "ferraria", "a bigorna faz a ferraria")
	eq(us.workshop_near(rid, "ferreiro"), "Ferraria do vale", "o ferreiro do lugar acha a ferraria")
	eq(us.workshop_near(rid, "costureiro"), "", "costureiro não usa ferraria")
	sw.begin_now()
	sw.crafts._shops_day = -1
	sw.crafts.step(1)
	var wait1 := int(rec.conserto_em) - int(sw._dia)
	sw.end_now()
	check(wait1 < wait0, "com a ferraria, espera menos (%d < %d dias)" % [wait1, wait0])
	eq(str(rec.get("conserto_oficina", "")), "Ferraria do vale", "o conserto é feito na ferraria")
	us.advance(24.0 * 4.0, 9320)
	check(not Materials.damaged(us.items()[uid].props), "consertada")
	var cron := (us.state.data.cronologia as Array).filter(func(c2: Dictionary) -> bool: return str(c2.get("tipo", "")) == "conserto")
	check(not cron.is_empty() and str(cron[-1].texto).contains("ferraria") and not str(cron[-1].texto).contains("{"), "a crônica diz que foi na ferraria (%s)" % (str(cron[-1].texto) if not cron.is_empty() else "—"))


## CN-09: exércitos atacam muralhas; a crônica registra construções e destruições.
func test_construcao_exercito_ataca_muralha() -> void:
	wipe(ROOT)
	var k := _planet_session(933)
	var us: UniverseSession = k.us
	var rid := str(k.rid)
	check(us.civs != null, "o universo no planeta tem Estados")
	var pl := us.region_planet(rid)
	var pid := us.civs.id_at(PlanetMath.of(pl.dir))
	var st := us.civs.touch(us.state.data, pid, us.now())
	var nbs := us.civs.neighbors(pid)
	check(not nbs.is_empty(), "o Estado tem vizinho")
	if nbs.is_empty():
		return
	us.civs.touch(us.state.data, str(nbs[0]), us.now())
	st.guerras = {str(nbs[0]): {"desde": us.now(), "cansaco": 0.0}}
	var pieces := []
	for i in 10:
		pieces.append(WorldBuilds.make_piece("parede", Vector3(i * 4.0, 0, 0), 0.0, Vector3.ONE, false, "base:material.pedra"))
	var muro := _near_place(k, "Muralha do vale", pieces, 120.0)
	var inimigo := str(us.civs.base(str(nbs[0])).get("nome", ""))
	var ev := []
	for wk in 30:
		us._advance_clock(7.0 * 86400.0)
		ev = us.war_raids()
		if not ev.is_empty():
			break
	check(not ev.is_empty(), "em algumas semanas de guerra, o inimigo ataca")
	if ev.is_empty():
		return
	check(str(ev[0].texto).contains(inimigo) and str(ev[0].texto).contains("Vila do Vale") and not str(ev[0].texto).contains("{"), "frase do ataque (%s)" % str(ev[0].texto))
	eq(str(ev[0].obra), str(muro.id), "quem levou o golpe foi a muralha")
	var hurt := (muro.pecas as Array).filter(func(p: Dictionary) -> bool: return float(p.get("dano", 0.0)) > 0.0).size()
	check(hurt >= 1, "peças da muralha levaram dano (%d)" % hurt)
	var cron := (us.state.data.cronologia as Array).filter(func(x: Dictionary) -> bool: return str(x.get("tipo", "")) == "ataque")
	eq(cron.size(), 1, "o ataque está na crônica")
	eq(us.war_raids(), [], "a mesma semana não ataca duas vezes")
	var pop: Dictionary = Multiscale.ensure_population(us)[rid]
	check(float(pop.seguranca) > 0.75, "muralha que aguenta: a população se assusta pouco (%.2f)" % float(pop.seguranca))
	# Ataques até a muralha cair: a frase muda e o susto é grande.
	var fell := ""
	for wk in 200:
		us._advance_clock(7.0 * 86400.0)
		pop.seguranca = 1.0
		var e3 := us.war_raids()
		if not e3.is_empty() and str(e3[0].texto).contains("rompeu"):
			fell = str(e3[0].texto)
			break
	check(not fell.is_empty() and not fell.contains("{"), "uma hora a muralha cai (%s)" % fell)
	check(float(pop.seguranca) <= 0.76, "e a população se assusta (%.2f)" % float(pop.seguranca))
	check(WorldBuilds.ruin_fraction(muro) >= 0.5, "metade ou mais da muralha em ruínas")
	# Muralha caída: não há mais o que atacar (lugar sem obra do criador segue como antes).
	var none := true
	for wk in 20:
		us._advance_clock(7.0 * 86400.0)
		if not us.war_raids().is_empty():
			none = false
	check(none, "sem muralha de pé, nenhum ataque registrado")
	# Paz: ninguém ataca.
	st.guerras = {}
	var quiet := true
	for wk in 10:
		us._advance_clock(7.0 * 86400.0)
		if not us.war_raids().is_empty():
			quiet = false
	check(quiet, "sem guerra, sem ataque")
	# Construção nova na crônica, uma vez.
	var casa := _near_place(k, "Casa da colina", [WorldBuilds.make_piece("parede", Vector3.ZERO), WorldBuilds.make_piece("parede", Vector3(4, 0, 0)),
		WorldBuilds.make_piece("parede", Vector3(0, 0, 4)), WorldBuilds.make_piece("parede", Vector3(4, 0, 4)), WorldBuilds.make_piece("piso", Vector3(2, 0, 2)), WorldBuilds.make_piece("cama", Vector3(2, 0.2, 2))], 200.0)
	var txt := us.record_new_builds()
	check(txt.size() == 1 and str(txt[0]).contains("Casa da colina") and str(txt[0]).contains("Vila do Vale"), "a casa nova entra na crônica (%s)" % str(txt))
	eq(us.record_new_builds(), [], "uma vez só")
	check(str(casa.id) in (us.state.data.obras_na_cronica as Dictionary), "e fica lembrado")


## Contorno em L (côncavo) em volta de um ponto, em direções do planeta.
func _l_outline(t: PlanetTerrain, c: PackedFloat64Array, s: float) -> Array:
	var fr := LocalFrame.at_global(t.spec, c)
	var out := []
	for v in [Vector2(-s, -s), Vector2(s, -s), Vector2(s, 0), Vector2(0, 0), Vector2(0, s), Vector2(-s, s)]:
		out.append(PlanetMath.to_array(PlanetMath.normalized(fr.to_global(Vector3(v.x, 0, v.y)))))
	return out


## CN-06: cidade pelo contorno — o gerador preenche só dentro; tamanho, estilo e cultura; grava;
## prédio apagado à mão some do desenho e da colisão; o mundo não troca mais de geografia.
func test_construcao_cidade_pelo_contorno() -> void:
	wipe(ROOT)
	var s := _store("teste:cn_cidade")
	var t := s.planet
	var c := _land(t)
	# Recusas.
	var tiny := s.make_city(_l_outline(t, c, 20.0), "vila")
	check(tiny.has("erro") and str(tiny.erro).contains("pequeno"), "contorno pequeno é recusado (%s)" % str(tiny.get("erro", "")))
	check(s.make_city([PlanetMath.to_array(c)], "vila").has("erro"), "um ponto só não é contorno")
	# Uma vila em L, de pedra, cultura escolhida.
	var cults: Array = ProcLibrary.shared().section("culturas").keys()
	cults.sort()
	var pl := s.make_city(_l_outline(t, c, 300.0), "vila", "pedra", str(cults[0]))
	check(not pl.has("erro"), "vila desenhada (%s)" % str(pl.get("erro", "")))
	eq(str(pl.tipo), "vila", "tamanho escolhido")
	eq(str(pl.estilo), "pedra", "estilo escolhido")
	eq(str(pl.cultura), str(cults[0]), "cultura escolhida")
	check(not str(pl.nome).is_empty(), "nome da cultura (%s)" % str(pl.nome))
	check(s.make_city(_l_outline(t, c, 250.0), "aldeia").has("erro"), "duas cidades na mesma célula: recusa")
	# O planeta tem o lugar novo.
	var places := PlanetPlaces.new(t)
	var found := places.near(PlanetMath.of(pl.dir), 1500.0).filter(func(x: Dictionary) -> bool: return str(x.id) == str(pl.id))
	eq(found.size(), 1, "o lugar novo aparece entre os lugares do planeta")
	check(bool(found[0].get("criador", false)) and (found[0].contorno as Array).size() == 6, "com o contorno")
	# O gerador de cidades preenche só dentro do contorno.
	var plan := CityPlan.new(pl)
	var poly := PackedVector2Array()
	for v in pl.contorno:
		poly.append(Vector2(float(v[0]), float(v[1])))
	var notch := (poly[2] + poly[4]) * 0.5          # no canto cortado do L
	check(not plan.inside(notch.x, notch.y), "o canto cortado do L fica fora")
	var mid := (poly[0] + poly[3]) * 0.5
	check(plan.inside(mid.x, mid.y), "o meio do L fica dentro")
	var n := 0
	var outside := 0
	var tr := plan.tile_range()
	for tx in range(tr.position.x, tr.end.x):
		for tz in range(tr.position.y, tr.end.y):
			for b in plan.tile(Vector2i(tx, tz)).edificios:
				n += 1
				if not Geometry2D.is_point_in_polygon(Vector2(float(b.x), float(b.z)), poly):
					outside += 1
			for r in plan.roads_in_tile(Vector2i(tx, tz)):
				var m: Vector2 = ((r.a as Vector2) + (r.b as Vector2)) * 0.5
				if not Geometry2D.is_point_in_polygon(m, poly):
					outside += 1
	check(n >= 8, "o gerador pôs prédios (%d)" % n)
	eq(outside, 0, "nenhum prédio nem rua fora do contorno")
	# Grava e reabre; não troca de geografia; apagar.
	var s2 := WorldStore.open("teste:cn_cidade", ROOT)
	eq(s2.cities().size(), 1, "reabrindo, a cidade está lá")
	check(s2.planet.custom_places.has(int(str(pl.celula))), "e o planeta a conhece")
	check(not s2.can_resize(), "mundo com cidade desenhada não troca de geografia")
	# Prédio apagado à mão: sai do desenho e da colisão; explosão não mexe nele; desfazível.
	var st := CityState.open(s2.dir, str(pl.id))
	var bt := Vector2i.ZERO
	var target := {}
	for tx in range(tr.position.x, tr.end.x):
		for tz in range(tr.position.y, tr.end.y):
			if target.is_empty() and not plan.tile(Vector2i(tx, tz)).edificios.is_empty():
				bt = Vector2i(tx, tz)
				target = plan.tile(bt).edificios[0]
	var v := CityView.new()
	v.plan = plan
	v.state = st
	var body0 := v._make_body(bt)
	var shapes0 := body0.get_child_count()
	check((body0.get_child(0) as Node).get_meta("edificio", "") != "", "cada prédio tem a marca para a mira do criador")
	st.set_removed(str(target.id), true)
	eq(v._make_body(bt).get_child_count(), shapes0 - 1, "prédio apagado: sem colisão")
	var sv := SurfaceTool.new()
	sv.begin(Mesh.PRIMITIVE_TRIANGLES)
	sv.add_vertex(Vector3.ZERO)
	v._building(sv, target)
	eq(sv.commit_to_arrays()[Mesh.ARRAY_VERTEX].size(), 1, "e sem desenho")
	eq(v.building_data(str(target.id)).get("id", ""), str(target.id), "o prédio é achado pelo id")
	var ch := st.apply_blast(plan, Vector3(float(target.x), 0.0, float(target.z)), 30.0, 50000.0)
	check(not str(target.id) in ch, "explosão não mexe no prédio apagado")
	st.save()
	check(CityState.open(s2.dir, str(pl.id)).removed(str(target.id)), "apagado continua apagado ao reabrir")
	st.set_removed(str(target.id), false)
	check(not st.removed(str(target.id)), "e dá para devolver")
	body0.free()
	v.free()
	check(s2.remove_city(str(pl.id)), "apagar a cidade")
	check(not s2.planet.custom_places.has(int(str(pl.celula))), "o planeta esquece")


## CN-08: modelos glTF/GLB da pasta viram peças com colisor; arquivo ruim é recusado; cena do Godot
## não é lida (pode ter código).
func test_construcao_modelos_importados() -> void:
	wipe(ROOT)
	var folder := ROOT + "/modelos"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	# Um modelo de verdade: uma caixa 2 × 3 × 1 fora do centro, exportada em GLB.
	var root := Node3D.new()
	root.name = "Caixa"
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2, 3, 1)
	mi.mesh = bm
	mi.position = Vector3(5, 1.5, 0)
	root.add_child(mi)
	var doc := GLTFDocument.new()
	var gs := GLTFState.new()
	eq(doc.append_from_scene(root, gs), OK, "exporta a caixa")
	eq(doc.write_to_filesystem(gs, folder + "/caixa.glb"), OK, "grava caixa.glb")
	root.free()
	var bad := FileAccess.open(folder + "/quebrado.glb", FileAccess.WRITE)
	bad.store_string("isto não é um glb")
	bad.close()
	var sc := FileAccess.open(folder + "/cena.tscn", FileAccess.WRITE)
	sc.store_string("[gd_scene format=3]\n")
	sc.close()
	var r := WorldBuilds.import_models(folder)
	check("modelo:caixa" in r.ok, "a caixa virou peça (%s)" % str(r))
	check((r.recusados as Array).any(func(x: Dictionary) -> bool: return str(x.arquivo) == "quebrado.glb"), "o arquivo quebrado é recusado, com o motivo")
	check(not (r.recusados as Array).any(func(x: Dictionary) -> bool: return str(x.arquivo) == "cena.tscn") and not WorldBuilds.pieces_def().has("modelo:cena"), "cena do Godot nem é olhada")
	check(WorldBuilds.load_model(folder + "/cena.tscn").has("erro"), "e carregar à força é recusado")
	var def: Dictionary = WorldBuilds.pieces_def().get("modelo:caixa", {})
	var sz := WorldBuilds._v3(def.get("tamanho", [0, 0, 0]))
	check(sz.distance_to(Vector3(2, 3, 1)) < 0.05, "tamanho do modelo (%s)" % str(sz))
	check(WorldBuilds._v3(def.get("desloca", [0, 0, 0])).distance_to(Vector3(-5, 0, 0)) < 0.05, "o meio da base vai para a origem da peça")
	# Colisor: uma caixa do tamanho do modelo, em cima do chão da peça.
	var p := WorldBuilds.make_piece("modelo:caixa", Vector3(10, 0, 0), 90.0)
	var boxes := WorldBuilds.piece_boxes(p)
	eq(boxes.size(), 1, "uma caixa de colisão")
	check(((boxes[0][1]) as Vector3).distance_to(Vector3(1, 1.5, 0.5)) < 0.05, "do tamanho do modelo")
	check(absf(((boxes[0][0]) as Transform3D).origin.y - 1.5) < 0.05, "assentada no chão")
	# Numa obra: desenhado pela cena do modelo, com corpo; a mira acha.
	var s := _store("teste:cn_modelo")
	var t := s.planet
	var c := _land(t)
	var b := s.builds()
	var o := b.new_obra(c, t.height_dir(c), "Com modelo")
	eq(b.add_piece(o, p), 0, "a peça de modelo entra na obra")
	var fr := LocalFrame.at_global(t.spec, c, t.height_dir(c))
	var bv := BuildView.new()
	bv.setup(t, fr, b)
	bv.flush(Vector3.ZERO)
	eq(bv.body_count(), 1, "com colisão")
	var meshes := bv.find_children("*", "MeshInstance3D", true, false).filter(func(m: MeshInstance3D) -> bool: return m.mesh == bm or (m.mesh != null and m.mesh.get_aabb().size.distance_to(Vector3(2, 3, 1)) < 0.05))
	check(not meshes.is_empty(), "o modelo é desenhado com a malha dele")
	check(not WorldBuilds.pick(o, Vector3(10, 1.5, -6), Vector3(0, 0, 1)).is_empty(), "a mira do criador acha o modelo")
	bv.free()
	# Guarda como planta e põe de novo.
	b.user_plants_path = PLANTAS
	var pid := b.save_blueprint(o, "Com modelo")
	var o2 := b.place_blueprint(b.blueprints()[pid], PlanetMath.normalized(fr.to_global(Vector3(80, 0, 0))), t.height_dir(c))
	eq(str(o2.pecas[0].tipo), "modelo:caixa", "a planta leva o modelo")
	# Sem o arquivo, a peça não quebra o mundo: só não desenha.
	WorldBuilds._models.erase("modelo:caixa")
	check(WorldBuilds.piece_boxes(p).is_empty(), "modelo que sumiu: sem caixa")
	check(WorldBuilds.model_instance("modelo:caixa") == null, "e sem desenho")
	for k in WorldBuilds._scenes:
		(WorldBuilds._scenes[k].cena as Node).free()
	WorldBuilds._scenes.clear()
	WorldBuilds._models.clear()


## CN-10: simples, avançado e especialista mexem nos mesmos dados (a obra gravada e as regras do mundo).
func test_construcao_tres_modos() -> void:
	wipe(ROOT)
	var s := _store("teste:cn_modos")
	var t := s.planet
	var c := _land(t)
	var k := _fake_pm(s, c)
	var cm: CreatorMode = k.cm
	var b := s.builds()
	var o := b.place_blueprint(b.blueprints()["casa_de_pedra"], c, t.height_dir(c))
	s.save_builds()
	var oid := str(o.id)
	cm._b_last = {"obra_mira": oid, "obra": oid}
	var panel := cm.open_panel()
	check(panel != null and panel.get_parent() != null, "O abre o painel da obra")
	eq(panel.obra(), o, "o painel mostra a mesma obra")
	# Simples: H muda o modo; o painel mostra a mudança nos três modos.
	cm._cycle_obra(true)
	panel.refresh()
	var modo_agora := str(o.modo)
	check(panel._summary.text.contains("Modo: " + modo_agora), "o resumo (simples) mostra o modo novo")
	check(panel._json.text.contains("\"modo\": \"%s\"" % modo_agora), "o JSON (especialista) também")
	# Avançado: nome e função pelos campos.
	panel._name.text = "Casa do teste"
	var funcs: Array = (WorldBuilds.cfg().funcoes as Dictionary).keys()
	panel._func.select(funcs.find("ferraria") + 1)
	panel.apply_advanced()
	eq(str(o.nome), "Casa do teste", "o avançado muda o nome")
	eq(str(o.funcao), "ferraria", "e a função")
	check(panel._json.text.contains("Casa do teste"), "e o JSON já mostra")
	eq(cm.history.undo(), "Obra (avançado)", "desfazer")
	eq(str(b.get_obra(oid).funcao), "casa", "volta a função")
	cm.history.redo()
	o = b.get_obra(oid)
	panel.refresh()
	# Especialista: JSON errado não muda nada; certo muda; id não muda.
	var d: Dictionary = JSON.parse_string(panel._json.text)
	d.pecas[0].tipo = "inexistente"
	d.nome = "Pelo JSON"
	var r := panel.apply_json(JSON.stringify(d))
	check(not bool(r.ok) and str(r.erros).contains("inexistente"), "tipo de peça que não existe: recusa (%s)" % str(r.erros))
	eq(str(b.get_obra(oid).nome), "Casa do teste", "e nada mudou")
	check(not bool(panel.apply_json("{ isto não é json").ok), "JSON quebrado: recusa")
	d.pecas[0].tipo = "piso"
	d.pecas[0].escala = [2, 1, 2]
	r = panel.apply_json(JSON.stringify(d))
	check(bool(r.ok), "JSON certo vale (%s)" % str(r.erros))
	o = b.get_obra(oid)
	eq(str(o.nome), "Pelo JSON", "o nome veio do JSON")
	eq(WorldBuilds._v3(o.pecas[0].escala), Vector3(2, 1, 2), "e a escala da peça")
	d.id = "obra_999"
	check(not bool(panel.apply_json(JSON.stringify(d)).ok), "o id não muda pelo JSON")
	d.id = oid
	d.pecas[0].escala = [0, 1, 1]
	check(not bool(panel.apply_json(JSON.stringify(d)).ok), "escala zero é recusada")
	# Regras do mundo: avançado (campos) e especialista (JSON), com desfazer; valem e gravam.
	(panel._rule_spins["raio_obra_m"] as SpinBox).value = 10.0
	panel.apply_rules_advanced()
	near(b.rule("raio_obra_m"), 10.0, 0.001, "raio da obra mudou pelo avançado")
	var far := PlanetMath.normalized(LocalFrame.at_global(t.spec, c).to_global(Vector3(25, 0, 0)))
	check(b.obra_near(far).is_empty(), "e vale: 25 m da casa já é outra obra")
	var rr := panel.apply_rules_json("{\"grade_m\": 99}")
	check(not bool(rr.ok), "regra fora do limite: recusa (%s)" % str(rr.erros))
	check(not bool(panel.apply_rules_json("{\"voar\": 1}").ok), "regra desconhecida: recusa")
	check(bool(panel.apply_rules_json("{\"raio_obra_m\": 10, \"grade_m\": 0.5}").ok), "regras pelo JSON")
	near(b.rule("grade_m"), 0.5, 0.001, "grade de meio metro")
	var s2 := WorldStore.open("teste:cn_modos", ROOT)
	near(s2.builds().rule("grade_m"), 0.5, 0.001, "regras gravadas no mundo")
	eq(str(s2.builds().get_obra(oid).nome), "Pelo JSON", "e a obra também")
	eq(cm.history.undo(), "Regras de construção", "desfazer as regras")
	near(b.rule("grade_m"), 1.0, 0.001, "a grade volta")
	panel.close()
	check(cm.panel == null, "fechar o painel")
	_free_pm(k)


## FM-07: clima e luz por lugar — tempo fixo (chuva, neblina, neve…) e hora fixa ou com ciclo; o de
## raio menor vale; acontecimento manda mais por um tempo; grava; o criador aplica e desfaz.
func test_mundos_clima_por_lugar() -> void:
	wipe(ROOT)
	var s := _store("teste:fm07")
	var t := s.planet
	var c := _land(t)
	var fr := LocalFrame.at_global(t.spec, c, t.height_dir(c))
	var g := PlanetGround.new(t, fr)
	var nat := g.place_climate(0.0, 0.0)
	check(not nat.has("imposto") and not nat.has("hora_fixa"), "sem clima do criador, o lugar é o natural")
	var big := s.set_place_climate(c, 2000.0, "neve", 6.0)
	eq(str(big.tempo), "neve", "clima grande: neve")
	var far := PlanetMath.normalized(fr.to_global(Vector3(900, 0, 0)))
	var small := s.set_place_climate(far, 300.0, "neblina", -1.0)
	var pc := g.place_climate(0.0, 0.0)
	eq(str(pc.get("imposto", "")), "neve", "no meio: neve")
	near(float(pc.get("hora_fixa", -1.0)), 6.0, 0.001, "e seis da manhã fixas")
	var pc2 := g.place_climate(900.0, 0.0)
	eq(str(pc2.get("imposto", "")), "neblina", "dentro do pequeno (dentro do grande): vale o menor")
	check(not pc2.has("hora_fixa"), "com o ciclo do dia")
	check(not g.place_climate(5000.0, 0.0).has("imposto"), "fora dos dois: natural")
	# A simulação usa: o tempo do lugar e a hora fixa (o sol do PlanetMode segue a hora).
	var reg := make_registry("fm07")
	var w := make_world(reg)
	w.world_time = 0.0
	w.set_terrain(g, Vector2.ZERO)
	w.refresh_weather()
	check(bool(w.weather.get("neve", false)) and str(w.weather.get("imposto", "")) == "neve", "a simulação está na neve (%s)" % str(w.weather.get("descricao", "")))
	near(float(w.weather.get("hora", -1.0)), 6.0, 0.001, "às seis")
	w.impose_weather("tempestade", 60.0)
	eq(str(w.weather.get("imposto", "")), "tempestade", "um acontecimento manda mais, por um tempo")
	w.dispose()
	# Neblina imposta tem neblina.
	var nb := WeatherSystem.imposed("neblina", WeatherSystem.new(1).at({"t": 15.0, "umidade": 0.5}, Vector3.ZERO, 0.0))
	check(float(nb.get("neblina", 0.0)) > 0.5, "neblina imposta deixa o ar enevoado")
	# Clicar dentro com tempo novo troca aquele; natural + ciclo apaga.
	var rep := s.set_place_climate(far, 50.0, "chuva", 18.0)
	eq(str(rep.id), str(small.id), "trocar o clima do lugar mantém o mesmo círculo")
	near(float(rep.raio), 300.0, 0.001, "e o raio dele")
	check(s.set_place_climate(far, 50.0, "", -1.0).has("apagado"), "natural + ciclo apaga o do lugar")
	eq(s.place_climates().size(), 1, "sobra o grande")
	check(s.set_place_climate(c, 50.0, "fogo_do_céu", -1.0).is_empty(), "tempo que não existe é recusado")
	# Grava.
	var s2 := WorldStore.open("teste:fm07", ROOT)
	eq(str(s2.planet.climate_at(c).get("tempo", "")), "neve", "reabrindo, o clima do lugar continua")
	# Pelo modo criador, com desfazer.
	var k := _fake_pm(s2, c)
	var cm: CreatorMode = k.cm
	cm.set_toolset("terreno")
	cm.tool = 10
	eq(cm.tool_id(), "clima", "a tecla − escolhe Clima e luz")
	cm.c_tempo = CreatorMode.TEMPO_ROT.find("tempestade")
	cm.c_hora = CreatorMode.HORAS.find(21.0)
	cm.radius = 150.0
	var r := cm.apply_climate_at(far)
	eq(str(r.get("tempo", "")), "tempestade", "aplicou a tempestade")
	near(float(s2.planet.climate_at(far).get("hora", -1.0)), 21.0, 0.001, "com hora fixa às 21 h")
	eq(cm.history.undo(), "Clima e luz", "desfazer")
	check(str(s2.planet.climate_at(far).get("tempo", "")) == "neve", "volta ao que era (dentro do grande, neve)")
	_free_pm(k)


## FM-09: editor de lugares — nome, descrição, área, ligações (dos dois lados), mover; vale até no
## universo que vem com a FORJA (fica no estado do universo); a viagem usa a ligação.
func test_mundos_editor_de_lugares() -> void:
	wipe(ROOT)
	var k := _planet_session(941)
	var us: UniverseSession = k.us
	var ws: WorldStore = k.ws
	var rid := str(k.rid)
	check(bool(us.add_region("Porto Claro", "cidade").ok), "um segundo lugar")
	us.attach_planet(ws)
	var rid2 := ""
	for r in us.regions():
		if str(r.id) != rid:
			rid2 = str(r.id)
	check(not us.region_planet(rid2).is_empty(), "o segundo lugar está no planeta")
	# Recusas.
	check(not bool(us.edit_place(rid, {"nome": "  "}).ok), "nome vazio: recusa")
	check(not bool(us.edit_place(rid, {"raio_m": 5.0}).ok), "área pequena demais: recusa")
	check(not bool(us.edit_place(rid, {"ligacoes": ["nao_existe"]}).ok), "ligação com lugar que não existe: recusa")
	check(not bool(us.edit_place(rid, {"ligacoes": [rid]}).ok), "ligar consigo mesmo: recusa")
	# Editar.
	var r1 := us.edit_place(rid, {"nome": "Vale Novo", "descricao": "Um vale de pedra com um rio no meio.", "raio_m": 800.0, "ligacoes": [rid2]})
	check(bool(r1.ok) and "nome" in r1.mudou and "ligacoes" in r1.mudou, "lugar editado (%s)" % str(r1))
	eq(str(us.region(rid).nome), "Vale Novo", "renomeado")
	eq(str(us.region(rid).descricao), "Um vale de pedra com um rio no meio.", "com descrição")
	check(rid2 in us.region(rid).ligacoes and rid in us.region(rid2).ligacoes, "a ligação vale dos dois lados")
	check(us.linked(rid, rid2) and us.linked(rid2, rid), "ligados")
	eq(str(us.region_planet(rid).nome), "Vale Novo", "o lugar do planeta mostra o nome novo")
	near(float(us.region_planet(rid).raio), 800.0, 0.001, "e a área nova")
	var cron := (us.state.data.cronologia as Array).filter(func(x: Dictionary) -> bool: return str(x.get("tipo", "")) == "lugar")
	check(cron.any(func(x: Dictionary) -> bool: return str(x.texto).contains("Vale Novo")) and cron.any(func(x: Dictionary) -> bool: return str(x.texto).contains("caminho")), "a crônica conta o nome novo e o caminho")
	# A viagem por terra entre lugares ligados anda como em estrada.
	var rec: Dictionary = us.instances()[str(k.people[0])]
	var a := PlanetMath.of(us.region_planet(rid).dir)
	var b := PlanetMath.of(us.region_planet(rid2).dir)
	var p0 := us.plan_planet_trip(rec, a, b, false)
	var p1 := us.plan_planet_trip(rec, a, b, true)
	check(p0.has("horas") and p1.has("horas"), "há caminho entre os dois")
	if p0.has("horas") and p1.has("horas"):
		check(float(p1.horas) <= float(p0.horas) + 1e-6, "ligados, a viagem não demora mais (%.2f h × %.2f h)" % [float(p1.horas), float(p0.horas)])
		check((p1.avaliados as Array).any(func(t: Dictionary) -> bool: return str(t.nome).contains("estrada")), "a pé, pelo caminho conhecido")
	# Desligar tira dos dois lados.
	check(bool(us.edit_place(rid2, {"ligacoes": []}).ok), "desligar")
	check(not us.linked(rid, rid2), "desligado dos dois lados")
	# Mover: para uns 3 km dali; quem mora vai junto (posições relativas); não move lugar carregado.
	var fr := LocalFrame.at_global(ws.planet.spec, a)
	var dn := PlanetMath.normalized(fr.to_global(Vector3(3000, 0, 0)))
	if ws.planet.height_dir(dn) < 0.0:
		dn = PlanetMath.normalized(fr.to_global(Vector3(-3000, 0, 0)))
	check(not bool(us.move_place(rid, dn, {rid: true}).ok), "lugar carregado de corpo inteiro não muda de posição")
	var mv := us.move_place(rid, dn)
	check(bool(mv.get("ok", false)), "mudou de lugar (%s)" % str(mv.get("erro", "")))
	if bool(mv.get("ok", false)):
		check(PlanetMath.angle(PlanetMath.of(us.region_planet(rid).dir), dn) < 1e-9, "o lugar agora é o ponto novo")
		eq(str(us.region_planet(rid).id), "pl_%d" % PlanetPlaces.cell_key(dn), "na célula de lugar do ponto novo")
		var pp := PlanetPlaces.new(ws.planet)
		pp.set_fixed(ws.meta.regioes_planeta)
		var found := pp.near(dn, 2000.0).filter(func(x: Dictionary) -> bool: return str(x.id) == str(us.region_planet(rid).id))
		check(found.size() == 1 and str(found[0].nome) == "Vale Novo", "o planeta tem o lugar no ponto novo, com o nome novo")
		check(not bool(us.move_place(rid2, dn).ok), "outro lugar não vai para a mesma célula")
	# Grava (no estado do universo e no mundo).
	us.save()
	var us2 := UniverseSession.open(k.reg, str(k.uid), ROOT)
	eq(str(us2.region(rid).nome), "Vale Novo", "reabrindo, o nome editado continua")
	var ws2 := WorldStore.open(str(k.uid), ROOT)
	eq(str(ws2.meta.regioes_planeta[rid].nome), "Vale Novo", "e o lugar do planeta também")
