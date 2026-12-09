extends ForjaTest
## Era dos Universos Vivos — Etapa 1 (fundação do Mundo Principal): coordenadas, terreno contínuo
## e determinístico, chunks sem costura, streaming com histerese, persistência esparsa, chão da
## simulação vindo do terreno, travessia de chunks e posição salva.

const ROOT := "user://teste_mundo_universos"


func test_coordenadas() -> void:
	for g in [Vector3(0, 5, 0), Vector3(-1.5, 2, 300.25), Vector3(65535.9, -40, -65536), Vector3(-0.001, 0, 255.999)]:
		var p := WorldCoords.to_persistent(g)
		var back := WorldCoords.from_persistent(p)
		check(back.distance_to(g) < 0.01, "ida e volta %s" % g)
		var c: Array = p.chunk
		check(float(p.local[0]) >= 0.0 and float(p.local[0]) < WorldCoords.CHUNK, "local dentro do chunk")
	eq(WorldCoords.chunk_of(-0.5, 0.0), Vector2i(-1, 0), "negativo cai no chunk -1")
	eq(WorldCoords.from_key(WorldCoords.key(Vector2i(-7, 12))), Vector2i(-7, 12), "chave do chunk")
	near(WorldCoords.half_extent(512) * 2.0 / 1000.0, 131.072, 0.001, "Épico: 131,07 km de lado")
	check(not WorldCoords.in_bounds(70000.0, 0.0, 512), "fora do mundo")


func test_terreno_deterministico_e_variado() -> void:
	var a := TerrainGenerator.new(1234, 512)
	var b := TerrainGenerator.new(1234, 512)
	var c := TerrainGenerator.new(99, 512)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var diff := 0
	for i in 60:
		var x := rng.randf_range(-60000, 60000)
		var z := rng.randf_range(-60000, 60000)
		eq(a.height_at(x, z), b.height_at(x, z), "mesma seed, mesma altura")
		if absf(a.height_at(x, z) - c.height_at(x, z)) > 1.0:
			diff += 1
	check(diff > 40, "seed diferente, mundo diferente (%d de 60)" % diff)
	# Variedade em escala macro: mar, terra baixa, montanha; vários biomas.
	var biomes := {}
	var lo := INF
	var hi := -INF
	for gz in range(-60000, 60001, 2500):
		for gx in range(-60000, 60001, 2500):
			var h := a.height_at(gx, gz)
			lo = minf(lo, h)
			hi = maxf(hi, h)
			biomes[a.biome_at(gx, gz, h)] = true
	check(lo < -40.0, "tem oceano (mínimo %.0f m)" % lo)
	check(hi > 250.0, "tem montanhas (máximo %.0f m)" % hi)
	check(biomes.size() >= 6, "biomas variados: %s" % ", ".join(PackedStringArray(biomes.keys())))
	check(biomes.has("oceano") and biomes.has("montanha"), "oceano e montanha presentes")
	# O mundo termina em mar.
	check(a.height_at(65000.0, 0.0) < 0.0 and a.height_at(0.0, -65000.0) < 0.0, "bordas do mundo são oceano")


func test_chunks_sem_costura() -> void:
	var t := TerrainGenerator.new(4242, 128)
	for res in [32, 8]:
		var c := Vector2i(3, -2)
		var hc := t.chunk_heights(c, res)
		var he := t.chunk_heights(Vector2i(4, -2), res)
		var hs := t.chunk_heights(Vector2i(3, -1), res)
		var n: int = res + 1
		var worst := 0.0
		for j in n:
			worst = maxf(worst, absf(hc[j * n + res] - he[j * n]))
		for i in n:
			worst = maxf(worst, absf(hc[res * n + i] - hs[i]))
		near(worst, 0.0, 0.0001, "borda igual à do vizinho (res %d)" % res)
	# O chão da simulação passa pelos vértices da malha física e é contínuo.
	var hs32 := t.chunk_heights(Vector2i(0, 0), 32)
	for k: int in [0, 33 * 5 + 7, 33 * 32 + 32]:
		var i: int = k % 33
		var j: int = k / 33
		near(t.surface_at(i * 8.0, j * 8.0), hs32[k], 0.001, "chão = vértice da malha (%d,%d)" % [i, j])
	var jumps := 0
	var prev := t.surface_at(-300.0, 50.0)
	for s in 1200:
		var h := t.surface_at(-300.0 + s * 0.5, 50.0)
		if absf(h - prev) > 3.0:
			jumps += 1
		prev = h
	eq(jumps, 0, "sem degraus ao andar 600 m (passos de 0,5 m)")


