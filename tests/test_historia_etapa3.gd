extends ForjaTest
## Etapa 3 do pedido de direção — Nova história (NH-01 a NH-06): o caminho em seis passos (ideia,
## herói e vilão, lugar, acontecimento, viver, filmar) só com as ferramentas que existem. Aqui
## fica a lógica que os botões da tela chamam (StoryPath) e os dois critérios de aceite: com
## personagens da biblioteca, e criando herói, vilão e poder do zero — sem JSON nem grafo.

const ROOT := "user://teste_historia3"
const U := "base:universo.exemplos"


func _session(reg: ContentRegistry) -> UniverseSession:
	wipe(ROOT)
	UniverseWorld.ensure_planet(U, ROOT)
	return UniverseSession.open(reg, U, ROOT)


## Entra no mundo como o jogo faz depois de "Viver" (o herói, o vilão ou o olhar do criador).
func _enter(s: UniverseSession, reg: ContentRegistry, nav: Dictionary) -> Dictionary:
	var iid := str(nav.get("inst", ""))
	var dir := s.planet_dir(iid) if not iid.is_empty() else PlanetMath.of(s.state.data.olhar.dir)
	var spec := s.planet.planet.spec
	var fr := LocalFrame.at_global(spec, PlanetMath.scale(dir, spec.radius()))
	var g := PlanetGround.new(s.planet.planet, fr)
	var w := SimWorld.new(reg, U)
	w.arena_radius = 1.0e9
	w.set_terrain(g, Vector2.ZERO)
	w.events.state = s.state
	w.events.advance_clock = false
	var uw := UniverseWorld.new(s, w, fr)
	var p: EntityState = null
	if not iid.is_empty():
		p = w.restore_entity(s.instances()[iid], true)
		p.position = Vector3(0, g.surface_at(0.0, 0.0) + 0.2, 0)
		p.controller = "jogador"
		p.memory.inst_id = iid
		uw.attach_player(p, iid)
	return {"w": w, "uw": uw, "p": p, "fr": fr, "g": g}


func _run(uw: UniverseWorld, w: SimWorld, focus: Vector3, seconds: float, rec: ReplayRecorder = null) -> void:
	var dt := 1.0 / 30.0
	for k in int(seconds * 30.0):
		w.step(w.clock.step(dt))
		uw.tick(dt, focus)
		if rec != null:
			rec.tick(dt)


## Vive o capítulo como a arena faz (`_story_begin` / `_story_end`): o acontecimento começa onde
## você está, o Cinema grava, o vilão (ou o herói) cai, o capítulo vai para a crônica.
func _live(s: UniverseSession, reg: ContentRegistry, h: Dictionary, loser_role: String) -> Dictionary:
	var r := StoryPath.prepare_play(s, h, ROOT)
	check(r.has("nav"), "pronto para viver (%s)" % r.get("erro", ""))
	if not r.has("nav"):
		return {}
	var g := _enter(s, reg, r.nav)
	var w: SimWorld = g.w
	var uw: UniverseWorld = g.uw
	var focus := (g.p as EntityState).position if g.p != null else Vector3(0, 20, 0)
	_run(uw, w, focus, 1.5)
	var ed := reg.get_def(str(h.evento)).duplicate(true)
	ed.local = (ed.get("local", {}) as Dictionary).duplicate()
	ed.local.centro = [focus.x, 0.0, focus.z]
	var binds := {}
	if g.p != null:
		binds = {"vilao": [g.p]} if str(h.get("papel_jogador", "heroi")) == "vilao" else {"herois": [g.p]}
	var rec := ReplayRecorder.new()
	rec.start(w, {"titulo": "Capítulo — %s" % str(h.titulo), "origem": "planeta", "motivo": "historia",
		"arena": {"raio": 1.0e9, "planeta": {"seed": int(s.planet.meta.get("seed", 0)), "spec": s.planet.planet.spec.to_dict(), "frame": (g.fr as LocalFrame).to_dict(), "cidades": []}}})
	var inst := w.events.start(ed, binds)
	_run(uw, w, focus, 8.0, rec)
	var heroes := w.events.members(inst, "herois")
	var vils := w.events.members(inst, "vilao")
	var out := {"herois": heroes.size(), "viloes": vils.size(), "jogador": g.p, "w": w,
		"copias_heroi": w.entities.filter(func(e: EntityState) -> bool: return e.def_id == str(h.heroi) and e.state != "morto").size(),
		"copias_vilao": w.entities.filter(func(e: EntityState) -> bool: return e.def_id == str(h.vilao) and e.state != "morto").size()}
	var fall: Array = vils if loser_role == "vilao" else heroes
	var by: Array = heroes if loser_role == "vilao" else vils
	if not fall.is_empty():
		w.combat.damage(fall[0], 1.0e6, by[0] if not by.is_empty() else null, "impacto", "golpe")
	_run(uw, w, focus, 1.5, rec)
	out.fim = bool(inst.get("fim", false))
	out.desfecho = str(inst.get("desfecho", ""))
	var txt := out.desfecho as String
	for o in ed.get("desfechos", []):
		if str(o.get("id", "")) == out.desfecho:
			txt = str(o.get("texto", txt))
	var data := rec.stop()
	var rid := ReplayStore.save(data)
	StoryPath.played(s, h, str(out.desfecho), txt, rid)
	eq(uw.save_all(), OK, "universo salvo depois do capítulo")
	out.replay = rid
	return out


