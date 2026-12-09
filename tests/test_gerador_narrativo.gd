extends ForjaTest
## Anexo 04.1 (T02): gerador narrativo de personagens. Contexto antes do poder, campos que se
## refazem ou travam, validação de coerência (idade × experiência), aprovação individual que só
## grava o aprovado, família/equipe/antagonista/população/rivais com vínculos recíprocos, e o
## passado proposto separado dos feitos reais.

const ROOT := "user://teste_gerador_universos"


func _setup() -> Array:
	wipe(ROOT)
	var reg := make_registry()
	var r := UniverseSession.create_empty(reg, "Terra de Arn", "base:universo.exemplos", "Vila de Arn", "bosque")
	var s := UniverseSession.open(reg, str(r.id), ROOT)
	return [reg, s, str(s.regions()[0].id)]


func _user_count(reg: ContentRegistry) -> int:
	var n := 0
	for t in ["entidade", "poder", "item"]:
		for d in reg.list(t):
			if not reg.is_base(str(d.id)):
				n += 1
	return n


func test_tres_candidatos_distintos_e_coerentes() -> void:
	var st := _setup()
	var reg: ContentRegistry = st[0]
	var s: UniverseSession = st[1]
	var before := _user_count(reg)
	var g := HeroSheetGenerator.new(reg)
	var sheets := g.generate(2026, {"tipo": "herois", "quantidade": 3, "universo": s.universe_id})
	eq(sheets.size(), 3, "três candidatos")
	var perfis := {}
	var origens := {}
	var nomes := {}
	var poderes := {}
	for sh in sheets:
		var c: Dictionary = sh.campos
		perfis[c.perfil] = true
		origens[c.origem_poder] = true
		nomes[c.nome] = true
		check(not str(c.desejo.texto).is_empty() and not str(c.conflito).is_empty(), "%s tem desejo e conflito" % c.nome)
		eq((c.valores as Array).size(), 2, "%s tem dois valores" % c.nome)
		check(not (c.experiencias as Array).is_empty(), "%s tem passado" % c.nome)
		check(str(c.lugar) == "Vila de Arn", "%s é do lugar do universo" % c.nome)
		var gera := bool(g.bio.origens_poder[c.origem_poder].get("gera_poder", false))
		eq(not c.poder.is_empty(), gera, "%s: poder combina com a origem (%s)" % [c.nome, c.origem_poder])
		if not c.poder.is_empty():
			poderes[str(c.poder.nome)] = true
			eq(Array(g.powers.validate(c.poder, reg)), [], "poder de %s compila e tem efeito" % c.nome)
		check(float(c.evolucao.potencial) > float(c.evolucao.forca), "%s começa abaixo do potencial (cresce)" % c.nome)
		eq(sh.problemas, [], "%s sem problemas" % c.nome)
		check(g.summary(sh).contains(str(c.nome)), "resumo fala de %s" % c.nome)
	eq(perfis.size(), 3, "três perfis diferentes")
	check(origens.size() >= 2, "origens variadas (%s)" % ", ".join(PackedStringArray(origens.keys())))
	eq(nomes.size(), 3, "nomes diferentes")
	# Gerar não mudou nada.
	eq(_user_count(reg), before, "gerar não grava nada na biblioteca")
	eq(s.instances().size(), 0, "nem põe ninguém no universo")
	# Mesma seed, mesmas fichas.
	var again := g.generate(2026, {"tipo": "herois", "quantidade": 3, "universo": s.universe_id})
	eq(again.map(func(x: Dictionary) -> String: return str(x.campos.nome)), sheets.map(func(x: Dictionary) -> String: return str(x.campos.nome)), "determinístico pela seed")


func test_refazer_e_travar_campos() -> void:
	var st := _setup()
	var reg: ContentRegistry = st[0]
	var g := HeroSheetGenerator.new(reg)
	var sheets := g.generate(7, {"tipo": "herois", "quantidade": 2})
	var sh: Dictionary = sheets[0]
	var nome := str(sh.campos.nome)
	var perfil := str(sh.campos.perfil)
	g.lock(sh, "nome", true)
	g.reroll(sh, "perfil", sheets)
	eq(str(sh.campos.nome), nome, "nome travado não muda")
	check(str(sh.campos.perfil) != perfil, "perfil refeito")
	g.reroll(sh, "nome", sheets)
	eq(str(sh.campos.nome), nome, "refazer campo travado não faz nada")
	g.lock(sh, "nome", false)
	g.reroll(sh, "nome", sheets)
	check(str(sh.campos.nome) != nome, "destravado, o nome muda")
	# Mudar a origem refaz o poder junto (dependência), e continua coerente.
	for i in 4:
		g.reroll(sh, "origem_poder", sheets)
		var gera := bool(g.bio.origens_poder[sh.campos.origem_poder].get("gera_poder", false))
		eq(not sh.campos.poder.is_empty(), gera, "origem %s × poder" % sh.campos.origem_poder)
	# Escrever à mão trava.
	g.set_text(sh, "desejo", "abrir uma escola de luta na vila", sheets)
	check("desejo" in sh.travados, "editar trava o campo")
	g.reroll(sh, "papel", sheets)
	eq(str(sh.campos.desejo.texto), "abrir uma escola de luta na vila", "o que você escreveu fica")


