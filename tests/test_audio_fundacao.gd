extends ForjaTest
## FORJA Audio — fundação (Anexo VIII, fases A1–A2: §289, §296, §297, §299, §321, §324, §326,
## §333). Sons são acontecimentos da simulação (existem sem tocar), com nível que cai com a
## distância; passos pelo material do chão e quedas pela força; NPCs ouvem sem onisciência e vão ver
## o que foi; a síntese é determinística e sem estouro; vozes com prioridade e virtualização.


func _sounds(w: SimWorld, nat: String) -> Array:
	return w.sound.log.filter(func(ev: Dictionary) -> bool: return str(ev.natureza) == nat)


func test_eventos_sonoros_da_simulacao() -> void:
	var reg := make_registry()
	var w := make_world(reg)
	var a := w.spawn("base:entidade.rajada", Vector3(0, 0, 0), 0, "nenhum")
	w.step(w.clock.step(1.0 / 60.0))
	w.bus.fx.emit("golpe", Vector3(1, 1, 0), 1.0, Color.WHITE, {"dono": a.uid})
	w.bus.fx.emit("explosao", Vector3(10, 1, 0), 2.0, Color.WHITE, {"dono": a.uid})
	w.bus.fx.emit("numero_dano", Vector3(1, 2, 0), 30.0, Color.WHITE, {})
	var g := _sounds(w, "golpe")
	eq(g.size(), 1, "o golpe virou um som")
	if g.size() == 1:
		eq(int(g[0].autor), a.uid, "com o autor")
		eq(str(g[0].canal), "combate", "no canal do combate")
		check(float(g[0].alcance) > 10.0, "com alcance calculado (%.0f m)" % float(g[0].alcance))
	var x := _sounds(w, "explosao")
	eq(x.size(), 1, "a explosão também")
	if x.size() == 1:
		near(float(x[0].db), 112.0 + 3.01, 0.05, "maior escala, mais alto (+3 dB no dobro)")
		check(int(x[0].prio) > int(g[0].prio), "e mais prioritária que um golpe")
	eq(w.sound.log.filter(func(ev: Dictionary) -> bool: return str(ev.get("causa", "")) == "numero_dano").size(), 0, "número de dano não faz som")
	# Explosão de verdade (massa detonada) e derrota: sem ninguém tocando áudio.
	var b := w.spawn("base:entidade.rajada", Vector3(2, 0, 0), 1, "nenhum")
	w.step(w.clock.step(1.0 / 60.0))
	var m := w.create_mass(a, a.powers[0], Vector3(2, 1, 0), 80.0, "esfera", false)
	var before := _sounds(w, "explosao").size()
	w.detonate_mass(m, 0.5, 0.0, 3.0, 0.0, false)
	check(_sounds(w, "explosao").size() > before, "massa detonada soa como explosão")
	w.bus.defeated.emit(b, a)
	check(_sounds(w, "derrota").size() >= 1, "quem cai faz barulho")
	w.dispose()


func test_nivel_cai_com_a_distancia() -> void:
	var ev := {"db": 100.0, "freq": 500.0}
	near(SoundWorld.level_at(ev, 1.0), 100.0, 0.01, "a 1 m, o nível do som")
	near(SoundWorld.level_at(ev, 2.0) - SoundWorld.level_at(ev, 4.0), 6.02, 0.01, "−6 dB a cada dobro da distância")
	var hi := {"db": 100.0, "freq": 8000.0}
	check(SoundWorld.level_at(hi, 1000.0) < SoundWorld.level_at(ev, 1000.0) - 5.0, "longe, o agudo some antes do grave (ar)")
	var r := SoundWorld.range_of(ev, 22.0)
	near(SoundWorld.level_at(ev, r), 22.0, 4.0, "o alcance é onde o nível chega ao limiar (%.0f m)" % r)


