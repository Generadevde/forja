extends ForjaTest
## Etapa 4, segunda parte — o que a revisão independente achou (0.9.11 → 0.9.12): promessas sem
## atalho, romance que respeita regra e trava, parentes de sangue, recruta por medo, recruta que trai
## você, limites por dia na conversa, equipe de origem gravada, seguidores na viagem, e os limiares
## que nenhum teste protegia.

const ROOT := "user://teste_social4b"
const U := "base:universo.exemplos"


func _vila(reg: ContentRegistry, nome: String = "Vila Revisada", regions: int = 2) -> UniverseSession:
	var r := UniverseSession.create_empty(reg, nome, U, "Vila do Vale", "cidade")
	var s := UniverseSession.open(reg, str(r.id), ROOT)
	for i in regions - 1:
		s.add_region("Porto %d" % (i + 1), "cidade")
	return s


func _trio(s: UniverseSession, rid: String) -> Array:
	return [s.add_instance("base:entidade.aprendiz", rid), s.add_instance("base:entidade.habitante", rid, Vector3(3, 0, 0)), s.add_instance("base:entidade.habitante", rid, Vector3(-3, 0, 0))]


func _ages(sw: SocialWeb, ids: Array, age: float = 26.0) -> void:
	for i in ids.size():
		sw.d.idade[ids[i]] = age + float(i)


func _count(s: UniverseSession, kind: String) -> int:
	return (s.state.data.cronologia as Array).filter(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == kind).size()


func test_promessas_sem_atalho() -> void:
	wipe(ROOT)
	var reg := make_registry("vr_prom")
	ForjaUUID.set_test_seed(21)
	var s := _vila(reg)
	var rid := str(s.regions()[0].id)
	var rid2 := str(s.regions()[1].id)
	var p := _trio(s, rid)
	var me: String = p[0]
	var a: String = p[1]
	var b: String = p[2]
	s.set_player(me)
	var sw := s.social()
	var tk := sw.talk
	sw.begin_now()
	# Prometer mexe na confiança uma vez; repetir a mesma promessa não rende nem enche a crônica.
	var c0 := sw.value(a, me, "confianca")
	eq(str(tk.say(me, a, "prometer", "voltar").resultado), "sim", "prometi voltar")
	var c1 := sw.value(a, me, "confianca")
	check(c1 > c0 + 2.0 and c1 < c0 + 10.0, "prometer aumenta um pouco a confiança (%.0f → %.0f)" % [c0, c1])
	for k in 10:
		tk.say(me, a, "prometer", "voltar")
	eq(sw.value(a, me, "confianca"), c1, "repetir a promessa 10 vezes não rende nada")
	eq(_count(s, "promessa") + sw._buf.filter(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "promessa").size(), 1, "uma linha só na crônica")
	# No máximo 3 abertas para a mesma pessoa.
	tk.say(me, a, "prometer", "proteger")
	sw.d.sent[a][b] = [0.0, 0.0, 10.0, 60.0, 0.0, 0.0]
	tk.say(me, a, "prometer", "vingar|" + b)
	eq(tk.promises(me).size(), 3, "três abertas")
	var hand := sw.hand.place_item("base:item.lamina_faminta", rid)
	var uid := str(hand.uid)
	eq(str(tk.say(me, a, "prometer", "trazer_item|" + uid).resultado), "demais", "a quarta é recusada: 'cumpra uma primeiro'")
	sw.end_now()
	# "Voltar" não vale com ameaça.
	s.loaded_region = ""
	s.advance(24.0 * 4.0, 1)
	sw.begin_now()
	tk.say(me, a, "ameacar")
	tk.check_promises()
	var pv: Dictionary = tk.open_promise(me, a, "voltar")
	check(not pv.is_empty(), "voltar para ameaçar não cumpre a promessa de voltar")
	tk.say(me, a, "elogiar")
	tk.check_promises()
	eq(str(pv.estado), "cumprida", "uma conversa amistosa cumpre")
	sw.end_now()
	# "Proteger": sumir não cumpre.
	ForjaUUID.set_test_seed(22)
	var s2 := _vila(reg, "Vila Protegida")
	var r1 := str(s2.regions()[0].id)
	var r2 := str(s2.regions()[1].id)
	var q := _trio(s2, r1)
	var sw2 := s2.social()
	sw2.begin_now()
	var near := sw2.talk.promise(str(q[0]), str(q[1]), "proteger")
	var far := sw2.talk.promise(str(q[2]), str(q[1]), "proteger")
	sw2.end_now()
	s2.instances()[q[2]].regiao = r2        # este vai embora
	s2.loaded_region = ""
	for w in 6:
		s2.advance(24.0 * 7.0, 30 + w)
		if str(s2.instances()[q[2]].get("regiao", "")) != r2 and str(far.estado) == "aberta":
			s2.instances()[q[2]].regiao = r2
	check(str(s2.instances()[q[0]].get("estado", "ativo")) == "ativo" and str(s2.instances()[q[1]].get("estado", "ativo")) == "ativo", "os dois que ficaram estão vivos")
	if str(s2.instances()[q[0]].get("regiao", "")) == r1:
		eq(str(near.estado), "cumprida", "quem ficou por perto cumpriu a proteção")
	eq(str(far.estado), "quebrada", "quem prometeu proteger e sumiu quebrou a promessa")
	# "Trazer": não se promete o que a pessoa já tem; e só cumpre se passou pela minha mão.
	ForjaUUID.set_test_seed(23)
	var s3 := _vila(reg, "Vila do Artefato")
	var r3 := str(s3.regions()[0].id)
	var t := _trio(s3, r3)
	s3.set_player(str(t[0]))
	var sw3 := s3.social()
	var tk3 := sw3.talk
	var it := str(sw3.hand.place_item("base:item.lamina_faminta", r3).uid)
	sw3.begin_now()
	s3.items()[it].portador_inst = str(t[1])
	check(tk3.promise(str(t[0]), str(t[1]), "trazer_item", "", it).is_empty(), "não se promete trazer o que já está com a pessoa")
	var po: Array = tk3.options(str(t[0]), str(t[1])).filter(func(o: Dictionary) -> bool: return str(o.id) == "prometer")[0].escolhas
	check(not po.any(func(o: Dictionary) -> bool: return str(o.id) == "trazer_item|" + it), "e a conversa não oferece")
	s3.items()[it].portador_inst = str(t[2])
	var pt := tk3.promise(str(t[0]), str(t[1]), "trazer_item", "", it)
	check(not pt.is_empty(), "prometi trazer o que está com outro")
	s3.items()[it].portador_inst = str(t[1])     # chegou nela por outro caminho
	tk3.check_promises()
	eq(str(pt.estado), "aberta", "o artefato chegou nela sem passar por mim: não conta")
	s3.items()[it].portador_inst = str(t[0])
	tk3.check_promises()
	var af0 := sw3.value(str(t[1]), str(t[0]), "afeto")
	var g := tk3.say(str(t[0]), str(t[1]), "presentear", it)
	eq(str(g.resultado), "sim", "dei o artefato de presente")
	eq(str(s3.items()[it].portador_inst), str(t[1]), "mudou de mão")
	check(sw3.value(str(t[1]), str(t[0]), "afeto") > af0 + 8.0, "o afeto sobe (presente)")
	eq(str(pt.estado), "cumprida", "e a promessa de trazer está cumprida")
	sw3.end_now()
	for x in [s, s2, s3]:
		reg.delete_def(x.universe_id, true)
	wipe(ROOT)


