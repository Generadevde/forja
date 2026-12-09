extends SceneTree
## Mostra fichas do gerador narrativo no terminal (para ler o texto gerado):
##   godot --headless --path . --script res://tools/amostra_fichas.gd -- <tipo> <quantidade> <seed>


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var tipo := a[0] if a.size() > 0 else "herois"
	var n := int(a[1]) if a.size() > 1 else 3
	var seed_value := int(a[2]) if a.size() > 2 else 2026
	var reg := ContentRegistry.new()
	reg.load_all()
	var g := HeroSheetGenerator.new(reg)
	var sheets := g.generate(seed_value, {"tipo": tipo, "quantidade": n, "universo": "base:universo.exemplos"})
	for sh in sheets:
		var c: Dictionary = sh.campos
		print("— %s (%s, %s, origem do poder: %s)" % [c.nome, c.perfil, c.papel, c.origem_poder])
		print("  " + g.summary(sh))
		print("  Motivo: %s | %s" % [c.motivo, c.objetivo.texto])
		if not c.poder.is_empty():
			print("  Poder: %s (%d aplicações)" % [c.poder.nome, (c.poder.get("aplicacoes", []) as Array).size()])
		var eq := PackedStringArray()
		for e in c.equipamento:
			eq.append(str(e.def.nome))
		print("  Equipamento: %s" % ", ".join(eq))
		print("  Força %s → potencial %s, técnica %s" % [c.evolucao.forca, c.evolucao.potencial, c.evolucao.tecnica])
		var rel := g.relations_text(sh, sheets)
		if not rel.is_empty():
			print("  Vínculos: %s" % ", ".join(rel))
		if not (sh.problemas as Array).is_empty():
			print("  PROBLEMAS: %s" % sh.problemas)
	quit()