func test_passos_pelo_material_e_queda() -> void:
	var reg := make_registry()
	var w := make_world(reg)
	w.arena_radius = 1000.0
	var e := w.spawn("base:entidade.rajada", Vector3(0, 0, 0), 0, "nenhum")
	var dt := 1.0 / 60.0
	var x0 := e.position
	for k in 180:
		e.intent.move = Vector2(0, 1)
		e.intent.move_basis_yaw = 0.0
		w.step(w.clock.step(dt))
	var walked := Vector2(e.position.x - x0.x, e.position.z - x0.z).length()
	var steps := _sounds(w, "passo")
	var stride := SoundProfiles.stride(e.height, e.velocity.length())
	check(steps.size() >= int(walked / stride) - 2 and steps.size() <= int(walked / stride) + 2, "um passo a cada passada (%d passos em %.1f m)" % [steps.size(), walked])
	if not steps.is_empty():
		eq(str(steps[0].material), "pedra", "na arena, chão de pedra")
		eq(str(steps[0].preset), "passo_pedra", "som de passo na pedra")
		eq(str(steps[0].canal), "mundo", "no canal do mundo")
	# Queda de 12 m: um baque, mais alto que um passo.
	e.position = Vector3(0, 12, 0)
	e.velocity = Vector3.ZERO
	for k in 150:
		w.step(w.clock.step(dt))
	var falls := _sounds(w, "queda")
	eq(falls.size(), 1, "uma queda")
	if falls.size() == 1 and not steps.is_empty():
		check(float(falls[0].db) > float(steps[0].db) + 15.0, "o baque é bem mais alto que o passo")
	w.dispose()
	# No planeta, a grama soa como grama.
	var t := PlanetTerrain.new(PlanetSpec.jupiter(), 2026)
	var c := t.find_spawn(t.start_direction())
	var fr := LocalFrame.at_coord(t.spec, c)
	var gnd := PlanetGround.new(t, fr)
	var biome := t.gen.biome(c.direction(t.spec), t.height_dir(c.direction(t.spec)))
	eq(gnd.material_at(0.0, 0.0), GroundSource.material_of_biome(biome), "material do chão do planeta pelo bioma (%s)" % biome)
	eq(GroundSource.material_of_biome("geleira"), "neve", "geleira range como neve")
	eq(GroundSource.material_of_biome("praia"), "areia", "praia é areia")


func test_npc_ouve_e_vai_ver() -> void:
	var reg := make_registry()
	var w := make_world(reg)
	w.arena_radius = 1000.0
	var guard := w.spawn("base:entidade.rajada", Vector3(80, 0, 0), 1, "ia")
	var far := w.spawn("base:entidade.rajada", Vector3(-400, 0, 0), 1, "ia")
	w.step(w.clock.step(1.0 / 60.0))
	# Um golpe no ar a 80 m: baixo demais para ouvir.
	w.bus.fx.emit("golpe_vazio", Vector3(0, 1, 0), 1.0, Color.WHITE, {})
	check(w.sound.heard(guard).is_empty(), "um golpe no ar a 80 m não se ouve")
	# Uma explosão: ouve (sem ver ninguém) e vai ver.
	w.bus.fx.emit("explosao", Vector3(0, 1, 0), 1.0, Color.WHITE, {})
	var h := w.sound.heard(guard)
	check(not h.is_empty(), "a explosão a 80 m se ouve")
	check(float(h.get("nivel", 0.0)) > SoundWorld.LOUD_DB, "alto o bastante para chamar a atenção (%.0f dB)" % float(h.get("nivel", 0.0)))
	check(not w.sound.heard(far).is_empty(), "a 400 m também (explosão)")
	var d0 := guard.position.distance_to(Vector3(0, 0, 0))
	run_for(w, 3.0)
	var d1 := guard.position.distance_to(Vector3(0, 0, 0))
	check(d1 < d0 - 5.0, "foi na direção do barulho (%.0f m → %.0f m)" % [d0, d1])
	check(w.bus.log.any(func(en: Dictionary) -> bool: return str(en.get("texto", "")).contains("ouviu explosão e foi ver")), "registrado: ouviu e foi ver")
	# Quem tem vida própria sai da rotina quando ouve algo alto.
	var life := w.spawn("base:entidade.aprendiz", Vector3(0, 0, 60), 0, "ia")
	w.step(w.clock.step(1.0 / 60.0))
	check(w.life.wants_control(life), "sem nada acontecendo, vive a rotina")
	w.bus.fx.emit("explosao", Vector3(0, 1, 0), 1.0, Color.WHITE, {})
	check(not w.life.wants_control(life), "ouviu a explosão: a rotina para")
	w.dispose()


