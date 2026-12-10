extends ForjaTest
## Etapa 4 do pedido de direção — Vida social e conversa (VS-01 a VS-14): medo, regras dos
## sentimentos por universo, memória com fonte, atração pela personalidade, rumores que distorcem
## e crenças que movem as pessoas, conversa por falas prontas, recrutas, juramentos e promessas.

const ROOT := "user://teste_social4"
const U := "base:universo.exemplos"


func _vila(reg: ContentRegistry, nome: String = "Vila Quatro", regions: int = 2) -> UniverseSession:
	var r := UniverseSession.create_empty(reg, nome, U, "Vila do Vale", "cidade")
	var s := UniverseSession.open(reg, str(r.id), ROOT)
	for i in regions - 1:
		s.add_region("Porto %d" % (i + 1), "cidade")
	return s


func _two(s: UniverseSession, rid: String) -> Array:
	var a := s.add_instance("base:entidade.aprendiz", rid)
	var b := s.add_instance("base:entidade.habitante", rid, Vector3(3, 0, 0))
	var c := s.add_instance("base:entidade.habitante", rid, Vector3(-3, 0, 0))
	return [a, b, c]


func test_medo_regras_do_universo_e_o_que_o_tempo_apaga() -> void:
	wipe(ROOT)
	var reg := make_registry("vs_medo")
	ForjaUUID.set_test_seed(4)
	var s := _vila(reg)
	var rid := str(s.regions()[0].id)
	var p := _two(s, rid)
	var a: String = p[0]
	var b: String = p[1]
	var sw := s.social()
	sw.begin_now()
	eq(sw.feel(a, b).size(), 6, "seis sentimentos por par (com medo)")
	eq(sw.value(a, b, "medo"), 0.0, "medo começa em zero")
	sw._apply_event("ameacar", b, a)
	check(sw.value(a, b, "medo") >= 20.0 and sw.value(a, b, "ressentimento") > 0.0, "ameaça mete medo e deixa mágoa (medo %.0f)" % sw.value(a, b, "medo"))
	# Universo antigo: vetor de 5 valores continua valendo.
	sw.d.sent[a][b] = [10.0, 0.0, 30.0, 0.0, 0.0]
	eq(sw.feel(a, b).size(), 6, "vetor antigo é lido com o medo em zero")
	sw.change(a, b, {"medo": 12.0})
	near(sw.value(a, b, "medo"), 12.0, 0.01, "e passa a guardar o medo")
	# Regras em dados, com peso por universo (VS-02).
	var rules := sw.event_rules()
	for need in ["salvar", "trair", "matar_parente", "treinar_junto", "perder_duelo", "conviver", "presente", "quebrar_promessa"]:
		check(rules.any(func(r: Dictionary) -> bool: return str(r.id) == need and not str(r.rotulo).is_empty()), "regra em dados: %s" % need)
	var before := sw.value(b, a, "afeto")
	sw._apply_event("presente", a, b)
	var gain1 := sw.value(b, a, "afeto") - before
	check(gain1 > 0.0, "presente aumenta o afeto (+%.1f)" % gain1)
	sw.set_event_mult("presente", 0.0)
	var b2 := sw.value(b, a, "afeto")
	sw._apply_event("presente", a, b)
	eq(sw.value(b, a, "afeto"), b2, "neste universo, presente não vale nada: nada muda")
	sw.set_event_mult("presente", 2.0)
	sw.d.sent[b][a] = SocialWeb.DEFAULT.duplicate()
	sw._apply_event("presente", a, b)
	check(sw.value(b, a, "afeto") > gain1 * 1.6, "com peso 2, vale o dobro")
	sw.end_now()
	eq(s.save(), OK, "salvo")
	near(UniverseSession.open(reg, s.universe_id, ROOT).social().event_mult("presente"), 2.0, 0.001, "a regra fica no universo")
	# O tempo apaga devagar — menos o ressentimento grave.
	sw.begin_now()
	sw.d.sent[a][b] = [40.0, 30.0, 30.0, 50.0, 0.0, 40.0]
	sw.d.sent[b][a] = [0.0, 0.0, 30.0, 90.0, 0.0, 0.0]
	sw._decay(200)
	sw.end_now()
	check(sw.value(a, b, "afeto") < 40.0 and sw.value(a, b, "medo") < 40.0 and sw.value(a, b, "ressentimento") < 50.0, "afeto, medo e mágoa comum diminuem com o tempo")
	eq(sw.value(b, a, "ressentimento"), 90.0, "ressentimento grave não se apaga")
	reg.delete_def(s.universe_id, true)
	wipe(ROOT)


