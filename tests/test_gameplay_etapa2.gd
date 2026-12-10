extends ForjaTest
## Etapa 2 do pedido de direção — Gameplay: encarnar (GP-01 a GP-05), manchetes (GP-06, GP-07),
## fios (GP-08 a GP-11) e o critério de aceite: universo com 3+ regiões, ler as manchetes, escolher
## um fio, encarnar um envolvido sugerido, chegar ao lugar e resolver; trocar de pessoa, passar
## 1 mês e ver nas manchetes a consequência. Semente fixa.

const ROOT := "user://teste_gameplay2"
const U := "base:universo.exemplos"


func _session(reg: ContentRegistry) -> UniverseSession:
	wipe(ROOT)
	UniverseWorld.ensure_planet(U, ROOT)
	return UniverseSession.open(reg, U, ROOT)


func _world(s: UniverseSession, reg: ContentRegistry, dir: PackedFloat64Array) -> Dictionary:
	var spec := s.planet.planet.spec
	var fr := LocalFrame.at_global(spec, PlanetMath.scale(dir, spec.radius()))
	var g := PlanetGround.new(s.planet.planet, fr)
	var w := SimWorld.new(reg, U)
	w.arena_radius = 1.0e9
	w.set_terrain(g, Vector2.ZERO)
	return {"w": w, "fr": fr, "g": g}


## Entra no mundo como a pessoa `iid` (o que o jogo faz ao recarregar depois de encarnar).
func _enter(s: UniverseSession, reg: ContentRegistry, iid: String) -> Dictionary:
	var m := _world(s, reg, s.planet_dir(iid))
	var w: SimWorld = m.w
	var uw := UniverseWorld.new(s, w, m.fr)
	var e := w.restore_entity(s.instances()[iid], true)
	e.position = Vector3(0, (m.g as PlanetGround).surface_at(0.0, 0.0) + 0.2, 0)
	e.controller = "jogador"
	e.memory.inst_id = iid
	uw.attach_player(e, iid)
	return {"w": w, "uw": uw, "p": e}


func _run(uw: UniverseWorld, w: SimWorld, focus: Vector3, seconds: float) -> Array:
	var out := []
	var dt := 1.0 / 30.0
	for k in int(seconds * 30.0):
		w.step(w.clock.step(dt))
		out += uw.tick(dt, focus)
	return out


func _live(w: SimWorld, iid: String) -> EntityState:
	for e in w.entities:
		if str(e.memory.get("inst_id", "")) == iid:
			return e
	return null


func test_ambicoes_saem_da_vida_e_mudam_com_ela() -> void:
	var reg := make_registry("gp_amb")
	var s := _session(reg)
	var a := s.add_instance("base:entidade.aprendiz", "varn")
	var b := s.add_instance("base:entidade.habitante", "varn", Vector3(3, 0, 0))
	var c := s.add_instance("base:entidade.habitante", "varn", Vector3(-3, 0, 0))
	var sw := s.social()
	var base := Ambitions.of(s, a)
	check(base.size() >= 1 and base.size() <= 3, "ambições da ficha (objetivos da vida): %s" % [Ambitions.texts(s, a)])
	check(base.all(func(x: Dictionary) -> bool: return not str(x.texto).contains("{")), "sem chave sobrando no texto")
	sw.begin_now()
	sw.remember(a, b, "matou", c)
	sw.d.juras[a] = {"alvo": b, "dia": s.day(), "motivo": " pela morte de alguém", "origem": ""}
	sw.d.protecoes[c] = {"por": a, "ate": s.day() + 90}
	sw.change(a, c, {"afeto": 80.0})
	sw.end_now()
	var now := Ambitions.of(s, a)
	eq(now.size(), 3, "no máximo 3")
	eq(str(now[0].tipo), "vingar_morte", "a jura vem primeiro: %s" % str(now[0].texto))
	check(str(now[0].texto).contains(sw.nome(b)) and str(now[0].texto).contains(sw.nome(c)), "diz de quem e por quem")
	check(now.any(func(x: Dictionary) -> bool: return str(x.tipo) == "proteger" and str(x.alvo) == c), "proteger quem ama")
	eq(JSON.stringify(Ambitions.of(s, a)), JSON.stringify(now), "mesma pergunta, mesma resposta")
	# A vida muda, a ambição muda.
	sw.d.juras.erase(a)
	check(not Ambitions.of(s, a).any(func(x: Dictionary) -> bool: return str(x.tipo).begins_with("vingar")), "sem jura, sem vingança nas ambições")
	check(Ambitions.of(s, "nao_existe").is_empty(), "quem não existe não tem ambição")
	wipe(ROOT)


