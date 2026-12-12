extends ForjaTest
## Pedido de mundos / Etapa 9, fatia M3: modo criador — pincéis de terreno (FM-04), desfazer e
## refazer (FM-02), tudo gravado por cima da semente (FM-03).

const ROOT := "user://teste_mundos_criador"
const SEED := 4242


func _store(id: String) -> WorldStore:
	var s := WorldStore.open(id, ROOT, SEED, "epico", "planeta")
	s.save_meta()
	return s


func _land(t: PlanetTerrain) -> PackedFloat64Array:
	return t.find_spawn(t.start_direction()).direction(t.spec)


func _at(t: PlanetTerrain, c: PackedFloat64Array, x: float, z: float) -> float:
	return t.height_dir(PlanetMath.normalized(LocalFrame.at_global(t.spec, c).to_global(Vector3(x, 0, z))))


func _rough(t: PlanetTerrain, c: PackedFloat64Array, r: float) -> float:
	var sum := 0.0
	var n := 0
	for a in range(-4, 5):
		for b in range(-4, 5):
			var x := a * r / 5.0
			var z := b * r / 5.0
			sum += absf(_at(t, c, x, z) - 0.25 * (_at(t, c, x + 8, z) + _at(t, c, x - 8, z) + _at(t, c, x, z + 8) + _at(t, c, x, z - 8)))
			n += 1
	return sum / float(n)


## FM-04: cada pincel faz o que diz, com tamanho e força.
func test_criador_pinceis_de_terreno() -> void:
	wipe(ROOT)
	var s := _store("teste:c_pinceis")
	var t := s.planet
	var c := _land(t)
	var h0 := _at(t, c, 0, 0)
	var far0 := _at(t, c, 90, 0)
	var r := s.brush_terrain("levantar", c, 40.0, 6.0)
	check((r.chaves as Array).size() >= 1, "o pincel tocou chunks (%d)" % (r.chaves as Array).size())
	near(_at(t, c, 0, 0) - h0, 6.0, 0.8, "levantar sobe o centro pela força")
	near(_at(t, c, 90, 0), far0, 0.001, "fora do raio nada muda")
	var mid := _at(t, c, 28, 0) - t.height_dir(PlanetMath.normalized(LocalFrame.at_global(t.spec, c).to_global(Vector3(28, 0, 0)))) 
	eq(mid, 0.0, "leitura estável")
	for q in 4:
		s.brush_terrain("levantar", c, 40.0, 6.0)
	near(_at(t, c, 0, 0) - h0, 30.0, 3.0, "cinco passadas somam: um morro de ~30 m")
	check(_at(t, c, 30, 0) - far0 < _at(t, c, 0, 0) - far0, "o morro cai do centro para a borda")
	s.brush_terrain("abaixar", c, 40.0, 10.0)
	near(_at(t, c, 0, 0) - h0, 20.0, 3.0, "abaixar desce")
	# Aplainar leva para a altura alvo.
	var alvo := h0 + 12.0
	for q2 in 12:
		s.brush_terrain("aplainar", c, 30.0, 10.0, alvo)
	near(_at(t, c, 0, 0), alvo, 0.6, "aplainar chega na altura pedida no centro")
	near(_at(t, c, 6, 4), alvo, 0.8, "e em volta dele")
	# Cavar faz um buraco de parede mais em pé que o abaixar.
	var c2 := PlanetMath.normalized(LocalFrame.at_global(t.spec, c).to_global(Vector3(400, 0, 0)))
	var c3 := PlanetMath.normalized(LocalFrame.at_global(t.spec, c).to_global(Vector3(-400, 0, 0)))
	var b2 := [_at(t, c2, 0, 0), _at(t, c2, 22, 0)]
	var b3 := [_at(t, c3, 0, 0), _at(t, c3, 22, 0)]
	s.brush_terrain("cavar", c2, 30.0, 5.0)
	s.brush_terrain("abaixar", c3, 30.0, 5.0)
	check(float(b2[0]) - _at(t, c2, 0, 0) > float(b3[0]) - _at(t, c3, 0, 0), "cavar vai mais fundo que abaixar com a mesma força")
	check(float(b2[1]) - _at(t, c2, 22, 0) > (float(b3[1]) - _at(t, c3, 22, 0)) * 1.5, "e mantém o fundo largo (parede em pé)")
	# Textura natural mexe sem levantar tudo; suavizar tira a aspereza.
	var c4 := PlanetMath.normalized(LocalFrame.at_global(t.spec, c).to_global(Vector3(0, 0, 500)))
	var r0 := _rough(t, c4, 30.0)
	for q3 in 3:
		s.brush_terrain("ruido", c4, 50.0, 6.0)
	var r1 := _rough(t, c4, 30.0)
	check(r1 > r0 * 1.5 + 0.05, "textura natural deixa o chão irregular (%.3f → %.3f)" % [r0, r1])
	for q4 in 8:
		s.brush_terrain("suavizar", c4, 50.0, 10.0)
	var r2 := _rough(t, c4, 30.0)
	check(r2 < r1 * 0.6, "suavizar alisa (%.3f → %.3f)" % [r1, r2])
	# Tamanho: pincel maior toca mais longe.
	var c5 := PlanetMath.normalized(LocalFrame.at_global(t.spec, c).to_global(Vector3(0, 0, -600)))
	var e0 := _at(t, c5, 100, 0)
	s.brush_terrain("levantar", c5, 150.0, 4.0)
	check(_at(t, c5, 100, 0) > e0 + 0.5, "pincel de 150 m alcança 100 m do centro")
	# Emenda entre chunks: sem degrau na divisa.
	var worst := 0.0
	for x in range(-200, 201, 4):
		var a := _at(t, c5, float(x), 3.0)
		var b := _at(t, c5, float(x) + 4.0, 3.0)
		worst = maxf(worst, absf(a - b))
	check(worst < 2.5, "sem degrau na divisa dos chunks (maior salto em 4 m: %.2f m)" % worst)
	eq(t.brush("nao_existe", c, 20.0, 5.0).chaves.size(), 0, "pincel desconhecido não faz nada")


