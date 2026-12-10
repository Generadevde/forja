extends ForjaTest
## Anexo VII, §231: resistências, imunidades e absolutos por domínio. Imune a fogo não é imune
## ao impacto da explosão de fogo (dano composto); resistir, vulnerável, converter, inverter,
## absorver e refletir; condição; absolutos com precedência da regra do universo e resultado
## indeterminado com diagnóstico — nunca pela ordem de criação.


func _pair(defesas: Array) -> Dictionary:
	var reg := make_registry()
	var w := make_world(reg)
	var a := w.spawn(reg.get_def("base:entidade.jhon_black"), Vector3(-2, 0, 0), 0, "nenhum")
	var t := w.spawn(reg.get_def("base:entidade.jhon_black"), Vector3(2, 0, 0), 1, "nenhum")
	t.def = t.def.duplicate(true)
	t.def.defesas = defesas
	t.props.set_base("resistencia", 0.0)
	a.props.set_base("resistencia", 0.0)
	return {"w": w, "a": a, "t": t}


func _hp(e: EntityState) -> float:
	return e.props.num("integridade")


func test_imune_a_fogo_nao_e_imune_ao_impacto() -> void:
	var s := _pair([{"dominio": {"tipo_dano": "fogo"}, "efeito": "imune", "nome": "Corpo de brasa"}])
	var w: SimWorld = s.w
	var t: EntityState = s.t
	var h0 := _hp(t)
	eq(w.combat.damage(t, 50.0, s.a, "fogo", "teste"), 0.0, "fogo: nada")
	check(_hp(t) == h0, "integridade igual")
	check(w.combat.damage(t, 50.0, s.a, "impacto", "teste") > 0.0, "impacto: dói")
	var h1 := _hp(t)
	# Explosão de fogo = 60% fogo + 40% impacto: só o impacto passa.
	var pdef := {"id": "x:explosao", "nome": "Explosão de fogo", "componentes_dano": {"fogo": 0.6, "impacto": 0.4}, "tipo_dano": "explosao"}
	var dealt := w.combat.damage_from_power(t, 100.0, s.a, pdef, "", "teste")
	near(h1 - _hp(t), dealt, 0.01, "contabilizado")
	check(dealt > 0.0 and dealt < 45.0, "só a parte de impacto da explosão (%.1f de 100)" % dealt)
	w.dispose()


func test_resistir_vulneravel_condicao() -> void:
	var s := _pair([{"dominio": {"tipo_dano": "gelo"}, "efeito": "resistir", "fator": 0.5},
		{"dominio": {"tipo_dano": "eletrico"}, "efeito": "vulneravel", "fator": 1.0},
		{"dominio": {"tipo_dano": "fogo"}, "efeito": "imune", "condicao": {"estado": "molhado"}, "nome": "Encharcado"}])
	var w: SimWorld = s.w
	var t: EntityState = s.t
	var base := w.combat.damage(t, 40.0, s.a, "impacto", "t")
	near(w.combat.damage(t, 40.0, s.a, "gelo", "t"), base * 0.5, 0.01, "resiste metade do gelo")
	near(w.combat.damage(t, 40.0, s.a, "eletrico", "t"), base * 2.0, 0.01, "vulnerável dobra o elétrico")
	check(w.combat.damage(t, 40.0, s.a, "fogo", "t") > 0.0, "seco, o fogo queima")
	t.statuses["molhado"] = {"t": 5.0, "pilhas": 1}
	eq(w.combat.damage(t, 40.0, s.a, "fogo", "t"), 0.0, "molhado, imune ao fogo")
	w.dispose()


