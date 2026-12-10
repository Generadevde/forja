extends ForjaTest
## Meu Universo (pedido do criador, 10/12/2026): universo vivo e planeta são uma coisa só. Você é
## uma instância do universo; quem mora na região aparece quando você chega à cidade dela; o tempo
## corre enquanto você anda (decisões de partir, treinos, disputas, descobertas); passar o tempo,
## viajar e aprovar técnicas dentro do mundo; salvar e reabrir igual; mundos planos antigos abrem
## no planeta sem perder nada.

const ROOT := "user://teste_meu_universo"
const U := "base:universo.exemplos"


func _session(reg: ContentRegistry) -> UniverseSession:
	wipe(ROOT)
	var r := UniverseWorld.ensure_planet(U, ROOT)
	check(bool(r.ok) and bool(r.criado), "sem mundo: nasce o planeta")
	return UniverseSession.open(reg, U, ROOT)


## Um mundo físico no lugar de uma região (como o PlanetMode faz) e você nele.
func _world(s: UniverseSession, reg: ContentRegistry, rid: String) -> Dictionary:
	var spec := s.planet.planet.spec
	var d := PlanetMath.of(s.region_planet(rid).dir)
	var fr := LocalFrame.at_global(spec, PlanetMath.scale(d, spec.radius()))
	var g := PlanetGround.new(s.planet.planet, fr)
	var w := SimWorld.new(reg, U)
	w.arena_radius = 1.0e9
	w.set_terrain(g, Vector2.ZERO)
	return {"w": w, "fr": fr, "g": g}


func _spawn_player(w: SimWorld, s: UniverseSession, iid: String, pos: Vector3) -> EntityState:
	var e := w.restore_entity(s.instances()[iid], true)
	e.position = pos
	e.controller = "jogador"
	e.memory.inst_id = iid
	return e


func _run(uw: UniverseWorld, w: SimWorld, focus: EntityState, seconds: float) -> Array:
	var out := []
	var dt := 1.0 / 30.0
	for k in int(seconds * 30.0):
		w.step(w.clock.step(dt))
		out += uw.tick(dt, focus.position)
	return out