func test_sugestoes_em_cada_passo() -> void:
	var reg := make_registry("nh_sug")
	var s := _session(reg)
	var idea := StoryPath.suggest_idea(s, 1)
	check(idea.length() > 15 and not idea.contains("{"), "ideia sugerida: %s" % idea)
	eq(StoryPath.suggest_idea(s, 1), idea, "a mesma semente dá a mesma ideia")
	check(StoryPath.suggest_idea(s, 2) != idea or StoryPath.suggest_idea(s, 3) != idea, "outra semente, outra ideia")
	var h := StoryPath.create(s, idea)
	eq(str(h.etapa), "elenco", "o rascunho nasce no passo do elenco")
	var parts := StoryPath.suggest_idea_parts(s, 1)
	eq(str(parts.texto), idea, "a ideia sugerida sabe de quem e de onde fala")
	check(idea.contains(str(reg.get_def(str(parts.heroi)).nome)) and idea.contains(str(reg.get_def(str(parts.vilao)).nome)) and idea.contains(str(s.region(str(parts.regiao)).nome)), "herói, vilão e lugar estão na frase")
	h.sugerido = {"heroi": parts.heroi, "vilao": parts.vilao, "regiao": parts.regiao}
	eq(StoryPath.suggest_cast(reg, h, 0), {"heroi": str(parts.heroi), "vilao": str(parts.vilao)}, "a primeira sugestão de elenco é a gente da ideia")
	h.heroi = parts.heroi
	eq(StoryPath.suggest_place(s, h), str(parts.regiao), "e a de lugar é o lugar da ideia")
	h.erase("sugerido")
	var cast := StoryPath.suggest_cast(reg, h, 0)
	check(reg.has(str(cast.heroi)) and reg.has(str(cast.vilao)) and str(cast.heroi) != str(cast.vilao), "elenco sugerido da biblioteca: %s" % cast)
	check("heroi" in reg.get_def(str(cast.heroi)).get("tags", []), "o herói é herói")
	check("vilao" in reg.get_def(str(cast.vilao)).get("tags", []) or "antagonista" in reg.get_def(str(cast.vilao)).get("tags", []), "o vilão é vilão")
	h.heroi = cast.heroi
	h.vilao = cast.vilao
	var home := s.add_instance(str(h.heroi), "ruinas_kael")
	check(not home.is_empty(), "o herói já mora em Kael")
	eq(StoryPath.suggest_place(s, h), "ruinas_kael", "lugar sugerido: onde o herói mora")
	h.heroi = "base:entidade.aprendiz"
	eq(StoryPath.suggest_place(s, h), str(s.regions()[0].id), "sem casa no universo: o primeiro lugar")
	StoryPath.suggest_event(h, 4)
	check(StoryPath.TIPOS.has(str(h.tipo)) and float(h.duracao) == 300.0 and bool(h.civis), "acontecimento sugerido: %s" % h.tipo)
	check(StoryPath.ETAPAS == ["ideia", "elenco", "lugar", "acontecimento", "viver", "filmar"], "seis passos, com o lugar")
	check(StoryPath.archetypes().size() >= 5 and StoryPath.archetypes().all(func(a: Dictionary) -> bool: return not str(a.rotulo).is_empty()), "arquétipos de poder para partir")
	wipe(ROOT)


