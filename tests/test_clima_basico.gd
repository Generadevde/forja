extends ForjaTest
## Clima básico (resposta 5.8; Anexo VIII §302): o tempo de cada lugar em cada instante, determinístico
## e coerente com o clima do lugar; mudanças graduais; acontecimentos impõem um tempo; chuva e vento
## escondem sons baixos dos NPCs; tempestade faz trovões que não chamam ninguém.


func _series(ws: WeatherSystem, place: Dictionary, where: Vector3, hours: int, step_h: float = 1.0) -> Array:
	var out := []
	for k in hours:
		out.append(ws.at(place, where, k * step_h * 3600.0))
	return out


func test_deterministico_e_continuo() -> void:
	var ws := WeatherSystem.new(7)
	var place := {"t": 18.0, "umidade": 0.6, "elev": 200.0}
	var a := ws.at(place, Vector3(1, 2, 3), 123456.0)
	var b := WeatherSystem.new(7).at(place, Vector3(1, 2, 3), 123456.0)
	eq(a, b, "mesmo lugar, mesmo instante, mesmo tempo (mesmo sem simular)")
	var worst := 0.0
	var prev := ws.at(place, Vector3.ZERO, 0.0)
	for k in range(1, 600):
		var cur := ws.at(place, Vector3.ZERO, k * 60.0)
		worst = maxf(worst, absf(float(cur.nuvens) - float(prev.nuvens)))
		prev = cur
	check(worst < 0.05, "minuto a minuto, as nuvens mudam devagar (pior salto %.3f)" % worst)
	var near_place := ws.at(place, Vector3(0.0, 0.0, 0.0), 50000.0)
	var next_door := ws.at(place, Vector3(0.01, 0.0, 0.0), 50000.0)
	check(absf(float(near_place.nuvens) - float(next_door.nuvens)) < 0.08, "lugares vizinhos têm tempo parecido")


func test_clima_do_lugar_manda() -> void:
	var ws := WeatherSystem.new(3)
	var wet := _series(ws, {"t": 22.0, "umidade": 0.9, "elev": 0.0}, Vector3(2, 0, 0), 24 * 30)
	var dry := _series(ws, {"t": 30.0, "umidade": 0.08, "elev": 0.0}, Vector3(2, 0, 0), 24 * 30)
	var cold := _series(ws, {"t": -12.0, "umidade": 0.7, "elev": 0.0}, Vector3(2, 0, 0), 24 * 30)
	var rain_wet := wet.filter(func(w: Dictionary) -> bool: return float(w.chuva) > 0.1).size()
	var rain_dry := dry.filter(func(w: Dictionary) -> bool: return float(w.chuva) > 0.1).size()
	check(rain_wet > rain_dry * 3 + 10, "lugar úmido chove muito mais (%d h × %d h em 30 dias)" % [rain_wet, rain_dry])
	check(rain_wet > 24 and rain_wet < 24 * 30 * 0.8, "mas não chove sempre (%d h de 720)" % rain_wet)
	var snowy := cold.filter(func(w: Dictionary) -> bool: return float(w.chuva) > 0.1)
	check(not snowy.is_empty() and snowy.all(func(w: Dictionary) -> bool: return bool(w.neve)), "no frio, precipita neve")
	var temps := wet.slice(0, 24).map(func(w: Dictionary) -> float: return float(w.temperatura))
	check(temps.max() - temps.min() > 4.0, "há ciclo do dia na temperatura (%.1f °C)" % (temps.max() - temps.min()))
	var storms := wet.filter(func(w: Dictionary) -> bool: return bool(w.trovoes))
	check(storms.size() < rain_wet, "tempestade é a minoria das chuvas")
	for w in wet.slice(0, 50):
		check(not str(w.descricao).is_empty(), "sempre descrito")
		break


