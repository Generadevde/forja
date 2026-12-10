extends ForjaTest
## Revisão pedida: poderes fora da base comum (nomes genéricos, nada de personagem de franquia),
## cada um só em DADOS (grafos do catálogo) e testado pelo EFEITO: intangibilidade, mudar de
## tamanho, absorver poderes, duplicação, controle da vontade, probabilidade, reflexão,
## anulação e densidade. Personagem de exemplo: Anomalia (base:entidade.anomalia).


func _anomalia(w: SimWorld, pos: Vector3 = Vector3.ZERO, team: int = 0) -> EntityState:
	var e := w.spawn("base:entidade.anomalia", pos, team, "nenhum")
	for p in e.powers:
		check(p.report.is_empty(), "%s compila: %s" % [p.def.nome, p.report])
	e.props.set_base("energia_max", 100000.0)
	e.props.set_base("energia", 100000.0)
	e.props.set_base("resistencia", 0.0)
	e.props.add_modifier({"chave": "integridade@regen", "op": "sobrescrever", "valor": 0, "fonte": "teste"})
	return e


func _foe(w: SimWorld, pos: Vector3, team: int = 1, controller: String = "nenhum") -> EntityState:
	var t := w.spawn("base:entidade.jhon_black", pos, team, controller)
	t.props.set_base("resistencia", 0.0)
	t.props.add_modifier({"chave": "integridade@regen", "op": "sobrescrever", "valor": 0, "fonte": "teste"})
	return t


func _use(e: EntityState, power_id: String, verb: String) -> Dictionary:
	for i in e.powers.size():
		if str(e.powers[i].def.get("id", "")) == "base:poder." + power_id:
			e.active_power = i
			var r: Dictionary = e.powers[i].run(verb, "pressionar", {})
			return r
	check(false, "poder %s não encontrado" % power_id)
	return {}


func _aim_at(e: EntityState, t: EntityState) -> void:
	var d := (t.center() - e.socket("mao_d")).normalized()
	e.aim_dir = d
	e.aim_point = t.center()
	e.intent.aim_dir = d
	e.intent.aim_point = t.center()
	e.facing = Vector3(d.x, 0, d.z).normalized()


func test_anomalia_so_dados() -> void:
	var reg := make_registry()
	var w := make_world(reg)
	var e := _anomalia(w)
	eq(e.powers.size(), 9, "nove poderes incomuns")
	for p in e.powers:
		check(not p.def.has("script") and not p.def.has("codigo"), "%s sem código próprio" % p.def.nome)
		check("incomum" in p.def.get("tags", []), "%s marcado como incomum" % p.def.nome)
	w.dispose()


func test_fase_atravessa_golpes_feixes_e_paredes() -> void:
	var reg := make_registry()
	var w := make_world(reg)
	var e := _anomalia(w)
	var t := _foe(w, Vector3(0, 0, -10))
	var behind := _foe(w, Vector3(0, 0, 8))
	check(bool(_use(e, "fase", "atravessar").ok), "entrou em fase")
	eq(e.props.num("fase"), 1.0, "propriedade de fase ligada")
	eq(w.combat.damage(e, 40.0, t, "impacto", "t"), 0.0, "golpe atravessa")
	# Projétil passa e segue.
	var m := w.create_mass(t, t.powers[0], Vector3(0, 1.1, -3), 40.0, "esfera", false)
	m.state = "projetil"
	m.velocity = Vector3(0, 0, 30)
	m.life = 3.0
	w.step(w.clock.step(1.0 / 60.0))
	run_for(w, 0.2)
	check(not m.removed and m.position.z > 1.0, "o projétil passou por dentro e seguiu (z %.1f)" % m.position.z)
	# Feixe atravessa e chega em quem está atrás.
	var hp_b := behind.props.num("integridade")
	var hp_e := e.props.num("integridade")
	var dir := (behind.center() - t.center()).normalized()
	run_for(w, 0.5, func(_i): w.beams.sustain(t.powers[0], t, "feixe_teste", {"fluxo": 80.0, "alcance": 40.0, "direcao": dir, "socket": "peito"}))
	near(e.props.num("integridade"), hp_e, 0.01, "o feixe não feriu quem está em fase")
	check(behind.props.num("integridade") < hp_b, "e chegou em quem estava atrás")
	# Atravessa parede (não o chão).
	w.add_static_box(AABB(Vector3(-3, 0, -5), Vector3(6, 4, 1)))
	t.position = Vector3(20, 0, 0)
	e.intent.move = Vector2(0, 1)
	e.intent.move_basis_yaw = 0.0
	run_for(w, 1.4)
	check(e.position.z < -6.0, "andou através da parede (z %.1f)" % e.position.z)
	check(absf(e.position.y - w.ground_at(e.position.x, e.position.z)) < 0.1, "sem cair pelo chão")
	run_for(w, 2.0)
	eq(e.props.num("fase"), 0.0, "a fase acabou")
	check(w.combat.damage(e, 40.0, t, "impacto", "t") > 0.0, "e os golpes voltam a acertar")
	w.dispose()


