extends ForjaTest
## Nova história (pedido do criador, 10/12/2026): ideia → herói e vilão → acontecimento → viver no
## Meu Universo → filmar, só com as ferramentas que existem. O que é lógica fica no StoryPath e é
## testado aqui; a gravação feita no planeta vira filme com o chão e as cidades do lugar.

const ROOT := "user://teste_nova_historia"
const U := "base:universo.exemplos"


func test_ideia_vira_titulo_e_resumo() -> void:
	var a := StoryPath.idea_to_title("jhon black enfrenta vilg bronze no mercado de varn para recuperar a armadura roubada")
	eq(str(a.resumo), "Jhon black enfrenta vilg bronze no mercado de varn para recuperar a armadura roubada.", "resumo é a frase, com ponto")
	check(str(a.titulo).length() <= 61 and str(a.titulo).begins_with("Jhon black enfrenta"), "título curto do começo da frase (%s)" % a.titulo)
	var b := StoryPath.idea_to_title("A queda de Varn: o dia em que a cidade inteira parou.")
	eq(str(b.titulo), "A queda de Varn", "título até os dois-pontos")
	eq(str(StoryPath.idea_to_title("   ").titulo), "", "vazio continua vazio")


func test_acontecimento_valido_e_jogavel() -> void:
	var reg := make_registry()
	wipe(ROOT)
	var s := UniverseSession.open(reg, U, ROOT)
	var h := StoryPath.create(s, "Jhon Black enfrenta Vilg Bronze em Varn")
	h.heroi = "base:entidade.jhon_black"
	h.vilao = "base:entidade.vilg_bronze"
	h.regiao = "varn"
	for tipo in StoryPath.TIPOS:
		h.tipo = tipo
		var d := StoryPath.build_event(h, reg.get_def(h.heroi), reg.get_def(h.vilao), "Varn")
		eq(EventModel.from_def(d).validate(reg), PackedStringArray(), "acontecimento \"%s\" passa na validação da Forja de Eventos" % tipo)
	h.tipo = "duelo"
	var d2 := StoryPath.build_event(h, reg.get_def(h.heroi), reg.get_def(h.vilao), "Varn")
	var r := StoryPath.save_event(reg, h, d2)
	check(bool(r.ok) and reg.has(str(h.evento)), "salvo na biblioteca (a Forja de Eventos abre)")
	eq(DefTypes.origin_of(reg.get_def(str(h.evento)), false), "autoral", "é seu")
	var id1 := str(h.evento)
	StoryPath.save_event(reg, h, StoryPath.build_event(h, reg.get_def(h.heroi), reg.get_def(h.vilao), "Varn"))
	eq(str(h.evento), id1, "montar de novo substitui o mesmo acontecimento")
	# Joga: você é o herói (ligado ao papel), o vilão chega, você vence.
	var w := make_world(reg)
	var hero := w.spawn("base:entidade.jhon_black", Vector3.ZERO, 0, "nenhum")
	var inst := w.events.start(reg.get_def(str(h.evento)), {"herois": [hero]})
	run_for(w, 7.0)
	var vil := w.events.members(inst, "vilao")
	eq(vil.size(), 1, "o vilão chegou depois da abertura")
	eq(w.entities.filter(func(e: EntityState) -> bool: return e.def_id == "base:entidade.jhon_black").size(), 1, "o herói é você (nenhuma cópia)")
	if vil.size() == 1:
		w.combat.damage(vil[0], 1.0e6, hero, "impacto", "teste")
		run_for(w, 1.0)
	check(bool(inst.fim) and str(inst.desfecho) == "vitoria", "desfecho: vitória (%s)" % inst.desfecho)
	StoryPath.played(s, h, str(inst.desfecho), "Jhon Black derrotou Vilg Bronze.", "")
	eq(int(h.capitulo), 1, "capítulo 1")
	check((s.state.data.cronologia as Array).any(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "capitulo" and str(c.texto).begins_with("Capítulo 1 —")), "o capítulo está na crônica do universo")
	w.dispose()
	wipe(ROOT)