func test_manchetes_pela_importancia_configuravel() -> void:
	var reg := make_registry("gp_man")
	var s := _session(reg)
	var a := s.add_instance("base:entidade.aprendiz", "varn")
	var b := s.add_instance("base:entidade.habitante", "bosque_antigo")
	Headlines.mark_read(s)
	check(Headlines.since(s).is_empty(), "nada novo: nenhuma manchete")
	s._advance_clock(86400.0)
	var entries := [
		{"tipo": "rotina", "texto": "Dia comum em Varn.", "regiao": "varn"},
		{"tipo": "duelo", "texto": "Um duelo qualquer.", "envolvidos": [b], "regiao": "bosque_antigo", "social": true, "peso": 3},
		{"tipo": "romance", "texto": "Um namoro começou.", "envolvidos": [b], "regiao": "bosque_antigo", "social": true, "peso": 5},
		{"tipo": "morte", "texto": "Alguém morreu em Varn.", "envolvidos": [a], "regiao": "varn", "social": true, "peso": 10},
		{"tipo": "estado", "subtipo": "guerra", "texto": "Dois Estados entraram em guerra."},
		{"tipo": "artefato", "texto": "Acharam uma espada.", "envolvidos": [b], "regiao": "bosque_antigo", "social": true, "peso": 6},
		{"tipo": "casamento", "texto": "Um casamento em Bosque.", "envolvidos": [b], "regiao": "bosque_antigo", "social": true, "peso": 6},
		{"tipo": "nascimento", "texto": "Nasceu uma criança.", "envolvidos": [b], "regiao": "bosque_antigo", "social": true, "peso": 6},
		{"tipo": "viagem", "texto": "Fulano partiu.", "quem": b},
		{"tipo": "populacao", "texto": "Varn: tranquila → tensa"}]
	for e in entries:
		s.state.add_chronicle(e)
	var hl := Headlines.since(s)
	check(hl.size() >= 3 and hl.size() <= 5, "de 3 a 5 manchetes (%d)" % hl.size())
	eq(str(hl[0].tipo), "morte", "a morte vem primeiro")
	eq(str(hl[1].tipo), "guerra", "depois a guerra")
	check(not hl.any(func(h: Dictionary) -> bool: return str(h.tipo) in ["rotina", "viagem", "populacao"]), "rotina, passeio e humor da cidade não são manchete")
	check(float(Headlines.rules(s).piso) > float(Headlines.rules(s).peso.viagem), "passeio fica abaixo do piso")
	var quiet: Dictionary = Headlines.cfg().duplicate(true)
	quiet.peso.morte = 0
	quiet.peso.guerra = 0
	quiet.peso.artefato = 0
	quiet.peso.romance = 0
	quiet.peso.casamento = 0
	quiet.peso.nascimento = 0
	var qh := Headlines.since(s, -2.0, quiet)
	eq(qh.map(func(h: Dictionary) -> String: return str(h.tipo)), ["duelo"], "dia parado: só entra o que passa do piso — o mínimo de 3 não enche com rotina")
	# Quem sugerir: nunca um morto nem uma criança.
	var kid := s.add_instance("base:entidade.habitante", "varn", Vector3(5, 0, 0))
	s.social().d.idade[kid] = 9.0
	var dead := s.add_instance("base:entidade.habitante", "varn", Vector3(6, 0, 0))
	s.instances()[dead].estado = "morto"
	eq(Headlines.suggest(s, [dead, kid], ""), "", "morto e criança não são sugeridos")
	eq(Headlines.suggest(s, [dead, kid, a], ""), a, "o adulto vivo é")
	check(not Headlines.suggest(s, [], "varn") in [dead, kid, ""], "sem envolvidos: alguém adulto e vivo do lugar")
	var m: Dictionary = hl[0]
	eq(str(m.regiao), "varn", "cada manchete sabe onde foi")
	eq(str(m.sugestao), a, "e sugere um envolvido vivo para encarnar")
	var art: Array = hl.filter(func(h: Dictionary) -> bool: return str(h.tipo) == "artefato")
	check(not art.is_empty() and str(art[0].sugestao) == b and str(art[0].lugar) == "Bosque Antigo", "ir até lá e quem encarnar")
	# As regras são dados: outra tabela, outra ordem.
	var rules: Dictionary = Headlines.cfg().duplicate(true)
	rules.peso.romance = 30
	rules.peso.morte = 1
	var hl2 := Headlines.since(s, -2.0, rules)
	eq(str(hl2[0].tipo), "romance", "trocando os pesos, o romance vira a primeira")
	var tipos2: Array = hl2.map(func(h: Dictionary) -> String: return str(h.tipo))
	check(not "morte" in tipos2, "e a morte, com peso 1, sai das 5 (%s)" % [tipos2])
	# E o criador ajusta no painel, por universo: quantas e o que pesa mais (fica salvo no universo).
	Headlines.set_rule(s, "max", 3)
	eq(Headlines.since(s).size(), 3, "mostrar até 3")
	Headlines.set_rule(s, "max", 8)
	eq(Headlines.since(s).size(), 7, "mostrar até 8: entram as 7 que passam do piso")
	var before_pos := Headlines.since(s).map(func(h: Dictionary) -> String: return str(h.tipo)).find("romance")
	Headlines.set_rule(s, "destaque", ["romance"])
	var after_pos := Headlines.since(s).map(func(h: Dictionary) -> String: return str(h.tipo)).find("romance")
	check(after_pos >= 0 and (before_pos < 0 or after_pos < before_pos), "romance em destaque sobe (de %d para %d)" % [before_pos, after_pos])
	eq(s.save(), OK, "salvo")
	var back: Dictionary = UniverseSession.open(reg, U, ROOT).state.data.manchetes_regras
	check(int(back.max) == 8 and back.destaque == ["romance"], "a regra fica no universo (%s)" % back)
	Headlines.set_rule(s, "destaque", [])
	Headlines.set_rule(s, "max", 5)
	# Lido: some.
	Headlines.mark_read(s)
	check(Headlines.since(s).is_empty(), "depois de ler, não repete")
	wipe(ROOT)