func test_escala_muda_tamanho_e_forca() -> void:
	var reg := make_registry()
	var w := make_world(reg)
	var e := _anomalia(w)
	var h0 := e.height
	var f0 := e.props.num("forca")
	check(bool(_use(e, "escala", "crescer").ok), "cresceu")
	near(e.height, 5.4, 0.01, "gigante: 5,4 m")
	check(e.props.num("forca") > f0 * 3.0, "força de gigante (%.0f)" % e.props.num("forca"))
	check(e.radius > 1.0, "corpo mais largo (%.2f)" % e.radius)
	_use(e, "escala", "encolher")
	near(e.height, 0.45, 0.01, "minúsculo: 45 cm")
	check(e.props.num("forca") < f0, "fraco")
	_use(e, "escala", "normal")
	near(e.height, h0, 0.01, "volta ao normal")
	w.dispose()


func test_sifao_copia_e_silencia() -> void:
	var reg := make_registry()
	var w := make_world(reg)
	var e := _anomalia(w)
	var t := _foe(w, Vector3(0, 0, -6))
	w.step(w.clock.step(1.0 / 60.0))
	_aim_at(e, t)
	var n0 := e.powers.size()
	check(bool(_use(e, "sifao", "sugar").ok), "rodou")
	eq(e.powers.size(), n0 + 1, "ficou com uma cópia do poder do alvo")
	check(str(e.power().def.get("copia_de", "")) == str(t.powers[0].def.get("id", "")), "é a cópia do poder dele")
	check(w.status.blocks(t, "poder"), "e o alvo ficou sem poder (silenciado)")
	w.dispose()


func test_multiplicar_cria_copias_sem_recursao() -> void:
	var reg := make_registry()
	var w := make_world(reg)
	var e := _anomalia(w)
	check(bool(_use(e, "multiplicar", "duplicar").ok), "rodou")
	var copies := w.effects.summons_of(e)
	eq(copies.size(), 2, "duas cópias")
	for c in copies:
		eq(c.nome, "Anomalia (cópia)", "com o nome de cópia")
		eq(c.team, e.team, "do mesmo lado")
		near(c.props.num("integridade"), c.props.max_value("integridade") * 0.5, 0.5, "com metade da integridade")
		var has_mult := false
		for p in c.powers:
			has_mult = has_mult or str(p.def.get("id", "")) == "base:poder.multiplicar"
		check(not has_mult, "sem o poder de se multiplicar (nada de cópias de cópias)")
		check(c.powers.size() == 8, "com os outros poderes (%d)" % c.powers.size())
	_use(e, "multiplicar", "duplicar")
	_use(e, "multiplicar", "duplicar")
	eq(w.effects.summons_of(e).size(), 4, "limite de quatro cópias ativas")
	w.dispose()


