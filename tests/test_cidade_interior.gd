extends ForjaTest
## Interiores (anexo II §48; resposta 8.5): perto da porta o prédio abre e é montado por dentro só
## nos pavimentos em volta de quem entrou; dá para chegar a todos os cômodos e subir pela escada.


func _city() -> CityPlan:
	return CityPlan.new({"id": "pl_int", "nome": "Interior", "tipo": "cidade", "populacao": 9000})


func _find(cp: CityPlan, pred: Callable) -> Dictionary:
	var r := cp.tile_range()
	for x in range(r.position.x, r.end.x):
		for y in range(r.position.y, r.end.y):
			for b in cp.tile(Vector2i(x, y)).edificios:
				if pred.call(b):
					return b
	return {}


## Chega a todos os cômodos? Grade de 0,2 m; as paredes (as de dentro e a casca de fora) ficam
## engordadas pelo raio do corpo (0,35 m) mais meia parede: só passa por onde um corpo passa.
func _reachable(ip: Dictionary, fl: int, start: Vector2) -> Array:
	var w := float(ip.w)
	var d := float(ip.d)
	var res := 0.2
	var nx := int(ceil(w / res))
	var nz := int(ceil(d / res))
	var blocked := PackedByteArray()
	blocked.resize(nx * nz)
	var walls: Array = (ip.pisos[fl].paredes as Array).duplicate()
	var core := Rect2(float(ip.nucleo[0]), float(ip.nucleo[1]), float(ip.nucleo[2]), float(ip.nucleo[3]))
	var e := 0.14 + 0.09
	var front := []
	if fl == 0:
		InteriorPlan._wall_with_door(front, Vector2(-w * 0.5 + e, -d * 0.5 + e), Vector2(w * 0.5 - e, -d * 0.5 + e), Vector2(0.0, -d * 0.5 + e))
	else:
		front.append([Vector2(-w * 0.5 + e, -d * 0.5 + e), Vector2(w * 0.5 - e, -d * 0.5 + e)])
	walls += front + [[Vector2(w * 0.5 - e, -d * 0.5), Vector2(w * 0.5 - e, d * 0.5)], [Vector2(-w * 0.5 + e, -d * 0.5), Vector2(-w * 0.5 + e, d * 0.5)], [Vector2(-w * 0.5, d * 0.5 - e), Vector2(w * 0.5, d * 0.5 - e)]]
	var rad := 0.35 + 0.09
	var rcell := int(ceil(rad / res))
	for seg in walls:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var n := int(a.distance_to(b) / 0.2) + 1
		for k in n + 1:
			var p := a.lerp(b, float(k) / n)
			var ix := int((p.x + w * 0.5) / res)
			var iz := int((p.y + d * 0.5) / res)
			for ox in range(-rcell - 1, rcell + 2):
				for oz in range(-rcell - 1, rcell + 2):
					var jx: int = ix + ox
					var jz: int = iz + oz
					if jx < 0 or jx >= nx or jz < 0 or jz >= nz:
						continue
					var cpos := Vector2(-w * 0.5 + (jx + 0.5) * res, -d * 0.5 + (jz + 0.5) * res)
					if cpos.distance_to(p) < rad:
						blocked[jz * nx + jx] = 1
	var seen := PackedByteArray()
	seen.resize(nx * nz)
	var q := [Vector2i(clampi(int((start.x + w * 0.5) / res), 0, nx - 1), clampi(int((start.y + d * 0.5) / res), 0, nz - 1))]
	seen[q[0].y * nx + q[0].x] = 1
	while not q.is_empty():
		var c: Vector2i = q.pop_back()
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nn: Vector2i = c + o
			if nn.x < 0 or nn.y < 0 or nn.x >= nx or nn.y >= nz:
				continue
			var i := nn.y * nx + nn.x
			if seen[i] == 1 or blocked[i] == 1:
				continue
			seen[i] = 1
			q.append(nn)
	var missing := []
	for r in ip.pisos[fl].comodos:
		var rc := Rect2(float(r.rect[0]), float(r.rect[1]), float(r.rect[2]), float(r.rect[3]))
		var c2 := rc.get_center()
		var i2 := clampi(int((c2.y + d * 0.5) / res), 0, nz - 1) * nx + clampi(int((c2.x + w * 0.5) / res), 0, nx - 1)
		if seen[i2] == 0:
			missing.append(r.tipo)
	if core.size.x > 0.0:
		var cc := Vector2(core.get_center().x, core.position.y + 0.6)
		var i3 := clampi(int((cc.y + d * 0.5) / res), 0, nz - 1) * nx + clampi(int((cc.x + w * 0.5) / res), 0, nx - 1)
		if seen[i3] == 0:
			missing.append("escada")
	return missing


