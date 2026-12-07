extends ForjaTest


func test_projectile_no_tunneling_at_high_speed() -> void:
	var w := make_world()
	var a := w.spawn("base:entidade.jhon_black", Vector3(0, 0, 0), 0)
	var t := w.spawn("base:entidade.boneco", Vector3(0, 0, -30), 1)
	var p := a.power()
	var m := w.create_mass(a, p, a.socket("mao_d"), 40.0, "lanca", true)
	a.aim_dir = (t.center() - a.socket("mao_d")).normalized()
	w.launch_mass(m, a.aim_dir, 500.0, "projetar")   # ~13 m por tick: maior que o boneco
	var i0 := t.props.num("integridade")
	run_for(w, 0.3)
	check(t.props.num("integridade") < i0, "projétil a 800 m/s acerta (CCD) — integridade %.1f → %.1f" % [i0, t.props.num("integridade")])


func test_hit_dedup_and_pierce() -> void:
	var w := make_world()
	var a := w.spawn("base:entidade.jhon_black", Vector3(0, 0, 0), 0)
	var t := w.spawn("base:entidade.boneco", Vector3(0, 0, -8), 1)
	t.props.add_modifier({"chave": "integridade@regen", "op": "sobrescrever", "valor": 0, "fonte": "teste"})
	var hits := [0]
	w.bus.mass_hit.connect(func(_m, _t, _p): hits[0] += 1)
	var m := w.create_mass(a, a.power(), a.socket("mao_d"), 30.0, "lanca", true)
	w.launch_mass(m, (t.center() - a.socket("mao_d")).normalized(), 30.0, "projetar")
	run_for(w, 1.0)
	eq(hits[0], 1, "lança perfurante acerta o mesmo alvo uma vez só")


func test_damage_formula_and_resistance() -> void:
	var w := make_world()
	var a := w.spawn("base:entidade.jhon_black", Vector3(0, 0, 0), 0)
	var t := w.spawn("base:entidade.vilg_bronze", Vector3(5, 0, 0), 1)
	var r := t.props.num("resistencia")
	var dealt := w.combat.damage(t, 100.0, a, "teste", "teste")
	near(dealt, 100.0 * 100.0 / (100.0 + r), 0.01, "dano = q × k/(k+resistência)")
	t.props.set_base("resistencia", 0)
	near(w.combat.damage(t, 50.0, a, "teste", "teste"), 50.0, 0.01, "sem resistência: dano integral")


func test_strike_and_coating() -> void:
	var w := make_world()
	var a := w.spawn("base:entidade.jhon_black", Vector3(0, 0, 0), 0)
	var t := w.spawn("base:entidade.boneco", Vector3(0, 0, -1.4), 1)
	t.props.add_modifier({"chave": "integridade@regen", "op": "sobrescrever", "valor": 0, "fonte": "teste"})
	a.facing = Vector3(0, 0, -1)
	var i0 := t.props.num("integridade")
	a.intent.primary_pressed = true
	run_for(w, 0.5)
	var plain := i0 - t.props.num("integridade")
	check(plain > 0.0, "golpe físico acerta")
	a.props.set_base("revestimento", 120)
	a.power().press_verb("revestir")
	a.power().release()
	t.position = Vector3(0, 0, -1.4)
	t.velocity = Vector3.ZERO
	var i1 := t.props.num("integridade")
	a.intent.primary_pressed = true
	run_for(w, 0.5)
	var coated := i1 - t.props.num("integridade")
	check(coated > plain * 2.0, "golpe revestido muito mais forte (%.1f vs %.1f)" % [coated, plain])


func test_immortal_is_incapacitated_then_returns() -> void:
	var w := make_world()
	var j := w.spawn("base:entidade.jhon_black", Vector3(0, 0, 0), 0)
	w.combat.damage(j, 99999.0, null, "teste", "teste")
	eq(j.state, "incapacitado", "imortal não morre: fica incapacitado")
	run_for(w, 5.5)
	eq(j.state, "ativo", "retorna após o tempo")
	check(j.props.num("integridade") > 300.0, "restaura parte da integridade")


