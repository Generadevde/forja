extends ForjaTest
## Fundação da usabilidade (cap. 31): ajuda vinda dos dados, busca por finalidade,
## exemplos válidos e "como corrigir" para as mensagens de validação.

func test_tudo_tem_explicacao() -> void:
	HelpIndex.reset()
	var reg := make_registry("aj1")
	var all := HelpIndex.entries(reg)
	for t in NodeCatalog.all_types():
		var e := HelpIndex.find(t, reg)
		check(not e.is_empty() and str(e.texto).length() > 10, "nó %s tem explicação" % t)
	var d := HelpIndex.data()
	for a in EventDirector.ACTIONS:
		check(d.acoes.has(a), "ação %s tem explicação e exemplo" % a)
	for c in EventDirector.CONDITIONS:
		check(d.condicoes.has(c), "condição %s tem explicação e exemplo" % c)
	for g in EventDirector.TRIGGERS:
		check(d.gatilhos.has(g), "gatilho %s tem explicação e exemplo" % g)
	for k in d.telas:
		check(not str(d.telas[k].texto).is_empty(), "tela %s tem ajuda" % k)
	for t in HelpIndex.essentials():
		check(NodeCatalog.has_type(str(t)), "essencial %s existe no catálogo" % t)
	var used := 0
	for t in NodeCatalog.all_types():
		if not (HelpIndex.find(t, reg).get("exemplos_grafos", []) as Array).is_empty():
			used += 1
	print("    ajuda: %d entradas; %d de %d nós têm exemplo de uso em grafos da biblioteca" % [all.size(), used, NodeCatalog.all_types().size()])
	check(used >= 40, "a maioria dos nós tem exemplo de uso (%d)" % used)


## Os exemplos das ações e condições passam na validação do formulário (não ensinam errado).
func test_exemplos_validos() -> void:
	var reg := make_registry("aj2")
	var m := EventModel.blank("Exemplos")
	m.set_item("participantes", 0, "papel", "herois")
	for extra in ["ameaca", "chefe", "civis", "chegante", "vilao"]:
		var i := m.add_participant()
		m.set_item("participantes", i, "papel", extra)
		m.set_item("participantes", i, "entidade", "base:entidade.boneco")
	m.add_stage("furia")
	m.add_stage("presagio")
	m.add_stage("chegada")
	m.add_outcome("vitoria")
	var acts: Array = []
	for k in HelpIndex.data().acoes:
		acts.append(HelpIndex.data().acoes[k].exemplo)
	m.set_item("etapas", 0, "acoes", acts)
	var exits: Array = []
	for k in HelpIndex.data().condicoes:
		var c: Dictionary = HelpIndex.data().condicoes[k].exemplo
		exits.append({"quando": c, "para": "furia"})
	m.set_item("etapas", 0, "saidas", exits)
	var probs := m.validate(reg)
	check(probs.is_empty(), "exemplos da ajuda são válidos: %s" % [probs])


func test_busca_por_nome_e_finalidade() -> void:
	var reg := make_registry("aj3")
	var cases := {"empurrar": "op.empurrar", "voltar no tempo": "op.voltar_no_tempo", "aplicar estado": "op.aplicar_estado",
		"Curar": "op.curar", "portal": "op.abrir_portal", "congelar": "estado:congelado", "teleportar": "op.teleportar", "fala": "acao:fala"}
	for q in cases:
		var ids := HelpIndex.search(str(q), reg, 8).map(func(e: Dictionary) -> String: return str(e.id))
		check(str(cases[q]) in ids, "busca '%s' encontra %s (%s)" % [q, cases[q], ids])
	check(HelpIndex.search("xyzwq", reg).is_empty(), "busca sem sentido não inventa resultado")


## Mensagens reais dos validadores ganham "como corrigir".
func test_como_corrigir() -> void:
	var reg := make_registry("aj4")
	var msgs: Array[String] = []
	var m := EventModel.blank("Quebrado")
	m.set_json("etapas", 1, "acoes", "[{\"acao\": \"voar\"}, {\"acao\": \"fala\", \"quem\": \"fantasma\"}]")
	m.set_json("etapas", 0, "saidas", "[{\"quando\": {\"tipo\": \"magia\"}, \"para\": \"nada\"}]")
	m.set_item("participantes", 0, "entidade", "base:entidade.nao_existe")
	msgs.append_array(m.validate(reg))
	msgs.append(m.set_json("etapas", 0, "acoes", "[{oops"))
	var u := UniverseModel.from_def(reg.get_def("base:universo.exemplos"))
	u.add_modifier("lento", "inexistente", "multiplicar", 1.0)
	u.set_state_field("resfriado", "ao_atingir_pilhas", {"9": "congelado"})
	msgs.append_array(u.validate())
	var g := GraphModel.blank("x")
	msgs.append(g.link("ini", "proximo", g.add_node("ctx.conjurador", Vector2.ZERO), "fluxo"))
	var l := g.add_node("op.lancar", Vector2.ZERO)
	g.link("ini", "proximo", l, "fluxo")
	for p in g.compile().avisos:
		msgs.append(str(p.msg))
	var missing := PackedStringArray()
	for msg in msgs:
		if str(msg).is_empty():
			continue
		if HelpIndex.fix_hint(str(msg)).is_empty():
			missing.append(str(msg))
	check(msgs.size() >= 8, "mensagens coletadas (%d)" % msgs.size())
	check(missing.is_empty(), "toda mensagem tem 'como corrigir' (faltam: %s)" % [missing])