## FM-02 e FM-03: desfazer, refazer, salvar e reabrir; convive com crateras do jogo.
func test_criador_desfazer_refazer_e_gravar() -> void:
	wipe(ROOT)
	var s := _store("teste:c_hist")
	var t := s.planet
	var c := _land(t)
	var h0 := _at(t, c, 0, 0)
	var hist := CreatorHistory.new()
	check(not hist.can_undo() and hist.undo() == "", "pilha vazia não quebra")
	# Uma pincelada de três passadas é UMA ação.
	var acc := {}
	for q in 3:
		CreatorHistory.merge_before(acc, s.brush_terrain("levantar", c, 40.0, 5.0).antes)
	var after := t.grids_of(acc.keys())
	hist.push("Levantar terreno", func() -> void: s.restore_grids(acc), func() -> void: s.restore_grids(after))
	var h1 := _at(t, c, 0, 0)
	near(h1 - h0, 15.0, 2.0, "três passadas")
	eq(hist.undo(), "Levantar terreno", "desfaz a pincelada inteira")
	near(_at(t, c, 0, 0), h0, 0.0001, "o chão volta exatamente ao que era")
	check(t.grids.is_empty(), "e não sobra grade nenhuma")
	check(hist.can_redo(), "dá para refazer")
	eq(hist.redo(), "Levantar terreno", "refaz")
	near(_at(t, c, 0, 0), h1, 0.0001, "o morro volta igual")
	# Duas ações, desfazer só a última.
	var acc2 := {}
	CreatorHistory.merge_before(acc2, s.brush_terrain("cavar", c, 20.0, 4.0).antes)
	var after2 := t.grids_of(acc2.keys())
	hist.push("Cavar", func() -> void: s.restore_grids(acc2), func() -> void: s.restore_grids(after2))
	var h2 := _at(t, c, 0, 0)
	check(h2 < h1 - 3.0, "cavou no topo do morro")
	hist.undo()
	near(_at(t, c, 0, 0), h1, 0.0001, "desfazer tira só o buraco")
	hist.push("Outra", func() -> void: pass, func() -> void: pass)
	check(not hist.can_redo(), "ação nova apaga o refazer")
	# Gravar e reabrir; cratera do jogo no mesmo chunk não apaga o pincel.
	eq(s.flush_grids(), OK, "grava os chunks mexidos")
	eq(s.edit_terrain({"tipo": "cratera", "centro": PlanetMath.to_array(c), "raio": 10.0, "valor": 3.0}), OK, "uma cratera em cima do morro")
	var h3 := _at(t, c, 0, 0)
	var s2 := WorldStore.open("teste:c_hist", ROOT)
	near(_at(s2.planet, c, 0, 0), h3, 0.001, "reabrindo, morro e cratera continuam (FM-03)")
	near(_at(s2.planet, c, 25, 0), _at(t, c, 25, 0), 0.001, "a encosta também")
	check(not s2.can_resize(), "mundo com terreno feito à mão não troca de geografia")
	# Chunks nunca carregados: o chão do jogo lê a mesma coisa.
	var g := PlanetGround.new(s2.planet, LocalFrame.at_global(s2.planet.spec, c))
	near(g.surface_at(0.0, 0.0) , h3 , 1.0, "o chão que a simulação pisa tem o morro")
	# Mundo sem pincel: nada muda (compatibilidade).
	var s3 := _store("teste:c_limpo")
	near(_at(s3.planet, c, 0, 0), h0, 0.0001, "outro mundo de mesma seed não foi tocado")
	eq(s3.flush_grids(), OK, "gravar sem nada a gravar não quebra")