func test_vontade_converte_e_devolve() -> void:
	var reg := make_registry()
	var w := make_world(reg)
	var e := _anomalia(w)
	var t := _foe(w, Vector3(0, 0, -6), 1, "ia")
	var other := _foe(w, Vector3(6, 0, -6), 1, "ia")
	w.step(w.clock.step(1.0 / 60.0))
	_aim_at(e, t)
	check(bool(_use(e, "vontade", "dominar").ok), "rodou")
	eq(t.team, e.team, "o alvo passou para o lado de quem dominou")
	check(w.hostile(t.team, other.team), "e agora é inimigo do antigo aliado")
	run_for(w, 8.2)
	eq(t.team, 1, "a vontade voltou depois do tempo")
	eq(t.controller, "ia", "com o controle de antes")
	t.position = Vector3(0, 0, -6)
	w.step(w.clock.step(1.0 / 60.0))
	_aim_at(e, t)
	_use(e, "vontade", "dominar")
	eq(t.team, 1, "logo depois de se libertar, resiste (não fica preso para sempre)")
	# Defesa mental protege.
	other.def = other.def.duplicate(true)
	other.def.defesas = [{"dominio": {"natureza": "mental"}, "efeito": "imune", "nome": "Mente blindada"}]
	_aim_at(e, other)
	t.position = Vector3(30, 0, 30)
	w.step(w.clock.step(1.0 / 60.0))
	_aim_at(e, other)
	_use(e, "vontade", "dominar")
	eq(other.team, 1, "mente blindada resistiu")
	w.dispose()


func test_sorte_metade_erra_e_golpe_sorteado() -> void:
	var reg := make_registry()
	var w := make_world(reg)
	var e := _anomalia(w)
	var t := _foe(w, Vector3(0, 0, -6))
	w.step(w.clock.step(1.0 / 60.0))
	check(bool(_use(e, "sorte", "virar").ok), "virou a sorte")
	var missed := 0
	for i in 200:
		if w.combat.damage(e, 1.0, t, "impacto", "t") == 0.0:
			missed += 1
	check(missed > 70 and missed < 130, "cerca de metade errou (%d de 200)" % missed)
	_aim_at(e, t)
	var hp := t.props.num("integridade")
	_use(e, "sorte", "golpe")
	var dealt := hp - t.props.num("integridade")
	check(dealt >= 0.0 and dealt <= 90.0, "golpe de sorte entre 0 e 90 (%.1f)" % dealt)
	w.dispose()


func test_espelho_devolve_dano() -> void:
	var reg := make_registry()
	var w := make_world(reg)
	var e := _anomalia(w)
	var t := _foe(w, Vector3(0, 0, -4))
	_use(e, "espelho_de_forca", "refletir")
	var he := e.props.num("integridade")
	var ht := t.props.num("integridade")
	w.combat.damage(e, 50.0, t, "impacto", "t")
	near(he - e.props.num("integridade"), 10.0, 0.5, "ficou com 20%")
	near(ht - t.props.num("integridade"), 40.0, 0.5, "80% voltou para quem atacou")
	w.dispose()


func test_anulacao_silencia_desfaz_e_corta() -> void:
	var reg := make_registry()
	var w := make_world(reg)
	var e := _anomalia(w)
	var near_foe := _foe(w, Vector3(0, 0, -5))
	var far_foe := _foe(w, Vector3(0, 0, -30))
	var ally := _foe(w, Vector3(3, 0, 0), 0)
	var orb := w.create_mass(near_foe, near_foe.powers[0], Vector3(1, 1, -3), 50.0, "esfera", false)
	var mine := w.create_mass(ally, ally.powers[0], Vector3(2, 1, 0), 50.0, "esfera", false)
	w.step(w.clock.step(1.0 / 60.0))
	var dir := (e.center() - near_foe.center()).normalized()
	w.beams.sustain(near_foe.powers[0], near_foe, "feixe_teste", {"fluxo": 50.0, "direcao": dir, "socket": "peito", "duracao": 5.0})
	check(bool(_use(e, "anulacao", "silencio").ok), "rodou")
	check(w.status.blocks(near_foe, "poder"), "inimigo perto silenciado")
	check(not w.status.blocks(far_foe, "poder"), "inimigo longe não")
	check(not w.status.blocks(ally, "poder"), "aliado não")
	check(orb.removed, "a manifestação do inimigo foi desfeita")
	check(not mine.removed, "a do aliado ficou")
	eq(w.beams.beams_of(near_foe.powers[0]).size(), 0, "o feixe do inimigo foi cortado")
	w.dispose()


