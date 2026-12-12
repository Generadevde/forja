extends ForjaTest
## Etapa 8 — Materiais que reagem (MT-01 a MT-08).

const ROOT := "user://teste_materiais8"
const ACO := "base:material.aco"


func _steps(w: SimWorld, secs: float) -> void:
	for i in int(secs * 60.0):
		w.step(w.clock.step(1.0 / 60.0))


func _item(reg: ContentRegistry, mat_id: String, cat: String) -> Dictionary:
	return Materials.sample_item(reg.get_def(mat_id), cat)


## MT-01: o tipo "material" existe na biblioteca com os doze materiais pedidos e as propriedades pedidas.
func test_mt01_tipo_material_e_os_doze() -> void:
	var reg := make_registry("mt01")
	check("material" in DefTypes.TIPOS, "tipo material na biblioteca")
	for k in ["aco", "ferro", "bronze", "ouro", "madeira", "couro", "tecido", "pedra", "vidro", "cristal", "osso", "gelo"]:
		var m := Materials.get_def(reg, k)
		check(not m.is_empty(), "material %s" % k)
		for p in ["dureza", "elasticidade", "res_calor", "res_frio", "res_corte", "condutividade"]:
			check(m.get("propriedades", {}).has(p), "%s tem %s" % [k, p])
		check(float(m.get("densidade", 0.0)) > 0.0, "%s tem peso por volume" % k)
		check(DefTypes.validate(m).is_empty(), "%s é válido (%s)" % [k, str(DefTypes.validate(m))])
	check(Materials.prop(Materials.get_def(reg, "aco"), "dureza") > Materials.prop(Materials.get_def(reg, "ouro"), "dureza"), "aço mais duro que ouro")
	# Validação recusa o que não faz sentido.
	var ruim := Materials.blank("Ruim", Materials.get_def(reg, "aco"))
	ruim.propriedades.dureza = 250
	ruim.densidade = 0
	var errs := DefTypes.validate(ruim)
	check(errs.size() >= 2, "propriedade fora de 0–100 e peso zero são recusados (%s)" % str(errs))
	# Peso pelo volume: o mesmo tamanho pesa mais em ouro que em madeira.
	var esp_ouro := _item(reg, "base:material.ouro", "arma")
	var esp_mad := _item(reg, "base:material.madeira", "arma")
	check(Materials.mass_for(reg, esp_ouro, 0.3) > Materials.mass_for(reg, esp_mad, 0.3) * 10.0, "0,3 litro de ouro pesa muito mais que de madeira (%.1f × %.1f kg)" % [Materials.mass_for(reg, esp_ouro, 0.3), Materials.mass_for(reg, esp_mad, 0.3)])


## MT-02: material por peça; os itens que vêm com a FORJA têm material; item criado referencia o material.
func test_mt02_material_por_peca() -> void:
	var reg := make_registry("mt02")
	for d in reg.list("item"):
		check(Materials.has_material(d), "%s tem material" % str(d.nome))
		for p in Materials.pieces(d):
			check(not Materials.get_def(reg, str(p.material)).is_empty(), "%s: material da peça '%s' existe" % [str(d.nome), str(p.rotulo)])
	var esp := reg.get_def("base:item.espada_simples")
	var pcs := Materials.pieces(esp)
	eq(pcs.size(), 2, "a espada simples tem duas peças")
	eq(str(pcs[0].material), ACO, "lâmina de aço")
	eq(str(pcs[1].material), "base:material.madeira", "cabo de madeira")
	near(float(pcs[0].parte) + float(pcs[1].parte), 1.0, 0.001, "as partes somam o item inteiro")
	eq(str(Materials.main(reg, esp).id), ACO, "o material principal é o da peça maior")
	eq(Materials.category(esp), "arma", "categoria: arma")
	eq(Materials.category(reg.get_def("base:item.escudo_redondo")), "escudo", "categoria: escudo")
	eq(Materials.category(reg.get_def("base:item.armadura_vilg")), "armadura", "categoria: armadura")
	# Material seu citado por um item segura a exclusão.
	var novo := Materials.blank("Aço de teste", Materials.get_def(reg, "aco"))
	var r := reg.save_def(novo)
	check(bool(r.ok), "material novo gravado (%s)" % str(r.get("erro", "")))
	var it := _item(reg, str(r.def.id), "armadura")
	it.id = ForjaUUID.v4()
	check(str(r.def.id) in DefTypes.references(it), "o item referencia o material criado")
	check(not ACO in DefTypes.references(esp), "material que vem com a FORJA não precisa segurar")


## MT-03: cada família reage do seu jeito, em dados; sem sorteio; item encantado não reage.
func test_mt03_reacoes_por_material() -> void:
	var reg := make_registry("mt03")
	var casos := [
		["aco", "armadura", "impacto", 1500.0, "amassado"], ["aco", "arma", "impacto", 1500.0, "entortado"], ["aco", "arma", "vibracao", 400.0, "entortado"],
		["madeira", "escudo", "impacto", 300.0, "rachado"], ["madeira", "escudo", "calor", 150.0, "queimado"],
		["pedra", "armadura", "impacto", 600.0, "trincado"], ["pedra", "armadura", "vibracao", 300.0, "esfarelado"],
		["vidro", "escudo", "impacto", 80.0, "estilhacado"], ["cristal", "escudo", "vibracao", 80.0, "estilhacado"],
		["gelo", "escudo", "calor", 60.0, "derretido"], ["tecido", "armadura", "corte", 200.0, "rasgado"], ["tecido", "armadura", "calor", 100.0, "queimado"],
		["couro", "armadura", "corte", 300.0, "rasgado"], ["osso", "arma", "impacto", 400.0, "trincado"]]
	for c in casos:
		var p := {"defs": {}, "base": {}}
		var ch := Materials.react(reg, _item(reg, "base:material." + str(c[0]), str(c[1])), p, str(c[2]), float(c[3]))
		check(ch.any(func(x: Dictionary) -> bool: return str(x.estado) == str(c[4])), "%s (%s) com %s de %d → %s (%s)" % [c[0], c[1], c[2], int(c[3]), c[4], str(Materials.state_of(p))])
	# O que NÃO reage: pedra não queima, ouro e bronze não enferrujam, gelo não liga para frio.
	var q := {"defs": {}, "base": {}}
	check(Materials.react(reg, _item(reg, "base:material.pedra", "armadura"), q, "calor", 5000.0).is_empty(), "pedra não queima")
	check(Materials.react(reg, _item(reg, "base:material.bronze", "armadura"), q, "agua_tempo", 5000.0).is_empty(), "bronze não enferruja")
	check(not Materials.react(reg, _item(reg, "base:material.ferro", "armadura"), q, "agua_tempo", 200.0).is_empty(), "ferro enferruja")
	check(Materials.react(reg, _item(reg, "base:material.gelo", "escudo"), {"defs": {}, "base": {}}, "frio", 5000.0).is_empty(), "gelo não liga para frio")
	# Abaixo do limiar nada acontece; mais duro aguenta mais; a mesma pancada dá sempre o mesmo.
	check(Materials.react(reg, _item(reg, ACO, "armadura"), {"defs": {}, "base": {}}, "impacto", 150.0).is_empty(), "pancada fraca não amassa o aço")
	var a := {"defs": {}, "base": {}}
	var o := {"defs": {}, "base": {}}
	Materials.react(reg, _item(reg, ACO, "armadura"), a, "impacto", 500.0)
	Materials.react(reg, _item(reg, "base:material.ouro", "armadura"), o, "impacto", 500.0)
	check(Materials.level(o, "amassado") > Materials.level(a, "amassado") * 2.0, "a mesma pancada amassa muito mais o ouro que o aço (%.2f × %.2f)" % [Materials.level(o, "amassado"), Materials.level(a, "amassado")])
	var a2 := {"defs": {}, "base": {}}
	Materials.react(reg, _item(reg, ACO, "armadura"), a2, "impacto", 500.0)
	near(Materials.level(a2, "amassado"), Materials.level(a, "amassado"), 0.000001, "sem sorteio: mesmo resultado")
	# Acumula e tem teto.
	for i in 30:
		Materials.react(reg, _item(reg, ACO, "armadura"), a, "impacto", 900.0)
	near(Materials.level(a, "amassado"), 1.0, 0.0001, "muitas pancadas levam ao máximo (e não passa de 100%)")
	# Encantado não reage.
	var enc := _item(reg, "base:material.vidro", "escudo")
	enc.encantado = true
	check(Materials.react(reg, enc, {"defs": {}, "base": {}}, "impacto", 9000.0).is_empty(), "item encantado não reage")
	check(not Materials.reacts(reg.get_def("base:item.armadura_vilg")) and Materials.has_material(reg.get_def("base:item.armadura_vilg")), "a armadura de Vilg tem material (bronze) mas é encantada")
	# Reações são dados editáveis: um material com reação própria.
	var m := Materials.blank("Madeira que não queima", Materials.get_def(reg, "madeira"))
	m.reacoes = [{"gatilho": "impacto", "estado": "rachado", "limiar": 80, "escala": 350}]
	var rm := reg.save_def(m)
	check(Materials.react(reg, _item(reg, str(rm.def.id), "escudo"), {"defs": {}, "base": {}}, "calor", 5000.0).is_empty(), "madeira com as reações editadas não queima")
	check(not Materials.react(reg, _item(reg, str(rm.def.id), "escudo"), {"defs": {}, "base": {}}, "impacto", 500.0).is_empty(), "mas racha")