func test_romance_regra_trava_e_parentes() -> void:
	wipe(ROOT)
	var reg := make_registry("vr_rom")
	ForjaUUID.set_test_seed(24)
	var s := _vila(reg)
	var rid := str(s.regions()[0].id)
	var p := _trio(s, rid)
	var a: String = p[0]
	var b: String = p[1]
	var c: String = p[2]
	var sw := s.social()
	sw.begin_now()
	_ages(sw, p)
	sw.d.sent[a] = {b: [70.0, 80.0, 60.0, 0.0, 0.0, 0.0]}
	sw.d.sent[b] = {a: [70.0, 80.0, 60.0, 0.0, 0.0, 0.0]}
	var kinds := func(who: String) -> Array: return sw.desires(who).map(func(o: Dictionary) -> String: return str(o.tipo))
	check("cortejar" in kinds.call(a), "regra livre: com atração, quer cortejar")
	sw.set_rule("romance", "nenhum")
	check(not "cortejar" in kinds.call(a), "universo sem romance: ninguém quer cortejar")
	sw._court(a, b, rid)
	eq(sw.bond(a, b), "", "e cortejar direto não cria namoro")
	sw.set_rule("romance", "livre")
	sw._set_bond(a, b, "namoro")
	sw.d.lacos[SocialWeb.pair(a, b)].desde = sw._dia - 100
	check("casar" in kinds.call(a), "namoro antigo e afeto: quer casar")
	sw.set_rule("romance", "nenhum")
	check(not "casar" in kinds.call(a), "sem romance no universo: não casa")
	sw.act(a, {"tipo": "casar", "alvo": b})
	eq(sw.bond(a, b), "namoro", "nem chamando o casamento direto")
	sw.set_rule("romance", "livre")
	sw.set_romance_locked(b, true)
	check(not "casar" in kinds.call(a) and not "cortejar" in kinds.call(a), "romance travado para ela: nem casar nem cortejar")
	sw.act(a, {"tipo": "casar", "alvo": b})
	eq(sw.bond(a, b), "namoro", "trava vale também para o casamento")
	sw.set_romance_locked(b, false)
	sw._set_bond(a, b, "")
	# Parentes de sangue: irmãos, pais e filhos, avós, tios e sobrinhos, primos.
	var d := s.add_instance("base:entidade.habitante", rid, Vector3(6, 0, 0))
	var e := s.add_instance("base:entidade.habitante", rid, Vector3(7, 0, 0))
	sw._refresh()
	_ages(sw, [a, b, c, d, e])
	check(sw.romance_ok(a, b), "sem parentesco: pode")
	sw.fam(a).irmaos.append(b)
	sw.fam(b).irmaos.append(a)
	check(sw.blood(a, b) and not sw.romance_ok(a, b), "irmãos: nunca")
	s.set_player(a)
	eq(str(sw.talk.say(a, b, "cortejar").resultado), "nao_pode", "na conversa, cortejar irmã: não")
	eq(sw.bond(a, b), "", "nada mudou")
	sw.fam(c).pais.append(b)                 # c é filho de b → sobrinho de a
	sw.fam(b).filhos.append(c)
	check(sw.blood(c, b) and sw.blood(b, c), "mãe e filho")
	check(sw.blood(a, c) and sw.blood(c, a) and not sw.romance_ok(a, c), "tio e sobrinho: nunca")
	sw.fam(d).pais.append(a)                 # d é filho de a → primo de c
	sw.fam(a).filhos.append(d)
	check(sw.blood(c, d) and not sw.romance_ok(c, d), "primos: nunca")
	sw.fam(e).pais.append(d)                 # e é neto de a
	sw.fam(d).filhos.append(e)
	check(sw.blood(a, e) and sw.blood(e, a), "avô e neto")
	# Casal com filho em comum NÃO vira parente de sangue por causa do filho.
	var f := s.add_instance("base:entidade.habitante", rid, Vector3(8, 0, 0))
	var k := s.add_instance("base:entidade.habitante", rid, Vector3(9, 0, 0))
	sw._refresh()
	_ages(sw, [e, f])
	sw.fam(k).pais.append(e)
	sw.fam(k).pais.append(f)
	sw.fam(e).filhos.append(k)
	sw.fam(f).filhos.append(k)
	check(not sw.blood(e, f) and sw.romance_ok(e, f), "pai e mãe do mesmo filho não são parentes entre si")
	sw.end_now()
	reg.delete_def(s.universe_id, true)
	wipe(ROOT)


