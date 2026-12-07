extends SceneTree
func _initialize() -> void:
	var reg := ContentRegistry.new("res://content/base", "user://_dbg")
	reg.load_all()
	var ag := ArenaGenerator.new()
	for i in 40:
		var a := ag.generate(ProcRng.new(1000 + i))
		var p := ag.validate(a)
		if not p.is_empty():
			print("arena ", i, " ", a.bioma, " sym ", a.simetria, ": ", p)
	var g := EncounterGenerator.new(reg)
	for i in 4:
		var r := g.generate(31337 + i, {"modo": "batalha", "fonte": "gerado", "dificuldade": "justa"})
		if not r.ok:
			print("enc ", i, " falhou: ", r.problemas)
			continue
		var sim := g.simulate(r.encontro, 25.0)
		print("enc ", i, " ", r.encontro.estrutura, " inimigos ", r.encontro.inimigos.size(), " sim ", sim, " T ", r.encontro.orcamento)
	quit()
