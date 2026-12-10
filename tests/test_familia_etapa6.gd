extends ForjaTest
## Etapa 6 do pedido de direção — Família e gerações (FG-01 a FG-05), biografia viva (BV-01 a
## BV-03) e grupos com agenda (GR-01 a GR-04).

const ROOT := "user://teste_familia6"
const U := "base:universo.exemplos"


func _vila(reg: ContentRegistry, nome: String = "Vila das Gerações", regions: int = 2) -> UniverseSession:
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


func _ages(sw: SocialWeb, ids: Array, age: float = 26.0) -> void:
	for i in ids.size():
		sw.d.idade[ids[i]] = age + float(i)


func _cron(s: UniverseSession, kind: String) -> Array:
	return (s.state.data.cronologia as Array).filter(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == kind)


func _marry(sw: SocialWeb, a: String, b: String) -> void:
	sw._set_bond(a, b, "casal")
	sw.fam(a).conjuge = b
	sw.fam(b).conjuge = a
	sw.d.sent[a] = {b: [85.0, 60.0, 80.0, 0.0, 20.0, 0.0]}
	sw.d.sent[b] = {a: [85.0, 60.0, 80.0, 0.0, 20.0, 0.0]}


## FG-01, FG-02, FG-03: regra de filhos, o que o filho herda, crescer, e agir pelo rancor herdado.
func test_filhos_regra_heranca_crescer_e_o_filho_do_inimigo() -> void:
	wipe(ROOT)
	var reg := make_registry("fg_filhos")
	ForjaUUID.set_test_seed(601)
	var s := _vila(reg)
	var rid := str(s.regions()[0].id)
	var p := _folk(s, rid, 6)
	var sw := s.social()
	var fam := sw.family
	eq(fam.rate_name(), "normal", "regra padrão de filhos: normal")
	sw.set_rule("filhos", "nenhum")
	near(fam.rate(), 0.0, 0.001, "nenhum = 0")
	sw.set_rule("filhos", "muitos")
	check(fam.rate() > 2.0, "muitos > 2")
	sw.set_rule("fios_por_regiao", 0)
	sw.set_rule("surgimento", "nunca")
	s.loaded_region = ""
	s.advance(1.0, 1)
	# O pai odeia p2 (inimigo jurado): o filho nasce com o rancor.
	sw.begin_now()
	_ages(sw, p)
	_marry(sw, str(p[0]), str(p[1]))
	sw.d.sent[p[0]][p[2]] = [0.0, 0.0, 0.0, 90.0, 0.0, 0.0]
	sw.d.juras[p[0]] = {"alvo": str(p[2]), "dia": sw._dia, "motivo": " por uma traição antiga", "origem": "", "ultima": sw._dia, "tentativas": 0}
	var kid := fam.birth(str(p[0]), str(p[1]))
	check(not kid.is_empty(), "nasceu um filho")
	if kid.is_empty():
		return
	var inh: Dictionary = sw.d.herdado.get(kid, {})
	check(str(inh.get("corpo_de", "")) in [str(p[0]), str(p[1])], "herda a aparência de um dos pais")
	check((inh.get("rancores", []) as Array).has(str(p[2])), "herda o rancor do pai (o inimigo jurado)")
	check(sw.value(kid, str(p[2]), "ressentimento") >= 60.0, "e o rancor pesa (%.0f)" % sw.value(kid, str(p[2]), "ressentimento"))
	check(sw.memories(kid).any(func(m: Array) -> bool: return SocialWeb.memory_fact(m) == "rancor_herdado" and str(m[1]) == str(p[2])), "com a memória de onde veio")
	var kdef: Dictionary = s.instances()[kid].def
	check("crianca" in kdef.tags and kdef.personalidade.has("paciencia") and kdef.vida.personalidade.has("ambicao"), "criança, com personalidade misturada dos pais")
	check(not sw.can_fight(kid) and not sw.adult(kid) and not sw.romance_ok(kid, str(p[3])), "criança não luta nem entra em romance")
	sw.d.juras.erase(p[0])
	sw.d.sent[p[0]][p[2]] = [0.0, 0.0, 20.0, 10.0, 0.0, 0.0]     # o pai deixa para lá; o rancor ficou com o filho
	sw.end_now()
	sw.set_rule("mortes", false)
	# Regra "nenhum": em 6 anos o casal não tem mais nenhum filho.
	sw.set_rule("filhos", "nenhum")
	for y in 6:
		s.advance(24.0 * 365.0, 10 + y)
	eq(_cron(s, "nascimento").size(), 1, "regra 'nenhum': em 6 anos não nasceu mais ninguém")
	# Cresce: aos 16 age pelo rancor herdado; aos 18 é adulto com ficha e objetivos.
	for y2 in 9:
		sw.d.sent[kid][p[2]][SocialWeb.RE] = maxf(sw.value(kid, str(p[2]), "ressentimento"), 72.0)
		s.advance(24.0 * 365.0, 40 + y2)
	check(sw.age(kid) >= 14.9 and sw.age(kid) < 16.0 and not sw.d.juras.has(kid), "aos 15 ainda não agiu (%.0f anos)" % sw.age(kid))
	for y3 in 2:
		if str(s.instances()[p[2]].get("estado", "ativo")) == "ativo":
			sw.d.sent[kid][p[2]][SocialWeb.RE] = maxf(sw.value(kid, str(p[2]), "ressentimento"), 72.0)
		s.advance(24.0 * 365.0, 70 + y3)
	var acted: Array = (s.state.data.cronologia as Array).filter(func(c: Dictionary) -> bool: return bool(c.get("rancor_herdado", false)) and kid in c.get("envolvidos", []))
	check(str(s.instances()[p[2]].get("estado", "ativo")) != "morto", "o inimigo da família está vivo")
	check(not acted.is_empty(), "aos 16 o filho agiu pelo rancor que herdou: %s" % (acted[acted.size() - 1].texto if not acted.is_empty() else "—"))
	check(sw.deeds(kid).any(func(f: Dictionary) -> bool: return str(f.tipo) == "agiu_por_rancor"), "e isso está na biografia dele")
	for y4 in 2:
		s.advance(24.0 * 365.0, 80 + y4)
	check(sw.adult(kid), "virou adulto (%.0f anos)" % sw.age(kid))
	var adef: Dictionary = s.instances()[kid].def
	check(not "crianca" in adef.tags, "não é mais criança na ficha")
	check((adef.vida.objetivos as Array).size() >= 2 and (adef.vida.objetivos as Array).any(func(g: Dictionary) -> bool: return str(g.tipo) != "sobreviver"), "com objetivos próprios: %s" % [(adef.vida.objetivos as Array).map(func(g: Dictionary) -> String: return str(g.tipo))])
	check(float(adef.corpo.altura) > 1.3 and str(adef.descricao).contains("filh"), "corpo de adulto e descrição: %s" % adef.descricao)
	check(sw.deeds(kid).any(func(f: Dictionary) -> bool: return str(f.tipo) == "cresceu") and not _cron(s, "maioridade").is_empty(), "a maioridade está na biografia e na crônica")
	reg.delete_def(s.universe_id, true)
	wipe(ROOT)