## FM-01: no modo criador não se leva dano e qualquer um voa.
func test_criador_sem_dano_e_voo_livre() -> void:
	var reg := make_registry("mundos_criador")
	var w := make_world(reg)
	var e := w.spawn("base:entidade.habitante", Vector3.ZERO, 0)
	var life0 := e.props.num(w.combat.integrity_key())
	w.combat.damage(e, 50.0, null, "impacto", "teste")
	check(e.props.num(w.combat.integrity_key()) < life0, "fora do modo criador, leva dano")
	var life1 := e.props.num(w.combat.integrity_key())
	e.memory["modo_criador"] = true
	w.combat.damage(e, 5000.0, null, "impacto", "teste")
	eq(e.props.num(w.combat.integrity_key()), life1, "no modo criador, nenhum dano entra")
	e.controller = "jogador"
	e.flying = true
	for i in 30:
		w.step(w.clock.step(1.0 / 60.0))
	check(e.flying, "habitante comum fica voando no modo criador")
	e.memory.erase("modo_criador")
	for i in 5:
		w.step(w.clock.step(1.0 / 60.0))
	check(not e.flying, "saindo do modo, quem não voa desce")
	w.dispose()


func _view_counts(t: PlanetTerrain, c: PackedFloat64Array) -> Dictionary:
	var v := PlanetSurfaceView.new()
	v.terrain = t
	var pc := PlanetCoord.from_global(t.spec, PlanetMath.scale(c, t.spec.radius()))
	var job := v._job(PlanetCoord.make(pc.face, pc.i, pc.j).chunk_key(t.spec), {"f": pc.face, "i": pc.i, "j": pc.j}, 0)
	v._build(job)
	var out := {"copa": 0, "pinheiro": 0, "arbusto": 0, "capim": 0, "rocha": 0, "cores": {}}
	for tr in job.out.trees:
		out[str(tr.tipo)] = int(out.get(str(tr.tipo), 0)) + 1
	var cols := {}
	for k in range(0, (job.out.c as PackedColorArray).size(), 6):
		cols[(job.out.c as PackedColorArray)[k].to_html(false).left(4)] = true
	out.cores = cols
	v.free()
	return out


