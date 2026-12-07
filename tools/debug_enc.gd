extends SceneTree
func _initialize() -> void:
	var reg := ContentRegistry.new("res://content/base", "user://_dbg")
	reg.load_all()
	var g := EncounterGenerator.new(reg)
	var r := g.generate(31340, {"modo": "batalha", "fonte": "gerado", "dificuldade": "justa"})
	var enc: Dictionary = r.encontro
	print("heroi ", enc.jogador.def.nome, " poder ", enc.jogador.def.poderes[0].nome if not enc.jogador.def.poderes.is_empty() else "-")
	for e in enc.inimigos:
		var pw = e.def.poderes
		print("  ", e.papel, " ", e.def.nome, " pos ", e.pos, " poder ", pw[0].nome + " " + str(pw[0].verbos.map(func(v): return v.id)) if not pw.is_empty() else "nenhum", " integ ", e.def.propriedades.integridade.base)
	var w := SimWorld.new(reg)
	var run := EncounterRunner.new()
	run.setup(w, enc, "ia")
	for i in 30 * 12:
		w.step(w.clock.step(1.0 / 30.0))
		run.tick(1.0 / 30.0)
		if i % 30 == 0 and i < 200:
			var s := ""
			for e in w.entities:
				var pw := e.power()
				s += "%s[%s %.0f d=%.1f plano=%s en=%.0f/%.0f mao=%s canal=%s int=%.2f] " % [e.nome.substr(0, 6), e.state, e.props.num("integridade"), e.position.distance_to(run.player.position), e.ai_state.get("plano", {}).get("acao", "-"), e.props.num("energia"), e.props.max_value("energia"), ("%.0f" % pw.held_mass.amount) if pw and pw.held_mass else "-", pw.channel.get("verbo", "-") if pw else "-", pw.intensity if pw else 0.0]
			print("t=%.1f %s" % [w.clock.time, s])
	for l in w.bus.log.slice(0, 30):
		print("   ", l.texto)
	quit()