## FG-04, FG-05: morte com herança (itens, disputa, seguidores, títulos), velhice, árvore genealógica.
func test_morte_heranca_sucessao_e_arvore() -> void:
	wipe(ROOT)
	var reg := make_registry("fg_heranca")
	ForjaUUID.set_test_seed(602)
	var s := _vila(reg)
	var rid := str(s.regions()[0].id)
	var p := _folk(s, rid, 8)
	var sw := s.social()
	sw.set_rule("fios_por_regiao", 0)
	sw.set_rule("surgimento", "nunca")
	sw.set_rule("filhos", "nenhum")
	s.loaded_region = ""
	s.advance(1.0, 1)
	var art := str(sw.hand.place_item("base:item.cajado_chamas", rid).uid)
	sw.begin_now()
	_ages(sw, p, 30.0)
	var elder := str(p[0])
	var wife := str(p[1])
	var son := str(p[2])
	var daughter := str(p[3])
	var grandkid := str(p[4])
	var fol := str(p[5])
	sw.d.idade[elder] = 88.0
	sw.d.idade[wife] = 60.0
	sw.d.idade[grandkid] = 8.0
	_marry(sw, elder, wife)
	for c in [son, daughter]:
		sw.fam(c).pais.append(elder)
		sw.fam(c).pais.append(wife)
		sw.fam(elder).filhos.append(c)
		sw.fam(wife).filhos.append(c)
	sw.fam(son).irmaos.append(daughter)
	sw.fam(daughter).irmaos.append(son)
	sw.fam(grandkid).pais.append(son)
	sw.fam(son).filhos.append(grandkid)
	s.items()[art].portador_inst = elder
	sw.d.tracos[daughter] = {"ambicao": 0.5}
	sw.add_title(elder, "senhor do moinho")
	sw.d.sent[fol] = {elder: [50.0, 0.0, 70.0, 0.0, 60.0, 0.0], wife: [40.0, 0.0, 60.0, 0.0, 0.0, 0.0]}
	check(bool(sw.talk.recruit(elder, fol).ok), "o velho tem um seguidor")
	# Árvore genealógica.
	var tree := sw.family_tree(son)
	eq((tree.pais as Array).size(), 2, "árvore: pais")
	eq((tree.irmaos as Array).size(), 1, "irmã")
	eq((tree.filhos as Array).size(), 1, "filho")
	var gt := sw.family_tree(grandkid)
	eq((gt.avos as Array).size(), 2, "o neto vê os avós")
	eq((sw.family_tree(elder).netos as Array).size(), 1, "e o avô vê o neto")
	check(bool(tree.pais[0].vivo) and int(tree.pais[0].idade) > 0 and not str(tree.pais[0].nome).is_empty(), "cada um com nome, idade e se está vivo")
	sw.end_now()
	# O velho morre de velhice: a herança passa.
	sw.begin_now()
	sw.kill(elder, "", "velhice", rid)
	sw.end_now()
	check(str(s.instances()[elder].get("estado", "")) == "morto", "o velho morreu")
	var dc: Array = _cron(s, "morte").filter(func(c: Dictionary) -> bool: return elder in c.envolvidos)
	check(not dc.is_empty() and bool(dc[0].get("velhice", false)) and str(dc[0].texto).contains("velhice") or str(dc[0].texto).contains("idade"), "na crônica: %s" % (dc[0].texto if not dc.is_empty() else "—"))
	var her: Array = _cron(s, "heranca")
	check(not her.is_empty() and art in her[0].get("itens", []), "o artefato passou por herança: %s" % (her[0].texto if not her.is_empty() else "—"))
	var heir := str(her[0].herdeiro) if not her.is_empty() else ""
	eq(heir, wife, "para a viúva (primeiro o cônjuge)")
	check(sw.deeds(heir).any(func(f: Dictionary) -> bool: return str(f.tipo) == "herdou"), "o legado fica registrado na biografia de quem herdou")
	check(sw.deeds(elder).any(func(f: Dictionary) -> bool: return str(f.tipo) == "morreu_velhice"), "e a morte na do morto")
	check(her.any(func(c: Dictionary) -> bool: return bool(c.get("disputa", false)) and daughter in c.envolvidos), "a filha ambiciosa disputou a herança")
	check(sw.titles(heir).has("senhor do moinho") and not _cron(s, "sucessao").is_empty(), "o título passou adiante: %s" % [_cron(s, "sucessao").map(func(c: Dictionary) -> String: return str(c.texto))])
	eq(sw.talk.leader_of(fol), heir, "quem seguia o morto agora segue a herdeira (em quem confia)")
	check(not bool(sw.family_tree(son).pais.filter(func(r: Dictionary) -> bool: return str(r.iid) == elder)[0].vivo), "na árvore, o pai aparece como morto")
	# A velhice acontece sozinha: alguém de 105 anos não passa de alguns anos; os seus personagens não morrem assim.
	var ancient := str(p[6])
	var mine := s.add_instance("base:entidade.aprendiz", rid)
	var src := reg.get_raw("base:entidade.aprendiz")
	src.id = ForjaUUID.v4()
	src.nome = "Velho Meu"
	src.origem = "autoral"
	var mine_old := s.add_instance(str(reg.save_def(src).def.id), rid)
	sw.begin_now()
	sw.d.idade[ancient] = 105.0
	sw.d.idade[mine_old] = 105.0
	sw.end_now()
	var gone := false
	for y in 10:
		s.advance(24.0 * 365.0, 100 + y)
		if str(s.instances()[ancient].get("estado", "")) == "morto":
			gone = true
			break
	check(gone, "quem tem 105 anos morre de velhice em poucos anos, sozinho")
	check(_cron(s, "morte").any(func(c: Dictionary) -> bool: return ancient in c.envolvidos and bool(c.get("velhice", false))), "com a causa na crônica")
	check(str(s.instances()[mine_old].get("morte", {}).get("motivo", "")) != "velhice", "personagem AUTORAL não morre de velhice por trás (cânone protegido)")
	reg.delete_def(s.universe_id, true)
	wipe(ROOT)


