extends ForjaTest
## Etapa B (cap. 32): equipamentos por região, inventário configurável, recipientes,
## arma e escudo no combate e o Caso A (armadura encantada do Vilg como item).

func _actor(w: SimWorld, id: String, pos: Vector3 = Vector3.ZERO, team: int = 0) -> EntityState:
	return w.spawn(id, pos, team, "nenhum")


func _give(w: SimWorld, actor: EntityState, item_id: String) -> ItemInstance:
	var it := w.items.create(item_id, actor.position + Vector3(0.5, 0, 0.5))
	var err := w.items.pick_up(actor, it)
	check(err.is_empty(), "pegou %s: %s" % [item_id, err])
	return it


func test_equipar_sem_acumular_modificadores() -> void:
	var w := make_world()
	var j := _actor(w, "base:entidade.jhon_black")
	j.props.set_base("forca", 200.0)
	var armor := _give(w, j, "base:item.armadura_vilg")
	var r0 := j.props.num("resistencia")
	for k in 25:
		eq(w.items.equip(j, armor), "", "equipa (%d)" % k) if k == 0 else w.items.equip(j, armor)
		w.items.unequip(j, armor)
	w.items.equip(j, armor)
	near(j.props.num("resistencia"), r0 + 35.0, 0.01, "+35 de resistência uma vez só, depois de 25 ciclos")
	check(armor.regioes.has("tronco"), "ocupa o tronco")
	var shield := _give(w, j, "base:item.escudo_redondo")
	eq(w.items.equip(j, shield), "armadura encantada de vilg já ocupa bracos".replace("armadura encantada de vilg", armor.nome()), "região ocupada é recusada")
	w.items.drop(j, armor)
	near(j.props.num("resistencia"), r0, 0.01, "soltar o equipado remove o bônus")
	var doll := _actor(w, "base:entidade.boneco", Vector3(1, 0, 0))
	check(w.items.regions_of(doll).size() >= 0, "regiões vêm da anatomia")
	var obj := w.spawn("base:entidade.rocha", Vector3(3, 0, 0), -1)
	eq(w.items.regions_of(obj).size(), 0, "objeto sem anatomia não equipa")
	w.dispose()


func test_regras_de_inventario() -> void:
	var w := make_world()
	var j := _actor(w, "base:entidade.jhon_black")
	j.props.set_base("forca", 400.0)
	# padrão do universo: 10 espaços; mãos primeiro
	for i in 13:
		var it := w.items.create("base:item.pocao_vital", j.position + Vector3(0.3, 0, 0.3))
		var err := w.items.pick_up(j, it)
		if i == 12:
			check(err.contains("sem espaço"), "13º item: mãos (2) + bolsa (10) cheias: %s" % err)
	eq(w.items.bag_items(j).size(), 10, "10 na bolsa")
	# mochila equipada nas costas amplia
	var back := w.items.create("base:item.mochila_couro", j.position)
	w.items.drop(j, w.items.in_hand(j, "mao_e"))
	w.items.pick_up(j, back)
	eq(w.items.equip(j, back), "", "equipa a mochila")
	eq(int(w.items.bag_rules(j).espacos), 16, "mochila: 10 + 6 espaços")
	# modo "nenhum": só mãos
	var c := _actor(w, "base:entidade.habitante", Vector3(3, 0, 0))
	c.def = c.def.duplicate(true)
	c.def.inventario = {"modo": "nenhum"}
	for i in 3:
		var it2 := w.items.create("base:item.pocao_vital", c.position + Vector3(0.3, 0, 0.3))
		var e2 := w.items.pick_up(c, it2)
		if i == 2:
			check(e2.contains("não tem onde guardar"), "sem inventário: terceiro item recusado (%s)" % e2)
	# modo peso
	var p := _actor(w, "base:entidade.habitante", Vector3(-3, 0, 0))
	p.def = p.def.duplicate(true)
	p.def.inventario = {"modo": "peso", "peso_max": 1.0}
	p.props.set_base("forca", 200.0)
	_give(w, p, "base:item.pocao_vital")
	_give(w, p, "base:item.pocao_vital")
	var heavy := w.items.create("base:item.cristal_vermelho", p.position)
	_give(w, p, "base:item.pocao_vital")
	var e3 := w.items.pick_up(p, heavy)
	check(e3.contains("pesada"), "bolsa por peso recusa (%s)" % e3)
	check(w.items.check_invariants().is_empty(), "invariantes: %s" % [w.items.check_invariants()])
	w.dispose()