func test_fios_abrem_resolvem_e_expiram() -> void:
	var reg := make_registry("gp_fios")
	var s := _session(reg)
	ForjaUUID.set_test_seed(22)
	var a := s.add_instance("base:entidade.aprendiz", "varn")
	var b := s.add_instance("base:entidade.habitante", "bosque_antigo")
	var c := s.add_instance("base:entidade.habitante", "varn", Vector3(4, 0, 0))
	var d := s.add_instance("base:entidade.habitante", "varn", Vector3(-4, 0, 0))
	var sw := s.social()
	var th := s.threads()
	th.refresh()
	var n0 := th.list().size()
	eq(n0, 0, "universo parado: nenhum fio")
	sw.begin_now()
	sw.change(a, b, {"ressentimento": 90.0})
	sw.d.juras[a] = {"alvo": b, "dia": s.day(), "motivo": " pela traição", "origem": ""}
	sw._set_bond(c, d, "rivais")
	sw.end_now()
	var sword := s.place_item("base:item.cajado_chamas", "ruinas_kael", Vector3(1, 0, 1))
	var rep := th.refresh()
	var kinds := th.list().map(func(t: Dictionary) -> String: return str(t.tipo))
	check("vinganca" in kinds, "a jura virou fio: %s" % [kinds])
	check("rivais" in kinds, "rivais na mesma cidade viraram fio")
	check(not sword.is_empty() and "artefato_largado" in kinds, "o artefato largado virou fio")
	eq(rep.abertos.size(), th.list().size() - n0, "o que abriu agora")
	var v: Dictionary = th.list({"de": a})[0]
	eq(str(v.tipo), "vinganca", "filtro: do meu personagem")
	eq(str(v.lugar), "bosque_antigo", "o lugar é onde está o alvo")
	check(str(v.titulo).contains(sw.nome(a)) and str(v.titulo).contains(sw.nome(b)) and not str(v.titulo).contains("{"), "título: %s" % v.titulo)
	check(not str(v.muda).is_empty() and not str(v.muda).contains("{"), "o que pode mudar: %s" % v.muda)
	check(a in v.sugestoes and b in v.sugestoes, "sugere os dois lados para encarnar")
	sw.d.idade[b] = 8.0
	th.refresh()
	check(not b in th.list({"de": a})[0].sugestoes and a in th.list({"de": a})[0].sugestoes, "criança envolvida não é sugerida para encarnar")
	sw.d.idade[b] = 30.0
	th.refresh()
	var walker := s.add_instance("base:entidade.habitante", "varn", Vector3(8, 0, 0))
	s.instances()[walker].importante = false
	check(bool(s.start_travel(walker, "ruinas_kael", "quer conhecer Ruínas de Kael").ok), "gente comum saiu a passeio")
	th.refresh()
	check(not th.list().any(func(t: Dictionary) -> bool: return str(t.tipo) == "viagem"), "passeio de gente comum não vira fio")
	s.instances()[walker].importante = true
	th.refresh()
	check(th.list().any(func(t: Dictionary) -> bool: return str(t.tipo) == "viagem" and walker in t.envolvidos), "a viagem de alguém importante vira")
	s.instances()[walker].importante = false
	check(th.list({"perto": "ruinas_kael"}).any(func(t: Dictionary) -> bool: return str(t.tipo) == "artefato_largado"), "filtro: perto de mim")
	var R: float = s.planet.planet.spec.radius()
	var far_km: float = PlanetMath.angle(PlanetMath.of(s.region_planet("geleira_ossa").dir), PlanetMath.of(s.region_planet("varn").dir)) * R / 1000.0
	check(far_km > float(StoryThreads.cfg().perto_km), "a Geleira fica longe de Varn (%.0f km; perto = até %d km)" % [far_km, int(StoryThreads.cfg().perto_km)])
	check(th.list({"perto": "varn"}).any(func(t: Dictionary) -> bool: return str(t.tipo) == "rivais"), "perto de Varn: os rivais de Varn entram")
	check(th.list({"perto": "geleira_ossa"}).is_empty(), "perto da Geleira: nada do que é de Varn, Kael ou Bosque entra")
	check(th.list({"canone": true}).is_empty(), "filtro: do meu cânone (ninguém aqui é autoral)")
	s.instances()[a].origem = "autoral"
	check(th.list({"canone": true}).any(func(t: Dictionary) -> bool: return str(t.id) == str(v.id)), "com gente autoral, entra")
	# Resolve pelo que acontece: a derruba b de verdade (ponte do mundo de corpo inteiro).
	s._advance_clock(3600.0)
	sw.begin_now()
	var res := sw.live_defeat(a, b, false, "bosque_antigo")
	sw.end_now()
	eq(str(res.tipo), "vinganca", "derrubar o alvo da jura cumpre a vingança")
	var rep2 := th.refresh()
	check(rep2.resolvidos.any(func(t: Dictionary) -> bool: return str(t.id) == str(v.id)), "o fio se resolveu")
	var done: Dictionary = th.closed(60).filter(func(t: Dictionary) -> bool: return str(t.id) == str(v.id))[0]
	eq(str(done.status), "resolvido", "guardado como resolvido")
	check(str(done.desfecho).contains(sw.nome(a)) and str(done.desfecho).contains(sw.nome(b)), "com o desfecho da crônica: %s" % done.desfecho)
	check(th.list({"de": a}).is_empty(), "e saiu dos abertos")
	# Ninguém age: expira (e não reabre sozinho enquanto nada mudar).
	var riv: Dictionary = th.list().filter(func(t: Dictionary) -> bool: return str(t.tipo) == "rivais")[0]
	s._advance_clock(86400.0 * 200.0)
	var rep3 := th.refresh()
	check(rep3.expirados.any(func(t: Dictionary) -> bool: return str(t.id) == str(riv.id)), "rivais parados por 200 dias: o fio expira")
	th.refresh()
	check(not th.list().any(func(t: Dictionary) -> bool: return str(t.id) == str(riv.id)), "não reabre sem nada novo")
	# Mesmo depois de o histórico girar (60 encerrados), o expirado não volta sozinho.
	for k in 70:
		th.d.encerrados.append({"id": "lixo|%d" % k, "status": "resolvido", "titulo": "x", "tipo": "viagem"})
	th.refresh()
	th.refresh()
	check(not th.list().any(func(t: Dictionary) -> bool: return str(t.id) == str(riv.id)), "nem depois de o histórico girar")
	# Um fio por dia sozinho: passar o tempo atualiza os fios sem ninguém pedir.
	sw.begin_now()
	sw.d.juras[c] = {"alvo": a, "dia": s.day(), "motivo": "", "origem": "", "ultima": s.day()}
	sw.end_now()
	check(not th.list().any(func(t: Dictionary) -> bool: return str(t.id) == "vinganca|%s|%s" % [c, a]), "ainda não atualizou")
	sw.set_rule("mortes", false)
	s.advance(24.0, 5)
	check(th.list().any(func(t: Dictionary) -> bool: return str(t.id) == "vinganca|%s|%s" % [c, a]) or th.closed().any(func(t: Dictionary) -> bool: return str(t.id) == "vinganca|%s|%s" % [c, a]),
		"um dia passou: o fio novo apareceu sozinho")
	# Envolvido morre por outra pessoa: o desfecho é a morte, não "ninguém anotou".
	sw.begin_now()
	sw.d.juras[d] = {"alvo": c, "dia": s.day(), "motivo": "", "origem": "", "ultima": s.day()}
	sw.end_now()
	th.refresh()
	s._advance_clock(3600.0)
	sw.begin_now()
	sw.kill(c, a, "", "varn")
	sw.end_now()
	th.refresh()
	var dth: Array = th.closed().filter(func(t: Dictionary) -> bool: return str(t.id) == "vinganca|%s|%s" % [d, c])
	check(dth.size() == 1 and str(dth[0].desfecho).contains(sw.nome(c)) and str(dth[0].desfecho) != str(StoryThreads.cfg().desfecho_sem_registro), "alvo morto por terceiro: o desfecho é a morte (%s)" % (str(dth[0].desfecho) if not dth.is_empty() else "—"))
	# Guardado no universo: salva e reabre igual.
	eq(s.save(), OK, "salvou")
	var s2 := UniverseSession.open(reg, U, ROOT)
	eq(JSON.stringify(s2.threads().list().map(func(t: Dictionary) -> String: return str(t.id))), JSON.stringify(th.list().map(func(t: Dictionary) -> String: return str(t.id))), "os fios voltam iguais")
	check(s2.threads().closed().size() >= 2, "com o histórico")
	wipe(ROOT)