## BV-01 a BV-03: a biografia se preenche sozinha, em ordem, com link para a crônica; o passado
## proposto fica separado; para personagem AUTORAL é "vida neste universo" e a definição não muda.
func test_biografia_viva() -> void:
	wipe(ROOT)
	var reg := make_registry("bv_bio")
	ForjaUUID.set_test_seed(603)
	var s := _vila(reg)
	var rid := str(s.regions()[0].id)
	var p := _folk(s, rid, 4)
	# Um personagem AUTORAL (cópia minha de um exemplo) e um gerado com passado proposto.
	var src := reg.get_raw("base:entidade.aprendiz")
	src.id = ForjaUUID.v4()
	src.nome = "Tavi do Vale"
	src.origem = "autoral"
	var rs := reg.save_def(src)
	check(bool(rs.ok), "ficha autoral criada")
	var mine := s.add_instance(str(rs.def.id), rid)
	var rev0 := int(reg.get_def(str(rs.def.id)).get("revision", 1))
	var raw0 := JSON.stringify(reg.get_raw(str(rs.def.id)))
	var sw := s.social()
	sw.set_rule("fios_por_regiao", 0)
	s.loaded_region = ""
	s.advance(24.0, 1)
	sw.begin_now()
	_ages(sw, p)
	sw.d.idade[mine] = 25.0
	sw._set_bond(mine, str(p[0]), "namoro")
	sw.deed(mine, "amou", {"b": sw.nome(str(p[0]))})
	sw.chron("romance", "%s e %s estão juntos." % [sw.nome(mine), sw.nome(str(p[0]))], [mine, str(p[0])], rid)
	sw.end_now()
	s.advance(24.0 * 3.0, 2)
	sw.begin_now()
	sw.d.idade[mine] = 25.0
	sw._confront(mine, str(p[1]), "duelo")
	sw.end_now()
	s.advance(24.0 * 3.0, 3)
	sw.begin_now()
	var g := sw.groups.found("escola_luta", mine, rid, {"membros": [str(p[2])]})
	check(not g.is_empty(), "fundou um grupo")
	sw.end_now()
	var bio := sw.biography(mine)
	var kinds: Array = (bio.vivido as Array).map(func(f: Dictionary) -> String: return str(f.tipo))
	check("amou" in kinds and ("venceu" in kinds or "perdeu_duelo" in kinds) and "fundou_grupo" in kinds, "a biografia se preencheu sozinha: %s" % [kinds])
	var days: Array = (bio.vivido as Array).map(func(f: Dictionary) -> int: return int(f.dia))
	var sorted := days.duplicate()
	sorted.sort()
	eq(days, sorted, "em ordem no tempo")
	var linked: Array = (bio.vivido as Array).filter(func(f: Dictionary) -> bool: return int(f.cronica) >= 0)
	check(linked.size() >= 2, "com link para a crônica (%d de %d feitos)" % [linked.size(), (bio.vivido as Array).size()])
	var cron: Array = s.state.data.cronologia
	check(linked.all(func(f: Dictionary) -> bool: return mine in cron[int(f.cronica)].envolvidos and int(cron[int(f.cronica)].dia) == int(f.dia)), "o link aponta para a entrada certa (mesmo dia, mesma pessoa)")
	check(bool(bio.autoral) and str(bio.rotulo).contains("neste universo"), "para o AUTORAL: '%s'" % bio.rotulo)
	eq(int(reg.get_def(str(rs.def.id)).get("revision", 1)), rev0, "a definição autoral não foi regravada")
	eq(JSON.stringify(reg.get_raw(str(rs.def.id))), raw0, "nem mudou um caractere")
	check((reg.get_def(str(rs.def.id)).get("feitos", []) as Array).is_empty(), "o campo feitos da definição continua vazio: o vivido é da instância")
	check(str(bio.titulos).contains("mestre"), "título vivido: %s" % [bio.titulos])
	# Gerado com passado proposto: fica separado do vivido.
	var gsrc := reg.get_raw("base:entidade.habitante")
	gsrc.id = ForjaUUID.v4()
	gsrc.nome = "Gerada de Teste"
	gsrc.origem = "gerado"
	var gident: Dictionary = (gsrc.get("identidade", {}) as Dictionary).duplicate(true)
	gident.biografia = "Passado proposto (antes da simulação): cresceu num porto e perdeu o mestre cedo."
	gident.passado_proposto = true
	gident.experiencias = [{"texto": "perdeu o mestre", "idade": 14}]
	gsrc.identidade = gident
	var rg := reg.save_def(gsrc)
	check(bool(rg.ok), "ficha gerada com passado proposto")
	var gi := s.add_instance(str(rg.def.id), rid)
	var b2 := sw.biography(gi)
	check(str(b2.passado_proposto).begins_with("Passado proposto") and (b2.experiencias_propostas as Array).size() == 1, "o passado proposto do gerador vem separado")
	check((b2.vivido as Array).is_empty() and not bool(b2.autoral) and str(b2.rotulo) == "O que viveu", "e o vivido começa vazio")
	check(str(bio.passado_proposto).is_empty(), "quem não veio do gerador não tem passado proposto")
	# Morte entra na biografia.
	sw.begin_now()
	sw.kill(str(p[3]), mine, "", rid)
	sw.end_now()
	check(sw.deeds(str(p[3])).any(func(f: Dictionary) -> bool: return str(f.tipo) == "morreu"), "morreu: está na biografia de quem morreu")
	check(sw.deeds(mine).any(func(f: Dictionary) -> bool: return str(f.tipo) == "matou"), "e na de quem matou")
	reg.delete_def(s.universe_id, true)
	wipe(ROOT)


