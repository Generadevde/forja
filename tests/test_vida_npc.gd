extends ForjaTest
## Etapa E (cap. 32, parte IV): NPCs com vida própria usando os MESMOS sistemas do jogador:
## objetivos → atividades → intenções; sem onisciência; itens; mestre e aprendiz; observação;
## cronologia e versões; a IA de combate assume quando há ameaça.

func _world() -> SimWorld:
	var w := make_world()
	w.rules = ContentRegistry.deep_merge(w.rules, {"vida": {"minutos_por_segundo": 60.0}, "arena_raio": 80.0})
	return w


func test_sem_onisciencia_e_treino_no_lugar() -> void:
	var w := _world()
	var a := w.spawn("base:entidade.aprendiz", Vector3.ZERO, 0, "ia")
	var far_bag := w.items.create("base:item.saco_pancadas", Vector3(70, 0, 0))
	var far_sword := w.items.create("base:item.espada_simples", Vector3(0, 0, 65))
	run_for(w, 3.0)
	check(not a.life.conhecido.itens.has(far_sword.uid), "não sabe da espada a 65 m")
	check(not a.life.conhecido.lugares.has(far_bag.uid), "não sabe do saco a 70 m")
	var bag := w.items.create("base:item.saco_pancadas", Vector3(9, 0, 0))
	var f0 := a.props.num("forca")
	var strikes := [0]
	w.bus.struck.connect(func(x: EntityState, _t: EntityState, _f: float) -> void:
		if x == a:
			strikes[0] += 1)
	run_for(w, 40.0)
	check(a.life.conhecido.lugares.has(bag.uid), "viu o saco de pancadas perto")
	check(a.position.distance_to(bag.entidade.position) < 3.5, "foi até o lugar de treino (%.1f m)" % a.position.distance_to(bag.entidade.position))
	check(a.props.num("forca") > f0, "treinou sozinho: força %.1f → %.1f" % [f0, a.props.num("forca")])
	check(strikes[0] > 0, "o treino é visível: golpes de verdade no saco (%d)" % strikes[0])
	check(a.life.cronica.size() > 0 or str(a.life.atividade.get("tipo", "")) == "treinar", "atividade registrada")
	w.dispose()


func test_descansa_quando_cansado_e_pega_item() -> void:
	var w := _world()
	var a := w.spawn("base:entidade.aprendiz", Vector3.ZERO, 0, "ia")
	a.props.define("fadiga", {"tipo": "float", "base": 98.0, "min": 0.0, "max": 100.0})
	run_for(w, 0.2)
	eq(str(a.life.atividade.get("tipo", "")), "descansar", "cansado: descansa")
	run_for(w, 0.5)
	check(a.props.num("fadiga") < 98.0, "descansando, a fadiga cai (%.0f)" % a.props.num("fadiga"))
	var sword := w.items.create("base:item.espada_simples", a.position + Vector3(8, 0, 4))
	run_for(w, 15.0)
	eq(sword.portador, a, "viu a espada, foi buscar e pegou")
	eq(sword.mao, "mao_d", "empunha na mão direita")
	check(a.life.cronica.any(func(c: Dictionary) -> bool: return str(c.tipo) == "item"), "crônica registra o item")
	w.dispose()


func test_ia_usa_pocao_na_luta() -> void:
	var w := _world()
	var a := w.spawn("base:entidade.aprendiz", Vector3.ZERO, 0, "ia")
	var pot := w.items.create("base:item.pocao_vital", Vector3(0.4, 0, 0.4))
	w.items.pick_up(a, pot)
	w.items.stow(a, pot)
	w.spawn("base:entidade.vilg_bronze", Vector3(0, 0, -6), 1, "nenhum")
	a.props.set_base("integridade", a.props.max_value("integridade") * 0.2)
	var hp0 := a.props.num("integridade")
	run_for(w, 1.0)
	eq(pot.estado, "consumido", "ferido no meio de uma luta: usou a poção que carregava")
	check(a.props.num("integridade") > hp0, "curou")
	w.dispose()