func test_fios_dos_estados_e_dos_acontecimentos() -> void:
	var reg := make_registry("gp_fios2")
	var s := _session(reg)
	var th := s.threads()
	s.state.schedule("base:evento.chegada_do_devorador", 5, 0.0, "teste")
	check(s.civs != null, "o universo tem Estados")
	var pid := s.civs.id_at(PlanetMath.of(s.region_planet("varn").dir))
	var st := s.civs.touch(s.state.data, pid, s.now())
	st.crise_semanas = 5
	var nbs := s.civs.neighbors(pid)
	if not nbs.is_empty():
		s.civs.touch(s.state.data, str(nbs[0]), s.now())
		st.guerras[str(nbs[0])] = {"desde": s.now(), "cansaco": 0.0}
	th.refresh()
	var kinds := th.list().map(func(t: Dictionary) -> String: return str(t.tipo))
	check("evento" in kinds, "acontecimento agendado virou fio: %s" % [kinds])
	check("crise" in kinds, "crise de regime virou fio")
	check(nbs.is_empty() or "guerra" in kinds, "guerra virou fio")
	var ev: Dictionary = th.list().filter(func(t: Dictionary) -> bool: return str(t.tipo) == "evento")[0]
	var evname := str(reg.get_def("base:evento.chegada_do_devorador").get("nome", "?"))
	check(str(ev.titulo).contains(evname) and not str(ev.titulo).contains("{"), "título do acontecimento com o nome dele: %s" % ev.titulo)
	# Mestre e aprendiz.
	var ap := s.add_instance("base:entidade.aprendiz", "varn")
	var ms := s.add_instance("base:entidade.habitante", "varn", Vector3(2, 0, 0))
	s.social().d.mestres[ap] = ms
	th.refresh()
	check(not th.list().any(func(t: Dictionary) -> bool: return str(t.tipo).begins_with("mestre")), "mestre por perto: sem fio")
	check(bool(s.start_travel(ms, "geleira_ossa", "foi buscar um remédio").ok), "o mestre partiu")
	th.refresh()
	var mt: Array = th.list().filter(func(t: Dictionary) -> bool: return str(t.tipo) == "mestre_sumido")
	check(mt.size() == 1 and ap in mt[0].sugestoes, "o mestre saiu: fio para o aprendiz (%s)" % (str(mt[0].titulo) if not mt.is_empty() else "—"))
	check(th.list().any(func(t: Dictionary) -> bool: return str(t.tipo) == "viagem" and ms in t.envolvidos), "e a viagem com motivo também é fio")
	# A crise passa: o fio se resolve sozinho.
	st.crise_semanas = 0
	var rep := th.refresh()
	check(rep.resolvidos.any(func(t: Dictionary) -> bool: return str(t.tipo) == "crise"), "a crise passou: fio resolvido sem ninguém encarnar")
	wipe(ROOT)


func test_encarnar_qualquer_pessoa_e_a_ia_retoma() -> void:
	var reg := make_registry("gp_enc")
	var s := _session(reg)
	ForjaUUID.set_test_seed(5)
	var me := s.add_instance("base:entidade.aprendiz", "varn")
	var pop := SocialWeb.populate(s, "varn", 6, 9)
	var sw := s.social()
	sw.d.idade[str(pop.instancias[pop.instancias.size() - 1])] = 9.0      # garante um menor sem etiqueta "crianca" na ficha
	var adults: Array = (pop.instancias as Array).filter(func(x: Variant) -> bool: return sw.can_fight(str(x)))
	var kids: Array = (pop.instancias as Array).filter(func(x: Variant) -> bool: return not sw.can_fight(str(x)))
	check(adults.size() >= 2, "gente comum adulta (%d)" % adults.size())
	var other := str(adults[0])
	check(s.instance_origin(other) in ["populacao", "gerado"], "é gente comum gerada, não um personagem seu (%s)" % s.instance_origin(other))
	eq(s.save(), OK, "salvo")
	var g := _enter(s, reg, me)
	var uw: UniverseWorld = g.uw
	var w: SimWorld = g.w
	_run(uw, w, g.p.position, 1.5)
	# O que você fazia fica na pessoa (objetivo e atividade da vida dela).
	var mine: EntityState = g.p
	check(not mine.life.is_empty(), "a pessoa tem vida própria")
	mine.life.objetivo = "ficar_mais_forte"
	mine.life.atividade = {"tipo": "treinar", "atividade": "musculacao", "minutos": 12.0, "inicio": 0.0}
	mine.props.set_base("forca", mine.props.num("forca") + 3.0)
	var force := mine.props.num("forca")
	eq(uw.can_incarnate(other), "", "gente comum também pode ser encarnada")
	check(not uw.can_incarnate(me).is_empty(), "você já é você")
	var kid := str(kids[0]) if not kids.is_empty() else str(adults[adults.size() - 1])
	check(not sw.can_fight(kid), "há um menor de 16 na cidade (%.0f anos)" % sw.age(kid))
	check(not bool(uw.incarnate(kid).ok), "criança não é encarnada")
	# Criança nunca é alvo: nenhum dano entra, e nada vira duelo — pela idade, com ou sem etiqueta na ficha.
	var kid_body := _live(w, kid)
	check(kid_body != null, "a criança está na cidade")
	if kid_body != null:
		check("crianca" in kid_body.tags, "ganhou corpo já marcada como criança (pela idade no universo)")
		var hp0 := kid_body.props.num(w.combat.integrity_key())
		w.combat.damage(kid_body, 1.0e6, g.p, "impacto", "teste")
		eq(kid_body.props.num(w.combat.integrity_key()), hp0, "dano em criança não entra")
		check(kid_body.is_active(), "ela continua de pé")
	sw.begin_now()
	eq(str(sw.live_defeat(me, kid, false, "varn").tipo), "", "e 'derrotar' criança não vira duelo na crônica")
	sw.end_now()
	check(not bool(uw.incarnate("ninguem").ok), "quem não existe, não")
	var r := uw.incarnate(other)
	check(bool(r.ok), "encarnou outra pessoa (%s)" % r.get("erro", ""))
	eq(s.player_iid(), other, "agora você é ela")
	eq(str(s.state.data.get("ultimo_encarnado", "")), me, "o universo lembra quem você era")
	w.dispose()
	# Recarrega no corpo novo: é a instância dela, com o que é dela.
	var g2 := _enter(s, reg, other)
	var uw2: UniverseWorld = g2.uw
	var w2: SimWorld = g2.w
	eq(str(g2.p.memory.inst_id), other, "o corpo é a instância dela")
	eq(g2.p.nome, sw.nome(other), "com o nome dela")
	check((g2.p.powers.size()) == (s.instances()[other].get("poderes", []) as Array).size(), "com os poderes do registro dela")
	_run(uw2, w2, g2.p.position, 2.0)
	# Quem você era voltou a ser NPC, do ponto onde parou.
	var old := _live(w2, me)
	check(old != null, "quem você era está na cidade")
	if old != null:
		eq(old.controller, "ia", "a IA retomou")
		near(old.props.num("forca"), force, 0.01, "com o que ganhou enquanto era você")
		eq(str(old.life.get("objetivo", "")), "ficar_mais_forte", "o mesmo objetivo")
		eq(str(old.life.get("atividade", {}).get("tipo", "")), "treinar", "a mesma atividade, de onde parou")
		var before := float(old.life.atividade.get("minutos", 0.0))
		_run(uw2, w2, g2.p.position, 4.0)
		check(str(old.life.get("atividade", {}).get("tipo", "")) != "" , "e segue a vida (atividade: %s)" % str(old.life.get("atividade", {}).get("tipo", "")))
		check(float(old.life.get("atividade", {}).get("minutos", 0.0)) != before or str(old.life.atividade.tipo) != "treinar", "o tempo dela anda")
	# Voltar a criador: ninguém encarnado, a pessoa fica.
	var lv := uw2.leave_body()
	check(bool(lv.ok), "saiu do corpo (%s)" % lv.get("erro", ""))
	eq(s.player_iid(), "", "ninguém encarnado")
	check(uw2.is_creator(), "você é o criador")
	check(s.state.data.has("olhar"), "o olhar fica onde você estava")
	check(not str(s.instances()[other].get("regiao", "")).is_empty(), "e ela mora onde estava")
	w2.dispose()
	wipe(ROOT)