func test_conversa_limiares_e_limites_por_dia() -> void:
	wipe(ROOT)
	var reg := make_registry("vr_lim")
	ForjaUUID.set_test_seed(25)
	var s := _vila(reg)
	var rid := str(s.regions()[0].id)
	var me := s.add_instance("base:entidade.cacadora_cinza", rid)
	var weak := s.add_instance("base:entidade.habitante", rid, Vector3(3, 0, 0))
	var a := s.add_instance("base:entidade.aprendiz", rid, Vector3(-3, 0, 0))
	var boss := s.add_instance("base:entidade.cacador_rubro", rid, Vector3(6, 0, 0))
	s.set_player(me)
	var sw := s.social()
	var tk := sw.talk
	sw.begin_now()
	_ages(sw, [me, weak, a, boss])
	check(sw.strength(me) > sw.strength(weak) * 1.5, "a caçadora é bem mais forte que o habitante")
	# Ameaçar: o fraco cede ao forte; o forte desafia o fraco.
	eq(str(tk.say(me, weak, "ameacar").resultado), "cede", "o fraco cede à ameaça do forte")
	check(sw.value(weak, me, "medo") >= 20.0, "com medo")
	var n_am := sw._buf.filter(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "ameaca").size()
	var fear1 := sw.value(weak, me, "medo")
	eq(str(tk.say(me, weak, "ameacar").resultado), "cansou", "ameaçar de novo no mesmo dia não rende")
	eq(sw.value(weak, me, "medo"), fear1, "o medo não soma")
	eq(sw._buf.filter(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "ameaca").size(), n_am, "nem enche a crônica")
	s.set_player(weak)
	eq(str(tk.say(weak, me, "ameacar").resultado), "desafia", "o forte desafia a ameaça do fraco")
	check(sw.value(me, weak, "ressentimento") > 10.0, "e guarda a afronta")
	s.set_player(me)
	# Recrutar: limiares de confiança, afeto e mágoa.
	sw.d.sent[a] = {me: [40.0, 0.0, 44.0, 0.0, 0.0, 0.0]}
	eq(str(tk.say(me, a, "recrutar").resultado), "nao", "confiança 44: ainda não")
	sw.d.sent[a][me] = [39.0, 0.0, 50.0, 0.0, 44.0, 0.0]
	eq(str(tk.say(me, a, "recrutar").resultado), "nao", "afeto 39 e admiração 44: ainda não")
	sw.d.sent[a][me] = [45.0, 0.0, 50.0, 30.0, 0.0, 0.0]
	var rr := tk.say(me, a, "recrutar")
	eq(str(rr.resultado), "nao", "com mágoa de 30, não vem")
	check(str(rr.efeito).contains("mágoa"), "e a tela diz o motivo: %s" % rr.efeito)
	sw.d.sent[a][me] = [45.0, 0.0, 50.0, 0.0, 0.0, 0.0]
	var ok := tk.say(me, a, "recrutar")
	if float(sw.traits(a).amb) < 0.8:
		eq(str(ok.resultado), "sim", "confiança 50 e afeto 45: vem")
		# Quem já segue outro não é recrutado de novo.
		s.set_player(boss)
		sw.d.sent[a][boss] = [80.0, 0.0, 80.0, 0.0, 80.0, 0.0]
		eq(str(tk.say(boss, a, "recrutar").resultado), "ja", "quem já segue alguém responde que já tem a quem seguir")
		eq(tk.leader_of(a), me, "e continua com quem estava")
		s.set_player(me)
	else:
		eq(str(ok.resultado), "nao", "ambicioso demais para seguir quem não admira")
	# Contar rumor: sem confiança, não acredita.
	var r := sw.rumor("heroismo", "%s salvou alguém" % sw.nome(boss), [boss, me], rid)
	r.conhecem[me] = true
	sw.d.sent[weak][me] = [0.0, 0.0, 10.0, 0.0, 0.0, 0.0]
	eq(str(tk.say(me, weak, "contar", "rumor|" + str(r.id)).resultado), "duvida", "quem não confia em você duvida")
	check(not (r.conhecem as Dictionary).has(weak), "e não passa a acreditar")
	# Cortejar: uma vez por dia; a recusa esfria.
	sw.d.sent[weak][me] = [20.0, 0.0, 30.0, 0.0, 0.0, 0.0]
	sw.rng.seed = 5
	var c1 := tk.say(me, weak, "cortejar")
	check(str(c1.resultado) in ["sim", "nao", "segredo"], "cortejei (%s)" % c1.resultado)
	eq(str(tk.say(me, weak, "cortejar").resultado), "cansou", "insistir no mesmo dia: 'hoje não'")
	sw.end_now()
	reg.delete_def(s.universe_id, true)
	wipe(ROOT)


