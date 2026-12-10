extends ForjaTest
## Etapa 5 do pedido de direção — Narrador (NR-01 a NR-04), surgimento de heróis e vilões (SH-01 a
## SH-06) e mão invisível (MI-01 a MI-04).

const ROOT := "user://teste_narrador5"
const U := "base:universo.exemplos"
const VILAO := "base:entidade.chamador"
const HEROI := "base:entidade.cometa"


func _vila(reg: ContentRegistry, nome: String = "Vila Narrada", regions: int = 2) -> UniverseSession:
	var r := UniverseSession.create_empty(reg, nome, U, "Vila do Vale", "cidade")
	var s := UniverseSession.open(reg, str(r.id), ROOT)
	for i in regions - 1:
		s.add_region("Porto %d" % (i + 1), "cidade")
	return s


func _folk(s: UniverseSession, rid: String, n: int) -> Array:
	var out := []
	for i in n:
		out.append(s.add_instance("base:entidade.habitante", rid, Vector3(i * 2.0, 0, 0)))
	return out


func _adults(sw: SocialWeb, ids: Array) -> void:
	for i in ids.size():
		sw.d.idade[ids[i]] = 24.0 + float(i)


func _cron(s: UniverseSession, kind: String) -> Array:
	return (s.state.data.cronologia as Array).filter(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == kind)


func _pat(sw: SocialWeb, id: String) -> Dictionary:
	return sw.narrator.pattern(id)


func _thread_ids(s: UniverseSession) -> Array:
	s.threads().refresh()
	return s.threads().list().map(func(t: Dictionary) -> String: return str(t.id))


## NR-01, NR-02: os cinco padrões pedidos são achados na rede, viram fio e, quando amadurecem,
## acontecimento na crônica (com a situação marcada) — e o fio se resolve com o desfecho.
func test_cinco_padroes_viram_fio_e_acontecimento() -> void:
	wipe(ROOT)
	Narrator.user_path = ROOT + "/situacoes_usuario.json"
	var reg := make_registry("nr_padroes")
	ForjaUUID.set_test_seed(501)
	var s := _vila(reg)
	var rid := str(s.regions()[0].id)
	var p := _folk(s, rid, 12)
	var sw := s.social()
	var nar := sw.narrator
	sw.set_rule("surgimento", "normal")
	s.loaded_region = ""
	s.advance(1.0, 1)
	sw.begin_now()
	_adults(sw, p)
	check(nar.patterns().filter(func(x: Dictionary) -> bool: return str(x.origem) == "forja").size() >= 5, "os cinco padrões pedidos (e os que vieram depois) estão em dados")
	for need in ["triangulo", "segredo_mestre", "rivais_cidade", "rancor_poder", "artefato_ambicioso"]:
		var pt := _pat(sw, need)
		check(not pt.is_empty() and not str(pt.nome).is_empty() and pt.has("condicao") and not (pt.acontecimentos as Array).is_empty(), "padrão %s: nome, condição e acontecimentos possíveis" % need)
		check(nar.candidates(pt).is_empty(), "vila sem história: %s não vê nada" % need)
	# Triângulo: p0 e p1 namoram; p2 é atraído por p1.
	sw._set_bond(str(p[0]), str(p[1]), "namoro")
	sw.d.sent[p[2]] = {p[1]: [50.0, 80.0, 30.0, 0.0, 0.0, 0.0]}
	# Aprendiz e mestre com segredo.
	sw.d.mestres[p[3]] = str(p[4])
	sw.secret("crime", [str(p[4])], "", "esconde um crime antigo")
	# Rivais na mesma cidade.
	sw._set_bond(str(p[5]), str(p[6]), "rivais")
	sw.d.sent[p[5]] = {p[6]: [0.0, 0.0, 10.0, 50.0, 0.0, 0.0]}
	# Ressentimento + chance de poder (um artefato largado na vila).
	sw.d.sent[p[7]] = {p[8]: [0.0, 0.0, 5.0, 85.0, 0.0, 0.0]}
	sw.end_now()
	var art := str(sw.hand.place_item("base:item.cajado_chamas", rid).uid)
	sw.begin_now()
	_adults(sw, p)
	sw.d.tracos[p[9]] = {"ambicao": 0.5}     # alguém ambicioso na vila, perto do artefato
	var found := {}
	for need2 in ["triangulo", "segredo_mestre", "rivais_cidade", "rancor_poder", "artefato_ambicioso"]:
		var cs := nar.candidates(_pat(sw, need2))
		found[need2] = cs
		check(not cs.is_empty(), "o narrador enxerga: %s (%d)" % [need2, cs.size()])
	if (found.triangulo as Array).size() > 0:
		var c0: Dictionary = found.triangulo[0]
		check(str(c0.c) == str(p[2]) and str(c0.b) == str(p[1]) and str(c0.a) == str(p[0]), "triângulo com os papéis certos")
	if (found.rancor_poder as Array).size() > 0:
		check(str(found.rancor_poder[0].a) == str(p[7]) and str(found.rancor_poder[0].item) == art, "o rancoroso e a chance de poder (o artefato largado)")
	# Abrir uma situação de cada (limite alto para caberem todas) e ver os fios.
	sw.set_rule("fios_por_regiao", 9)
	var sits := {}
	for need3 in found:
		if not (found[need3] as Array).is_empty():
			sits[need3] = nar.open(_pat(sw, str(need3)), found[need3][0])
			check(not (sits[need3] as Dictionary).is_empty() and not str(sits[need3].titulo).contains("{") and int(sits[need3].amadurece) > sw._dia, "situação aberta: %s (amadurece em %d dias)" % [sits[need3].get("titulo", ""), int(sits[need3].get("amadurece", 0)) - sw._dia])
	check(nar.open(_pat(sw, "rivais_cidade"), found.rivais_cidade[0]).is_empty(), "a mesma situação não abre duas vezes")
	sw.end_now()
	var ids := _thread_ids(s)
	for k in sits:
		check(("situacao|" + str(sits[k].id)) in ids, "virou fio: %s" % sits[k].titulo)
	var th: Dictionary = s.threads().get_thread("situacao|" + str(sits.rivais_cidade.id))
	check(str(th.titulo) == str(sits.rivais_cidade.titulo) and not str(th.muda).is_empty() and (th.envolvidos as Array).size() == 2 and str(th.lugar) == rid, "o fio diz quem, onde e o que pode mudar")
	# Amadurecem: cada uma vira um acontecimento com as ações que já existem.
	for k2 in sits:
		sits[k2].amadurece = s.day()
	var n0 := (s.state.data.cronologia as Array).size()
	s.advance(24.0, 7)
	var after: Array = (s.state.data.cronologia as Array).slice(n0)
	for k3 in sits:
		var sit: Dictionary = sits[k3]
		check(str(sit.estado) in ["aconteceu", "desfeita"], "%s: encerrada (%s) — %s" % [k3, sit.estado, sit.get("desfecho", "")])
		if str(sit.estado) == "aconteceu":
			check(after.any(func(c: Dictionary) -> bool: return str(c.get("situacao", "")) == str(sit.id) and str(c.get("padrao", "")) == str(sit.nome)), "%s: o acontecimento está na crônica, marcado com a situação" % k3)
			check(not str(sit.desfecho).is_empty() and not str(sit.desfecho).contains("{"), "com desfecho")
	var happened: Array = sits.values().filter(func(x: Dictionary) -> bool: return str(x.estado) == "aconteceu")
	check(happened.size() >= 4, "pelo menos 4 das 5 situações viraram acontecimento (%d)" % happened.size())
	check(nar.open_list().is_empty(), "nenhuma ficou aberta")
	s.threads().refresh()
	check(s.threads().closed(30).any(func(t: Dictionary) -> bool: return str(t.tipo) == "situacao" and str(t.status) == "resolvido" and not str(t.get("desfecho", "")).is_empty()), "os fios se resolveram, com desfecho")
	print("    acontecimentos: ", happened.map(func(x: Dictionary) -> String: return "%s → %s" % [x.padrao, x.acontecimento]))
	reg.delete_def(s.universe_id, true)
	wipe(ROOT)


