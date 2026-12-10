extends ForjaTest
## EG 2 (Anexo IV §89–95): o corpo por peças vira UMA malha com esqueleto (juntas = ossos com nome),
## igual na pose de descanso e acompanhando a animação; peças especiais (capa de dupla face) ficam
## presas à junta; expressões vêm do estado real; voo e pouso mudam a pose.


func _actor(reg: ContentRegistry, w: SimWorld, def_id: String) -> Array:
	var e := w.spawn(def_id, Vector3.ZERO, 0, "nenhum")
	var root := Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(root)
	var av := ActorVisual.new()
	root.add_child(av)
	av.use_hero = false        # este teste é do corpo leve (de blocos), que hoje aparece de longe
	av.build(e)
	return [av, e, root]


func test_malha_unica_com_esqueleto() -> void:
	var reg := make_registry()
	var w := make_world(reg)
	var r := _actor(reg, w, "base:entidade.jhon_black")
	var av: ActorVisual = r[0]
	check(not av.baked.is_empty(), "o corpo foi juntado")
	var sk: Skeleton3D = av.baked.skeleton
	for bone in ["quadril", "coluna", "peito", "cabeca", "ombro_d", "cotovelo_d", "mao_d", "coxa_e", "joelho_e", "pe_e", "sobrancelha_d", "boca"]:
		check(sk.find_bone(bone) >= 0, "osso '%s' (anatomia por identificador)" % bone)
	var meshes := []
	_meshes(av, meshes)
	var body := meshes.filter(func(m: MeshInstance3D) -> bool: return m.skin != null)
	eq(body.size(), 1, "uma malha com esqueleto")
	check(int(av.baked.pecas) >= 30, "juntou %d peças" % int(av.baked.pecas))
	check(meshes.size() <= 8, "sobram poucas malhas separadas (%d): capa de dupla face e aura" % meshes.size())
	# Na pose de descanso, cada osso está onde a junta está.
	BodyBaker.sync(av.baked)
	sk.force_update_all_bone_transforms()
	var worst := 0.0
	for pr in av.baked.bones:
		var n: Node3D = pr[0]
		var gp := sk.get_bone_global_pose(int(pr[1]))
		worst = maxf(worst, gp.origin.distance_to(BodyBaker._rest_global(n, av._body_root).origin))
	check(worst < 0.001, "ossos e juntas coincidem (pior %.5f m)" % worst)
	# Mexendo numa junta, o osso acompanha no quadro seguinte.
	(av.j.ombro_d as Node3D).rotation.x = 1.2
	BodyBaker.sync(av.baked)
	sk.force_update_all_bone_transforms()
	var b := sk.find_bone("mao_d")
	var hand := _chain(sk, b)
	near(hand.origin.distance_to(BodyBaker._rest_global(av.j.mao_d, av._body_root).origin), 0.0, 0.001, "a mão (osso) segue o ombro girado")
	check(hand.origin.distance_to(sk.get_bone_global_rest(b).origin) > 0.2, "e saiu do lugar de descanso")
	# A peça presa ao osso: um vértice da malha na pose de descanso fica no lugar da peça original.
	var mi: MeshInstance3D = av.baked.mesh_instance
	check(mi.mesh.get_surface_count() == 1, "uma superfície (um material)")
	(r[2] as Node).queue_free()
	w.dispose()


## Pose global do osso pela cadeia de poses locais (fora da árvore o Skeleton3D não recalcula sozinho).
func _chain(sk: Skeleton3D, b: int) -> Transform3D:
	var t := sk.get_bone_pose(b)
	var p := sk.get_bone_parent(b)
	while p >= 0:
		t = sk.get_bone_pose(p) * t
		p = sk.get_bone_parent(p)
	return t


func _meshes(n: Node, out: Array) -> void:
	for c in n.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).visible:
			out.append(c)
		_meshes(c, out)


func test_formas_diferentes() -> void:
	var reg := make_registry()
	var w := make_world(reg)
	for id in ["base:entidade.vilg_bronze", "base:entidade.habitante", "base:entidade.rocha", "base:entidade.armadura_vilg", "base:entidade.boneco"]:
		var r := _actor(reg, w, id)
		var av: ActorVisual = r[0]
		check(not av.baked.is_empty(), "%s: juntado" % id)
		var meshes := []
		_meshes(av, meshes)
		check(meshes.size() <= 8, "%s: poucas malhas (%d)" % [id, meshes.size()])
		(r[2] as Node).queue_free()
	w.dispose()


