extends SceneTree
## Exportação do Cinema pela linha de comando (§177):
##   godot --headless --path . --script res://tools/cinema_cli.gd -- <produção> [nome] [LxA] [fps] [formato] [qualidade]
## <produção>: id de uma produção da biblioteca, caminho de um .json, ou "demo" (cenas de
## validação com os personagens existentes: apresentação, poder e batalha — sem falas inventadas).
## Abre uma instância SEPARADA (precisa de tela; num servidor use xvfb-run) e confere o arquivo.

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var src := str(a[0]) if a.size() > 0 else "demo"
	var nome := str(a[1]) if a.size() > 1 else "Demonstração FORJA Cinema"
	var res := (str(a[2]) if a.size() > 2 else "1280x720").split("x")
	var fps := int(a[3]) if a.size() > 3 else 30
	var fmt := str(a[4]) if a.size() > 4 else "avi"
	var q := str(a[5]) if a.size() > 5 else "final"
	var reg := ContentRegistry.new("res://content/base", "user://forja")
	reg.load_all()
	var p: Dictionary = {}
	if src == "demo":
		p = CinemaModel.new_project(nome)
		var jhon := reg.get_def("base:entidade.jhon_black")
		var vilg := reg.get_def("base:entidade.vilg_bronze")
		CinemaModel.template_scene("apresentacao", p, [jhon], "cidade")
		CinemaModel.template_scene("poder", p, [jhon], "ruinas")
		CinemaModel.template_scene("batalha", p, [jhon, vilg], "cidade")
	elif src == "demo2":
		# Etapa 2: cena narrativa contada pelo corpo e pelo rosto + demonstração de poder com pose
		# (personagens de exemplo da FORJA, sem falas: as falas são do criador).
		p = CinemaModel.new_project(nome)
		var aprendiz := reg.get_def("base:entidade.aprendiz")
		var civil := reg.get_def("base:entidade.habitante")
		var rajada := reg.get_def("base:entidade.rajada")
		CinemaModel.template_scene("narrativa", p, [aprendiz, civil], "cidade")
		CinemaModel.template_scene("poder", p, [rajada], "ruinas")
	elif src.begins_with("demo3"):
		# Etapa 3: batalha de verdade dirigida automaticamente ("demo3:anime", "demo3:epico"…).
		# A mesma cena (mesmo id = mesma luta) com outra direção = outra versão.
		var est := src.split(":")[1] if src.contains(":") else "anime"
		p = CinemaModel.new_project(nome)
		var sc := CinemaModel.template_scene("batalha", p, [reg.get_def("base:entidade.rajada"), reg.get_def("base:entidade.cacador_rubro")], "cidade")
		sc.id = "batalha_demo3"
		sc.cenario.seed = "batalha_demo3"
		var dres := AutoDirector.direct_scene(reg, p, 0, AutoDirector.ESTILOS.get(est, AutoDirector.ESTILOS.anime), 1)
		print("direção %s: %d planos" % [dres.estilo, (dres.planos as Array).size()])
		for l in dres.registro:
			print("  %5.1f s  %s" % [float(l.t), l.motivo])
	elif src.begins_with("demo4"):
		# Etapa 4: a gravação mais recente (ou "demo4:<id>:estilo") vira uma cena de replay — nada é
		# simulado de novo — e o diretor automático escolhe os planos no estilo pedido.
		var parts := src.split(":")
		var reps := ReplayStore.list()
		var rid := str(parts[1]) if parts.size() > 2 else (str(reps[0].id) if not reps.is_empty() else "")
		var est4 := str(parts[-1]) if parts.size() > 1 else "anime"
		var player := ReplayStore.player(rid)
		if player == null:
			printerr("nenhuma gravação encontrada (grave uma na arena com F7)")
			quit(1)
			return
		p = CinemaModel.new_project(nome)
		CinemaModel.replay_scene(p, rid, player)
		var r4 := AutoDirector.direct_scene(reg, p, 0, AutoDirector.ESTILOS.get(est4, AutoDirector.ESTILOS.anime), 1)
		print("replay %s (%.1f s, %s): direção %s, %d planos" % [rid, player.duration(), ", ".join(player.compat(reg, "")), r4.estilo, (r4.planos as Array).size()])
		for l in r4.registro:
			print("  %5.1f s  %s" % [float(l.t), l.motivo])
	elif src.ends_with(".json"):
		var r := AtomicFile.read_json(src)
		p = r.data if r.ok else {}
	else:
		p = reg.get_def(src)
	if p.is_empty():
		printerr("produção não encontrada: ", src)
		quit(1)
		return
	var probs := CinemaModel.validate(p, reg)
	if not probs.is_empty():
		printerr("a produção tem problemas:\n- " + "\n- ".join(probs))
		quit(1)
		return
	var scenes := range((p.cenas as Array).size())
	var prep := CinemaExport.prepare(p, scenes, {"nome": nome, "resolucao": [int(res[0]), int(res[1])], "fps": fps, "formato": fmt, "qualidade": q,
		"renderizador": OS.get_environment("FORJA_RENDER")})
	if not prep.ok:
		printerr(prep.erro)
		quit(1)
		return
	print("renderizando %d quadros (%d fps, %dx%d) em %s" % [prep.quadros, fps, int(res[0]), int(res[1]), ProjectSettings.globalize_path(prep.saida)])
	var t0 := Time.get_ticks_msec()
	var out := []
	var code := OS.execute(OS.get_executable_path(), prep.args, out, true)
	var secs := (Time.get_ticks_msec() - t0) / 1000.0
	var info := CinemaExport.inspect(prep.saida)
	print("saída %d em %.1f s; conferência: %s" % [code, secs, JSON.stringify(info)])
	if fmt in ["mp4", "webm"]:
		var ff := CinemaExport.ffmpeg_path()
		if ff.is_empty():
			print("FFmpeg não encontrado: ficou o AVI nativo.")
		else:
			var dst := CinemaExport.unique_path(nome, fmt)
			var c2 := OS.execute(ff, CinemaExport.convert_args(prep.saida, dst, fmt), out, true)
			print("conversão %s: %d → %s %s" % [fmt, c2, ProjectSettings.globalize_path(dst), JSON.stringify(CinemaExport.inspect(dst))])
	var srt := ""
	var off := 0.0
	var n := 1
	for i in scenes:
		var part := CinemaTimeline.to_srt(p.cenas[i], off, n)
		if not part.is_empty():
			srt += part + "\n"
			n += part.count(" --> ")
		off += float(p.cenas[i].duracao)
	if not srt.strip_edges().is_empty():
		var sp := str(prep.saida).get_basename() + ".srt"
		var f := FileAccess.open(sp, FileAccess.WRITE)
		f.store_string(srt)
		f.close()
		print("legendas: ", ProjectSettings.globalize_path(sp))
	quit(0 if info.get("ok", false) else 1)