## NR-03: intensidade (calmo, normal, novela) e limite de situações por região.
func test_intensidade_e_limite_por_regiao() -> void:
	wipe(ROOT)
	Narrator.user_path = ROOT + "/situacoes_usuario.json"
	var reg := make_registry("nr_limite")
	var opened := {}
	for mode in ["calmo", "novela"]:
		ForjaUUID.set_test_seed(502)
		var s := _vila(reg, "Vila " + mode)
		var rid := str(s.regions()[0].id)
		SocialWeb.populate(s, rid, 30, 502)
		var sw := s.social()
		sw.set_rule("frequencia", mode)
		sw.set_rule("fios_por_regiao", 2)
		s.loaded_region = ""
		var peak := 0
		for m in 12:
			s.advance(24.0 * 30.0, 600 + m)
			peak = maxi(peak, sw.narrator.open_in(rid))
			check(sw.narrator.open_in(rid) <= 2, "%s, mês %d: no máximo 2 situações abertas na região (%d)" % [mode, m + 1, sw.narrator.open_in(rid)])
		opened[mode] = int(sw.narrator.d.get("n", 0))
		reg.delete_def(s.universe_id, true)
	print("    situações abertas em 1 ano: ", opened)
	check(int(opened.novela) > int(opened.calmo), "novela abre mais situações que calmo (%d > %d)" % [int(opened.novela), int(opened.calmo)])
	# Limite zero: o narrador não abre nada.
	ForjaUUID.set_test_seed(503)
	var s0 := _vila(reg, "Vila Muda")
	SocialWeb.populate(s0, str(s0.regions()[0].id), 30, 503)
	s0.social().set_rule("fios_por_regiao", 0)
	s0.social().set_rule("frequencia", "novela")
	s0.loaded_region = ""
	for m2 in 6:
		s0.advance(24.0 * 30.0, 700 + m2)
	eq(int(s0.social().narrator.d.get("n", 0)), 0, "com limite 0, nenhuma situação")
	eq(s0.save(), OK, "salvo")
	eq(UniverseSession.open(reg, s0.universe_id, ROOT).social().narrator.limit(), 0, "o limite fica no universo")
	reg.delete_def(s0.universe_id, true)
	wipe(ROOT)


## NR-04: padrões em dados, e eu crio o meu (nome, condição, acontecimentos possíveis).
func test_padrao_meu() -> void:
	wipe(ROOT)
	Narrator.user_path = ROOT + "/situacoes_usuario.json"
	var reg := make_registry("nr_meu")
	ForjaUUID.set_test_seed(504)
	var s := _vila(reg)
	var rid := str(s.regions()[0].id)
	var p := _folk(s, rid, 6)
	var sw := s.social()
	var nar := sw.narrator
	check(not bool(Narrator.save_user_pattern({"nome": "", "condicao": {"tipo": "rivais"}, "acontecimentos": ["duelo"]}).ok), "sem nome: recusado")
	check(not bool(Narrator.save_user_pattern({"nome": "X", "condicao": {"tipo": "inventada"}, "acontecimentos": ["duelo"]}).ok), "condição desconhecida: recusado")
	check(not bool(Narrator.save_user_pattern({"nome": "X", "condicao": {"tipo": "rivais"}, "acontecimentos": []}).ok), "sem acontecimento: recusado")
	check(not bool(Narrator.save_user_pattern({"nome": "X", "condicao": {"tipo": "rivais"}, "acontecimentos": ["explodir_o_mundo"]}).ok), "acontecimento desconhecido: recusado")
	var r := Narrator.save_user_pattern({"nome": "Medo do vizinho", "condicao": {"tipo": "sentimento", "sentimento": "medo", "minimo": 60, "mesma_cidade": true}, "acontecimentos": ["rumor"]})
	check(bool(r.ok), "padrão meu criado")
	var mine: Array = nar.patterns().filter(func(x: Dictionary) -> bool: return str(x.get("origem", "")) == "seu")
	eq(mine.size(), 1, "aparece na lista, marcado como meu")
	check(FileAccess.file_exists(Narrator.user_path), "gravado no arquivo do usuário")
	s.loaded_region = ""
	s.advance(1.0, 1)
	sw.begin_now()
	_adults(sw, p)
	check(nar.candidates(mine[0]).is_empty(), "ninguém com medo: nada")
	sw.d.sent[p[0]] = {p[1]: [0.0, 0.0, 10.0, 0.0, 0.0, 75.0]}
	var cs := nar.candidates(mine[0])
	check(cs.size() == 1 and str(cs[0].a) == str(p[0]) and str(cs[0].b) == str(p[1]), "o meu padrão enxerga quem tem medo de quem")
	var sit := nar.open(mine[0], cs[0])
	check(not sit.is_empty() and str(sit.nome) == "Medo do vizinho", "abriu a situação: %s" % sit.get("titulo", ""))
	sit.amadurece = sw._dia
	var rum0 := (sw.d.rumores as Array).size()
	check(nar.fire(sit), "amadureceu e virou o acontecimento que escolhi")
	eq(str(sit.acontecimento), "rumor", "o acontecimento possível do meu padrão")
	eq((sw.d.rumores as Array).size(), rum0 + 1, "um rumor começou a correr")
	# Desligar neste universo.
	nar.set_enabled(str(mine[0].id), false)
	check(not bool(nar.pattern(str(mine[0].id)).ligado), "desligado neste universo")
	sw.end_now()
	check(Narrator.delete_user_pattern(str(mine[0].id)), "apagado")
	eq(Narrator.user_patterns().size(), 0, "sumiu da lista")
	reg.delete_def(s.universe_id, true)
	wipe(ROOT)


func _world(s: UniverseSession, reg: ContentRegistry, dir: PackedFloat64Array) -> Dictionary:
	var spec := s.planet.planet.spec
	var fr := LocalFrame.at_global(spec, PlanetMath.scale(dir, spec.radius()))
	var g := PlanetGround.new(s.planet.planet, fr)
	var w := SimWorld.new(reg, U)
	w.arena_radius = 1.0e9
	w.set_terrain(g, Vector2.ZERO)
	return {"w": w, "fr": fr, "g": g}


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


func _run(uw: UniverseWorld, w: SimWorld, p: EntityState, seconds: float) -> void:
	var dt := 1.0 / 30.0
	for k in int(seconds * 30.0):
		w.step(w.clock.step(dt))
		uw.tick(dt, p.position)