func test_expressoes_do_estado() -> void:
	var reg := make_registry()
	var w := make_world(reg)
	var e := w.spawn("base:entidade.habitante", Vector3.ZERO, 0, "ia")
	eq(ActorVisual.expression_for(e), "neutra", "parado: neutra")
	e.ai_state.comportamento = "fugir"
	eq(ActorVisual.expression_for(e), "medo", "fugindo: medo")
	e.props.set_base("integridade", e.props.max_value("integridade") * 0.1)
	eq(ActorVisual.expression_for(e), "pavor", "fugindo muito ferido: pavor")
	e.ai_state.erase("comportamento")
	e.hurt_timer = 0.2
	eq(ActorVisual.expression_for(e), "dor", "acabou de apanhar: dor")
	e.hurt_timer = 0.0
	e.props.set_base("integridade", e.props.max_value("integridade"))
	eq(ActorVisual.expression_for(e, true), "surpresa", "ouviu algo forte: surpresa")
	var h := w.spawn("base:entidade.jhon_black", Vector3(3, 0, 0), 0, "ia")
	eq(ActorVisual.expression_for(h), "confianca", "herói inteiro e tranquilo: confiança")
	h.strike_timer = 0.2
	eq(ActorVisual.expression_for(h), "raiva", "golpeando: raiva")
	h.strike_timer = 0.0
	h.memory.emocao = "tristeza"
	eq(ActorVisual.expression_for(h), "tristeza", "acontecimento pode impor a emoção")
	for k in ActorVisual.EXPRESSOES:
		var x: Dictionary = ActorVisual.EXPRESSOES[k]
		check(x.has("giro") and x.has("boca_a") and x.has("postura"), "%s completa" % k)
	# No corpo: medo levanta o lado de dentro das sobrancelhas e abre a boca.
	var root := Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(root)
	var av := ActorVisual.new()
	root.add_child(av)
	av.use_hero = false        # este teste é do corpo leve (de blocos), que hoje aparece de longe
	av.build(e)
	e.ai_state.comportamento = "fugir"
	for k in 30:
		av._process(1.0 / 30.0)
	eq(av.expression, "medo", "o corpo mostra medo")
	check((av.j.sobrancelha_d as Node3D).rotation.z < -0.2 and (av.j.boca as Node3D).scale.y > 2.0, "sobrancelhas e boca de medo")
	root.queue_free()
	w.dispose()


func test_voo_e_pouso_na_pose() -> void:
	var reg := make_registry()
	var w := make_world(reg)
	var e := w.spawn("base:entidade.cometa", Vector3.ZERO, 0, "nenhum")
	var root := Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(root)
	var av := ActorVisual.new()
	root.add_child(av)
	av.use_hero = false        # este teste é do corpo leve (de blocos), que hoje aparece de longe
	av.build(e)
	e.flying = true
	e.on_ground = false
	e.position.y = 30.0
	e.velocity = Vector3(0, 0, -80)
	for k in 60:
		av._process(1.0 / 30.0)
	var pose: Node3D = av.get_child(0) as Node3D
	check(av._body_root.rotation.x < -0.9, "voando rápido, o corpo deita para a frente (%.2f)" % av._body_root.rotation.x)
	check((av.j.ombro_d as Node3D).rotation.x > 2.0, "braço à frente")
	e.velocity = Vector3.ZERO
	for k in 60:
		av._process(1.0 / 30.0)
	check(absf(av._body_root.rotation.x) < 0.2, "parado no ar, de pé")
	e.flying = false
	e.velocity = Vector3(0, -15, 0)
	av._process(1.0 / 30.0)
	e.on_ground = true
	e.position.y = 0.0
	e.velocity = Vector3.ZERO
	av._process(1.0 / 30.0)
	check(av._land > 0.0, "pousou de uma queda forte: joelhos dobram")
	root.queue_free()
	w.dispose()