func test_aceite_entro_encontro_pego_passo_um_dia_salvo_e_reabro() -> void:
	var reg := make_registry()
	var s := _session(reg)
	var me := s.add_instance("base:entidade.aprendiz", "varn", Vector3(2, 0, 2))
	var neighbor := s.add_instance("base:entidade.habitante", "varn", Vector3(-4, 0, 3))
	var far_one := s.add_instance("base:entidade.aprendiz", "bosque_antigo")
	var sword := s.place_item("base:item.espada_simples", "varn", Vector3(1, 0, -2))
	eq(s.save(), OK, "universo salvo")
	var m := _world(s, reg, "varn")
	var w: SimWorld = m.w
	var uw := UniverseWorld.new(s, w, m.fr)
	var y: float = (m.g as PlanetGround).surface_at(0.0, 0.0)
	var p := _spawn_player(w, s, me, Vector3(0, y + 0.2, 0))
	uw.attach_player(p, me)
	# Você é a instância: está no mundo, não na região (ninguém duplicado).
	eq(str(s.instances()[me].regiao), "", "a sua instância saiu da região para o mundo")
	check(not me in s.instances_in("varn"), "a região não carrega você de novo")
	eq(s.player_iid(), me, "o universo sabe quem você é")
	# Chegou à cidade: quem mora lá aparece; a espada está no chão.
	_run(uw, w, p, 1.5)
	check(uw.presence.live.has("varn"), "Varn de corpo inteiro")
	var mine := w.entities.filter(func(e: EntityState) -> bool: return str(e.memory.get("inst_id", "")) == me)
	eq(mine.size(), 1, "você uma vez só no mundo")
	var nb := w.entities.filter(func(e: EntityState) -> bool: return str(e.memory.get("inst_id", "")) == neighbor)
	eq(nb.size(), 1, "encontrou quem mora lá")
	check(w.items.items.has(sword), "a espada de Varn está lá")
	if not w.items.items.has(sword):
		w.dispose()
		return
	# Pega a espada: ela passa a ser da sua instância (na história).
	var se: EntityState = w.items.items[sword].entidade
	p.position = se.position + Vector3(0.6, 0.1, 0.0)
	var res := w.items.pick_up(p, w.items.items[sword])
	check(w.items.items[sword].portador == p, "pegou a espada (%s)" % res)
	# Passa um dia pelo painel: os outros vivem; a crônica conta.
	var t0 := s.now()
	var rep := uw.advance_hours(24.0, 11)
	near(s.now() - t0, 86400.0, 1.0, "um dia do universo")
	var others := (rep.novos as Array).filter(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "rotina" and str(c.get("regiao", "")) == "bosque_antigo")
	check(not others.is_empty(), "a crônica conta o que os outros fizeram (%s)" % str((rep.novos as Array).map(func(c: Dictionary) -> String: return str(c.texto))))
	check(float(s.instances()[far_one].get("sim_ate", 0.0)) >= s.now() - 1.0, "quem estava longe viveu o dia")
	check(p in w.entities and w.items.items.has(sword) and w.items.items[sword].portador == p, "você e a espada continuam com você depois do dia")
	_run(uw, w, p, 1.5)
	eq(w.entities.filter(func(e: EntityState) -> bool: return str(e.memory.get("inst_id", "")) == neighbor).size(), 1, "o vizinho voltou (uma vez só)")
	# Salva e reabre: tudo igual.
	p.props.set_base("forca", 33.0)
	eq(uw.save_all(), OK, "salvou tudo")
	var day := s.day()
	var s2 := UniverseSession.open(make_registry("lib2"), U, ROOT)
	eq(s2.day(), day, "mesmo dia")
	eq(s2.player_iid(), me, "você continua sendo você")
	var rec2: Dictionary = s2.instances()[me]
	near(float(rec2.props.base.forca), 33.0, 0.01, "com o que mudou em você")
	eq(str(s2.items()[sword].get("portador_inst", "")), me, "a espada é sua na história")
	eq(str(s2.items()[sword].get("regiao", "x")), "", "e não está mais em Varn")
	check(not s2.instances_in("varn").has(me) and s2.instances_in("varn").has(neighbor), "Varn sem você e com o vizinho")
	check(rec2.has("mundo"), "você está no mundo, no ponto em que salvou")
	w.dispose()
	# Reabrindo o mundo: você volta com a espada.
	var m2 := _world(s2, reg, "varn")
	var w2: SimWorld = m2.w
	var uw2 := UniverseWorld.new(s2, w2, m2.fr)
	var p2 := _spawn_player(w2, s2, me, Vector3(0, (m2.g as PlanetGround).surface_at(0, 0) + 0.2, 0))
	uw2.attach_player(p2, me)
	check(w2.items.items.has(sword) and w2.items.items[sword].portador == p2, "reabriu com a espada na mão")
	_run(uw2, w2, p2, 1.5)
	eq(w2.entities.filter(func(e: EntityState) -> bool: return str(e.memory.get("inst_id", "")) == me).size(), 1, "sem cópia sua na região")
	w2.dispose()
	wipe(ROOT)


func test_a_vida_corre_enquanto_voce_anda() -> void:
	var reg := make_registry()
	var s := _session(reg)
	var me := s.add_instance("base:entidade.aprendiz", "varn")
	var other := s.add_instance("base:entidade.aprendiz", "bosque_antigo")
	var m := _world(s, reg, "varn")
	var w: SimWorld = m.w
	var uw := UniverseWorld.new(s, w, m.fr)
	uw.time_scale = 3600.0                      # para o teste: 1 s de jogo = 1 h do universo
	var p := _spawn_player(w, s, me, Vector3(0, (m.g as PlanetGround).surface_at(0, 0) + 0.2, 0))
	uw.attach_player(p, me)
	var t0 := s.now()
	var sim0 := float(s.instances()[other].get("sim_ate", t0))
	_run(uw, w, p, 30.0)
	check(s.now() - t0 > 86400.0, "o relógio do universo correu na escala (%.1f h)" % ((s.now() - t0) / 3600.0))
	check(float(s.instances()[other].get("sim_ate", sim0)) > sim0, "a região longe viveu sem passar pela tela do Universo (P-126)")
	check((s.state.data.cronologia as Array).any(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "rotina"), "e isso está na crônica")
	w.dispose()
	wipe(ROOT)


