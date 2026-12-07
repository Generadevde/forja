extends ForjaTest
## Etapa A (cap. 32): objetos com existência individual — pegar, soltar, arremessar, consumir,
## entregar, transações, invariantes, propriedades compartilhadas e persistência.

func _w() -> Array:
	var w := make_world()
	var a := w.spawn("base:entidade.jhon_black", Vector3.ZERO, 0, "nenhum")
	var b := w.spawn("base:entidade.habitante", Vector3(1.5, 0, 0), 0, "nenhum")
	return [w, a, b]


func test_pegar_soltar_arremessar_consumir_entregar() -> void:
	var x := _w()
	var w: SimWorld = x[0]
	var a: EntityState = x[1]
	var b: EntityState = x[2]
	var sword := w.items.create("base:item.espada_simples", Vector3(0, 0, -1.2))
	var potion := w.items.create("base:item.pocao_vital", Vector3(0.5, 0, -1.0))
	var other := w.items.create("base:item.espada_simples", Vector3(0, 0, -30))
	check(sword != null and sword.uid.begins_with("it_") and sword.uid != other.uid, "exemplares com ids únicos")
	eq(sword.estado, "mundo", "nasce no mundo")
	check(sword.entidade != null and sword.entidade.props == sword.props, "corpo físico compartilha as propriedades")
	eq(w.items.pick_up(a, sword), "", "pega a espada")
	eq(sword.estado, "mao", "na mão")
	eq(sword.mao, "mao_d", "mão direita primeiro")
	check(sword.entidade == null, "sem corpo no mundo enquanto carregada")
	check(w.items.pick_up(a, sword) != "", "não pega duas vezes o mesmo item")
	check(w.items.pick_up(a, other) != "", "longe demais é recusado")
	eq(other.estado, "mundo", "recusa não muda nada")
	eq(w.items.pick_up(a, potion), "", "pega a poção")
	eq(potion.mao, "mao_e", "segunda mão")
	a.props.set_base("integridade", a.props.max_value("integridade") * 0.4)
	var i0 := a.props.num("integridade")
	w.items.drop(a, sword)
	eq(w.items.consume(a, w.items.in_hand(a, "mao_e")), "", "consome a poção")
	check(a.props.num("integridade") > i0, "poção curou (mesmas ações dos acontecimentos)")
	eq(potion.estado, "consumido", "poção consumida")
	check(w.items.consume(a, potion) != "", "não consome de novo")
	# soltar, pegar de novo, entregar
	eq(sword.estado, "mundo", "espada no chão depois de soltar")
	eq(w.items.pick_up(a, sword), "", "pega de novo")
	eq(w.items.give(a, sword, b), "", "entrega ao habitante")
	check(sword.portador == b and sword.estado == "mao", "agora com o habitante")
	check(w.items.drop(a, sword) != "", "quem entregou não pode mais soltar")
	# arremessar: o corpo voa e fere quem está no caminho
	var target := w.spawn("base:entidade.boneco", Vector3(1.5, 0, -7), 1, "nenhum")
	var t0 := target.props.num("integridade")
	b.facing = Vector3.FORWARD
	eq(w.items.throw(b, sword, (target.center() - b.socket("mao_d")).normalized(), 30.0), "", "arremessa")
	run_for(w, 0.8)
	check(target.props.num("integridade") < t0, "arremesso causou dano ao colidir")
	eq(sword.estado, "mundo", "espada voltou ao mundo")
	check(w.items.check_invariants().is_empty(), "invariantes: %s" % [w.items.check_invariants()])
	w.dispose()


func test_peso_e_superforca() -> void:
	var x := _w()
	var w: SimWorld = x[0]
	var a: EntityState = x[1]
	var b: EntityState = x[2]
	var chest := w.items.create("base:item.bau_madeira", Vector3(1.5, 0, -1.0))
	var msg := w.items.pick_up(b, chest)
	check(msg.contains("pesado"), "habitante não levanta o baú: %s" % msg)
	eq(chest.estado, "mundo", "baú continua no chão")
	a.props.set_base("forca", 400.0)
	eq(w.items.pick_up(a, chest), "", "superforça levanta o baú")
	w.dispose()


func test_propriedades_compartilhadas_e_destruicao() -> void:
	var x := _w()
	var w: SimWorld = x[0]
	var a: EntityState = x[1]
	var crystal := w.items.create("base:item.cristal_vermelho", Vector3(0, 0, -1.2))
	w.combat.damage(crystal.entidade, 30.0, null, "impacto", "teste")
	var hurt := crystal.props.num("integridade")
	check(hurt < 60.0, "dano no chão é dano no item")
	w.items.pick_up(a, crystal)
	w.items.drop(a, crystal)
	near(crystal.entidade.props.num("integridade"), hurt, 0.01, "integridade preservada ao pegar e soltar")
	w.combat.damage(crystal.entidade, 1.0e5, null, "impacto", "teste")
	eq(crystal.estado, "destruido", "item destruído")
	check(w.items.pick_up(a, crystal) != "", "não se pega item destruído")
	var hist := crystal.historia.map(func(h: Dictionary) -> String: return str(h.evento))
	check("criado" in hist and "pego" in hist and "solto" in hist and "destruido" in hist, "história do exemplar (%s)" % [hist])
	w.dispose()