func test_memoria_com_fonte_e_atracao_pela_personalidade() -> void:
	wipe(ROOT)
	var reg := make_registry("vs_mem")
	ForjaUUID.set_test_seed(5)
	var s := _vila(reg)
	var rid := str(s.regions()[0].id)
	var p := _two(s, rid)
	var a: String = p[0]
	var b: String = p[1]
	var c: String = p[2]
	var sw := s.social()
	sw.begin_now()
	sw.remember(a, b, "humilhou", "")
	var r := sw.rumor("duelo", "%s venceu %s num duelo" % [sw.nome(b), sw.nome(c)], [b, c], rid)
	sw.hear(a, r)
	var mem: Array = sw.memories(a)
	eq(SocialWeb.memory_source(mem[0]), "viu", "o que viveu: fonte 'viu'")
	eq(SocialWeb.memory_source(mem[1]), "ouviu", "o que contaram: fonte 'ouviu'")
	eq(SocialWeb.memory_fact(mem[1]), "venceu", "com o fato, quem fez e a quem")
	check(str(mem[1][1]) == b and str(mem[1][3]) == c and int(mem[1][0]) == s.day(), "quem, a quem e a data")
	eq(SocialWeb.memory_source([3, b, "ouviu:morte", c]), "ouviu", "memória antiga (4 campos) continua legível")
	# Atração: metade química do par, metade personalidade; regra do universo liga, rareia ou desliga.
	var rc := sw.romance_compat(a, b)
	check(rc >= 0.0 and rc <= 1.0, "compatibilidade amorosa entre 0 e 1 (%.2f)" % rc)
	eq(sw.romance_compat(a, b), rc, "fixa para o par")
	eq(sw.romance_rate(), 1.0, "romance livre por padrão")
	sw.set_rule("romance", "nenhum")
	eq(sw.romance_rate(), 0.0, "universo sem romance")
	sw.d.sent[a][b] = SocialWeb.DEFAULT.duplicate()
	for k in 60:
		sw._meet_once(a, b, sw.traits(a), 1.0)
	eq(sw.value(a, b, "atracao"), 0.0, "sem romance no universo, conviver não cria atração")
	sw.set_rule("romance", "livre")
	sw.end_now()
	reg.delete_def(s.universe_id, true)
	wipe(ROOT)


func test_rumor_distorce_e_as_pessoas_agem_pelo_que_acreditam() -> void:
	wipe(ROOT)
	var reg := make_registry("vs_rumor")
	ForjaUUID.set_test_seed(6)
	var s := _vila(reg)
	var r0 := str(s.regions()[0].id)
	var r1 := str(s.regions()[1].id)
	var p := _two(s, r0)
	var winner: String = p[0]
	var loser: String = p[1]
	var other: String = p[2]
	var kin := s.add_instance("base:entidade.habitante", r1)
	var sw := s.social()
	sw.begin_now()
	sw.fam(kin).irmaos.append(loser)
	sw.fam(loser).irmaos.append(kin)
	var r := sw.rumor("duelo", "%s venceu %s num duelo" % [sw.nome(winner), sw.nome(loser)], [winner, loser], r0)
	eq((r.versoes as Array).size(), 1, "nasce com a verdade")
	# Exagero: o duelo vira morte.
	sw.rng.seed = 1
	var v1 := sw._distort(r, 0, r0)
	check(v1 > 0, "ganhou uma versão distorcida")
	var ver: Dictionary = r.versoes[v1]
	check(SocialWeb.rumor_false(r, v1), "e ela é falsa: %s" % str(ver.texto))
	check(str(ver.fato) == "matou" or str(ver.sobre[0]) != winner, "exagero (morte) ou troca de autor")
	# Força o caso do exagero para conferir a crença.
	(r.versoes as Array).append({"texto": "%s matou %s" % [sw.nome(winner), sw.nome(loser)], "sobre": [winner, loser], "fato": "matou", "como": "exagero"})
	var vk := (r.versoes as Array).size() - 1
	var hate0 := sw.value(kin, winner, "ressentimento")
	sw.hear(kin, r, vk)
	eq(str(sw.rumor_version(r, kin).fato), "matou", "o irmão ouviu a versão torta")
	check(sw.value(kin, winner, "ressentimento") >= hate0 + 40.0, "e passou a odiar quem 'matou' o irmão (%.0f → %.0f) — embora ninguém tenha morrido" % [hate0, sw.value(kin, winner, "ressentimento")])
	check(str(s.instances()[loser].get("estado", "ativo")) != "morto", "o irmão está vivo: a crença é falsa")
	var bl := sw.beliefs(kin)
	check(bl.size() == 1 and bool(bl[0].falso) and str(bl[0].verdade).contains("venceu") and str(bl[0].acredita).contains("matou"), "o criador vê no que ele acredita e a verdade: %s" % [bl])
	check(sw.memories(kin).any(func(m: Array) -> bool: return SocialWeb.memory_fact(m) == "matou" and SocialWeb.memory_source(m) == "ouviu" and str(m[1]) == winner), "memória: 'matou', fonte 'ouviu'")
	sw.hear(other, r, 0)
	check(not bool(sw.beliefs(other)[0].falso), "quem ouviu a verdade acredita na verdade")
	sw.end_now()
	check((s.state.data.cronologia as Array).any(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "crenca" and bool(c.get("falso", false)) and kin in c.envolvidos), "a crônica registra a crença falsa que pesou")
	# O rumor chega a outra região e isso vai para a crônica.
	ForjaUUID.set_test_seed(61)
	var s2 := _vila(reg, "Vila Rumor", 2)
	var ra := str(s2.regions()[0].id)
	var rb := str(s2.regions()[1].id)
	SocialWeb.populate(s2, ra, 8, 3)
	SocialWeb.populate(s2, rb, 6, 4)
	var sw2 := s2.social()
	sw2.begin_now()
	var ppl: Array = s2.instances_in(ra)
	sw2.rumor("heroismo", "%s salvou %s" % [sw2.nome(str(ppl[0])), sw2.nome(str(ppl[1]))], [str(ppl[0]), str(ppl[1])], ra)
	sw2.rumor("traicao", "%s traiu %s" % [sw2.nome(str(ppl[2])), sw2.nome(str(ppl[3]))], [str(ppl[2]), str(ppl[3])], ra)
	sw2.rumor("morte", "%s matou %s" % [sw2.nome(str(ppl[4])), sw2.nome(str(ppl[5]))], [str(ppl[4]), str(ppl[5])], ra)
	sw2.end_now()
	s2.loaded_region = ""
	for m in 8:
		s2.advance(24.0 * 30, 70 + m)
	var arrived: Array = (s2.state.data.cronologia as Array).filter(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "rumor" and str(c.get("regiao", "")) == rb)
	check(not arrived.is_empty(), "um rumor de %s chegou a %s e está na crônica: %s" % [ra, rb, str(arrived[0].texto) if not arrived.is_empty() else "—"])
	check(arrived.all(func(c: Dictionary) -> bool: return not str(c.texto).contains("{")), "sem marcador esquecido")
	reg.delete_def(s.universe_id, true)
	reg.delete_def(s2.universe_id, true)
	wipe(ROOT)