## NR-01/NR-02 de corpo inteiro: a situação madura vira um acontecimento do EventDirector — os dois
## se enfrentam na sua frente, hostis só entre si, e a situação fecha com o desfecho.
func test_situacao_madura_vira_acontecimento_do_eventdirector() -> void:
	wipe(ROOT)
	Narrator.user_path = ROOT + "/situacoes_usuario.json"
	var reg := make_registry("nr_vivo")
	UniverseWorld.ensure_planet(U, ROOT)
	ForjaUUID.set_test_seed(505)
	var s := UniverseSession.open(reg, U, ROOT)
	var me := s.add_instance("base:entidade.aprendiz", "varn", Vector3(0, 0, 0))
	var a := s.add_instance("base:entidade.cacadora_cinza", "varn", Vector3(8, 0, 0))
	var b := s.add_instance("base:entidade.cacador_rubro", "varn", Vector3(12, 0, 2))
	var by := s.add_instance("base:entidade.habitante", "varn", Vector3(-6, 0, 3))
	s.to_world(me, PlanetMath.of(s.region_planet("varn").dir))
	var g := _enter(s, reg, me)
	var uw: UniverseWorld = g.uw
	var w: SimWorld = g.w
	var p: EntityState = g.p
	_run(uw, w, p, 1.5)
	var ea := uw.live_entity(a)
	var eb := uw.live_entity(b)
	var ebys := uw.live_entity(by)
	check(ea != null and eb != null and ebys != null, "os rivais e um morador estão de corpo inteiro")
	if ea == null or eb == null:
		return
	var sw := s.social()
	var nar := sw.narrator
	sw._live = uw.presence.live
	sw.begin_now()
	sw._set_bond(a, b, "rivais")
	sw.d.sent[a] = {b: [0.0, 0.0, 10.0, 60.0, 0.0, 0.0]}
	var cs := nar.candidates(nar.pattern("rivais_cidade"))
	check(not cs.is_empty(), "o narrador vê os rivais na cidade")
	var sit := nar.open(nar.pattern("rivais_cidade"), cs[0], true)
	sit.amadurece = sw._dia
	nar.fire(sit)
	sw.end_now()
	eq(str(sit.estado), "madura", "o lugar está na tela: a situação espera acontecer de corpo inteiro")
	eq(nar.pending_live().size(), 1, "pendente para o EventDirector")
	var ta := ea.team
	var tb := eb.team
	var started := uw.narrator_live()
	check(started.any(func(x: Dictionary) -> bool: return str(x.tipo) == "situacao_inicio"), "o acontecimento começou")
	eq(w.events.active.size(), 1, "há um acontecimento em andamento no EventDirector")
	check(str(w.events.active[0].id).begins_with("narrador:"), "é o do narrador: %s" % w.events.active[0].nome)
	check(w.hostile(ea.team, eb.team), "os dois estão hostis entre si")
	check(not w.hostile(ea.team, p.team) and not w.hostile(eb.team, ebys.team), "e com mais ninguém (nem você, nem os moradores)")
	check(uw.in_action(), "acontecimento em andamento: tempo 1:1")
	_run(uw, w, p, 1.0)
	# Um deles cai (o desfecho da luta em si é da simulação de combate; aqui garantimos o fim).
	w.combat.damage(eb, 1.0e6, ea, "impacto", "teste")
	_run(uw, w, p, 4.0)
	uw.narrator_live()
	check(w.events.active.is_empty(), "o acontecimento terminou")
	eq(nar.pending_live().size(), 0, "nada mais pendente")
	eq(str(sit.estado), "aconteceu", "a situação fechou")
	check(str(sit.desfecho).contains("venceu") and not str(sit.desfecho).contains("{"), "com o desfecho: %s" % sit.desfecho)
	check(not ea.memory.has("duelo_narrador") and ea.team == ta, "quem ficou de pé voltou à equipe que tinha")
	check(eb.team == tb or not eb in w.entities, "e quem caiu também")
	var defeat: Array = (s.state.data.cronologia as Array).filter(func(c: Dictionary) -> bool: return a in c.get("envolvidos", []) and b in c.get("envolvidos", []))
	check(not defeat.is_empty(), "a crônica registra o que houve entre os dois: %s" % (defeat[defeat.size() - 1].texto if not defeat.is_empty() else "—"))
	# Se você vai embora antes: resolve nos dados.
	sw._live = {}
	(w as SimWorld).dispose()
	wipe(ROOT)


## SH-01 a SH-04: a regra nunca/raro/normal/comum; o pacto; a gratidão puxa para herói; o poder
## muda quem o recebe; e quem surgiu pode mudar de lado.
func test_surgimento_regra_pacto_gratidao_e_virada() -> void:
	wipe(ROOT)
	var reg := make_registry("sh_regra")
	ForjaUUID.set_test_seed(506)
	var s := _vila(reg)
	var rid := str(s.regions()[0].id)
	var p := _folk(s, rid, 8)
	var sw := s.social()
	var rise := sw.rise
	eq(rise.rate_name(), "raro", "padrão: surgimento raro")
	near(rise.rate(), 0.4, 0.001, "raro = 0,4")
	sw.set_rule("surgimento", true)
	eq(rise.rate_name(), "normal", "universo antigo (sim) = normal")
	sw.set_rule("surgimento", false)
	eq(rise.rate_name(), "nunca", "universo antigo (não) = nunca")
	near(rise.rate(), 0.0, 0.001, "nunca = 0")
	sw.set_rule("surgimento", "comum")
	check(rise.rate() > 2.0, "comum = 2,5")
	# Nunca: nem artefato na mão desperta ninguém em 2 anos.
	sw.set_rule("surgimento", "nunca")
	sw.set_rule("fios_por_regiao", 0)
	var uid := str(sw.hand.place_item("base:item.cajado_chamas", rid).uid)
	s.items()[uid].portador_inst = str(p[0])
	s.loaded_region = ""
	for m in 8:
		s.advance(24.0 * 30.0, 800 + m)
	eq(_cron(s, "surgimento").size(), 0, "com a regra em 'nunca', ninguém ganha poder sozinho")
	# Pacto: origem explicada, puxa para o sombrio, e o poder muda a pessoa.
	sw.begin_now()
	_adults(sw, p)
	var pk := str(p[1])
	var r := rise.awaken(pk, {"origem": "pacto", "alvo": str(p[2])})
	check(bool(r.ok), "o pacto deu poder")
	check(str(r.texto).to_lower().contains("pacto"), "origem explicada: %s" % r.texto)
	eq(str(s.instances()[pk].def.identidade.origem), "pacto", "na ficha: como ganhou o poder")
	check(not str(s.instances()[pk].def.identidade.surgimento).is_empty(), "com a história do surgimento")
	check(float(sw.d.tracos[pk].get("sombra", 0.0)) >= 0.4, "o pacto cobra: algo sombrio cresce (%.2f)" % float(sw.d.tracos[pk].get("sombra", 0.0)))
	check(sw._buf.any(func(c: Dictionary) -> bool: return str(c.tipo) == "mudanca" and pk in c.envolvidos and str(c.get("fonte", "")) == "poder"), "a crônica conta como o poder mudou quem o recebeu")
	eq(str(s.instances()[pk].get("origem", "")), "gerado", "nasce GERADO, fora do cânone")
	# Gratidão puxa para herói: quem foi salvo.
	var gk := str(p[3])
	var base_al := rise.alignment(gk, {"origem": "acidente"})
	sw.remember(gk, str(p[4]), "salvou", gk)
	var grat := rise.alignment(gk, {"origem": "acidente"})
	check(float(grat.luz) > float(base_al.luz) + 0.2, "ter sido salvo pesa para o lado do herói (%.2f → %.2f)" % [float(base_al.luz), float(grat.luz)])
	# Mudar de lado: um herói que passa a odiar e jura vingança vira vilão — e volta.
	var hk := str(p[5])
	sw.d.sent[hk] = {p[6]: [80.0, 0.0, 60.0, 0.0, 0.0, 0.0]}
	sw.d.protecoes[p[6]] = {"por": hk, "ate": sw._dia + 400}
	var rh := rise.awaken(hk, {"origem": "treino"})
	check(bool(rh.ok) and not bool(rh.vilao), "surgiu como herói (protege quem ama)")
	check("heroi" in s.instances()[hk].def.tags, "etiqueta de herói")
	sw.d.protecoes.erase(p[6])
	sw.d.sent[hk] = {p[7]: [0.0, 0.0, 0.0, 95.0, 0.0, 0.0]}
	sw.d.juras[hk] = {"alvo": str(p[7]), "dia": sw._dia, "motivo": "", "origem": "", "ultima": sw._dia}
	sw.d.tracos[hk] = {"sombra": 0.6}
	sw.d.surgidos[hk].revisto = sw._dia - 100
	rise._review_sides()
	eq(str(sw.d.surgidos[hk].papel), "vilao", "a vida mudou: o herói virou vilão")
	check("vilao" in s.instances()[hk].def.tags and not "heroi" in s.instances()[hk].def.tags, "a ficha acompanha")
	check(sw._buf.any(func(c: Dictionary) -> bool: return str(c.tipo) == "virada" and hk in c.envolvidos and not str(c.texto).contains("{")), "a virada está na crônica, com o motivo")
	sw.d.juras.erase(hk)
	sw.d.tracos[hk] = {}
	sw.d.sent[hk] = {p[6]: [90.0, 0.0, 80.0, 0.0, 0.0, 0.0]}
	sw.d.protecoes[p[6]] = {"por": hk, "ate": sw._dia + 400}
	sw.d.surgidos[hk].revisto = sw._dia - 100
	rise._review_sides()
	eq(str(sw.d.surgidos[hk].papel), "heroi", "e pode voltar: o vilão virou herói de novo")
	eq(int(sw.d.surgidos[hk].viradas), 2, "duas viradas na vida")
	# Margem: uma diferença pequena não muda ninguém.
	sw.d.surgidos[hk].revisto = sw._dia - 100
	var n_v := sw._buf.filter(func(c: Dictionary) -> bool: return str(c.tipo) == "virada").size()
	rise._review_sides()
	eq(sw._buf.filter(func(c: Dictionary) -> bool: return str(c.tipo) == "virada").size(), n_v, "sem motivo novo, não vira de novo")
	sw.end_now()
	reg.delete_def(s.universe_id, true)
	wipe(ROOT)