func test_mestre_e_aprendiz_sem_herdar_poder() -> void:
	var w := _world()
	var a := w.spawn("base:entidade.aprendiz", Vector3.ZERO, 0, "ia")
	var j := w.spawn("base:entidade.jhon_black", Vector3(6, 0, 0), 0, "nenhum")
	var t0 := a.props.num("tecnica")
	for k in 60:
		run_for(w, 1.0)
		if str(a.life.get("mestre", "")) == "base:entidade.jhon_black" and a.props.num("tecnica") > t0 + 5.0:
			break
	eq(str(a.life.get("mestre", "")), "base:entidade.jhon_black", "procurou e encontrou um mestre (Jhon tem mais técnica)")
	check(a.props.num("tecnica") > t0, "aprendeu técnica marcial com o mestre (%.1f → %.1f)" % [t0, a.props.num("tecnica")])
	check(not a.powers.any(func(p: PowerInstance) -> bool: return str(p.def.id) == "base:poder.energia_vermelha"), "NÃO ganhou a Energia Vermelha")
	check(a.life.cronica.any(func(c: Dictionary) -> bool: return str(c.tipo) == "mestre"), "crônica registra o mestre")
	# Mestre que recusa.
	var w2 := _world()
	var b := w2.spawn("base:entidade.aprendiz", Vector3.ZERO, 0, "ia")
	var jd := w2.registry.get_def("base:entidade.jhon_black").duplicate(true)
	jd.personalidade = {"disposicao_ensinar": 0.0}
	w2.spawn(jd, Vector3(6, 0, 0), 0, "nenhum")
	run_for(w2, 20.0)
	check(b.life.get("recusado_por", []).has("base:entidade.jhon_black"), "mestre sem disposição recusa, e o aprendiz para de insistir")
	w.dispose()
	w2.dispose()


func test_aprende_observando() -> void:
	var w := _world()
	var a := w.spawn("base:entidade.aprendiz", Vector3(8, 0, 0), 0, "nenhum")
	var j := w.spawn("base:entidade.jhon_black", Vector3.ZERO, 0, "nenhum")
	var d := w.spawn("base:entidade.boneco", Vector3(0, 0, -1.5), 1, "nenhum")
	var t0 := a.props.num("tecnica")
	run_for(w, 1.0 / 60.0)
	for k in 20:
		j.facing = Vector3.FORWARD
		w.combat.resolve_strike(j)
		d.props.set_base("integridade", d.props.max_value("integridade"))
	check(a.props.num("tecnica") > t0, "viu o Jhon lutar: técnica %.2f → %.2f" % [t0, a.props.num("tecnica")])
	eq(a.powers.size(), 1, "continua só com a telecinese")
	var c := w.spawn("base:entidade.habitante", Vector3(-6, 0, 0), 0, "nenhum")
	check(c.life.is_empty(), "habitante comum sem 'vida': nada muda nele")
	w.dispose()


func test_ameaca_passa_para_a_ia_de_combate_e_cronica_persiste() -> void:
	var w := _world()
	var a := w.spawn("base:entidade.aprendiz", Vector3.ZERO, 0, "ia")
	check(w.life.wants_control(a), "sem ameaça: vida própria")
	var v := w.spawn("base:entidade.vilg_bronze", Vector3(0, 0, 8), 1, "nenhum")
	run_for(w, 0.4)                    # tempo de reação: o NPC olha em volta a cada ~0,3 s
	check(not w.life.wants_control(a), "vilão perto: a IA de combate assume")
	w.remove_entity(v)
	w.life.chronicle(a, "teste", "marco")
	w.life.snapshot_version(a, "antes")
	w.evolution.train(a, "musculacao", 6.0)
	var diff := w.life.compare(a, 0)
	check(float(diff.forca[1]) > float(diff.forca[0]), "compara versão anterior com agora (%s)" % [diff.forca])
	var snap: Dictionary = JSON.parse_string(JSON.stringify(w.to_snapshot()))
	var w2 := _world()
	w2.from_snapshot(snap)
	var a2: EntityState = null
	for e in w2.entities:
		if e.def_id == "base:entidade.aprendiz":
			a2 = e
	check(a2 != null and a2.life.cronica.any(func(c: Dictionary) -> bool: return str(c.texto) == "marco"), "crônica sobrevive a salvar e carregar")
	eq(a2.life.versoes.size(), a.life.versoes.size(), "versões preservadas")
	w.dispose()
	w2.dispose()