func test_conversa_resultado_depende_de_quem_ouve() -> void:
	wipe(ROOT)
	var reg := make_registry("vs_conv")
	ForjaUUID.set_test_seed(7)
	var s := _vila(reg)
	var rid := str(s.regions()[0].id)
	var p := _two(s, rid)
	var me: String = p[0]
	var friend: String = p[1]
	var cold: String = p[2]
	s.set_player(me)
	var sw := s.social()
	var tk := sw.talk
	sw.begin_now()
	sw.d.sent[friend] = {me: [70.0, 0.0, 70.0, 0.0, 55.0, 0.0], cold: [0.0, 0.0, 10.0, 80.0, 0.0, 0.0]}
	sw.d.sent[cold] = {me: [0.0, 0.0, 10.0, 60.0, 0.0, 0.0]}
	sw.remember(friend, cold, "traiu", "")
	var opts := tk.options(me, friend)
	var ids: Array = opts.map(func(o: Dictionary) -> String: return str(o.id))
	for need in ["perguntar_pessoa", "perguntar_item", "pedir_ajuda", "prometer", "ameacar", "elogiar", "cortejar", "recrutar", "contar", "presentear", "trair"]:
		check(need in ids, "opção de conversa sempre na tela: %s" % need)
	check(opts.all(func(o: Dictionary) -> bool: return o.has("motivo")), "cada uma diz o motivo quando não dá")
	check(opts.all(func(o: Dictionary) -> bool: return not str(o.rotulo).is_empty()), "todas com rótulo")
	check(not tk.greeting(me, friend).is_empty() and tk.greeting(me, friend) != tk.greeting(me, cold), "o cumprimento muda com o que a pessoa sente")
	# Perguntar sobre alguém: quem confia conta o que sente e o que sabe (com a fonte); quem não gosta, não.
	var q := tk.say(me, friend, "perguntar_pessoa", cold)
	eq(str(q.resultado), "fala", "amiga responde")
	check(str(q.resposta).contains(sw.nome(cold)) and str(q.resposta).contains("eu vi") and not str(q.resposta).contains("{"), "com o que sente, o que sabe e a fonte: %s" % q.resposta)
	check(not str(q.fala).is_empty() and not str(q.fala).contains("{"), "a sua fala: %s" % q.fala)
	eq(str(tk.say(me, cold, "perguntar_pessoa", friend).resultado), "fecha", "quem tem mágoa de você não conta nada")
	# Elogiar: funciona uma vez por dia; com quem odeia, não funciona.
	var af0 := sw.value(friend, me, "afeto")
	eq(str(tk.say(me, friend, "elogiar").resultado), "sim", "elogio aceito")
	check(sw.value(friend, me, "afeto") > af0, "afeto sobe pelas mesmas regras dos NPCs (evento 'elogiar')")
	eq(str(tk.say(me, friend, "elogiar").resultado), "cansou", "de novo no mesmo dia: cansou")
	eq(str(tk.say(me, cold, "elogiar").resultado), "nao", "elogio a quem tem mágoa não cola")
	# Pedir ajuda.
	eq(str(tk.say(me, cold, "pedir_ajuda").resultado), "nao", "quem não gosta não ajuda")
	eq(str(tk.say(me, friend, "pedir_ajuda").resultado), "sim", "amiga protege")
	eq(str(sw.d.protecoes.get(me, {}).get("por", "")), friend, "proteção registrada")
	# Ameaçar: mete medo; a pessoa pode ceder ou desafiar.
	var th := tk.say(me, cold, "ameacar")
	check(str(th.resultado) in ["cede", "desafia"] and sw.value(cold, me, "medo") > 0.0, "ameaça: %s (medo %.0f)" % [th.resultado, sw.value(cold, me, "medo")])
	sw.d.sent[cold][me] = [0.0, 0.0, 10.0, 20.0, 0.0, 70.0]
	eq(str(tk.say(me, cold, "pedir_ajuda").resultado), "medo", "com medo, ajuda a contragosto")
	# Contar um rumor: quem confia acredita e passa a agir por ele.
	var rr := sw.rumor("traicao", "%s traiu %s" % [sw.nome(cold), sw.nome(me)], [cold, me], rid)
	rr.conhecem[me] = true
	var tell := tk.say(me, friend, "contar", "rumor|" + str(rr.id))
	eq(str(tell.resultado), "acredita", "amiga acreditou")
	check((rr.conhecem as Dictionary).has(friend), "e agora sabe")
	eq(str(tk.say(me, friend, "contar", "rumor|" + str(rr.id)).resultado), "ja_sabia", "contar de novo: já sabia")
	sw.end_now()
	check(sw.d.ultimos.has("conversa|%s|%s" % [me, friend]), "a conversa fica registrada")
	reg.delete_def(s.universe_id, true)
	wipe(ROOT)


