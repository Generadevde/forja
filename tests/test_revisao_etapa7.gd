extends ForjaTest
## Achados da revisão independente da Etapa 7 (0.9.15) — um teste por defeito, feito do jeito que o
## revisor reproduziu: avançando o tempo, jogando de verdade (sem aplicar o dano direto na parte).

const ROOT := "user://teste_revisao7"
const U := "base:universo.exemplos"
const LOBO := "base:especie.lobo_cinza"


func _vila(reg: ContentRegistry, nome: String, bioma2: String = "bosque") -> UniverseSession:
	var r := UniverseSession.create_empty(reg, nome, U, "Vila do Vale", "cidade")
	var s := UniverseSession.open(reg, str(r.id), ROOT)
	s.add_region("Mata Velha", bioma2)
	return s


func _folk(s: UniverseSession, rid: String, n: int) -> Array:
	var out := []
	for i in n:
		out.append(s.add_instance("base:entidade.habitante", rid, Vector3(i * 2.0, 0, 0)))
	return out


func _cron(s: UniverseSession, kind: String) -> Array:
	return (s.state.data.cronologia as Array).filter(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == kind)


func _steps(w: SimWorld, secs: float) -> void:
	for i in int(secs * 60.0):
		w.step(w.clock.step(1.0 / 60.0))


## P-337 (alta): o bicho domado continua bicho depois que o tempo passa, depois de salvar e reabrir,
## não entra na vida social e acompanha o dono que se muda (também o dono NPC).
func test_bicho_domado_continua_bicho_e_segue_o_dono() -> void:
	wipe(ROOT)
	var reg := make_registry("rv7_bicho")
	ForjaUUID.set_test_seed(5)
	var s := _vila(reg, "Vale do Bicho")
	var vila := str(s.regions()[0].id)
	var mata := str(s.regions()[1].id)
	var p := _folk(s, vila, 6)
	var sw := s.social()
	sw.set_rule("titas", "nunca")
	sw.set_rule("fios_por_regiao", 0)
	sw.set_rule("surgimento", "nunca")
	s.loaded_region = ""
	s.advance(1.0, 1)
	var nid := str(sw.hand.place_nest(LOBO, vila).id)
	var dono := str(p[0])
	sw.begin_now()
	sw.d.idade[dono] = 30.0
	s.instances()[dono].def = (s.instances()[dono].def as Dictionary).duplicate(true)
	s.instances()[dono].def.personalidade = {"agressividade": 0.0, "cautela": 0.5, "paciencia": 1.0}
	sw._tr_cache = {}
	sw.end_now()
	var tr := {}
	for k in 40:
		tr = sw.hand.tame(dono, nid)
		if bool(tr.get("ok", false)):
			break
		sw.begin_now()
		sw._dia += 1
		sw.end_now()
	check(bool(tr.get("ok", false)), "domou um lobo")
	if not bool(tr.get("ok", false)):
		return
	var cid := str(tr.bicho)
	check(bool(s.instances()[cid].get("bicho", false)), "logo depois de domar é bicho")
	s.advance(24.0, 77)
	check(bool(s.instances()[cid].get("bicho", false)), "DEPOIS DE 1 DIA continua bicho (antes virava gente)")
	eq(str(s.instances()[cid].get("dono", "")), dono, "e continua com o dono")
	eq(sw.monsters.companions_of(dono), [cid], "o dono ainda tem o companheiro")
	sw.begin_now()
	check(not sw._alive_set.has(cid), "não entra na vida social")
	sw.end_now()
	eq(int(s.species_in(vila).get(Species.HUMANO, 0)), 6, "nem conta como morador")
	# Meio ano: nada de namoro, convite, velhice ou duelo com o bicho na crônica.
	var nome_bicho := sw.nome(cid)
	s.advance(24.0 * 180.0, 78)
	check(bool(s.instances()[cid].get("bicho", false)), "meio ano depois, ainda bicho")
	var social := (s.state.data.cronologia as Array).filter(func(c: Dictionary) -> bool:
		return cid in (c.get("quem", []) as Array) and not str(c.get("tipo", "")) in ["domou", "monstros", "ataque_monstros"])
	check(social.is_empty(), "a crônica não trata %s como pessoa (%d entradas: %s)" % [nome_bicho, social.size(), str(social.map(func(c: Dictionary) -> String: return str(c.tipo)))])
	# O dono NPC se muda: o bicho vai junto.
	if str(s.instances()[dono].get("estado", "ativo")) != "morto" and not s.instances()[dono].has("viagem"):
		sw.begin_now()
		sw._relocate(dono, mata, str(s.instances()[dono].regiao))
		sw.end_now()
		eq(str(s.instances()[cid].regiao), mata, "o dono (NPC) mudou de lugar e o bicho foi junto")
	# Salvar e reabrir.
	s.save()
	var s2 := UniverseSession.open(reg, s.universe_id, ROOT)
	check(bool(s2.instances()[cid].get("bicho", false)), "depois de salvar e reabrir, ainda bicho")
	# Universo gravado com a marca perdida (0.9.15/0.9.16): o próximo dia a devolve.
	s2.instances()[cid].erase("bicho")
	s2.instances()[cid].erase("dono")
	s2.loaded_region = ""
	s2.advance(24.0, 79)
	check(bool(s2.instances()[cid].get("bicho", false)) and str(s2.instances()[cid].get("dono", "")) == dono, "universo antigo com a marca perdida é consertado sozinho")