func test_recruta_por_medo_fica_e_recruta_trai_voce() -> void:
	wipe(ROOT)
	var reg := make_registry("vr_trai")
	ForjaUUID.set_test_seed(26)
	var s := _vila(reg)
	var rid := str(s.regions()[0].id)
	SocialWeb.populate(s, rid, 24, 26)
	var me := s.add_instance("base:entidade.cacadora_cinza", rid)
	s.set_player(me)
	var sw := s.social()
	var tk := sw.talk
	sw.begin_now()
	var folk: Array = s.instances_in(rid).filter(func(i: String) -> bool: return i != me and sw.can_fight(i))
	folk.sort_custom(func(x: String, y: String) -> bool: return float(sw.traits(x).amb) > float(sw.traits(y).amb))
	var amb := str(folk[0])
	var meek := str(folk[folk.size() - 1])
	var enemy := str(folk[1])
	check(float(sw.traits(amb).amb) >= 0.65, "há alguém ambicioso na vila (%.2f)" % float(sw.traits(amb).amb))
	# Por medo: fica enquanto tem medo, mesmo sem lealdade nenhuma.
	sw.d.sent[meek] = {me: [0.0, 0.0, 5.0, 40.0, 0.0, 80.0]}
	eq(str(tk.say(me, meek, "recrutar").resultado), "medo", "veio por medo")
	sw.end_now()
	s.loaded_region = ""
	for k in 5:
		sw.d.sent[meek][me][SocialWeb.ME] = 80.0
		sw.d.sent[meek][me][SocialWeb.RE] = 40.0
		s.advance(24.0, 40 + k)
	eq(tk.leader_of(meek), me, "cinco dias depois, ainda com medo: continua seguindo")
	sw.d.sent[meek][me][SocialWeb.ME] = 10.0
	s.advance(24.0, 50)
	check(tk.leader_of(meek).is_empty(), "o medo passou: foi embora")
	# O ambicioso sem lealdade trai VOCÊ: passa para o lado de quem jurou vingança contra você.
	sw.begin_now()
	sw.d.sent[amb] = {me: [50.0, 0.0, 60.0, 0.0, 70.0, 0.0]}
	check(bool(tk.recruit(me, amb).ok), "o ambicioso me segue")
	sw.d.juras[enemy] = {"alvo": me, "dia": sw._dia, "motivo": " por uma afronta"}
	sw.end_now()
	var betrayed := false
	for k in 30:
		if tk.leader_of(amb) != me:
			break
		sw.d.sent[amb][me] = [5.0, 0.0, 5.0, 20.0, 5.0, 0.0]
		s.advance(24.0, 60 + k)
	check(tk.leader_of(amb) != me, "sem lealdade, deixou de me seguir")
	betrayed = (s.state.data.cronologia as Array).any(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "traicao" and amb in c.envolvidos and me in c.envolvidos)
	var left := (s.state.data.cronologia as Array).any(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "abandono" and amb in c.envolvidos)
	check(betrayed or left, "traiu ou abandonou (crônica)")
	# A traição em si, sem depender do sorteio: a função que o passo do dia chama.
	sw.begin_now()
	if tk.leader_of(amb) != me:
		for l in sw.d.seguidores.keys():
			(sw.d.seguidores[l] as Dictionary).erase(amb)
		sw.d.sent[amb][me] = [50.0, 0.0, 60.0, 0.0, 70.0, 0.0]
		tk.recruit(me, amb)
	check(tk.betray_leader(amb, me), "o recruta pode trair você")
	sw.end_now()
	eq(tk.leader_of(amb), enemy, "passou para o lado de quem jurou vingança contra você")
	check((s.state.data.cronologia as Array).any(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "traicao" and amb in c.envolvidos and me in c.envolvidos and enemy in c.envolvidos and not str(c.texto).contains("{")), "está na crônica, com o nome dos três")
	check(sw.memories(me).any(func(m: Array) -> bool: return str(m[1]) == amb and SocialWeb.memory_fact(m) == "traiu"), "e na memória de quem foi traído")
	# Sem inimigo e sem segredo, não há como trair: só vai embora.
	sw.begin_now()
	sw.d.juras.erase(enemy)
	var plain := str(folk[2])
	sw.d.sent[plain] = {me: [50.0, 0.0, 60.0, 0.0, 70.0, 0.0]}
	tk.recruit(me, plain)
	for k2 in sw.d.lacos.keys():
		if me in str(k2).split("|"):
			sw.d.lacos.erase(k2)
	check(not tk.betray_leader(plain, me), "sem inimigo nem segredo, não há traição possível")
	eq(tk.leader_of(plain), me, "e nada muda")
	# NPC não recruta além de 3 seguidores.
	var lead := amb
	for l in sw.d.seguidores.keys():
		(sw.d.seguidores[l] as Dictionary).erase(amb)
	sw.d.juras[lead] = {"alvo": me, "dia": sw._dia, "motivo": ""}
	var cands: Array = folk.slice(3, 8)
	for c in cands:
		sw.d.sent[c] = {lead: [50.0, 0.0, 70.0, 0.0, 60.0, 0.0]}
		sw.d.sent[lead][c] = [30.0, 0.0, 40.0, 0.0, 0.0, 0.0]
	var want := func() -> int: return sw.desires(lead).filter(func(o: Dictionary) -> bool: return str(o.tipo) == "recrutar").size()
	check(int(want.call()) >= 1, "o ambicioso com uma jura quer recrutar aliados (%d)" % int(want.call()))
	for i in 3:
		tk.recruit(lead, str(cands[i]))
	eq(int(want.call()), 0, "com 3 seguidores, não quer mais")
	sw.end_now()
	reg.delete_def(s.universe_id, true)
	wipe(ROOT)