func test_viver_prepara_o_meu_universo() -> void:
	var reg := make_registry()
	wipe(ROOT)
	var s := UniverseSession.open(reg, U, ROOT)
	var h := StoryPath.create(s, "Teste de viver")
	h.heroi = "base:entidade.jhon_black"
	h.vilao = "base:entidade.vilg_bronze"
	h.regiao = "bosque_antigo"
	StoryPath.save_event(reg, h, StoryPath.build_event(h, reg.get_def(h.heroi), reg.get_def(h.vilao), "Bosque"))
	var r := StoryPath.prepare_play(s, h, ROOT)
	check(r.has("nav"), "pronto para viver (%s)" % r.get("erro", ""))
	if not r.has("nav"):
		return
	check(WorldStore.open(U, ROOT).is_planet(), "no planeta")
	var s2 := UniverseSession.open(reg, U, ROOT)
	var iid := str(r.nav.inst)
	eq(s2.player_iid(), iid, "você é o herói (instância)")
	eq(str(s2.instances()[iid].def_id), "base:entidade.jhon_black", "a instância do herói")
	check(WorldStore.open(U, ROOT).has_planet_position("inst:" + iid), "chega no lugar do capítulo")
	eq(str(r.nav.historia), str(h.id), "e a história vai junto")
	check(not StoryPath.find(s2, str(h.id)).is_empty(), "a história está salva no universo")
	wipe(ROOT)


func test_gravacao_no_planeta_vira_filme() -> void:
	var reg := make_registry()
	var ter := PlanetTerrain.new(PlanetSpec.jupiter(), 2026)
	var d := ter.find_spawn(ter.start_direction()).direction(ter.spec)
	var fr := LocalFrame.at_global(ter.spec, PlanetMath.scale(d, ter.spec.radius()))
	var g := PlanetGround.new(ter, fr)
	var w := make_world(reg)
	w.arena_radius = 1.0e9
	w.set_terrain(g, Vector2.ZERO)
	var y := g.surface_at(0.0, 0.0)
	var a := w.spawn("base:entidade.jhon_black", Vector3(0, y, 0), 0, "ia")
	var b := w.spawn("base:entidade.vilg_bronze", Vector3(0, g.surface_at(0, -8), -8), 1, "ia")
	var ar := {"raio": 1.0e9, "planeta": {"seed": 2026, "spec": ter.spec.to_dict(), "frame": fr.to_dict(), "cidades": []}}
	var rec := ReplayRecorder.new()
	rec.start(w, {"titulo": "Capítulo — teste", "arena": ar, "origem": "planeta"})
	for k in 180:
		w.step(w.clock.step(1.0 / 60.0))
		rec.tick(1.0 / 60.0)
	var data := rec.stop()
	var base := "user://teste_replays_historia"
	wipe(base)
	ReplayStore.base_dir = base
	var rid := ReplayStore.save(data)
	check(not rid.is_empty(), "gravação guardada")
	var h := {"id": "hist_x", "titulo": "Teste", "replay": rid, "capitulo": 1}
	var film := StoryPath.make_film(reg, h, "anime")
	check(bool(film.ok), "filme montado (%s)" % film.get("erro", ""))
	if bool(film.ok):
		var p := reg.get_def(str(film.id))
		eq(str(p.get("tipo", "")), "cinematica", "é uma produção do Cinema")
		check(int(film.planos) > 0, "com planos da direção automática (%d)" % int(film.planos))
		var pb := CinemaPlayback.new(reg, p, 0)
		pb.reset()
		near(pb.world.ground_at(0.0, -8.0), g.surface_at(0.0, -8.0), 0.05, "a cena tem o mesmo chão do planeta")
		pb.dispose()
	ReplayStore.base_dir = ""
	wipe(base)
	w.dispose()
	check(a != null and b != null, "atores")