## P-338 (alta): jogando de verdade, o soco de quem está encostado no titã fere — e pega a perna.
## Vale para 40 m e para 120 m. E o disparo pega a parte que está na linha de tiro.
func test_soco_e_tiro_ferem_o_tita_por_partes() -> void:
	var reg := make_registry("rv7_soco")
	for h in [40.0, 120.0]:
		var w := make_world(reg)
		w.arena_radius = 1.0e9
		var e := w.spawn(SocialTitans.make_def(99, {"altura": h, "nome": "T"}), Vector3.ZERO, 1)
		e.controller = "nenhum"
		e.facing = Vector3(0, 0, -1)
		var ik := w.combat.integrity_key()
		var parts: Dictionary = e.memory.tita_partes
		for ang in [0.0, 90.0, 180.0]:
			var dir := Vector3(sin(deg_to_rad(ang)), 0, -cos(deg_to_rad(ang)))
			var p := w.spawn("base:entidade.habitante", dir * (e.radius + 0.6), 0)
			p.controller = "nenhum"
			p.facing = -dir
			p.intent.aim_dir = -dir            # de frente para o titã (o corpo vira para onde a pessoa olha)
			p.props.set_base("forca", 400.0)
			var hp0 := e.props.num(ik)
			var legs0 := float(parts.perna_d) + float(parts.perna_e)
			var others0 := float(parts.cabeca) + float(parts.peito) + float(parts.braco_d) + float(parts.braco_e)
			_steps(w, 0.1)
			for k in 6:
				w.combat.begin_strike(p)
				_steps(w, 0.6)
			check(e.props.num(ik) < hp0, "titã de %d m, soco pelo lado %d°: fere (%.0f de dano)" % [int(h), int(ang), hp0 - e.props.num(ik)])
			check(float(parts.perna_d) + float(parts.perna_e) < legs0, "e o golpe do chão pega uma perna")
			near(float(parts.cabeca) + float(parts.peito) + float(parts.braco_d) + float(parts.braco_e), others0, 0.001, "não a cabeça nem o peito (alto demais para quem está no chão)")
			p.state = "morto"
		# Disparo de longe, do chão: mirando na cabeça pega a cabeça; mirando no vão entre as pernas, a casca.
		var a := w.spawn("base:entidade.habitante", Vector3(0, 0, -(e.radius + 30.0)), 0)
		a.controller = "nenhum"
		var head := {}
		for q in e.def.tita.partes:
			if str(q.id) == "cabeca":
				head = q
		var c0 := float(parts.cabeca)
		a.aim_point = CombatResolver.titan_part_position(e, head)
		var d_head := w.combat.damage(e, 500.0, a, "energia", "poder:teste")
		check(float(parts.cabeca) < c0, "titã de %d m: disparo do chão mirado na cabeça pega a cabeça" % int(h))
		var soma := 0.0
		for k2 in parts:
			soma += float(parts[k2])
		a.aim_point = e.position + Vector3(0, h * 0.02, 0)          # no chão, entre as pernas
		var d_hull := w.combat.damage(e, 500.0, a, "energia", "poder:teste")
		var soma2 := 0.0
		for k3 in parts:
			soma2 += float(parts[k3])
		near(soma2, soma, 0.001, "mirado no vão entre as pernas não pega parte nenhuma")
		check(d_hull < d_head * 0.5, "e a casca absorve (%.0f contra %.0f)" % [d_hull, d_head])
		w.dispose()
	# Herói com poder de verdade, jogando sozinho (IA): em 40 s tira pedaço de alguma parte.
	var w2 := make_world(reg)
	w2.arena_radius = 1.0e9
	var t2 := w2.spawn(SocialTitans.make_def(99, {"altura": 40.0, "nome": "T40"}), Vector3.ZERO, 1)
	t2.controller = "nenhum"
	var hero := w2.spawn("base:entidade.jhon_black", Vector3(0, 0, -(t2.radius + 25.0)), 0)
	hero.controller = "ia"
	var before := 0.0
	for k4 in t2.memory.tita_partes:
		before += float(t2.memory.tita_partes[k4])
	_steps(w2, 40.0)
	var after := 0.0
	for k5 in t2.memory.tita_partes:
		after += float(t2.memory.tita_partes[k5])
	check(after < before, "herói de IA, com o poder dele, acerta PARTES do titã (as partes perderam %.0f)" % (before - after))
	w2.dispose()