func test_morte_de_quem_encarno_devolve_o_papel_de_criador() -> void:
	var reg := make_registry("gp_morte")
	var s := _session(reg)
	ForjaUUID.set_test_seed(8)
	var me := s.add_instance("base:entidade.aprendiz", "varn")
	var foe := s.add_instance("base:entidade.habitante", "varn", Vector3(3, 0, 0), 2)
	var sw := s.social()
	sw.begin_now()
	sw.d.juras[foe] = {"alvo": me, "dia": s.day(), "motivo": "", "origem": ""}
	sw.end_now()
	s.threads().refresh()
	check(s.threads().list({"de": me}).size() == 1, "há um fio de vingança contra você")
	var g := _enter(s, reg, me)
	var uw: UniverseWorld = g.uw
	var w: SimWorld = g.w
	_run(uw, w, g.p.position, 1.5)
	var enemy := _live(w, foe)
	check(enemy != null, "o inimigo está de corpo inteiro")
	if enemy == null:
		w.dispose()
		return
	# Regra "ferido": cai, é socorrido, continua vivo e continua sendo você.
	sw.set_rule("morte_encarnado", "ferido")
	w.combat.damage(g.p, 1.0e6, enemy, "impacto", "teste")
	var evs := _run(uw, w, g.p.position, 0.2)
	check(evs.any(func(e: Dictionary) -> bool: return str(e.tipo) == "encarnado_caiu"), "regra ferido: caiu, mas não morreu")
	eq(s.player_iid(), me, "continua sendo você")
	check(str(s.instances()[me].get("estado", "ativo")) != "morto", "vivo")
	check((s.state.data.cronologia as Array).any(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "ferido"), "a crônica registra o socorro")
	_run(uw, w, g.p.position, 8.0)
	g.p.state = "ativo"
	g.p.props.set_base(w.combat.integrity_key(), 50.0)
	w.combat.damage(g.p, 1.0e6, enemy, "impacto", "teste")
	_run(uw, w, g.p.position, 0.2)
	eq((s.state.data.cronologia as Array).filter(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "ferido").size(), 1, "cair de novo no mesmo dia não repete o registro")
	check((s.state.data.cronologia as Array).any(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "vinganca" and str(c.get("resultado", "")) == "venceu" and bool(c.get("ao_vivo", false))),
		"quem jurou vingança e derrubou você cumpriu a jura (ao vivo)")
	check(not sw.d.juras.has(foe), "a jura acabou")
	# Regra padrão: a morte é de verdade.
	sw.set_rule("morte_encarnado", "definitiva")
	_run(uw, w, g.p.position, 8.0)
	g.p.state = "ativo"
	g.p.props.set_base(w.combat.integrity_key(), 50.0)
	w.combat.damage(g.p, 1.0e6, enemy, "impacto", "teste")
	evs = _run(uw, w, g.p.position, 0.2)
	check(evs.any(func(e: Dictionary) -> bool: return str(e.tipo) == "encarnado_morreu"), "morreu de verdade")
	eq(str(s.instances()[me].get("estado", "")), "morto", "a pessoa morreu no universo")
	eq(s.player_iid(), "", "ninguém encarnado")
	check(uw.is_creator(), "você voltou ao papel de criador")
	var deaths := (s.state.data.cronologia as Array).filter(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "morte")
	check(deaths.size() == 1 and str(deaths[0].texto).contains(sw.nome(foe)), "a crônica registra a morte e quem matou")
	check(s.threads().list({"de": me}).is_empty(), "o fio se resolveu")
	check(not bool(uw.incarnate(me).ok), "morto não se encarna")
	# A história segue: salvar funciona sem corpo e o tempo passa.
	eq(uw.save_all(), OK, "salva como criador")
	var d0 := s.day()
	uw.advance_hours(48.0)
	eq(s.day(), d0 + 2, "o universo continua")
	check(bool(uw.incarnate(foe).ok), "e dá para encarnar outra pessoa")
	w.dispose()
	wipe(ROOT)