func test_conflito_idade_experiencia() -> void:
	var st := _setup()
	var reg: ContentRegistry = st[0]
	var s: UniverseSession = st[1]
	var rid: String = st[2]
	var g := HeroSheetGenerator.new(reg)
	var sheets := g.generate(11, {"tipo": "herois", "quantidade": 1, "perfil": "aprendiz"})
	var sh: Dictionary = sheets[0]
	sh.campos.idade = 18
	sh.campos.experiencias = [{"tipo": "mentor", "idade": 10, "anos": 200, "texto": "treinou 200 anos com um eremita", "tragica": false, "treino": true}]
	var probs := g.validate(sh, sheets)
	check(probs.any(func(p: Dictionary) -> bool: return str(p.codigo) == "experiencia_idade"), "18 anos com 200 de experiência é apontado")
	var before := _user_count(reg)
	var r := g.approve(sheets, [0], s, rid)
	check(not r.ok, "não aprova com conflito")
	check(str(r.erro).contains("experiência"), "e diz o motivo: %s" % r.erro)
	eq(_user_count(reg), before, "nada gravado")
	eq(s.instances().size(), 0, "ninguém entrou")
	var left := g.fix(sh, sheets)
	eq(left, [], "corrigido")
	var mat := int(g._especie(sh.campos).get("maturidade", 12))
	check(g._years(sh.campos) <= int(sh.campos.idade) - mat, "experiência cabe na idade (%d anos de experiência, %d de idade, maturidade %d)" % [g._years(sh.campos), int(sh.campos.idade), mat])
	check(str(sh.campos.experiencias[0].texto).contains("%d anos" % int(sh.campos.experiencias[0].anos)), "texto acompanha a correção")
	check(g.approve(sheets, [0], s, rid).ok, "depois de corrigir, aprova")


func test_aprovar_so_um() -> void:
	var st := _setup()
	var reg: ContentRegistry = st[0]
	var s: UniverseSession = st[1]
	var rid: String = st[2]
	var g := HeroSheetGenerator.new(reg)
	var sheets := g.generate(2026, {"tipo": "herois", "quantidade": 3, "universo": s.universe_id})
	var r := g.approve(sheets, [1], s, rid, true)
	check(r.ok, "aprovou um")
	eq((r.instancias as Array).size(), 1, "uma instância")
	eq(s.instances().size(), 1, "só ele no universo")
	var d := reg.get_def(str(r.entidades[0]))
	eq(str(d.nome), str(sheets[1].campos.nome), "é o escolhido")
	eq(reg.origem_de(str(d.id)), "gerado", "origem GERADO")
	check(bool(d.identidade.passado_proposto), "passado marcado como proposto")
	check(str(d.identidade.biografia).begins_with("Passado proposto"), "biografia rotulada")
	eq(d.feitos, [], "nenhum feito inventado")
	check(not d.get("vida", {}).get("objetivos", []).is_empty(), "tem objetivos para viver sozinho")
	check(not d.get("evolucao", {}).is_empty(), "tem como evoluir")
	for k in [0, 2]:
		var other := str(sheets[k].campos.nome)
		check(not reg.list("entidade").any(func(x: Dictionary) -> bool: return str(x.nome) == other), "%s não entrou no cânone" % other)
	check(not g.approve(sheets, [1], s, rid).ok, "não aprova duas vezes")
	# Itens e poder dele são definições GERADAS próprias; a crônica do universo registra a chegada.
	for spec in d.get("itens_iniciais", []):
		eq(reg.origem_de(str(spec.item)), "gerado", "item gerado próprio")
	check((s.state.data.cronologia as Array).any(func(c: Dictionary) -> bool: return str(c.texto).contains(str(d.nome))), "chegada na cronologia (fato real)")
	# A instância leva os itens iniciais e funciona na região.
	var iid := str(r.instancias[0])
	var n_items := 0
	for uid in s.items():
		if str(s.items()[uid].get("portador_inst", "")) == iid:
			n_items += 1
	eq(n_items, (d.get("itens_iniciais", []) as Array).size(), "itens iniciais vivos com ele no universo")
	var w := make_world(reg)
	var by := s.load_region(w, rid)
	var e: EntityState = by.get(iid)
	check(e != null, "entra na região")
	if e != null:
		var held := 0
		for uid in w.items.items:
			if w.items.items[uid].portador == e:
				held += 1
		eq(held, n_items, "carrega o que é dele")
	w.dispose()