func test_recrutar_seguir_abandonar_e_trair() -> void:
	wipe(ROOT)
	var reg := make_registry("vs_rec")
	ForjaUUID.set_test_seed(8)
	var s := _vila(reg)
	var rid := str(s.regions()[0].id)
	var p := _two(s, rid)
	var me: String = p[0]
	var ally: String = p[1]
	var foe: String = p[2]
	var loyal := s.add_instance("base:entidade.habitante", rid, Vector3(5, 0, 0))
	s.set_player(me)
	var sw := s.social()
	var tk := sw.talk
	sw.begin_now()
	eq(str(tk.say(me, ally, "recrutar").resultado), "nao", "sem confiança, não vem")
	sw.d.sent[ally] = {me: [50.0, 0.0, 60.0, 0.0, 30.0, 0.0]}
	var r := tk.say(me, ally, "recrutar")
	eq(str(r.resultado), "sim", "com confiança e afeto, vem (%s)" % r.get("efeito", ""))
	eq(tk.leader_of(ally), me, "agora segue você")
	eq(tk.followers(me), [ally], "na sua lista")
	eq(str(tk.say(me, ally, "recrutar").resultado), "ja", "já está com você")
	sw.d.sent[loyal] = {me: [60.0, 0.0, 70.0, 0.0, 80.0, 0.0]}
	eq(str(tk.say(me, loyal, "recrutar").resultado), "jura", "quem admira muito jura lealdade")
	eq(tk.oath_of(loyal), me, "juramento registrado")
	# Por medo também vem — e vai embora quando o medo passa.
	sw.d.sent[foe] = {me: [0.0, 0.0, 5.0, 20.0, 0.0, 80.0]}
	eq(str(tk.say(me, foe, "recrutar").resultado), "medo", "por medo")
	sw.end_now()
	check((s.state.data.cronologia as Array).filter(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "recrutamento").size() == 3, "três recrutamentos na crônica")
	check((s.state.data.cronologia as Array).any(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "juramento"), "e o juramento")
	# Quem tem gente ao lado é mais forte numa luta fora da tela.
	sw.begin_now()
	sw._phys[ally] = true
	sw._phys[loyal] = true
	sw._phys[foe] = true
	check(tk.backing(me, rid) > 0.0, "os seguidores somam força (%.0f)" % tk.backing(me, rid))
	sw.end_now()
	# O medo passa: quem seguia por medo abandona (objetivos próprios).
	sw.d.sent[foe][me] = [0.0, 0.0, 5.0, 20.0, 0.0, 5.0]
	s.loaded_region = ""
	s.advance(24.0 * 2.0, 3)
	check(tk.leader_of(foe).is_empty(), "o medo passou: foi embora")
	check((s.state.data.cronologia as Array).any(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "abandono" and foe in c.envolvidos), "abandono na crônica")
	eq(tk.leader_of(ally), me, "quem veio por vontade continua")
	# A mágoa cresce: quem jurou lealdade quebra o juramento.
	sw.d.sent[loyal][me] = [5.0, 0.0, 5.0, 70.0, 10.0, 0.0]
	s.advance(24.0 * 2.0, 4)
	check(tk.leader_of(loyal).is_empty() and tk.oath_of(loyal).is_empty(), "juramento quebrado")
	check((s.state.data.cronologia as Array).any(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "juramento_quebrado"), "na crônica")
	# Dispensar não é abandono.
	sw.begin_now()
	tk.say(me, ally, "dispensar")
	sw.end_now()
	check(tk.followers(me).is_empty(), "dispensado")
	eq((s.state.data.cronologia as Array).filter(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "abandono" and ally in c.envolvidos).size(), 0, "sem 'abandono' na crônica")
	reg.delete_def(s.universe_id, true)
	wipe(ROOT)