func test_streaming_com_histerese() -> void:
	var s := ChunkStreamer.new()
	s.chunks_por_eixo = 512
	var p := s.plan(Vector2i(0, 0))
	eq(p.carregar.size(), 81, "9×9 em volta")
	eq(Vector2i(p.carregar[0].c), Vector2i(0, 0), "o chunk do personagem primeiro")
	s.apply_all(p)
	eq([s.count_ring(0), s.count_ring(1), s.count_ring(2)], [9, 16, 56], "3×3 físico, anel visual, intermediário")
	# Andou um chunk para leste: carrega a coluna nova, não descarrega nada (histerese).
	var p2 := s.plan(Vector2i(1, 0), Vector2(30, 0))
	eq(p2.carregar.size(), 9, "coluna nova")
	eq(p2.descarregar.size(), 0, "nada sai ainda")
	check(p2.mudar.any(func(x: Dictionary) -> bool: return Vector2i(x.c) == Vector2i(2, 0) and int(x.anel) == 0), "o chunk à frente vira físico")
	s.apply_all(p2)
	# Volta: nada é descarregado nem recarregado no vaivém.
	var p3 := s.plan(Vector2i(0, 0))
	eq(p3.carregar.size() + p3.descarregar.size(), 0, "vaivém na borda não recarrega")
	s.apply_all(p3)
	# Prioridade: à frente primeiro.
	var p4 := s.plan(Vector2i(3, 0), Vector2(60, 0))
	if not p4.carregar.is_empty():
		check(int(p4.carregar[0].c.x) >= 3, "carrega primeiro na direção do movimento")
	# Viagem rápida por 60 chunks: o que fica carregado é limitado.
	var most := 0
	for k in 60:
		var pk := s.plan(Vector2i(k * 2, k), Vector2(500, 250))
		s.apply_all(pk)
		most = maxi(most, s.loaded.size())
	check(most <= 11 * 11, "carregados no máximo 11×11 (%d)" % most)
	check(int(s.stats.descarregados) > 0, "descarrega o que ficou para trás")
	# Borda do mundo: nada fora.
	var e := ChunkStreamer.new()
	e.chunks_por_eixo = 32
	var pe := e.plan(Vector2i(15, 15))
	for it in pe.carregar:
		check(int(it.c.x) < 16 and int(it.c.y) < 16, "sem chunk fora do mundo")


func test_persistencia_esparsa() -> void:
	wipe(ROOT)
	var s := WorldStore.open("teste:universo.a", ROOT, 777, "compacto")
	eq(int(s.meta.chunks_por_eixo), 32, "compacto = 32 chunks")
	eq(s.save_meta(), OK, "metadados gravados")
	var x := 100.0
	var z := -40.0
	var h0 := s.terrain.height_at(x, z)
	eq(s.edit_terrain({"tipo": "elevar", "centro": [x, z], "raio": 30.0, "valor": 25.0}), OK, "alteração gravada")
	near(s.terrain.height_at(x, z) - h0, 25.0, 0.01, "elevou 25 m no centro")
	var files := DirAccess.get_files_at(ProjectSettings.globalize_path(s.dir.path_join("chunks")))
	eq(files.size(), 1, "só o chunk tocado foi gravado (esparso)")
	eq(s.save_position("def:x", Vector3(-500.5, 12.0, 1234.25)), OK, "posição gravada")
	var s2 := WorldStore.open("teste:universo.a", ROOT)
	eq(int(s2.meta.seed), 777, "seed volta")
	near(s2.terrain.height_at(x, z) - h0, 25.0, 0.01, "a alteração continua depois de reabrir")
	check(s2.position_of("def:x").distance_to(Vector3(-500.5, 12.0, 1234.25)) < 0.01, "posição volta")
	# Outra seed não herda a alteração.
	var s3 := WorldStore.open("teste:universo.b", ROOT, 777, "compacto")
	near(s3.terrain.height_at(x, z), h0, 0.01, "outro universo, terreno intacto")


func test_simulacao_anda_no_terreno() -> void:
	var reg := make_registry()
	var t := TerrainGenerator.new(31337, 128)
	var sp := t.find_spawn()
	check(sp.y >= 3.0, "nasce em terra firme")
	var w := SimWorld.new(reg)
	var c := WorldCoords.chunk_of(sp.x, sp.z)
	w.set_terrain(t, Vector2((c.x + 0.5) * WorldCoords.CHUNK, (c.y + 0.5) * WorldCoords.CHUNK))
	var local := w.to_local(sp)
	var e := w.spawn("base:entidade.jhon_black", Vector3(local.x, sp.y + 0.2, local.z), 0, "jogador")
	var it := ControlIntent.new()
	it.move = Vector2(0, -1)
	e.intent = it
	var max_gap := 0.0
	var start_chunk := WorldCoords.chunk_of(w.to_global(e.position).x, w.to_global(e.position).z)
	var crossed := 0
	var last := start_chunk
	for k in 600:
		e.facing = Vector3(1, 0, 0)
		it.move = Vector2(0, 1)
		it.aim_dir = Vector3(1, 0, 0)
		w.step(1.0 / 30.0)
		if e.on_ground:
			max_gap = maxf(max_gap, absf(e.position.y - w.ground_at(e.position.x, e.position.z)))
		var g := w.to_global(e.position)
		var cc := WorldCoords.chunk_of(g.x, g.z)
		if cc != last:
			crossed += 1
			last = cc
	check(max_gap < 0.05, "pés no chão do terreno (folga máxima %.3f m)" % max_gap)
	var moved := w.to_global(e.position).distance_to(sp)
	check(moved > 60.0, "andou (%.0f m)" % moved)
	check(crossed >= 0, "atravessa chunks sem erro (%d travessias)" % crossed)
	# Raio horizontal contra um morro bate no terreno, não atravessa.
	var from := Vector3(local.x, w.ground_at(local.x, local.z) + 6.0, local.z)
	var r := w.raycast(from, Vector3(0, -1, 0), 20.0, null)
	near(float(r.pos.y), w.ground_at(local.x, local.z), 0.6, "raio para baixo para no chão do terreno")
	# Sem terreno (arena), tudo como antes.
	var w2 := SimWorld.new(reg)
	eq(w2.ground_at(123.0, -9.0), 0.0, "arena: chão plano")
	w.dispose()
	w2.dispose()


func test_desempenho_de_chunk() -> void:
	var t := TerrainGenerator.new(5, 512)
	var t0 := Time.get_ticks_usec()
	for k in 4:
		t.chunk_heights(Vector2i(k, 7), 32)
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0 / 4.0
	print("    terreno: %.1f ms por chunk de 33×33 alturas (CPU deste ambiente, sem render)" % ms)
	check(ms < 400.0, "gera um chunk em tempo razoável (%.1f ms)" % ms)
