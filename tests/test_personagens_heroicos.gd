extends ForjaTest
## Pedido "Personagens low poly heroicos": corpo feito por artista (pacotes CC0 do Quaternius) em
## todo humanoide — corpo base, traje em peças, cabelo, animações, expressão, equipamento que aparece
## no corpo, substituto leve de longe — sem mudar simulação nem dados antigos.

const U := "base:universo.exemplos"


func _holder() -> Node3D:
	var n := Node3D.new()
	Engine.get_main_loop().root.add_child(n)
	return n


func _names(hb: HeroBody, reg: String) -> Array:
	return (hb._parts.get(reg, []) as Array).map(func(m: MeshInstance3D) -> String: return str(m.mesh.resource_name) + "|" + str(m.name))


## Itens 1 e 2: os pacotes estão no projeto com a licença; corpo base de homem e de mulher no mesmo esqueleto.
func test_pacotes_no_projeto_e_troca_de_corpo_base() -> void:
	check(HeroBody.available(), "os modelos estão no projeto")
	for f in ["corpos/LICENCA.txt", "trajes/LICENCA.txt", "animacoes/LICENCA.txt"]:
		var txt := FileAccess.get_file_as_string(HeroBody.DIR + f)
		check(txt.contains("CC0"), "licença CC0 guardada junto de %s" % f.get_base_dir())
	check(FileAccess.file_exists("res://docs/LICENCAS_TERCEIROS.md"), "origem e licença registradas em docs/")
	var root := _holder()
	var reg := make_registry("ph_base")
	var jhon := reg.get_def("base:entidade.jhon_black")
	var m := HeroBody.new()
	root.add_child(m)
	check(m.build(jhon.corpo, jhon), "Jhon Black monta com o corpo novo")
	eq(m.sex, "m", "corpo base de homem")
	eq(m.skeleton.get_bone_count(), 65, "esqueleto de 65 ossos")
	for bone in ["pelvis", "Head", "neck_01", "hand_r", "hand_l", "foot_l", "foot_r", "clavicle_l"]:
		check(m.skeleton.find_bone(bone) >= 0, "osso %s existe" % bone)
	for reg_name in ["tronco", "bracos", "pernas", "pes", "cabeca", "cabelo", "sobrancelha", "olhos"]:
		check(not (m._parts.get(reg_name, []) as Array).is_empty(), "região '%s' tem malha" % reg_name)
	var head_tris: int = (m._parts.cabeca[0] as MeshInstance3D).mesh.surface_get_array_index_len(0) / 3
	check(head_tris > 500 and head_tris < 6000, "do corpo base fica só a cabeça (%d triângulos de ~14 mil)" % head_tris)
	check(m.triangle_count() > 15000 and m.triangle_count() < 40000, "personagem vestido: %d triângulos" % m.triangle_count())
	check(m.player.get_animation_list().size() >= 80, "biblioteca de animações ligada (%d)" % m.player.get_animation_list().size())
	for a in ["Idle", "Walk", "Jog_Fwd", "Sprint", "Jump", "Roll", "Punch_Jab", "Sword_Regular_A", "Spell_Simple_Idle", "Death01", "Sitting_Idle"]:
		check(m.has(a), "animação %s" % a)
	# Animações só pelos giros (e a altura da bacia): nenhuma mexe em escala nem em posição de outro osso.
	var bad := 0
	for a in m.player.get_animation_list():
		var an := m.player.get_animation(a)
		for t in an.get_track_count():
			if an.track_get_type(t) == Animation.TYPE_SCALE_3D or (an.track_get_type(t) == Animation.TYPE_POSITION_3D and not str(an.track_get_path(t)).ends_with(":pelvis")):
				bad += 1
	eq(bad, 0, "as animações entram pelos giros dos ossos (e a bacia)")
	# Troca de corpo base: mulher.
	var c2: Dictionary = (jhon.corpo as Dictionary).duplicate(true)
	c2.base = "f"
	var f := HeroBody.new()
	root.add_child(f)
	check(f.build(c2, jhon), "monta com o corpo base de mulher")
	eq(f.sex, "f", "corpo base trocado")
	check(str((f._parts.tronco[0] as MeshInstance3D).name).begins_with("Female"), "o traje é o do corpo de mulher (%s)" % str((f._parts.tronco[0] as MeshInstance3D).name))
	check(str((m._parts.tronco[0] as MeshInstance3D).name).begins_with("Male"), "e o do homem continua o dele")
	eq(f.skeleton.get_bone_count(), 65, "mesmo esqueleto")
	var f_tris: int = ((f._parts.cabeca[0] as MeshInstance3D).mesh.surface_get_array_index_len(0) / 3) if (f._parts.cabeca[0] as MeshInstance3D).mesh.get_surface_count() > 0 else 0
	check(f_tris > 500, "a mulher também tem cabeça (%d triângulos)" % f_tris)
	# Sem o campo novo, o gênero da ficha decide.
	var hab := reg.get_def("base:entidade.habitante").duplicate(true)
	hab.identidade = {"genero": "f"}
	eq(HeroBody.sex_of(hab.corpo, hab), "f", "ficha antiga de mulher abre com corpo de mulher")
	eq(HeroBody.sex_of(reg.get_def("base:entidade.habitante").corpo, reg.get_def("base:entidade.habitante")), "m", "sem nada dito: homem")
	root.queue_free()


