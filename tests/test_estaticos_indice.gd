extends ForjaTest
## Índice espacial do cenário estático (revisão 0.8.4): com centenas de caixas (uma cidade), a
## mira e os projéteis dão o mesmo resultado que olhar tudo — só mais rápido.


func test_mesmo_resultado_que_olhar_tudo() -> void:
	var w := make_world()
	w.arena_radius = 1.0e9
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 400:
		var c := Vector3(rng.randf_range(-400, 400), 0, rng.randf_range(-400, 400))
		w.add_static_box(AABB(c, Vector3(rng.randf_range(4, 30), rng.randf_range(4, 80), rng.randf_range(4, 30))), "teste")
	w.add_static_box(AABB(Vector3(-2000, 0, -2000), Vector3(4000, 1, 4000)), "enorme")   # cobre tudo
	var diff := 0
	var hits := 0
	for k in 300:
		var a := Vector3(rng.randf_range(-450, 450), rng.randf_range(2, 60), rng.randf_range(-450, 450))
		var b := a + Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.2, 0.2), rng.randf_range(-1, 1)).normalized() * rng.randf_range(5, 300)
		var brute := 2.0
		for s in w.statics:
			var ts := Sweep.vs_aabb(a, b, 0.3, s.aabb)
			if ts >= 0.0 and ts < brute:
				brute = ts
		var idx := 2.0
		for s in w.statics_on_segment(a, b, 0.3):
			var ts2 := Sweep.vs_aabb(a, b, 0.3, s.aabb)
			if ts2 >= 0.0 and ts2 < idx:
				idx = ts2
		if absf(brute - idx) > 1e-6:
			diff += 1
		if brute < 2.0:
			hits += 1
	eq(diff, 0, "o índice acha os mesmos choques (%d de 300 raios bateram)" % hits)
	check(w.statics_near(AABB(Vector3(0, 0, 0), Vector3(1, 1, 1))).size() < 60, "uma consulta pequena olha poucas caixas")
	w.remove_statics("teste")
	eq(w.statics_on_segment(Vector3(-300, 5, 0), Vector3(300, 5, 0), 0.0).size(), 1, "tirou as caixas: o índice acompanha (só a enorme)")
	w.dispose()