## GP-12 e GP-13: como criador (sem corpo) dá para assistir um lugar e gravar o que acontece nele.
func test_criador_assiste_e_grava_no_meu_universo() -> void:
	var reg := make_registry("gp_dir")
	var s := _session(reg)
	ForjaUUID.set_test_seed(31)
	var a := s.add_instance("base:entidade.aprendiz", "varn")
	var b := s.add_instance("base:entidade.habitante", "varn", Vector3(4, 0, 0))
	eq(s.player_iid(), "", "ninguém encarnado: você entra como criador")
	var m := _world(s, reg, PlanetMath.of(s.region_planet("varn").dir))
	var w: SimWorld = m.w
	var uw := UniverseWorld.new(s, w, m.fr)
	check(uw.is_creator(), "papel de criador")
	var eye := Vector3(0, 30, 0)
	_run(uw, w, eye, 1.5)
	check(uw.presence.live.has("varn"), "o lugar que você olha ganha corpo")
	check(_live(w, a) != null and _live(w, b) != null, "as pessoas estão lá, vivendo")
	check(w.entities.all(func(e: EntityState) -> bool: return e.controller != "jogador"), "ninguém é você")
	# Gravar (F7) como na arena: o replay vai para o Cinema.
	var ar := {"raio": 1.0e9, "planeta": {"seed": int(s.planet.meta.get("seed", 0)), "spec": s.planet.planet.spec.to_dict(), "frame": (m.fr as LocalFrame).to_dict(), "cidades": []}}
	var rec := ReplayRecorder.new()
	rec.start(w, {"titulo": "Meu Universo — teste", "arena": ar, "origem": "planeta"})
	var dt := 1.0 / 30.0
	for k in 90:
		w.step(w.clock.step(dt))
		uw.tick(dt, eye)
		rec.tick(dt)
	var data := rec.stop()
	check(not data.is_empty() and (data.quadros as Array).size() > 10, "gravou o que aconteceu (%d quadros)" % (data.get("quadros", []) as Array).size())
	var base := "user://teste_replays_gp"
	wipe(base)
	ReplayStore.base_dir = base
	var rid := ReplayStore.save(data)
	check(not rid.is_empty() and ReplayStore.list().any(func(r: Dictionary) -> bool: return str(r.id) == rid), "o replay está na lista do Cinema")
	var row: Array = ReplayStore.list().filter(func(r: Dictionary) -> bool: return str(r.id) == rid)
	eq(str(row[0].origem) if not row.is_empty() else "", "planeta", "gravado no planeta")
	check(not row.is_empty() and (row[0].participantes as Array).size() >= 2, "com as pessoas do universo como participantes")
	ReplayStore.base_dir = ""
	wipe(base)
	# Assistir um fio: o olhar vai para o lugar dele sem o tempo passar e sem encarnar ninguém.
	var t0 := s.now()
	var r := uw.go_to("bosque_antigo", eye, s.planet, "olhar", true)
	check(bool(r.ok), "o olhar foi até o lugar (%s)" % r.get("motivo", ""))
	eq(s.now(), t0, "sem viagem: o tempo não passa para um olhar")
	eq(s.player_iid(), "", "sem encarnar ninguém")
	var od: Array = s.state.data.get("olhar", {}).get("dir", [])
	var bd: Array = PlanetMath.to_array(uw.arrival_dir("bosque_antigo"))
	check(od.size() == 3 and absf(float(od[0]) - float(bd[0])) < 1e-9 and absf(float(od[2]) - float(bd[2])) < 1e-9, "o olhar está no Bosque Antigo")
	eq(str(s.instances()[a].regiao), "varn", "quem estava de corpo inteiro voltou para o universo no lugar dela")
	w.dispose()
	wipe(ROOT)