## MT-04: o estado muda como o item funciona — na luta de verdade.
func test_mt04_estado_muda_o_item_na_luta() -> void:
	var reg := make_registry("mt04")
	var w := make_world(reg)
	w.arena_radius = 1.0e9
	# --- espada entortada bate menos e erra mais
	var a := w.spawn("base:entidade.habitante", Vector3.ZERO, 0)
	a.controller = "nenhum"
	a.props.define("carga_max", {"tipo": "float", "base": 200.0})
	var alvo := w.spawn("base:entidade.habitante", Vector3(0, 0, -1.2), 1)
	alvo.controller = "nenhum"
	alvo.props.set_base("integridade_max", 1.0e7)
	alvo.props.set_base("integridade", 1.0e7)
	a.intent.aim_dir = Vector3(0, 0, -1)
	var esp := w.items.create(_item(reg, ACO, "arma"), a.position)
	eq(w.items.pick_up(a, esp), "", "pega a espada")
	var d0 := esp.props.num("dano")
	var hits := [0]
	var forces := []
	w.bus.struck.connect(func(x: EntityState, _y: EntityState, f: float) -> void:
		if x == a:
			hits[0] += 1
			forces.append(f))
	for k in 10:
		alvo.position = Vector3(0, 0, -1.2)
		alvo.velocity = Vector3.ZERO
		a.position = Vector3.ZERO
		a.velocity = Vector3.ZERO
		_steps(w, 0.05)
		w.combat.begin_strike(a)
		_steps(w, 0.7)
	eq(hits[0], 10, "espada inteira: 10 golpes, 10 acertos")
	var f_ok: float = forces[0]
	check(not Materials.damaged(esp.props), "golpe de gente comum não entorta aço")
	# uma onda de vibração entorta a lâmina
	var ch := w.items.material_react(esp, "vibracao", 300.0)
	check(not ch.is_empty() and Materials.level(esp.props, "entortado") > 0.3, "vibração forte entortou a espada (%.0f%%)" % (Materials.level(esp.props, "entortado") * 100.0))
	check(esp.props.num("dano") < d0 * 0.95, "entortada bate menos (%.1f → %.1f)" % [d0, esp.props.num("dano")])
	hits[0] = 0
	forces.clear()
	for k in 20:
		alvo.position = Vector3(0, 0, -1.2)
		alvo.velocity = Vector3.ZERO
		a.position = Vector3.ZERO
		a.velocity = Vector3.ZERO
		_steps(w, 0.05)
		w.combat.begin_strike(a)
		_steps(w, 0.7)
	check(hits[0] < 20 and hits[0] > 0, "e erra parte dos golpes (%d de 20 acertaram)" % hits[0])
	check(float(forces[0]) < f_ok, "os que acertam batem mais fraco (%.1f × %.1f)" % [float(forces[0]), f_ok])
	check(w.items.material_repair(esp, "teste"), "consertada")
	near(esp.props.num("dano"), d0, 0.001, "volta a bater como nova")
	hits[0] = 0
	for k in 10:
		alvo.position = Vector3(0, 0, -1.2)
		alvo.velocity = Vector3.ZERO
		a.position = Vector3.ZERO
		a.velocity = Vector3.ZERO
		_steps(w, 0.05)
		w.combat.begin_strike(a)
		_steps(w, 0.7)
	eq(hits[0], 10, "e volta a acertar sempre")
	# --- armadura amassada defende menos e pesa no movimento
	var b := w.spawn("base:entidade.habitante", Vector3(30, 0, 0), 0)
	b.controller = "nenhum"
	b.props.define("carga_max", {"tipo": "float", "base": 200.0})
	var arm := w.items.create(_item(reg, "base:material.ferro", "armadura"), b.position)
	w.items.pick_up(b, arm)
	var v_sem := b.props.num("velocidade")
	eq(w.items.equip(b, arm), "", "veste a armadura")
	var r0 := b.props.num("resistencia")
	var v0 := b.props.num("velocidade")
	var src := w.spawn("base:entidade.habitante", Vector3(30, 0, -3), 1)
	src.controller = "nenhum"
	b.props.set_base("integridade_max", 1.0e7)
	b.props.set_base("integridade", 1.0e7)
	var dano_antes := w.combat.damage(b, 100.0, src, "impacto", "teste")
	check(not Materials.damaged(arm.props), "pancada de 100 não amassa ferro")
	w.combat.damage(b, 900.0, src, "impacto", "teste")
	var lv := Materials.level(arm.props, "amassado")
	check(lv > 0.2, "pancada de 900 amassou a armadura (%.0f%%)" % (lv * 100.0))
	check(b.props.num("resistencia") < r0 - 1.0, "amassada defende menos (resistência %.0f → %.0f)" % [r0, b.props.num("resistencia")])
	check(b.props.num("velocidade") < v0 * 0.995, "e pesa no movimento (velocidade %.2f → %.2f)" % [v0, b.props.num("velocidade")])
	var dano_depois := w.combat.damage(b, 100.0, src, "impacto", "teste")
	check(dano_depois > dano_antes, "a mesma pancada dói mais agora (%.1f × %.1f)" % [dano_depois, dano_antes])
	w.items.unequip(b, arm)
	near(b.props.num("velocidade"), v_sem, 0.0001, "tirou a armadura: a velocidade volta à de quem não veste nada")
	w.items.equip(b, arm)
	check(b.props.num("resistencia") < r0 - 1.0, "vestiu de novo: continua amassada")
	w.items.material_repair(arm, "teste")
	near(b.props.num("resistencia"), r0, 0.001, "consertada no corpo: volta a defender como nova")
	near(b.props.num("velocidade"), v0, 0.0001, "e a não pesar")
	# --- escudo trincado bloqueia menos e pode partir
	var c := w.spawn("base:entidade.habitante", Vector3(60, 0, 0), 0)
	c.controller = "nenhum"
	c.props.define("carga_max", {"tipo": "float", "base": 200.0})
	c.props.set_base("integridade_max", 1.0e7)
	c.props.set_base("integridade", 1.0e7)
	var atk := w.spawn("base:entidade.habitante", Vector3(60, 0, -2), 1)
	atk.controller = "nenhum"
	c.facing = Vector3(0, 0, -1)
	c.intent.aim_dir = Vector3(0, 0, -1)
	var sh := w.items.create(_item(reg, "base:material.pedra", "escudo"), c.position)
	sh.props.set_base("integridade_max", 1.0e6)
	sh.props.set_base("integridade", 1.0e6)
	w.items.pick_up(c, sh, "mao_e")
	_steps(w, 0.1)
	var passou0 := w.combat.damage(c, 100.0, atk, "impacto", "teste")
	w.items.material_react(sh, "impacto", 500.0)
	var lt := Materials.level(sh.props, "trincado")
	check(lt > 0.2 and lt < 1.0, "o escudo de pedra trincou (%.0f%%)" % (lt * 100.0))
	var passou1 := w.combat.damage(c, 100.0, atk, "impacto", "teste")
	check(passou1 > passou0, "trincado bloqueia menos (passa %.1f em vez de %.1f)" % [passou1, passou0])
	var guard := 0
	while sh.estado != "destruido" and guard < 40:
		w.combat.damage(c, 2500.0, atk, "impacto", "teste")
		guard += 1
	eq(sh.estado, "destruido", "e, de pancada em pancada, parte")
	check(w.items.in_hand(c, "mao_e") == null, "sai da mão")
	# --- vidro estilhaça de uma vez
	var vd := w.items.create(_item(reg, "base:material.vidro", "escudo"), Vector3(90, 0, 0))
	w.combat.damage(vd.entidade, 400.0, atk, "impacto", "teste")
	eq(vd.estado, "destruido", "escudo de vidro no chão estilhaça com uma pancada")
	# --- artefato encantado: nada muda (a armadura de Vilg continua como sempre)
	var vilg := w.spawn("base:entidade.vilg_bronze", Vector3(120, 0, 0), 0)
	vilg.controller = "nenhum"
	vilg.props.define("carga_max", {"tipo": "float", "base": 200.0})
	var av := w.items.create("base:item.armadura_vilg", vilg.position)
	w.items.pick_up(vilg, av)
	eq(w.items.equip(vilg, av), "", "Vilg veste a armadura dele")
	var rv := vilg.props.num("resistencia")
	for k in 10:
		w.combat.damage(vilg, 5000.0, atk, "impacto", "teste")
	check(not Materials.damaged(av.props), "a armadura encantada não amassa")
	near(vilg.props.num("resistencia"), rv, 0.001, "e defende igual")
	w.dispose()