## FM-06: pintar bioma, chão e vegetação com densidade, e apagar; o desenho mostra.
func test_criador_pintura_de_bioma_chao_e_vegetacao() -> void:
	wipe(ROOT)
	var s := _store("teste:c_pintura")
	var t := s.planet
	var c := _land(t)
	var natural := _view_counts(t, c)
	# Vegetação: árvores densas, arbustos e capim onde não havia.
	s.paint_terrain("arvores", PlanetTerrain.veg_value(3.0), c, 520.0)
	s.paint_terrain("arbustos", PlanetTerrain.veg_value(1.0), c, 520.0)
	s.paint_terrain("capim", PlanetTerrain.veg_value(1.0), c, 520.0)
	var painted := _view_counts(t, c)
	check(int(painted.copa) + int(painted.pinheiro) > (int(natural.copa) + int(natural.pinheiro)) * 1.8, "árvores pintadas com densidade ×3: bem mais que a mata natural (%d → %d)" % [int(natural.copa) + int(natural.pinheiro), int(painted.copa) + int(painted.pinheiro)])
	check(int(natural.arbusto) == 0 and int(painted.arbusto) > 50, "arbustos só onde foram pintados (%d)" % int(painted.arbusto))
	check(int(painted.capim) > 500, "capim pintado (%d tufos)" % int(painted.capim))
	# Densidade ajustável: o dobro de capim dá mais tufos.
	s.paint_terrain("capim", PlanetTerrain.veg_value(2.0), c, 520.0)
	check(int(_view_counts(t, c).capim) > int(painted.capim) * 1.6, "densidade ×2 de capim, quase o dobro de tufos")
	# Apagar vegetação: nenhuma árvore nem arbusto (densidade 0).
	for layer in ["arvores", "arbustos", "capim"]:
		s.paint_terrain(layer, PlanetTerrain.veg_value(0.0), c, 520.0)
	var bare := _view_counts(t, c)
	eq(int(bare.copa) + int(bare.pinheiro) + int(bare.arbusto) + int(bare.capim), 0, "apagar a vegetação limpa o chão")
	# Chão e bioma mudam a cor.
	s.paint_terrain("chao", 1 + PlanetTerrain.CHAOS.find("areia"), c, 520.0)
	var sand := _view_counts(t, c)
	var sandy := (sand.cores as Dictionary).keys().filter(func(k: String) -> bool: return k.begins_with("d") or k.begins_with("c"))
	var green := (natural.cores as Dictionary).keys().filter(func(k: String) -> bool: return k.begins_with("d") or k.begins_with("c"))
	check(sandy.size() >= (sand.cores as Dictionary).size() - 1 and green.is_empty(), "chão de areia: todo o chunk fica cor de areia (só a saia fica de fora) (%d de %d tons)" % [sandy.size(), (sand.cores as Dictionary).size()])
	eq(int(t.paint_at(c).get("chao", 0)), 1 + PlanetTerrain.CHAOS.find("areia"), "o ponto sabe o que foi pintado")
	s.paint_terrain("chao", 0, c, 520.0)
	s.paint_terrain("bioma", 1 + PlanetTerrain.BIOMAS_PINTAR.find("neve"), c, 520.0)
	for layer2 in ["arvores", "arbustos", "capim"]:
		s.paint_terrain(layer2, 0, c, 520.0)
	var snow := _view_counts(t, c)
	check((snow.cores as Dictionary).keys().any(func(k: String) -> bool: return k.begins_with("f") or k.begins_with("e")), "bioma neve pinta de branco (%s)" % str(snow.cores.keys()))
	eq(int(snow.copa), 0, "e as árvores naturais viram pinheiros (nenhuma copa)")
	# Pintura não mexe na altura nem na simulação.
	near(t.height_dir(c), _store("teste:c_pintura_limpo").planet.height_dir(c), 0.0001, "pintar não muda a altura")
	eq(str(t.gen.biome(c)), str(_store("teste:c_pintura_limpo2").planet.gen.biome(c)), "nem o bioma que a simulação usa (limite declarado)")
	# Grava e reabre.
	eq(s.flush_grids(), OK, "grava a pintura")
	var s2 := WorldStore.open("teste:c_pintura", ROOT)
	eq(JSON.stringify(s2.planet.paint_at(c)), JSON.stringify(t.paint_at(c)), "reabrindo, a pintura continua igual (FM-03)")
	check(not s2.can_resize(), "mundo pintado conta como mexido")
	eq(t.paint("nao_existe", 1, c, 20.0).chaves.size(), 0, "camada desconhecida não faz nada")