func test_tecnicas_aprovadas_dentro_do_mundo() -> void:
	var reg := make_registry()
	var s := _session(reg)
	var me := s.add_instance("base:entidade.aprendiz", "varn")
	var away := s.add_instance("base:entidade.aprendiz", "bosque_antigo")
	var pid := str((s.instances()[away].poderes as Array)[0].def_id) if not (s.instances()[away].poderes as Array).is_empty() else ""
	check(not pid.is_empty(), "o aprendiz tem um poder")
	if pid.is_empty():
		return
	var app := {"id": "tec_teste", "nome": "Técnica de teste", "passos": []}
	s.instances()[away].evolucao.pendentes = {pid: [app.duplicate(true)]}
	var m := _world(s, reg, "varn")
	var w: SimWorld = m.w
	var uw := UniverseWorld.new(s, w, m.fr)
	var p := _spawn_player(w, s, me, Vector3(0, (m.g as PlanetGround).surface_at(0, 0) + 0.2, 0))
	uw.attach_player(p, me)
	var pend := uw.pending_all()
	check(pend.any(func(x: Dictionary) -> bool: return str(x.iid) == away and str(x.app.id) == "tec_teste"), "a técnica de quem está longe aparece no painel (P-104)")
	check(uw.decide(away, pid, "tec_teste", true), "aprovada de dentro do mundo")
	check(((s.instances()[away].evolucao.get("aplicacoes", {}) as Dictionary).get(pid, []) as Array).any(func(a: Dictionary) -> bool: return str(a.id) == "tec_teste"), "e passou a valer na instância")
	# A sua (no corpo): nova técnica proposta durante o jogo vira aviso.
	var mypid := str(p.powers[0].def.get("id", "")) if not p.powers.is_empty() else ""
	if not mypid.is_empty():
		p.evo.pendentes = {mypid: [{"id": "tec_minha", "nome": "Minha técnica", "passos": []}]}
		var evs := _run(uw, w, p, 3.5)
		check(evs.any(func(e: Dictionary) -> bool: return str(e.get("tipo", "")) == "tecnica" and str(e.tecnica) == "Minha técnica"), "aviso de técnica nova durante o jogo")
		uw.decide(me, mypid, "tec_minha", false)
		check(((p.evo.get("pendentes", {}) as Dictionary).get(mypid, []) as Array).is_empty(), "recusada: sai da lista")
	w.dispose()
	wipe(ROOT)


func test_item_largado_longe_fica_no_chao_do_planeta() -> void:
	var reg := make_registry()
	var s := _session(reg)
	var me := s.add_instance("base:entidade.aprendiz", "varn")
	var sword := s.place_item("base:item.espada_simples", "varn", Vector3(1, 0, 0))
	var m := _world(s, reg, "varn")
	var w: SimWorld = m.w
	var uw := UniverseWorld.new(s, w, m.fr)
	var g: PlanetGround = m.g
	var p := _spawn_player(w, s, me, Vector3(0, g.surface_at(0, 0) + 0.2, 0))
	uw.attach_player(p, me)
	_run(uw, w, p, 1.5)
	if not w.items.items.has(sword):
		check(false, "espada no mundo")
		w.dispose()
		return
	w.items.pick_up(p, w.items.items[sword])
	# Leva a espada para longe e larga lá.
	p.position = Vector3(1500, g.surface_at(1500, 0) + 0.2, 0)
	_run(uw, w, p, 1.5)
	check(not uw.presence.live.has("varn"), "Varn saiu do mundo")
	w.items.drop(p, w.items.items[sword])
	eq(uw.save_all(), OK, "salvou")
	check(s.items()[sword].has("solto"), "a espada ficou solta no chão do planeta, onde você largou")
	eq(str(s.items()[sword].get("regiao", "x")), "", "não é mais de Varn")
	# Longe dela, volta a ser dado; perto de novo, aparece no mesmo lugar.
	p.position = Vector3(4000, g.surface_at(4000, 0) + 0.2, 0)
	_run(uw, w, p, 3.5)
	check(not w.items.items.has(sword), "longe: só dado")
	p.position = Vector3(1490, g.surface_at(1490, 0) + 0.2, 0)
	_run(uw, w, p, 3.5)
	check(w.items.items.has(sword), "voltou perto: a espada está lá")
	if w.items.items.has(sword) and w.items.items[sword].entidade != null:
		near(Vector2(w.items.items[sword].entidade.position.x - 1500.0, w.items.items[sword].entidade.position.z).length(), 0.0, 3.0, "no mesmo lugar")
	w.dispose()
	wipe(ROOT)