## P-339 (alta) e achado 4: titã grande enxerga quem está perto dele e o golpe dele acerta quem está no chão.
func test_tita_grande_enxerga_e_acerta() -> void:
	var reg := make_registry("rv7_ve")
	for h in [120.0, 200.0]:
		var w := make_world(reg)
		w.arena_radius = 1.0e9
		var e := w.spawn(SocialTitans.make_def(99, {"altura": h, "nome": "T"}), Vector3.ZERO, 1)
		e.controller = "ia"
		var t := w.spawn("base:entidade.habitante", Vector3(0, 0, -(e.radius + 30.0)), 0)
		t.controller = "nenhum"
		t.props.set_base("integridade_max", 1.0e7)
		t.props.set_base("integridade", 1.0e7)
		var hits := []
		w.bus.struck.connect(func(a: EntityState, b: EntityState, _f: float) -> void:
			if a == e and b == t:
				hits.append(str(a.memory.get("ultimo_golpe", "?"))))
		var p0 := e.position
		_steps(w, 45.0)
		check(e.position.distance_to(p0) > 3.0 or not hits.is_empty(), "titã de %d m (raio %.0f m) percebe o alvo a 30 m da pele dele e reage" % [int(h), e.radius])
		check(hits.size() >= 1, "e acerta quem está no chão (%d golpes: %s)" % [hits.size(), str(hits)])
		check(t.props.num("integridade") < 1.0e7, "o alvo sai ferido")
		w.dispose()


## P-340 a, b: a IA alterna os golpes do corpo; bicho sem mãos não empunha arma (carrega, no máximo).
func test_ia_alterna_golpes_e_sem_maos_nao_empunha() -> void:
	var reg := make_registry("rv7_golpes")
	var w := make_world(reg)
	w.arena_radius = 1.0e9
	var t := w.spawn("base:entidade.habitante", Vector3.ZERO, 0)
	t.controller = "nenhum"
	t.props.set_base("integridade_max", 1.0e6)
	t.props.set_base("integridade", 1.0e6)
	var lobo := w.spawn(Species.creature_def(reg.get_def(LOBO), 5), Vector3(0, 0, 8), 1)
	lobo.controller = "ia"
	var used := {}
	w.bus.struck.connect(func(a: EntityState, _b: EntityState, _f: float) -> void:
		if a == lobo:
			used[str(a.memory.get("ultimo_golpe", "?"))] = int(used.get(str(a.memory.get("ultimo_golpe", "?")), 0)) + 1)
	_steps(w, 25.0)
	check(used.size() >= 2, "o lobo usa mais de um golpe (%s)" % str(used))
	# Sem mãos: pega e guarda, não empunha; continua mordendo.
	check(not Species.has_hands("quadrupede") and not Species.has_hands("serpente") and not Species.has_hands("amorfo") and Species.has_hands("humanoide") and Species.has_hands("colosso"), "só corpo com braços tem mãos")
	var staff := w.items.create("base:item.espada_simples", lobo.position)
	var err := w.items.pick_up(lobo, staff)
	check(w.items.in_hand(lobo, "mao_d") == null and w.items.in_hand(lobo, "mao_e") == null, "lobo não fica com a espada na 'mão' (%s)" % err)
	check(not w.items.hold(lobo, staff).is_empty() or staff.estado != "mao", "nem consegue empunhar depois")
	used.clear()
	_steps(w, 12.0)
	check(used.has("mordida") or used.has("garra"), "e continua lutando com o corpo (%s)" % str(used))
	# Gente continua pegando com a mão.
	var esp := w.items.create("base:item.espada_simples", t.position)
	eq(w.items.pick_up(t, esp), "", "gente pega")
	check(w.items.in_hand(t) == esp, "na mão")
	w.dispose()


