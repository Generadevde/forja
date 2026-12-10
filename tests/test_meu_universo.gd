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