func test_mundo_plano_antigo_abre_no_planeta_sem_perder_nada() -> void:
	var reg := make_registry()
	wipe(ROOT)
	var flat := WorldStore.open(U, ROOT, 4242, "epico", "plano")
	flat.save_meta()
	var s := UniverseSession.open(reg, U, ROOT)
	var iid := s.add_instance("base:entidade.aprendiz", "varn")
	var walker := s.add_instance("base:entidade.habitante", "varn")
	var sword := s.place_item("base:item.espada_simples", "varn", Vector3(2, 0, 1))
	s.items()[sword].portador_inst = iid
	s.items()[sword].estado = "inventario"
	s.state.add_chronicle({"dia": s.day(), "tipo": "teste", "texto": "algo que aconteceu antes"})
	var tr := s.start_travel(walker, "bosque_antigo", "visitar")
	check(bool(tr.ok), "alguém na estrada antes da migração")
	var chron_n := (s.state.data.cronologia as Array).size()
	eq(s.save(), OK, "universo com mundo plano")
	var r := UniverseWorld.ensure_planet(U, ROOT)
	check(bool(r.ok) and bool(r.migrado), "o mundo plano foi guardado e nasceu o planeta")
	var ws := WorldStore.open(U, ROOT)
	check(ws.is_planet(), "agora abre no planeta")
	eq(int(ws.meta.seed), 4242, "com a mesma seed")
	var old_dir := UniverseState.dir_for(U, ROOT).path_join(str(ws.meta.get("mundo_plano_antigo", "")))
	check(FileAccess.file_exists(old_dir.path_join("mundo.json")), "o mundo plano antigo continua no disco (%s)" % old_dir)
	var s2 := UniverseSession.open(reg, U, ROOT)
	check(s2.instances().has(iid) and str(s2.instances()[iid].regiao) == "varn", "as instâncias não mudaram")
	eq(str(s2.items()[sword].get("portador_inst", "")), iid, "os itens também (a espada continua com quem tinha)")
	eq((s2.state.data.cronologia as Array).size(), chron_n, "a crônica inteira continua")
	check(s2.instances()[walker].has("viagem") and str(s2.instances()[walker].viagem.para) == "bosque_antigo", "quem estava na estrada continua viajando")
	check(not s2.region_planet("varn").is_empty(), "as regiões ganharam lugar no planeta")
	var again := UniverseWorld.ensure_planet(U, ROOT)
	check(bool(again.ok) and not bool(again.migrado) and not bool(again.criado), "abrir de novo não mexe em nada")
	wipe(ROOT)


func test_mandar_viajar_e_trocar_de_personagem() -> void:
	var reg := make_registry()
	var s := _session(reg)
	var me := s.add_instance("base:entidade.aprendiz", "varn")
	var friend := s.add_instance("base:entidade.aprendiz", "varn", Vector3(3, 0, 0))
	var m := _world(s, reg, "varn")
	var w: SimWorld = m.w
	var uw := UniverseWorld.new(s, w, m.fr)
	var p := _spawn_player(w, s, me, Vector3(0, (m.g as PlanetGround).surface_at(0, 0) + 0.2, 0))
	uw.attach_player(p, me)
	_run(uw, w, p, 1.5)
	check(uw.live_entity(friend) != null, "o amigo está de corpo inteiro")
	var r := uw.send_travel(friend, "bosque_antigo")
	check(bool(r.ok), "mandou viajar de dentro do mundo (%s)" % r.get("erro", ""))
	check(s.instances()[friend].has("viagem") and str(s.instances()[friend].regiao) == "", "partiu (saiu de Varn)")
	check(not uw.send_travel(me, "bosque_antigo").ok, "você mesmo vai pelo painel de regiões")
	var sw := uw.switch_to(friend)
	check(bool(sw.ok), "trocou de personagem")
	eq(s.player_iid(), friend, "agora você é o amigo")
	eq(str(s.instances()[me].regiao), "varn", "quem você era ficou em Varn (região mais perto)")
	w.dispose()
	wipe(ROOT)