func _holder() -> Node3D:
	var n := Node3D.new()
	Engine.get_main_loop().root.add_child(n)
	return n


## MT-05: o estado aparece no visual, no som e na ficha do item.
func test_mt05_estado_no_visual_no_som_e_na_ficha() -> void:
	var reg := make_registry("mt05")
	var w := make_world(reg)
	var root := _holder()
	var esp := w.items.create(_item(reg, ACO, "arma"), Vector3.ZERO)
	var av := ActorVisual.new()
	root.add_child(av)
	av.build(esp.entidade)
	var wfx := WorldEffectsView.new()
	root.add_child(wfx)
	wfx.setup(w)
	check(av.material_look.is_empty(), "item inteiro: sem marca")
	var b0 := av._body_root.transform.basis
	var sons := []
	w.sound.emitted.connect(func(ev: Dictionary) -> void: sons.append(str(ev.get("natureza", ""))))
	var fxs := []
	w.bus.fx.connect(func(kind: String, _p: Vector3, _s: float, _c: Color, extra: Dictionary) -> void:
		if kind == "material":
			fxs.append(extra))
	w.items.material_react(esp, "vibracao", 300.0)
	check(av.material_look.has("dobrado"), "espada entortada: o desenho dobra (%s)" % str(av.material_look))
	check(not av._body_root.transform.basis.is_equal_approx(b0), "a forma da peça muda")
	check(fxs.size() >= 1 and str(fxs[0].get("estado", "")) == "entortado" and str(fxs[0].get("familia", "")) == "metal", "a simulação avisa a reação (com a família do material, para o som)")
	check("material_metal" in sons, "e o som do metal cedendo toca no mundo (%s)" % str(sons))
	check(SoundProfiles.ROTULO.has("material_metal") and SoundProfiles.ROTULO.has("material_vidro"), "e legenda de som")
	var linhas := w.items.sheet_lines(esp)
	check(linhas.size() >= 3, "a ficha tem material, estado e conserto (%s)" % str(linhas))
	check(str(linhas[0]).contains("aço"), "material na ficha: %s" % str(linhas[0]))
	check(" ".join(linhas).contains("Entortado") and " ".join(linhas).contains("bate") and " ".join(linhas).contains("erra"), "o estado e o que ele custa: %s" % str(linhas[1]))
	check(" ".join(linhas).contains("ferreiro"), "e quem conserta: %s" % str(linhas[linhas.size() - 1]))
	w.items.material_repair(esp, "teste")
	check(av.material_look.is_empty() and av._body_root.transform.basis.is_equal_approx(b0), "consertada: o desenho volta ao normal")
	eq(w.items.sheet_lines(esp).size(), 1, "e a ficha só diz o material")
	# Outros visuais: amassado, rachaduras, chamuscado, ferrugem, derretendo.
	for c in [["ferro", "armadura", "impacto", 900.0, "amassado"], ["madeira", "escudo", "impacto", 250.0, "rachaduras"], ["madeira", "escudo", "calor", 40.0, "chamuscado"],
			["ferro", "armadura", "agua_tempo", 200.0, "ferrugem"], ["gelo", "escudo", "calor", 2.0, "derretendo"], ["tecido", "armadura", "corte", 200.0, "rasgos"]]:
		var it := w.items.create(_item(reg, "base:material." + str(c[0]), str(c[1])), Vector3(10, 0, 0))
		var v2 := ActorVisual.new()
		root.add_child(v2)
		v2.build(it.entidade)
		w.items.material_react(it, str(c[2]), float(c[3]))
		check(v2.material_look.has(str(c[4])), "%s com %s mostra '%s' (%s)" % [c[0], c[2], c[4], str(v2.material_look)])
		var mis: Array = v2.find_children("*", "MeshInstance3D", true, false)
		var ov: Array = mis.filter(func(m: MeshInstance3D) -> bool: return m.material_overlay is ShaderMaterial)
		if str(c[4]) in ["rachaduras", "rasgos"]:
			check(not ov.is_empty() and float((ov[0] as MeshInstance3D).material_overlay.get_shader_parameter("cracks")) > 0.05, "com rachaduras desenhadas na superfície da peça")
		if str(c[4]) == "amassado":
			check(not ov.is_empty() and float((ov[0] as MeshInstance3D).material_overlay.get_shader_parameter("dents")) > 0.05, "com covas na superfície da peça")
		if str(c[4]) in ["chamuscado", "ferrugem"]:
			check(not ov.is_empty() and ((ov[0] as MeshInstance3D).material_overlay.get_shader_parameter("tint") as Color).a > 0.05, "com a cor por cima da peça")
		# Item que já chega marcado aparece marcado.
		var v3 := ActorVisual.new()
		root.add_child(v3)
		v3.build(it.entidade)
		check(v3.material_look.has(str(c[4])), "desenhado de novo, já vem marcado")
	w.dispose()
	root.queue_free()