## Critério de aceite da Etapa 2 (semente fixa).
func test_aceite_etapa2_manchetes_fio_encarnar_resolver_trocar_e_consequencia() -> void:
	var reg := make_registry("gp_aceite")
	var s := _session(reg)
	ForjaUUID.set_test_seed(2026)
	check(s.regions().size() >= 3, "universo com pelo menos 3 regiões (%d)" % s.regions().size())
	var varn := SocialWeb.populate(s, "varn", 10, 3)
	var bosque := SocialWeb.populate(s, "bosque_antigo", 8, 4)
	check(bool(varn.ok) and bool(bosque.ok), "gente morando em duas regiões")
	var sw := s.social()
	sw.set_rule("mortes", false)          # o teste precisa dos dois vivos até você chegar
	Headlines.mark_read(s)
	# O universo vive: alguém de Bosque mata um pai de família de Varn e volta para casa.
	s.advance(24.0 * 5.0, 11)
	var fams: Array = (varn.instancias as Array).filter(func(x: Variant) -> bool:
		return sw.can_fight(str(x)) and sw.relatives(str(x)).any(func(r: Variant) -> bool: return sw.can_fight(str(r)) and str(s.instances()[r].get("estado", "ativo")) != "morto"))
	check(not fams.is_empty(), "há famílias em Varn")
	var victim := str(fams[0])
	var killer := str((bosque.instancias as Array).filter(func(x: Variant) -> bool: return sw.can_fight(str(x)))[0])
	sw.begin_now()
	sw.kill(victim, killer, " numa briga de estrada", "varn")
	sw.end_now()
	# A família jura vingança por conta própria (desejo social), em poucos dias.
	var avenger := ""
	for k in 40:
		s.advance(24.0, 100 + k)
		for x in sw.d.juras:
			if str(sw.d.juras[x].get("alvo", "")) == killer:
				avenger = str(x)
		if not avenger.is_empty():
			break
	check(not avenger.is_empty(), "alguém da família jurou vingança sozinho")
	if avenger.is_empty():
		wipe(ROOT)
		return
	eq(str(s.instances()[killer].get("regiao", "")), "bosque_antigo", "quem matou mora em outra região")
	# 1) Leio as manchetes.
	var hl := Headlines.since(s)
	check(hl.size() >= 3 and hl.size() <= 5, "de 3 a 5 manchetes ao entrar (%d)" % hl.size())
	eq(str(hl[0].tipo), "morte", "a morte é a primeira manchete: %s" % str(hl[0].texto))
	check(hl.all(func(h: Dictionary) -> bool: return h.has("regiao") and h.has("sugestao") and h.has("texto")), "cada uma com onde foi e quem encarnar")
	Headlines.mark_read(s)
	# 2) Escolho um fio.
	var th := s.threads()
	th.refresh()
	var mine: Array = th.list().filter(func(t: Dictionary) -> bool: return str(t.tipo) == "vinganca" and avenger in t.envolvidos and killer in t.envolvidos)
	eq(mine.size(), 1, "o fio da vingança está aberto")
	var fio: Dictionary = mine[0]
	eq(str(fio.lugar), "bosque_antigo", "o lugar do fio é onde está quem matou")
	check(avenger in fio.sugestoes, "o fio sugere quem encarnar")
	eq(s.save(), OK, "salvo")
	# 3) Encarno o envolvido sugerido (entrei como criador).
	var m0 := _world(s, reg, PlanetMath.of(s.region_planet("varn").dir))
	var uw0 := UniverseWorld.new(s, m0.w, m0.fr)
	check(uw0.is_creator(), "entrei como criador")
	check(bool(uw0.incarnate(avenger).ok), "encarnei quem jurou")
	(m0.w as SimWorld).dispose()
	var g := _enter(s, reg, avenger)
	check(Ambitions.of(s, avenger).any(func(a: Dictionary) -> bool: return str(a.tipo).begins_with("vingar") and str(a.alvo) == killer), "a ambição dela é a vingança: %s" % [Ambitions.texts(s, avenger)])
	# 4) Chego ao lugar (viajando: o tempo da viagem passa).
	_run(g.uw, g.w, g.p.position, 1.0)
	var d0 := s.now()
	var trip := (g.uw as UniverseWorld).go_to("bosque_antigo", g.p.position, s.planet, "inst:" + avenger, true)
	check(bool(trip.ok) and float(trip.horas) > 0.0, "viajei até lá (%s)" % UniverseSession.duration_text(float(trip.get("horas", 0.0))))
	check(s.now() > d0, "a viagem levou tempo")
	(g.w as SimWorld).dispose()
	check(sw.d.juras.has(avenger), "a jura continua de pé (ninguém resolveu por mim)")
	var g2 := _enter(s, reg, avenger)
	var uw: UniverseWorld = g2.uw
	var w: SimWorld = g2.w
	_run(uw, w, g2.p.position, 2.0)
	check(uw.presence.live.has("bosque_antigo"), "cheguei ao Bosque Antigo")
	var foe := _live(w, killer)
	check(foe != null, "quem matou está lá, de corpo inteiro")
	if foe == null:
		w.dispose()
		wipe(ROOT)
		return
	# 5) Resolvo a situação: derrubo quem matou.
	var before := sw.value(killer, avenger, "ressentimento")
	w.combat.damage(foe, 1.0e6, g2.p, "impacto", "golpe")
	var evs := _run(uw, w, g2.p.position, 6.0)
	check(evs.any(func(e: Dictionary) -> bool: return str(e.tipo) == "derrota" and str(e.get("subtipo", "")) == "vinganca"), "o mundo registrou a vingança")
	check(not sw.d.juras.has(avenger), "a jura foi cumprida")
	var done: Array = th.closed().filter(func(t: Dictionary) -> bool: return str(t.id) == str(fio.id))
	check(done.size() == 1 and str(done[0].status) == "resolvido", "o fio se resolveu pelo que eu fiz")
	var outcome := str(done[0].desfecho) if not done.is_empty() else ""
	check(outcome.contains(sw.nome(avenger)) and outcome.contains(sw.nome(killer)), "desfecho: %s" % outcome)
	check(sw.value(killer, avenger, "ressentimento") > before, "quem caiu guarda mágoa (a história pode continuar)")
	# 6) Troco para outra pessoa.
	var other := str((bosque.instancias as Array).filter(func(x: Variant) -> bool: return str(x) != killer and uw.can_incarnate(str(x)).is_empty())[0])
	check(bool(uw.incarnate(other).ok), "troquei de pessoa")
	eq(s.player_iid(), other, "agora sou outra pessoa")
	var arec: Dictionary = s.instances()[avenger]
	check(not str(arec.get("regiao", "")).is_empty() or arec.has("mundo") or arec.has("viagem"), "quem eu era ficou no universo, vivendo por conta própria")
	eq(str(arec.get("controle", "")), "ia", "pela IA")
	Headlines.mark_read(s)               # o painel de manchetes abre ao recarregar no corpo novo; fechar marca como lido
	w.dispose()
	# 7) Passo 1 mês.
	var g3 := _enter(s, reg, other)
	var day0 := s.day()
	(g3.uw as UniverseWorld).advance_hours(24.0 * 30.0, 555)
	eq(s.day(), day0 + 30, "um mês depois")
	# 8) Vejo nas manchetes a consequência do que fiz.
	var hl2 := Headlines.since(s)
	check(hl2.size() >= 1 and hl2.size() <= 5, "manchetes do mês (%d)" % hl2.size())
	print("   manchetes do mês: ", hl2.map(func(h: Dictionary) -> String: return "[%s %.0f] %s" % [h.tipo, h.pontos, h.texto]))
	var mine2: Array = hl2.filter(func(h: Dictionary) -> bool: return avenger in h.envolvidos or killer in h.envolvidos)
	check(mine2.size() >= 1, "uma consequência NOVA do que eu fiz está nas manchetes do mês: %s" % [hl2.map(func(h: Dictionary) -> String: return str(h.texto))])
	check(not hl2.any(func(h: Dictionary) -> bool: return str(h.texto) == outcome), "e não é o registro antigo (esse eu já tinha lido)")
	(g3.w as SimWorld).dispose()
	# Salva e reabre igual.
	eq(s.save(), OK, "salvo")
	var s2 := UniverseSession.open(reg, U, ROOT)
	eq(s2.player_iid(), other, "reabre na pessoa em que parei")
	check(s2.threads().closed().any(func(t: Dictionary) -> bool: return str(t.id) == str(fio.id)), "com o fio encerrado no histórico")
	wipe(ROOT)