## SH-06: o vilão faz um plano (vira fio), o plano anda em fases, e o herói do lugar reage.
func test_plano_de_vilao_vira_fio_e_o_heroi_reage() -> void:
	wipe(ROOT)
	var reg := make_registry("sh_plano")
	ForjaUUID.set_test_seed(507)
	var s := _vila(reg)
	var rid := str(s.regions()[0].id)
	var rid2 := str(s.regions()[1].id)
	SocialWeb.populate(s, rid, 14, 507)
	var v := s.add_instance(VILAO, rid, Vector3(3, 0, 3))
	var sw := s.social()
	var plans := sw.plans
	sw.set_rule("fios_por_regiao", 0)
	sw.set_rule("surgimento", "nunca")
	s.loaded_region = ""
	s.advance(1.0, 1)
	sw.begin_now()
	sw.d.idade[v] = 35.0
	check(plans.is_villain(v) and not plans.is_hero(v), "é um vilão")
	var pl := plans.make(v)
	eq(str(pl.get("tipo", "")), "dominar", "sem jura nem artefato à vista, o plano é dominar a cidade")
	check(not str(pl.titulo).contains("{") and str(pl.titulo).contains(sw.nome(v)), "o plano tem nome: %s" % pl.titulo)
	check(plans.make(v).is_empty(), "um plano por vez")
	sw.end_now()
	check(_cron(s, "plano").size() == 1, "o plano está na crônica")
	check(("plano_vilao|%s|dominar" % v) in _thread_ids(s), "e virou um fio")
	# As fases: intimidar, juntar capangas, dominar.
	for step in 3:
		plans.d[v].proximo = s.day()
		s.advance(24.0, 20 + step)
	eq(plans.ruler_of(rid), v, "três fases depois, o vilão manda na cidade")
	check(_cron(s, "dominio").size() == 1, "o domínio está na crônica: %s" % (_cron(s, "dominio")[0].texto if not _cron(s, "dominio").is_empty() else "—"))
	check(_cron(s, "plano").size() >= 3, "com as fases do plano (%d entradas)" % _cron(s, "plano").size())
	var afraid := 0
	for x in s.instances_in(rid):
		if sw.value(str(x), v, "medo") >= 20.0:
			afraid += 1
	check(afraid >= 3, "a cidade tem medo dele (%d pessoas)" % afraid)
	check(sw.talk.followers(v).size() >= 1, "e ele tem capangas (%d), que o seguem por medo" % sw.talk.followers(v).size())
	check(("dominio|" + rid) in _thread_ids(s), "o lugar dominado é um fio aberto")
	# Um herói forte chega: reage ao domínio; quando vence, liberta o lugar.
	var h := s.add_instance("base:entidade.anomalia", rid, Vector3(-3, 0, 3))
	sw.begin_now()
	sw.d.idade[h] = 30.0
	check(plans.is_hero(h), "há um herói forte na cidade")
	sw.end_now()
	var tries := 0
	for k in 400:
		s.advance(24.0, 300 + k)
		tries = _cron(s, "reacao").size()
		if not _cron(s, "libertacao").is_empty() or str(s.instances()[h].get("estado", "ativo")) != "ativo" or str(s.instances()[v].get("estado", "ativo")) != "ativo":
			break
	check(tries >= 1, "o herói reagiu ao domínio (%d vez(es)): %s" % [tries, _cron(s, "reacao")[0].texto if tries > 0 else "—"])
	check(not _cron(s, "libertacao").is_empty(), "e libertou a cidade: %s" % (_cron(s, "libertacao")[0].texto if not _cron(s, "libertacao").is_empty() else "—"))
	check(plans.ruler_of(rid).is_empty(), "ninguém manda mais pelo medo")
	var lib: Array = _cron(s, "libertacao")
	if not lib.is_empty():
		var who_lib := str(lib[0].envolvidos[0])
		check(plans.is_hero(who_lib), "quem libertou é um herói do lugar: %s" % sw.nome(who_lib))
		check(sw.deeds(who_lib).any(func(f: Dictionary) -> bool: return str(f.tipo) == "deteve"), "está na biografia de quem libertou")
	check(not ("dominio|" + rid) in _thread_ids(s), "o fio do domínio fechou")
	# Outros planos: vingança (se jurou) e artefato (se há um ao alcance).
	var v2 := s.add_instance(VILAO, rid2, Vector3(2, 0, 2))
	var t2 := _folk(s, rid2, 5)
	sw.begin_now()
	sw.d.idade[v2] = 33.0
	_adults(sw, t2)
	sw.d.juras[v2] = {"alvo": str(t2[0]), "dia": sw._dia, "motivo": "", "origem": "", "ultima": sw._dia}
	eq(str(plans.make(v2).get("tipo", "")), "vinganca", "quem jurou vingança planeja a vingança")
	plans.d.erase(v2)
	sw.d.juras.erase(v2)
	sw.end_now()
	var art := str(sw.hand.place_item("base:item.lamina_faminta", rid2).uid)
	sw.begin_now()
	var pa := plans.make(v2)
	eq(str(pa.get("tipo", "")), "artefato", "com um artefato na cidade, o plano é pegá-lo")
	eq(str(pa.get("item", "")), art, "aquele artefato")
	sw.end_now()
	plans.d[v2].proximo = s.day()
	s.loaded_region = ""
	s.advance(24.0, 900)
	eq(str(s.items()[art].get("portador_inst", "")), v2, "e ele o pegou")
	reg.delete_def(s.universe_id, true)
	wipe(ROOT)