## MT-06: conserto por poder de reparo, por artesão (conversa, com custo em tempo) e por NPCs fora da tela.
func test_mt06_conserto() -> void:
	wipe(ROOT)
	var reg := make_registry("mt06")
	# --- poder de reparo
	var w := make_world(reg)
	w.arena_radius = 1.0e9
	var d := reg.get_def("base:entidade.habitante").duplicate(true)
	d.poderes = ["base:poder.reparo"]
	var mago := w.spawn(d, Vector3.ZERO, 0)
	mago.controller = "nenhum"
	var amigo := w.spawn("base:entidade.habitante", Vector3(2, 0, 0), 0)
	amigo.controller = "nenhum"
	amigo.props.define("carga_max", {"tipo": "float", "base": 200.0})
	var arm := w.items.create(_item(reg, "base:material.ferro", "armadura"), amigo.position)
	w.items.pick_up(amigo, arm)
	w.items.equip(amigo, arm)
	w.items.material_react(arm, "impacto", 900.0)
	var solto := w.items.create(_item(reg, ACO, "arma"), Vector3(1, 0, 1))
	w.items.material_react(solto, "vibracao", 300.0)
	check(Materials.damaged(arm.props) and Materials.damaged(solto.props), "há uma armadura amassada no amigo e uma espada torta no chão")
	var r0 := amigo.props.num("resistencia")
	_steps(w, 0.2)
	var pw := mago.power()
	check(pw != null, "o mago tem o poder de reparo")
	if pw != null:
		pw.run("consertar", "pressionar", {}, {})
		_steps(w, 0.2)
	check(not Materials.damaged(arm.props), "o poder de reparo consertou a armadura no corpo do amigo")
	check(not Materials.damaged(solto.props), "e a espada solta por perto")
	check(amigo.props.num("resistencia") > r0, "a armadura volta a defender")
	w.dispose()
	# --- ofícios e NPCs fora da tela
	ForjaUUID.set_test_seed(861)
	var r := UniverseSession.create_empty(reg, "Vale dos Ofícios", "base:universo.exemplos", "Vila do Vale", "cidade")
	var s := UniverseSession.open(reg, str(r.id), ROOT)
	var vila := str(s.regions()[0].id)
	var p := []
	for i in 40:
		p.append(s.add_instance("base:entidade.habitante", vila, Vector3(i * 2.0, 0, 0)))
	var sw := s.social()
	sw.set_rule("titas", "nunca")
	sw.set_rule("fios_por_regiao", 0)
	sw.set_rule("surgimento", "nunca")
	s.loaded_region = ""
	s.advance(1.0, 1)
	sw.begin_now()
	for x in p:
		sw.d.idade[x] = 30.0
	var of_count := {}
	for x in p:
		var c := sw.crafts.craft_of(str(x))
		if not c.is_empty():
			of_count[c] = int(of_count.get(c, 0)) + 1
	check(of_count.size() >= 2, "numa vila de 40 há gente com ofício (%s)" % str(of_count))
	var total := 0
	for k in of_count:
		total += int(of_count[k])
	check(total >= 2 and total <= 16, "mais ou menos uma em cada sete (%d de 40)" % total)
	eq(sw.crafts.craft_of(str(p[0])), sw.crafts.craft_of(str(p[0])), "o ofício de cada pessoa é sempre o mesmo")
	sw.d.idade[p[0]] = 9.0
	eq(sw.crafts.craft_of(str(p[0])), "", "criança não tem ofício")
	sw.d.idade[p[0]] = 30.0
	var ferreiros := sw.crafts.crafters(vila, "ferreiro")
	sw.end_now()
	check(not ferreiros.is_empty(), "há ferreiro na vila (%d)" % ferreiros.size())
	if ferreiros.is_empty():
		return
	# Um morador (que não é ferreiro) com uma armadura amassada.
	var dono := ""
	for x in p:
		if sw.crafts.craft_of(str(x)) != "ferreiro":
			dono = str(x)
			break
	var it_def := _item(reg, "base:material.ferro", "armadura")
	it_def.id = ForjaUUID.v4()
	check(bool(reg.save_def(it_def).ok), "armadura de ferro na biblioteca")
	var uid := s.place_item(str(it_def.id), vila, Vector3.ZERO)
	sw.begin_now()
	sw.items._give(dono, uid)
	sw.end_now()
	eq(str(s.items()[uid].get("portador_inst", "")), dono, "o morador tem a armadura")
	var rec: Dictionary = s.items()[uid]
	if not rec.has("props") or (rec.props as Dictionary).is_empty():
		rec.props = {"defs": {}, "base": {}}
	Materials.react(reg, it_def, rec.props, "impacto", 900.0)
	check(Materials.damaged(rec.props), "amassada (%s)" % str(Materials.state_of(rec.props)))
	var custo := sw.crafts.cost(uid)
	eq(str(custo.get("oficio", "")), "ferreiro", "é serviço de ferreiro")
	check(float(custo.get("horas", 0.0)) >= 1.0, "leva tempo (%.1f h)" % float(custo.get("horas", 0.0)))
	s.advance(24.0, 8610)
	check(Materials.damaged(s.items()[uid].props), "um dia depois ainda não ficou pronta (o conserto leva tempo)")
	s.advance(24.0 * 6.0, 8611)
	check(not Materials.damaged(s.items()[uid].props), "uma semana depois o ferreiro consertou")
	var cron := (s.state.data.cronologia as Array).filter(func(c2: Dictionary) -> bool: return str(c2.get("tipo", "")) == "conserto")
	check(not cron.is_empty() and not str(cron[0].texto).contains("{"), "e a crônica conta (%s)" % (str(cron[0].texto) if not cron.is_empty() else "—"))
	# O artesão recusa o que não é do ofício dele; aceita o que é, e diz quanto leva.
	var estragada := {"defs": {}, "base": {}}
	Materials.react(reg, it_def, estragada, "impacto", 900.0)
	sw.begin_now()
	var serve := sw.crafts.can_serve(str(ferreiros[0]), it_def, estragada)
	check(bool(serve.get("ok", false)) and float(serve.horas) > 0.0, "o ferreiro aceita a armadura de ferro (%.1f h)" % float(serve.get("horas", 0.0)))
	var pano := {"defs": {}, "base": {}}
	var capa := _item(reg, "base:material.tecido", "armadura")
	Materials.react(reg, capa, pano, "corte", 300.0)
	check(not bool(sw.crafts.can_serve(str(ferreiros[0]), capa, pano).get("ok", false)), "e recusa a capa rasgada: %s" % str(sw.crafts.can_serve(str(ferreiros[0]), capa, pano).get("erro", "")))
	check(not bool(sw.crafts.can_serve(dono, it_def, estragada).get("ok", false)), "quem não tem ofício não conserta")
	check(not bool(sw.crafts.can_serve(str(ferreiros[0]), it_def, {"defs": {}, "base": {}}).get("ok", false)), "item inteiro não precisa de conserto")
	sw.end_now()