func test_imposto_por_acontecimento_e_mascaramento() -> void:
	var reg := make_registry()
	var w := make_world(reg)
	w.rng.seed = 20261210                # trovão é sorteio (~3 por minuto): semente fixa, teste sem acaso
	w.arena_radius = 1000.0
	var guard := w.spawn("base:entidade.rajada", Vector3(25, 0, 0), 1, "ia")
	w.step(w.clock.step(1.0 / 60.0))
	check(not w.weather.is_empty(), "a simulação tem tempo desde o começo (%s)" % w.weather.get("descricao", ""))
	w.impose_weather("limpo", 60.0)
	eq(str(w.weather.descricao).begins_with("céu limpo") or str(w.weather.descricao).begins_with("poucas"), true, "acontecimento impôs céu limpo (%s)" % w.weather.descricao)
	# Num dia calmo, um golpe no ar a 25 m se ouve…
	w.bus.fx.emit("golpe_vazio", Vector3(0, 1, 0), 1.0, Color.WHITE, {})
	check(not w.sound.heard(guard).is_empty(), "no silêncio, um golpe no ar a 25 m se ouve")
	guard.memory.erase("ouviu")
	# …na tempestade, não.
	w.impose_weather("tempestade", 60.0)
	check(bool(w.weather.trovoes), "tempestade com trovões")
	check(float(w.weather.ruido_db) > 45.0, "chuva forte faz barulho de fundo (%.0f dB)" % float(w.weather.ruido_db))
	w.bus.fx.emit("golpe_vazio", Vector3(0, 1, 0), 1.0, Color.WHITE, {})
	check(w.sound.heard(guard).is_empty(), "na tempestade, o mesmo golpe se perde na chuva")
	w.bus.fx.emit("explosao", Vector3(0, 1, 0), 1.0, Color.WHITE, {})
	check(not w.sound.heard(guard).is_empty(), "uma explosão ainda se ouve")
	guard.memory.erase("ouviu")
	# Trovões acontecem e não chamam ninguém.
	run_for(w, 60.0)
	var thunders := w.sound.log.filter(func(ev: Dictionary) -> bool: return str(ev.natureza) == "trovao")
	check(not thunders.is_empty(), "trovões na tempestade (%d em 60 s)" % thunders.size())
	check(w.sound.heard(guard).is_empty(), "trovão não faz ninguém ir ver")
	# Passado o tempo imposto, volta o tempo do lugar.
	w.impose_weather("cinzas", 1.0)
	run_for(w, 3.0)
	check(not w.weather.has("imposto"), "o tempo imposto acaba e volta o do lugar")
	w.dispose()


func test_acao_clima_dos_acontecimentos() -> void:
	var reg := make_registry()
	var w := make_world(reg)
	w.step(w.clock.step(1.0 / 60.0))
	var ev := {"id": "teste:chuva", "nome": "Chuva", "escala": "local", "participantes": [], "inicio": ["e1"],
		"etapas": [{"id": "e1", "acoes": [{"acao": "clima", "clima": "chuva", "duracao": 120}]}],
		"desfechos": [{"id": "fim", "nome": "Fim"}]}
	w.events.start(ev)
	run_for(w, 1.0)
	check(float(w.weather.chuva) > 0.5, "a ação 'clima' faz chover de verdade na simulação (%s)" % w.weather.descricao)
	w.dispose()


func test_clima_do_chao() -> void:
	var t := PlanetTerrain.new(PlanetSpec.jupiter(), 2026)
	var c := t.find_spawn(t.start_direction())
	var g := PlanetGround.new(t, LocalFrame.at_coord(t.spec, c))
	var pc := g.place_climate(0.0, 0.0)
	near(float(pc.t), t.gen.temperature(c.direction(t.spec), t.gen.elevation(c.direction(t.spec))), 0.001, "no planeta, a temperatura do lugar")
	check(float(pc.umidade) >= 0.0 and float(pc.umidade) <= 1.0, "e a umidade")
	var flat := TerrainGenerator.new(2026, 64)
	var fc := flat.place_climate(100.0, 100.0)
	check(float(fc.t) > -16.0 and float(fc.t) < 31.0, "no mundo plano também (%.1f °C)" % float(fc.t))


func test_caminho_do_sol() -> void:
	var noon := WeatherSystem.sun_enu(12.0, 0.0)
	near(noon.z, 1.0, 0.001, "ao meio-dia no equador, o sol a pino")
	var dawn := WeatherSystem.sun_enu(6.0, 0.0)
	near(dawn.z, 0.0, 0.001, "às 6 h, no horizonte")
	check(dawn.x > 0.99, "nascendo no leste")
	check(WeatherSystem.sun_enu(18.0, 0.0).x < -0.99, "pondo-se no oeste")
	check(WeatherSystem.sun_enu(0.0, 20.0).z < -0.9, "à meia-noite, abaixo do horizonte")
	var north_noon := WeatherSystem.sun_enu(12.0, 40.0)
	check(north_noon.y < -0.6 and north_noon.z > 0.7, "ao norte do equador, o sol do meio-dia fica ao sul")
	check(WeatherSystem.sun_enu(12.0, -40.0).y > 0.6, "ao sul, fica ao norte")
	var w := make_world()
	near(w.universe_time(), 12.0 * 3600.0, 1.0, "sem universo: meio-dia (o sol do cenário)")
	w.world_time = 0.0
	near(w.universe_time(), 8.0 * 3600.0, 0.01, "com universo: o dia começa às 8 h")
	w.dispose()
	var ws := WeatherSystem.new(1)
	var place := {"t": 15.0, "umidade": 0.5, "elev": 0.0, "fuso_h": 6.0}
	near(float(ws.at(place, Vector3.ZERO, 8.0 * 3600.0).hora), 14.0, 0.001, "hora solar: 6 h de fuso (90° de longitude) a leste")