## Etapa 1 do pedido de direção (MU — critério de aceite): entro no Meu Universo, vou PELO MAPA até
## a cidade de outra região (viajando: o tempo passa), encontro um morador, PEGO UM ITEM DELE (E perto
## de quem carrega: ele me dá), passo 1 dia, vejo na crônica o que os outros fizeram, salvo, reabro
## e está tudo igual — sem nenhuma tela separada.
func test_aceite_etapa1_pelo_mapa_e_item_de_um_morador() -> void:
	ForjaUUID.set_test_seed(11)                 # seed fixa (pedido de direção, revisão final)
	var reg := make_registry()
	var s := _session(reg)
	var me := s.add_instance("base:entidade.aprendiz", "varn", Vector3(2, 0, 2))
	var resident := s.add_instance("base:entidade.habitante", "bosque_antigo", Vector3(3, 0, 1))
	var far_one := s.add_instance("base:entidade.aprendiz", "ruinas_kael")
	var sword := s.place_item("base:item.espada_simples", "bosque_antigo", Vector3.ZERO)
	s.items()[sword].portador_inst = resident
	s.items()[sword].mao = "mao_d"
	s.items()[sword].estado = "mao"
	eq(s.save(), OK, "universo salvo")
	var m := _world(s, reg, "varn")
	var w: SimWorld = m.w
	var uw := UniverseWorld.new(s, w, m.fr)
	var p := _spawn_player(w, s, me, Vector3(0, (m.g as PlanetGround).surface_at(0.0, 0.0) + 0.2, 0))
	uw.attach_player(p, me)
	_run(uw, w, p, 1.0)
	# Pelo mapa: os destinos do mapa (os mesmos que o PlanetMode mostra no globo e na lista) e o
	# mesmo caminho do botão "Viajar até lá" (PlanetMode.go_region → UniverseWorld.go_to).
	var dests := uw.map_destinations(p.position)
	var bosque := dests.filter(func(t: Dictionary) -> bool: return str(t.tipo) == "regiao" and str(t.rid) == "bosque_antigo")
	check(bosque.size() == 1, "o Bosque Antigo está no mapa")
	check(dests.any(func(t: Dictionary) -> bool: return str(t.tipo) == "lugar"), "e lugares do planeta também")
	var t0 := s.now()
	var trip := uw.trip("bosque_antigo", p.position)
	check(bool(trip.ok) and float(trip.horas) > 0.0, "o mapa calcula a viagem (%s)" % trip)
	var r := uw.go_to("bosque_antigo", p.position, s.planet, "teste", true)
	check(bool(r.ok), "foi pelo mapa, viajando (%s)" % r)
	check(s.now() - t0 >= float(trip.horas) * 3600.0 - 1.0, "o tempo da viagem passou para todo mundo")
	check((s.planet.meta.posicoes as Dictionary).has("teste"), "a chegada ficou gravada")
	var arrive := PlanetMath.of(s.instances()[me].mundo.dir)
	check(PlanetMath.angle(arrive, PlanetMath.of(s.region_planet("bosque_antigo").dir)) * s.planet.planet.spec.radius() < 200.0, "você está na cidade do Bosque Antigo")
	w.dispose()
	# O mundo recarrega lá (como a arena faz depois do mapa).
	var spec := s.planet.planet.spec
	var fr := LocalFrame.at_global(spec, PlanetMath.scale(arrive, spec.radius()))
	var g := PlanetGround.new(s.planet.planet, fr)
	var w2 := SimWorld.new(reg, U)
	w2.arena_radius = 1.0e9
	w2.set_terrain(g, Vector2.ZERO)
	var uw2 := UniverseWorld.new(s, w2, fr)
	var p2 := _spawn_player(w2, s, me, Vector3(0, g.surface_at(0.0, 0.0) + 0.2, 0))
	uw2.attach_player(p2, me)
	_run(uw2, w2, p2, 1.5)
	var res := w2.entities.filter(func(e: EntityState) -> bool: return str(e.memory.get("inst_id", "")) == resident)
	eq(res.size(), 1, "encontrou o morador")
	if res.is_empty():
		w2.dispose()
		return
	var nb: EntityState = res[0]
	check(w2.items.items.has(sword) and w2.items.items[sword].portador == nb, "com a espada na mão")
	# Pegar dele: E perto de quem carrega pede; quem confia em você dá.
	p2.position = nb.position + Vector3(1.0, 0.1, 0.0)
	p2.intent.pick_pressed = true
	w2.step(w2.clock.step(1.0 / 30.0))
	check(str(p2.memory.get("item_msg", "")).contains("te deu"), "pediu e ganhou: %s" % p2.memory.get("item_msg", ""))
	check(w2.items.items[sword].portador == p2, "a espada é sua agora")
	# 1 dia pelo painel: os outros vivem, a crônica conta.
	var rep := uw2.advance_hours(24.0, 21)
	var others := (rep.novos as Array).filter(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "rotina")
	check(not others.is_empty(), "a crônica conta o que os outros fizeram (%s)" % str((rep.novos as Array).map(func(c: Dictionary) -> String: return str(c.texto))))
	check(float(s.instances()[far_one].get("sim_ate", 0.0)) >= s.now() - 1.0, "quem estava longe viveu o dia")
	eq(uw2.save_all(), OK, "salvou")
	var day := s.day()
	var s2 := UniverseSession.open(make_registry("lib_e1"), U, ROOT)
	eq(s2.day(), day, "reabriu no mesmo dia")
	eq(s2.player_iid(), me, "você continua sendo você")
	eq(str(s2.items()[sword].get("portador_inst", "")), me, "com a espada do morador")
	check(s2.instances_in("bosque_antigo").has(resident), "o morador continua em casa")
	check(PlanetMath.angle(PlanetMath.of(s2.instances()[me].mundo.dir), arrive) * spec.radius() < 300.0, "e você onde estava")
	w2.dispose()
	wipe(ROOT)