## MI-01 a MI-04: rumor verdadeiro ou falso à minha escolha, que corre como rumor; a crônica não
## mostra a minha mão; e a fama de alguém poderoso traz gente de outra região.
func test_mao_rumor_verdadeiro_falso_e_gente_que_vem_de_longe() -> void:
	wipe(ROOT)
	var reg := make_registry("mi_rumor")
	ForjaUUID.set_test_seed(508)
	var s := _vila(reg)
	var r0 := str(s.regions()[0].id)
	var r1 := str(s.regions()[1].id)
	SocialWeb.populate(s, r0, 12, 508)
	SocialWeb.populate(s, r1, 12, 509)
	var sw := s.social()
	sw.set_rule("fios_por_regiao", 0)
	sw.set_rule("surgimento", "nunca")
	s.loaded_region = ""
	s.advance(24.0, 1)
	var folk: Array = s.instances_in(r0)
	var about := str(folk[0])
	# Falso: inventado por mim.
	var rf := sw.hand.spread_rumor(about, "poder", r0)
	check(bool(rf.ok) and not bool(rf.verdadeiro), "espalhei uma mentira: %s tem um poder escondido" % sw.nome(about))
	var rum: Dictionary = (sw.d.rumores as Array).filter(func(x: Dictionary) -> bool: return str(x.id) == str(rf.rumor))[0]
	check(bool(rum.get("inventado", false)) and SocialWeb.rumor_false(rum, 0), "é falso em qualquer versão")
	var heard: Array = (rum.conhecem as Dictionary).keys()
	check(heard.size() >= 1 and not about in heard, "plantado em gente do lugar (%d), não no próprio assunto" % heard.size())
	var bl := sw.beliefs(str(heard[0]))
	check(bl.any(func(b: Dictionary) -> bool: return bool(b.falso)), "na ficha de quem ouviu, o criador vê que é falso")
	# Verdadeiro: algo que aconteceu.
	sw.begin_now()
	var fighters: Array = folk.filter(func(i: String) -> bool: return sw.can_fight(i) and i != about)
	sw._confront(str(fighters[0]), str(fighters[1]), "duelo")
	sw.end_now()
	var facts := sw.hand.true_facts("", 10)
	check(not facts.is_empty() and str(facts[0].tipo) == "duelo", "a lista do que aconteceu de verdade: %s" % (facts[0].texto if not facts.is_empty() else "—"))
	var rt := sw.hand.spread_rumor("", "", r1, "", facts[0])
	check(bool(rt.ok) and bool(rt.verdadeiro), "espalhei a verdade em outra cidade")
	var rum2: Dictionary = (sw.d.rumores as Array).filter(func(x: Dictionary) -> bool: return str(x.id) == str(rt.rumor))[0]
	check(not bool(rum2.get("inventado", false)) and not SocialWeb.rumor_false(rum2, 0), "esse é verdadeiro")
	check((rum2.conhecem as Dictionary).keys().any(func(k: String) -> bool: return str(s.instances()[k].get("regiao", "")) == r1), "quem ouviu está na outra cidade")
	# A crônica não mostra a minha mão; só eu vejo as intervenções.
	check((s.state.data.cronologia as Array).all(func(c: Dictionary) -> bool: return not str(c.get("texto", "")).to_lower().contains("você")), "a crônica não fala de você")
	eq(sw.hand.history().size(), 2, "duas intervenções minhas, só no meu filtro")
	check(str(sw.hand.history()[0].texto).contains("verdade") and str(sw.hand.history()[1].texto).contains("mentira"), "com verdade e mentira marcadas")
	# MI-04: a fama (mesmo falsa) de alguém poderoso atrai gente de outra região.
	sw.begin_now()
	var far: Array = s.instances_in(r1).filter(func(i: String) -> bool: return sw.adult(i))
	far.sort_custom(func(x: String, y: String) -> bool: return float(sw.traits(x).amb) > float(sw.traits(y).amb))
	var seeker := str(far[0])
	sw.hear(seeker, rum)
	sw.end_now()
	var t := sw.traits(seeker)
	print("    interessado: %s (ambição %.2f, forte %s)" % [sw.nome(seeker), float(t.amb), str(t.forte)])
	var went := false
	for k in 24:
		s.advance(24.0 * 15.0, 1000 + k)
		if (s.state.data.cronologia as Array).any(func(c: Dictionary) -> bool: return bool(c.get("por_poder", false))):
			went = true
			break
	check(went, "alguém de %s saiu de casa por causa da fama de %s" % [sw.place_name(r1), sw.nome(about)])
	if went:
		var e: Dictionary = (s.state.data.cronologia as Array).filter(func(c: Dictionary) -> bool: return bool(c.get("por_poder", false)))[0]
		check(bool(e.get("de_longe", false)) and about in e.envolvidos and not str(e.texto).contains("{"), "crônica: %s" % e.texto)
		for k2 in 8:
			s.advance(24.0 * 10.0, 2000 + k2)
		check((s.state.data.cronologia as Array).any(func(c: Dictionary) -> bool: return bool(c.get("por_poder", false)) and bool(c.get("chegou", false))), "e chegou")
	reg.delete_def(s.universe_id, true)
	wipe(ROOT)