func test_ficha_simples_e_poder_de_arquetipo_nascem_autorais() -> void:
	var reg := make_registry("nh_ficha")
	var s := _session(reg)
	ForjaUUID.set_test_seed(41)
	var r := StoryPath.quick_character(s, "heroi", "Lira do Vale", "elemental", 7)
	check(bool(r.ok), "ficha simples criada (%s)" % r.get("erro", ""))
	if not bool(r.ok):
		return
	var d := reg.get_def(str(r.id))
	eq(str(d.nome), "Lira do Vale", "com o nome que eu dei")
	eq(reg.origem_de(str(r.id)), "autoral", "o personagem nasce AUTORAL")
	eq(reg.origem_de(str(r.poder)), "autoral", "o poder nasce AUTORAL")
	check("heroi" in d.tags and not "gerado" in d.tags, "é herói, sem marca de gerado")
	eq(d.poderes, [str(r.poder)], "com o poder do arquétipo")
	eq(PowerGenerator.new().validate(reg.get_def(str(r.poder)), reg), PackedStringArray(), "o poder passa na validação da Forja de Poderes")
	check("elemental" in reg.get_def(str(r.poder)).get("tags", []), "parte do arquétipo escolhido")
	var w := make_world(reg)
	var e := w.spawn(str(r.id), Vector3.ZERO, 0, "nenhum")
	check(e != null and e.powers.size() == 1 and e.props.has("energia_max"), "entra no mundo com o poder e energia para usar")
	w.dispose()
	var v := StoryPath.quick_character(s, "vilao", "", "gravitacional", 8)
	check(bool(v.ok) and "vilao" in reg.get_def(str(v.id)).tags and not str(v.nome).is_empty(), "vilão por ficha simples, nome sugerido: %s" % v.get("nome", ""))
	check(str(v.id) in StoryPath.library_cast(reg, "vilao") and str(r.id) in StoryPath.library_cast(reg, "heroi"), "os dois aparecem na biblioteca, no papel certo")
	var pop := SocialWeb.populate(s, "varn", 6, 2)
	check(bool(pop.ok), "gente gerada no universo")
	var gen_ids: Array = (pop.instancias as Array).map(func(x: Variant) -> String: return str(s.instances()[x].def_id))
	check(not StoryPath.library_cast(reg, "heroi").any(func(x: Variant) -> bool: return str(x) in gen_ids), "gente gerada pelo universo não entra como elenco sugerido")
	eq(StoryPath.library_cast(reg, "heroi")[0], str(r.id), "os seus vêm antes dos exemplos")
	check(not bool(StoryPath.quick_character(s, "heroi", "X", "nao_existe", 1).ok), "arquétipo que não existe: recusa")
	# Dar um poder novo a um personagem da FORJA: nasce uma cópia sua; o original não muda.
	var before := JSON.stringify(reg.get_raw("base:entidade.aprendiz"))
	var g := StoryPath.give_power(reg, "base:entidade.aprendiz", "velocista", 3)
	check(bool(g.ok) and bool(g.copia) and str(g.id) != "base:entidade.aprendiz", "cópia sua com o poder (%s)" % g.get("erro", ""))
	eq(JSON.stringify(reg.get_raw("base:entidade.aprendiz")), before, "o exemplo não mudou")
	eq(reg.origem_de(str(g.id)), "autoral", "a cópia é AUTORAL")
	var g2 := StoryPath.give_power(reg, str(r.id), "temporal", 5)
	check(bool(g2.ok) and not bool(g2.copia) and str(g2.id) == str(r.id), "num personagem seu, troca o poder nele mesmo")
	eq(reg.get_def(str(r.id)).poderes, [str(g2.poder)], "poder trocado")
	wipe(ROOT)


func test_laboratorio_lugar_rascunho_e_capitulos() -> void:
	var reg := make_registry("nh_misc")
	var s := _session(reg)
	var h := StoryPath.create(s, "Um teste no laboratório")
	h.heroi = "base:entidade.jhon_black"
	h.vilao = "base:entidade.vilg_bronze"
	# NH-03: testar no Laboratório e voltar ao mesmo ponto.
	var back := {"historia": str(h.id), "etapa": "elenco"}
	var nav := StoryPath.lab_nav(h, "heroi", "res://scenes/nova_historia.tscn", back)
	eq(str(nav.jogador), "base:entidade.jhon_black", "no Laboratório você é o herói")
	check("base:entidade.vilg_bronze" in nav.oponentes, "contra o vilão da história")
	eq(str(nav.voltar.cena), "res://scenes/nova_historia.tscn", "e volta para a Nova história")
	eq(str(nav.voltar.nav.etapa), "elenco", "no mesmo passo")
	eq(str(StoryPath.lab_nav(h, "vilao", "x", back).jogador), "base:entidade.vilg_bronze", "ou testa o vilão")
	# Lugar novo: no universo de exemplo não dá (é da FORJA); num universo seu, dá.
	var no := StoryPath.new_place(s, "Vila do Teste", "cidade")
	check(not bool(no.ok) and str(no.erro).contains("somente leitura"), "universo de exemplo: explica por que não cria lugar")
	var mine := UniverseSession.create_empty(reg, "Meu Teste H3", U, "Porto Um", "cidade")
	check(bool(mine.ok), "universo meu")
	var sm := UniverseSession.open(reg, str(mine.id), ROOT)
	var np := StoryPath.new_place(sm, "Vila do Lago", "bosque")
	check(bool(np.ok) and not sm.region(str(np.id)).is_empty(), "lugar novo criado no meu universo (%s)" % np.get("erro", ""))
	eq(str(sm.region(str(np.id)).get("bioma", "")), "bosque", "com o bioma escolhido")
	var np2 := StoryPath.new_place(sm, "Pico Torto", "montanha_que_nao_existe")
	eq(str(sm.region(str(np2.id)).get("bioma", "")), "cidade", "bioma que o jogo não tem vira cidade (não um nome solto)")
	check(StoryPath.BIOMAS.all(func(b: Array) -> bool: return str(b[0]) in ["cidade", "bosque", "ruinas", "deserto", "geleira", "vulcanico"]), "os biomas oferecidos são os do jogo")
	# NH-05: rascunho — fecha no meio e continua de onde parou.
	h.etapa = "lugar"
	h.regiao = "varn"
	eq(s.save(), OK, "salvo no meio")
	var s2 := UniverseSession.open(reg, U, ROOT)
	var dr := StoryPath.drafts(s2)
	eq(dr.size(), 1, "um rascunho esperando")
	eq(str(dr[0].id), str(h.id), "é a mesma história")
	eq(str(dr[0].etapa), "lugar", "no passo em que parei")
	eq(str(dr[0].heroi), "base:entidade.jhon_black", "com o que eu já tinha escolhido")
	# NH-06: capítulos com o que guardam.
	check(StoryPath.chapters(s2).is_empty(), "nenhum capítulo ainda")
	var hh := StoryPath.find(s2, str(h.id))
	StoryPath.played(s2, hh, "vitoria", "Jhon Black derrotou Vilg Bronze.", "")
	var ch := StoryPath.chapters(s2)
	eq(ch.size(), 1, "um capítulo")
	check(int(ch[0].capitulo) == 1 and not bool(ch[0].tem_replay) and not bool(ch[0].tem_filme), "sem gravação: diz que não tem")
	check(StoryPath.drafts(s2).size() == 1 and str(StoryPath.drafts(s2)[0].estado) == "jogado", "jogado mas não filmado continua na lista para filmar")
	reg.delete_def(str(mine.id), true)
	wipe(ROOT)


