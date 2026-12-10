extends ForjaTest
## Cidades, parte 2 (anexo II §49–51 e §56; §68 itens 3 e 6): prédios que levam dano e caem de
## verdade, gravados pelo id; gente andando nas calçadas que vira IA civil diante do perigo.


func _city() -> CityPlan:
	return CityPlan.new({"id": "pl_vida", "nome": "Vida", "tipo": "cidade", "populacao": 9000})


func _find(cp: CityPlan, kinds: Array) -> Dictionary:
	var r := cp.tile_range()
	for x in range(r.position.x, r.end.x):
		for y in range(r.position.y, r.end.y):
			for b in cp.tile(Vector2i(x, y)).edificios:
				if str(b.tipo) in kinds:
					return b
	return {}


func test_explosao_derruba_casa_e_arranha_torre() -> void:
	var cp := _city()
	var dir := tmp_dir.path_join("mundo_cidade")
	wipe(dir)
	var st := CityState.open(dir, cp.id)
	var house := _find(cp, ["casa", "casa_simples", "sobrado"])
	var tall := _find(cp, ["residencial_alto", "torre_escritorios", "hospital"])
	check(not house.is_empty() and not tall.is_empty(), "achou casa e prédio alto")
	var hc := Vector3(float(house.x), float(house.base) + 2.0, float(house.z))
	var changed := st.apply_blast(cp, hc, 12.0, 400.0)
	check(str(house.id) in changed, "a casa foi atingida")
	eq(str(st.state_of(str(house.id)).estado), "destruido", "explosão de 400 derruba uma casa")
	var tc := Vector3(float(tall.x) + float(tall.tam[0]) * 0.5 + 3.0, float(tall.base) + 5.0, float(tall.z))
	st.apply_blast(cp, tc, 10.0, 400.0)
	var ti := st.integrity(str(tall.id))
	check(ti > 0.6 and ti < 1.0, "a mesma explosão só arranha um prédio alto (integridade %.2f)" % ti)
	var far := st.apply_blast(cp, Vector3(cp.raio * 3.0, 0, 0), 20.0, 5000.0)
	eq(far.size(), 0, "longe da cidade não acontece nada")
	eq(st.save(), OK, "grava")
	var st2 := CityState.open(dir, cp.id)
	eq(str(st2.state_of(str(house.id)).estado), "destruido", "reaberta: a casa continua caída")
	near(st2.integrity(str(tall.id)), ti, 0.002, "e o prédio, arranhado")
	eq(CityState.block_of(str(house.id)), Vector2i(int(str(house.id).split(":")[1]), int(str(house.id).split(":")[2])), "id leva à quadra")
	var raw := FileAccess.get_file_as_string(st.path)
	check(raw.length() < 4000, "só as diferenças vão para o disco (%d bytes)" % raw.length())


func test_gente_anda_na_calcada_e_foge_do_perigo() -> void:
	var reg := make_registry()
	var cp := _city()
	var w := SimWorld.new(reg)
	w.arena_radius = 1.0e9                  # mundo aberto: sem a borda da arena
	var crowd := CityCrowd.new(w, cp, reg.get_def("base:entidade.habitante"))
	var focus := Vector3(cp.passo * 0.5, 0, cp.passo * 0.5)
	check(crowd.wanted(focus, 12.0) > crowd.wanted(focus, 2.0), "de dia mais gente que de madrugada (%d × %d)" % [crowd.wanted(focus, 12.0), crowd.wanted(focus, 2.0)])
	for i in 10:
		crowd.tick(1.0 / 60.0, focus, 12.0)
	var n := crowd.people.size()
	check(n >= 6, "moradores na rua (%d)" % n)
	var start := {}
	for uid in crowd.people:
		start[uid] = w.find(int(uid)).position
	var inside_building := 0
	for k in 600:
		w.step(w.clock.step(1.0 / 60.0))
		crowd.tick(1.0 / 60.0, focus, 12.0)
		if k % 60 == 0:
			for uid in crowd.people:
				var e := w.find(int(uid))
				if e == null:
					continue
				for b in cp.tile(cp.tile_of(e.position.x, e.position.z)).edificios:
					var r := Rect2(float(b.x) - float(b.tam[0]) * 0.5, float(b.z) - float(b.tam[2]) * 0.5, float(b.tam[0]), float(b.tam[2]))
					if r.has_point(Vector2(e.position.x, e.position.z)):
						inside_building += 1
	var moved := 0
	for uid in start:
		var e := w.find(int(uid))
		if e != null and e.position.distance_to(start[uid]) > 4.0:
			moved += 1
	check(moved >= n / 2, "andam (%d de %d saíram do lugar em 10 s)" % [moved, n])
	eq(inside_building, 0, "ninguém atravessa prédio (anda pela calçada)")
	# Perigo: alguém hostil no meio deles.
	var any_uid: int = crowd.people.keys()[0]
	var p0 := w.find(any_uid).position
	var villain := w.spawn(reg.get_def("base:entidade.cacador_rubro"), p0 + Vector3(4, 0, 0), 1, "nenhum")
	for k in 30:
		w.step(w.clock.step(1.0 / 60.0))
		crowd.tick(1.0 / 60.0, focus, 12.0)
	check(w.find(any_uid).controller == "ia", "com perigo por perto, a IA civil assume")
	check(villain != null, "vilão na cena")
	# O foco vai embora: a gente da rua sai.
	for k in 5:
		crowd.tick(1.0 / 60.0, focus + Vector3(5000, 0, 0), 12.0)
	check(crowd.people.size() <= 1, "longe do foco, voltam a ser só número (%d)" % crowd.people.size())
	w.dispose()