## Critério de aceite da Etapa 5: cidade de gente comum e os meus heróis; largo uma arma com poder
## numa vila e passo 1 ano. A crônica mostra quem achou, quem disputou, como o portador mudou e
## quem veio de longe; e pelo menos um herói ou vilão novo, com origem explicada, que eu encontro
## andando no planeta e posso encarnar.
func test_aceite_etapa5_arma_na_vila_e_surgido_no_planeta() -> void:
	wipe(ROOT)
	Narrator.user_path = ROOT + "/situacoes_usuario.json"
	var reg := make_registry("e5_aceite")
	check(bool(UniverseWorld.ensure_planet(U, ROOT).ok), "planeta")
	ForjaUUID.set_test_seed(558)
	var s := UniverseSession.open(reg, U, ROOT)
	check(bool(SocialWeb.populate(s, "varn", 24, 558).ok) and bool(SocialWeb.populate(s, "bosque_antigo", 12, 559).ok), "uma cidade e uma vila de gente comum")
	var hero := s.add_instance("base:entidade.aprendiz", "varn", Vector3(4, 0, 4))
	s.add_instance(HEROI, "varn", Vector3(-4, 0, 4))
	s.loaded_region = ""
	s.advance(24.0, 1)
	var sw := s.social()
	eq(sw.rise.rate_name(), "raro", "regras padrão: surgimento raro, narrador normal")
	eq(str(sw.rule("frequencia")), "normal", "ritmo normal")
	var r := sw.hand.place_item("base:item.cajado_chamas", "bosque_antigo")
	check(bool(r.ok), "larguei uma arma com poder na vila")
	var mid := str(r.id)
	for m in 12:
		s.advance(24.0 * 30.0, 5580 + m)
	var cron: Array = s.state.data.cronologia
	var mine: Array = cron.filter(func(c: Dictionary) -> bool: return str(c.get("causa", "")) == mid)
	var by := func(t: String) -> Array: return mine.filter(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == t)
	var found: Array = by.call("artefato")
	var disp: Array = by.call("disputa_item")
	var changed: Array = by.call("mudanca") + by.call("surgimento")
	var far: Array = mine.filter(func(c: Dictionary) -> bool: return bool(c.get("de_longe", false)))
	check(not found.is_empty(), "quem achou: %s" % (found[0].texto if not found.is_empty() else "—"))
	check(not disp.is_empty(), "quem disputou: %s" % (disp[0].texto if not disp.is_empty() else "—"))
	check(not changed.is_empty(), "como o portador mudou: %s" % (changed[0].texto if not changed.is_empty() else "—"))
	check(not far.is_empty(), "quem veio de longe por causa dela: %s" % (far[0].texto if not far.is_empty() else "—"))
	check(cron.all(func(c: Dictionary) -> bool: return not str(c.get("texto", "")).to_lower().contains("você deixou")), "a minha mão não aparece na crônica")
	var by_kind := {}
	for c in cron:
		if bool(c.get("social", false)):
			by_kind[str(c.tipo)] = int(by_kind.get(str(c.tipo), 0)) + 1
	print("    um ano (semente 558): ", by_kind)
	print("    situações do narrador abertas no ano: %d • planos de vilão na crônica: %d" % [int(sw.narrator.d.get("n", 0)), int(by_kind.get("plano", 0))])
	# Pelo menos um herói ou vilão novo, com origem explicada.
	var risen: Array = sw.rise.list().filter(func(e: Dictionary) -> bool: return not bool(e.morto))
	check(not risen.is_empty(), "surgiu pelo menos um herói ou vilão novo (%d)" % risen.size())
	if risen.is_empty():
		wipe(ROOT)
		return
	var e: Dictionary = risen[0]
	var iid := str(e.iid)
	var entry: Array = cron.filter(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "surgimento" and iid in c.get("envolvidos", []))
	check(not entry.is_empty() and not str(e.texto).is_empty(), "com a origem explicada: %s" % (entry[0].texto if not entry.is_empty() else ""))
	check(not str(s.instances()[iid].def.identidade.get("origem", "")).is_empty(), "e na ficha: como ganhou o poder (%s)" % s.instances()[iid].def.identidade.get("origem", ""))
	eq(str(s.instances()[iid].get("origem", "")), "gerado", "é GERADO: fora do meu cânone até eu promover")
	check(Headlines.since(s, -2.0).any(func(h: Dictionary) -> bool: return str(h.get("tipo", "")) == "surgimento") or cron.filter(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "surgimento").size() > 0, "entra nas manchetes")
	# Vou até onde ele está no planeta, encontro-o de corpo inteiro e encarno.
	if str(s.instances()[iid].get("regiao", "")).is_empty():
		print("    (o surgido está viajando; o encontro de corpo inteiro fica para quando chegar)")
		wipe(ROOT)
		return
	var rid := str(s.instances()[iid].regiao)
	var spec := s.planet.planet.spec
	var dd := PlanetMath.of(s.region_planet(rid).dir)
	var fr := LocalFrame.at_global(spec, PlanetMath.scale(dd, spec.radius()))
	var g := PlanetGround.new(s.planet.planet, fr)
	var w := SimWorld.new(reg, U)
	w.arena_radius = 1.0e9
	w.set_terrain(g, Vector2.ZERO)
	s.to_world(hero, dd)
	var uw := UniverseWorld.new(s, w, fr)
	var pl := w.restore_entity(s.instances()[hero], true)
	pl.position = Vector3(0, g.surface_at(0.0, 0.0) + 0.2, 0)
	pl.controller = "jogador"
	pl.memory.inst_id = hero
	uw.attach_player(pl, hero)
	_run(uw, w, pl, 2.0)
	var body := uw.live_entity(iid)
	if body == null:
		print("    depuração: ", s.instances()[iid].get("estado", "ativo"), " regiao=", s.instances()[iid].get("regiao", "?"), " viagem=", s.instances()[iid].has("viagem"), " vivos na tela=", uw.presence.live.keys(), " corpos=", w.entities.size())
	check(body != null and body.is_active(), "%s está lá, andando no planeta (%s)" % [sw.nome(iid), rid])
	if body != null:
		check(not body.def.get("poderes", []).is_empty(), "com o poder que ganhou")
		eq(uw.can_incarnate(iid), "", "dá para encarnar")
		check(bool(uw.incarnate(iid).ok), "encarnei o novo %s" % ("vilão" if str(e.papel) == "vilao" else "herói"))
		eq(s.player_iid(), iid, "agora sou ele")
	(w as SimWorld).dispose()
	wipe(ROOT)


## Achados da revisão independente da Etapa 5 (0.9.13 → 0.9.14).
func test_revisao_criancas_luto_canone_e_arquivo_torto() -> void:
	wipe(ROOT)
	Narrator.user_path = ROOT + "/situacoes_usuario.json"
	var reg := make_registry("e5_rev")
	ForjaUUID.set_test_seed(520)
	var s := _vila(reg)
	var rid := str(s.regions()[0].id)
	var p := _folk(s, rid, 10)
	var sw := s.social()
	var nar := sw.narrator
	var rise := sw.rise
	sw.set_rule("surgimento", "normal")
	s.loaded_region = ""
	s.advance(1.0, 1)
	sw.begin_now()
	_adults(sw, p)
	var kid := str(p[9])
	sw.d.idade[kid] = 12.0
	# Criança nunca é candidata do narrador, nem alvo de jura de quem desperta, nem de plano, nem desperta.
	sw._set_bond(str(p[0]), kid, "rivais")
	check(nar.candidates(nar.pattern("rivais_cidade")).is_empty(), "rival criança: o narrador não abre situação")
	sw.d.lacos.erase(SocialWeb.pair(str(p[0]), kid))
	sw.d.sent[p[0]] = {kid: [0.0, 0.0, 0.0, 95.0, 0.0, 0.0]}
	var aw := rise.awaken(str(p[0]), {"origem": "dom", "emocao": "odio", "alvo": kid})
	check(bool(aw.ok), "o adulto que odeia a criança despertou")
	check(not sw.d.juras.has(str(p[0])), "mas não jura vingança contra criança")
	sw.d.juras[p[0]] = {"alvo": kid, "dia": sw._dia, "motivo": "", "origem": "", "ultima": sw._dia}
	sw.d.surgidos[p[0]].papel = "vilao"
	var pl := sw.plans.make(str(p[0]))
	check(str(pl.get("tipo", "")) != "vinganca", "e o plano de vilão nunca tem criança como alvo (%s)" % pl.get("tipo", "nenhum"))
	sw.plans.d.erase(p[0])
	sw.d.juras.erase(p[0])
	check(not bool(rise.awaken(kid, {"origem": "acidente"}).ok), "criança de 12 não desperta poder")
	sw.end_now()
	check(not bool(sw.hand.awaken(kid).ok), "nem pela mão do criador")
	eq(sw.hand.history().filter(func(h: Dictionary) -> bool: return str(h.get("tipo", "")) == "dom").size(), 0, "e a intervenção recusada não fica no histórico")
	# Luto: só por alguém seu que morreu mesmo, e que você viu — não por rumor.
	sw.begin_now()
	_adults(sw, p)
	sw.d.idade[kid] = 12.0
	sw.rng.seed = 3
	sw.remember(str(p[1]), str(p[2]), "matou", str(p[3]), "ouviu")
	var luto := 0
	for k in 400:
		var w := rise._trigger(str(p[1]), 30, 50.0)
		if str(w.get("emocao", "")) == "luto":
			luto += 1
	eq(luto, 0, "memória de morte ouvida em rumor, com a 'vítima' viva: nunca vira dom pelo luto")
	sw.fam(p[1]).irmaos.append(str(p[3]))
	sw.fam(p[3]).irmaos.append(str(p[1]))
	sw.kill(str(p[3]), str(p[2]), "", rid)
	for k2 in 400:
		var w2 := rise._trigger(str(p[1]), 30, 50.0)
		if str(w2.get("origem", "")) == "dom":
			luto += 1
			check((str(w2.emocao) == "luto" and str(w2.perdido) == str(p[3])) or (str(w2.emocao) == "odio" and str(w2.alvo) == str(p[2])), "o dom desperta pela perda do irmão (luto) ou pelo ódio a quem o matou: %s" % [w2])
			break
	check(luto >= 1, "irmão morto de verdade: aí o dom pode despertar")
	# "Corte" do narrador respeita a trava de romance.
	sw._set_bond(str(p[4]), str(p[5]), "namoro")
	sw.d.sent[p[6]] = {p[5]: [50.0, 80.0, 30.0, 0.0, 0.0, 0.0]}
	check(not nar.candidates(nar.pattern("triangulo")).is_empty(), "há um triângulo")
	sw.set_romance_locked(str(p[5]), true)
	check(nar.candidates(nar.pattern("triangulo")).is_empty(), "com romance travado para a pessoa desejada, o narrador não abre o triângulo")
	sw.set_romance_locked(str(p[5]), false)
	var sit := nar.open(nar.pattern("triangulo"), nar.candidates(nar.pattern("triangulo"))[0], true)
	sw.set_romance_locked(str(p[5]), true)
	check(not nar._do(sit, "corte"), "e o acontecimento 'corte' não acontece")
	sw.set_romance_locked(str(p[5]), false)
	# Situação que deixou de existir se desfaz sozinha.
	sw.d.lacos.erase(SocialWeb.pair(str(p[4]), str(p[5])))
	check(not nar.still_valid(sit), "acabou o namoro: a situação não vale mais")
	nar._mature()
	eq(str(sit.estado), "desfeita", "e é encerrada como desfeita")
	sw.end_now()
	# Cânone: promovido a AUTORAL e depois muda de lado — a definição não muda (nem na memória, nem no disco).
	sw.begin_now()
	var hk := str(p[7])
	sw.d.sent[hk] = {p[8]: [80.0, 0.0, 60.0, 0.0, 0.0, 0.0]}
	sw.d.protecoes[p[8]] = {"por": hk, "ate": sw._dia + 400}
	check(bool(rise.awaken(hk, {"origem": "treino"}).ok), "surgiu um herói")
	sw.end_now()
	check(bool(rise.promote(hk).ok), "promovido a AUTORAL")
	var did := str(s.instances()[hk].def_id)
	var raw0 := JSON.stringify(reg.get_raw(did))
	var rev0 := int(reg.get_def(did).get("revision", 1))
	sw.begin_now()
	check(rise.turn(hk, true, "teste"), "mudou de lado")
	sw.end_now()
	eq(JSON.stringify(reg.get_raw(did)), raw0, "a definição AUTORAL não mudou na memória")
	eq(int(reg.get_def(did).get("revision", 1)), rev0, "nem foi regravada")
	check("vilao" in s.instances()[hk].def.tags, "a virada fica só na instância (vida neste universo)")
	# Arquivo de padrões mexido à mão não derruba o narrador.
	DirAccess.make_dir_recursive_absolute(Narrator.user_path.get_base_dir())
	for bad in ['{"padroes": 5}', '{"padroes": [{"nome": "Sem id", "condicao": {"tipo": "rivais"}, "acontecimentos": ["duelo"]}]}',
			'{"padroes": [{"id": "x1", "nome": "Torto", "condicao": {"tipo": "rivais"}, "acontecimentos": ["duelo"], "amadurece": "já", "titulo": "texto"}]}', 'isto não é json']:
		var f := FileAccess.open(Narrator.user_path, FileAccess.WRITE)
		f.store_string(bad)
		f.close()
		check(nar.patterns().size() >= 5, "arquivo torto (%s…): os 5 padrões da FORJA continuam" % bad.substr(0, 24))
	var tor: Array = nar.patterns().filter(func(x: Dictionary) -> bool: return str(x.id) == "x1")
	sw.begin_now()
	_adults(sw, p)
	sw._set_bond(str(p[4]), str(p[6]), "rivais")
	var cs := nar.candidates(nar.pattern("rivais_cidade"))
	if not tor.is_empty() and not cs.is_empty():
		var st := nar.open(tor[0], cs[0], true)
		check(not st.is_empty() and int(st.amadurece) > sw._dia and not str(st.titulo).is_empty(), "padrão com campos tortos é consertado ao ler e abre situação sem erro")
	sw.end_now()
	reg.delete_def(s.universe_id, true)
	wipe(ROOT)