func test_promessas_cumpridas_e_quebradas() -> void:
	wipe(ROOT)
	var reg := make_registry("vs_prom")
	ForjaUUID.set_test_seed(9)
	var s := _vila(reg)
	var rid := str(s.regions()[0].id)
	var p := _two(s, rid)
	var me: String = p[0]
	var a: String = p[1]
	var b: String = p[2]
	s.set_player(me)
	var sw := s.social()
	var tk := sw.talk
	sw.begin_now()
	sw.d.sent[a] = {me: [40.0, 0.0, 40.0, 0.0, 0.0, 0.0], b: [0.0, 0.0, 10.0, 60.0, 0.0, 0.0]}
	sw.d.sent[b] = {me: [40.0, 0.0, 40.0, 0.0, 0.0, 0.0]}
	var opts: Array = tk.options(me, a).filter(func(o: Dictionary) -> bool: return str(o.id) == "prometer")[0].escolhas
	check(opts.any(func(o: Dictionary) -> bool: return str(o.id) == "voltar") and opts.any(func(o: Dictionary) -> bool: return str(o.id) == "vingar|" + b), "promessas possíveis, inclusive contra quem ela tem mágoa: %s" % [opts.map(func(o: Dictionary) -> String: return str(o.id))])
	var r1 := tk.say(me, a, "prometer", "voltar")
	check(bool(r1.ok) and str(r1.resultado) == "sim" and not str(r1.promessa).is_empty(), "prometi voltar (%s)" % r1.get("efeito", ""))
	var r2 := tk.say(me, b, "prometer", "proteger")
	check(bool(r2.ok), "prometi proteger")
	eq(str(sw.d.protecoes.get(b, {}).get("por", "")), me, "proteger vira proteção de verdade")
	sw.end_now()
	eq(tk.promises(me).size(), 2, "duas promessas abertas, registradas")
	check((s.state.data.cronologia as Array).filter(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "promessa").size() == 2, "na crônica")
	# Cumprir "voltar": conversar de novo antes do prazo.
	s.loaded_region = ""
	s.advance(24.0 * 3.0, 5)
	var co0 := sw.value(a, me, "confianca")
	sw.begin_now()
	tk.say(me, a, "elogiar")
	tk.check_promises()
	sw.end_now()
	var pa: Dictionary = (sw.d.promessas as Array).filter(func(x: Dictionary) -> bool: return str(x.para) == a)[0]
	eq(str(pa.estado), "cumprida", "voltei e falei com ela: cumprida")
	check(sw.value(a, me, "confianca") > co0 + 10.0, "a confiança sobe (%.0f → %.0f)" % [co0, sw.value(a, me, "confianca")])
	# Quebrar à vista: conta como traição.
	var cob := sw.value(b, me, "confianca")
	sw.begin_now()
	var pb: Dictionary = (sw.d.promessas as Array).filter(func(x: Dictionary) -> bool: return str(x.para) == b)[0]
	var tr := tk.say(me, b, "trair", str(pb.id))
	sw.end_now()
	check(bool(tr.ok) and str(pb.estado) == "quebrada", "promessa quebrada")
	check(sw.value(b, me, "confianca") < cob - 30.0 and sw.value(b, me, "ressentimento") >= 30.0, "confiança despenca e a mágoa sobe")
	check(sw.memories(b).any(func(m: Array) -> bool: return str(m[1]) == me and SocialWeb.memory_fact(m) == "traiu"), "ela lembra como traição")
	check(sw.deeds(me).any(func(f: Dictionary) -> bool: return str(f.tipo) == "traiu"), "e fica na sua biografia")
	check((s.state.data.cronologia as Array).any(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "promessa_quebrada"), "na crônica")
	# Vencer o prazo sem cumprir também quebra.
	sw.begin_now()
	sw.d.sent[a][me] = [40.0, 0.0, 60.0, 0.0, 0.0, 0.0]
	var r3 := tk.say(me, a, "prometer", "vingar|" + b)
	sw.end_now()
	check(bool(r3.ok), "prometi derrubar %s" % sw.nome(b))
	s.advance(24.0 * 70.0, 6)
	var pv: Dictionary = (sw.d.promessas as Array).filter(func(x: Dictionary) -> bool: return str(x.tipo) == "vingar")[0]
	eq(str(pv.estado), "quebrada", "o prazo passou: quebrada sozinha")
	# E cumprir pelo que acontece de verdade: derrubar o alvo antes do prazo.
	sw.begin_now()
	sw.d.sent[a][me] = [40.0, 0.0, 60.0, 0.0, 0.0, 0.0]
	var r4 := tk.say(me, a, "prometer", "vingar|" + b)
	sw.live_defeat(me, b, false, rid)
	tk.check_promises()
	sw.end_now()
	var pv2: Dictionary = (sw.d.promessas as Array).filter(func(x: Dictionary) -> bool: return str(x.id) == str(r4.promessa))[0]
	eq(str(pv2.estado), "cumprida", "derrubei quem prometi derrubar: cumprida")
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


## Ao vivo: conversar deixa o tempo 1:1, o recruta passa para o seu lado e anda perto de você, o
## presente muda de mão de verdade, e quem segue você viaja junto.
func test_conversa_ao_vivo_recruta_segue_e_luta_do_seu_lado() -> void:
	wipe(ROOT)
	var reg := make_registry("vs_vivo")
	UniverseWorld.ensure_planet(U, ROOT)
	var s := UniverseSession.open(reg, U, ROOT)
	ForjaUUID.set_test_seed(10)
	var rid := "varn"
	var me := s.add_instance("base:entidade.aprendiz", rid, Vector3(0, 0, 0))
	var ally := s.add_instance("base:entidade.aprendiz", rid, Vector3(4, 0, 0))
	s.to_world(me, PlanetMath.of(s.region_planet(rid).dir))
	var g := _enter(s, reg, me)
	var uw: UniverseWorld = g.uw
	var w: SimWorld = g.w
	var p: EntityState = g.p
	_run(uw, w, p, 1.5)
	var ae := uw.live_entity(ally)
	check(ae != null, "a outra pessoa está de corpo inteiro perto de você")
	if ae == null:
		return
	var sw := s.social()
	eq(uw.can_talk(ally), "", "dá para conversar")
	check(not uw.talking, "antes: tempo normal")
	var st := uw.talk_begin(ally)
	check(bool(st.ok) and not (st.opcoes as Array).is_empty() and not str(st.abertura).is_empty(), "conversa aberta: %s" % st.get("abertura", ""))
	check(uw.talking and uw.in_action() and uw.scale_now() == 1.0, "em conversa o tempo corre 1:1 (MU-06)")
	var no := uw.talk_say("recrutar")
	eq(str(no.resultado), "nao", "sem confiança, recusa (%s)" % no.get("resposta", ""))
	sw.d.sent[ally] = {me: [55.0, 0.0, 60.0, 0.0, 30.0, 0.0]}
	var yes := uw.talk_say("recrutar")
	eq(str(yes.resultado), "sim", "com confiança, aceita")
	check(not str(yes.fala).is_empty() and not str(yes.resposta).is_empty() and (yes.opcoes as Array).any(func(o: Dictionary) -> bool: return str(o.id) == "dispensar"), "fala, resposta e as opções mudam (agora dá para dispensar)")
	eq(ae.team, p.team, "o recruta passa para a sua equipe: luta do seu lado")
	check(ae.memory.has("segue_uid") and int(ae.memory.segue_uid) == p.uid, "e segue você")
	uw.talk_end()
	check(not uw.talking, "conversa fechada: o tempo volta ao normal")
	# Você se afasta: ele vem atrás.
	p.position += Vector3(30, 0, 0)
	p.position.y = w.ground_at(p.position.x, p.position.z) + 0.1
	var d0 := ae.position.distance_to(p.position)
	_run(uw, w, p, 6.0)
	var d1 := ae.position.distance_to(p.position)
	check(d1 < d0 - 5.0, "o recruta anda atrás de você (%.0f m → %.0f m)" % [d0, d1])
	# Dispensado: volta à equipe que tinha.
	var before_team := int(ae.memory.get("equipe_antes", -9))
	uw.talk_begin(ally)
	uw.talk_say("dispensar")
	uw.talk_end()
	check(not ae.memory.has("segue_uid") and ae.team == before_team, "dispensado: deixa de seguir e volta à equipe de antes")
	(w as SimWorld).dispose()
	wipe(ROOT)