func test_sintese_deterministica() -> void:
	for p in AudioSynth.PRESETS:
		var a := AudioSynth.render(p, 1)
		var b := AudioSynth.render(p, 1)
		var c := AudioSynth.render(p, 2)
		check(a.size() > 400, "%s tem som (%d amostras)" % [p, a.size()])
		eq(a, b, "%s: mesma semente, mesmo som" % p)
		check(a != c, "%s: outra semente, outro grão" % p)
		var peak := 0.0
		var nan := false
		for v in a:
			peak = maxf(peak, absf(v))
			nan = nan or is_nan(v)
		check(not nan and peak <= 0.9001, "%s: sem estouro nem NaN (pico %.3f)" % [p, peak])
		if p != "sopro" and p != "passo_agua" and p != "deslocamento":
			var env := AudioSynth.rms_windows(a, 4)
			check(float(env[0]) > float(env[3]), "%s: começa forte e decai" % p)
	near(AudioSynth.render("explosao", 0).size() / float(AudioSynth.RATE), 1.85, 0.25, "explosão dura ~2 s")
	check(AudioSynth.render("passo_grama", 0).size() / float(AudioSynth.RATE) < 0.15, "passo é curto")
	var wav := AudioSynth.to_wav(AudioSynth.render("golpe", 0))
	near(wav.get_length(), AudioSynth.render("golpe", 0).size() / float(AudioSynth.RATE), 0.001, "WAV com a duração certa")
	check(AudioSynth.stream("golpe", 0) == AudioSynth.stream("golpe", 3), "variantes em cache (3 por preset)")


func test_vozes_prioridade_e_virtualizacao() -> void:
	var v := [{"prio": 1, "nivel": 50.0, "ate": 10.0}, {"prio": 3, "nivel": 40.0, "ate": 10.0}, {"prio": 5, "nivel": 30.0, "ate": 10.0}]
	eq(VoicePool.pick_slot(v, 2, 45.0, 1.0), 0, "sem vaga: rouba a voz menos importante")
	eq(VoicePool.pick_slot(v, 0, 90.0, 1.0), -1, "nem tão alto quanto: menos importante que todas, não toca")
	eq(VoicePool.pick_slot(v, 0, 10.0, 11.0), 0, "voz que acabou fica livre")
	eq(VoicePool.pick_slot([{}, v[0]], 0, 10.0, 1.0), 0, "vaga vazia primeiro")
	check(not VoicePool.audible(3.0) and VoicePool.audible(20.0), "baixo demais no ouvido: virtual (existe, não toca)")
	check(VoicePool.mix_db(130.0) <= 6.0 and VoicePool.mix_db(92.0) == 0.0 and VoicePool.mix_db(60.0) < VoicePool.mix_db(70.0), "volume monotônico e sem estouro")
	eq(VoicePool.direction_text(Vector3.ZERO, Vector3(0, 0, -1), Vector3(10, 0, 0)), "à direita, perto", "direção: direita")
	eq(VoicePool.direction_text(Vector3.ZERO, Vector3(0, 0, -1), Vector3(0, 0, 200)), "atrás, longe", "direção: atrás")