## GR-01 a GR-03: os seis tipos, da biblioteca para o universo, recrutar, expulsar, rachar,
## conspirar, guerra, Estado, pertencer muda sentimentos e objetivos, segredo que vaza vira fio.
func test_grupos_com_agenda() -> void:
	wipe(ROOT)
	var reg := make_registry("gr_grupos")
	ForjaUUID.set_test_seed(604)
	var s := _vila(reg)
	var rid := str(s.regions()[0].id)
	var p := _folk(s, rid, 14)
	var sw := s.social()
	var grp := sw.groups
	sw.set_rule("fios_por_regiao", 0)
	sw.set_rule("surgimento", "nunca")
	sw.set_rule("filhos", "nenhum")
	s.loaded_region = ""
	s.advance(1.0, 1)
	eq(SocialGroups.types().keys().size(), 6, "seis tipos de grupo em dados")
	for t in ["ordem_herois", "culto", "gangue", "guilda", "familia_nobre", "escola_luta"]:
		check(SocialGroups.types().has(t) and not str(SocialGroups.types()[t].rotulo).is_empty(), "tipo: %s" % t)
	# Tipo "grupo" na biblioteca: crio uma definição minha e ponho no universo.
	var gd := DefTypes.new_def("grupo", "Irmandade do Sino")
	gd.tipo_grupo = "culto"
	gd.objetivo = "poder"
	gd.segredos = ["a Irmandade toca o sino para quem vai morrer"]
	gd.origem = "autoral"
	var rs := reg.save_def(gd)
	check(bool(rs.ok), "definição do tipo 'grupo' salva na biblioteca: %s" % str(rs.get("erro", "")))
	check(reg.list("grupo").any(func(x: Dictionary) -> bool: return str(x.nome) == "Irmandade do Sino"), "aparece na lista de grupos da biblioteca")
	sw.begin_now()
	_ages(sw, p)
	var cult := grp.found_from_def(str(rs.def.id), str(p[0]), rid)
	check(not cult.is_empty() and str(cult.nome) == "Irmandade do Sino" and str(cult.tipo) == "culto", "posto no universo a partir da biblioteca")
	var dsc := grp.describe(cult, true)
	check(str(dsc.lider) == str(p[0]) and not str(dsc.objetivo).is_empty() and str(dsc.territorio) == sw.place_name(rid) and (dsc.segredos as Array).size() == 1, "tem líder, objetivo, território e segredo: %s" % [dsc.objetivo])
	check((grp.describe(cult, false).segredos as Array).is_empty(), "o segredo só o criador vê enquanto não vaza")
	check(sw.titles(str(p[0])).any(func(t: String) -> bool: return t.contains("Irmandade")), "o líder ganha o título")
	check(sw.deeds(str(p[0])).any(func(f: Dictionary) -> bool: return str(f.tipo) == "fundou_grupo"), "fundar está na biografia")
	# Entrar muda sentimentos e objetivos.
	var t0 := sw.value(str(p[1]), str(p[0]), "confianca")
	check(grp.join(str(cult.id), str(p[1])), "alguém entrou")
	check(sw.value(str(p[1]), str(p[0]), "confianca") > t0, "pertencer aproxima: confiança no líder sobe")
	check(Ambitions.of(s, str(p[1])).any(func(a: Dictionary) -> bool: return str(a.tipo) == "grupo" and str(a.texto).contains("Irmandade")), "e muda o que a pessoa quer: %s" % [Ambitions.texts(s, str(p[1]))])
	check(not grp.join(str(cult.id), str(p[1])) and grp.found("gangue", str(p[1]), rid).is_empty(), "um grupo por vez")
	# Rival natural: uma ordem de heróis no mesmo lugar.
	var order := grp.found("ordem_herois", str(p[4]), rid, {"membros": [str(p[5]), str(p[6])]})
	check(grp.are_rivals(str(cult.id), str(order.id)), "culto e ordem de heróis no mesmo lugar são rivais")
	check((grp.describe(order).rivais as Array).has("Irmandade do Sino"), "aparece na descrição")
	var r0 := sw.value(str(p[7]), str(p[0]), "ressentimento")
	grp.join(str(order.id), str(p[7]))
	check(sw.value(str(p[7]), str(p[0]), "ressentimento") > r0, "quem entra passa a estranhar os rivais")
	# Expulsar, e o segredo vaza: rumor, fio, desconfiança.
	grp.join(str(cult.id), str(p[2]))
	grp.join(str(cult.id), str(p[3]))
	var outsider := str(p[10])
	var c0 := sw.value(outsider, str(p[0]), "confianca")
	grp.leave(str(cult.id), str(p[2]), "expulso", " — falou demais")
	var lk := grp.leak(cult, str(p[2]))
	check(not lk.is_empty() and bool(lk.vazou), "o expulso contou o segredo")
	sw.end_now()
	check(_cron(s, "grupo").any(func(c: Dictionary) -> bool: return str(c.get("acao", "")) == "expulsou"), "expulsão na crônica")
	check(sw.deeds(str(p[2])).any(func(f: Dictionary) -> bool: return str(f.tipo) == "expulso_grupo"), "e na biografia do expulso")
	check(not _cron(s, "segredo_grupo").is_empty() and str(_cron(s, "segredo_grupo")[0].texto).contains("sino"), "segredo vazado na crônica: %s" % _cron(s, "segredo_grupo")[0].texto)
	check(sw.value(outsider, str(p[0]), "confianca") < c0, "quem é de fora passa a desconfiar")
	s.threads().refresh()
	check(s.threads().list().any(func(t: Dictionary) -> bool: return str(t.tipo) == "segredo_grupo" and str(t.titulo).contains("Irmandade")), "e virou um fio")
	check((grp.describe(cult, false).segredos as Array).size() == 1, "agora qualquer um vê o segredo")
	# Rachar.
	sw.begin_now()
	_ages(sw, p)
	var guild := grp.found("guilda", str(p[8]), rid, {"membros": [str(p[9]), str(p[11]), str(p[12])]})
	var ng := grp.split(guild, str(p[9]), [str(p[11])])
	sw.end_now()
	check(not ng.is_empty() and str(ng.lider) == str(p[9]) and (ng.membros as Dictionary).has(str(p[11])), "a guilda rachou: o dissidente fundou outra e levou gente")
	check(grp.are_rivals(str(guild.id), str(ng.id)), "as duas viraram rivais")
	check(not _cron(s, "racha").is_empty() and not str(_cron(s, "racha")[0].texto).contains("{"), "na crônica: %s" % _cron(s, "racha")[0].texto)
	check(sw.deeds(str(p[9])).any(func(f: Dictionary) -> bool: return str(f.tipo) == "rachou_grupo"), "e na biografia de quem rachou")
	check(grp.members(guild).size() == 2 and str(guild.lider) == str(p[8]), "o grupo antigo continua com quem ficou")
	# Conspirar → guerra → confrontos → fim; e o Estado.
	sw.set_rule("frequencia", "novela")
	var war := false
	for w in 80:
		s.advance(24.0 * 7.0, 200 + w)
		if not _cron(s, "guerra_grupos").is_empty():
			war = true
			break
	check(_cron(s, "grupo").any(func(c: Dictionary) -> bool: return str(c.get("acao", "")) == "conspira"), "grupos rivais conspiram")
	check(war, "e a rivalidade virou guerra: %s" % (_cron(s, "guerra_grupos")[0].texto if war else "—"))
	if war:
		s.threads().refresh()
		check(s.threads().list().any(func(t: Dictionary) -> bool: return str(t.tipo) == "guerra_grupos"), "a guerra é um fio aberto")
		for w2 in 40:
			s.advance(24.0 * 7.0, 400 + w2)
		check((s.state.data.cronologia as Array).any(func(c: Dictionary) -> bool: return c.has("guerra_grupos") and str(c.tipo) == "duelo") or _cron(s, "guerra_grupos").size() >= 2, "com confrontos entre os membros (ou o fim da guerra)")
	# Morte do líder: sucessão.
	sw.begin_now()
	var lead := str(order.lider)
	var before: Array = grp.members(order)
	if before.size() >= 2:
		sw.kill(lead, "", "", rid)
		sw.end_now()
		check(str(order.lider) != lead and str(order.lider) in before, "morto o líder, outro membro assume: %s" % sw.nome(str(order.lider)))
		check(_cron(s, "sucessao").any(func(c: Dictionary) -> bool: return str(c.get("grupo", "")) == str(order.id)), "sucessão na crônica")
		check(sw.titles(str(order.lider)).any(func(t: String) -> bool: return t.contains(str(order.nome))), "com o título")
	else:
		sw.end_now()
	eq(s.save(), OK, "salvo")
	var s2 := UniverseSession.open(reg, s.universe_id, ROOT)
	eq(s2.social().groups.active().size(), grp.active().size(), "os grupos voltam do disco")
	reg.delete_def(s.universe_id, true)
	wipe(ROOT)