func test_densidade_endurece() -> void:
	var reg := make_registry()
	var w := make_world(reg)
	var e := _anomalia(w)
	var m0 := e.props.num("massa", 1.0)
	var v0 := e.props.num("velocidade")
	_use(e, "densidade", "endurecer")
	near(e.props.num("massa", 1.0), m0 * 20.0, 0.01, "massa ×20")
	near(e.props.num("resistencia"), 60.0, 0.01, "resistência +60")
	near(e.props.num("velocidade"), v0 * 0.5, 0.01, "velocidade pela metade")
	e.velocity = Vector3.ZERO
	w.combat.push(e, Vector3(20, 0, 0))
	check(e.velocity.length() < 2.0, "empurrão quase não move (%.2f)" % e.velocity.length())
	run_for(w, 6.2)
	near(e.props.num("massa", 1.0), m0, 0.01, "voltou ao normal")
	w.dispose()


func test_ia_joga_a_anomalia() -> void:
	var reg := make_registry()
	var w := make_world(reg)
	var e := w.spawn("base:entidade.anomalia", Vector3(-6, 0, 0), 0, "ia")
	w.spawn("base:entidade.jhon_black", Vector3(6, 0, 0), 1, "ia")
	run_for(w, 15.0)
	var used := 0
	for p in e.powers:
		for v in p.uses:
			used += int(p.uses[v])
	check(used > 0, "a IA usa os poderes incomuns pelas dicas dos grafos (%d usos)" % used)
	print("    IA com a Anomalia: %d usos de verbos em 15 s" % used)
	w.dispose()


## Resposta 6.4: fogo amigo é regra (universo) que o poder pode trocar.
func test_fogo_amigo_por_regra() -> void:
	var reg := make_registry()
	var w := make_world(reg)
	var a := _foe(w, Vector3(0, 0, 0), 0)
	var ally := _foe(w, Vector3(1.5, 0, 0), 0)
	var foe := _foe(w, Vector3(-1.5, 0, 0), 1)
	w.step(w.clock.step(1.0 / 60.0))
	var p: PowerInstance = a.powers[0]
	var m := w.create_mass(a, p, Vector3(0, 1, 0), 80.0, "esfera", false)
	var ha := ally.props.num("integridade")
	var hf := foe.props.num("integridade")
	w.detonate_mass(m, 0.5, 0.0, 3.0, 0.0, false)
	check(ally.props.num("integridade") < ha, "padrão: a explosão fere o aliado")
	check(foe.props.num("integridade") < hf, "e o inimigo")
	w.rules["fogo_amigo"] = false
	ha = ally.props.num("integridade")
	hf = foe.props.num("integridade")
	var m2 := w.create_mass(a, p, Vector3(0, 1, 0), 80.0, "esfera", false)
	w.detonate_mass(m2, 0.5, 0.0, 3.0, 0.0, false)
	near(ally.props.num("integridade"), ha, 0.01, "sem fogo amigo, o aliado fica intacto")
	check(foe.props.num("integridade") < hf, "e o inimigo continua sendo atingido")
	p.def = p.def.duplicate(true)
	p.def["fogo_amigo"] = true
	var m3 := w.create_mass(a, p, Vector3(0, 1, 0), 80.0, "esfera", false)
	w.detonate_mass(m3, 0.5, 0.0, 3.0, 0.0, false)
	check(ally.props.num("integridade") < ha, "o poder pode ligar de volta (técnica indiscriminada)")
	w.dispose()


## Resposta 6.2: a janela de resistência depois do controle é opcional (parâmetro do nó).
func test_controle_sem_janela_por_padrao() -> void:
	var reg := make_registry()
	var w := make_world(reg)
	var e := _anomalia(w)
	var t := _foe(w, Vector3(0, 0, -6), 1, "ia")
	w.step(w.clock.step(1.0 / 60.0))
	check(bool(w.convert_side(t, e, 0.5, "mental", {}).ok), "tomou")
	run_for(w, 0.7)
	eq(t.team, 1, "voltou")
	check(bool(w.convert_side(t, e, 0.5, "mental", {}).ok), "sem janela configurada, pode ser tomado de novo na hora")
	w.dispose()