## MU-06: fora de ação o tempo corre na escala do universo (padrão 1 s = 1 min); combate ou alguém
## hostil perto volta a 1:1; descansar passa o tempo (não com perigo por perto); a escala é do universo.
func test_escala_de_tempo_e_descanso() -> void:
	var reg := make_registry()
	var s := _session(reg)
	var me := s.add_instance("base:entidade.aprendiz", "varn", Vector3(2, 0, 2))
	var m := _world(s, reg, "varn")
	var w: SimWorld = m.w
	var uw := UniverseWorld.new(s, w, m.fr)
	var y: float = (m.g as PlanetGround).surface_at(0.0, 0.0)
	var p := _spawn_player(w, s, me, Vector3(0, y + 0.2, 0))
	uw.attach_player(p, me)
	near(uw.time_scale, 60.0, 0.001, "padrão do pedido: 1 s = 1 min")
	_run(uw, w, p, 0.5)
	var t0 := s.now()
	_run(uw, w, p, 1.0)
	near(s.now() - t0, 60.0, 3.0, "um segundo de jogo = um minuto do universo")
	var foe := w.spawn(reg.get_def("base:entidade.guerreiro_sombrio"), Vector3(8, y + 0.5, 0), 1, "nenhum")
	_run(uw, w, p, 0.6)
	check(uw.in_action() and is_equal_approx(uw.scale_now(), 1.0), "alguém hostil perto: 1:1")
	var t1 := s.now()
	_run(uw, w, p, 1.0)
	near(s.now() - t1, 1.0, 0.2, "em ação o relógio anda junto com você")
	var refused := uw.rest(8.0)
	check(not bool(refused.ok), "não descansa com perigo por perto (%s)" % refused.get("erro", ""))
	w.remove_entity(foe)
	_run(uw, w, p, 9.0)
	check(not uw.in_action(), "sem ação há 8 s: acelera de novo")
	var day0 := s.now()
	var r := uw.rest(8.0)
	check(bool(r.ok) and str(r.tipo) == "acampou", "acampou (%s)" % r)
	near(s.now() - day0, 8.0 * 3600.0, 2.0, "oito horas passaram")
	check((s.state.data.cronologia as Array).any(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "descanso"), "descanso na crônica")
	uw.set_base_scale(120.0)
	eq(uw.save_all(), OK, "salvou")
	var s2 := UniverseSession.open(make_registry("lib_esc"), U, ROOT)
	near(UniverseWorld.base_scale_of(s2), 120.0, 0.001, "a escala escolhida fica no universo")
	w.dispose()
	wipe(ROOT)