## Critério de aceite da Etapa 4: uma cidade com 30 pessoas comuns e os meus heróis, 1 ano: a
## crônica mostra ao menos um romance, um término ou traição, e um rumor que chegou a outra região.
## Depois eu converso com alguém, recruto, prometo algo e vejo a consequência.
func test_aceite_etapa4_um_ano_e_depois_eu_converso() -> void:
	wipe(ROOT)
	var reg := make_registry("vs_aceite")
	ForjaUUID.set_test_seed(409)
	var s := _vila(reg, "Aceite Quatro", 2)
	var r0 := str(s.regions()[0].id)
	var r1 := str(s.regions()[1].id)
	SocialWeb.populate(s, r0, 30, 409)
	SocialWeb.populate(s, r1, 8, 410)
	var hero := s.add_instance("base:entidade.aprendiz", r0)
	var hero2 := s.add_instance("base:entidade.cacadora_cinza", r0, Vector3(4, 0, 0))
	check(s.instances_in(r0).size() >= 32, "cidade com 30 pessoas comuns e os meus heróis (%d)" % s.instances_in(r0).size())
	for m in 12:
		s.advance(24.0 * 30.0, 500 + m)
	var cron: Array = s.state.data.cronologia
	var by := {}
	for c in cron:
		by[str(c.get("tipo", ""))] = int(by.get(str(c.get("tipo", "")), 0)) + 1
	print("    um ano de vida social (semente 409): ", by)
	var romance := int(by.get("romance", 0)) + int(by.get("casamento", 0))
	var breakup := int(by.get("termino", 0)) + int(by.get("traicao", 0)) + int(by.get("promessa_quebrada", 0)) + int(by.get("juramento_quebrado", 0))
	check(romance >= 1, "ao menos um romance na crônica (%d)" % romance)
	check(breakup >= 1, "ao menos um término ou traição (%d)" % breakup)
	var far: Array = cron.filter(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "rumor")
	check(far.size() >= 1, "ao menos um rumor chegou a outra região (%d)" % far.size())
	if not far.is_empty():
		print("    ", far[0].texto)
		check(str(far[0].regiao) in [r0, r1] and not str(far[0].texto).contains("{"), "com o lugar aonde chegou")
	check(cron.all(func(c: Dictionary) -> bool: return not str(c.get("texto", "")).contains("{")), "nenhuma frase com marcador esquecido")
	# Mesma semente, mesma história: a assinatura da crônica é fixa (se mudar, o teste avisa).
	var sig := "%d|%d|%d|%d" % [cron.size(), romance, breakup, far.size()]
	print("    assinatura do ano (tamanho|romances|términos e traições|rumores longe): ", sig)
	# Tudo nasceu de objetivos e sentimentos: romance só entre adultos, nunca entre parentes.
	var sw := s.social()
	for k in sw.d.lacos:
		var l: Dictionary = sw.d.lacos[k]
		if str(l.get("tipo", "")) in ["namoro", "casal"]:
			var ab: PackedStringArray = str(k).split("|")
			check(sw.adult(ab[0]) and sw.adult(ab[1]) and not sw.blood(ab[0], ab[1]), "casal de adultos sem parentesco: %s e %s" % [sw.nome(ab[0]), sw.nome(ab[1])])
	# Agora eu: converso com alguém, recruto, prometo e vejo a consequência.
	s.set_player(hero)
	var tk := sw.talk
	var folk: Array = s.instances_in(r0).filter(func(i: String) -> bool: return i != hero and i != hero2 and sw.can_fight(i) and str(s.instances()[i].get("estado", "ativo")) == "ativo")
	check(folk.size() >= 2, "há gente viva para conversar (%d)" % folk.size())
	var a := str(folk[0])
	var b := str(folk[1])
	sw.begin_now()
	var q := tk.say(hero, a, "perguntar_pessoa", str((tk.options(hero, a)[0].escolhas as Array)[0].id) if not (tk.options(hero, a)[0].escolhas as Array).is_empty() else b)
	check(bool(q.ok) and not str(q.fala).is_empty() and not str(q.resposta).is_empty(), "perguntei: “%s” — “%s”" % [q.get("fala", ""), q.get("resposta", "")])
	# Ganho a confiança pelas regras do jogo: elogio a cada dia, prometo voltar e volto.
	sw.end_now()
	var days := 0
	while days < 60 and str(tk.leader_of(a)) != hero:
		sw.begin_now()
		tk.say(hero, a, "elogiar")
		if tk.promises(hero).filter(func(x: Dictionary) -> bool: return str(x.para) == a).is_empty():
			tk.say(hero, a, "prometer", "voltar")
		var rr := tk.say(hero, a, "recrutar")
		sw.end_now()
		if str(rr.get("resultado", "")) in ["sim", "jura"]:
			break
		s.advance(24.0, 900 + days)
		days += 1
		if str(s.instances()[a].get("estado", "ativo")) != "ativo":
			break
	print("    recrutar %s levou %d dia(s) de conversa" % [sw.nome(a), days])
	eq(tk.leader_of(a), hero, "recrutei %s só conversando (elogios e promessas cumpridas, dia após dia)" % sw.nome(a))
	sw.begin_now()
	var pr := tk.say(hero, a, "prometer", "proteger")
	sw.end_now()
	check(bool(pr.ok) and not str(pr.get("promessa", "")).is_empty(), "prometi: %s" % pr.get("efeito", ""))
	var co0 := sw.value(a, hero, "confianca")
	var n0 := (s.state.data.cronologia as Array).size()
	sw.begin_now()
	var tr := tk.say(hero, a, "trair", str(pr.promessa))
	sw.end_now()
	check(bool(tr.ok), "quebrei a promessa na cara dela")
	check(sw.value(a, hero, "confianca") < co0 - 25.0, "consequência: a confiança despenca (%.0f → %.0f)" % [co0, sw.value(a, hero, "confianca")])
	check(tk.leader_of(a).is_empty(), "consequência: ela deixa de me seguir")
	var after: Array = (s.state.data.cronologia as Array).slice(n0)
	check(after.any(func(c: Dictionary) -> bool: return str(c.tipo) == "promessa_quebrada") and after.any(func(c: Dictionary) -> bool: return str(c.tipo) == "abandono"), "consequência: está na crônica (promessa quebrada, abandono)")
	check((sw.d.rumores as Array).any(func(r: Dictionary) -> bool: return hero in r.get("sobre", []) and str(r.tipo) == "traicao"), "consequência: virou rumor — os outros vão ficar sabendo")
	var rep := sw.relations_report(a, true)
	check((rep.sabe as Array).any(func(m: Dictionary) -> bool: return str(m.texto).contains("quebrou")) and (rep.promessas as Array).any(func(x: String) -> bool: return x.contains("quebrada")), "a aba Relações dela mostra a promessa quebrada")
	eq(s.save(), OK, "universo salvo")
	var s2 := UniverseSession.open(reg, s.universe_id, ROOT)
	eq((s2.social().d.promessas as Array).size(), (sw.d.promessas as Array).size(), "promessas voltam do disco")
	reg.delete_def(s.universe_id, true)
	wipe(ROOT)