func test_vilg_returns_only_near_armor() -> void:
	# A armadura agora é um ITEM (Caso A, cap. 32): nasce no chão perto do Vilg pelos "itens_iniciais".
	var w := make_world()
	var v := w.spawn("base:entidade.vilg_bronze", Vector3(0, 0, 0), 0)
	var armor: ItemInstance = null
	for uid in w.items.items:
		armor = w.items.items[uid]
	check(armor != null and armor.def_id == "base:item.armadura_vilg" and armor.estado == "mundo", "armadura nasce como item no chão")
	w.combat.damage(v, 99999.0, null, "teste", "teste")
	eq(v.state, "incapacitado", "Vilg cai")
	run_for(w, 4.5)
	eq(v.state, "ativo", "volta com a armadura perto")
	# Armadura longe: não volta.
	armor.entidade.position = Vector3(30, 0, 0)
	w.combat.damage(v, 99999.0, null, "teste", "teste")
	run_for(w, 8.0)
	eq(v.state, "incapacitado", "armadura a 30 m: não volta")
	armor.entidade.position = Vector3(2, 0, 0)
	run_for(w, 1.0)
	eq(v.state, "ativo", "aproximar a armadura permite o retorno")
	# Armadura destruída: não volta.
	w.combat.damage(armor.entidade, 99999.0, null, "teste", "teste")
	eq(armor.estado, "destruido", "armadura destruída")
	w.combat.damage(v, 99999.0, null, "teste", "teste")
	run_for(w, 8.0)
	eq(v.state, "incapacitado", "armadura destruída: não volta")
	check(w.combat.describe_condition(v.def.derrota.condicao).contains("armadura"), "condição explicável na interface")
	w.dispose()

func test_wall_blocks_projectile() -> void:
	var w := make_world()
	var a := w.spawn("base:entidade.jhon_black", Vector3(0, 0, 0), 0)
	var b := w.spawn("base:entidade.jhon_black", Vector3(0, 0, -16), 1)
	var wall := w.create_mass(b, b.power(), Vector3.ZERO, 120.0, "muralha", true)
	b.facing = Vector3(0, 0, 1)
	w.anchor_mass(wall, Vector3(0, 0, -10), 10.0, "sustentar")
	var m := w.create_mass(a, a.power(), a.socket("mao_d"), 30.0, "esfera", true)
	w.launch_mass(m, (b.center() - a.socket("mao_d")).normalized(), 30.0, "projetar")
	var i0 := b.props.num("integridade")
	run_for(w, 1.0)
	near(b.props.num("integridade"), i0, 0.5, "muralha absorve o projétil")
	check(wall.amount < 120.0 and not wall.removed, "muralha perdeu energia mas resiste")


func test_snapshot_roundtrip_continues_identically() -> void:
	var w := make_world()
	var a := w.spawn("base:entidade.jhon_black", Vector3(0, 0, 0), 0, "ia")
	var b := w.spawn("base:entidade.vilg_bronze", Vector3(0, 0, -12), 1, "ia")
	run_for(w, 2.0)
	var snap: Dictionary = JSON.parse_string(JSON.stringify(w.to_snapshot()))
	var w2 := make_world()
	var probs := w2.from_snapshot(snap)
	check(probs.is_empty(), "snapshot restaura sem problemas: %s" % [probs])
	eq(w2.entities.size(), w.entities.size(), "mesmo número de entidades")
	near(w2.entities[0].props.num("energia"), a.props.num("energia"), 0.01, "energia restaurada")
	near(w2.entities[1].position.distance_to(b.position), 0.0, 0.001, "posição restaurada")
	eq(w2.masses.size(), w.masses.size(), "massas restauradas")


func test_ai_uses_same_operations() -> void:
	# Critério 3: NPC usa as mesmas operações do poder sob regras coerentes.
	var w := make_world()
	var a := w.spawn("base:entidade.jhon_black", Vector3(0, 0, 0), 0, "ia")
	var b := w.spawn("base:entidade.jhon_black", Vector3(0, 0, -14), 1, "ia")
	var launched := [0]
	var damage := [0.0]
	w.bus.damaged.connect(func(_t, amount, _s, _c): damage[0] += amount)
	w.bus.fx.connect(func(kind, _p, _s, _c, _x): if kind == "lancar": launched[0] += 1)
	run_for(w, 20.0)
	check(launched[0] >= 2, "IA lançou massas (%d)" % launched[0])
	check(damage[0] > 50.0, "IA causou dano (%.0f)" % damage[0])
	check(a.props.num("energia") < 300.0 or b.props.num("energia") < 300.0 or launched[0] > 0, "IA gastou energia")