## GR-04: entrar, fundar e trair um grupo pela conversa.
func test_grupo_pela_conversa() -> void:
	wipe(ROOT)
	var reg := make_registry("gr_conversa")
	ForjaUUID.set_test_seed(605)
	var s := _vila(reg)
	var rid := str(s.regions()[0].id)
	var p := _folk(s, rid, 6)
	var me := s.add_instance("base:entidade.aprendiz", rid)
	s.set_player(me)
	var sw := s.social()
	var tk := sw.talk
	var grp := sw.groups
	s.loaded_region = ""
	s.advance(1.0, 1)
	sw.begin_now()
	_ages(sw, p)
	sw.d.idade[me] = 25.0
	var a := str(p[0])
	var b := str(p[1])
	var opt := func(who: String) -> Array: return tk.options(me, who).filter(func(o: Dictionary) -> bool: return str(o.id) == "grupo")[0].escolhas
	check((opt.call(a) as Array).any(func(c: Dictionary) -> bool: return str(c.id) == "fundar|escola_luta"), "sem grupo nenhum, dá para propor fundar um (os 6 tipos)")
	eq((opt.call(a) as Array).size(), 6, "seis propostas")
	eq(str(tk.say(me, a, "grupo", "fundar|escola_luta").resultado), "nao", "sem confiança, não funda")
	sw.d.sent[a] = {me: [50.0, 0.0, 60.0, 0.0, 30.0, 0.0]}
	sw.d.tracos[a] = {}
	var f := tk.say(me, a, "grupo", "fundar|guilda")
	if str(f.resultado) == "nao":
		f = tk.say(me, a, "grupo", "fundar|gangue")
	if str(f.resultado) == "nao":
		f = tk.say(me, a, "grupo", "fundar|escola_luta")
	eq(str(f.resultado), "sim", "com confiança e afeto, fundamos um grupo (%s)" % f.get("efeito", ""))
	var g := grp.of(me)
	check(not g.is_empty() and str(g.lider) == me and (g.membros as Dictionary).has(a) and str(g.origem) == "voce", "eu lidero, ela é membro")
	check(not str(f.fala).contains("{") and not str(f.resposta).is_empty(), "fala e resposta: “%s” — “%s”" % [f.fala, f.resposta])
	# Chamar outra pessoa para o meu grupo.
	check((opt.call(b) as Array).any(func(c: Dictionary) -> bool: return str(c.id) == "chamar|" + str(g.id)), "como líder, posso chamar gente")
	sw.d.sent[b] = {me: [40.0, 0.0, 55.0, 0.0, 0.0, 0.0]}
	var cres := tk.say(me, b, "grupo", "chamar|" + str(g.id))
	check(str(cres.resultado) in ["sim", "nao"], "chamei (%s: %s)" % [cres.resultado, cres.get("efeito", "")])
	# Trair: conto o segredo do grupo a alguém de fora.
	var outsider := str(p[3])
	check((opt.call(outsider) as Array).any(func(c: Dictionary) -> bool: return str(c.id) == "trair|" + str(g.id)), "posso trair o meu grupo contando o segredo")
	var tr := tk.say(me, outsider, "grupo", "trair|" + str(g.id))
	eq(str(tr.resultado), "trai", "traí o grupo")
	check(grp.of(me).is_empty(), "estou fora do grupo")
	check((g.segredos as Array).any(func(sc: Dictionary) -> bool: return bool(sc.vazou) and str(sc.por) == me), "o segredo vazou pela minha boca")
	check(sw.value(a, me, "ressentimento") >= 30.0 and sw.memories(a).any(func(m: Array) -> bool: return str(m[1]) == me and SocialWeb.memory_fact(m) == "traiu"), "quem ficou não perdoa")
	check(sw.deeds(me).any(func(x: Dictionary) -> bool: return str(x.tipo) == "traiu_grupo"), "e está na minha biografia")
	check(str(g.lider) != me, "o grupo tem outro líder agora (%s)" % sw.nome(str(g.lider)))
	# Entrar num grupo que já existe.
	var c := str(p[4])
	var d2 := str(p[5])
	var g2 := grp.found("escola_luta", c, rid, {"membros": [d2]})
	check((opt.call(d2) as Array).any(func(x: Dictionary) -> bool: return str(x.id) == "entrar|" + str(g2.id)), "posso pedir para entrar no grupo de alguém")
	eq(str(tk.say(me, d2, "grupo", "entrar|" + str(g2.id)).resultado), "nao", "sem confiança de ninguém lá, não entro")
	sw.d.sent[c][me] = [30.0, 0.0, 60.0, 0.0, 0.0, 0.0]
	var en := tk.say(me, d2, "grupo", "entrar|" + str(g2.id))
	eq(str(en.resultado), "sim", "com a confiança do líder, entro (%s)" % en.get("efeito", ""))
	eq(str(grp.of(me).get("id", "")), str(g2.id), "agora sou do grupo")
	sw.end_now()
	check(_cron(s, "grupo").size() >= 2 and _cron(s, "traicao").any(func(x: Dictionary) -> bool: return me in x.envolvidos), "tudo isso está na crônica")
	reg.delete_def(s.universe_id, true)
	wipe(ROOT)