func test_aproximar_acontece_e_rumor_distorce_no_fluxo_real() -> void:
	wipe(ROOT)
	var reg := make_registry("vr_fluxo")
	ForjaUUID.set_test_seed(27)
	var s := _vila(reg)
	var r0 := str(s.regions()[0].id)
	var r1 := str(s.regions()[1].id)
	SocialWeb.populate(s, r0, 30, 27)
	SocialWeb.populate(s, r1, 12, 28)
	var sw := s.social()
	# Aproximar-se passa do limiar para quem é sociável.
	sw.begin_now()
	var folk: Array = s.instances_in(r0)
	var found := false
	for a in folk:
		if float(sw.traits(str(a)).soc) >= 0.6 and not found:
			var b := str(folk[0]) if str(folk[0]) != str(a) else str(folk[1])
			sw.d.sent[a] = {b: [40.0, 0.0, 30.0, 0.0, 0.0, 0.0]}
			var ds: Array = sw.desires(str(a)).filter(func(o: Dictionary) -> bool: return str(o.tipo) == "aproximar")
			check(not ds.is_empty() and float(ds[0].u) >= 0.35, "aproximar-se passa do limiar de agir (%.2f ≥ 0,35)" % (float(ds[0].u) if not ds.is_empty() else 0.0))
			found = true
	check(found, "há alguém sociável")
	for i in 12:
		sw.rumor("duelo", "%s venceu %s num duelo" % [sw.nome(str(folk[i])), sw.nome(str(folk[i + 12]))], [str(folk[i]), str(folk[i + 12])], r0)
	sw.end_now()
	s.loaded_region = ""
	for m in 6:
		s.advance(24.0 * 30.0, 80 + m)
	var approached := 0
	for k in sw.d.ultimos:
		if str(k).begins_with("aproximou|"):
			approached += 1
	check(approached >= 1, "em 6 meses alguém se aproximou de quem gosta (%d pessoas)" % approached)
	# Distorção no caminho real (sem forçar versão): boca a boca e entre regiões.
	var twisted := 0
	var believers := 0
	var kinds := {}
	for r in sw.d.rumores:
		if (r.get("versoes", []) as Array).size() > 1:
			twisted += 1
			for v in (r.versoes as Array).slice(1):
				kinds[str(v.get("como", "?"))] = true
		for who in r.get("versao_de", {}):
			if int(r.versao_de[who]) > 0:
				believers += 1
	print("    rumores com versão torta: %d • pessoas com versão torta: %d • tipos: %s" % [twisted, believers, kinds.keys()])
	check(twisted >= 1, "pelo menos um rumor ganhou versão torta no boca a boca ou na viagem (%d)" % twisted)
	check(believers >= 1, "e há quem acredite na versão torta (%d)" % believers)
	check((s.state.data.cronologia as Array).any(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "rumor"), "rumor chegou a outra região")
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