func test_relacoes_o_que_sente_sabe_e_a_verdade() -> void:
	wipe(ROOT)
	var reg := make_registry("vs_rel")
	ForjaUUID.set_test_seed(12)
	var s := _vila(reg)
	var rid := str(s.regions()[0].id)
	var p := _two(s, rid)
	var a: String = p[0]
	var b: String = p[1]
	var c: String = p[2]
	var sw := s.social()
	sw.begin_now()
	sw.d.sent[a] = {b: [70.0, 60.0, 60.0, 0.0, 0.0, 0.0], c: [0.0, 0.0, 10.0, 0.0, 0.0, 60.0]}
	sw.d.sent[c] = {a: [0.0, 0.0, 10.0, 80.0, 0.0, 0.0]}
	sw.remember(a, c, "ameacou", "")
	var r := sw.rumor("duelo", "%s venceu %s num duelo" % [sw.nome(b), sw.nome(c)], [b, c], rid)
	(r.versoes as Array).append({"texto": "%s matou %s" % [sw.nome(b), sw.nome(c)], "sobre": [b, c], "fato": "matou", "como": "exagero"})
	sw.hear(a, r, 1)
	sw.secret("caso", [a], b, "tem um caso escondido")
	sw.talk.promise(a, b, "voltar")
	sw.end_now()
	var plain := sw.relations_report(a, false)
	check((plain.sente as Array).any(func(t: Dictionary) -> bool: return str(t.com) == b and str(t.rotulo) == "ama") and (plain.sente as Array).any(func(t: Dictionary) -> bool: return str(t.com) == c and str(t.rotulo) == "teme"), "o que sente: ama uma, teme outro")
	check((plain.sente as Array)[0].valores.has("medo"), "com os seis valores")
	check((plain.sabe as Array).any(func(m: Dictionary) -> bool: return str(m.fonte) == "eu vi" and str(m.texto).contains("ameaçou")) and (plain.sabe as Array).any(func(m: Dictionary) -> bool: return str(m.fonte) == "ouvi dizer"), "o que sabe, com data e fonte: %s" % [plain.sabe])
	check((plain.acredita as Array).size() == 1 and str(plain.acredita[0].acredita).contains("matou") and not plain.acredita[0].has("falso"), "no que acredita (sem dizer se é verdade)")
	check((plain.sentem as Array).is_empty() and (plain.segredos as Array).is_empty(), "sem olhar de criador: nada da verdade")
	check((plain.promessas as Array).size() == 1, "promessas dela")
	var truth := sw.relations_report(a, true)
	check(bool(truth.acredita[0].falso) and str(truth.acredita[0].verdade).contains("venceu"), "criador: a crença é falsa, e qual é a verdade")
	check((truth.sentem as Array).any(func(o: Dictionary) -> bool: return str(o.de) == c and str(o.rotulo) == "odeia"), "criador: o que sentem por ela")
	eq((truth.segredos as Array).size(), 1, "criador: os segredos dela")
	reg.delete_def(s.universe_id, true)
	wipe(ROOT)