## Pedir a quem não gosta tanto de você um artefato: não dá (e lembra que você pediu).
func test_pedir_artefato_sem_intimidade_recusa() -> void:
	var reg := make_registry()
	var s := _session(reg)
	var me := s.add_instance("base:entidade.aprendiz", "varn", Vector3(2, 0, 2))
	var owner := s.add_instance("base:entidade.habitante", "varn", Vector3(-3, 0, 1))
	var staff := s.place_item("base:item.cajado_chamas", "varn", Vector3.ZERO)
	s.items()[staff].portador_inst = owner
	s.items()[staff].mao = "mao_d"
	s.items()[staff].estado = "mao"
	var m := _world(s, reg, "varn")
	var w: SimWorld = m.w
	var uw := UniverseWorld.new(s, w, m.fr)
	var p := _spawn_player(w, s, me, Vector3(0, (m.g as PlanetGround).surface_at(0.0, 0.0) + 0.2, 0))
	uw.attach_player(p, me)
	_run(uw, w, p, 1.5)
	var ow := w.entities.filter(func(e: EntityState) -> bool: return str(e.memory.get("inst_id", "")) == owner)
	check(not ow.is_empty(), "o dono está lá")
	if ow.is_empty():
		w.dispose()
		return
	p.position = (ow[0] as EntityState).position + Vector3(1.0, 0.1, 0.0)
	p.intent.pick_pressed = true
	w.step(w.clock.step(1.0 / 30.0))
	check(str(p.memory.get("item_msg", "")).contains("não quis"), "recusou: %s" % p.memory.get("item_msg", ""))
	check(w.items.items[staff].portador != p, "o cajado continua com ele")
	check(s.social().memories(owner).any(func(x: Array) -> bool: return str(x[2]) == "recusou"), "e lembra que você pediu")
	w.dispose()
	wipe(ROOT)


## O mapa também leva a um lugar que não é região; a vida de perto segue a escala; save contínuo.
func test_mapa_lugar_escala_da_vida_e_save_continuo() -> void:
	var reg := make_registry()
	var s := _session(reg)
	var me := s.add_instance("base:entidade.aprendiz", "varn", Vector3(2, 0, 2))
	var m := _world(s, reg, "varn")
	var w: SimWorld = m.w
	var uw := UniverseWorld.new(s, w, m.fr)
	var p := _spawn_player(w, s, me, Vector3(0, (m.g as PlanetGround).surface_at(0.0, 0.0) + 0.2, 0))
	uw.attach_player(p, me)
	_run(uw, w, p, 0.5)
	near(w.life_minutes_per_second, 1.0, 0.001, "×60: a vida de perto anda 1 min por segundo")
	uw.set_base_scale(120.0)
	_run(uw, w, p, 0.2)
	near(w.life_minutes_per_second, 2.0, 0.001, "×120: 2 min por segundo")
	var places := uw.map_destinations(p.position).filter(func(t: Dictionary) -> bool: return str(t.tipo) == "lugar")
	check(not places.is_empty(), "há lugares no mapa")
	if not places.is_empty():
		var pl: Dictionary = places[0]
		var r := uw.go_to_dir(pl.dir, str(pl.nome), p.position, s.planet, "teste", false)
		check(bool(r.ok), "foi direto até %s" % pl.nome)
		near(PlanetMath.angle(PlanetMath.of(s.instances()[me].mundo.dir), pl.dir) * s.planet.planet.spec.radius(), 0.0, 1.0, "você está no lugar")
	var due := 0
	for k in 10:
		if uw.autosave_due(40.0):
			due += 1
	eq(due, 1, "save sozinho a cada 5 min de jogo (400 s → uma vez)")
	w.dispose()
	wipe(ROOT)