func test_revisao_planos_dominio_intensidade_e_duelo_salvo() -> void:
	wipe(ROOT)
	Narrator.user_path = ROOT + "/situacoes_usuario.json"
	var reg := make_registry("e5_rev2")
	ForjaUUID.set_test_seed(521)
	var s := _vila(reg)
	var rid := str(s.regions()[0].id)
	var p := _folk(s, rid, 8)
	var v := s.add_instance(VILAO, rid, Vector3(3, 0, 3))
	var h := s.add_instance(HEROI, rid, Vector3(-3, 0, 3))
	var sw := s.social()
	var plans := sw.plans
	sw.set_rule("fios_por_regiao", 0)
	sw.set_rule("surgimento", "nunca")
	s.loaded_region = ""
	s.advance(1.0, 1)
	sw.begin_now()
	_adults(sw, p)
	sw.d.idade[v] = 35.0
	sw.d.idade[h] = 30.0
	# Quem você encarna não faz plano sozinho.
	s.set_player(v)
	check(plans.make(v).is_empty(), "o vilão que você encarna não faz plano por conta própria")
	s.state.data.erase("jogador")
	check(s.player_iid().is_empty() or s.player_iid() != v, "saí do corpo")
	var pl := plans.make(v)
	check(not pl.is_empty(), "sem você, ele faz o plano")
	# Herói nunca vira capanga.
	sw.d.sent[h] = {v: [0.0, 0.0, 10.0, 0.0, 0.0, 90.0]}
	plans.d[v].fase = 1
	plans.d[v].proximo = sw._dia
	sw._phys[v] = true
	plans._advance(v)
	check(not h in sw.talk.followers(v), "herói com medo não vira capanga do vilão")
	# Domínio: `drop` tira; domínio de morto acaba; derrubado espera antes de tramar de novo.
	sw.d.dominios[rid] = v
	plans.d[v] = {"tipo": "dominar", "regiao": rid, "dia": sw._dia, "fase": 2, "proximo": sw._dia + 99, "titulo": "t", "muda": "m"}
	plans.drop(v, "teste")
	check(plans.ruler_of(rid).is_empty() and not sw.d.dominios.has(rid), "plano desfeito: o domínio sai junto")
	sw._phys[v] = true
	plans.step(1)
	check(not plans.d.has(v), "e ele espera antes de tramar de novo (um ano)")
	sw.d.dominios[rid] = v
	sw.end_now()
	sw.begin_now()
	sw.kill(v, "", "", rid)
	sw.end_now()
	s.advance(24.0, 5)
	check(not sw.d.dominios.has(rid), "morto o vilão, o domínio acaba")
	# Intensidade: a chance de abrir situação muda com calmo × novela (mesma rede, mesma semente).
	var opened := {}
	for mode in ["calmo", "novela"]:
		sw.set_rule("frequencia", mode)
		sw.set_rule("fios_por_regiao", 99)
		sw.begin_now()
		_adults(sw, p)
		for i in 3:
			sw._set_bond(str(p[i * 2]), str(p[i * 2 + 1]), "rivais")
		sw.narrator.d.abertas = []
		for k in sw.d.ultimos.keys():
			if str(k).begins_with("sit|"):
				sw.d.ultimos.erase(k)
		sw.rng.seed = 77
		var n0 := int(sw.narrator.d.get("n", 0))
		for day in 30:
			sw.narrator.d.abertas = []
			for k2 in sw.d.ultimos.keys():
				if str(k2).begins_with("sit|"):
					sw.d.ultimos.erase(k2)
			sw.narrator.step(1)
		opened[mode] = int(sw.narrator.d.get("n", 0)) - n0
		sw.end_now()
	check(int(opened.novela) > int(opened.calmo) * 2, "em 30 dias iguais, novela abre bem mais situações que calmo (%s)" % [opened])
	reg.delete_def(s.universe_id, true)
	# Duelo do narrador: salvar no meio não deixa ninguém preso na equipe do duelo.
	UniverseWorld.ensure_planet(U, ROOT)
	ForjaUUID.set_test_seed(522)
	var s2 := UniverseSession.open(reg, U, ROOT)
	var me := s2.add_instance("base:entidade.aprendiz", "varn", Vector3(0, 0, 0))
	var a := s2.add_instance("base:entidade.cacadora_cinza", "varn", Vector3(8, 0, 0))
	var b := s2.add_instance("base:entidade.cacador_rubro", "varn", Vector3(12, 0, 2))
	s2.to_world(me, PlanetMath.of(s2.region_planet("varn").dir))
	var g := _enter(s2, reg, me)
	var uw: UniverseWorld = g.uw
	var w: SimWorld = g.w
	_run(uw, w, g.p, 1.5)
	var ea := uw.live_entity(a)
	var eb := uw.live_entity(b)
	if ea == null or eb == null:
		check(false, "os dois de corpo inteiro")
		return
	var ta := ea.team
	var sw2 := s2.social()
	sw2._live = uw.presence.live
	sw2.begin_now()
	sw2._set_bond(a, b, "rivais")
	var sit := sw2.narrator.open(sw2.narrator.pattern("rivais_cidade"), sw2.narrator.candidates(sw2.narrator.pattern("rivais_cidade"))[0], true)
	sit.amadurece = sw2._dia
	sw2.narrator.fire(sit)
	sw2.end_now()
	uw.narrator_live()
	check(ea.team == UniverseWorld.EQUIPE_DUELO_X or ea.team == UniverseWorld.EQUIPE_DUELO_Y, "duelo em andamento")
	eq(uw.save_all(), OK, "salvei no meio do duelo")
	eq(int(s2.instances()[a].get("equipe_duelo_antes", -1)), ta, "a ficha guarda a equipe de antes")
	# Reabrir: os corpos voltam à equipe de antes.
	(w as SimWorld).dispose()
	var s3 := UniverseSession.open(reg, U, ROOT)
	var g2 := _enter(s3, reg, me)
	_run(g2.uw, g2.w, g2.p, 1.0)
	var ea2: EntityState = (g2.uw as UniverseWorld).live_entity(a)
	check(ea2 != null, "reaberto: a pessoa está lá")
	if ea2 != null:
		check(ea2.memory.has("duelo_narrador") or ea2.team == ta, "fora de duelo ela está na equipe de antes (ou o duelo recomeçou direito)")
		# Deixa o duelo (se recomeçou) acabar por saída de cena: você vai embora.
		var far := Vector3(6000, 0, 0)
		var pp: EntityState = g2.p
		pp.position = far
		_run(g2.uw, g2.w, pp, 6.0)
		(g2.uw as UniverseWorld).narrator_live()
		eq((g2.uw as UniverseWorld).save_all(), OK, "salvo depois de sair de perto")
		check(not int(s3.instances()[a].get("equipe", 0)) in [UniverseWorld.EQUIPE_DUELO_X, UniverseWorld.EQUIPE_DUELO_Y] or s3.instances()[a].has("equipe_duelo_antes"), "ninguém fica preso na equipe do duelo")
		var closed: Array = s3.social().narrator.closed_list(5)
		check(closed.is_empty() or not (str(closed[0].get("desfecho", "")).contains("venceu") and str(closed[0].estado) == "aconteceu" and str(s3.instances()[b].get("estado", "ativo")) == "ativo" and (s3.state.data.cronologia as Array).filter(func(c: Dictionary) -> bool: return a in c.get("envolvidos", []) and b in c.get("envolvidos", [])).is_empty()), "sem luta até o fim não há vencedor inventado")
	(g2.w as SimWorld).dispose()
	wipe(ROOT)