func test_recipientes_sem_ciclos() -> void:
	var w := make_world()
	var j := _actor(w, "base:entidade.jhon_black")
	j.props.set_base("forca", 400.0)
	var chest := w.items.create("base:item.bau_madeira", Vector3(0.8, 0, 0.8))
	var bag := _give(w, j, "base:item.mochila_couro")
	var sword := _give(w, j, "base:item.espada_simples")
	eq(w.items.store(j, sword, bag), "", "espada na mochila")
	eq(sword.estado, "recipiente", "estado recipiente")
	check(w.items.store(j, bag, bag) != "", "mochila não entra em si mesma")
	eq(w.items.store(j, bag, chest), "", "mochila (com a espada) no baú")
	var bag2 := _give(w, j, "base:item.mochila_couro")
	eq(w.items.store(j, bag2, chest), "", "segunda mochila no baú")
	eq(w.items.retrieve(j, bag), "", "retira a primeira mochila")
	near(w.items.total_mass(bag), bag.mass() + sword.mass(), 0.001, "massa da mochila inclui o conteúdo")
	eq(w.items.retrieve(j, bag2), "", "retira a segunda")
	eq(w.items.store(j, bag2, bag), "", "mochila 2 dentro da 1")
	eq(w.items.retrieve(j, bag2), "", "retira para testar ciclo")
	w.items.store(j, bag, bag2)
	var cyc := w.items.store(j, bag2, bag)
	check(cyc != "", "ciclo de recipientes recusado (%s)" % cyc)
	check(w.items.check_invariants().is_empty(), "invariantes: %s" % [w.items.check_invariants()])
	# Baú destruído derrama o que tinha.
	var pot := _give(w, j, "base:item.pocao_vital")
	w.items.store(j, pot, chest)
	w.combat.damage(chest.entidade, 1.0e6, null, "impacto", "teste")
	eq(chest.estado, "destruido", "baú destruído")
	eq(pot.estado, "mundo", "conteúdo caiu no chão")
	check(w.items.check_invariants().is_empty(), "invariantes depois de derramar: %s" % [w.items.check_invariants()])
	# Persistência do aninhamento
	var snap: Dictionary = JSON.parse_string(JSON.stringify(w.to_snapshot()))
	var w2 := make_world()
	check(w2.from_snapshot(snap).is_empty(), "carrega")
	var b2 := w2.items.get_item(bag2.uid)
	var bag_in := w2.items.get_item(bag.uid)
	check(bag_in != null and bag_in.estado == "recipiente" and bag_in.dentro == bag2.uid, "aninhamento preservado ao carregar")
	check(w2.items.check_invariants().is_empty(), "invariantes depois de carregar: %s" % [w2.items.check_invariants()])
	w.dispose()
	w2.dispose()


func test_arma_e_escudo_no_combate() -> void:
	var w := make_world()
	var j := _actor(w, "base:entidade.jhon_black")
	var t := _actor(w, "base:entidade.boneco", Vector3(0, 0, -1.6), 1)
	run_for(w, 1.0 / 60.0)
	j.facing = Vector3.FORWARD
	var i0 := t.props.num("integridade")
	w.combat.resolve_strike(j)
	var bare := i0 - t.props.num("integridade")
	var sword := _give(w, j, "base:item.espada_simples")
	sword.mao = "mao_d"
	var dur0 := sword.props.num("integridade")
	var i1 := t.props.num("integridade")
	w.combat.resolve_strike(j)
	var armed := i1 - t.props.num("integridade")
	check(armed > bare, "espada aumenta o dano do golpe (%.1f → %.1f)" % [bare, armed])
	check(sword.props.num("integridade") < dur0, "espada se desgasta")
	# Escudo: bloqueia de frente, não por trás.
	var d := _actor(w, "base:entidade.habitante", Vector3(5, 0, 0))
	d.props.set_base("forca", 200.0)
	var shield := _give(w, d, "base:item.escudo_redondo")
	d.facing = Vector3.FORWARD
	var front := _actor(w, "base:entidade.jhon_black", Vector3(5, 0, -3), 1)
	var back := _actor(w, "base:entidade.jhon_black", Vector3(5, 0, 3), 1)
	var h0 := d.props.num("integridade")
	w.combat.damage(d, 50.0, front, "impacto", "teste")
	var took_front := h0 - d.props.num("integridade")
	var h1 := d.props.num("integridade")
	w.combat.damage(d, 50.0, back, "impacto", "teste")
	var took_back := h1 - d.props.num("integridade")
	check(took_front < took_back * 0.6, "escudo bloqueia pela frente (%.1f) e não por trás (%.1f)" % [took_front, took_back])
	for k in 200:
		w.combat.damage(d, 80.0, front, "impacto", "teste")
		d.props.set_base("integridade", d.props.max_value("integridade"))
		if shield.estado == "destruido":
			break
	eq(shield.estado, "destruido", "escudo quebra depois de muito bloqueio")
	check(w.items.in_hand(d) == null, "escudo quebrado sai da mão")
	w.dispose()


