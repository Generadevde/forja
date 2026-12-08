extends ForjaTest
## Segurança e consistência (cap. 32, seção 47): o que ainda não tinha teste próprio.

func test_valores_invalidos_e_explosao_numerica() -> void:
	var w := make_world()
	var j := w.spawn("base:entidade.jhon_black", Vector3.ZERO, 0, "nenhum")
	var f0 := j.props.num("forca")
	j.props.set_base("forca", NAN)
	near(j.props.num("forca"), f0, 0.0001, "NaN não entra")
	j.props.set_base("forca", INF)
	check(not is_inf(j.props.num("forca")) and j.props.num("forca") > 1.0e6, "infinito vira o teto técnico finito (%s)" % j.props.num("forca"))
	j.props.add_base("integridade", -INF)
	check(not is_nan(j.props.num("integridade")), "integridade continua um número")
	var a := w.spawn("base:entidade.adaptavel", Vector3(5, 0, 0), 1, "nenhum")
	for k in 3000:
		w.combat.damage(a, 1.0e9, null, "fogo", "teste")
		a.state = "ativo"
		a.props.set_base("integridade", a.props.max_value("integridade"))
	check(not is_nan(a.props.num("resistencia_fogo")) and a.props.num("resistencia_fogo") <= 300.0 + 0.001, "adaptação limitada mesmo sob dano absurdo")
	w.dispose()


func test_gatilho_que_se_dispara_nao_trava() -> void:
	var w := make_world()
	# Item que, ao levar impacto, explode em volta — inclusive nele mesmo: recursão limitada.
	var d := {"id": "", "tipo": "item", "nome": "Bomba teimosa", "corpo": {"forma": "item", "altura": 0.3, "largura": 0.3},
		"propriedades": {"massa": {"base": 1}, "integridade_max": {"base": 1.0e6}, "integridade": {"base": 1.0e6},
			"explosoes": {"tipo": "float", "base": 0, "min": 0, "max": 1.0e9}},
		"gatilhos": [{"quando": "ao_receber_impacto", "acoes": [{"acao": "ajustar", "alvo": "item", "chave": "explosoes", "somar": 1},
			{"acao": "dano_area", "papel": "corpo", "raio": 3.0, "dano": 10}]}]}
	var it := w.items.create(d, Vector3.ZERO)
	w.combat.damage(it.entidade, 5.0, null, "impacto", "teste")
	var n := it.props.num("explosoes")
	check(n >= 1.0 and n <= 32.0, "explodiu, mas parou (%d vezes): profundidade limitada" % int(n))
	w.dispose()


func test_save_corrompido_e_referencias() -> void:
	wipe("user://teste_consist")
	var s := UniverseSession.open(make_registry(), "base:universo.exemplos", "user://teste_consist")
	var iid := s.add_instance("base:entidade.aprendiz", "varn")
	eq(s.save(), OK, "salva")
	s.instances()[iid].props.base.forca = 77.0
	eq(s.save(), OK, "salva de novo (o anterior vira cópia de segurança)")
	var path := UniverseState.dir_for("base:universo.exemplos", "user://teste_consist").path_join("estado.json")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("{ isto não é json")
	f = null
	var s2 := UniverseSession.open(make_registry(), "base:universo.exemplos", "user://teste_consist")
	check(s2.instances().has(iid), "arquivo corrompido: recupera da cópia de segurança")
	# Definição que sumiu da biblioteca: a instância usa a cópia própria.
	var rec: Dictionary = s2.instances()[iid]
	rec.def_id = "base:entidade.nao_existe_mais"
	var w := make_world()
	s2.load_region(w, "varn")
	var found := false
	for e in w.entities:
		if str(e.memory.get("inst_id", "")) == iid:
			found = true
	check(found, "instância sem definição na biblioteca continua existindo pela cópia própria")
	# Item com definição desconhecida e sem cópia: problema relatado, nada quebra.
	var probs := w.items.add_from_list([{"uid": "it_x", "def_id": "base:item.fantasma", "estado": "mundo", "pos": [0, 0, 0]}], {})
	check(probs.size() == 1 and probs[0].contains("sem definição"), "item sem definição é recusado com motivo")
	w.dispose()
	wipe("user://teste_consist")