## MT-07: poderes miram materiais; o ataque absoluto continua cortando tudo. MT-03: ferrugem ligável por universo.
func test_mt07_poderes_miram_materiais_e_ferrugem() -> void:
	wipe(ROOT)
	var reg := make_registry("mt07")
	var w := make_world(reg)
	w.arena_radius = 1.0e9
	var alvo := w.spawn("base:entidade.habitante", Vector3(3, 0, 0), 1)
	alvo.controller = "nenhum"
	alvo.props.define("carga_max", {"tipo": "float", "base": 300.0})
	var aco := w.items.create(_item(reg, ACO, "armadura"), alvo.position)
	w.items.pick_up(alvo, aco)
	w.items.equip(alvo, aco)
	var esc := w.items.create(_item(reg, "base:material.madeira", "escudo"), alvo.position)
	w.items.pick_up(alvo, esc, "mao_e")
	var ik := w.combat.integrity_key()
	var hp0 := alvo.props.num(ik)
	# Onda que entorta o aço.
	var d1 := reg.get_def("base:entidade.habitante").duplicate(true)
	d1.poderes = ["base:poder.ressonancia"]
	var m1 := w.spawn(d1, Vector3.ZERO, 0)
	m1.controller = "nenhum"
	_steps(w, 0.2)
	m1.power().run("onda", "pressionar", {}, {})
	_steps(w, 0.2)
	check(Materials.damaged(aco.props), "a onda de ressonância amassou/entortou a armadura de aço (%s)" % str(Materials.state_of(aco.props)))
	check(not Materials.damaged(esc.props), "e não fez nada ao escudo de madeira")
	near(alvo.props.num(ik), hp0, 0.001, "nem ao corpo de quem veste")
	# Fogo que só queima madeira.
	var d2 := reg.get_def("base:entidade.habitante").duplicate(true)
	d2.poderes = ["base:poder.brasa_da_mata"]
	var m2 := w.spawn(d2, Vector3(0, 0, 2), 0)
	m2.controller = "nenhum"
	var antes := Materials.state_of(aco.props).duplicate()
	_steps(w, 0.2)
	m2.power().run("brasa", "pressionar", {}, {})
	_steps(w, 0.2)
	check(Materials.level(esc.props, "queimado") > 0.0 or esc.estado == "destruido", "a brasa queimou o escudo de madeira")
	eq(Materials.state_of(aco.props), antes, "e o aço não sentiu")
	near(alvo.props.num(ik), hp0, 0.001, "nem o corpo")
	# Poder declarado com alvo de material (campo `material` no poder): o dano comum reage só naquele material.
	var soma := w.spawn("base:entidade.habitante", Vector3(40, 0, 0), 1)
	soma.controller = "nenhum"
	soma.props.define("carga_max", {"tipo": "float", "base": 300.0})
	var a2 := w.items.create(_item(reg, "base:material.ferro", "armadura"), soma.position)
	w.items.pick_up(soma, a2)
	w.items.equip(soma, a2)
	var hp1 := soma.props.num(ik)
	var pdef := {"id": "teste:onda", "nome": "Onda", "tipo_dano": "energia", "material": {"alvos": ["familia:metal"], "gatilho": "vibracao", "so_material": true}}
	var dealt := w.combat.damage_from_power(soma, 400.0, m1, pdef, "", "poder:teste")
	near(dealt, 0.0, 0.001, "poder que só afeta material não fere o corpo")
	near(soma.props.num(ik), hp1, 0.001, "a vida não muda")
	check(Materials.level(a2.props, "amassado") > 0.0, "mas a armadura de ferro amassa com a onda (%s)" % str(Materials.state_of(a2.props)))
	# O ataque absoluto continua cortando tudo: fere o corpo mesmo vindo de um poder "só material".
	var pabs := pdef.duplicate(true)
	pabs.absoluto = true
	var dealt2 := w.combat.damage_from_power(soma, 400.0, m1, pabs, "", "poder:teste")
	check(dealt2 > 0.0, "o ataque absoluto não é barrado por regra de material (%.0f)" % dealt2)
	var lam := w.items.create(_item(reg, "base:material.pedra", "escudo"), Vector3(60, 0, 0))
	w.combat.damage(lam.entidade, 200.0, m1, "absoluto", "teste", 0.0, {"absoluto": true})
	check(Materials.damaged(lam.props) or lam.estado == "destruido", "e corta a pedra que uma pancada igual não marcaria")
	var lam2 := w.items.create(_item(reg, "base:material.pedra", "escudo"), Vector3(70, 0, 0))
	w.combat.damage(lam2.entidade, 200.0, m1, "impacto", "teste")
	check(not Materials.damaged(lam2.props), "(pancada comum de 200 não marca a pedra)")
	w.dispose()
	# --- ferrugem: desligada por padrão, ligável por universo
	ForjaUUID.set_test_seed(871)
	var r := UniverseSession.create_empty(reg, "Vale Úmido", "base:universo.exemplos", "Vila do Vale", "bosque")
	var s := UniverseSession.open(reg, str(r.id), ROOT)
	var vila := str(s.regions()[0].id)
	s.add_instance("base:entidade.habitante", vila, Vector3.ZERO)
	var sw := s.social()
	sw.set_rule("titas", "nunca")
	sw.set_rule("fios_por_regiao", 0)
	sw.set_rule("surgimento", "nunca")
	var ferro := _item(reg, "base:material.ferro", "arma")
	ferro.id = ForjaUUID.v4()
	reg.save_def(ferro)
	var bronze := _item(reg, "base:material.bronze", "arma")
	bronze.id = ForjaUUID.v4()
	reg.save_def(bronze)
	var u1 := s.place_item(str(ferro.id), vila, Vector3.ZERO)
	var u2 := s.place_item(str(bronze.id), vila, Vector3(2, 0, 0))
	for u in [u1, u2]:
		if not s.items()[u].has("props") or (s.items()[u].props as Dictionary).is_empty():
			s.items()[u].props = {"defs": {}, "base": {}}
	s.loaded_region = ""
	eq(sw.rule("ferrugem"), false, "ferrugem desligada por padrão")
	s.advance(24.0 * 200.0, 8710)
	check(not Materials.damaged(s.items()[u1].props), "200 dias no chão com a regra desligada: nada enferruja")
	sw.set_rule("ferrugem", true)
	s.advance(24.0 * 200.0, 8711)
	check(Materials.level(s.items()[u1].props, "enferrujado") > 0.3, "regra ligada: a espada de ferro largada no chão enferruja (%.0f%%)" % (Materials.level(s.items()[u1].props, "enferrujado") * 100.0))
	check(not Materials.damaged(s.items()[u2].props), "a de bronze, não")