## Seção 18: restaurar o natural numa área e áreas travadas que nada mexe.
func test_criador_restaurar_e_travar_area() -> void:
	wipe(ROOT)
	var s := _store("teste:c_travar")
	var t := s.planet
	var c := _land(t)
	var h0 := _at(t, c, 0, 0)
	var hfar0 := _at(t, c, 300, 0)
	var far := PlanetMath.normalized(LocalFrame.at_global(t.spec, c).to_global(Vector3(300, 0, 0)))
	# Trava uma área e tenta mexer nela.
	var lk := s.toggle_lock(far, 60.0, "Bosque guardado")
	check(bool(lk.travou), "área travada")
	eq(s.locks().size(), 1, "uma trava gravada")
	s.brush_terrain("levantar", far, 40.0, 10.0)
	s.paint_terrain("chao", 2, far, 40.0)
	near(_at(t, c, 300, 0), hfar0, 0.0001, "pincel não sobe nada dentro da trava")
	check(t.paint_at(far).is_empty(), "pintura também não entra")
	# Pincel grande que pega parte da trava: só a parte de fora muda.
	s.brush_terrain("levantar", c, 400.0, 5.0)
	check(_at(t, c, 0, 0) > h0 + 3.0, "fora da trava o pincel grande sobe")
	near(_at(t, c, 300, 0), hfar0, 0.0001, "dentro da trava, não")
	# A trava sobrevive a reabrir; destravar.
	var s2 := WorldStore.open("teste:c_travar", ROOT)
	eq(s2.locks().size(), 1, "trava gravada no mundo")
	var un := s2.toggle_lock(far, 10.0)
	check(not bool(un.travou) and str(un.nome) == "Bosque guardado", "clicar dentro destrava a mesma área")
	eq(s2.locks().size(), 0, "sem travas")
	# Restaurar: volta ao que a semente gera, de uma vez com força 10.
	s.paint_terrain("arvores", PlanetTerrain.veg_value(3.0), c, 100.0)
	var before := t.snapshot(t.chunks_touching(c, 100.0))
	var rr := s.restore_terrain(c, 100.0, 10.0)
	check((rr.chaves as Array).size() >= 1, "restaurar mexeu em chunks")
	near(_at(t, c, 0, 0), h0, 0.05, "o chão voltou à altura natural no centro")
	check(not t.paint_at(c).has("arvores"), "a pintura sumiu no centro")
	# Desfazer o restaurar (retrato).
	s.restore_snapshot(before)
	check(_at(t, c, 0, 0) > h0 + 3.0 and t.paint_at(c).has("arvores"), "desfazer o restaurar traz tudo de volta")
	# Restaurar aos poucos (força 3) baixa só uma parte.
	var hb := _at(t, c, 0, 0) - h0
	s.restore_terrain(c, 100.0, 3.0)
	var ha := _at(t, c, 0, 0) - h0
	check(ha < hb and ha > hb * 0.4, "força 3 restaura aos poucos (%.1f → %.1f m)" % [hb, ha])
	# Restaurar respeita trava.
	s.brush_terrain("levantar", far, 30.0, 4.0)   # sem trava agora? a trava de s ainda existe em s
	near(_at(t, c, 300, 0), hfar0, 0.0001, "a trava antiga ainda vale em quem não a desfez")