## P-340 c, d: ninhos nascem sozinhos quando a regra deixa (e nunca no padrão antigo); titã que
## dormiu ferido se recupera e pode ser enfrentado de novo.
func test_ninhos_naturais_e_tita_descansa() -> void:
	wipe(ROOT)
	var reg := make_registry("rv7_ninhos")
	ForjaUUID.set_test_seed(731)
	var s := _vila(reg, "Vale Quieto")
	var vila := str(s.regions()[0].id)
	_folk(s, vila, 6)
	var sw := s.social()
	sw.set_rule("titas", "nunca")
	sw.set_rule("fios_por_regiao", 0)
	sw.set_rule("surgimento", "nunca")
	eq(sw.monsters.spawn_rate_name(), "nunca", "universo criado do jeito antigo: ninhos não nascem sozinhos")
	s.loaded_region = ""
	s.advance(24.0 * 360.0 * 2.0, 7310)
	eq(sw.monsters.nests().size(), 0, "dois anos com a regra em 'nunca': nenhum ninho")
	sw.set_rule("ninhos", "frequente")
	eq(sw.monsters.spawn_rate_name(), "frequente", "regra trocada")
	var found := false
	for q in 12:
		s.advance(24.0 * 90.0, 7320 + q)
		if not sw.monsters.nests().is_empty() or not _cron(s, "ninho").is_empty():
			found = true
			break
	check(found, "com a regra ligada, um ninho aparece sozinho em até 3 anos")
	var nat := _cron(s, "ninho")
	check(not nat.is_empty() and not str(nat[0].texto).contains("{"), "e a crônica conta (%s)" % (str(nat[0].texto) if not nat.is_empty() else "—"))
	var ok_hab := true
	for c in nat:
		var sp := reg.get_def(str(c.get("especie", "")))
		var rg := s.region(str(c.get("regiao", "")))
		if not sp.is_empty() and not str(rg.get("bioma", "")) in (sp.get("habitat", []) as Array):
			ok_hab = false
	check(ok_hab, "sempre uma fera cujo habitat é o bioma do lugar")
	check(sw.monsters.nests().size() <= 2, "sem enxame: no máximo um por região")
	# Universo criado pela tela nova já vem com a regra ligada.
	var r2 := UniverseSession.create_empty(reg, "Novo pela tela", U, "Região inicial", "bosque", {"ninhos": "normal"})
	var s3 := UniverseSession.open(reg, str(r2.id), ROOT)
	eq(s3.social().monsters.spawn_rate_name(), "normal", "universo novo (criado pela tela): ninhos nascem sozinhos")
	# Titã que dormiu ferido.
	var cr := sw.hand.bury_titan(vila, {"altura": 60.0, "nome": "Cansado"})
	var t: Dictionary = sw.titans.get_titan(str(cr.id))
	sw.begin_now()
	t.vida = 0.05
	t.enfrentou = ["alguem"]
	t.dormiu = sw._dia - 720
	sw.end_now()
	check(bool(sw.hand.awaken_titan(str(cr.id)).ok), "desperta de novo")
	check(float(t.vida) >= 0.99, "dois anos dormindo: acordou inteiro (%.2f)" % float(t.vida))
	check((t.enfrentou as Array).is_empty(), "e quem já o enfrentou pode enfrentar de novo")