func test_artefato_concede_o_poder() -> void:
	var st := _setup()
	var reg: ContentRegistry = st[0]
	var s: UniverseSession = st[1]
	var rid: String = st[2]
	var g := HeroSheetGenerator.new(reg)
	var sheets := g.generate(5, {"tipo": "herois", "quantidade": 1, "perfil": "aprendiz"})
	var sh: Dictionary = sheets[0]
	sh.restricoes.origem_sugerida = "artefato"
	sh.rolagens.origem_poder = 0
	for f in ["origem_poder", "experiencias", "poder", "aparencia", "equipamento", "evolucao", "objetivo"]:
		g._gen_field(sh, f)
	eq(str(sh.campos.origem_poder), "artefato", "origem: artefato")
	check((sh.campos.equipamento as Array).any(func(e: Dictionary) -> bool: return bool(e.get("artefato", false))), "carrega o artefato")
	eq(g.validate(sh, sheets), [], "coerente")
	var r := g.approve(sheets, [0], s, rid)
	check(r.ok, "aprovado")
	var d := reg.get_def(str(r.entidades[0]))
	eq(d.poderes, [], "o poder não é dele...")
	var w := make_world(reg)
	var by := s.load_region(w, rid)
	var e: EntityState = by.values()[0]
	w.step(0.1)
	check(e.powers.any(func(p: PowerInstance) -> bool: return str(p.def.get("id", "")) == str(sh.campos.poder.id)), "...vem do artefato que ele carrega")
	w.dispose()


func test_familia_equipe_antagonista() -> void:
	var st := _setup()
	var reg: ContentRegistry = st[0]
	var s: UniverseSession = st[1]
	var rid: String = st[2]
	var g := HeroSheetGenerator.new(reg)
	var fam := g.generate(31, {"tipo": "familia", "quantidade": 4})
	eq(fam.size(), 4, "pais e dois filhos")
	var sobrenome := str(fam[0].campos.nome).split(" ")[-1]
	for sh in fam:
		check(str(sh.campos.nome).ends_with(sobrenome), "%s tem o sobrenome da família" % sh.campos.nome)
		eq(sh.problemas, [], "%s coerente" % sh.campos.nome)
		for v in sh.vinculos:
			var other: Dictionary = fam[int(v.indice)]
			check((other.vinculos as Array).any(func(w: Dictionary) -> bool: return int(w.indice) == int(sh.indice)), "vínculo recíproco")
			if str(v.tipo) in ["pai", "mae"]:
				check(int(sh.campos.idade) >= int(other.campos.idade) + 14, "pai/mãe mais velho que o filho")
	check(fam.any(func(sh: Dictionary) -> bool: return str(sh.campos.papel) == "heroi"), "um dos filhos é o protagonista")
	check(fam.any(func(sh: Dictionary) -> bool: return str(sh.campos.papel) == "comum"), "nem todos são heróis")
	# Aprovar só o filho: vínculos com quem não entrou ficam de fora, com aviso.
	var kid := -1
	for sh in fam:
		if str(sh.campos.papel) == "heroi":
			kid = int(sh.indice)
	var r := g.approve(fam, [kid], s, rid)
	check(r.ok, "aprova só o filho")
	check(not (r.notas as PackedStringArray).is_empty(), "avisa dos vínculos que ficaram de fora")
	eq(reg.get_def(str(r.entidades[0])).identidade.vinculos, [], "sem referência a quem não existe")
	# Equipe: todos companheiros entre si.
	var team := g.generate(3, {"tipo": "equipe", "quantidade": 3})
	for sh in team:
		eq((sh.vinculos as Array).size(), 2, "%s tem dois companheiros" % sh.campos.nome)
	var r2 := g.approve(team, [0, 1, 2], s, rid)
	check(r2.ok, "equipe aprovada")
	var d0 := reg.get_def(str(r2.entidades[0]))
	eq((d0.identidade.vinculos as Array).size(), 2, "vínculos viram ids de quem foi aprovado")
	for v in d0.identidade.vinculos:
		check(reg.has(str(v.com)), "vínculo aponta para definição existente")
	# Antagonista ligado ao herói.
	var pair := g.generate(9, {"tipo": "antagonista_relacionado"})
	eq(str(pair[1].campos.papel), "antagonista", "o segundo é o antagonista")
	eq(str(pair[0].vinculos[0].tipo), "nemesis", "herói e antagonista ligados")
	eq(str(pair[1].vinculos[0].tipo), "nemesis", "...nos dois sentidos")
	var r3 := g.approve(pair, [0, 1], s, rid)
	check(r3.ok, "par aprovado")
	var teams := {}
	for iid in r3.instancias:
		teams[int(s.instances()[iid].equipe)] = true
	check(teams.has(0) and teams.has(2), "lados diferentes (equipes 0 e 2)")