func test_viver_como_vilao_ou_so_assistindo() -> void:
	var reg := make_registry("nh_papel")
	var s := _session(reg)
	ForjaUUID.set_test_seed(9)
	var base := "user://teste_replays_h3"
	wipe(base)
	ReplayStore.base_dir = base
	var h := StoryPath.create(s, "Vilg Bronze chega a Varn atrás de Jhon Black")
	h.heroi = "base:entidade.jhon_black"
	h.vilao = "base:entidade.vilg_bronze"
	h.regiao = "varn"
	h.civis = false
	check(bool(StoryPath.save_event(reg, h, StoryPath.build_event(h, reg.get_def(h.heroi), reg.get_def(h.vilao), "Varn")).ok), "acontecimento montado")
	# Como o vilão.
	h.papel_jogador = "vilao"
	var a := _live(s, reg, h, "herois")
	check(not a.is_empty() and a.jogador != null and (a.jogador as EntityState).def_id == "base:entidade.vilg_bronze", "você é o vilão")
	eq(int(a.get("viloes", 0)), 1, "um vilão só (você)")
	eq(int(a.get("copias_vilao", 0)), 1, "sem cópia do vilão")
	eq(int(a.get("herois", 0)), 1, "o herói está lá")
	eq(int(a.get("copias_heroi", 0)), 1, "sem cópia do herói")
	check(bool(a.get("fim", false)) and str(a.get("desfecho", "")) == "derrota", "o herói caiu: desfecho do capítulo é a derrota dele (%s)" % a.get("desfecho", ""))
	(a.w as SimWorld).dispose()
	# Só assistindo (criador, sem corpo): os dois aparecem e lutam sozinhos; grava igual.
	var h2 := StoryPath.create(s, "Jhon Black e Vilg Bronze acertam as contas em Varn")
	h2.heroi = "base:entidade.jhon_black"
	h2.vilao = "base:entidade.vilg_bronze"
	h2.regiao = "varn"
	h2.civis = false
	StoryPath.save_event(reg, h2, StoryPath.build_event(h2, reg.get_def(h2.heroi), reg.get_def(h2.vilao), "Varn"))
	h2.papel_jogador = "criador"
	var b := _live(s, reg, h2, "vilao")
	check(not b.is_empty() and b.jogador == null, "ninguém encarnado")
	eq(s.player_iid(), "", "o universo sabe que você é o criador")
	check(int(b.get("herois", 0)) == 1 and int(b.get("viloes", 0)) == 1, "herói e vilão no capítulo")
	check(bool(b.get("fim", false)) and str(b.get("desfecho", "")) == "vitoria", "o capítulo termina mesmo sem você no corpo (%s)" % b.get("desfecho", ""))
	check(not str(b.get("replay", "")).is_empty() and ReplayStore.has(str(b.replay)), "e fica gravado")
	(b.w as SimWorld).dispose()
	ReplayStore.base_dir = ""
	wipe(base)
	wipe(ROOT)