## P-340 f: os textos concordam em número, gênero e artigo.
func test_textos_de_monstros_e_titas_concordam() -> void:
	var reg := make_registry("rv7_textos")
	var all := JSON.stringify(SocialMonsters.cfg().get("frases", {})) + JSON.stringify(SocialTitans.cfg().get("frases", {}))
	for bad in ["(s)", "um(a)", "{n} moradores", "{feridos} ficaram", "foi evacuada", "Parte dos {plural}", "quebrou {parte}", "acertou {parte}", "{pct}% das construções"]:
		check(not all.contains(bad), "nenhuma frase com '%s'" % bad)
	eq(Species.um(reg.get_def("base:especie.aranha_gruta")), "uma", "uma aranha")
	eq(Species.um(reg.get_def("base:especie.serpe_brejo")), "uma", "uma serpe")
	eq(Species.um(reg.get_def(LOBO)), "um", "um lobo")
	eq(Species.count(1, "bicho", "bichos"), "1 bicho", "1 bicho")
	eq(Species.count(3, "bicho", "bichos"), "3 bichos", "3 bichos")
	eq(SocialTitans._with_article("cabeça"), "a cabeça", "a cabeça")
	eq(SocialTitans._with_article("peito"), "o peito", "o peito")
	eq(SocialTitans._with_article("perna direita"), "a perna direita", "a perna direita")


