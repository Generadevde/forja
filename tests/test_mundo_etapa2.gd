extends ForjaTest
## Era dos Universos Vivos — Etapa 2 (primeira parte): lugares habitados determinísticos com
## construções no terreno, regiões do universo ancoradas em lugares do mapa, e a passagem
## dado ↔ corpo inteiro (nível C ↔ A) de quem mora numa região, sem duplicar nem perder nada.

const ROOT := "user://teste_mundo2_universos"


func _gen(seed_value: int) -> SettlementGenerator:
	return SettlementGenerator.new(TerrainGenerator.new(seed_value, 512))


func test_lugares_deterministicos_e_validos() -> void:
	var a := _gen(2026)
	var b := _gen(2026)
	var c := _gen(99)
	var kinds := {}
	var same := 0
	var diff := 0
	var n := 0
	for j in range(-6, 6):
		for i in range(-6, 6):
			var sa := a.in_cell(i, j)
			var sb := b.in_cell(i, j)
			if sa.is_empty():
				check(sb.is_empty(), "mesma seed, mesma célula vazia")
				continue
			eq(JSON.stringify(sa), JSON.stringify(sb), "mesma seed, mesmo lugar (%d,%d)" % [i, j])
			n += 1
			kinds[str(sa.tipo)] = true
			check(a.terrain.surface_at(float(sa.x), float(sa.z)) >= 3.0, "%s em terra firme" % sa.nome)
			check(a.site_score(float(sa.x), float(sa.z)) > 0.0, "%s num lugar bom" % sa.nome)
			var sc := c.in_cell(i, j)
			if sc.is_empty() or str(sc.nome) != str(sa.nome):
				diff += 1
	check(n >= 20, "o mundo tem gente (%d lugares em 144 células)" % n)
	check(kinds.has("aldeia") and kinds.has("vila"), "aldeias e vilas: %s" % ", ".join(PackedStringArray(kinds.keys())))
	check(diff > n / 2, "outra seed, outros lugares (%d de %d)" % [diff, n])


func test_construcoes() -> void:
	var g := _gen(2026)
	var places := g.near(0.0, 0.0, 15000.0)
	check(not places.is_empty(), "há lugares perto do centro")
	var total := 0
	for s in places.slice(0, 6):
		var bs := g.layout(s)
		check(bs.size() >= 3, "%s tem construções (%d)" % [s.nome, bs.size()])
		eq(JSON.stringify(bs), JSON.stringify(_gen(2026).layout(s)), "planta determinística")
		var wet := 0
		var out := 0
		var overlap := 0
		for x in bs.size():
			var bx: Dictionary = bs[x]
			if float(bx.base) < 0.8:
				wet += 1
			if Vector2(float(bx.x) - float(s.x), float(bx.z) - float(s.z)).length() > float(s.raio) + 1.0:
				out += 1
			for y in range(x + 1, bs.size()):
				var by: Dictionary = bs[y]
				if Vector2(float(bx.x) - float(by.x), float(bx.z) - float(by.z)).length() < float(bx.raio) + float(by.raio):
					overlap += 1
		eq([wet, out, overlap], [0, 0, 0], "%s: nada na água, fora do lugar ou sobreposto" % s.nome)
		# Cada construção está em exatamente um chunk.
		var seen := 0
		var chunks := {}
		for bx in bs:
			chunks[WorldCoords.chunk_of(float(bx.x), float(bx.z))] = true
		for ck in chunks:
			seen += g.buildings_in_chunk(ck).filter(func(q: Dictionary) -> bool: return str(q.id).begins_with(str(s.id) + "_")).size()
		eq(seen, bs.size(), "construções repartidas pelos chunks sem repetir")
		total += bs.size()
	check(total > 20, "construções no total (%d)" % total)


func test_regioes_ancoradas() -> void:
	wipe(ROOT)
	var reg := make_registry()
	var store := WorldStore.open("base:universo.exemplos", ROOT, 2026, "epico")
	var places := SettlementGenerator.new(store.terrain)
	var s := UniverseSession.open(reg, "base:universo.exemplos", ROOT)
	var map := WorldRegions.assign(store, places, s.regions())
	eq(map.size(), s.regions().size(), "toda região ganhou um lugar")
	var ids := {}
	for rid in map:
		ids[str(map[rid])] = true
		check(not places.by_id(str(map[rid])).is_empty(), "o lugar existe")
	eq(ids.size(), map.size(), "um lugar por região")
	var varn := places.by_id(str(map.varn))
	check(str(varn.tipo) in ["cidade", "vila"], "Varn (cidade) ficou numa cidade ou vila (%s)" % varn.tipo)
	var store2 := WorldStore.open("base:universo.exemplos", ROOT)
	eq(store2.meta.regioes, map, "a escolha fica gravada")
	var again := WorldRegions.assign(store2, SettlementGenerator.new(store2.terrain), s.regions())
	eq(again, map, "e não muda depois")
	places.rename(str(map.varn), "Varn")
	eq(str(places.by_id(str(map.varn)).nome), "Varn", "o lugar leva o nome da região")