## Realidade alternativa de verdade: um universo novo, com o estado e o planeta de hoje; o original não muda.
func test_realidade_alternativa_e_um_universo_novo() -> void:
	var reg := make_registry()
	var s := _session(reg)
	var me := s.add_instance("base:entidade.aprendiz", "varn")
	eq(s.save(), OK, "salvo")
	var r := s.fork_universe("Sem a guerra", ROOT)
	check(bool(r.ok), "criou (%s)" % r)
	check(reg.has(str(r.id)) and str(reg.get_def(str(r.id)).nome).contains("Sem a guerra"), "está na biblioteca (aparece no seletor)")
	var alt := UniverseSession.open(reg, str(r.id), ROOT)
	check(alt.instances().has(me) and alt.day() == s.day(), "com as mesmas pessoas e o mesmo dia")
	check(alt.planet != null and alt.planet.is_planet() and int(alt.planet.meta.seed) == int(s.planet.meta.seed), "e o mesmo planeta")
	alt.loaded_region = ""
	alt.advance(24.0 * 30, 3)
	var s2 := UniverseSession.open(reg, U, ROOT)
	eq(s2.day(), s.day(), "o original não andou")
	check(alt.day() > s2.day(), "a realidade andou sozinha")
	wipe(ROOT)


## MU-01: uma porta só no menu — "Meu Universo"; "Universo vivo" e "Mundo Principal" não são mais entradas.
func test_menu_tem_uma_porta_so() -> void:
	var script: GDScript = load("res://editors/main_menu.gd")
	check(script != null, "menu carregou")
	var modes: Array = script.get_script_constant_map().get("MODES", [])
	var ids := modes.map(func(m: Array) -> String: return str(m[0]))
	check("meu" in ids, "Meu Universo é um modo de jogo (%s)" % [ids])
	check(not "vivo" in ids and not "mundo" in ids, "Universo vivo e Mundo Principal não são mais portas")
	var names := modes.map(func(m: Array) -> String: return str(m[1]))
	check(not names.any(func(n: String) -> bool: return n.contains("Universo vivo") or n.contains("Mundo Principal")), "nem pelo nome")


## MU-06: um acontecimento em andamento perto (mesmo sem luta) também deixa o tempo em 1:1 (P-195).
func test_acontecimento_em_andamento_deixa_o_tempo_1_para_1() -> void:
	var reg := make_registry()
	var s := _session(reg)
	var me := s.add_instance("base:entidade.aprendiz", "varn", Vector3(2, 0, 2))
	var m := _world(s, reg, "varn")
	var w: SimWorld = m.w
	var uw := UniverseWorld.new(s, w, m.fr)
	var p := _spawn_player(w, s, me, Vector3(0, (m.g as PlanetGround).surface_at(0.0, 0.0) + 0.2, 0))
	uw.attach_player(p, me)
	_run(uw, w, p, 1.0)
	check(not uw.in_action(), "calmo: acelerado")
	w.events.start({"id": "teste:anuncio", "tipo": "evento", "nome": "Anúncio na praça", "duracao": 6.0, "desfecho_tempo": "fim",
		"participantes": [], "inicio": ["a"], "etapas": [{"id": "a", "acoes": [{"acao": "anunciar", "texto": "Atenção, todos."}]}],
		"desfechos": [{"id": "fim", "texto": "Acabou."}]})
	_run(uw, w, p, 1.0)
	check(uw.in_action() and is_equal_approx(uw.scale_now(), 1.0), "com o acontecimento em andamento: 1:1")
	w.dispose()
	wipe(ROOT)