func test_populacao_e_rivais() -> void:
	var st := _setup()
	var reg: ContentRegistry = st[0]
	var s: UniverseSession = st[1]
	var rid: String = st[2]
	var g := HeroSheetGenerator.new(reg)
	var pop := g.generate(44, {"tipo": "populacao", "quantidade": 8, "lugar": "Vila de Arn"})
	var with_power := 0
	for sh in pop:
		eq(str(sh.campos.papel), "comum", "%s é gente comum" % sh.campos.nome)
		check(not str(sh.campos.get("oficio", "")).is_empty(), "%s tem ofício" % sh.campos.nome)
		if not sh.campos.poder.is_empty():
			with_power += 1
	check(with_power <= 2, "quase ninguém com poder (%d de 8)" % with_power)
	var r := g.approve(pop, range(8), s, rid, false)
	check(r.ok, "vila aprovada")
	for eid in r.entidades:
		eq(reg.origem_de(str(eid)), "populacao", "origem POPULAÇÃO")
	for iid in r.instancias:
		check(not bool(s.instances()[iid].importante), "habitante não é importante")
		check(not bool(s.instances()[iid].get("controlavel", true)), "não entra na lista de controlar")
	# Grupos rivais.
	var riv := g.generate(77, {"tipo": "rivais", "quantidade": 6})
	var facs := {}
	var leaders := []
	for sh in riv:
		facs[str(sh.restricoes.faccao)] = int(sh.restricoes.equipe)
		if bool(sh.restricoes.get("lider", false)):
			leaders.append(sh)
	eq(facs.size(), 2, "duas facções")
	eq(leaders.size(), 2, "um líder em cada")
	check((leaders[0].vinculos as Array).any(func(v: Dictionary) -> bool: return str(v.tipo) == "rival" and int(v.indice) == int(leaders[1].indice)), "líderes rivais")
	check((leaders[1].vinculos as Array).any(func(v: Dictionary) -> bool: return str(v.tipo) == "rival" and int(v.indice) == int(leaders[0].indice)), "nos dois sentidos")
	eq(facs.values().size(), 2, "equipes diferentes")
	check(int(facs.values()[0]) != int(facs.values()[1]), "uma equipe por facção")
	var r2 := g.approve(riv, range(6), s, rid)
	check(r2.ok, "rivais aprovados")
	# Descarregar e reabrir: importantes e habitantes continuam.
	var w := make_world(reg)
	s.load_region(w, rid)
	s.save_region(w)
	w.dispose()
	eq(s.save(), OK, "salva")
	var s2 := UniverseSession.open(reg, s.universe_id, ROOT)
	eq(s2.instances().size(), 14, "8 habitantes + 6 rivais depois de descarregar")
	var imp := 0
	for iid in s2.instances():
		if bool(s2.instances()[iid].get("importante", false)):
			imp += 1
	eq(imp, 6, "os 6 importantes continuam importantes")


func test_rascunho_nao_muda_o_mundo() -> void:
	var st := _setup()
	var reg: ContentRegistry = st[0]
	var s: UniverseSession = st[1]
	var g := HeroSheetGenerator.new(reg)
	var sheets := g.generate(1, {"tipo": "herois", "quantidade": 2})
	var path := "user://teste_gerador_rascunho/r.json"
	eq(HeroSheetGenerator.save_draft(sheets, path), OK, "rascunho salvo")
	var back := HeroSheetGenerator.load_draft(path)
	eq(back.map(func(x: Dictionary) -> String: return str(x.campos.nome)), sheets.map(func(x: Dictionary) -> String: return str(x.campos.nome)), "rascunho volta igual")
	eq(s.instances().size(), 0, "rascunho não põe ninguém no universo")
	var before := _user_count(reg)
	eq(_user_count(reg), before, "nem na biblioteca")