## Critério de aceite, caminho 1: com personagens da biblioteca, usando só as sugestões.
func test_aceite_etapa3_com_a_biblioteca() -> void:
	var reg := make_registry("nh_aceite1")
	var s := _session(reg)
	ForjaUUID.set_test_seed(301)
	var base := "user://teste_replays_h3a"
	wipe(base)
	ReplayStore.base_dir = base
	# 1 Ideia.
	var h := StoryPath.create(s, StoryPath.suggest_idea(s, 5))
	check(not str(h.titulo).is_empty() and not str(h.resumo).is_empty(), "1 ideia → título e resumo: %s" % h.titulo)
	# 2 Herói e vilão (sugestão da biblioteca).
	var cast := StoryPath.suggest_cast(reg, h, 0)
	h.heroi = cast.heroi
	h.vilao = cast.vilao
	# 3 Lugar.
	h.regiao = StoryPath.suggest_place(s, h)
	check(not s.region(str(h.regiao)).is_empty(), "3 lugar do universo: %s" % h.regiao)
	# 4 Acontecimento (modo simples: quem participa e o que encerra).
	StoryPath.suggest_event(h, 0)
	h.civis = false
	var ev := StoryPath.build_event(h, reg.get_def(str(h.heroi)), reg.get_def(str(h.vilao)), str(s.region(str(h.regiao)).nome))
	eq(EventModel.from_def(ev).validate(reg), PackedStringArray(), "4 acontecimento válido na Forja de Eventos")
	check(bool(StoryPath.save_event(reg, h, ev).ok), "salvo")
	eq(s.save(), OK, "rascunho salvo")
	# 5 Viver (encarnando o herói).
	var live := _live(s, reg, h, "vilao")
	check(not live.is_empty() and bool(live.get("fim", false)) and str(live.get("desfecho", "")) == "vitoria", "5 capítulo vivido até o fim (%s)" % live.get("desfecho", "?"))
	if live.is_empty():
		return
	(live.w as SimWorld).dispose()
	eq(int(h.capitulo), 1, "capítulo 1")
	check(ReplayStore.has(str(h.replay)), "gravado pelo Cinema")
	# 6 Filmar.
	var film := StoryPath.make_film(reg, h, "anime")
	check(bool(film.ok) and int(film.get("planos", 0)) > 0, "6 filme com direção automática (%s)" % film.get("erro", ""))
	StoryPath.filmed(s, h, str(film.get("id", "")))
	eq(s.save(), OK, "salvo")
	# O capítulo está na crônica com o título da ideia e guarda o replay e o filme.
	var cron: Array = s.state.data.cronologia
	check(cron.any(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "capitulo" and str(c.texto).contains(str(h.titulo).trim_suffix("…"))), "na crônica, com o título da ideia")
	var ch := StoryPath.chapters(UniverseSession.open(reg, U, ROOT))
	eq(ch.size(), 1, "filtro capítulos: 1")
	check(bool(ch[0].tem_replay) and bool(ch[0].tem_filme) and str(ch[0].titulo) == str(h.titulo), "o capítulo guarda o replay e o filme")
	eq(reg.get_def(str(ch[0].producao)).get("tipo", ""), "cinematica", "o filme abre no Cinema")
	check(StoryPath.drafts(s).is_empty(), "nada pendente")
	eq(reg.origem_de(str(ch[0].producao)), "autoral", "o filme é seu (AUTORAL)")
	eq(str(reg.get_def(str(ch[0].producao)).get("historia", "")), str(h.id), "e está ligado à história")
	eq(cron.filter(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "capitulo_filmado" and str(c.get("historia", "")) == str(h.id) and str(c.get("producao", "")) == str(film.id)).size(), 1, "a crônica registra que foi filmado, uma vez")
	var s9 := UniverseSession.open(reg, U, ROOT)
	check(s9.instances().values().any(func(r: Dictionary) -> bool: return str(r.get("def_id", "")) == str(h.vilao) and str(r.get("regiao", "")) == str(h.regiao)), "o vilão também passou a morar no universo, no lugar do capítulo")
	ReplayStore.base_dir = ""
	wipe(base)
	wipe(ROOT)