## P-341: as proteções que nenhum teste segurava. Criança, personagem AUTORAL e quem você encarna
## não morrem em ataque de ninho nem enfrentando titã; criança não enfrenta titã; a evacuação não
## move quem você encarna; herbívoro não ataca por fome; o ninho não cresce sem teto.
func test_protecoes_crianca_autoral_e_encarnado() -> void:
	wipe(ROOT)
	var reg := make_registry("rv7_prot")
	ForjaUUID.set_test_seed(751)
	var s := _vila(reg, "Vale Protegido")
	var vila := str(s.regions()[0].id)
	var p := _folk(s, vila, 5)
	var autoral := s.add_instance("base:entidade.jhon_black", vila, Vector3(20, 0, 0))
	var sw := s.social()
	sw.set_rule("titas", "nunca")
	sw.set_rule("fios_por_regiao", 0)
	sw.set_rule("surgimento", "nunca")
	s.loaded_region = ""
	s.advance(1.0, 1)
	var crianca := str(p[0])
	var eu := str(p[1])
	sw.begin_now()
	sw.d.idade[crianca] = 9.0
	for k in range(1, 5):
		sw.d.idade[p[k]] = 28.0
	s.instances()[autoral].origem = "autoral"
	sw.end_now()
	s.set_player(eu)
	eq(s.instance_origin(autoral), "autoral", "há um personagem AUTORAL na vila")
	# Uma fera brutal (perigo 40): o ataque passa por cima de qualquer defesa.
	var bruto := Species.blank("Devastador", "fera", "quadrupede")
	bruto.perigo = 40.0
	bruto.habitat = ["cidade"]
	var FERA := str(reg.save_def(bruto).def.id)
	var nid := str(sw.hand.place_nest(FERA, vila, 8).id)
	# 60 ataques forçados, com o bando sempre cheio.
	var people := [crianca, eu, autoral, str(p[2]), str(p[3]), str(p[4])]
	for q in 60:
		sw.begin_now()
		var n := sw.monsters.nest(nid)
		if n.is_empty():
			nid = str(sw.monsters.place(FERA, vila, 8).id)
			n = sw.monsters.nest(nid)
		n.n = 8.0
		sw.monsters.rng.seed = 9000 + q
		var alive := people.filter(func(x: String) -> bool: return sw._alive_set.has(x))
		sw.monsters._raid(n, alive)
		sw.end_now()
	check(str(s.instances()[crianca].get("estado", "ativo")) != "morto", "60 ataques de ninho: a criança não morre")
	check(str(s.instances()[eu].get("estado", "ativo")) != "morto", "quem você encarna não morre")
	check(str(s.instances()[autoral].get("estado", "ativo")) != "morto", "o personagem AUTORAL não morre")
	var mortos := people.filter(func(x: String) -> bool: return str(s.instances()[x].get("estado", "ativo")) == "morto")
	check(not mortos.is_empty(), "e o ataque é de verdade: outros morreram (%d)" % mortos.size())
	# Titã: criança não enfrenta; AUTORAL enfrenta mas não morre; a evacuação não move o encarnado.
	var cr := sw.hand.bury_titan(vila, {"altura": 80.0, "nome": "Provador"})
	var t: Dictionary = sw.titans.get_titan(str(cr.id))
	sw.begin_now()
	s.instances()[crianca].def = (s.instances()[crianca].def as Dictionary).duplicate(true)
	s.instances()[crianca].def.tags = ["heroi"]
	t.estado = "desperto"
	t.regiao = vila
	t.andando = false
	sw.titans._evacuate(t, vila)
	eq(str(sw._region_of.get(eu, "")), vila, "a evacuação não move quem você encarna")
	sw.titans._heroes_decide(t)
	check(not crianca in t.enfrentou or sw.deeds(crianca).filter(func(d: Dictionary) -> bool: return str(d.get("tipo", "")) == "enfrentou_tita").is_empty(), "criança não enfrenta titã, nem marcada como heroína")
	for q2 in 40:
		sw.titans.rng.seed = 7000 + q2
		t.vida = 1.0
		for k2 in t.partes:
			t.partes[k2] = 1.0
		t.estado = "desperto"
		sw.titans.face(t, autoral)
		if not sw._alive_set.has(autoral):
			break
	sw.end_now()
	check(str(s.instances()[autoral].get("estado", "ativo")) != "morto", "AUTORAL enfrenta o titã 40 vezes e não morre")
	# Herbívoro não ataca por fome; ninho tem teto.
	var herb := Species.blank("Pastador", "fera", "quadrupede")
	herb.dieta = "herbivoro"
	herb.habitat = ["bosque"]
	var hr := reg.save_def(herb)
	var mata := str(s.regions()[1].id)
	var hid := str(sw.hand.place_nest(str(hr.def.id), mata, 4).id)
	var ataques0 := _cron(s, "ataque_monstros").size()
	s.advance(24.0 * 360.0, 7510)
	var hn := sw.monsters.nest(hid)
	check(hn.is_empty() or float(hn.get("fome", 0.0)) <= 0.21, "um ano: o herbívoro não acumula fome de ataque (%.2f)" % float(hn.get("fome", 0.0)))
	check(hn.is_empty() or int(hn.get("ataques", 0)) == 0 or _cron(s, "ataque_monstros").size() == ataques0, "e não ataca por fome")
	for nn in sw.monsters.nests():
		check(float(nn.n) <= sw.monsters.capacity(nn) * 1.35, "ninho não passa do teto do lugar (%.1f de %.0f)" % [float(nn.n), sw.monsters.capacity(nn)])


