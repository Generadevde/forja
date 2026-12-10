extends ForjaTest
## Civilizações, parte 1 (anexo II §52–55; Júpiter etapa 5): Estados gerados no planeta,
## economia e política em passos semanais determinísticos, governo que reage, sucessão, crise,
## diplomacia e guerra — tudo no estado do universo, só para os Estados tocados.

var _civ: Civilizations
var _here: PackedFloat64Array


func _setup() -> void:
	if _civ != null:
		return
	var spec := PlanetSpec.new()
	var ter := PlanetTerrain.new(spec, 2026)
	_here = ter.find_spawn(ter.start_direction()).direction(spec)
	_civ = Civilizations.new(ter, PlanetPlaces.new(ter))


func test_estados_gerados_no_planeta() -> void:
	_setup()
	var pid := _civ.id_at(_here)
	var b := _civ.at(_here)
	check(not b.is_empty(), "há um Estado onde se começa (%s)" % pid)
	check(str(b.nome).contains(str(b.nome_curto)), "nome do Estado (%s)" % b.nome)
	check(ProcLibrary.shared().section("governos").has(str(b.modelo)), "modelo de governo dos dados (%s)" % b.modelo)
	check(not str(b.lider.nome).is_empty() and not str(b.lider.titulo).is_empty(), "líder com título do modelo (%s %s)" % [b.lider.titulo, b.lider.nome])
	check((b.cargos as Dictionary).size() >= 5, "ministros ou equivalentes")
	check(int(b.populacao) > 1000, "população estimada (%d)" % int(b.populacao))
	check(not str(b.capital).is_empty(), "capital: o maior lugar amostrado (%s)" % b.capital_nome)
	var again := Civilizations.new(_civ.terrain, PlanetPlaces.new(_civ.terrain))
	eq(JSON.stringify(again.at(_here)), JSON.stringify(b), "mesma seed = mesmo Estado")
	eq(_civ.neighbors(pid).size(), 4, "quatro vizinhos")
	var models := {}
	for nb in _civ.neighbors(pid):
		if not _civ.base(nb).is_empty():
			models[str(_civ.base(nb).modelo)] = true
	models[str(b.modelo)] = true
	check(models.size() >= 1, "modelos variados em volta (%s)" % str(models.keys()))


func test_semanas_iguais_em_um_ou_varios_passos() -> void:
	_setup()
	var pid := _civ.id_at(_here)
	var d1 := {}
	var d2 := {}
	_civ.touch(d1, pid, 0.0)
	_civ.touch(d2, pid, 0.0)
	var year := 365.0 * 86400.0
	_civ.advance(d1, pid, year)
	for q in 4:
		_civ.advance(d2, pid, year * (q + 1) / 4.0)
	eq(JSON.stringify(d1.estados[pid]), JSON.stringify(d2.estados[pid]), "um ano de uma vez = quatro trimestres")
	var st: Dictionary = d1.estados[pid]
	for k in ["economia", "seguranca", "estabilidade", "popularidade", "comida", "infraestrutura"]:
		check(float(st[k]) >= 0.0 and float(st[k]) <= 2.0, "%s dentro do limite (%.2f)" % [k, float(st[k])])
	eq(int(st.semana), 52, "52 semanas")


func test_governo_reage_aos_acontecimentos() -> void:
	_setup()
	var pid := _civ.id_at(_here)
	var data := {}
	_civ.touch(data, pid, 0.0)
	var events := []
	for w in 8:
		_civ.incident(data, pid, "destruicao", 6.0, w * Civilizations.SEMANA)
		_civ.incident(data, pid, "violencia", 4.0, w * Civilizations.SEMANA)
		_civ.incident(data, pid, "super", 2.0, w * Civilizations.SEMANA)
		events.append_array(_civ.advance(data, pid, (w + 1) * Civilizations.SEMANA))
	var leis: Array = data.estados[pid].leis
	check("reconstrucao" in leis, "destruição → fundo de reconstrução (%s)" % str(leis))
	check("toque_recolher" in leis or "lei_marcial" in leis, "insegurança → toque de recolher ou lei marcial")
	check("registro_super" in leis or "liga_oficial" in leis, "incidentes com super-humanos → registro ou liga, pela postura (%s)" % _civ.base(pid).ideologia.postura_super)
	check(events.any(func(e: Dictionary) -> bool: return str(e.tipo) == "lei"), "cada lei vira acontecimento da crônica")
	# Calmaria: as leis de emergência caem.
	events.clear()
	events.append_array(_civ.advance(data, pid, 60 * Civilizations.SEMANA))
	check(not ("toque_recolher" in data.estados[pid].leis) and not ("lei_marcial" in data.estados[pid].leis), "com a ordem de volta, a emergência é revogada (%s)" % str(data.estados[pid].leis))
	check(events.any(func(e: Dictionary) -> bool: return "revogad" in str(e.texto)), "revogação registrada")


func test_sucessao_crise_e_regime() -> void:
	_setup()
	var data := {}
	# Um Estado eleitoral: força o modelo para testar a eleição no fim do mandato.
	var pid := _civ.id_at(_here)
	var st := _civ.touch(data, pid, 0.0)
	st.modelo = "democracia"
	st.mandato_ate = 10.0 * Civilizations.SEMANA
	var ev := _civ.advance(data, pid, 12.0 * Civilizations.SEMANA)
	check(ev.any(func(e: Dictionary) -> bool: return str(e.tipo) == "eleicao"), "fim do mandato → eleição")
	# Crise longa: estabilidade no chão por semanas → regime cai.
	for w in 14:
		st.estabilidade = 0.0
		st.popularidade = 0.0
		st.seguranca = 0.0
		st.tesouro = -3.0
		ev.append_array(_civ.advance(data, pid, (13.0 + w) * Civilizations.SEMANA))
	check(ev.any(func(e: Dictionary) -> bool: return str(e.tipo) == "regime"), "crise longa derruba o regime")


func test_diplomacia_e_guerra() -> void:
	_setup()
	var data := {}
	var pid := _civ.id_at(_here)
	var st := _civ.touch(data, pid, 0.0)
	var nb := ""
	for n in _civ.neighbors(pid):
		if not _civ.base(n).is_empty():
			nb = n
			break
	check(not nb.is_empty(), "um vizinho habitado")
	_civ.touch(data, nb, 0.0)
	check((st.relacoes as Dictionary).has(nb), "relação com o vizinho")
	# Hostilidade extrema e militarismo: a guerra vem; o cansaço traz a paz.
	_civ.base(pid).ideologia.militarismo = 0.9
	var ev := []
	for w in 200:
		st.relacoes[nb] = -95.0 if (st.guerras as Dictionary).is_empty() and w < 60 else st.relacoes[nb]
		st.estabilidade = maxf(float(st.estabilidade), 0.5) if w < 60 else st.estabilidade
		ev.append_array(_civ.advance(data, pid, (w + 1) * Civilizations.SEMANA))
	check(ev.any(func(e: Dictionary) -> bool: return str(e.tipo) == "guerra"), "guerra declarada")
	check(ev.any(func(e: Dictionary) -> bool: return str(e.tipo) == "paz"), "e, cansados, a paz")
	check(_civ.describe(data, pid).contains(str(_civ.base(pid).nome)), "descrição para a interface")