## Critério de aceite da Etapa 6: passo 30 anos num universo com duas cidades e vejo pelo menos uma
## família cujos filhos cresceram, herdaram um rancor e agiram por ele; um artefato passado por
## herança; um grupo que surgiu, recrutou e rachou; e a biografia de três pessoas contando isso.
func test_aceite_etapa6_trinta_anos() -> void:
	wipe(ROOT)
	Narrator.user_path = ROOT + "/situacoes_usuario.json"
	var reg := make_registry("e6_aceite")
	ForjaUUID.set_test_seed(630)
	var s := _vila(reg, "Trinta Anos", 2)
	var r0 := str(s.regions()[0].id)
	var r1 := str(s.regions()[1].id)
	check(bool(SocialWeb.populate(s, r0, 12, 630).ok) and bool(SocialWeb.populate(s, r1, 10, 631).ok), "duas cidades com gente")
	var hero := s.add_instance("base:entidade.cometa", r0, Vector3(4, 0, 4))
	s.loaded_region = ""
	s.advance(24.0, 1)
	var sw := s.social()
	# Dois artefatos de família, um em cada cidade: cada um começa nas mãos de alguém já velho, com parentes por perto.
	var arts := {r0: "base:item.cajado_chamas", r1: "base:item.lamina_faminta"}
	for rr in arts:
		var art := str(sw.hand.place_item(str(arts[rr]), str(rr)).uid)
		sw.begin_now()
		var elder := ""
		for x in s.instances_in(str(rr)):
			if elder.is_empty() and sw.adult(str(x)) and not sw.relatives(str(x)).is_empty() and str(x) != hero:
				elder = str(x)
		check(not elder.is_empty(), "há alguém com família em %s para guardar o artefato" % sw.place_name(str(rr)))
		sw.d.idade[elder] = 78.0
		sw.items._give(elder, art)
		eq(str(s.items()[art].get("portador_inst", "")), elder, "o artefato está com %s" % sw.nome(elder))
		sw.end_now()
	var t0 := Time.get_ticks_msec()
	for y in 30:
		s.advance(24.0 * 365.0, 6300 + y)
	var ms := Time.get_ticks_msec() - t0
	var cron: Array = s.state.data.cronologia
	var by := {}
	for c in cron:
		if bool(c.get("social", false)):
			by[str(c.tipo)] = int(by.get(str(c.tipo), 0)) + 1
	print("    30 anos (semente 630) em %d s: %s" % [ms / 1000, by])
	print("    pessoas: %d (vivas %d) • grupos: %d (ativos %d)" % [s.instances().size(), s.instances().values().filter(func(r: Dictionary) -> bool: return str(r.get("estado", "ativo")) != "morto").size(), sw.groups.d.size(), sw.groups.active().size()])
	# 1) Uma família cujos filhos cresceram, herdaram um rancor e agiram por ele.
	var acted: Array = cron.filter(func(c: Dictionary) -> bool: return bool(c.get("rancor_herdado", false)))
	check(not acted.is_empty(), "um filho agiu por um rancor herdado (%d): %s" % [acted.size(), acted[0].texto if not acted.is_empty() else "—"])
	var kid := str(acted[0].envolvidos[0]) if not acted.is_empty() else ""
	if not kid.is_empty():
		check((sw.fam(kid).get("pais", []) as Array).size() == 2 and sw.d.herdado.has(kid), "ele nasceu neste universo, de pais conhecidos")
		check(sw.age(kid) >= 16.0, "e cresceu (%d anos)" % int(sw.age(kid)))
		check((sw.d.herdado[kid].get("rancores", []) as Array).size() >= 1, "com o rancor que veio da família")
	check(int(by.get("nascimento", 0)) >= 3 and int(by.get("maioridade", 0)) >= 1, "nasceram filhos (%d) e houve quem chegasse à idade adulta (%d)" % [int(by.get("nascimento", 0)), int(by.get("maioridade", 0))])
	# 2) Um artefato passado por herança.
	var her: Array = cron.filter(func(c: Dictionary) -> bool: return str(c.tipo) == "heranca" and not bool(c.get("disputa", false)) and (c.get("itens", []) as Array).any(func(u: Variant) -> bool: return SocialWeb.notable_item(s.items().get(str(u), {}))))
	check(not her.is_empty(), "um artefato passou por herança (%d): %s" % [her.size(), her[0].texto if not her.is_empty() else "—"])
	# 3) Um grupo que surgiu, recrutou e rachou.
	var gq := func(acao: String) -> Array: return cron.filter(func(c: Dictionary) -> bool: return str(c.get("acao", "")) == acao)
	var founded: Array = gq.call("fundou")
	var joined: Array = gq.call("entrou")
	var splits: Array = cron.filter(func(c: Dictionary) -> bool: return str(c.tipo) == "racha")
	check(not founded.is_empty(), "um grupo surgiu sozinho (%d): %s" % [founded.size(), founded[0].texto if not founded.is_empty() else "—"])
	check(not joined.is_empty(), "recrutou (%d): %s" % [joined.size(), joined[0].texto if not joined.is_empty() else "—"])
	check(not splits.is_empty(), "e rachou (%d): %s" % [splits.size(), splits[0].texto if not splits.is_empty() else "—"])
	if not splits.is_empty():
		var gid := str(splits[0].grupo)
		check(founded.any(func(c: Dictionary) -> bool: return str(c.grupo) == gid) or str(sw.groups.get_group(gid).get("origem", "")) in ["surgiu", "racha"], "o grupo que rachou tinha surgido da vida das pessoas")
	# 4) A biografia de três pessoas contando isso.
	var tellers := []
	if not kid.is_empty():
		tellers.append([kid, "agiu_por_rancor"])
	if not her.is_empty():
		tellers.append([str(her[0].herdeiro), "herdou"])
	if not splits.is_empty():
		tellers.append([str(splits[0].envolvidos[0]), "rachou_grupo"])
	eq(tellers.size(), 3, "três pessoas para contar")
	for t in tellers:
		var bio := sw.biography(str(t[0]))
		var has: bool = (bio.vivido as Array).any(func(f: Dictionary) -> bool: return str(f.tipo) == str(t[1]))
		check(has, "biografia de %s conta: %s" % [bio.nome, (bio.vivido as Array).filter(func(f: Dictionary) -> bool: return str(f.tipo) == str(t[1])).map(func(f: Dictionary) -> String: return "dia %d — %s" % [int(f.dia), str(f.texto)])])
	check(cron.all(func(c: Dictionary) -> bool: return not str(c.get("texto", "")).contains("{")), "nenhuma frase com marcador esquecido em 30 anos")
	eq(s.save(), OK, "o universo de 30 anos salva")
	reg.delete_def(s.universe_id, true)
	wipe(ROOT)