func test_planos_por_tipo_e_todos_os_comodos_alcancaveis() -> void:
	var cp := _city()
	var kinds := {}
	for pred_kind in [["residencial_medio", "residencial_alto", "hospital", "escola", "torre_escritorios"], ["casa", "casa_simples", "sobrado", "casa_grande"], ["fabrica", "armazem", "mercado"]]:
		var b := _find(cp, func(x: Dictionary) -> bool: return str(x.tipo) in pred_kind and int(x.andares) >= (2 if pred_kind[0] != "fabrica" else 1))
		if b.is_empty():
			b = _find(cp, func(x: Dictionary) -> bool: return str(x.tipo) in pred_kind)
		check(not b.is_empty(), "achou um prédio de %s" % pred_kind[0])
		if b.is_empty():
			continue
		var ip := InteriorPlan.make(b, cp.seed_value)
		eq(int(ip.andares), int(b.andares), "%s: um pavimento por andar" % b.tipo)
		eq(JSON.stringify(ip), JSON.stringify(InteriorPlan.make(b, cp.seed_value)), "%s: o mesmo interior sempre" % b.tipo)
		kinds[str(b.tipo)] = true
		var door := Vector2(0.0, -float(ip.d) * 0.5 + 0.4)
		var miss := _reachable(ip, 0, door)
		eq(miss, [], "%s: da porta da rua se chega a todos os cômodos do térreo (e à escada)" % b.tipo)
		if int(ip.andares) > 1:
			var core := Rect2(float(ip.nucleo[0]), float(ip.nucleo[1]), float(ip.nucleo[2]), float(ip.nucleo[3]))
			var up := mini(1, int(ip.andares) - 1)
			eq(_reachable(ip, up, Vector2(core.get_center().x, core.position.y + 0.6)), [], "%s: do patamar da escada se chega a todos os cômodos de cima" % b.tipo)
			var run := core.size.y - InteriorView.PATAMAR * 2.0
			check(rad_to_deg(atan2(float(ip.andar_m) * 0.5, run)) <= 40.0, "%s: escada que dá para subir (%.0f°)" % [b.tipo, rad_to_deg(atan2(float(ip.andar_m) * 0.5, run))])
	check(InteriorPlan.make({"id": "x", "tipo": "estadio", "tam": [80, 20, 60], "andares": 3, "andar_m": 7.0}, 1).is_empty(), "estádio é aberto (sem interior)")


func test_abre_perto_da_porta_e_monta_so_os_andares_perto() -> void:
	var reg := make_registry()
	var cp := _city()
	var w := SimWorld.new(reg)
	w.arena_radius = 1.0e9
	var view := CityView.new()
	view.setup(cp, w)
	var b := _find(cp, func(x: Dictionary) -> bool: return int(x.andares) >= 5 and not str(x.tipo) in ["estadio", "monumento"])
	check(not b.is_empty(), "um prédio de 5+ andares")
	var door := Vector3(float(b.x), float(b.chao_alto), float(b.z) - float(b.tam[2]) * 0.5 - 3.0)
	var far := door + Vector3(0, 400, -120)          # no alto: nenhuma porta perto
	for k in 40:
		view.update(far)
	for k in 40:
		view.update(door)
	var info := view.interior_info()
	eq(str(info.get("id", "")), str(b.id), "chegando na porta, o prédio abre")
	check(w.statics.filter(func(st: Dictionary) -> bool: return str(st.get("ed", "")) == str(b.id)).is_empty(), "a caixa sólida da simulação sai")
	var interior_boxes := w.statics.filter(func(st: Dictionary) -> bool: return str(st.get("chave", "")) == "interior:" + str(b.id)).size()
	check(interior_boxes > 10, "entram paredes e lajes por dentro (%d caixas)" % interior_boxes)
	eq(info.montados, Vector2i(0, 1), "no térreo: térreo e primeiro andar montados")
	var up := Vector3(float(b.x), float(b.chao_alto) + float(b.andar_m) * 3.5, float(b.z))
	view.update(up)
	eq(view.interior_info().montados, Vector2i(2, 4), "no 3º andar: do 2º ao 4º (nunca o prédio todo)")
	for k in 3:
		view.update(far)
	check(view.interior_info().is_empty(), "longe, fecha")
	check(w.statics.any(func(st: Dictionary) -> bool: return str(st.get("ed", "")) == str(b.id)), "e a caixa sólida volta")
	eq(w.statics.filter(func(st: Dictionary) -> bool: return str(st.get("chave", "")) == "interior:" + str(b.id)).size(), 0, "sem sobras do interior")
	view.free()
	w.dispose()


func test_varredura_de_predios_em_varias_sementes() -> void:
	var total := 0
	var bad := []
	for seed_id in ["pl_int_a", "pl_int_b", "pl_int_c", "pl_int_m"]:
		var metro: bool = seed_id == "pl_int_m"
		var cp := CityPlan.new({"id": seed_id, "nome": "Varredura", "tipo": "metropole" if metro else "cidade", "populacao": 600000 if metro else 12000})
		var r := cp.tile_range()
		if metro:                                  # o centro (torres, hospital, sede…)
			r = Rect2i(cp.tile_of(0.0, 0.0) - Vector2i(1, 1), Vector2i(3, 3))
		var seen := 0
		for x in range(r.position.x, r.end.x):
			for y in range(r.position.y, r.end.y):
				for b in cp.tile(Vector2i(x, y)).edificios:
					if seen >= (20 if metro else 30):
						break
					var ip := InteriorPlan.make(b, cp.seed_value)
					if ip.is_empty():
						continue
					seen += 1
					total += 1
					var miss := _reachable(ip, 0, Vector2(0.0, -float(ip.d) * 0.5 + 0.4))
					if int(ip.andares) > 1:
						var core := Rect2(float(ip.nucleo[0]), float(ip.nucleo[1]), float(ip.nucleo[2]), float(ip.nucleo[3]))
						miss += _reachable(ip, int(ip.andares) - 1, Vector2(core.get_center().x, core.position.y + 0.6))
						var ang := rad_to_deg(atan2(float(ip.andar_m) * 0.5, core.size.y - InteriorPlan.PATAMAR * 2.0))
						if ang > 40.0:
							miss.append("escada a %.0f°" % ang)
					if not miss.is_empty():
						bad.append("%s %s: %s" % [b.tipo, b.id, miss])
	check(total >= 100, "%d prédios varridos" % total)
	eq(bad, [], "em todos, da porta (e da escada) se chega a todos os cômodos")
