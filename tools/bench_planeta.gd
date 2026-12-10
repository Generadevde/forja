extends SceneTree
func _init():
	var spec := PlanetSpec.jupiter()
	var t := PlanetTerrain.new(spec, 2026)
	var c := t.find_spawn(t.start_direction())
	var fr := LocalFrame.at_coord(spec, c)
	var g := PlanetGround.new(t, fr)
	var v := PlanetSurfaceView.new()
	v.setup(t, g, fr)
	for res in [32, 16, 8]:
		var t0 := Time.get_ticks_usec()
		var hs := t.chunk_heights(c.face, c.i + 3, c.j, res)
		var t1 := Time.get_ticks_usec()
		var job := v._job(1, {"f": c.face, "i": c.i + 5, "j": c.j}, {32: 0, 16: 1, 8: 2}[res])
		v._build(job)
		var t2 := Time.get_ticks_usec()
		print("res %d: alturas %.1f ms, chunk completo %.1f ms" % [res, (t1 - t0) / 1000.0, (t2 - t1) / 1000.0])
	v.free()
	quit()