## MT-02 / MT-08: construções e corpos têm material; materiais criados aparecem na Oficina de Objetos
## (por item e por peça) e nos corpos.
func test_mt02_construcoes_corpos_e_oficina() -> void:
	var reg := make_registry("mt02b")
	# Construções: a arquitetura do povo diz o material; madeira cai mais fácil que pedra, e queima.
	var arqs: Dictionary = Species.rules().get("arquiteturas", {})
	eq(str(arqs.pedra.get("material", "")), "base:material.pedra", "arquitetura de pedra é de pedra")
	eq(str(arqs.madeira.get("material", "")), "base:material.madeira", "a de madeira e palha é de madeira")
	check(not arqs.padrao.has("material"), "a padrão não muda nada")
	var pedra := Materials.get_def(reg, "pedra")
	var madeira := Materials.get_def(reg, "madeira")
	near(Materials.structure_factor({}, "explosao"), 1.0, 0.0001, "sem material: como sempre foi")
	check(Materials.structure_factor(pedra, "explosao") < 1.0, "pedra aguenta mais a explosão (×%.2f)" % Materials.structure_factor(pedra, "explosao"))
	check(Materials.structure_factor(madeira, "explosao") > 1.3, "madeira cai mais fácil (×%.2f)" % Materials.structure_factor(madeira, "explosao"))
	check(Materials.structure_factor(madeira, "fogo") > Materials.structure_factor(madeira, "impacto"), "e sente mais o fogo que a pancada")
	# A mesma explosão, na mesma casa, em três cidades iguais: uma sem material, uma de pedra, uma de madeira.
	var cp := CityPlan.new({"id": "pl_mat", "nome": "Nova Teste", "tipo": "metropole", "populacao": 400000})
	var house := {}
	var rg := cp.tile_range()
	for x in range(rg.position.x, rg.end.x):
		for y in range(rg.position.y, rg.end.y):
			for b in cp.tile(Vector2i(x, y)).edificios:
				if house.is_empty() and str(b.tipo) in ["residencial_alto", "torre_escritorios", "hospital", "residencial_medio"]:
					house = b
	check(not house.is_empty(), "achou um prédio")
	if not house.is_empty():
		var hc := Vector3(float(house.x) + float(house.tam[0]) * 0.5 + 3.0, float(house.base) + 5.0, float(house.z))
		var res := {}
		for k in ["", "pedra", "madeira"]:
			var st := CityState.open("", cp.id)
			st.apply_blast(cp, hc, 10.0, 400.0, Materials.get_def(reg, k))
			res[k] = st.integrity(str(house.id))
		check(float(res[""]) < 1.0, "a explosão fere o prédio (%.2f)" % float(res[""]))
		check(float(res.pedra) > float(res[""]), "de pedra aguenta mais (%.2f × %.2f)" % [float(res.pedra), float(res[""])])
		check(float(res.madeira) < float(res[""]), "de madeira, menos (%.2f × %.2f)" % [float(res.madeira), float(res[""])])
	# Corpos: um golem de pedra sente menos a pancada; um ser de gelo, mais o fogo.
	var w := make_world(reg)
	var src := w.spawn("base:entidade.habitante", Vector3(0, 0, -3), 1)
	var comum := w.spawn("base:entidade.habitante", Vector3.ZERO, 0)
	var gd := reg.get_def("base:entidade.habitante").duplicate(true)
	gd.corpo.material = "base:material.pedra"
	var golem := w.spawn(gd, Vector3(5, 0, 0), 0)
	var ge := reg.get_def("base:entidade.habitante").duplicate(true)
	ge.corpo.material = "base:material.gelo"
	var gelo := w.spawn(ge, Vector3(10, 0, 0), 0)
	for x in [comum, golem, gelo]:
		x.controller = "nenhum"
		x.props.set_base("integridade_max", 1.0e6)
		x.props.set_base("integridade", 1.0e6)
	var d_comum := w.combat.damage(comum, 100.0, src, "impacto", "teste")
	var d_golem := w.combat.damage(golem, 100.0, src, "impacto", "teste")
	check(d_golem < d_comum * 0.85, "corpo de pedra sente menos a pancada (%.1f × %.1f)" % [d_golem, d_comum])
	var f_comum := w.combat.damage(comum, 100.0, src, "fogo", "teste")
	var f_gelo := w.combat.damage(gelo, 100.0, src, "fogo", "teste")
	check(f_gelo > f_comum * 2.0, "corpo de gelo sente muito mais o fogo (%.1f × %.1f)" % [f_gelo, f_comum])
	var a_golem := w.combat.damage(golem, 100.0, src, "absoluto", "teste", 0.0, {"absoluto": true})
	var a_comum := w.combat.damage(comum, 100.0, src, "absoluto", "teste", 0.0, {"absoluto": true})
	near(a_golem, a_comum, 0.001, "o ataque absoluto ignora o material do corpo")
	w.dispose()
	# Oficina de Objetos: material do item e de cada peça; material criado aparece e é validado.
	var meu := Materials.blank("Cristal das esferas", Materials.get_def(reg, "cristal"))
	meu.propriedades.dureza = 95
	var rm := reg.save_def(meu)
	check(Materials.all(reg).any(func(m: Dictionary) -> bool: return str(m.id) == str(rm.def.id)), "o material criado aparece na lista que a Oficina mostra")
	var model := ObjectModel.blank("Lâmina das esferas")
	model.set_piece(0, "pos", Vector3(0, 0.5, 0))
	model.set_piece(0, "escala", Vector3(0.05, 0.9, 0.01))
	model.add_piece("cilindro", Vector3(0, 0.0, 0))
	model.set_piece(1, "escala", Vector3(0.03, 0.2, 0.03))
	model.set_field("material", str(rm.def.id))
	model.set_piece(1, "material", "base:material.madeira")
	var d := model.to_def()
	var pcs := Materials.pieces(d)
	eq(pcs.size(), 2, "duas peças, dois materiais")
	check(pcs.any(func(p: Dictionary) -> bool: return str(p.material) == str(rm.def.id)) and pcs.any(func(p: Dictionary) -> bool: return str(p.material) == "base:material.madeira"), "o do item e o da peça")
	near(float(pcs[0].parte) + float(pcs[1].parte), 1.0, 0.001, "repartidos pelo volume")
	check(model.validate(reg).is_empty(), "item válido (%s)" % str(model.validate(reg)))
	model.set_piece(1, "material", "base:material.nao_existe")
	check(not model.validate(reg).is_empty(), "material que não existe é recusado")
	model.set_piece(1, "material", "base:material.madeira")
	check(Materials.mass_for(reg, d, Materials.liters(d)) > 0.0, "peso pelo material: %.2f kg" % Materials.mass_for(reg, d, Materials.liters(d)))