## Conferência da revisão independente (0.9.14 → 0.9.15): achados 1 a 6, 8 e 13.
func test_revisao_lider_que_sai_titulos_velhice_crianca_e_limites_de_grupo() -> void:
	wipe(ROOT)
	var reg := make_registry("fg_rev")
	ForjaUUID.set_test_seed(660)
	var s := _vila(reg, "Vila da Revisão", 2)
	var rid := str(s.regions()[0].id)
	var r2 := str(s.regions()[1].id)
	var p := _folk(s, rid, 14)
	var fora := _folk(s, r2, 2)
	var sw := s.social()
	sw.set_rule("fios_por_regiao", 0)
	sw.set_rule("surgimento", "nunca")
	sw.set_rule("titas", "nunca")
	s.loaded_region = ""
	s.advance(1.0, 1)
	sw.begin_now()
	_ages(sw, p)
	_ages(sw, fora)
	var G := sw.groups
	# 6: máximo de membros na fundação; gente de outra cidade não entra; nem na fundação nem depois.
	var g: Dictionary = G.found("guilda", str(p[0]), rid, {"membros": p.slice(1) + fora, "quieto": true})
	check(not g.is_empty(), "grupo fundado")
	var maxm := int(SocialGroups.cfg().get("max_membros", 8))
	eq(G.members(g).size(), maxm, "a fundação respeita o máximo de membros (%d)" % maxm)
	check(not G.members(g).has(str(fora[0])), "quem mora em outra cidade não entra na fundação")
	G.leave(str(g.id), str(G.members(g)[maxm - 1]), "saiu")
	check(not G.join(str(g.id), str(fora[0]), true), "nem depois")
	check(not G.join(str(g.id), "", true), "ninguém vazio entra")
	# 20/54: criança não entra nem funda.
	sw.d.idade[p[12]] = 12.0
	check(not G.join(str(g.id), str(p[12]), true), "criança não entra em grupo")
	check(G.found("bando", str(p[12]), rid, {"quieto": true}).is_empty(), "criança não funda grupo")
	# 1: líder VIVO que sai — a crônica não fala em morte.
	var lider := str(g.lider)
	var titulo := G.leader_title(g)
	check(titulo in sw.titles(lider), "o líder tem o título")
	var n0 := sw._buf.size()
	G.leave(str(g.id), lider, "saiu")
	var suc := sw._buf.slice(n0).filter(func(c: Dictionary) -> bool: return str(c.tipo) == "sucessao")
	eq(suc.size(), 1, "saída do líder gera uma sucessão")
	if not suc.is_empty():
		check(not str(suc[0].texto).contains("morte"), "sem falar em morte de quem está vivo: %s" % str(suc[0].texto))
	check(not titulo in sw.titles(lider), "quem saiu perde o título")
	var novo := str(g.lider)
	eq(sw.titles(novo).filter(func(t: String) -> bool: return t == titulo).size(), 1, "o novo líder tem o título uma vez só")
	# 2: o líder morre com herdeiro FORA do grupo — o título fica com o novo líder do grupo, não com o herdeiro.
	var herdeiro := str(p[13])
	sw.fam(novo).filhos = [herdeiro]
	sw.fam(herdeiro).pais = [novo]
	sw.add_title(novo, "guardião do poço")
	eq(sw.heir_of(novo), herdeiro, "o herdeiro é o filho, que não é do grupo")
	sw.kill(novo, "", "velhice", rid)
	var depois := str(g.lider)
	check(depois != novo and depois != herdeiro and G.members(g).has(depois), "o grupo escolheu um dos seus")
	check(not titulo in sw.titles(herdeiro), "o herdeiro de fora NÃO vira líder do grupo")
	check("guardião do poço" in sw.titles(herdeiro), "mas herda o título de família")
	eq(sw.titles(depois).filter(func(t: String) -> bool: return t == titulo).size(), 1, "o novo líder recebe o título do cargo, uma vez")
	# 3: morte de velhice não vira rumor de assassinato nem medo do morto.
	var rum: Array = (sw.d.rumores as Array).filter(func(r: Dictionary) -> bool: return novo in (r.get("sobre", SocialWeb._versions(r)[0].sobre) as Array))
	check(not rum.is_empty(), "a morte corre de boca em boca")
	for r in rum:
		check(str(SocialWeb._versions(r)[0].fato) != "matou", "sem o fato 'matou' (%s)" % str(r.tipo))
		var ouvinte := str(p[11])
		var antes := sw.value(ouvinte, novo, "medo") + sw.value(ouvinte, novo, "ressentimento")
		(r.conhecem as Dictionary).erase(ouvinte)
		sw.hear(ouvinte, r)
		near(sw.value(ouvinte, novo, "medo") + sw.value(ouvinte, novo, "ressentimento"), antes, 0.01, "quem ouve não passa a temer nem odiar o morto")
	# 8: jura contra quem morreu acaba.
	sw.d.juras[p[10]] = {"alvo": str(p[9]), "dia": sw._dia, "motivo": ""}
	sw.kill(str(p[9]), "", "velhice", rid)
	check(not sw.d.juras.has(p[10]), "a jura contra quem morreu não fica nos dados")
	# 5: criança não trai, não rouba e ninguém a segue; ninguém rouba o artefato de quem tem 70+.
	var art := str(sw.hand.place_item("base:item.cajado_chamas", rid).uid)
	sw.begin_now()
	_ages(sw, p)
	var dono := str(p[8])
	sw.items._give(dono, art)
	sw.d.idade[p[12]] = 14.0
	sw._betray(str(p[12]), dono)
	eq(str(s.items()[art].portador_inst), dono, "criança de 14 não rouba por traição")
	check(not bool(sw.talk.recruit(str(p[12]), str(p[7])).ok), "adulto não passa a seguir criança")
	sw.d.idade[dono] = 75.0
	s.instances()[p[7]].def = (s.instances()[p[7]].def as Dictionary).duplicate(true)
	s.instances()[p[7]].def.vida = {"personalidade": {"ambicao": 1.0}, "objetivos": []}
	sw._tr_cache = {}
	sw._betray(str(p[7]), dono)
	eq(str(s.items()[art].portador_inst), dono, "o artefato do velho não sai por traição de gente do lugar")
	# 6: quem vai morar em outra cidade deixa o grupo; o teto de grupos segura os rachas.
	var mud := str(G.members(g).filter(func(m: String) -> bool: return m != str(g.lider))[0])
	sw._relocate(mud, r2, rid)
	G._moved_away(g)
	check(not G.members(g).has(mud), "quem se mudou deixou o grupo")
	check(G.of(mud).is_empty(), "e não consta mais em grupo nenhum")
	var maxr := int(SocialGroups.cfg().get("max_por_regiao", 3))
	var rachas := 0
	for k in 10:
		var gg: Dictionary = G.in_region(rid)[0]
		var rest: Array = G.members(gg).filter(func(m: String) -> bool: return m != str(gg.lider))
		if rest.is_empty():
			break
		if not G.split(gg, str(rest[0]), []).is_empty():
			rachas += 1
	check(G.in_region(rid).size() <= maxr + 1, "os rachas param no teto do lugar (%d grupos, teto %d + 1)" % [G.in_region(rid).size(), maxr])
	# 13: esquecer alguém limpa títulos e heranças guardadas.
	sw.add_title(str(p[6]), "título de teste")
	sw.d.herdado = sw.d.get("herdado", {})
	sw.d.herdado[p[6]] = {"rancores": []}
	sw.forget_person(str(p[6]))
	check(sw.titles(str(p[6])).is_empty() and not sw.d.herdado.has(p[6]), "esquecer limpa títulos e heranças")
	sw.end_now()
	# 4: os links "ver na crônica" levam a uma entrada do mesmo assunto.
	sw.set_rule("filhos", "muitos")
	for q in 6:
		s.advance(24.0 * 120.0, 6600 + q)
	var cron: Array = s.state.data.cronologia
	var mapa: Dictionary = sw.cfg.get("feito_cronica", {})
	var links := 0
	for iid in s.instances():
		for f in sw.biography(str(iid)).vivido:
			if int(f.cronica) < 0:
				continue
			links += 1
			var c: Dictionary = cron[int(f.cronica)]
			check(str(iid) in c.envolvidos, "o link cita a pessoa")
			var want: Array = mapa.get(str(f.tipo), [])
			check(want.is_empty() or str(c.tipo) in want, "feito '%s' aponta para entrada do mesmo assunto ('%s')" % [str(f.tipo), str(c.tipo)])
	check(links >= 5, "há links da biografia para a crônica (%d)" % links)
	for c in cron:
		check(not str(c.texto).contains("pela morte de ?") and not str(c.texto).contains(".."), "texto limpo: %s" % str(c.texto))
	reg.delete_def(s.universe_id, true)