## Achados da revisão independente da Etapa 2: quem viajava e foi encarnado retoma o caminho;
## derrubado por aliado não morre; NPC que morre de corpo inteiro morre no universo.
func test_revisao_viajante_aliado_e_morte_de_npc() -> void:
	var reg := make_registry("gp_rev")
	var s := _session(reg)
	ForjaUUID.set_test_seed(77)
	var trav := s.add_instance("base:entidade.aprendiz", "varn")
	var me := s.add_instance("base:entidade.aprendiz", "varn", Vector3(2, 0, 0))
	var ally := s.add_instance("base:entidade.habitante", "varn", Vector3(4, 0, 0), 0)
	var foe := s.add_instance("base:entidade.habitante", "varn", Vector3(-4, 0, 0), 2)
	var sw := s.social()
	# Viajante: encarnar assume a viagem; ao sair, ela retoma o caminho para o mesmo destino.
	check(bool(s.start_travel(trav, "bosque_antigo", "vai ver a irmã").ok), "partiu")
	s.advance(0.3, 3)
	check(s.instances()[trav].has("viagem"), "está no caminho")
	eq(s.save(), OK, "salvo")
	var m0 := _world(s, reg, PlanetMath.of(s.region_planet("varn").dir))
	var uw0 := UniverseWorld.new(s, m0.w, m0.fr)
	check(bool(uw0.incarnate(trav).ok), "encarnei quem viajava")
	(m0.w as SimWorld).dispose()
	var g := _enter(s, reg, trav)
	check(not s.instances()[trav].has("viagem"), "a viagem é sua agora")
	eq(str(s.instances()[trav].get("destino_assumido", {}).get("para", "")), "bosque_antigo", "o destino dela ficou guardado")
	_run(g.uw, g.w, g.p.position, 1.0)
	check(bool((g.uw as UniverseWorld).leave_body().ok), "saí do corpo")
	(g.w as SimWorld).dispose()
	var rec: Dictionary = s.instances()[trav]
	check(rec.has("viagem") and str(rec.viagem.para) == "bosque_antigo", "ela retomou a viagem para o mesmo lugar (%s)" % [rec.keys()])
	eq(str(rec.viagem.get("motivo", "")), "vai ver a irmã", "pelo mesmo motivo")
	s.advance(24.0 * 3.0, 9)
	eq(str(s.instances()[trav].get("regiao", "")), "bosque_antigo", "e chegou")
	# Se você mesmo a leva para outro lugar, o destino antigo deixa de valer: ela fica onde você a deixou.
	check(bool(s.start_travel(trav, "varn", "volta para casa").ok), "partiu de novo")
	s.advance(0.3, 4)
	var mk := _world(s, reg, s.planet_dir(trav))
	var uwk := UniverseWorld.new(s, mk.w, mk.fr)
	check(bool(uwk.incarnate(trav).ok), "encarnei de novo")
	(mk.w as SimWorld).dispose()
	var gk := _enter(s, reg, trav)
	_run(gk.uw, gk.w, gk.p.position, 0.5)
	check(bool((gk.uw as UniverseWorld).go_to("ruinas_kael", gk.p.position, s.planet, "inst:" + trav, true).ok), "levei-a para Kael")
	(gk.w as SimWorld).dispose()
	var gk2 := _enter(s, reg, trav)
	_run(gk2.uw, gk2.w, gk2.p.position, 0.5)
	check(bool((gk2.uw as UniverseWorld).leave_body().ok), "saí do corpo em Kael")
	(gk2.w as SimWorld).dispose()
	eq(str(s.instances()[trav].get("regiao", "")), "ruinas_kael", "ela ficou em Kael (não parte para o destino antigo)")
	check(not s.instances()[trav].has("viagem") and not s.instances()[trav].has("destino_assumido"), "sem viagem pendurada")
	# Aliado derruba você: não é morte, mesmo com a regra definitiva.
	sw.set_rule("morte_encarnado", "definitiva")
	check(bool(UniverseWorld.new(s, _world(s, reg, PlanetMath.of(s.region_planet("varn").dir)).w, LocalFrame.at_global(s.planet.planet.spec, PlanetMath.scale(PlanetMath.of(s.region_planet("varn").dir), s.planet.planet.spec.radius()))).incarnate(me).ok), "encarnei outra pessoa")
	var g2 := _enter(s, reg, me)
	var uw: UniverseWorld = g2.uw
	var w: SimWorld = g2.w
	_run(uw, w, g2.p.position, 1.5)
	var friend := _live(w, ally)
	var enemy := _live(w, foe)
	check(friend != null and enemy != null, "aliado e inimigo de corpo inteiro")
	if friend == null or enemy == null:
		w.dispose()
		return
	check(not w.hostile(friend.team, g2.p.team), "o aliado é do seu lado")
	w.combat.damage(g2.p, 1.0e6, friend, "impacto", "treino")
	var evs := _run(uw, w, g2.p.position, 0.3)
	check(evs.any(func(e: Dictionary) -> bool: return str(e.tipo) == "encarnado_caiu"), "derrubado por aliado: caiu")
	check(not evs.any(func(e: Dictionary) -> bool: return str(e.tipo) == "encarnado_morreu"), "mas não morreu")
	eq(s.player_iid(), me, "continua sendo você")
	check(str(s.instances()[me].get("estado", "ativo")) != "morto", "vivo no universo")
	# NPC com política "morrer" cai de corpo inteiro: morre no universo e vai para a crônica.
	_run(uw, w, g2.p.position, 8.0)
	enemy.def = enemy.def.duplicate(true)
	enemy.def.derrota = {"politica": "morrer"}
	w.combat.damage(enemy, 1.0e6, g2.p, "impacto", "golpe")
	evs = _run(uw, w, g2.p.position, 0.3)
	check(evs.any(func(e: Dictionary) -> bool: return str(e.tipo) == "morreu" and str(e.inst) == foe), "o mundo avisa a morte")
	eq(str(s.instances()[foe].get("estado", "")), "morto", "morto no universo")
	check((s.state.data.cronologia as Array).any(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "morte" and foe in c.get("envolvidos", []) and me in c.get("envolvidos", [])), "com quem matou na crônica")
	eq(uw.save_all(), OK, "salvo")
	eq(str(s.instances()[foe].get("estado", "")), "morto", "e continua morto depois de salvar")
	check(not foe in s.instances_in("varn"), "não mora mais em Varn")
	w.dispose()
	wipe(ROOT)