func test_converter_inverter_absorver_refletir() -> void:
	var s := _pair([{"dominio": {"tipo_dano": "eletrico"}, "efeito": "converter", "para": "energia", "nome": "Aterramento"},
		{"dominio": {"tipo_dano": "energia"}, "efeito": "absorver", "fator": 1.0, "recurso": "energia", "nome": "Bateria viva"},
		{"dominio": {"tipo_dano": "vida"}, "efeito": "inverter", "nome": "Morto-vivo"},
		{"dominio": {"tipo_dano": "som"}, "efeito": "refletir", "fator": 0.5, "nome": "Eco"}])
	var w: SimWorld = s.w
	var t: EntityState = s.t
	var a: EntityState = s.a
	t.props.set_base("energia", 10.0)
	var h0 := _hp(t)
	eq(w.combat.damage(t, 30.0, a, "eletrico", "t"), 0.0, "elétrico vira energia e é absorvido")
	near(t.props.num("energia"), 40.0, 0.01, "ganhou 30 de energia")
	near(_hp(t), h0, 0.01, "sem dano")
	t.props.set_base("integridade", h0 - 100.0)
	w.combat.damage(t, 25.0, a, "vida", "t")
	near(_hp(t), h0 - 75.0, 0.01, "dano de vida curou (inverter)")
	var ha := _hp(a)
	var ht := _hp(t)
	w.combat.damage(t, 40.0, a, "som", "t")
	near(ht - _hp(t), 20.0, 0.01, "metade do som ficou")
	near(ha - _hp(a), 20.0, 0.01, "e metade voltou para quem atacou")
	w.dispose()


func test_absolutos_e_indeterminado() -> void:
	var s := _pair([{"dominio": {"natureza": "conceito"}, "efeito": "imune", "absoluto": true, "nome": "Inviolável"},
		{"dominio": {"natureza": "energia"}, "efeito": "imune", "nome": "Escudo comum"}])
	var w: SimWorld = s.w
	var t: EntityState = s.t
	var common := {"id": "x:raio", "nome": "Raio", "natureza": "energia", "tipo_dano": "energia"}
	var abs_energy := {"id": "x:raio_abs", "nome": "Raio absoluto", "natureza": "energia", "tipo_dano": "energia", "absoluto": true}
	var abs_concept := {"id": "x:apagar", "nome": "Apagar", "natureza": "conceito", "tipo_dano": "conceito", "absoluto": true}
	eq(w.combat.damage_from_power(t, 30.0, s.a, common, "", "t"), 0.0, "escudo comum barra o raio comum")
	check(w.combat.damage_from_power(t, 30.0, s.a, abs_energy, "", "t") > 0.0, "ataque absoluto ignora a defesa comum")
	# Absoluto contra absoluto, sem regra no universo: nada acontece e há diagnóstico.
	eq(w.combat.damage_from_power(t, 30.0, s.a, abs_concept, "", "t"), 0.0, "indeterminado: sem efeito")
	check(bool(w.combat.last_defense.indeterminado), "diagnóstico de conflito indeterminado")
	check("indeterminado" in "; ".join(PackedStringArray(w.combat.last_defense.motivos)), "com o motivo para o criador")
	# Regra do universo: autoridade.
	w.rules["conflito_absolutos"] = "autoridade"
	t.props.define("autoridade", {"tipo": "float", "base": 5.0})
	s.a.props.define("autoridade", {"tipo": "float", "base": 9.0})
	check(w.combat.damage_from_power(t, 30.0, s.a, abs_concept, "", "t") > 0.0, "maior autoridade do ataque vence")
	s.a.props.set_base("autoridade", 2.0)
	eq(w.combat.damage_from_power(t, 30.0, s.a, abs_concept, "", "t"), 0.0, "maior autoridade da defesa vence")
	s.a.props.set_base("autoridade", 5.0)
	eq(w.combat.damage_from_power(t, 30.0, s.a, abs_concept, "", "t"), 0.0, "mesma autoridade: indeterminado")
	w.rules["conflito_absolutos"] = "ataque"
	check(w.combat.damage_from_power(t, 30.0, s.a, abs_concept, "", "t") > 0.0, "regra 'ataque': o ataque passa")
	w.dispose()