## Ao vivo: o recruta de OUTRA equipe passa para a sua, a equipe de origem fica gravada e volta
## quando ele sai; no meio da luta não se conversa; e quem segue você viaja junto.
func test_ao_vivo_equipe_luta_e_viagem() -> void:
	wipe(ROOT)
	var reg := make_registry("vr_vivo")
	UniverseWorld.ensure_planet(U, ROOT)
	ForjaUUID.set_test_seed(28)
	var s := UniverseSession.open(reg, U, ROOT)
	var me := s.add_instance("base:entidade.aprendiz", "varn", Vector3(0, 0, 0))
	var ally := s.add_instance("base:entidade.aprendiz", "varn", Vector3(4, 0, 0))
	var foe := s.add_instance("base:entidade.aprendiz", "varn", Vector3(-5, 0, 0))
	s.to_world(me, PlanetMath.of(s.region_planet("varn").dir))
	var g := _enter(s, reg, me)
	var uw: UniverseWorld = g.uw
	var w: SimWorld = g.w
	var p: EntityState = g.p
	_run(uw, w, p, 1.5)
	var ae := uw.live_entity(ally)
	var fe := uw.live_entity(foe)
	check(ae != null and fe != null, "os dois estão de corpo inteiro")
	if ae == null or fe == null:
		return
	var sw := s.social()
	# Outra equipe, em paz com a sua: dá para conversar e recrutar.
	ae.team = 3
	w.team_rel["%d|3" % mini(p.team, 3)] = "neutro"
	sw.d.sent[ally] = {me: [55.0, 0.0, 60.0, 0.0, 30.0, 0.0]}
	check(bool(uw.talk_begin(ally).ok), "conversa aberta com alguém de outra equipe (em paz)")
	eq(str(uw.talk_say("recrutar").resultado), "sim", "recrutado")
	uw.talk_end()
	check(ae.team == p.team and ae.team != 3, "o recruta mudou para a sua equipe (era 3, agora %d)" % ae.team)
	eq(int(sw.d.seguidores[me][ally].get("equipe_antes", -1)), 3, "a equipe de origem fica gravada no universo")
	# Inimigo de pé por perto: no meio da luta não se conversa.
	fe.team = 7
	fe.position = p.position + Vector3(3, 0, 0)
	check(w.hostile(fe.team, p.team), "há um inimigo ao lado")
	check(not uw.can_talk(foe).is_empty(), "com o inimigo, no meio da luta, não dá para conversar: %s" % uw.can_talk(foe))
	fe.team = p.team
	# Salvar, o recruta sai fora da tela: volta à equipe de origem.
	eq(uw.save_all(), OK, "universo salvo")
	check(int(s.instances()[ally].get("equipe", -1)) == p.team, "gravado na sua equipe enquanto segue")
	sw.begin_now()
	sw.talk.leave(me, ally, "abandono", " — teste")
	sw.end_now()
	eq(int(s.instances()[ally].get("equipe", -1)), 3, "ao deixar de seguir (fora da tela), a ficha volta à equipe 3")
	_run(uw, w, p, 1.0)
	check(not ae.memory.has("segue_uid") and ae.team == 3, "e o corpo também")
	# Viagem: quem segue você vai junto para a região de destino.
	sw.begin_now()
	sw.d.sent[ally] = {me: [55.0, 0.0, 60.0, 0.0, 30.0, 0.0]}
	check(bool(sw.talk.recruit(me, ally).ok), "recrutado de novo")
	sw.end_now()
	_run(uw, w, p, 1.0)
	var r := uw.go_to("bosque_antigo", p.position, s.planet, "inst:" + me, true)
	check(bool(r.get("ok", false)), "viajei para o Bosque Antigo")
	eq(str(s.instances()[ally].get("regiao", "")), "bosque_antigo", "o recruta veio junto")
	eq(str(s.instances()[foe].get("regiao", "")), "varn", "quem não segue ficou")
	(w as SimWorld).dispose()
	wipe(ROOT)