## Critério de aceite, caminho 2: criando herói, vilão e poder do zero (ficha simples + arquétipo),
## num lugar novo de um universo meu — sem JSON e sem editor de grafo.
func test_aceite_etapa3_do_zero() -> void:
	var reg := make_registry("nh_aceite2")
	wipe(ROOT)
	ForjaUUID.set_test_seed(302)
	var base := "user://teste_replays_h3b"
	wipe(base)
	ReplayStore.base_dir = base
	var mk := UniverseSession.create_empty(reg, "Universo da História", U, "Porto Velho", "cidade")
	check(bool(mk.ok), "universo meu")
	var uid := str(mk.id)
	UniverseWorld.ensure_planet(uid, ROOT)
	var s := UniverseSession.open(reg, uid, ROOT)
	var h := StoryPath.create(s, "A guardiã do lago enfrenta o homem que dobra a gravidade")
	var hero := StoryPath.quick_character(s, "heroi", "Naia", "elemental", 11)
	var vil := StoryPath.quick_character(s, "vilao", "Orvek", "gravitacional", 12)
	check(bool(hero.ok) and bool(vil.ok), "herói e vilão criados do zero (%s %s)" % [hero.get("erro", ""), vil.get("erro", "")])
	if not bool(hero.ok) or not bool(vil.ok):
		return
	h.heroi = hero.id
	h.vilao = vil.id
	var place := StoryPath.new_place(s, "Vila do Lago", "bosque")
	check(bool(place.ok), "lugar novo (%s)" % place.get("erro", ""))
	h.regiao = place.id
	h.civis = false
	var ev := StoryPath.build_event(h, reg.get_def(str(h.heroi)), reg.get_def(str(h.vilao)), "Vila do Lago")
	eq(EventModel.from_def(ev).validate(reg), PackedStringArray(), "acontecimento válido")
	check(bool(StoryPath.save_event(reg, h, ev).ok), "salvo")
	s.save()
	var live := _live(s, reg, h, "vilao")
	check(not live.is_empty() and bool(live.get("fim", false)), "capítulo vivido (%s)" % live.get("desfecho", "?"))
	if live.is_empty():
		return
	var me: EntityState = live.jogador
	check(me != null and me.nome == "Naia" and me.powers.size() == 1, "você é a heroína que criou, com o poder dela")
	(live.w as SimWorld).dispose()
	var film := StoryPath.make_film(reg, h, "anime")
	check(bool(film.ok), "filmado (%s)" % film.get("erro", ""))
	StoryPath.filmed(s, h, str(film.get("id", "")))
	s.save()
	# NH-04: tudo o que nasceu é AUTORAL e está no universo escolhido.
	for id in [str(hero.id), str(vil.id), str(hero.poder), str(vil.poder), str(h.evento)]:
		eq(reg.origem_de(id), "autoral", "%s é AUTORAL" % str(reg.get_def(id).get("nome", id)))
	var s2 := UniverseSession.open(reg, uid, ROOT)
	check(s2.instances().values().any(func(r: Dictionary) -> bool: return str(r.get("def_id", "")) == str(hero.id)), "a heroína mora no universo escolhido")
	eq(s2.instance_origin(str(h.heroi_inst)), "autoral", "e a instância dela é do seu cânone")
	check(not s2.region(str(place.id)).is_empty(), "o lugar novo ficou no universo")
	var ch := StoryPath.chapters(s2)
	check(ch.size() == 1 and bool(ch[0].tem_replay) and bool(ch[0].tem_filme), "capítulo com replay e filme")
	ReplayStore.base_dir = ""
	wipe(base)
	reg.delete_def(uid, true)
	wipe(ROOT)