## Critério de aceite da Etapa 8: "Um material criado por mim na Forja de Materiais, usado numa
## armadura, reage na luta como eu configurei."
## O que a Forja de Materiais faz com os botões ("+ Novo a partir deste", os controles, a bancada,
## Salvar) e o que a Oficina de Objetos faz (material do item, equipável, Salvar) é feito aqui pelas
## mesmas chamadas. A luta é de verdade: Jhon Black, pela IA, com o poder dele.
func test_aceite_etapa8_material_criado_reage_na_luta_como_configurei() -> void:
	wipe(ROOT)
	var reg := make_registry("mt_aceite")
	ForjaUUID.set_test_seed(888)
	# 1. Forja de Materiais: parto do aço e configuro o metal de um falso deus — duríssimo, não amassa:
	#    com pancada forte ele TRINCA (como pedra), e o fogo não lhe faz nada.
	var meu := Materials.blank("Metal do falso deus", Materials.get_def(reg, "aco"))
	eq(Materials.family(meu), "metal", "parte do aço (família metal)")
	meu.propriedades.dureza = 60
	meu.propriedades.res_calor = 100
	meu.densidade = 4.0
	meu.aparencia.cor = "#3a2a5a"
	meu.reacoes = [{"gatilho": "impacto", "estado": "trincado", "limiar": 10, "escala": 800}]
	check(DefTypes.validate(meu).is_empty(), "o material configurado é válido")
	# 2. Bancada (antes de usar): bater trinca; queimar e vibrar não fazem nada.
	var b1 := Materials.bench(reg, meu, "bater", "armadura", 600.0)
	check(b1.estados.has("trincado") and not b1.estados.has("amassado"), "na bancada, a pancada TRINCA em vez de amassar (%s)" % str(b1.estados))
	check(Materials.bench(reg, meu, "queimar", "armadura", 3000.0).estados.is_empty(), "na bancada, o fogo não faz nada")
	check(Materials.bench(reg, meu, "vibrar", "armadura", 3000.0).estados.is_empty(), "nem a vibração")
	check(" ".join(b1.linhas).contains("Trincado") and " ".join(b1.linhas).contains("defende"), "a bancada diz o que o estado custa: %s" % str(b1.linhas))
	var aco_b := Materials.bench(reg, Materials.get_def(reg, "aco"), "bater", "armadura", 600.0)
	check(aco_b.estados.has("amassado"), "(o aço, de onde parti, amassa com a mesma pancada)")
	# 3. Salvar: vai para a biblioteca e aparece para a Oficina.
	var rm := reg.save_def(meu)
	check(bool(rm.ok), "material salvo na biblioteca (%s)" % str(rm.get("erro", "")))
	var mid := str(rm.def.id)
	check(Materials.all(reg).any(func(m: Dictionary) -> bool: return str(m.id) == mid), "e aparece na lista de materiais da Oficina de Objetos")
	# 4. Oficina de Objetos: uma armadura feita dele.
	var model := ObjectModel.blank("Couraça do falso deus")
	model.set_piece(0, "escala", Vector3(0.5, 0.6, 0.3))
	model.set_field("categorias", ["armadura"])
	model.set_field("material", mid)
	model.set_field("equipavel", {"regioes": ["tronco"], "modificadores": [{"chave": "resistencia", "op": "somar", "valor": 40}]})
	model.set_prop_field("massa", "base", 8.0)
	model.set_prop_field("integridade_max", "base", 100000.0)
	model.set_prop_field("integridade", "base", 100000.0)
	check(model.validate(reg).is_empty(), "armadura válida na Oficina (%s)" % str(model.validate(reg)))
	var ra := reg.save_def(model.to_def())
	check(bool(ra.ok), "armadura salva (%s)" % str(ra.get("erro", "")))
	eq(str(Materials.main(reg, ra.def).id), mid, "a armadura é do material criado")
	# 5. A luta: duas pessoas iguais, uma com a couraça do material criado, outra com uma igual de aço.
	var aco_def: Dictionary = (ra.def as Dictionary).duplicate(true)
	aco_def.id = ForjaUUID.v4()
	aco_def.nome = "Couraça de aço"
	aco_def.material = "base:material.aco"
	reg.save_def(aco_def)
	var res := {}
	for caso in [["meu", str(ra.def.id)], ["aco", str(aco_def.id)]]:
		ForjaUUID.set_test_seed(889)
		var w := make_world(reg)
		w.arena_radius = 60.0
		var alvo := w.spawn("base:entidade.habitante", Vector3(0, 0, 0), 1)
		alvo.controller = "nenhum"
		alvo.props.define("carga_max", {"tipo": "float", "base": 200.0})
		alvo.props.set_base("integridade_max", 1.0e7)
		alvo.props.set_base("integridade", 1.0e7)
		var arm := w.items.create(str(caso[1]), alvo.position)
		eq(w.items.pick_up(alvo, arm), "", "%s: pega a couraça" % caso[0])
		eq(w.items.equip(alvo, arm), "", "%s: veste" % caso[0])
		var r0 := alvo.props.num("resistencia")
		var jhon := w.spawn("base:entidade.jhon_black", Vector3(0, 0, -14), 0)
		jhon.controller = "ia"
		var golpes := [0]
		var maior := [0.0]
		w.bus.damaged.connect(func(t: EntityState, amount: float, s: EntityState, _c: String) -> void:
			if t == alvo and s == jhon and amount > 0.0:
				golpes[0] += 1
				maior[0] = maxf(maior[0], amount))
		_steps(w, 45.0)
		res[caso[0]] = {"estados": Materials.state_of(arm.props), "r0": r0, "r1": alvo.props.num("resistencia"), "golpes": golpes[0], "maior": maior[0], "linhas": w.items.sheet_lines(arm),
			"registro": w.bus.log.filter(func(l: Dictionary) -> bool: return str(l.get("tipo", "")) == "item" and l.has("estado")).map(func(l: Dictionary) -> String: return str(l.texto))}
		# O estado vai junto na gravação.
		var saved := w.items.to_dict().filter(func(d: Dictionary) -> bool: return str(d.uid) == arm.uid)
		res[caso[0]]["gravado"] = Materials.state_of(saved[0].props) if not saved.is_empty() else {}
		w.dispose()
	var m: Dictionary = res.meu
	var a: Dictionary = res.aco
	check(int(m.golpes) >= 3, "Jhon Black, pela IA, acertou quem veste a couraça (%d vezes; o maior golpe tirou %.0f)" % [int(m.golpes), float(m.maior)])
	check((m.estados as Dictionary).has("trincado"), "na luta, a couraça do material criado TRINCOU — como configurei (%s)" % str(m.estados))
	check(not (m.estados as Dictionary).has("amassado") and not (m.estados as Dictionary).has("entortado") and not (m.estados as Dictionary).has("amolecido"), "e não amassou, não entortou, não amoleceu — como configurei")
	check(float(m.r1) < float(m.r0) - 0.5, "trincada, defende menos (resistência %.1f → %.1f)" % [float(m.r0), float(m.r1)])
	check(not (m.registro as Array).is_empty() and str(m.registro[0]).contains("trincou"), "o registro da luta conta: %s" % (str(m.registro[0]) if not (m.registro as Array).is_empty() else "—"))
	check(" ".join(m.linhas).contains("Trincado") and " ".join(m.linhas).to_lower().contains("metal do falso deus"), "a ficha da couraça mostra o material e o estado: %s" % str(m.linhas))
	eq(m.gravado, m.estados, "o estado vai junto quando o jogo grava")
	check(not (a.estados as Dictionary).has("trincado"), "a couraça de aço, na mesma luta, não trinca (%s)" % str(a.estados))
	check((a.estados as Dictionary).has("amassado") or (a.estados as Dictionary).is_empty(), "o aço amassa (ou aguenta): %s" % str(a.estados))