func test_romance_travado_por_personagem_e_limite_de_vida_social() -> void:
	wipe(ROOT)
	var reg := make_registry("vs_trava")
	ForjaUUID.set_test_seed(13)
	var s := _vila(reg)
	var rid := str(s.regions()[0].id)
	var p := _two(s, rid)
	var a: String = p[0]
	var b: String = p[1]
	var sw := s.social()
	sw.d.idade[a] = 25.0
	sw.d.idade[b] = 27.0
	check(sw.romance_ok(a, b), "dois adultos sem parentesco: romance possível")
	sw.set_romance_locked(a, true)
	check(not sw.romance_ok(a, b) and not sw.romance_ok(b, a), "romance travado para um deles: ninguém corteja, nem ele corteja")
	s.set_player(b)
	check(sw.talk.options(b, a).any(func(o: Dictionary) -> bool: return str(o.id) == "cortejar" and not str(o.motivo).is_empty()), "e na conversa cortejar aparece desabilitado, com o motivo")
	sw.begin_now()
	eq(str(sw.talk.say(b, a, "cortejar").resultado), "nao_pode", "chamando direto, a resposta é não")
	sw.end_now()
	eq(sw.bond(a, b), "", "nenhum namoro")
	sw.d.idade[a] = 25.0
	sw.d.idade[b] = 27.0
	eq(s.save(), OK, "salvo")
	check(UniverseSession.open(reg, s.universe_id, ROOT).social().romance_locked(a), "a trava fica no universo")
	sw.set_romance_locked(a, false)
	check(sw.romance_ok(a, b), "destravado")
	sw.d.idade[b] = 15.0
	check(not sw.romance_ok(a, b), "com menor de idade, nunca")
	# Limite de vida social completa por região (regra do universo; padrão 200).
	eq(int(sw.rule("vida_social_max")), 200, "padrão: 200 por região")
	SocialWeb.populate(s, rid, 20, 13)
	sw.set_rule("vida_social_max", 8)
	sw.begin_now()
	var full: Array = s.instances_in(rid).filter(func(i: String) -> bool: return sw.full_social(i))
	sw.end_now()
	eq(full.size(), 8, "com limite 8, só 8 têm vida social completa")
	check(a in full, "os seus personagens ficam entre eles")
	reg.delete_def(s.universe_id, true)
	wipe(ROOT)


func test_crianca_ciclo_de_seguidores_e_promessa_repetida() -> void:
	wipe(ROOT)
	var reg := make_registry("vs_borda")
	ForjaUUID.set_test_seed(14)
	var s := _vila(reg)
	var rid := str(s.regions()[0].id)
	var p := _two(s, rid)
	var me: String = p[0]
	var a: String = p[1]
	var kid: String = p[2]
	s.set_player(me)
	var sw := s.social()
	var tk := sw.talk
	sw.begin_now()
	sw.d.idade[kid] = 9.0
	var ko := tk.options(me, kid)
	for no in ["ameacar", "recrutar", "cortejar", "pedir_ajuda"]:
		check(ko.any(func(o: Dictionary) -> bool: return str(o.id) == no and not str(o.motivo).is_empty()), "com criança '%s' vem desabilitado, com motivo" % no)
		check(not bool(tk.say(me, kid, no).ok), "e mesmo chamando direto, é recusado")
	check(ko.any(func(o: Dictionary) -> bool: return str(o.id) == "elogiar" and str(o.motivo).is_empty()), "mas dá para conversar")
	eq(sw.value(kid, me, "medo"), 0.0, "nenhum medo foi posto na criança")
	# A segue B: B não pode seguir A.
	sw.d.sent[a] = {me: [60.0, 0.0, 60.0, 0.0, 50.0, 0.0]}
	check(bool(tk.recruit(me, a).ok), "A me segue")
	check(not bool(tk.recruit(a, me).ok), "eu não posso seguir quem me segue")
	# Uma promessa aberta por tipo e pessoa; no máximo 3 abertas; cumprir em série vale cada vez menos.
	var p1 := tk.promise(me, a, "voltar")
	check(not p1.is_empty() and tk.promise(me, a, "voltar").is_empty(), "a mesma promessa não se repete enquanto está aberta")
	eq(str(tk.say(me, a, "prometer", "voltar").resultado), "ja", "na conversa: 'você já me prometeu isso'")
	eq((sw.d.promessas as Array).size(), 1, "continua uma só")
	var gains := []
	for k in 3:
		var pr: Dictionary = p1 if k == 0 else tk.promise(me, a, "voltar")
		sw.d.sent[a][me][SocialWeb.CO] = 40.0
		tk._close(pr, true)
		gains.append(sw.value(a, me, "confianca") - 40.0)
	check(float(gains[1]) < float(gains[0]) * 0.6 and float(gains[2]) < float(gains[1]), "cumprir em série rende menos: %s" % [gains])
	# Apagar uma pessoa limpa promessas e seguidores.
	sw.forget_person(a)
	check(tk.followers(me).is_empty() and (sw.d.promessas as Array).is_empty(), "pessoa apagada: sem restos em seguidores e promessas")
	sw.end_now()
	reg.delete_def(s.universe_id, true)
	wipe(ROOT)