## Itens 4, 6 e 7: traje em peças trocáveis por região, cabelo, capuz, cores sóbrias; ficha antiga abre igual.
func test_traje_em_pecas_cabelo_cores_e_ficha_antiga() -> void:
	var root := _holder()
	var reg := make_registry("ph_traje")
	var jhon := reg.get_def("base:entidade.jhon_black")
	var antes := JSON.stringify(jhon)
	var hab := reg.get_def("base:entidade.habitante")
	eq(str(HeroBody.default_outfit(jhon.corpo, jhon).tronco), "ranger", "herói sem traje na ficha: couro e fivelas")
	eq(str(HeroBody.default_outfit(hab.corpo, hab).tronco), "peasant", "gente comum: pano simples")
	var hb := HeroBody.new()
	root.add_child(hb)
	hb.build(jhon.corpo, jhon)
	eq(JSON.stringify(jhon), antes, "montar o corpo não muda a ficha (só apresentação)")
	var tronco_a := str((hb._parts.tronco[0] as MeshInstance3D).name)
	var c: Dictionary = (jhon.corpo as Dictionary).duplicate(true)
	c.traje = {"tronco": "peasant", "pes": "peasant", "capuz": false, "ombreira": true}
	hb.build(c, jhon)
	check(str((hb._parts.tronco[0] as MeshInstance3D).name) != tronco_a and str((hb._parts.tronco[0] as MeshInstance3D).name).contains("Peasant"), "trocar a peça do tronco troca a malha")
	check(str((hb._parts.pernas[0] as MeshInstance3D).name).contains("Ranger"), "as outras regiões ficam como estavam")
	check(not (hb._parts.get("ombreira", []) as Array).is_empty(), "ombreira ligada aparece")
	check(not (hb._parts.cabelo as Array).is_empty(), "sem capuz, tem cabelo")
	c.traje.capuz = true
	hb.build(c, jhon)
	check(not (hb._parts.get("capuz", []) as Array).is_empty() and (hb._parts.cabelo as Array).is_empty(), "com capuz, o cabelo fica por baixo")
	# Penteados: cada um é outra malha; o antigo vira o novo mais parecido.
	var seen := {}
	for hk in HeroBody.CABELOS:
		var ch: Dictionary = (jhon.corpo as Dictionary).duplicate(true)
		ch.cabelo_modelo = hk
		hb.build(ch, jhon)
		var arr: Array = hb._parts.cabelo
		seen[hk] = str((arr[0] as MeshInstance3D).name) if not arr.is_empty() else "(nada)"
	eq(str(seen.careca), "(nada)", "sem cabelo")
	check(str(seen.longo) != str(seen.partido) and str(seen.coques) != str(seen.raspado), "penteados diferentes: %s" % str(seen))
	eq(str(HeroBody.CABELO_ANTIGO.get("longo", "")), "longo", "penteado antigo 'longo' continua longo")
	# Barba só no corpo de homem.
	var cb: Dictionary = (jhon.corpo as Dictionary).duplicate(true)
	cb.barba = true
	hb.build(cb, jhon)
	var n_m: int = (hb._parts.cabelo as Array).size()
	cb.base = "f"
	hb.build(cb, jhon)
	check(n_m > (hb._parts.cabelo as Array).size(), "barba entra no homem e não na mulher")
	# Regra de estilo: cores herdadas das fichas antigas ficam sóbrias; as escolhidas na Forja valem.
	var viva := HeroBody.sober(Color("#ff2020"), 0.30, 0.50)
	check(viva.v <= 0.301 and viva.s <= 0.501, "vermelho vivo herdado vira escuro (v %.2f, s %.2f)" % [viva.v, viva.s])
	var cc: Dictionary = (jhon.corpo as Dictionary).duplicate(true)
	cc.cores.roupa = "#ff2020"
	hb.build(cc, jhon)
	var mat := (hb._parts.tronco[0] as MeshInstance3D).get_surface_override_material(0) as ShaderMaterial
	check(mat != null, "o traje usa o material que tinge pano, couro e metal")
	var tec: Color = mat.get_shader_parameter("tecido")
	check(tec.v <= 0.31, "roupa antiga vermelho vivo entra escurecida (v %.2f)" % tec.v)
	cc.cores.tecido = "#7a1010"
	hb.build(cc, jhon)
	tec = ((hb._parts.tronco[0] as MeshInstance3D).get_surface_override_material(0) as ShaderMaterial).get_shader_parameter("tecido")
	near(tec.r, Color("#7a1010").r, 0.02, "cor de tecido escolhida na Forja vale como está")
	# Cor por peça.
	cc.cores_peca = {"pernas": {"tecido": "#102040"}}
	hb.build(cc, jhon)
	var leg: Color = ((hb._parts.pernas[0] as MeshInstance3D).get_surface_override_material(0) as ShaderMaterial).get_shader_parameter("tecido")
	near(leg.b, Color("#102040").b, 0.02, "a peça com cor própria usa a dela")
	tec = ((hb._parts.tronco[0] as MeshInstance3D).get_surface_override_material(0) as ShaderMaterial).get_shader_parameter("tecido")
	near(tec.r, Color("#7a1010").r, 0.02, "e as outras continuam com a geral")
	# Medidas por escala nos ossos, dentro de limites.
	var cm: Dictionary = (jhon.corpo as Dictionary).duplicate(true)
	cm.ombros = 9.0
	cm.cabeca = 5.0
	cm.altura = 2.7
	hb.build(cm, jhon)
	check(hb.skeleton.get_bone_pose_scale(hb.skeleton.find_bone("clavicle_l")).y <= 1.21, "ombro exagerado fica no limite que não deforma")
	check(hb.skeleton.get_bone_pose_scale(hb.skeleton.find_bone("Head")).x <= 1.09, "cabeça não incha (nada de cabeça aumentada)")
	near(hb.scale.y, 2.7 / 1.8, 0.001, "altura por escala do corpo")
	# Ficha de antes da mudança: abre com o corpo novo e padrões, sem perder nada.
	var velha := {"id": ForjaUUID.v4(), "tipo": "entidade", "schema_version": 1, "revision": 1, "nome": "Antiga", "tags": ["heroi"],
		"corpo": {"altura": 1.75, "cabelo": "espetado", "cores": {"pele": "#c4906c", "roupa": "#aa3333"}}, "poderes": ["base:poder.energia_vermelha"], "propriedades": {}}
	var copia := JSON.stringify(velha)
	check(hb.build(velha.corpo, velha), "ficha antiga (sem base, traje nem cabelo novo) monta")
	eq(JSON.stringify(velha), copia, "e continua igual, com poderes e tudo")
	root.queue_free()


