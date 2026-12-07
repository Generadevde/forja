extends ForjaTest


func _ps() -> PropertySet:
	var p := PropertySet.new()
	p.define("forca", {"tipo": "float", "base": 10, "min": 0, "teto": "sem_teto"})
	p.define("vida_max", {"tipo": "float", "base": 100, "min": 1})
	p.define("vida", {"tipo": "float", "base": 100, "min": 0, "max_de": "vida_max", "regen": 5})
	p.define("nivel", {"tipo": "int", "base": 3, "min": 0, "max": 10})
	p.define("voa", {"tipo": "bool", "base": false})
	p.define("rev", {"tipo": "float", "base": 0, "min": 0, "max": 50, "regen": -10})
	return p


func test_pipeline_order() -> void:
	var p := _ps()
	p.add_modifier({"chave": "forca", "op": "somar", "valor": 5, "fonte": "a"})
	p.add_modifier({"chave": "forca", "op": "multiplicar", "valor": 2, "fonte": "b"})
	eq(p.num("forca"), 30.0, "(10 + 5) × 2")
	p.add_modifier({"chave": "forca", "op": "sobrescrever", "valor": 7, "fonte": "c", "prioridade": 1})
	p.add_modifier({"chave": "forca", "op": "sobrescrever", "valor": 99, "fonte": "d", "prioridade": 5})
	eq(p.num("forca"), 99.0, "sobrescrever de maior prioridade vence")
	p.remove_modifiers_from("d")
	eq(p.num("forca"), 7.0, "remove por fonte")
	p.remove_modifiers_from("c")
	p.add_modifier({"chave": "forca", "op": "maximo", "valor": 12, "fonte": "e"})
	eq(p.num("forca"), 12.0, "limite máximo por modificador")


func test_limits_and_no_ceiling() -> void:
	var p := _ps()
	p.set_base("forca", 1.0e30)
	eq(p.num("forca"), PropertySet.SAFETY_LIMIT, "sem teto continua finito (limite de segurança)")
	check(is_finite(p.num("forca")), "nunca infinito IEEE")
	eq(PropertySet.fmt(2.5e9), "2.5G", "exibição em magnitude")
	p.set_base("vida", 500)
	eq(p.num("vida"), 100.0, "max_de limita pela outra propriedade")
	p.add_modifier({"chave": "vida_max", "op": "somar", "valor": 50, "fonte": "armadura"})
	p.set_base("vida", 500)
	eq(p.num("vida"), 150.0, "max_de acompanha modificadores")
	p.set_base("nivel", 7.6)
	eq(p.value("nivel"), 8, "inteiro arredonda")
	p.set_base("nivel", 50)
	eq(p.value("nivel"), 10, "inteiro respeita máximo")
	p.add_modifier({"chave": "voa", "op": "sobrescrever", "valor": true, "fonte": "asas"})
	eq(p.value("voa"), true, "booleano por sobrescrever")


func test_stacking_and_duration() -> void:
	var p := _ps()
	p.add_modifier({"chave": "forca", "op": "somar", "valor": 3, "fonte": "x", "empilhamento": "acumular"})
	p.add_modifier({"chave": "forca", "op": "somar", "valor": 3, "fonte": "x", "empilhamento": "acumular"})
	eq(p.num("forca"), 16.0, "acumular soma")
	p.add_modifier({"chave": "forca", "op": "somar", "valor": 20, "fonte": "y", "empilhamento": "substituir", "duracao": 1.0})
	p.add_modifier({"chave": "forca", "op": "somar", "valor": 4, "fonte": "y", "empilhamento": "substituir", "duracao": 1.0})
	eq(p.num("forca"), 20.0, "substituir troca")
	p.add_modifier({"chave": "forca", "op": "somar", "valor": 2, "fonte": "z", "empilhamento": "maior", "duracao": 5.0})
	p.add_modifier({"chave": "forca", "op": "somar", "valor": 9, "fonte": "z", "empilhamento": "maior", "duracao": 5.0})
	p.add_modifier({"chave": "forca", "op": "somar", "valor": 1, "fonte": "z", "empilhamento": "maior", "duracao": 5.0})
	eq(p.num("forca"), 29.0, "maior mantém o maior")
	p.tick(1.5)
	eq(p.num("forca"), 25.0, "modificador de 1 s expirou")
	p.tick(10.0)
	eq(p.num("forca"), 16.0, "só os infinitos ficam")


func test_regen_and_binding() -> void:
	var p := _ps()
	p.set_base("vida", 50)
	p.tick(2.0)
	eq(p.num("vida"), 60.0, "regen 5/s")
	p.add_modifier({"chave": "vida@regen", "op": "multiplicar", "valor": 3, "fonte": "cura"})
	p.tick(1.0)
	eq(p.num("vida"), 75.0, "regen modificável via chave@regen")
	p.set_base("rev", 40)
	p.add_modifier({"chave": "forca", "op": "somar", "fonte": "rev", "vinculo": {"chave": "rev", "escala": 0.5}})
	eq(p.num("forca"), 30.0, "vínculo: 10 + 40×0.5")
	p.tick(2.0)
	eq(p.num("rev"), 20.0, "revestimento se esvai (regen negativo)")
	eq(p.num("forca"), 20.0, "vínculo acompanha")
	p.tick(5.0)
	eq(p.num("rev"), 0.0, "não passa do mínimo")


func test_binding_cycle_guard() -> void:
	var p := PropertySet.new()
	p.define("a", {"base": 1})
	p.define("b", {"base": 1})
	p.add_modifier({"chave": "a", "op": "somar", "fonte": "x", "vinculo": {"chave": "b"}})
	p.add_modifier({"chave": "b", "op": "somar", "fonte": "y", "vinculo": {"chave": "a"}})
	var v := p.num("a")
	check(is_finite(v), "ciclo de vínculos não trava nem explode")
	check(p.cycle_warnings > 0, "ciclo foi detectado")


func test_snapshot_roundtrip() -> void:
	var p := _ps()
	p.add_modifier({"chave": "forca", "op": "somar", "valor": 5, "fonte": "a", "duracao": 3})
	p.set_base("vida", 42)
	var q := PropertySet.new()
	q.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())))
	eq(q.num("forca"), 15.0, "modificador restaurado")
	eq(q.num("vida"), 42.0, "base restaurada")
	q.tick(4.0)
	eq(q.num("forca"), 10.0, "duração restaurada continua contando")


func test_clones_do_not_share_state() -> void:
	var reg := make_registry("lib_clone")
	var w := SimWorld.new(reg)
	var a := w.spawn("base:entidade.jhon_black", Vector3(0, 0, 0), 0)
	var b := w.spawn("base:entidade.jhon_black", Vector3(5, 0, 0), 1)
	a.props.add_base("integridade", -300)
	a.powers[0].vars["x"] = 1
	eq(b.props.num("integridade"), 700.0, "clone B não perdeu integridade")
	check(not b.powers[0].vars.has("x"), "memória do poder é por instância")
	check(a.powers[0] != b.powers[0], "instâncias de poder distintas")