## Conferência final da Etapa 4 (N1 a N5, M01, M26, M27).
func test_traicao_de_lado_dura_e_distorcao_por_cada_caminho() -> void:
	wipe(ROOT)
	var reg := make_registry("vr_final")
	ForjaUUID.set_test_seed(29)
	var s := _vila(reg)
	var r0 := str(s.regions()[0].id)
	var r1 := str(s.regions()[1].id)
	SocialWeb.populate(s, r0, 20, 29)
	SocialWeb.populate(s, r1, 10, 30)
	var me := s.add_instance("base:entidade.cacadora_cinza", r0)
	s.set_player(me)
	var sw := s.social()
	var tk := sw.talk
	s.loaded_region = ""
	s.advance(1.0, 1)
	sw.begin_now()
	var folk: Array = s.instances_in(r0).filter(func(i: String) -> bool: return i != me and sw.can_fight(i))
	var who := str(folk[0])
	var enemy := str(folk[1])
	var npc_lead := str(folk[2])
	var other := str(folk[3])
	# M01: a função recusa quem já segue outro.
	sw.d.sent[who] = {me: [50.0, 0.0, 60.0, 0.0, 70.0, 0.0]}
	check(bool(tk.recruit(me, who).ok), "recrutado")
	check(not bool(tk.recruit(npc_lead, who).ok), "quem já segue alguém não é recrutado por outro (na função, não só na conversa)")
	eq(tk.leader_of(who), me, "continua comigo")
	check(not tk.oath_of(who).is_empty(), "e jurou lealdade (admiração alta)")
	sw.d.seguidores[me][who].equipe_antes = 3
	s.instances()[who].equipe = 0
	sw.d.juras[enemy] = {"alvo": me, "dia": sw._dia, "motivo": "", "origem": "", "ultima": sw._dia}
	check(tk.betray_leader(who, me), "trai e passa para o lado do meu inimigo")
	sw.end_now()
	eq(tk.leader_of(who), enemy, "agora segue o inimigo")
	check(tk.oath_of(who).is_empty() and (s.state.data.cronologia as Array).any(func(c: Dictionary) -> bool: return str(c.tipo) == "juramento_quebrado" and who in c.envolvidos), "o juramento quebrado está na crônica")
	eq(int(s.instances()[who].get("equipe", -1)), 3, "e a ficha voltou à equipe de origem")
	eq((s.state.data.cronologia as Array).filter(func(c: Dictionary) -> bool: return str(c.tipo) == "abandono" and who in c.envolvidos).size(), 0, "sem linha de 'abandono' (foi traição)")
	for k in 20:
		s.advance(24.0, 70 + k)
	eq(tk.leader_of(who), enemy, "vinte dias depois, continua do lado que escolheu (a troca de lado dura)")
	# N4: ninguém passa a ME seguir sozinho.
	sw.begin_now()
	sw.d.sent[other] = {npc_lead: [50.0, 0.0, 60.0, 0.0, 50.0, 0.0]}
	check(bool(tk.recruit(npc_lead, other).ok), "um NPC tem um seguidor")
	sw.d.juras.erase(enemy)
	sw.d.juras[me] = {"alvo": npc_lead, "dia": sw._dia, "motivo": "", "origem": "", "ultima": sw._dia}
	for k2 in sw.d.lacos.keys():
		if npc_lead in str(k2).split("|"):
			sw.d.lacos.erase(k2)
	var betr := tk.betray_leader(other, npc_lead)
	check(tk.leader_of(other) != me, "quem trai um NPC não vira meu seguidor sem eu chamar (traiu: %s)" % str(betr))
	# N5: no limite de promessas, a conversa não oferece mais nenhuma.
	var a := str(folk[4])
	sw.d.sent[a] = {me: [40.0, 0.0, 40.0, 0.0, 0.0, 0.0], enemy: [0.0, 0.0, 10.0, 60.0, 0.0, 0.0]}
	tk.say(me, a, "prometer", "voltar")
	tk.say(me, a, "prometer", "proteger")
	tk.say(me, a, "prometer", "vingar|" + enemy)
	var po: Dictionary = tk.options(me, a).filter(func(o: Dictionary) -> bool: return str(o.id) == "prometer")[0]
	check((po.escolhas as Array).is_empty() and str(po.motivo).contains("3 promessas"), "com 3 promessas abertas, prometer fica apagado com o motivo")
	var over := tk.say(me, a, "prometer", "voltar")
	check(not str(over.get("fala", "x")).contains(": .") and not str(over.get("fala", "")).contains("{"), "e a fala não sai em branco: %s" % over.get("fala", ""))
	# Cortejar quem mal conhece você: é não, sem sorteio.
	var st := str(folk[5])
	sw.d.idade[st] = 25.0
	sw.d.idade[me] = 26.0
	sw.d.sent[st] = {me: [0.0, 0.0, 30.0, 0.0, 0.0, 0.0]}
	if sw.romance_ok(me, st):
		eq(str(tk.say(me, st, "cortejar").resultado), "nao", "desconhecido não aceita corte")
		eq(sw.bond(me, st), "", "nenhum namoro por insistência")
	sw.end_now()
	# M26 e M27: cada caminho de distorção, sozinho.
	for path in ["pessoa", "regiao"]:
		ForjaUUID.set_test_seed(31 if path == "pessoa" else 32)
		var s2 := _vila(reg, "Vila " + path)
		var a0 := str(s2.regions()[0].id)
		SocialWeb.populate(s2, a0, 16, 31)
		SocialWeb.populate(s2, str(s2.regions()[1].id), 10, 32)
		var sw2 := s2.social()
		var dist: Dictionary = sw2.cfg.distorcao
		var keep := dist.duplicate(true)
		dist.chance_pessoa = 1.0 if path == "pessoa" else 0.0
		dist.chance_regiao = 1.0 if path == "regiao" else 0.0
		sw2.set_rule("fios_por_regiao", 0)
		s2.loaded_region = ""
		s2.advance(1.0, 1)
		sw2.begin_now()
		var f2: Array = s2.instances_in(a0).filter(func(i: String) -> bool: return sw2.can_fight(i))
		for i in 6:
			sw2.rumor("duelo", "%s venceu %s num duelo" % [sw2.nome(str(f2[i])), sw2.nome(str(f2[i + 6]))], [str(f2[i]), str(f2[i + 6])], a0)
			sw2.rumor("traicao", "%s traiu %s" % [sw2.nome(str(f2[i + 6])), sw2.nome(str(f2[i]))], [str(f2[i + 6]), str(f2[i])], a0)
		sw2.end_now()
		for m in 4:
			s2.advance(24.0 * 30.0, 90 + m)
		var by_mouth := 0
		var by_road := 0
		for r in sw2.d.rumores:
			for who2 in r.get("versao_de", {}):
				if int(r.versao_de[who2]) > 0 and str(s2.instances().get(who2, {}).get("regiao", "")) == a0:
					by_mouth += 1
			for rg in r.get("versao_regiao", {}):
				if int(r.versao_regiao[rg]) > 0 and str(rg) != a0:
					by_road += 1
		if path == "pessoa":
			check(by_mouth >= 1, "só boca a boca ligado: há versões tortas na própria cidade (%d)" % by_mouth)
			eq(by_road, 0, "e nenhuma nasceu na viagem")
		else:
			check(by_road >= 1, "só a viagem ligada: o rumor chegou torto a outra região (%d)" % by_road)
		sw2.cfg.distorcao = keep
		for kk in keep:
			dist[kk] = keep[kk]
		reg.delete_def(s2.universe_id, true)
	reg.delete_def(s.universe_id, true)
	wipe(ROOT)