## Itens 3, 5, 9: no jogo — o ator usa o corpo novo, anima pelo estado real, mostra expressão, o equipamento
## aparece e some, longe vira o corpo leve; e a simulação (colisão, alcance) não muda.
func test_ator_anima_equipa_e_troca_de_longe() -> void:
	var root := _holder()
	var reg := make_registry("ph_ator")
	var w := make_world(reg)
	var e := w.spawn("base:entidade.vilg_bronze", Vector3.ZERO, 0)
	var r0 := e.radius
	var h0 := e.height
	var av := ActorVisual.new()
	root.add_child(av)
	av.build(e)
	check(av.hero != null, "o ator humanoide usa o corpo novo")
	eq(ActorVisual.of(e), av, "quem desenha itens acha o ator pela entidade")
	near(e.radius, r0, 0.0001, "colisão igual (só apresentação)")
	near(e.height, h0, 0.0001, "altura da simulação igual")
	check(av.baked.is_empty() and not av._old_built, "o corpo de blocos não é montado enquanto o personagem está perto")
	# Estado → animação.
	av._animate_all(0.016)
	eq(av.hero.current(), "Idle", "parado: Idle")
	e.velocity = Vector3(0, 0, -1.4)
	av._animate_all(0.016)
	eq(av.hero.current(), "Walk", "andando devagar: Walk")
	e.velocity = Vector3(0, 0, -5.0)
	av._animate_all(0.016)
	eq(av.hero.current(), "Jog_Fwd", "correndo: Jog")
	e.velocity = Vector3(0, 0, -10.0)
	av._animate_all(0.016)
	eq(av.hero.current(), "Sprint", "disparado: Sprint")
	e.velocity = Vector3.ZERO
	e.strike_combo = 0
	e.strike_timer = CombatResolver.STRIKE_TIME
	av._animate_all(0.016)
	eq(av.hero.current(), "Punch_Jab", "golpe sem arma: soco")
	e.strike_timer = 0.0
	av._animate_all(0.016)
	av.armed_until = av.clock() + 1.0
	e.strike_combo = 1
	e.strike_timer = CombatResolver.STRIKE_TIME
	av._animate_all(0.016)
	eq(av.hero.current(), "Sword_Regular_B", "golpe com arma na mão: espada, pelo combo")
	e.strike_timer = 0.0
	av.hero.player.stop()
	e.flying = true
	e.on_ground = false
	e.velocity = Vector3(0, 0, -18.0)
	for i in 30:
		av._animate_all(0.016)
	eq(av.hero.current(), "Swim_Fwd", "voando rápido: corpo deitado, braços à frente")
	e.velocity = Vector3(0, 0, -0.5)
	av._animate_all(0.016)
	eq(av.hero.current(), "Swim_Idle", "pairando: em pé no ar")
	e.flying = false
	e.on_ground = true
	e.velocity = Vector3.ZERO
	e.memory.cinema_pose = "sentar"
	av._animate_all(0.016)
	eq(av.hero.current(), "Sitting_Idle", "pose do Cinema: sentar")
	e.memory.erase("cinema_pose")
	# Expressão no rosto: raiva fecha o cenho e cerra os olhos; surpresa abre.
	av.preview_expression = "raiva"
	for i in 40:
		av._animate_all(0.016)
	var raiva := av.hero._expr
	av.preview_expression = "surpresa"
	for i in 40:
		av._animate_all(0.016)
	var surpresa := av.hero._expr
	check(raiva.x > surpresa.x + 0.3, "raiva inclina as sobrancelhas mais que surpresa (%.2f × %.2f)" % [raiva.x, surpresa.x])
	check(surpresa.y > raiva.y and surpresa.z > raiva.z, "surpresa sobe a sobrancelha e abre o olho")
	check((av.hero._brow_pivots as Array).size() == 2 and (av.hero._eye_pivots as Array).size() == 2, "duas sobrancelhas e dois olhos, cada um com o seu eixo")
	av.preview_expression = ""
	# Equipamento: aparece como peça do traje e some quando é tirado.
	var antes_ombreira: bool = not (av.hero._parts.get("ombreira", []) as Array).is_empty()
	var armadura := reg.get_def("base:item.armadura_vilg")
	check(av.wear("item_teste", armadura.equipavel.regioes, armadura.corpo.cores), "o corpo novo cuida do equipamento (sem cópia solta do item)")
	av._animate_all(0.016)
	check(not (av.hero._parts.get("ombreira", []) as Array).is_empty(), "armadura equipada: a ombreira aparece no corpo")
	var m_eq := (av.hero._parts.tronco[0] as MeshInstance3D).get_surface_override_material(0) as ShaderMaterial
	var cor_eq: Color = m_eq.get_shader_parameter("couro")
	check(cor_eq.r > cor_eq.b + 0.1, "e o tronco pega o bronze da armadura")
	for i in 40:
		av._animate_all(0.016)            # 0,64 s sem ninguém avisar que ainda veste
	eq(not (av.hero._parts.get("ombreira", []) as Array).is_empty(), antes_ombreira, "tirada a armadura, a peça some")
	var cor_sem: Color = ((av.hero._parts.tronco[0] as MeshInstance3D).get_surface_override_material(0) as ShaderMaterial).get_shader_parameter("couro")
	check(not cor_sem.is_equal_approx(cor_eq), "e a cor volta à do traje")
	# Item na mão: preso ao osso da mão (acompanha o golpe no mesmo quadro) e avisa que o golpe é de arma.
	var wfx := WorldEffectsView.new()
	root.add_child(wfx)
	wfx.setup(w)
	var esp := w.items.create("base:item.espada_simples", e.position)
	eq(w.items.pick_up(e, esp), "", "pega a espada")
	wfx._sync_held_items()
	var held: Node3D = wfx._held_items.get(esp.uid)
	check(held != null and held.get_parent() is BoneAttachment3D and (held.get_parent() as BoneAttachment3D).bone_name == "hand_r", "a espada fica presa ao osso da mão direita")
	check(av.armed, "com arma na mão o golpe vira de espada")
	var solto: float = held.position.length() * (held.get_parent() as Node3D).global_basis.get_scale().y
	check(solto < 0.45, "e junto da palma (%.2f m do osso)" % solto)
	av._worn_sig = "força refazer"
	av._sync_worn_look()                    # o corpo é refeito (troca de peça): o item não pode sumir nem dar erro
	wfx._sync_held_items()
	held = wfx._held_items.get(esp.uid)
	check(is_instance_valid(held) and not held.is_queued_for_deletion() and held.get_parent() == av.hero.bone_anchor("hand_r"), "corpo refeito: a espada continua na mão, no osso do corpo novo")
	w.items.drop(e, esp)
	wfx._sync_held_items()
	check(not wfx._held_items.has(esp.uid), "largou: some da mão")
	# De longe: corpo leve (o de blocos, uma malha) no lugar do novo.
	av.set_far(true)
	check(av._far and not av.hero.visible and av._old_built, "longe, o personagem usa o corpo leve")
	check(not av.j.is_empty(), "o corpo leve é o de blocos, montado só agora")
	check(not av.wear("x", ["tronco"], {}), "e o equipamento volta a ser desenhado do jeito antigo")
	av._animate_all(0.016)
	av.set_far(false)
	check(not av._far and av.hero.visible, "de perto volta o corpo novo")
	check(ActorVisual.LOD_LONGE >= 40.0 and ActorVisual.LOD_LONGE <= 80.0, "a troca acontece a dezenas de metros (%d m)" % int(ActorVisual.LOD_LONGE))
	# Morto: cai e fica.
	e.state = "morto"
	av._animate_all(0.016)
	eq(av.hero.current(), "Death01", "morto: animação de queda")
	# Corpo antigo a pedido da ficha, e corpos não humanoides não usam o novo.
	var d2 := reg.get_def("base:entidade.habitante").duplicate(true)
	d2.corpo.corpo_antigo = true
	var e2 := w.spawn(d2, Vector3(5, 0, 0), 0)
	var av2 := ActorVisual.new()
	root.add_child(av2)
	av2.build(e2)
	check(av2.hero == null and av2._old_built, "ficha que pede o corpo antigo fica com ele")
	var lobo := w.spawn(Species.creature_def(reg.get_def("base:especie.lobo_cinza"), 3), Vector3(9, 0, 0), 1)
	var av3 := ActorVisual.new()
	root.add_child(av3)
	av3.build(lobo)
	check(av3.hero == null, "quadrúpede continua com o corpo dele")
	w.dispose()
	root.queue_free()