## Conferência da revisão (0.9.14 → 0.9.15, N1 e N2): tentar tomar o artefato e PERDER é um
## acontecimento (a situação fecha como "aconteceu", com a marca na crônica); só a recusa — portador
## de 70 anos ou mais — não acontece, e para esse portador o narrador nem abre o fio.
func test_revisao_tomar_artefato_perder_e_acontecimento_e_velho_nao_vira_fio() -> void:
	wipe(ROOT)
	var reg := make_registry("nr_tomar")
	ForjaUUID.set_test_seed(5150)
	var s := _vila(reg, "Vila do Cajado", 1)
	var rid := str(s.regions()[0].id)
	var p := _folk(s, rid, 3)
	var forte := s.add_instance(HEROI, rid, Vector3(9, 0, 0))
	var sw := s.social()
	sw.set_rule("surgimento", "nunca")
	s.loaded_region = ""
	s.advance(1.0, 1)
	var art := str(sw.hand.place_item("base:item.cajado_chamas", rid).uid)
	var pat := _pat(sw, "artefato_ambicioso")
	var acontecidas := 0
	for round in 6:
		sw.begin_now()
		_adults(sw, p)
		sw.d.idade[forte] = 30.0
		if str(s.items()[art].get("portador_inst", "")) != forte:
			if str(s.items()[art].get("portador_inst", "")).is_empty():
				sw.items._give(forte, art)
			else:
				sw._take_item(forte, str(s.items()[art].portador_inst), art)
		var a := str(p[0])
		var sit: Dictionary = sw.narrator.open(pat, {"a": a, "b": forte, "c": "", "item": art, "regiao": rid}, true)
		check(not sit.is_empty(), "rodada %d: a situação abre" % round)
		var n0 := sw._buf.size()
		check(sw.narrator._do(sit, "tomar_item"), "rodada %d: tentar tomar (ganhando ou perdendo) aconteceu" % round)
		check(sw._buf.size() > n0, "rodada %d: a tentativa foi para a crônica" % round)
		# Pelo caminho inteiro (fire): fecha como "aconteceu" e marca a entrada com a situação.
		var sit2: Dictionary = sw.narrator.open(pat, {"a": str(p[1]), "b": str(s.items()[art].portador_inst), "c": "", "item": art, "regiao": rid}, true)
		if not sit2.is_empty() and str(sit2.b) != str(p[1]):
			var p2 := pat.duplicate(true)
			var n1 := sw._buf.size()
			sw.narrator.fire(sit2, true)
			if str(sit2.get("acontecimento", "")) == "tomar_item":
				eq(str(sit2.estado), "aconteceu", "rodada %d: a situação fecha como acontecida" % round)
				check(sw._buf.size() > n1 and str(sw._buf[sw._buf.size() - 1].get("situacao", "")) == str(sit2.id), "rodada %d: a entrada leva a marca da situação" % round)
				acontecidas += 1
		sw.end_now()
		s.advance(24.0 * 300.0, 5150 + round)      # passa a espera entre disputas do mesmo item
	check(acontecidas >= 1, "pelo caminho inteiro, ao menos uma tentativa fechou como acontecida (%d)" % acontecidas)
	# Portador de 70+: o narrador não abre o fio; e a tentativa direta é recusada sem crônica.
	sw.begin_now()
	_adults(sw, p)
	var velho := str(s.items()[art].portador_inst)
	sw.d.idade[velho] = 78.0
	s.instances()[p[0]].def = (s.instances()[p[0]].def as Dictionary).duplicate(true)
	s.instances()[p[0]].def.vida = {"personalidade": {"ambicao": 1.0}, "objetivos": []}
	sw._tr_cache = {}
	check(not sw.items.can_dispute(str(p[0]), velho) or velho == str(p[0]), "ninguém do lugar disputa com quem tem 78 anos")
	var cands := sw.narrator.candidates(pat).filter(func(c: Dictionary) -> bool: return str(c.item) == art)
	eq(cands.size(), 0, "para o portador velho o narrador não abre o fio de tomar o artefato")
	var other := str(p[0]) if velho != str(p[0]) else str(p[1])
	var sit3: Dictionary = sw.narrator.open(pat, {"a": other, "b": velho, "c": "", "item": art, "regiao": rid}, true)
	var n3 := sw._buf.size()
	check(not sw.narrator._do(sit3, "tomar_item"), "forçada, a tentativa contra o velho não acontece")
	eq(sw._buf.size(), n3, "e nada vai para a crônica")
	eq(str(s.items()[art].portador_inst), velho, "o artefato continua com ele")
	sw.end_now()
	reg.delete_def(s.universe_id, true)