## Conferência final da Etapa 6 (0.9.15), achado N3: líder que morre sendo o ÚLTIMO membro —
## o título acaba com o grupo, não vai para o herdeiro.
func test_revisao_titulo_de_grupo_extinto_nao_vai_para_herdeiro() -> void:
	wipe(ROOT)
	var reg := make_registry("fg_rev2")
	ForjaUUID.set_test_seed(661)
	var s := _vila(reg, "Vila do Último", 2)
	var rid := str(s.regions()[0].id)
	var p := _folk(s, rid, 4)
	var sw := s.social()
	sw.set_rule("fios_por_regiao", 0)
	sw.set_rule("surgimento", "nunca")
	sw.set_rule("titas", "nunca")
	s.loaded_region = ""
	s.advance(1.0, 1)
	sw.begin_now()
	_ages(sw, p)
	_marry(sw, str(p[0]), str(p[1]))
	var G := sw.groups
	var g: Dictionary = G.found("guilda", str(p[0]), rid, {"membros": [str(p[2])], "quieto": true})
	check(not g.is_empty(), "grupo fundado")
	var titulo := G.leader_title(g)
	G.leave(str(g.id), str(p[2]), "saiu")
	eq(G.members(g).size(), 1, "sobrou só o líder")
	check(titulo in sw.titles(str(p[0])), "que tem o título")
	eq(sw.heir_of(str(p[0])), str(p[1]), "o herdeiro é o cônjuge, de fora do grupo")
	sw.kill(str(p[0]), "", "velhice", rid)
	sw.end_now()
	check(not bool(g.get("ativo", true)), "sem ninguém, o grupo acabou")
	for k in p:
		check(not titulo in sw.titles(str(k)), "ninguém fica com o título do grupo extinto (%s)" % sw.nome(str(k)))