## Centenas de operações aleatórias (jogador e NPC pelas mesmas intenções) sem duplicar nem perder itens.
func test_invariantes_com_operacoes_aleatorias() -> void:
	var x := _w()
	var w: SimWorld = x[0]
	var a: EntityState = x[1]
	var b: EntityState = x[2]
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var ids := ["base:item.espada_simples", "base:item.pocao_vital", "base:item.cristal_vermelho", "base:item.escudo_redondo", "base:item.mochila_couro", "base:item.armadura_vilg", "base:item.bau_madeira"]
	for i in 10:
		w.items.create(ids[i % ids.size()], Vector3(rng.randf_range(-1.5, 1.5), 0, rng.randf_range(-1.5, 1.5)))
	var n0 := w.items.items.size()
	var bad := PackedStringArray()
	for step in 400:
		var who: EntityState = a if rng.randf() < 0.5 else b
		match rng.randi() % 10:
			0, 1:
				who.intent.pick_pressed = true
			2:
				who.intent.drop_pressed = true
			3:
				who.intent.throw_item_pressed = true
				who.intent.aim_dir = Vector3(rng.randf_range(-1, 1), 0.1, rng.randf_range(-1, 1)).normalized()
			4:
				var c := w.items.carried_by(who)
				if not c.is_empty():
					w.items.give(who, c[0], b if who == a else a)
			5:
				who.position = Vector3(rng.randf_range(-2, 2), 0, rng.randf_range(-2, 2))
			6:
				var c2 := w.items.carried_by(who)
				if not c2.is_empty():
					var pick: ItemInstance = c2[rng.randi() % c2.size()]
					if pick.estado == "equipado":
						w.items.unequip(who, pick)
					else:
						w.items.equip(who, pick)
			7:
				var c3 := w.items.carried_by(who)
				var conts := w.items.containers_for(who)
				if not c3.is_empty() and not conts.is_empty():
					w.items.store(who, c3[rng.randi() % c3.size()], conts[rng.randi() % conts.size()])
			8:
				for uid in w.items.items:
					var it: ItemInstance = w.items.items[uid]
					if it.estado == "recipiente" and rng.randf() < 0.3:
						w.items.retrieve(who, it)
						break
			9:
				var c4 := w.items.carried_by(who)
				if not c4.is_empty():
					var pk: ItemInstance = c4[rng.randi() % c4.size()]
					if rng.randf() < 0.5:
						w.items.stow(who, pk)
					else:
						w.items.hold(who, pk)
		w.step(w.clock.step(1.0 / 30.0))
		var p := w.items.check_invariants()
		if not p.is_empty() and bad.is_empty():
			bad = p
	check(bad.is_empty(), "invariantes sempre válidas: %s" % [bad])
	# Nenhum bônus de item fica para trás: cada modificador "item:<uid>" pertence a um item equipado naquele personagem.
	for who2 in [a, b]:
		for uid in w.items.items:
			var it2: ItemInstance = w.items.items[uid]
			var expect := 1 if it2.estado == "equipado" and it2.portador == who2 and not it2.def.get("equipavel", {}).get("modificadores", []).is_empty() else 0
			var has := 1 if who2.props.remove_modifiers_from("item:" + uid) > 0 else 0
			if has != expect:
				bad.append("%s em %s: bônus %d, esperado %d" % [uid, who2.nome, has, expect])
	check(bad.is_empty(), "bônus de itens coerentes: %s" % [bad])
	eq(w.items.items.size(), n0, "nenhum item duplicado ou perdido (%d)" % w.items.items.size())
	var bodies := 0
	for e in w.entities:
		if e.memory.has("item_uid") and e.state != "morto":
			bodies += 1
	var in_world := 0
	for uid in w.items.items:
		if w.items.items[uid].estado == "mundo":
			in_world += 1
	eq(bodies, in_world, "um corpo para cada item no mundo")
	w.dispose()


func test_persistencia_no_instante_salvo() -> void:
	var x := _w()
	var w: SimWorld = x[0]
	var a: EntityState = x[1]
	var sword := w.items.create("base:item.espada_simples", Vector3(0, 0, -1.2))
	var crystal := w.items.create("base:item.cristal_vermelho", Vector3(0.3, 0, -1.0))
	var shield := w.items.create("base:item.escudo_redondo", Vector3(5, 0, 5))
	w.items.pick_up(a, sword)
	w.items.pick_up(a, crystal)
	w.combat.damage(shield.entidade, 40.0, null, "impacto", "teste")
	var shield_hp := shield.props.num("integridade")
	var snap := w.to_snapshot()
	var json := JSON.stringify(snap)
	var w2 := make_world()
	var probs := w2.from_snapshot(JSON.parse_string(json))
	check(probs.is_empty(), "carrega sem problemas: %s" % [probs])
	var s2 := w2.items.get_item(sword.uid)
	var sh2 := w2.items.get_item(shield.uid)
	check(s2 != null and s2.estado == "mao" and s2.portador != null and s2.portador.def_id == "base:entidade.jhon_black", "espada continua na mão do Jhon")
	check(sh2 != null and sh2.estado == "mundo" and sh2.entidade != null, "escudo continua no chão")
	near(sh2.props.num("integridade"), shield_hp, 0.01, "dano do escudo preservado")
	eq(w2.items.items.size(), 3, "mesmos três exemplares")
	check(w2.items.check_invariants().is_empty(), "invariantes depois de carregar: %s" % [w2.items.check_invariants()])
	var bodies := 0
	for e in w2.entities:
		if e.memory.has("item_uid"):
			bodies += 1
	eq(bodies, 1, "só o escudo tem corpo no mundo (sem corpos duplicados)")
	w.dispose()
	w2.dispose()


func test_portador_que_sai_de_cena_deixa_cair() -> void:
	var x := _w()
	var w: SimWorld = x[0]
	var b: EntityState = x[2]
	var sword := w.items.create("base:item.espada_simples", Vector3(1.5, 0, -1.0))
	w.items.pick_up(b, sword)
	w.remove_entity(b)
	eq(sword.estado, "mundo", "item cai quando o portador sai de cena")
	check(w.items.check_invariants().is_empty(), "invariantes: %s" % [w.items.check_invariants()])
	w.dispose()