func test_regiao_de_corpo_inteiro_e_de_volta() -> void:
	wipe(ROOT)
	var reg := make_registry()
	var s := UniverseSession.open(reg, "base:universo.exemplos", ROOT)
	var tavi := s.add_instance("base:entidade.aprendiz", "varn", Vector3(3, 0, 2))
	var jhon := s.add_instance("base:entidade.jhon_black", "varn", Vector3(-4, 0, 1))
	var blade := s.place_item("base:item.espada_simples", "varn", Vector3(6, 0, -3))
	eq(s.save(), OK, "universo salvo")
	var t := TerrainGenerator.new(2026, 128)
	var w := SimWorld.new(reg)
	var spawn := t.find_spawn()
	var c := WorldCoords.chunk_of(spawn.x, spawn.z)
	w.set_terrain(t, Vector2((c.x + 0.5) * WorldCoords.CHUNK, (c.y + 0.5) * WorldCoords.CHUNK))
	var off := w.to_local(spawn)
	var by := s.load_region_at(w, "varn", off)
	eq(by.size(), 2, "os dois de Varn entram no mundo")
	var et: EntityState = by[tavi]
	check(Vector2(et.position.x - off.x - 3.0, et.position.z - off.z - 2.0).length() < 1.5, "Tavi no lugar dele, em volta da praça")
	near(et.position.y, w.ground_at(et.position.x, et.position.z) + 0.05, 0.06, "em pé no terreno")
	eq(w.items.items.size(), 1, "a espada também")
	var it: ItemInstance = w.items.items.values()[0]
	check(Vector2(it.entidade.position.x - off.x, it.entidade.position.z - off.z).distance_to(Vector2(6, -3)) < 1.5, "a espada no chão do lugar")
	# Vive um pouco: Tavi anda até a espada e pega.
	et.position = it.entidade.position + Vector3(0.5, 0, 0)
	eq(w.items.pick_up(et, it), "", "Tavi pega a espada")
	for k in 30:
		w.step(1.0 / 30.0)
	# Sai do corpo inteiro: guarda e tira do mundo.
	var r := s.save_region_world(w, "varn", off)
	eq(r.entidades.size(), 2, "os dois guardados")
	eq(r.itens.size(), 1, "a espada guardada (com o Tavi)")
	for e in r.entidades:
		w.remove_entity(e)
	w.items.forget(r.itens)
	eq(w.items.items.size(), 0, "nenhum item sobrando no mundo")
	eq(w.entities.filter(func(e: EntityState) -> bool: return e.memory.has("inst_id")).size(), 0, "ninguém da região sobrando")
	eq(str(s.items()[blade].get("portador_inst", "")), tavi, "no universo, a espada é do Tavi")
	var p: Array = s.instances()[tavi].pos
	check(Vector2(float(p[0]), float(p[2])).length() < 30.0, "posição guardada relativa à praça (%.1f, %.1f)" % [float(p[0]), float(p[2])])
	eq(s.instances().size(), 2, "ninguém duplicado")
	# A mesma região continua abrindo na arena da região (formato de sempre).
	eq(s.save(), OK, "salvo")
	var s2 := UniverseSession.open(reg, "base:universo.exemplos", ROOT)
	var w2 := make_world(reg)
	var by2 := s2.load_region(w2, "varn")
	eq(by2.size(), 2, "arena da região abre com os dois")
	check(w2.items.items.size() == 1 and (w2.items.items.values()[0] as ItemInstance).portador == by2[tavi], "e a espada com o Tavi")
	w.dispose()
	w2.dispose()


func test_cenario_por_chunk() -> void:
	var w := SimWorld.new(make_registry())
	w.add_static_box(AABB(Vector3(0, 0, 0), Vector3(4, 4, 4)), "1_2")
	w.add_static_box(AABB(Vector3(10, 0, 0), Vector3(4, 4, 4)), "1_3")
	w.add_static_box(AABB(Vector3(20, 0, 0), Vector3(4, 4, 4)))
	w.remove_statics("1_2")
	eq(w.statics.size(), 2, "sai só o cenário daquele chunk")
	w.dispose()