## Achados da revisão independente da Etapa 3.
func test_revisao_e3_elenco_trocado_mortos_reviver_refilmar() -> void:
	var reg := make_registry("nh_rev")
	var s := _session(reg)
	ForjaUUID.set_test_seed(77)
	var base := "user://teste_replays_h3r"
	wipe(base)
	ReplayStore.base_dir = base
	var h := StoryPath.create(s, "Jhon Black enfrenta alguém em Varn")
	h.heroi = "base:entidade.jhon_black"
	h.vilao = "base:entidade.vilg_bronze"
	h.regiao = "varn"
	h.civis = false
	check(StoryPath.event_stale(reg, h), "sem acontecimento: precisa montar")
	var e1 := StoryPath.ensure_event(s, h)
	check(bool(e1.ok) and bool(e1.refeito) and not StoryPath.event_stale(reg, h), "montado")
	check(not bool(StoryPath.ensure_event(s, h).refeito), "nada mudou: não remonta")
	# A2: trocar o vilão (ou o lugar) depois de montar remonta sozinho ao viver.
	var other := StoryPath.quick_character(s, "vilao", "Zarko", "gravitacional", 5)
	h.vilao = other.id
	check(StoryPath.event_stale(reg, h), "trocou o vilão: o acontecimento ficou velho")
	var r := StoryPath.prepare_play(s, h, ROOT)
	check(r.has("nav"), "viver remonta sozinho (%s)" % r.get("erro", ""))
	var parts: Array = reg.get_def(str(h.evento)).participantes
	check(parts.any(func(p: Dictionary) -> bool: return str(p.papel) == "vilao" and str(p.entidade) == str(other.id)), "o acontecimento agora é contra o vilão novo")
	h.regiao = "bosque_antigo"
	check(StoryPath.event_stale(reg, h), "trocou o lugar: velho de novo")
	h.regiao = "varn"
	# História de antes da 0.9.9 (sem a marca): o acontecimento que já existe — e o ajuste feito à mão — fica.
	var legacy := {"id": "hist_antiga", "titulo": "Antiga", "resumo": "Antiga.", "heroi": "base:entidade.jhon_black", "vilao": "base:entidade.vilg_bronze", "regiao": "varn", "tipo": "duelo", "civis": false, "evento": str(h.evento), "etapa": "viver", "estado": "rascunho"}
	var rev0 := int(reg.get_def(str(h.evento)).get("revision", 1))
	check(not StoryPath.event_stale(reg, legacy), "história antiga com acontecimento pronto: não é remontada")
	check(not bool(StoryPath.ensure_event(s, legacy).refeito) and int(reg.get_def(str(h.evento)).get("revision", 1)) == rev0, "o acontecimento dela fica como estava")
	# Morto na cronologia do universo (o acontecimento recusaria): não deixa viver, mesmo havendo outra instância viva.
	s.state.mark_dead("base:entidade.vilg_bronze", {"dia": s.day()})
	var hl2 := h.duplicate(true)
	hl2.vilao = "base:entidade.vilg_bronze"
	s.add_instance("base:entidade.vilg_bronze", "varn")
	check(Array(StoryPath.cast_problems(s, hl2)).any(func(x: String) -> bool: return x.contains("morreu")), "morto na cronologia: avisa, com ou sem outra instância viva")
	(s.state.data.mortos as Dictionary).erase("base:entidade.vilg_bronze")
	# A3/A5: herói == vilão, elenco apagado, morto.
	var hv := str(h.vilao)
	h.vilao = h.heroi
	check(not StoryPath.cast_problems(s, h).is_empty() and StoryPath.prepare_play(s, h, ROOT).has("erro"), "herói == vilão: não deixa viver, e diz por quê (%s)" % [StoryPath.cast_problems(s, h)])
	h.vilao = "minha:entidade.que_nao_existe"
	check(str(StoryPath.prepare_play(s, h, ROOT).get("erro", "")).contains("biblioteca"), "vilão apagado da biblioteca: explica")
	h.vilao = hv
	check(StoryPath.cast_problems(s, h).is_empty(), "elenco bom: nenhum problema")
	# hero_instance: a mesma instância sempre; morto não ganha um gêmeo.
	var n0 := s.instances().values().filter(func(x: Dictionary) -> bool: return str(x.get("def_id", "")) == "base:entidade.jhon_black").size()
	StoryPath.prepare_play(s, h, ROOT)
	StoryPath.prepare_play(s, h, ROOT)
	eq(s.instances().values().filter(func(x: Dictionary) -> bool: return str(x.get("def_id", "")) == "base:entidade.jhon_black").size(), n0, "viver duas vezes não cria outro herói")
	var hero_iid := str(h.heroi_inst)
	# Como vilão: o herói é levado ao lugar do capítulo (e isso fica anotado).
	s.instances()[hero_iid].regiao = "ruinas_kael"
	s.set_player("")
	h.papel_jogador = "vilao"
	var rv := StoryPath.prepare_play(s, h, ROOT)
	check(rv.has("nav") and str(rv.nav.inst) == str(h.vilao_inst) and str(s.instances()[str(rv.nav.inst)].def_id) == str(h.vilao), "você é o vilão")
	eq(str(s.instances()[hero_iid].regiao), "varn", "o herói foi levado ao lugar do capítulo")
	check((s.state.data.cronologia as Array).any(func(c: Dictionary) -> bool: return str(c.get("quem", "")) == hero_iid and str(c.get("texto", "")).contains("o capítulo acontece lá")), "e a crônica diz que ele foi")
	# Como criador: quem você encarnava é solto (a IA retoma).
	h.papel_jogador = "criador"
	var vil_iid := s.player_iid()
	s.instances()[vil_iid].controle = "jogador"
	s.instances()[vil_iid].regiao = ""
	s.instances()[vil_iid].mundo = {"dir": s.region_planet("varn").dir}
	var rc := StoryPath.prepare_play(s, h, ROOT)
	check(rc.has("nav") and bool(rc.nav.criador) and s.player_iid() == "", "só assistir: ninguém encarnado")
	eq(str(s.instances()[vil_iid].get("controle", "")), "ia", "quem você era foi solto para a IA")
	check(not str(s.instances()[vil_iid].get("regiao", "")).is_empty(), "e mora num lugar")
	# Morto: não deixa viver, não nasce gêmeo.
	h.papel_jogador = "heroi"
	s.instances()[hero_iid].estado = "morto"
	var rd := StoryPath.prepare_play(s, h, ROOT)
	check(rd.has("erro") and str(rd.erro).contains("morreu"), "herói morto neste universo: explica (%s)" % rd.get("erro", ""))
	eq(s.instances().values().filter(func(x: Dictionary) -> bool: return str(x.get("def_id", "")) == "base:entidade.jhon_black").size(), n0, "e não nasce outro igual")
	eq(StoryPath.hero_instance(s, "base:entidade.jhon_black", "varn"), "", "hero_instance não cria gêmeo de morto")
	# ready_body: morto continua morto; caído se levanta.
	var w := make_world(reg)
	var dead := w.restore_entity(s.instances()[hero_iid], true)
	s.ready_body(w, dead, hero_iid)
	eq(dead.state, "morto", "morto continua morto ao ganhar corpo")
	s.instances()[hero_iid].estado = "incapacitado"
	var down := w.restore_entity(s.instances()[hero_iid], true)
	s.ready_body(w, down, hero_iid)
	eq(down.state, "ativo", "caído (não morto) se levanta")
	w.dispose()
	s.instances()[hero_iid].estado = "ativo"
	# B2/B3/B4: replay protegido; viver de novo; filmar de novo.
	var mk := func(title: String) -> String:
		var w2 := make_world(reg)
		w2.spawn("base:entidade.jhon_black", Vector3.ZERO, 0, "ia")
		var rec := ReplayRecorder.new()
		rec.start(w2, {"titulo": title, "origem": "arena"})
		for k in 40:
			w2.step(w2.clock.step(1.0 / 30.0))
			rec.tick(1.0 / 30.0)
		var id := ReplayStore.save(rec.stop())
		w2.dispose()
		return id
	var r1: String = mk.call("um")
	StoryPath.played(s, h, "vitoria", "Jhon Black venceu.", r1)
	check(bool(ReplayStore.list().filter(func(x: Dictionary) -> bool: return str(x.id) == r1)[0].protegido), "a gravação do capítulo fica protegida do limite de espaço")
	check(not str(h.get("vilao_inst", "")).is_empty() and s.instances().has(str(h.vilao_inst)), "o vilão está no universo depois do capítulo")
	StoryPath.played(s, h, "vitoria", "Jhon Black venceu.", r1)
	eq(s.instances().values().filter(func(x: Dictionary) -> bool: return str(x.get("def_id", "")) == str(h.vilao)).size(), 1, "um vilão só, mesmo vivendo de novo")
	var f1 := StoryPath.make_film(reg, h, "anime")
	StoryPath.filmed(s, h, str(f1.id))
	var f2 := StoryPath.make_film(reg, h, "documentario" if AutoDirector.ESTILOS.has("documentario") else "anime")
	StoryPath.filmed(s, h, str(f2.id))
	eq(str(f2.id), str(f1.id), "filmar de novo troca o mesmo filme (sem órfão)")
	eq((s.state.data.cronologia as Array).filter(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "capitulo_filmado" and str(c.get("historia", "")) == str(h.id)).size(), 1, "uma linha de 'foi filmado'")
	check(bool(StoryPath.chapters(s)[0].tem_filme), "capítulo com filme")
	var r2: String = mk.call("dois")
	StoryPath.played(s, h, "derrota", "Jhon Black caiu.", r2)
	eq((s.state.data.cronologia as Array).filter(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "capitulo" and str(c.get("historia", "")) == str(h.id)).size(), 1, "viver de novo não repete o capítulo na crônica")
	eq(int(h.capitulo), 1, "continua sendo o capítulo 1")
	var c0: Dictionary = StoryPath.chapters(s)[0]
	check(not bool(c0.tem_filme) and str(c0.producao).is_empty(), "o filme da gravação antiga deixa de ser o do capítulo")
	check(bool(c0.tem_replay) and str(c0.replay) == r2, "a gravação é a nova")
	check(not bool(ReplayStore.list().filter(func(x: Dictionary) -> bool: return str(x.id) == r1)[0].protegido), "a gravação antiga perde a proteção")
	# NH-06: o filtro diz a verdade se a gravação ou o filme somem.
	var f3 := StoryPath.make_film(reg, h, "anime")
	StoryPath.filmed(s, h, str(f3.id))
	check(bool(StoryPath.chapters(s)[0].tem_replay) and bool(StoryPath.chapters(s)[0].tem_filme), "tem os dois")
	reg.delete_def(str(f3.id), true)
	check(not bool(StoryPath.chapters(s)[0].tem_filme), "filme apagado: o capítulo diz que não tem")
	wipe(base)
	check(not bool(StoryPath.chapters(s)[0].tem_replay), "gravação apagada: o capítulo diz que não tem")
	check(not bool(StoryPath.make_film(reg, h, "anime").ok), "e filmar explica que não achou a gravação")
	# B6: apagar rascunho (capítulo vivido não é rascunho que se apaga).
	var d2 := StoryPath.create(s, "Um rascunho para apagar")
	check(StoryPath.remove(s, str(d2.id)) and StoryPath.find(s, str(d2.id)).is_empty(), "rascunho apagado")
	check(not StoryPath.remove(s, str(h.id)), "capítulo já vivido não some por aqui")
	# A4: trocar o poder num exemplo dá uma cópia com nome próprio.
	var g := StoryPath.give_power(reg, "base:entidade.jhon_black", "velocista", 3)
	check(bool(g.ok) and bool(g.copia) and str(reg.get_def(str(g.id)).nome) == "Jhon Black (meu)", "cópia com nome próprio: %s" % reg.get_def(str(g.get("id", ""))).get("nome", "?"))
	check(int(g.substituiu) >= 1, "e avisa quantos poderes saíram da ficha")
	ReplayStore.base_dir = ""
	wipe(ROOT)