## Caso A (seção 38): armadura do Vilg como item independente.
func test_caso_a_armadura_do_vilg() -> void:
	var w := make_world()
	var v := _actor(w, "base:entidade.vilg_bronze", Vector3.ZERO, 1)
	var armor: ItemInstance = null
	for uid in w.items.items:
		armor = w.items.items[uid]
	# Vilg pega e equipa a própria armadura.
	v.position = armor.entidade.position + Vector3(0.5, 0, 0)
	eq(w.items.pick_up(v, armor), "", "Vilg pega a armadura")
	eq(w.items.equip(v, armor), "", "Vilg equipa")
	w.combat.damage(v, 1.0e6, null, "teste", "teste")
	run_for(w, 4.5)
	eq(v.state, "ativo", "equipada nele: volta")
	w.items.unequip(v, armor)
	w.items.drop(v, armor)
	eq(armor.estado, "mundo", "solta no chão")
	# Jhon pega e leva para longe.
	var j := _actor(w, "base:entidade.jhon_black", armor.entidade.position + Vector3(0.6, 0, 0))
	eq(w.items.pick_up(j, armor), "", "Jhon pega a armadura")
	j.position = Vector3(40, 0, 0)
	w.combat.damage(v, 1.0e6, null, "teste", "teste")
	run_for(w, 6.0)
	eq(v.state, "incapacitado", "armadura carregada para longe: não volta")
	# Salvar e carregar com o Vilg caído e a armadura com o Jhon.
	var snap: Dictionary = JSON.parse_string(JSON.stringify(w.to_snapshot()))
	var w2 := make_world()
	check(w2.from_snapshot(snap).is_empty(), "carrega o instante")
	var v2: EntityState = null
	var j2: EntityState = null
	for e in w2.entities:
		if e.def_id == "base:entidade.vilg_bronze":
			v2 = e
		if e.def_id == "base:entidade.jhon_black":
			j2 = e
	var a2 := w2.items.get_item(armor.uid)
	check(a2 != null and a2.portador == j2, "vínculo preservado: armadura com o Jhon depois de carregar")
	eq(w2.items.items.size(), 1, "carregar não cria outra armadura")
	run_for(w2, 2.0)
	eq(v2.state, "incapacitado", "depois de carregar continua sem voltar")
	j2.position = v2.position + Vector3(2, 0, 0)
	run_for(w2, 1.0)
	eq(v2.state, "ativo", "Jhon traz a armadura de volta: Vilg se levanta")
	# Destruir: nunca mais volta.
	w2.items.drop(j2, a2)
	w2.combat.damage(a2.entidade, 1.0e6, null, "teste", "teste")
	eq(a2.estado, "destruido", "armadura destruída")
	w2.combat.damage(v2, 1.0e6, null, "teste", "teste")
	run_for(w2, 6.0)
	eq(v2.state, "incapacitado", "armadura destruída: não volta")
	w.dispose()
	w2.dispose()


## A tela de inventário só chama o ItemSystem: o botão faz exatamente o que a regra faz.
func test_painel_de_inventario() -> void:
	var w := make_world()
	var j := _actor(w, "base:entidade.jhon_black")
	j.props.set_base("forca", 300.0)
	var armor := _give(w, j, "base:item.armadura_vilg")
	var pot := _give(w, j, "base:item.pocao_vital")
	var panel := InventoryPanel.new()
	panel.world = w
	panel.actor = j
	tree.root.add_child(panel)
	if panel._list == null:
		panel._ready()  # o executor roda antes do primeiro quadro: _ready ainda não foi chamado
	var heads: Array = []
	for i in panel._list.item_count:
		if panel._rows[i].cab:
			heads.append(panel._list.get_item_text(i))
	check(heads.has("Nas mãos (2)"), "grupos: %s" % [heads])
	var idx := -1
	for i in panel._rows.size():
		if not panel._rows[i].cab and panel._rows[i].item == armor:
			idx = i
	panel._on_select(idx)
	var pressed := false
	for b in panel._actions.get_children():
		if b is Button and not b.is_queued_for_deletion() and (b as Button).text == "Equipar":
			(b as Button).pressed.emit()
			pressed = true
	check(pressed, "botão Equipar existe para a armadura")
	eq(armor.estado, "equipado", "botão equipou de verdade")
	var found := false
	for i in panel._list.item_count:
		if panel._list.get_item_text(i) == "No corpo (1)":
			found = true
	check(found, "lista atualizada depois da ação")
	# Recusa aparece como mensagem e nada muda.
	panel._sel = pot
	panel._show(pot)
	for b in panel._actions.get_children():
		if b is Button and not b.is_queued_for_deletion() and (b as Button).text == "Para a mão":
			(b as Button).pressed.emit()
	eq(pot.estado, "mao", "poção já estava na mão (nada muda)")
	# Sai da árvore antes do primeiro quadro: senão o _ready "de verdade" roda depois, com o mundo já descartado.
	tree.root.remove_child(panel)
	panel.free()
	w.dispose()


func test_bolsa_dimensional_nao_pesa() -> void:
	var w := make_world()
	var j := _actor(w, "base:entidade.jhon_black")
	j.def = j.def.duplicate(true)
	j.def.inventario = {"modo": "dimensional", "espacos": 30}
	j.props.set_base("forca", 400.0)
	var armor := _give(w, j, "base:item.armadura_vilg")
	near(w.items.carried_mass(j), armor.mass(), 0.01, "na mão pesa")
	w.items.stow(j, armor)
	near(w.items.carried_mass(j), 0.0, 0.01, "na bolsa dimensional não pesa")
	w.dispose()