## Revisão independente da Etapa 8 (0.9.18 → 0.9.20): achados médios 1, 2, 3, 5 e 6.
func test_revisao_e8_pecas_tipos_validacao_ferrugem_e_exclusao() -> void:
	var reg := make_registry("mat8_rev")
	# 1. Item montado na Oficina com peças de materiais diferentes reparte a reação pelo volume.
	var lanca := {"id": "t:item.lanca", "tipo": "item", "nome": "Lança de prova", "categoria": "arma", "material": "base:material.madeira",
		"corpo": {"pecas": [
			{"forma": "cilindro", "escala": [0.04, 2.0, 0.04], "material": "base:material.madeira"},
			{"forma": "cubo", "escala": [0.01, 0.03, 0.03], "material": "base:material.vidro"}]}}
	var ps := Materials.pieces(lanca)
	eq(ps.size(), 2, "duas peças por material")
	var props := {"defs": {}, "base": {}}
	Materials.react(reg, lanca, props, "impacto", 60.0)
	check(Materials.level(props, "estilhacado") < 0.05, "pontinha de vidro não estilhaça a lança inteira (%.3f)" % Materials.level(props, "estilhacado"))
	# 2. Tipo de dano fora da tabela não mexe em material.
	eq(Materials.triggers_of("veneno").size(), 0, "veneno não dispara gatilho de material")
	eq(Materials.triggers_of("dano_rejeicao").size(), 0, "nem rejeição")
	check(Materials.triggers_of("queda").size() > 0 and Materials.triggers_of("impacto").size() > 0, "queda e impacto continuam batendo")
	near(Materials.structure_factor(Materials.get_def(reg, "base:material.tecido"), "veneno"), 1.0, 0.0001, "corpo de pano não leva veneno em dobro")
	var w := make_world(reg)
	var t := w.spawn("base:entidade.habitante", Vector3.ZERO, 0)
	t.props.define("carga_max", {"tipo": "float", "base": 500.0})
	var arm := w.items.create(_item(reg, "base:material.ferro", "armadura"), t.position)
	w.items.pick_up(t, arm)
	w.items.equip(t, arm)
	for tipo in ["veneno", "dreno", "psiquico", "treino"]:
		w.combat.damage(t, 900.0, null, tipo, "teste")
	check(Materials.state_of(arm.props).is_empty(), "900 de veneno, dreno, psíquico e treino não amassam a armadura (%s)" % str(Materials.state_of(arm.props)))
	w.dispose()
	# 3. O modo especialista não salva reação malformada.
	var base := Materials.blank("Ruim", Materials.get_def(reg, ACO))
	for bad in [{"reacoes": [1, 2, 3]}, {"reacoes": [{"gatilho": "impacto", "estado": "amassado", "categorias": "armadura"}]},
			{"reacoes": [{"gatilho": "impacto", "estado": "amassado", "limiar": {"a": 1}}]}, {"reacoes": [{"gatilho": "impacto", "estado": "amassado", "escala": 0}]},
			{"reacoes": [{"gatilho": "impacto", "estado": "amassado", "limiar": -5}]}, {"reacoes": [{"gatilho": "magia", "estado": "amassado"}]},
			{"aparencia": "azul"}, {"familia": "plasma"}, {"densidade": 1.0e12}]:
		var d := base.duplicate(true)
		d.merge(bad, true)
		check(not DefTypes.validate(d).is_empty(), "validação recusa %s" % JSON.stringify(bad))
	check(DefTypes.validate(base).is_empty(), "e aceita o material certo (%s)" % str(DefTypes.validate(base)))
	var odd := {"defs": {}, "base": {"mat_amassado": 7.5}}
	eq(Materials.level(odd, "amassado"), 1.0, "nível gravado fora de 0 a 1 é limitado na leitura")
	check(not Materials.reacts({"material": ACO, "encantado": "sim"}) or true, "'encantado' como texto não dá erro")
	# 5. Ferrugem de item carregado soma dia a dia (antes cada passo miúdo era jogado fora).
	var ferro := {"id": "t:item.f", "tipo": "item", "nome": "Peça de ferro", "categoria": "armadura", "material": "base:material.ferro"}
	var one := {"defs": {}, "base": {}}
	var many := {"defs": {}, "base": {}}
	Materials.react(reg, ferro, one, "agua_tempo", 360.0)
	for dday in 3600:
		Materials.react(reg, ferro, many, "agua_tempo", 0.1)
	check(Materials.level(one, "enferrujado") > 0.05, "360 dias de uma vez enferrujam (%.3f)" % Materials.level(one, "enferrujado"))
	near(Materials.level(many, "enferrujado"), Materials.level(one, "enferrujado"), 0.02, "3600 passos de um décimo de dia dão o mesmo que um passo só")
	# 6. Material seu citado em peça desenhada ou em corpo de personagem segura a exclusão.
	var refs_item := DefTypes.references({"tipo": "item", "corpo": {"pecas": [{"material": "meu:material.x"}]}})
	check("meu:material.x" in refs_item, "peça desenhada segura o material")
	var refs_ent := DefTypes.references({"tipo": "entidade", "corpo": {"material": "meu:material.y"}})
	check("meu:material.y" in refs_ent, "corpo feito do material também")
	# 4. Frases sem concordância errada: nenhuma depende do gênero ou do número do nome do item.
	for st in Materials.states():
		var fr := str(Materials.states()[st].get("frase", ""))
		check(fr.is_empty() or fr.begins_with("O material de {item}"), "frase de '%s' não concorda com o nome do item (%s)" % [st, fr])
	var lines := Materials.describe(reg, ferro, {"defs": {}, "base": {"mat_amolecido": 0.5}})
	check(not " ".join(lines).contains("Pelo Calor"), "ficha sem maiúscula no meio (%s)" % str(lines))
