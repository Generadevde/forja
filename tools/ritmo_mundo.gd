extends SceneTree
## Mede o ritmo de exploração de um perfil: `-- <perfil> [km] [seed]`. Imprime achados e medianas.
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var prof := WorldProfile.preset(str(a[0]) if a.size() > 0 else "padrao")
	var km := float(a[1]) if a.size() > 1 else 12.0
	var sd := int(a[2]) if a.size() > 2 else 4242
	var t := WorldPreview.terrain_for({"seed": sd, "planeta": PlanetSpec.jupiter().to_dict()}, prof)
	var pts := WorldPoints.new(t)
	var t0 := Time.get_ticks_msec()
	for k in 4:
		var c := WorldPreview.sample_center(t, {}, k)
		var r := pts.travel_rhythm(c, 0.7 + k * 1.3, km * 1000.0)
		var kinds := {}
		for p in pts.near(c, 1500.0):
			kinds[str(p.tipo)] = int(kinds.get(str(p.tipo), 0)) + 1
		print("amostra %d (%s): pequeno %d achados, mediana %.0f s | medio %d, %.0f s | grande %d, %.0f s | em 1,5 km: %s" % [k, t.hierarchy.region_of(c).carater,
			int(r.pequeno.achados), float(r.pequeno.mediana_s), int(r.medio.achados), float(r.medio.mediana_s), int(r.grande.achados), float(r.grande.mediana_s), str(kinds)])
	print("ms: ", Time.get_ticks_msec() - t0)
	quit()