## Conferência da 0.9.17 (achados A, B, C, D): o bicho chega junto com o dono que VIAJA; herói de
## povo sem mãos não nasce de arma na mão; artigos concordam com o ninho e a espécie; colosso de
## 5 a 6 m também é pego pelo golpe ao nível do chão.
func test_conferencia_viagem_maos_artigos_e_limiar() -> void:
	wipe(ROOT)
	var reg := make_registry("rv7_conf")
	ForjaUUID.set_test_seed(771)
	var s := _vila(reg, "Vale da Viagem")
	var vila := str(s.regions()[0].id)
	var mata := str(s.regions()[1].id)
	var p := _folk(s, vila, 4)
	var sw := s.social()
	sw.set_rule("titas", "nunca")
	sw.set_rule("fios_por_regiao", 0)
	sw.set_rule("surgimento", "nunca")
	s.loaded_region = ""
	s.advance(1.0, 1)
	var nid := str(sw.hand.place_nest(LOBO, vila).id)
	var dono := str(p[0])
	sw.begin_now()
	sw.d.idade[dono] = 30.0
	s.instances()[dono].def = (s.instances()[dono].def as Dictionary).duplicate(true)
	s.instances()[dono].def.personalidade = {"agressividade": 0.0, "cautela": 0.5, "paciencia": 1.0}
	sw._tr_cache = {}
	sw.end_now()
	var tr := {}
	for k in 40:
		tr = sw.hand.tame(dono, nid)
		if bool(tr.get("ok", false)):
			break
		sw.begin_now()
		sw._dia += 1
		sw.end_now()
	check(bool(tr.get("ok", false)), "domou")
	if bool(tr.get("ok", false)):
		var cid := str(tr.bicho)
		s.instances()[dono].viagem = {"para": mata, "de": vila, "inicio": s.now(), "chega": s.now(), "km": 3.0, "comprimento": 3000.0, "velocidade": 1.4, "meio": "a_pe", "horas": 1.0, "custo_horas": 1.0, "com": []}
		s.arrive(dono)
		eq(str(s.instances()[dono].regiao), mata, "o dono chegou de viagem")
		eq(str(s.instances()[cid].regiao), mata, "e o bicho domado chegou junto (antes ficava para trás)")
	# B: quadrúpede com item "na mão" na ficha nasce com ele na bolsa.
	var w := make_world(reg)
	var qd := Species.creature_def(reg.get_def(LOBO), 3)
	qd.itens_iniciais = [{"item": "base:item.espada_simples", "local": "mao"}]
	qd.propriedades.carga_max = {"tipo": "float", "base": 100.0}
	var q := w.spawn(qd, Vector3.ZERO, 0)
	check(w.items.in_hand(q, "mao_d") == null and w.items.in_hand(q, "mao_e") == null, "quem não tem mãos não nasce de arma na mão")
	eq(w.items.carried_by(q).size(), 1, "o item fica na bolsa")
	var hd := reg.get_def("base:entidade.habitante").duplicate(true)
	hd.itens_iniciais = [{"item": "base:item.espada_simples", "local": "mao"}]
	var h := w.spawn(hd, Vector3(5, 0, 0), 0)
	check(w.items.in_hand(h, "mao_d") != null, "gente continua nascendo com a arma na mão")
	# D: golpe ao nível do chão pega colosso de 5,5 m e de 6 m.
	for alt in [5.5, 6.0, 6.5]:
		var cd := Species.creature_def(reg.get_def("base:especie.gigante_pedra"), 7)
		cd.corpo.altura = alt
		var col := w.spawn(cd, Vector3(40, 0, 0), 1)
		col.controller = "nenhum"
		w.step(w.clock.step(1.0 / 60.0))
		var found := w.select_cone(Vector3(40, 1.0, -(col.radius + 3.0)), Vector3(0, 0, 1), 6.0 + col.radius, 40.0, "todos", null)
		check(col in found, "cone ao nível do chão pega o colosso de %.1f m" % alt)
		col.state = "morto"
	w.dispose()
	# C: artigos.
	sw.begin_now()
	var gp := sw.monsters.place("base:especie.gigante_pedra", vila, 2)
	var nv: Dictionary = sw.monsters._vars(sw.monsters.nest(str(gp.id)))
	var rot := str(nv.ninho)
	var fem := rot.split(" ")[0].ends_with("a")
	check(str(nv.um_ninho).begins_with("uma " if fem else "um "), "artigo do ninho concorda: %s" % str(nv.um_ninho))
	check(str(nv.no_ninho).begins_with("na " if fem else "no ") and str(nv.do_ninho).begins_with("da " if fem else "do "), "%s, %s" % [str(nv.no_ninho), str(nv.do_ninho)])
	var sv: Dictionary = sw.monsters._vars(sw.monsters.nest(str(sw.monsters.place("base:especie.serpe_brejo", vila, 2).id)))
	check(str(sv.os_plural).begins_with("as "), "espécie feminina: %s" % str(sv.os_plural))
	sw.end_now()
	var all := JSON.stringify(SocialMonsters.cfg().get("frases", {})) + JSON.stringify(SocialTitans.cfg().get("frases", {}))
	for bad in ["Um {ninho}", "no {ninho}", "do {ninho}", "os {plural}", "{pct}% do lugar"]:
		check(not all.contains(bad), "nenhuma frase com '%s'" % bad)
