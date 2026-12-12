extends SceneTree
## Capturas de tela automáticas (validação visual):
##   xvfb-run godot --path . --rendering-method gl_compatibility --script res://tools/capture.gd -- <cena> <saida> <segundos...>
## cena: menu | menu_acontecimentos | arena_lab | arena_batalha:<seed> | acontecimento | arquetipo:<id> | forja_personagem | forja_poderes

var _scene := ""
var _out := ""
var _times: Array[float] = []
var _t := 0.0
var _started := false
var _shot := 0


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	_scene = a[0] if a.size() > 0 else "menu"
	_out = a[1] if a.size() > 1 else "tools/_saida/captura"
	for i in range(2, a.size()):
		_times.append(float(a[i]))
	if _times.is_empty():
		_times = [2.0]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + _out.get_base_dir()))


func _process(delta: float) -> bool:
	if not _started:
		_started = true
		var forja = root.get_node("Forja")
		var path := "res://scenes/main_menu.tscn"
		if OS.get_environment("FORJA_LEGENDAS") == "1":
			forja.settings["legendas_sons"] = true      # legendas de som na captura (§326)
		if _scene.begins_with("planeta"):
			forja.call("tutorial_stop")
			forja.nav = {"seed": 2026}
			path = "res://scenes/planeta.tscn"
		elif _scene.begins_with("cinema"):
			forja.call("tutorial_stop")
			forja.nav = {}
			path = "res://scenes/cinema.tscn"
		elif _scene == "arena_lab":
			forja.nav = {"modo": "laboratorio", "jogador": "base:entidade.jhon_black", "oponentes": ["base:entidade.vilg_bronze"], "captura": true}
			# FORJA_MATERIAL_LAB=id: as amostras do material (espada, escudo, armadura) no Laboratório,
			# como o botão "Testar ▶" da Forja de Materiais; FORJA_MATERIAL_BATER=1 já as mostra marcadas.
			if not OS.get_environment("FORJA_MATERIAL_LAB").is_empty():
				var mdef: Dictionary = forja.registry.get_def(OS.get_environment("FORJA_MATERIAL_LAB"))
				var tests := []
				for sk in ["arma", "escudo", "armadura"]:
					var sd := Materials.sample_item(mdef, sk)
					sd.id = ForjaUUID.v4()
					tests.append(sd)
				forja.nav["teste_itens"] = tests
			path = "res://scenes/arena.tscn"
		elif _scene.begins_with("arena_batalha"):
			var seed_value := int(_scene.split(":")[1]) if _scene.contains(":") else 77
			var g := EncounterGenerator.new(forja.registry)
			var r := g.generate(seed_value, {"modo": "batalha", "fonte": "mistura", "leis": false})
			forja.nav = {"encontro": r.encontro, "captura": true}
			path = "res://scenes/arena.tscn"
		elif _scene == "especies":
			# Etapa 7: um bicho de cada anatomia no laboratório (FORJA_ESPECIES=ids separados por vírgula).
			var esp := OS.get_environment("FORJA_ESPECIES")
			var lista: Array = Array(esp.split(",")) if not esp.is_empty() else ["base:especie.lobo_cinza", "base:especie.aranha_gruta", "base:especie.serpe_brejo", "base:especie.harpia_cume", "base:especie.limo_fundo", "base:especie.gigante_pedra"]
			forja.nav = {"modo": "laboratorio", "jogador": OS.get_environment("FORJA_JOGADOR") if not OS.get_environment("FORJA_JOGADOR").is_empty() else "base:entidade.jhon_black", "oponentes": lista, "captura": OS.get_environment("FORJA_LUTA") != "1"}
			path = "res://scenes/arena.tscn"
		elif _scene == "feixes":
			forja.nav = {"modo": "laboratorio", "jogador": "base:entidade.emissor", "oponentes": ["base:entidade.emissor"], "captura": true}
			path = "res://scenes/arena.tscn"
		elif _scene == "arena_jogador":
			forja.nav = {"modo": "laboratorio", "jogador": "base:entidade.jhon_black", "oponentes": ["base:entidade.vilg_bronze"]}
			path = "res://scenes/arena.tscn"
		elif _scene.begins_with("sobrevivencia") or _scene.begins_with("assistir"):
			var g2 := EncounterGenerator.new(forja.registry)
			var modo := "sobrevivencia" if _scene.begins_with("sobrevivencia") else "batalha"
			var r2 := g2.generate(31337, {"modo": modo, "fonte": "mistura", "ondas": 5, "aliados": 1 if modo == "batalha" else 0})
			forja.nav = {"encontro": r2.encontro, "assistir": true}
			path = "res://scenes/arena.tscn"
		elif _scene == "acontecimento":
			forja.nav = {"evento": "base:evento.chegada_do_devorador", "assistir": true}
			path = "res://scenes/arena.tscn"
		elif _scene.begins_with("arquetipo:"):
			var arq := _scene.split(":")[1]
			forja.nav = {"modo": "laboratorio", "jogador": "base:entidade." + arq, "oponentes": ["base:entidade.jhon_black", "base:entidade.rocha"], "captura": true}
			path = "res://scenes/arena.tscn"
		elif _scene == "editor_grafo":
			forja.nav = {"grafo": "base:grafo.estado_projetil"}
			path = "res://scenes/editor_grafo.tscn"
		elif _scene in ["itens", "inventario", "equipado", "vida", "cronica", "canal"]:
			forja.nav = {"modo": "laboratorio", "jogador": "base:entidade.jhon_black", "oponentes": ["base:entidade.boneco"]}
			if _scene in ["vida", "cronica"]:
				forja.nav.aliados = ["base:entidade.aprendiz"]
			path = "res://scenes/arena.tscn"
		elif _scene == "ajuda":
			forja.nav = {"grafo": "base:grafo.campo"}
			path = "res://scenes/editor_grafo.tscn"
		elif _scene in ["universo", "universo_regiao"]:
			var us := UniverseSession.open(forja.registry, "base:universo.exemplos", "user://forja/universos")
			if us.instances().is_empty():
				us.add_instance("base:entidade.aprendiz", "ruinas_kael", Vector3(2, 0, 3))
				us.add_instance("base:entidade.jhon_black", "ruinas_kael", Vector3(-3, 0, 2))
				us.add_instance("base:entidade.cacador_rubro", "ruinas_kael", Vector3(-10, 0, -6), 1)
				us.add_instance("base:entidade.cacadora_cinza", "ruinas_kael", Vector3(10, 0, -6), 2)
				us.place_item("base:item.coracao_kael", "ruinas_kael", Vector3(0, 0, -14))
				us.place_item("base:item.lamina_faminta", "ruinas_kael", Vector3(4, 0, 6))
				us.add_instance("base:entidade.vilg_bronze", "varn", Vector3(0, 0, 0), 1)
				us.loaded_region = "varn"
				us.advance(24.0 * 30, 5)
				us.save()
			if not OS.get_environment("FORJA_AVANCAR_DIAS").is_empty():
				us.advance(24.0 * float(OS.get_environment("FORJA_AVANCAR_DIAS")), 7)
				us.save()
				print("organizações: ", Organizations.all(us.state.data).values().map(func(o: Dictionary) -> String: return "%s (%d)" % [o.nome, Organizations.member_count(o)]))
			if OS.get_environment("FORJA_VIAGEM") == "1" and us.travelers().is_empty():
				var who := us.instances_in("ruinas_kael")
				if not who.is_empty():
					print("viagem: ", us.start_travel(str(who[0]), "geleira_ossa", "captura"))
					us.advance(0.4, 9)
					us.save()
			if _scene == "universo":
				var st: Dictionary = forja.get("settings")
				st.universo_principal = "base:universo.exemplos"     # a captura mostra o universo de exemplos
				path = "res://scenes/universo.tscn"
			else:
				var tid := ""
				for iid in us.instances():
					if str(us.instances()[iid].def_id) == "base:entidade.aprendiz":
						tid = iid
				forja.nav = {"universo": {"id": "base:universo.exemplos", "regiao": "ruinas_kael", "controlar": tid}}
				path = "res://scenes/arena.tscn"
		elif _scene == "nova_historia":
			forja.call("tutorial_stop")
			forja.settings["universo_principal"] = "base:universo.exemplos"
			forja.nav = {"historia": OS.get_environment("FORJA_HIST"), "etapa": OS.get_environment("FORJA_ETAPA")} if not OS.get_environment("FORJA_HIST").is_empty() else {}
			path = "res://scenes/nova_historia.tscn"
		elif _scene in ["historia_roteiro", "historia_roteiro2", "historia_roteiro3", "historia_roteiro4"]:
			# Etapa 3: o caminho inteiro pela TELA, apertando os botões de verdade (ver _roteiro_historia).
			forja.call("tutorial_stop")
			forja.settings["universo_principal"] = "base:universo.exemplos"
			UniverseWorld.ensure_planet("base:universo.exemplos")
			forja.nav = {}
			path = "res://scenes/nova_historia.tscn"
		elif _scene == "historia_viver":
			# Nova história de ponta a ponta: cria a história, monta o acontecimento e vive em Varn.
			forja.call("tutorial_stop")
			var hu := "base:universo.exemplos"
			UniverseWorld.ensure_planet(hu)
			var hs := UniverseSession.open(forja.registry, hu)
			var hh := StoryPath.create(hs, "Jhon Black enfrenta Vilg Bronze no centro de Varn para proteger a cidade")
			hh.heroi = "base:entidade.jhon_black"
			hh.vilao = "base:entidade.vilg_bronze"
			hh.regiao = "varn"
			hh.tipo = "chegada"
			StoryPath.save_event(forja.registry, hh, StoryPath.build_event(hh, forja.registry.get_def(hh.heroi), forja.registry.get_def(hh.vilao), "Varn"))
			var hr := StoryPath.prepare_play(hs, hh)
			print("história: ", hh.id, " ", hr)
			forja.nav = {"mundo": hr.nav, "captura": true}
			path = "res://scenes/arena.tscn"
		elif _scene.begins_with("meu_universo"):
			# Meu Universo: o universo de exemplos no planeta, você como uma instância (de Varn).
			forja.call("tutorial_stop")
			var muid := "base:universo.exemplos"
			print("planeta: ", UniverseWorld.ensure_planet(muid))
			# Capturas do modo criador começam do mundo limpo: sem travas, águas, grade ou pintura de antes.
			if not OS.get_environment("FORJA_CRIADOR_PINCEL").is_empty():
				var cws := WorldStore.open(muid)
				cws.meta.erase("travas")
				cws.meta.erase("aguas")
				cws.meta.erase("estradas")
				cws.meta.erase("construcoes")
				cws.meta.erase("cidades_criador")
				cws.meta.erase("climas_lugar")
				for bsuf in ["", ".bak1", ".bak2", ".bak3"]:            # as cópias de segurança também (senão o arquivo volta)
					DirAccess.remove_absolute(ProjectSettings.globalize_path(cws.dir.path_join(WorldBuilds.ARQUIVO + bsuf)))
				var keep := []
				for ck in cws.meta.get("chunks_alterados", []):
					var cpath := cws.dir.path_join("chunks").path_join("%d.json" % int(str(ck)))
					var crd := AtomicFile.read_json(cpath)
					if crd.ok and crd.data is Dictionary:
						(crd.data as Dictionary).erase("grade")
						(crd.data as Dictionary).erase("pintura")
						if not (crd.data.get("terreno", []) as Array).is_empty():
							AtomicFile.write_json(cpath, crd.data)
							keep.append(ck)
						else:
							DirAccess.remove_absolute(ProjectSettings.globalize_path(cpath))
				cws.meta.chunks_alterados = keep
				cws.save_meta()
			# FORJA_MUNDO_PERFIL=<id do perfil inicial> troca o perfil do mundo ("padrao" volta ao de sempre).
			if not OS.get_environment("FORJA_MUNDO_PERFIL").is_empty():
				print("perfil do mundo: ", WorldStore.open(muid).set_profile(WorldProfile.preset(OS.get_environment("FORJA_MUNDO_PERFIL"))))
			var mus := UniverseSession.open(forja.registry, muid)
			var miid := mus.player_iid()
			if miid.is_empty():
				for x in mus.instances_in("varn"):
					if "heroi" in mus.instances()[x].get("def", {}).get("tags", []):
						miid = str(x)
						break
				if miid.is_empty():
					miid = mus.add_instance("base:entidade.jhon_black", "varn")
				mus.set_player(miid)
				mus.save()
			# FORJA_POVOAR=<n>: gente comum em Varn (uma vez) para o drama ter com quem acontecer.
			if not OS.get_environment("FORJA_POVOAR").is_empty() and not mus.state.data.has("captura_povoada"):
				print("povoar: ", SocialWeb.populate(mus, "varn", int(OS.get_environment("FORJA_POVOAR")), 5).ok)
				mus.state.data.captura_povoada = true
				mus.save()
			print("você: ", mus.instances()[miid].get("def", {}).get("nome", "?"), " ", miid)
			forja.nav = {"mundo": {"universo": muid, "inst": miid}, "captura": true}
			# FORJA_CRIADOR=1: entra como o criador sem corpo (Etapa 2), olhando Varn.
			if OS.get_environment("FORJA_CRIADOR") == "1":
				var prec: Dictionary = mus.instances()[miid]
				prec.controle = "ia"
				if str(prec.get("regiao", "")).is_empty():
					prec.regiao = "varn"
					prec.pos = [3.0, 0.0, 3.0]
					prec.erase("mundo")
				mus.state.data.ultimo_encarnado = miid
				mus.state.data.olhar = {"dir": mus.region_planet("varn").dir}
				mus.set_player("")
				mus.save()
				forja.nav = {"mundo": {"universo": muid, "inst": "", "criador": true, "olhar_novo": true}, "captura": true}
			# FORJA_FIO=1: pela mão invisível, larga um artefato em Kael e espalha um rumor de traição em Varn (uma vez).
			if OS.get_environment("FORJA_FIO") == "1" and not mus.state.data.has("captura_fio"):
				var hand = mus.social().hand
				print("mão: ", hand.place_item("base:item.cajado_chamas", "ruinas_kael"))
				mus.state.data.captura_fio = true
				mus.save()
			# FORJA_E7=painel|ninho|tita (Etapa 7, uma vez): um povo novo (Pedrenses) em Varn, ódio antigo com os
			# humanos, um covil de lobos-cinza perto de Varn e um titã dormindo sob as Ruínas de Kael.
			# ninho: você entra como alguém do povo novo. tita: o titã já acorda em Varn.
			var e7 := OS.get_environment("FORJA_E7")
			if not e7.is_empty() and not mus.state.data.has("captura_e7"):
				var spd := Species.blank("Pedrense", "civilizada", "humanoide")
				spd.plural = "pedrenses"
				spd.tamanho = {"altura": [2.0, 2.3], "largura": 1.3}
				spd.vida = {"maxima": 200, "maturidade": 16}
				spd.cores = {"pele": ["#7a8a9a", "#6a7a8a"], "detalhe": ["#d8d4c8"], "olhos": ["#3ad8ff"]}
				spd.cultura = {"nomes": {"inicio": ["Gru", "Bol", "Tar"], "meio": ["mo", "da"], "fim": ["rok", "dum"]}, "arquitetura": "pedra", "valores": ["paciência"]}
				spd.origem = "teste"
				var spr: Dictionary = forja.registry.save_def(spd)
				var pp := SocialWeb.populate(mus, "varn", 6, 71, true, str(spr.def.id))
				print("e7 povo: ", pp.ok, " ", (pp.get("instancias", []) as Array).size())
				var swe := mus.social()
				swe.set_species_relation(Species.HUMANO, str(spr.def.id), "odio")
				swe.set_rule("titas", "nunca")
				print("e7 ninho: ", swe.hand.place_nest("base:especie.lobo_cinza", "varn", 5))
				var bt := swe.hand.bury_titan("varn" if e7 == "tita" else "ruinas_kael", {"altura": 45.0})
				print("e7 titã: ", bt)
				if e7 == "tita":
					print("e7 despertar: ", swe.hand.awaken_titan(str(bt.id)))
				if e7 == "ninho":
					swe.begin_now()
					for x in pp.instancias:
						if swe.adult(str(x)):
							miid = str(x)
					swe.end_now()
					mus.release_instance(mus.player_iid())
					mus.set_player(miid)
					forja.nav = {"mundo": {"universo": muid, "inst": miid}, "captura": true}
					print("e7 você agora: ", mus.instances()[miid].get("def", {}).get("nome", "?"))
				mus.state.data.captura_e7 = true
				mus.save()
			# FORJA_DRAMA=<dias>: passa esse tempo antes de entrar (para haver manchetes e fios).
			if not OS.get_environment("FORJA_DRAMA").is_empty() and not mus.state.data.has("captura_drama"):
				mus.advance(float(OS.get_environment("FORJA_DRAMA")) * 24.0, 77)
				mus.state.data.captura_drama = true
				mus.save()
			path = "res://scenes/arena.tscn"
		elif _scene.begins_with("mundo"):
			forja.call("tutorial_stop")
			var sd := int(_scene.split(":")[1]) if _scene.contains(":") else 2026
			var uni_id := "base:universo.exemplos" if _scene.begins_with("mundo_viagem") else "teste:captura_mundo_%d" % sd
			var fmt := "plano"
			if _scene.begins_with("mundoplaneta"):
				uni_id = "teste:captura_planeta_%d" % sd
				fmt = "planeta"
			if _scene.begins_with("mundoplaneta_viagem"):
				uni_id = _travel_universe(forja.registry, sd)
			forja.nav = {"mundo": {"universo": uni_id, "jogador": "base:entidade.jhon_black", "seed": sd, "tamanho": "epico", "formato": fmt}, "captura": true}
			path = "res://scenes/arena.tscn"
		elif _scene.begins_with("gerador"):
			forja.call("tutorial_stop")
			forja.nav = {}
			path = "res://scenes/gerador_personagens.tscn"
		elif _scene in ["universo_vazio", "universo_novo"]:
			# Anexo 04.1: universo seu, vazio, sem herói de exemplo.
			var uid := ""
			for u in forja.registry.list("universo"):
				if str(u.nome) == "Terra de Arn":
					uid = str(u.id)
			if uid.is_empty():
				uid = str(UniverseSession.create_empty(forja.registry, "Terra de Arn", "base:universo.exemplos", "Vila de Arn", "bosque").id)
			forja.settings["universo_principal"] = uid
			forja.call("tutorial_stop")
			path = "res://scenes/universo.tscn"
		elif _scene.begins_with("evolucao"):
			forja.nav = {"entidade": "base:entidade." + (_scene.split(":")[1] if _scene.contains(":") else "aprendiz")}
			path = "res://scenes/oficina_evolucao.tscn"
		elif _scene.begins_with("oficina"):
			forja.nav = {"item": "base:item." + (_scene.split(":")[1] if _scene.contains(":") else "cajado_chamas")}
			path = "res://scenes/oficina_objetos.tscn"
		elif _scene == "regras_universo":
			path = "res://scenes/regras_universo.tscn"
		elif _scene == "forja_eventos":
			path = "res://scenes/forja_eventos.tscn"
		elif _scene == "forja_especies":
			# FORJA_ESPECIE=id (padrão: lobo-cinza); FORJA_MODO=avancado abre o modo avançado.
			forja.nav = {"especie": OS.get_environment("FORJA_ESPECIE") if not OS.get_environment("FORJA_ESPECIE").is_empty() else "base:especie.lobo_cinza"}
			if not OS.get_environment("FORJA_NOVA").is_empty():
				forja.nav["nova"] = OS.get_environment("FORJA_NOVA")
			forja.settings["modo_edicao"] = "avancado" if OS.get_environment("FORJA_MODO") == "avancado" else "simples"
			path = "res://scenes/forja_especies.tscn"
		elif _scene == "forja_materiais":
			# FORJA_MATERIAL=id (padrão: aço); FORJA_MODO=avancado|especialista; FORJA_BANCADA="bater,bater,queimar" aplica na amostra.
			forja.nav = {"material": OS.get_environment("FORJA_MATERIAL") if not OS.get_environment("FORJA_MATERIAL").is_empty() else "base:material.aco"}
			forja.settings["modo_edicao"] = OS.get_environment("FORJA_MODO") if OS.get_environment("FORJA_MODO") in ["avancado", "especialista"] else "simples"
			path = "res://scenes/forja_materiais.tscn"
		elif _scene == "forja_mundos":
			# FORJA_PERFIL=id do perfil inicial; FORJA_MODO=avancado|especialista; FORJA_VISTA=biomas|construcoes|vegetacao|regioes; FORJA_AMOSTRA_N=n
			forja.settings["modo_edicao"] = OS.get_environment("FORJA_MODO") if OS.get_environment("FORJA_MODO") in ["avancado", "especialista"] else "simples"
			path = "res://scenes/forja_mundos.tscn"
		elif _scene == "forja_personagem":
			# FORJA_ENTIDADE=id e FORJA_ABA=traje|cabelo|… escolhem o que a Forja abre.
			if not OS.get_environment("FORJA_ENTIDADE").is_empty():
				forja.nav = {"entidade": OS.get_environment("FORJA_ENTIDADE")}
			path = "res://scenes/forja_personagem.tscn"
		elif _scene == "forja_poderes":
			path = "res://scenes/forja_poderes.tscn"
		change_scene_to_file(path)
		return false
	_t += delta
	# FORJA_HEROI=espada|voo|costas|lado|golpe (laboratório): põe uma espada na mão, levanta voo, ou vira a câmera,
	# para conferir o corpo novo dos personagens.
	if _scene == "arena_lab" and OS.get_environment("FORJA_MATERIAL_BATER") == "1" and _t > 1.5 and current_scene != null and not current_scene.has_meta("pmat"):
		current_scene.set_meta("pmat", true)
		var mw: SimWorld = current_scene.get("world")
		var mp: EntityState = current_scene.get("controlled")
		if mw != null:
			for uid in mw.items.items:
				var mit: ItemInstance = mw.items.items[uid]
				if "amostra" in (mit.def.get("tags", []) as Array):
					mw.items.material_hit(mit, "impacto", 700.0)
					mw.items.material_hit(mit, "vibracao", 250.0)
					print("amostra ", mit.nome(), " -> ", Materials.state_of(mit.props) if mit.props != null else {}, " ", mit.estado)
			var mrig = current_scene.get("rig")
			if mrig != null and mp != null:
				mrig.set("distance", 4.2)
				mrig.set("pitch", -0.5)
	if _scene == "arena_lab" and not OS.get_environment("FORJA_HEROI").is_empty() and _t > 1.5 and current_scene != null:
		var hw: SimWorld = current_scene.get("world")
		var hp: EntityState = current_scene.get("controlled")
		var hrig = current_scene.get("rig")
		var modo := OS.get_environment("FORJA_HEROI")
		if hw != null and hp != null:
			if not current_scene.has_meta("pheroi"):
				current_scene.set_meta("pheroi", true)
				for other in hw.entities:
					if other != hp and other.controller == "ia":
						other.controller = "nenhum"
				if modo in ["espada", "golpe"]:
					var sw_it := hw.items.create("base:item.espada_simples", hp.position + Vector3(0.3, 0, 0))
					print("espada: '", hw.items.pick_up(hp, sw_it), "'")
				if modo == "armadura":
					var ar_it := hw.items.create("base:item.armadura_vilg", hp.position + Vector3(0.3, 0, 0))
					print("armadura: '", hw.items.pick_up(hp, ar_it), "' equipar: '", hw.items.equip(hp, ar_it), "'")
				if modo == "voo":
					hp.props.define("voo", {"tipo": "float", "base": 1.0})
					hp.intent.fly_toggle = true
			if hrig != null:
				hrig.set("distance", 3.2)
				hrig.set("pitch", -0.08)
				var base_yaw := atan2(-hp.facing.x, -hp.facing.z)
				hrig.set("yaw", base_yaw + {"costas": 0.0, "lado": PI * 0.5, "frente": PI, "espada": PI * 0.8, "golpe": PI * 0.75, "voo": PI * 0.6, "armadura": PI * 0.85}.get(modo, PI))
			if modo == "golpe" and fmod(_t, 0.5) < 0.05:
				hp.intent.primary_pressed = true
			if modo == "voo":
				hp.intent.jump_held = _t < 3.0
				hp.intent.move = Vector2(0, 1)
	if _scene == "forja_materiais" and not OS.get_environment("FORJA_BANCADA").is_empty() and _t > 0.6 and current_scene != null and not current_scene.has_meta("pbanc"):
		current_scene.set_meta("pbanc", true)
		if not OS.get_environment("FORJA_AMOSTRA").is_empty():
			current_scene.set("sample", OS.get_environment("FORJA_AMOSTRA"))
			current_scene.call("reset_bench")
		for a in OS.get_environment("FORJA_BANCADA").split(","):
			current_scene.call("bench", a.strip_edges())
	# FORJA_IR_LUGAR=vila|aldeia|cidade: vai para perto (FORJA_LUGAR_LADO m, padrão 500) do lugar desse tipo mais perto.
	if _scene.begins_with("meu_universo") and not OS.get_environment("FORJA_IR_LUGAR").is_empty() and _t > 4.0 and current_scene != null and current_scene.get("planet_mode") != null and not has_meta("plugar"):
		set_meta("plugar", true)
		var lpm: Node = current_scene.get("planet_mode")
		var lter: PlanetTerrain = lpm.get("terrain")
		var lfr: LocalFrame = lpm.get("frame")
		var lpe: EntityState = current_scene.get("controlled")
		var lpl := PlanetPlaces.new(lter)
		var lst: WorldStore = lpm.get("store")
		lpl.set_fixed(lst.meta.get("regioes_planeta", {}))
		var lfd := PlanetMath.normalized(lfr.to_global(lpe.position))
		for lp in lpl.near(lfd, 30000.0, 4000):
			if str(lp.tipo) == OS.get_environment("FORJA_IR_LUGAR"):
				var lado := float(OS.get_environment("FORJA_LUGAR_LADO")) if OS.get_environment("FORJA_LUGAR_LADO").is_valid_float() else 500.0
				var lcf := LocalFrame.at_global(lter.spec, PlanetMath.of(lp.dir))
				print("lugar: ", lp.nome, " ", lpm.call("go_dir", PlanetMath.normalized(lcf.to_global(Vector3(0, 0, lado))), str(lp.nome), false))
				break
	if _scene.begins_with("meu_universo") and not OS.get_environment("FORJA_IR_PONTO").is_empty() and _t > 4.0 and current_scene != null and current_scene.get("planet_mode") != null and not has_meta("pponto"):
		set_meta("pponto", true)
		var ppm: Node = current_scene.get("planet_mode")
		var ppv: PointsView = ppm.get("points_view")
		var ppe: EntityState = current_scene.get("controlled")
		var pfr: LocalFrame = ppm.get("frame")
		if ppv != null and ppv.points != null and ppe != null:
			var pfd := PlanetMath.normalized(pfr.to_global(ppe.position))
			var want := OS.get_environment("FORJA_IR_PONTO")
			for pp in ppv.points.near(pfd, 30000.0 if want in ["grande", "extraordinario"] else 6000.0, [], 60000):
				if str(pp.tipo) == want or str(pp.escala) == want:
					var back := float(pp.raio) * 1.3 + 8.0
					var pcf := LocalFrame.at_global(ppv.terrain.spec, PlanetMath.of(pp.dir))
					var off := OS.get_environment("FORJA_PONTO_LADO")
					var ang := deg_to_rad(float(off)) if off.is_valid_float() else 0.0
					print("ponto: ", pp.rotulo, "; raio ", pp.raio, " ", ppm.call("go_dir", PlanetMath.normalized(pcf.to_global(Vector3(sin(ang), 0.0, cos(ang)) * back)), str(pp.rotulo), false))
					break
	# Com o modo criador na captura, o painel de manchetes que abre sozinho fica fechado.
	if _scene.begins_with("meu_universo") and not OS.get_environment("FORJA_CRIADOR_PINCEL").is_empty() and _t > 4.0 and current_scene != null:
		for upn in root.find_children("*", "UniversePanel", true, false):
			upn.call("close")
		if current_scene.get("_headlines_wait") != null:
			current_scene.set("_headlines_wait", -1.0)
	# FORJA_CRIADOR_PINCEL="levantar:6,cavar:3": liga o modo criador e dá as pinceladas 30 m à frente (FORJA_CRIADOR_RAIO, _FORCA).
	if _scene.begins_with("meu_universo") and not OS.get_environment("FORJA_CRIADOR_PINCEL").is_empty() and _t > 5.0 and current_scene != null and current_scene.get("planet_mode") != null and not has_meta("pcriador"):
		set_meta("pcriador", true)
		var cpm: Node = current_scene.get("planet_mode")
		var cpe: EntityState = current_scene.get("controlled")
		var ccr: Node = cpm.get("creator")
		for pn in root.find_children("*", "", true, false):
			if pn.has_method("close") and pn.has_signal("shortcut"):
				pn.call("close")             # o painel de novidades abre sozinho; fecha para ver o mundo
		if ccr != null and cpe != null:
			cpm.call("toggle_creator", cpe)
			if not OS.get_environment("FORJA_CRIADOR_RAIO").is_empty():
				ccr.set("radius", float(OS.get_environment("FORJA_CRIADOR_RAIO")))
			if not OS.get_environment("FORJA_CRIADOR_FORCA").is_empty():
				ccr.set("force", float(OS.get_environment("FORJA_CRIADOR_FORCA")))
			var cfr: LocalFrame = cpm.get("frame")
			var cfw: Vector3 = -Vector3(sin(cpe.yaw), 0.0, cos(cpe.yaw)) if "yaw" in cpe else Vector3(0, 0, -1)
			var cdir := PlanetMath.normalized(cfr.to_global(cpe.position + cfw * 34.0))
			for step in OS.get_environment("FORJA_CRIADOR_PINCEL").split(","):
				var kv := step.split(":")
				# Construção: planta=<id>[:giro], peca=<tipo>[:giro], linha=<tipo>:<metros>, area=<tipo>:<metros>
				if kv[0].begins_with("planta=") or kv[0].begins_with("peca=") or kv[0].begins_with("linha=") or kv[0].begins_with("area="):
					var bter: PlanetTerrain = cpm.get("terrain")
					var bspec: PlanetSpec = bter.spec
					var bdir := cdir
					if kv.size() > 2:
						var blat := Vector3(cfw.z, 0.0, -cfw.x) * (float(kv[3]) if kv.size() > 3 else 0.0)
						bdir = PlanetMath.normalized(cfr.to_global(cpe.position + cfw * float(kv[2]) + blat))
					var bstart := {"cf": LocalFrame.at_global(bspec, bdir, bter.height_dir(bdir)), "pos": Vector3.ZERO, "obra": "", "dir": bdir}
					var what := kv[0].split("=")[1]
					# Peça solta perto de uma obra entra nela (como no jogo, pela mira).
					var bnear: Dictionary = (cpm.get("store") as WorldStore).builds().obra_near(bdir)
					if not kv[0].begins_with("planta=") and not bnear.is_empty():
						var bcf: LocalFrame = (cpm.get("store") as WorldStore).builds().frame_of(bnear)
						bstart = {"cf": bcf, "pos": bcf.to_local(PlanetMath.scale(bdir, bspec.radius() + bter.height_dir(bdir))), "obra": str(bnear.id), "dir": bdir}
						var bp0: Vector3 = bstart.pos
						bstart.pos = Vector3(snappedf(bp0.x, 0.25), snappedf(bp0.y, 0.1), snappedf(bp0.z, 0.25))
					ccr.call("set_toolset", "construir")
					var bend := Vector3.ZERO
					if kv[0].begins_with("planta="):
						ccr.set("b_planta", what)
						ccr.set("b_giro", float(kv[1]) if kv.size() > 1 else 0.0)
					else:
						ccr.set("b_planta", "")
						var order: Array = ccr.get("PECAS_ORDEM")
						var mov: Array = WorldBuilds.furniture_ids()
						ccr.set("b_page", 1 if mov.has(what) else 0)
						if mov.has(what) and not str(bstart.obra).is_empty() and kv.size() > 4 and kv[4] == "piso":
							bstart.pos = (bstart.pos as Vector3) + Vector3(0, 0.2, 0)      # em cima do piso
						ccr.set("b_piece", mov.find(what) if mov.has(what) else maxi(order.find(what), 0))
						if kv[0].begins_with("peca="):
							ccr.set("b_giro", float(kv[1]) if kv.size() > 1 else 0.0)
						elif kv[0].begins_with("area="):
							# área quadrada centrada no ponto
							bstart.pos = (bstart.pos as Vector3) - Vector3(float(kv[1]), 0.0, float(kv[1])) * 0.5
							bend = Vector3(float(kv[1]), 0.0, float(kv[1]))
						else:
							bend = Vector3(float(kv[1]), 0.0, 0.0)
					print("construiu: ", ccr.call("place_from", bstart, (bstart.pos as Vector3) + bend, kv[0].begins_with("area=")), " peças")
					continue
				if kv[0] == "olhar":
					continue
				# cidade=<tamanho>:<estilo>:<raio>:<distância> — contorno em L em volta do ponto, como se
				# arrastado no modo cidade (CN-06); o gerador de cidades preenche.
				if kv[0].begins_with("cidade="):
					var ctam := kv[0].split("=")[1]
					var cr_m := float(kv[2]) if kv.size() > 2 else 200.0
					var cctr := cpe.position + cfw * (float(kv[3]) if kv.size() > 3 else cr_m + 40.0)
					var cside := Vector3(cfw.z, 0.0, -cfw.x)
					var cpath := []
					for cv in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 0.1), Vector2(0.1, 0.1), Vector2(0.1, 1), Vector2(-1, 1)]:
						cpath.append(PlanetMath.to_array(PlanetMath.normalized(cfr.to_global(cctr + cside * cv.x * cr_m + cfw * cv.y * cr_m))))
					ccr.call("set_toolset", "construir")
					ccr.set("city_mode", true)
					ccr.set("c_tam", maxi((ccr.call("_city_sizes") as Array).find(ctam), 0))
					ccr.set("c_est", maxi((ccr.call("_city_styles") as Array).find(kv[1] if kv.size() > 1 else "pedra"), 0))
					ccr.set("_path", cpath)
					var cpl: Dictionary = ccr.call("finish_city")
					if cpl.has("dir"):
						var cl := cfr.to_local(PlanetMath.scale(PlanetMath.of(cpl.dir), (cpm.get("terrain") as PlanetTerrain).spec.radius()))
						print("cidade: ", cpl.nome, " a %.0f m de você (meio do contorno), raio %.0f m" % [Vector2(cl.x - cpe.position.x, cl.z - cpe.position.z).length(), float(cpl.raio)])
					else:
						print("cidade: ", cpl)
					continue
				# modelo=<distância>:<lado> — exporta um modelo de exemplo (um obelisco de formas simples) para
				# a pasta de modelos do jogador, importa (como a tecla I) e põe como peça (CN-08).
				if kv[0].begins_with("modelo="):
					var mfolder := str(WorldBuilds.cfg().get("modelos", {}).get("pasta", "user://forja/modelos"))
					DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(mfolder))
					var mroot := Node3D.new()
					var mparts := [[CylinderMesh.new(), Vector3(0, 0.4, 0), Color("#6a645a")], [BoxMesh.new(), Vector3(0, 3.2, 0), Color("#a8d0e0")], [SphereMesh.new(), Vector3(0, 6.6, 0), Color("#e5bb69")]]
					(mparts[0][0] as CylinderMesh).top_radius = 1.6
					(mparts[0][0] as CylinderMesh).bottom_radius = 1.8
					(mparts[0][0] as CylinderMesh).height = 0.8
					(mparts[1][0] as BoxMesh).size = Vector3(1.2, 5.0, 1.2)
					(mparts[2][0] as SphereMesh).radius = 0.9
					(mparts[2][0] as SphereMesh).height = 1.8
					for mp in mparts:
						var mmi := MeshInstance3D.new()
						mmi.mesh = mp[0]
						mmi.position = mp[1]
						var mmat := StandardMaterial3D.new()
						mmat.albedo_color = mp[2]
						mmi.material_override = mmat
						mroot.add_child(mmi)
					var mdoc := GLTFDocument.new()
					var mst := GLTFState.new()
					mdoc.append_from_scene(mroot, mst)
					mdoc.write_to_filesystem(mst, mfolder.path_join("obelisco_exemplo.glb"))
					mroot.free()
					print("modelos: ", WorldBuilds.import_models())
					var mlat := Vector3(cfw.z, 0.0, -cfw.x) * (float(kv[1]) if kv.size() > 1 else 0.0)
					var mdir := PlanetMath.normalized(cfr.to_global(cpe.position + cfw * float(kv[0].split("=")[1]) + mlat))
					var mter: PlanetTerrain = cpm.get("terrain")
					ccr.call("set_toolset", "construir")
					ccr.set("b_page", 2)
					ccr.set("b_piece", maxi((ccr.call("_page_list") as Array).find("modelo:obelisco_exemplo"), 0))
					ccr.set("b_planta", "")
					print("construiu: ", ccr.call("place_from", {"cf": LocalFrame.at_global(mter.spec, mdir, mter.height_dir(mdir)), "pos": Vector3.ZERO, "obra": "", "dir": mdir}, Vector3.ZERO, false), " peças (modelo)")
					continue
				# painel=<distância>:<lado> — abre o painel da obra perto desse ponto (CN-10), na aba pedida
				# por FORJA_PAINEL_ABA (0 simples, 1 avançado, 2 especialista).
				if kv[0].begins_with("painel="):
					var plat := Vector3(cfw.z, 0.0, -cfw.x) * (float(kv[1]) if kv.size() > 1 else 0.0)
					var pdir := PlanetMath.normalized(cfr.to_global(cpe.position + cfw * float(kv[0].split("=")[1]) + plat))
					var po: Dictionary = (cpm.get("store") as WorldStore).builds().obra_near(pdir)
					ccr.call("set_toolset", "construir")
					ccr.set("_b_last", {"obra_mira": str(po.get("id", "")), "obra": str(po.get("id", ""))})
					var pp: Node = ccr.call("open_panel")
					if pp != null and OS.get_environment("FORJA_PAINEL_ABA").is_valid_int():
						(pp.get("_tabs") as TabContainer).current_tab = int(OS.get_environment("FORJA_PAINEL_ABA"))
					continue
				# clima=<tempo>:<hora (-1 = ciclo)>:<raio> — Clima e luz no lugar onde você está (FM-07).
				if kv[0].begins_with("clima="):
					ccr.call("set_toolset", "terreno")
					ccr.set("tool", 10)
					ccr.set("c_tempo", maxi((ccr.get("TEMPO_ROT") as Array).find(kv[0].split("=")[1]), 0))
					ccr.set("c_hora", maxi((ccr.get("HORAS") as Array).find(float(kv[1]) if kv.size() > 1 else -1.0), 0))
					ccr.set("radius", float(kv[2]) if kv.size() > 2 else 300.0)
					print("clima: ", ccr.call("apply_climate_at", PlanetMath.normalized(cfr.to_global(cpe.position))))
					continue
				# explodir=<energia>:<raio>:<distância>:<lado> — uma explosão de verdade no mundo (o
				# mesmo aviso que um poder manda), para ver as construções virarem ruína.
				if kv[0].begins_with("explodir="):
					var xlat := Vector3(cfw.z, 0.0, -cfw.x) * (float(kv[3]) if kv.size() > 3 else 0.0)
					var xp := cpe.position + cfw * (float(kv[2]) if kv.size() > 2 else 20.0) + xlat
					var xw: SimWorld = cpm.get("world")
					xp.y = xw.ground_at(xp.x, xp.z) + 1.5
					xw.bus.fx.emit("explosao", xp, float(kv[1]) if kv.size() > 1 else 6.0, Color("#ff8a3a"), {"energia": float(kv[0].split("=")[1])})
					continue
				# escolher=<distância>:<lado> — Shift+Q na obra perto desse ponto (destaque amarelo).
				if kv[0].begins_with("escolher="):
					var slat := Vector3(cfw.z, 0.0, -cfw.x) * (float(kv[1]) if kv.size() > 1 else 0.0)
					var sdir := PlanetMath.normalized(cfr.to_global(cpe.position + cfw * float(kv[0].split("=")[1]) + slat))
					var so: Dictionary = (cpm.get("store") as WorldStore).builds().obra_near(sdir)
					if not so.is_empty():
						ccr.call("set_toolset", "construir")
						ccr.call("select_piece", str(so.id), 0, true)
					continue
				if kv[0].begins_with("previa="):
					# Só mira com a planta (ou peça) escolhida: a prévia transparente aparece.
					ccr.call("set_toolset", "construir")
					var pw := kv[0].split("=")[1]
					var porder: Array = ccr.get("PECAS_ORDEM")
					if porder.has(pw):
						ccr.set("b_planta", "")
						ccr.set("b_piece", porder.find(pw))
					else:
						ccr.set("b_planta", pw)
					ccr.set("b_giro", float(kv[1]) if kv.size() > 1 else 0.0)
					ccr.call("_refresh_bar")
					continue
				if kv[0] == "sem_previa":
					ccr.set("preview", false)
					continue                     # só liga o modo criador (para olhar de cima)
				if kv[0] == "travar":
					ccr.call("toggle_lock", cdir)
					continue
				if kv[0] == "lago":
					ccr.call("make_lake_at", cdir)
					continue
				if kv[0] == "estrada":
					# Uma estrada vindo de perto de você e indo em frente (atravessa o rio, se houver).
					var eside := Vector3(cfw.z, 0.0, -cfw.x)
					var ep: Array = []
					for ek in range(0, 16):
						ep.append(PlanetMath.to_array(PlanetMath.normalized(cfr.to_global(cpe.position + cfw * (8.0 + float(ek) * 8.0) + eside * 6.0))))
					ccr.set("_path", ep)
					ccr.call("finish_road", "estrada")
					continue
				if kv[0] == "rio":
					# Um rio atravessando a vista: de um lado ao outro, 40 m à frente (mais alto à esquerda).
					var rside := Vector3(cfw.z, 0.0, -cfw.x)
					var rp: Array = []
					for rk in range(-12, 13):
						rp.append(PlanetMath.to_array(PlanetMath.normalized(cfr.to_global(cpe.position + cfw * 40.0 + rside * float(rk) * 9.0))))
					ccr.set("_path", rp)
					ccr.call("finish_river")
					continue
				var tn := kv[0].split("/")
				var ctools: Array = ccr.get("TOOLS")
				for ti in ctools.size():
					if str(ctools[ti][0]) == tn[0]:
						ccr.set("tool", ti)
				if tn.size() > 1:
					var copt: Dictionary = ccr.get("option")
					copt[tn[0]] = int(tn[1])
				if not OS.get_environment("FORJA_CRIADOR_DENSIDADE").is_empty():
					ccr.set("density", float(OS.get_environment("FORJA_CRIADOR_DENSIDADE")))
				ccr.set("_stroking", true)
				for rep in int(kv[1]) if kv.size() > 1 else 1:
					ccr.call("apply_at", cdir)
				ccr.call("_end_stroke")
			var cter: PlanetTerrain = cpm.get("terrain")
			ccr.set("_hit", cfr.to_local(PlanetMath.scale(cdir, cter.spec.radius() + cter.height_dir(cdir))))
			ccr.set("_has_hit", true)
			ccr.call("_draw_ring")
			print("criador: ", (ccr.get("history") as CreatorHistory).labels(), " grades ", cter.grids.size())
			# FORJA_CRIADOR_ALTO=m: sobe e olha para baixo, para ver o que foi feito de cima.
			if not OS.get_environment("FORJA_CRIADOR_ALTO").is_empty():
				cpe.position.y += float(OS.get_environment("FORJA_CRIADOR_ALTO"))
				cpe.velocity = Vector3.ZERO
				var crig = current_scene.get("rig")
				if crig != null:
					crig.set("pitch", float(OS.get_environment("FORJA_CRIADOR_INCLINA")) if OS.get_environment("FORJA_CRIADOR_INCLINA").is_valid_float() else -0.55)
	if _scene == "forja_mundos" and _t > 0.6 and current_scene != null and not current_scene.has_meta("pmundo"):
		current_scene.set_meta("pmundo", true)
		if not OS.get_environment("FORJA_PERFIL").is_empty():
			current_scene.call("use_preset", OS.get_environment("FORJA_PERFIL"))
		if not OS.get_environment("FORJA_VISTA").is_empty():
			current_scene.set("view", OS.get_environment("FORJA_VISTA"))
		if not OS.get_environment("FORJA_AMOSTRA_N").is_empty():
			current_scene.set("sample_k", int(OS.get_environment("FORJA_AMOSTRA_N")))
		current_scene.call("_redraw_now")
		if not OS.get_environment("FORJA_QUALIDADE").is_empty():
			current_scene.call("analyze_quality")       # FORJA_QUALIDADE=1: roda a análise de qualidade
	if _scene == "forja_personagem" and not OS.get_environment("FORJA_ABA").is_empty() and _t > 0.6 and current_scene != null and not current_scene.has_meta("paba"):
		current_scene.set_meta("paba", true)
		current_scene.call("_set_tab", OS.get_environment("FORJA_ABA"))
	if _scene == "regras_universo" and _t > 0.5 and current_scene != null and not current_scene.has_meta("aberto"):
		current_scene.set_meta("aberto", true)
		current_scene.set("section", "estados")
		current_scene.set("sel_state", "resfriado")
		current_scene.call("_build")
	if _scene == "forja_eventos" and _t > 0.5 and current_scene != null and not current_scene.has_meta("aberto"):
		current_scene.set_meta("aberto", true)
		(current_scene.get("tabs") as TabContainer).current_tab = 2
	if _scene == "itens" and _t > 1.0 and current_scene != null and not current_scene.has_meta("pegou"):
		current_scene.set_meta("pegou", true)
		var w: SimWorld = current_scene.get("world")
		var me: EntityState = current_scene.get("controlled")
		var best: ItemInstance = null
		for uid in w.items.items:
			if str(w.items.items[uid].def_id).ends_with("espada_simples"):
				best = w.items.items[uid]
		if best != null:
			me.position = best.entidade.position + Vector3(0.8, 0, 0.8)
			w.items.pick_up(me, best)
	if _scene in ["inventario", "equipado"] and _t > 1.0 and current_scene != null and not current_scene.has_meta("aberto"):
		current_scene.set_meta("aberto", true)
		var wi: SimWorld = current_scene.get("world")
		var mi: EntityState = current_scene.get("controlled")
		mi.props.set_base("forca", 300.0)
		for id in ["base:item.espada_simples", "base:item.escudo_redondo", "base:item.mochila_couro", "base:item.pocao_vital", "base:item.cristal_vermelho", "base:item.armadura_vilg"]:
			var made := wi.items.create(id, mi.position + Vector3(0.4, 0, 0.4))
			wi.items.pick_up(mi, made)
			if id.ends_with("mochila_couro") or id.ends_with("armadura_vilg"):
				wi.items.equip(mi, made)
		var chest := wi.items.create("base:item.bau_madeira", mi.position + Vector3(1.0, 0, 0.0))
		var extra := wi.items.create("base:item.pocao_vital", mi.position)
		wi.items.pick_up(mi, extra)
		wi.items.store(mi, extra, chest)
		if _scene == "equipado":
			mi.facing = Vector3(0.6, 0, 0.8).normalized()
			return false
		current_scene.call("_open_inventory")
		var inv: InventoryPanel = current_scene.get("_inv_panel")
		for i in inv._rows.size():
			if not inv._rows[i].cab and str(inv._rows[i].item.def_id).ends_with("armadura_vilg"):
				inv._list.select(i)
				inv._on_select(i)
	if _scene == "canal" and _t > 1.0 and current_scene != null and not current_scene.has_meta("aberto"):
		current_scene.set_meta("aberto", true)
		var ce: EntityState = current_scene.get("controlled")
		ce.power().press_verb("condensar")
		current_scene.set("capture_mode", false)
	if _scene == "vida" and _t > 0.3 and current_scene != null and not current_scene.has_meta("aberto"):
		current_scene.set_meta("aberto", true)
		var wv: SimWorld = current_scene.get("world")
		wv.rules = ContentRegistry.deep_merge(wv.rules, {"vida": {"minutos_por_segundo": 30.0}})
	if _scene == "cronica" and _t > 0.3 and current_scene != null and not current_scene.has_meta("aberto"):
		current_scene.set_meta("aberto", true)
		var wc: SimWorld = current_scene.get("world")
		wc.rules = ContentRegistry.deep_merge(wc.rules, {"vida": {"minutos_por_segundo": 60.0}})
		for e in wc.entities:
			if e.def_id == "base:entidade.aprendiz":
				wc.evolution.advance_days(e, 40, [{"atividade": "musculacao", "horas": 2.0}, {"atividade": "descanso", "horas": 8.0}])
				wc.life.snapshot_version(e, "40 dias de treino")
				wc.life.chronicle(e, "treino", "Tavi treinou por 40 dias seguidos")
	if _scene == "cronica" and _t > 6.0 and current_scene != null and not current_scene.has_meta("cron"):
		current_scene.set_meta("cron", true)
		var wk: SimWorld = current_scene.get("world")
		var tavi: EntityState = null
		for e in wk.entities:
			if e.def_id == "base:entidade.aprendiz":
				tavi = e
		current_scene.set("paused", true)
		ChroniclePanel.open(current_scene.get("_ui_layer"), wk, tavi)
	if _scene.begins_with("evolucao") and _t > 0.6 and current_scene != null and not current_scene.has_meta("aberto"):
		current_scene.set_meta("aberto", true)
		var aba := int(OS.get_environment("FORJA_ABA")) if not OS.get_environment("FORJA_ABA").is_empty() else 0
		(current_scene.get("tabs") as TabContainer).current_tab = aba
		if aba == 3:
			current_scene.set("_horizon", "10 anos")
			current_scene.call("_simulate")
	if _scene.begins_with("oficina") and _t > 0.6 and current_scene != null and not current_scene.has_meta("aberto"):
		current_scene.set_meta("aberto", true)
		var tab := int(OS.get_environment("FORJA_ABA")) if not OS.get_environment("FORJA_ABA").is_empty() else 0
		(current_scene.get("tabs") as TabContainer).current_tab = tab
	if _scene == "ajuda" and _t > 0.8 and current_scene != null and not current_scene.has_meta("aberto"):
		current_scene.set_meta("aberto", true)
		var h: HelpCenter = HelpCenter.open(current_scene, "editor_grafo")
		h._search.text = "empurrar"
		h._run()
		h._show(h._results[0])
	if _scene == "menu_aprender" and _t > 0.5 and current_scene != null and not current_scene.has_meta("aberto"):
		current_scene.set_meta("aberto", true)
		root.get_node("Forja").call("tutorial_start", "usar_espada")
		current_scene.call("_show_section", "aprender")
	if _scene == "biblioteca" and _t > 0.5 and current_scene != null and not current_scene.has_meta("aberto"):
		current_scene.set_meta("aberto", true)
		root.get_node("Forja").call("tutorial_stop")
		current_scene.call("_show_section", "biblioteca")
	if _scene.begins_with("gerador") and _t > 0.5 and current_scene != null and current_scene.has_method("_generate") and not current_scene.has_meta("aberto"):
		current_scene.set_meta("aberto", true)
		current_scene.set("seed_value", 2026)
		if _scene.contains(":"):
			(current_scene.get("opts") as Dictionary).tipo = _scene.split(":")[1]
			(current_scene.get("opts") as Dictionary).quantidade = 4
		current_scene.call("_generate")
		if _scene == "gerador_teste":
			# A ficha com artefato (se houver) mostra o poder vindo do item.
			var shs: Array = current_scene.get("sheets")
			var pick: Dictionary = shs[0]
			for x in shs:
				if str(x.campos.origem_poder) == "artefato":
					pick = x
			current_scene.call("_test", pick)
	if _scene.begins_with("mundo") and _t > 0.4 and current_scene != null and current_scene.get("world_mode") != null and not current_scene.has_meta("aberto"):
		current_scene.set_meta("aberto", true)
		var wm: Node = current_scene.get("world_mode")   # sem tipo: o script do modo depende do autoload
		wm.call("toggle_debug")
		if OS.get_environment("FORJA_MAPA") == "1":
			wm.call("toggle_map", current_scene.get("controlled"))
		var rig: CameraRig = current_scene.get("rig")
		if OS.get_environment("FORJA_ALTO") == "1":
			rig.distance = 60.0
	if _scene.begins_with("mundoplaneta") and _t > 0.4 and current_scene != null and current_scene.get("planet_mode") != null and not current_scene.has_meta("pdbg"):
		current_scene.set_meta("pdbg", true)
		var pm: Node = current_scene.get("planet_mode")
		pm.call("toggle_debug")
		if OS.get_environment("FORJA_MAPA") == "1":
			pm.call("toggle_map", current_scene.get("controlled"))
		if OS.get_environment("FORJA_ALTO") == "1":
			(current_scene.get("rig") as CameraRig).distance = 60.0
	if _scene.begins_with("mundoplaneta") and OS.get_environment("FORJA_TELE") == "1" and _t > 1.2 and current_scene != null and not current_scene.has_meta("ptele"):
		current_scene.set_meta("ptele", true)
		var ce2: EntityState = current_scene.get("controlled")
		var wd2: SimWorld = current_scene.get("world")
		ce2.position += Vector3(1800, 0, 600)
		ce2.position.y = wd2.ground_at(ce2.position.x, ce2.position.z) + 1.0
		if ce2.body != null:
			(ce2.body as Node3D).global_position = ce2.position
	# Cidades (anexo II §47–48): FORJA_CIDADE=<altura em m> leva o jogador (voando) para o centro da
	# metrópole mais perto (ou da maior cidade), a essa altura sobre o chão.
	if _scene.begins_with("mundoplaneta") and not OS.get_environment("FORJA_CIDADE").is_empty() and _t > 1.0 and current_scene != null and not current_scene.has_meta("pcid"):
		current_scene.set_meta("pcid", true)
		var pmc: Node = current_scene.get("planet_mode")
		var ter: PlanetTerrain = pmc.get("terrain")
		var frc: LocalFrame = pmc.get("frame")
		var ce3: EntityState = current_scene.get("controlled")
		var here := PlanetMath.normalized(frc.to_global(ce3.position))
		var pp := PlanetPlaces.new(ter)
		var best := {}
		for pl in pp.near(here, 90000.0, 6000):
			if best.is_empty() or (str(pl.tipo) == "metropole" and str(best.tipo) != "metropole") or (str(best.tipo) not in ["metropole", "cidade"] and str(pl.tipo) == "cidade"):
				best = pl
			if str(best.tipo) == "metropole":
				break
		print("cidade alvo: ", best.get("nome", "?"), " ", best.get("tipo", "?"), " pop ", best.get("populacao", 0))
		if not best.is_empty():
			var alt := float(OS.get_environment("FORJA_CIDADE"))
			var gp := PlanetMath.scale(PlanetMath.of(best.dir), ter.spec.radius() + float(best.altura) + alt)
			ce3.position = frc.to_local(gp) + Vector3(18.0, 0.0, 60.0)
			ce3.velocity = Vector3.ZERO
			ce3.flying = alt > 3.0
			ce3.controller = "nenhum"
			if ce3.body != null:
				(ce3.body as Node3D).global_position = ce3.position
	# FORJA_INTERIOR=<andar>: aos 5 s, põe o jogador dentro do prédio de vários andares mais perto
	# (no andar pedido, no patamar da escada, olhando para dentro) — o interior abre sozinho.
	if _scene.begins_with("mundoplaneta") and not OS.get_environment("FORJA_INTERIOR").is_empty() and _t > 5.0 and current_scene != null and not current_scene.has_meta("pint"):
		current_scene.set_meta("pint", true)
		var pmi: Node = current_scene.get("planet_mode")
		var cei: EntityState = current_scene.get("controlled")
		var want := int(OS.get_environment("FORJA_INTERIOR"))
		var cities: Dictionary = pmi.get("_cities")
		for cid in cities:
			var cv: CityView = cities[cid].view
			var local: Vector3 = cv.transform.affine_inverse() * cei.position
			if not cv.plan.inside(local.x, local.z):
				continue
			var bestb := {}
			var bd := 1.0e9
			var tt := cv.plan.tile_of(local.x, local.z)
			for dx in [-1, 0, 1]:
				for dz in [-1, 0, 1]:
					for b in cv.plan.tile(tt + Vector2i(dx, dz)).edificios:
						if int(b.andares) <= want or InteriorPlan.make(b, cv.plan.seed_value).is_empty():
							continue
						if cv.state != null and str(cv.state.state_of(str(b.id)).get("estado", "")) != "":
							continue                         # derrubado por capturas antigas (estado salvo)
						var dd := Vector2(float(b.x) - local.x, float(b.z) - local.z).length()
						if dd < bd:
							bd = dd
							bestb = b
			if bestb.is_empty():
				continue
			var ipc := InteriorPlan.make(bestb, cv.plan.seed_value)
			# no térreo: no meio do maior cômodo, olhando ao longo da largura; em cima: no patamar da
			# escada, olhando a escada que sobe
			var big: Dictionary = ipc.pisos[want].comodos[0]
			for rm in ipc.pisos[want].comodos:
				if float(rm.rect[2]) * float(rm.rect[3]) > float(big.rect[2]) * float(big.rect[3]):
					big = rm
			var spot := Vector3(float(big.rect[0]) + float(big.rect[2]) * 0.3, 0.0, float(big.rect[1]) + float(big.rect[3]) * 0.5)
			var look := Vector3(1, 0, 0)
			if want > 0:
				var corec: Array = ipc.nucleo
				spot = Vector3(float(corec[0]) + float(corec[2]) * 0.5, 0.0, float(corec[1]) + 0.7)
				look = Vector3(0, 0, 1)
			var lp := Vector3(float(bestb.x) + spot.x, float(bestb.chao_alto) + 0.05 + want * float(ipc.andar_m) + 0.1, float(bestb.z) + spot.z)
			for k in 30:
				cv.update(lp)                            # abre o interior antes de pôr o corpo lá dentro
			cei.position = cv.transform * lp
			cei.velocity = Vector3.ZERO
			cei.flying = false
			cei.controller = "nenhum"
			var fwd: Vector3 = cv.transform.basis * look
			cei.facing = fwd
			if cei.body != null:
				(cei.body as Node3D).global_position = cei.position
			var rig = current_scene.get("rig")
			if rig != null:
				rig.set("yaw", atan2(-fwd.x, -fwd.z))
				rig.set("pitch", -0.12)
			print("interior: ", cv.plan.nome, " ", bestb.tipo, " ", bestb.id, " andares ", bestb.andares, " andar ", want, " aberto ", cv.interior_info().get("montados", "não"))
			break
	# FORJA_E7=ninho: aos 4 s, põe você ao lado do bando (a luta com o monstro). FORJA_E7=tita: olha para o titã.
	if _scene.begins_with("meu_universo") and OS.get_environment("FORJA_E7") in ["ninho", "tita"] and _t > 4.0 and current_scene != null and not current_scene.has_meta("pe7"):
		var pm7 = current_scene.get("planet_mode")
		if pm7 != null and pm7.get("uw") != null:
			var uw7: UniverseWorld = pm7.get("uw")
			var me7: EntityState = current_scene.get("controlled")
			if OS.get_environment("FORJA_E7") == "ninho":
				for nid7 in uw7._packs:
					var pk: Array = uw7._packs[nid7]
					if not pk.is_empty() and me7 != null:
						current_scene.set_meta("pe7", true)
						var b7: EntityState = pk[0]
						me7.position = b7.position + Vector3(4.5, 0.3, 0.0)
						if me7.body != null and is_instance_valid(me7.body):
							(me7.body as Node3D).global_position = me7.position
						me7.facing = (b7.position - me7.position).normalized()
						var rigb = current_scene.get("rig")
						if rigb != null:
							rigb.set("yaw", atan2(-me7.facing.x, -me7.facing.z))
							rigb.set("pitch", -0.2)
						print("e7: ao lado do bando (", pk.size(), " bichos) como ", me7.nome)
			else:
				var th7 := uw7.titan_here()
				if not th7.is_empty() and me7 != null:
					current_scene.set_meta("pe7", true)
					var t7: EntityState = th7.e
					var away := (me7.position - t7.position)
					away.y = 0.0
					me7.position = t7.position + away.normalized() * (t7.height * 1.6)
					me7.position.y = uw7.world.ground_at(me7.position.x, me7.position.z) + 0.3
					if me7.body != null and is_instance_valid(me7.body):
						(me7.body as Node3D).global_position = me7.position
					me7.facing = (t7.position - me7.position).normalized()
					var rig7 = current_scene.get("rig")
					if rig7 != null:
						rig7.set("yaw", atan2(-me7.facing.x, -me7.facing.z))
						rig7.set("pitch", 0.28)
						rig7.set("distance", 9.0)
					print("e7: diante de ", t7.nome, " (", t7.height, " m)")
	# FORJA_PAINEL=<aba>: aos 4 s, abre o painel do universo (Meu Universo) nessa aba; com
	# FORJA_PASSAR=<horas>, passa esse tempo antes (mostra "Enquanto isso").
	if _scene.begins_with("meu_universo") and not OS.get_environment("FORJA_PAINEL").is_empty() and _t > 4.0 and current_scene != null and not current_scene.has_meta("ppainel"):
		current_scene.set_meta("ppainel", true)
		var pmp = current_scene.get("planet_mode")
		if pmp != null and pmp.get("uw") != null:
			current_scene.call("_open_universe_panel")
			var up = null
			for c in (current_scene.get("_ui_layer") as Node).get_children():
				if c.has_method("_general"):
					up = c
			if up != null:
				if OS.get_environment("FORJA_CAPITULOS") == "1":
					up.set("_only_chapters", true)
				up.set("_tab", OS.get_environment("FORJA_PAINEL"))
				# FORJA_EDITAR_LUGAR=1 (aba regioes): abre o editor de lugares no lugar mais perto (FM-09).
				if OS.get_environment("FORJA_EDITAR_LUGAR") == "1":
					var rows: Array = (pmp.get("uw") as Object).call("region_rows", pmp.call("focus_pos"))
					if not rows.is_empty():
						up.set("_edit_rid", str(rows[0].id))
				# FORJA_REL=1 (aba gente): abre as Relações de quem tem mais laços; FORJA_REL=sem: sem o olhar de criador.
				if not OS.get_environment("FORJA_REL").is_empty():
					var swr = pmp.get("session").social()
					var best_i := ""
					var best_n := -1
					for iid in pmp.get("session").instances():
						var rp: Dictionary = swr.relations_report(str(iid), true)
						var n: int = (rp.sente as Array).size() + (rp.acredita as Array).size() * 2 + (rp.sabe as Array).size()
						if n > best_n:
							best_n = n
							best_i = str(iid)
					up.set("_rel_iid", best_i)
					up.set("_rel_truth", OS.get_environment("FORJA_REL") != "sem")
					print("relações de: ", swr.nome(best_i), " (", best_n, ")")
				if not OS.get_environment("FORJA_PASSAR").is_empty():
					up.call("_advance", float(OS.get_environment("FORJA_PASSAR")))
				up.call("_build")
	# FORJA_MAPA=1 no Meu Universo: aos 4 s abre o mapa e escolhe o segundo destino (com a viagem calculada).
	if _scene.begins_with("meu_universo") and OS.get_environment("FORJA_MAPA") == "1" and _t > 4.0 and current_scene != null and not current_scene.has_meta("pmapa"):
		current_scene.set_meta("pmapa", true)
		var pmm = current_scene.get("planet_mode")
		# FORJA_LIGAR=1: liga o primeiro lugar do universo aos outros (FM-09) antes de abrir o mapa.
		if OS.get_environment("FORJA_LIGAR") == "1" and pmm != null and pmm.get("session") != null:
			var lus: UniverseSession = pmm.get("session")
			var lrs := lus.regions()
			if lrs.size() > 1:
				print("ligar: ", lus.edit_place(str(lrs[0].id), {"ligacoes": lrs.slice(1, 4).map(func(x: Dictionary) -> String: return str(x.id))}))
		if pmm != null and pmm.get("uw") != null:
			pmm.call("toggle_map", current_scene.get("controlled"))
			var tg: Array = pmm.get("_map_targets")
			if tg.size() > 1:
				pmm.call("_map_select", tg[1])
			# FORJA_MAPA_ALT=<km>: a câmera do mapa nessa altura (para ver lugares longe).
			if OS.get_environment("FORJA_MAPA_ALT").is_valid_float():
				pmm.set("_map_alt", float(OS.get_environment("FORJA_MAPA_ALT")) * 1000.0)
				pmm.set("_map_t", 99.0)
	# FORJA_MAPA=1: aos 7 s, clica no globo em cima de cada destino e confere qual foi escolhido.
	# FORJA_MAPA=regiao: abre o mapa e escolhe a primeira região com gente (mostra "Encarnar alguém de…").
	if _scene.begins_with("meu_universo") and OS.get_environment("FORJA_MAPA") == "regiao" and _t > 4.0 and current_scene != null and not current_scene.has_meta("pmapar"):
		current_scene.set_meta("pmapar", true)
		var pmr = current_scene.get("planet_mode")
		pmr.call("toggle_map", current_scene.get("controlled"))
		for t in (pmr.get("_map_targets") as Array):
			if str(t.tipo) == "regiao" and not (pmr.call("map_people", str(t.rid)) as Array).is_empty():
				pmr.call("_map_select", t)
				print("mapa: ", t.nome, " → encarnáveis: ", (pmr.call("map_people", str(t.rid)) as Array).map(func(r: Dictionary) -> String: return str(r.nome)))
				break
	if _scene.begins_with("meu_universo") and OS.get_environment("FORJA_MAPA") == "1" and _t > 7.0 and current_scene != null and not current_scene.has_meta("pclique"):
		current_scene.set_meta("pclique", true)
		var pmc = current_scene.get("planet_mode")
		if pmc != null and pmc.get("_map_cam") != null:
			var cam3: Camera3D = pmc.get("_map_cam")
			var ok_clicks := 0
			var tried := 0
			for t in (pmc.get("_map_targets") as Array):
				var gp: Vector3 = pmc.call("_globe_point", t.dir, pmc.call("_lift", 0.03))
				if cam3.is_position_behind(gp):
					continue
				var sp := cam3.unproject_position(gp)
				if sp.x < 0 or sp.y < 0 or sp.x > 540 or sp.y > 400:
					continue
				tried += 1
				var evc := InputEventMouseButton.new()
				evc.button_index = MOUSE_BUTTON_LEFT
				evc.pressed = true
				evc.position = sp
				pmc.call("_on_map_input", evc)
				if str((pmc.get("_map_pick") as Dictionary).get("nome", "")) == str(t.nome):
					ok_clicks += 1
			print("clique no globo: %d de %d destinos visíveis escolhidos pelo clique" % [ok_clicks, tried])
	# FORJA_F9=1 no Meu Universo: aos 4 s aperta F9 e F8 (não podem carregar instante nem reiniciar).
	if _scene.begins_with("meu_universo") and OS.get_environment("FORJA_F9") == "1" and _t > 4.0 and current_scene != null and not current_scene.has_meta("pf9"):
		current_scene.set_meta("pf9", true)
		var wd9: SimWorld = current_scene.get("world")
		var n0 := wd9.entities.size()
		var c0 = current_scene.get("controlled")
		for act in ["carregar_rapido", "reiniciar"]:
			var ea := InputEventAction.new()
			ea.action = act
			ea.pressed = true
			current_scene.call("_unhandled_input", ea)
		print("F9/F8 no Meu Universo: entidades %d → %d, mesmo corpo: %s, mesma cena: %s" % [n0, wd9.entities.size(), current_scene.get("controlled") == c0, is_instance_valid(current_scene)])
	# FORJA_DESCANSO=1: aos 4 s abre o "descansar" (B).
	if _scene.begins_with("meu_universo") and OS.get_environment("FORJA_DESCANSO") == "1" and _t > 4.0 and current_scene != null and not current_scene.has_meta("pdesc"):
		current_scene.set_meta("pdesc", true)
		current_scene.call("_open_rest")
	# FORJA_E4=conversa|recrutar|prometer (Etapa 4): aos 4 s chega perto de alguém e conversa pela tela
	# de verdade (tecla F → painel → botões).
	var etapa4 := OS.get_environment("FORJA_E4")
	if _scene.begins_with("meu_universo") and not etapa4.is_empty() and _t > 4.0 and current_scene != null and current_scene.get("planet_mode") != null and not has_meta("pe4"):
		set_meta("pe4", true)
		var pm4 = current_scene.get("planet_mode")
		var uw4 = pm4.get("uw")
		var me4: EntityState = current_scene.get("controlled")
		var near4: Array = pm4.nearest_person(me4.position, 400.0)
		if near4.is_empty():
			print("conversa: ninguém perto")
		else:
			var tg4: EntityState = uw4.live_entity(str(near4[0]))
			me4.position = tg4.position + Vector3(2.5, 0.3, 0.0)
			if me4.body != null:
				(me4.body as Node3D).global_position = me4.position
			var sw4 = pm4.get("session").social()
			if etapa4 != "conversa":
				sw4.d.sent[str(near4[0])] = {uw4.player_iid: [55.0, 0.0, 60.0, 0.0, 62.0, 0.0]}
			current_scene.call("_talk_near", str(near4[0]))
			var tp = current_scene.get("_talk_panel")
			print("conversa aberta com ", near4[1], ": ", tp != null, " • tempo: ", pm4.call("time_text") if pm4.has_method("time_text") else uw4.scale_now())
			if tp != null:
				set_meta("pe4_iid", str(near4[0]))
	if not etapa4.is_empty() and _t > 5.5 and has_meta("pe4_iid") and not has_meta("pe4b") and current_scene != null and current_scene.get("_talk_panel") != null:
		set_meta("pe4b", true)
		var tp2 = current_scene.get("_talk_panel")
		var uw5 = current_scene.get("planet_mode").get("uw")
		var sw5 = uw5.session.social()
		var who5 := str(get_meta("pe4_iid"))
		# Aperta os botões de verdade: procura pelo texto.
		var press := func(txt: String) -> bool:
			for b in tp2.find_children("*", "Button", true, false):
				if (b as Button).text.begins_with(txt) and not (b as Button).disabled:
					(b as Button).pressed.emit()
					return true
			return false
		print("botão Elogiar: ", press.call("Elogiar"))
		match etapa4:
			"conversa":
				print("botão Perguntar sobre alguém: ", press.call("Perguntar sobre alguém"))
			"recrutar":
				print("antes: sente ", sw5.feel(who5, uw5.player_iid), " traços ", sw5.traits(who5), " luta ", sw5.can_fight(who5), " líder '", sw5.talk.leader_of(who5), "'")
				print("botão Recrutar: ", press.call("Recrutar"), " → segue: ", sw5.talk.leader_of(who5) == uw5.player_iid, " • equipe igual: ", uw5.live_entity(who5).team == uw5.player.team)
			"prometer":
				print("botão Prometer: ", press.call("Prometer"))
	if not etapa4.is_empty() and _t > 6.5 and has_meta("pe4b") and not has_meta("pe4c") and current_scene != null and current_scene.get("_talk_panel") != null:
		set_meta("pe4c", true)
		var tp3 = current_scene.get("_talk_panel")
		var uw6 = current_scene.get("planet_mode").get("uw")
		var sub_btn: Button = null
		for b in tp3.get("_left").find_children("*", "Button", true, false):
			if sub_btn == null and not (b as Button).text.begins_with("←"):
				sub_btn = b
		if etapa4 in ["conversa", "prometer"] and sub_btn != null:
			sub_btn.pressed.emit()
			print("escolha: ", sub_btn.text, " • promessas: ", (uw6.session.social().d.promessas as Array).size(), " • em conversa (1:1): ", uw6.talking, " escala ", uw6.scale_now())
		var rect: Rect2 = (tp3.get_child(0) as Control).get_global_rect()
		print("painel da conversa: ", rect, " cabe em 1366x768: ", rect.end.x <= 1366.0 and rect.end.y <= 768.0)
	# FORJA_E2=encarnar|tecla|morrer|sair|gravar (Etapa 2): aos 4 s faz, pela tela de verdade, o fluxo pedido.
	var etapa2 := OS.get_environment("FORJA_E2")
	if _scene.begins_with("meu_universo") and not etapa2.is_empty() and _t > 4.0 and current_scene != null and current_scene.get("planet_mode") != null and not has_meta("pe2"):
		set_meta("pe2", true)
		var pm2 = current_scene.get("planet_mode")
		var uw2 = pm2.get("uw")
		var ctl: EntityState = current_scene.get("controlled")
		print("antes: ", "criador" if uw2.is_creator() else uw2.player.nome, " • jogador no universo: '", pm2.get("session").player_iid(), "'")
		match etapa2:
			"encarnar":
				var near: Array = pm2.nearest_person(ctl.position, 400.0)
				print("encarnar pelo PlanetMode: ", near, " → ", pm2.incarnate(str(near[0])) if not near.is_empty() else "ninguém perto")
			"tecla":
				var near2: Array = pm2.nearest_person(ctl.position, 400.0)
				if not near2.is_empty():
					var tgt: EntityState = uw2.live_entity(str(near2[0]))
					ctl.position = tgt.position + Vector3(2.0, 0.5, 0.0)
					if ctl.body != null:
						(ctl.body as Node3D).global_position = ctl.position
					var rg = current_scene.get("rig")
					if "olhar" in ctl.tags:
						rg.global_position = ctl.position
					current_scene.call("_incarnate_near")
					current_scene.call("_incarnate_near")
					print("tecla encarnar duas vezes perto de ", near2[1])
			"morrer":
				var wd: SimWorld = current_scene.get("world")
				wd.combat.damage(ctl, 1.0e6, null, "impacto", "captura")
				print("dano fatal em ", ctl.nome)
			"sair":
				print("sair do corpo: ", pm2.leave_body())
			"gravar":
				print("replays antes: ", ReplayStore.list().size())
				current_scene.call("_toggle_record")
	if etapa2 == "gravar" and _t > 7.5 and current_scene != null and not has_meta("pe2b") and has_meta("pe2"):
		set_meta("pe2b", true)
		current_scene.call("_toggle_record")
		print("replays depois: ", ReplayStore.list().size(), " • último: ", ReplayStore.list()[0] if not ReplayStore.list().is_empty() else {})
	if not etapa2.is_empty() and _t > 11.0 and current_scene != null and current_scene.get("planet_mode") != null and not has_meta("pe2c"):
		set_meta("pe2c", true)
		var pm3 = current_scene.get("planet_mode")
		var uw3 = pm3.get("uw")
		var ses = pm3.get("session")
		print("depois: ", "criador" if uw3.is_creator() else uw3.player.nome, " • jogador no universo: '", ses.player_iid(), "' • último encarnado: ",
			ses.instances().get(str(ses.state.data.get("ultimo_encarnado", "")), {}).get("def", {}).get("nome", "—"), " • estado dele: ",
			ses.instances().get(str(ses.state.data.get("ultimo_encarnado", "")), {}).get("estado", "—"), " • painel aberto: ",
			current_scene.get("paused"))
	# FORJA_IR=<região>: aos 4 s, vai direto (como criador) até a cidade da região — o mundo recarrega lá.
	if _scene.begins_with("meu_universo") and not OS.get_environment("FORJA_IR").is_empty() and _t > 4.0 and current_scene != null and not has_meta("pir"):
		set_meta("pir", true)
		var pmi2 = current_scene.get("planet_mode")
		var uwi = pmi2.get("uw")
		var rr: Dictionary = uwi.go_to(OS.get_environment("FORJA_IR"), uwi.player.position, pmi2.get("store"), pmi2.get("who"), false)
		print("ir: ", rr)
		var forja2 = root.get_node("Forja")
		forja2.nav = {"mundo": pmi2.get("nav"), "captura": true}
		change_scene_to_file("res://scenes/arena.tscn")
	if _scene == "historia_roteiro":
		_roteiro_historia()
	if _scene == "historia_roteiro2":
		_roteiro_do_zero()
	if _scene == "historia_roteiro3":
		_roteiro_rascunho()
	if _scene == "historia_roteiro4":
		_roteiro_ferramentas()
	# História: aos 13 s o vilão cai (para a captura terminar o capítulo e mostrar o fim).
	if _scene == "historia_viver" and _t > 13.0 and current_scene != null and not current_scene.has_meta("hfim"):
		var si: Dictionary = current_scene.get("_story_inst")
		if not si.is_empty():
			current_scene.set_meta("hfim", true)
			var wv = current_scene.get("world")
			for e in wv.events.members(si, "vilao"):
				wv.combat.damage(e, 1.0e6, null, "impacto", "captura")
	# FORJA_EXPLOSAO=<energia>: aos 6 s, explosões ao redor do jogador na cidade (prédios caem).
	if _scene.begins_with("mundoplaneta") and not OS.get_environment("FORJA_EXPLOSAO").is_empty() and _t > 6.0 and current_scene != null and not current_scene.has_meta("pexp"):
		current_scene.set_meta("pexp", true)
		var wx: SimWorld = current_scene.get("world")
		var cx: EntityState = current_scene.get("controlled")
		for k in 6:
			var ang := TAU * k / 6.0
			var p := cx.position + Vector3(cos(ang) * 45.0, 6.0, sin(ang) * 45.0)
			wx.bus.fx.emit("explosao", p, 14.0, Color(1.0, 0.6, 0.2), {"energia": float(OS.get_environment("FORJA_EXPLOSAO"))})
		print("explosões disparadas")
	# Clima imposto para a captura: FORJA_CLIMA=chuva|tempestade|neve|cinzas|limpo.
	if not OS.get_environment("FORJA_CLIMA").is_empty() and _t > 0.5 and current_scene != null and current_scene.get("world") != null and not current_scene.has_meta("pclima"):
		current_scene.set_meta("pclima", true)
		(current_scene.get("world") as SimWorld).impose_weather(OS.get_environment("FORJA_CLIMA"), 600.0)
	# Hora: FORJA_HORAS=<h> adianta o relógio do universo (noite, entardecer).
	if not OS.get_environment("FORJA_HORAS").is_empty() and _t > 0.5 and current_scene != null and current_scene.get("planet_mode") != null and not current_scene.has_meta("phoras"):
		var pmh: Node = current_scene.get("planet_mode")
		if pmh.get("session") != null:
			current_scene.set_meta("phoras", true)
			(pmh.get("session") as UniverseSession)._advance_clock(float(OS.get_environment("FORJA_HORAS")) * 3600.0)
	# Viagens no planeta: põe o jogador perto do viajante a pé (ele aparece de corpo inteiro).
	if _scene.begins_with("mundoplaneta_viagem") and _t > 1.0 and current_scene != null and not current_scene.has_meta("pseg"):
		current_scene.set_meta("pseg", true)
		var pm2: Node = current_scene.get("planet_mode")
		var pres: PlanetPresence = pm2.get("presence")
		var cs: EntityState = current_scene.get("controlled")
		if pres != null:
			for iid in pres.session.travelers():
				if str(pres.session.instances()[iid].viagem.get("tipo_meio", "")) == "terra":
					var lp := pres.local_of(pres.session.planet_dir(str(iid)))
					var fw: PackedFloat64Array = PlanetRoute.point_at(pres.spec, pres.session.instances()[iid].viagem.rota, float(pres.session.instances()[iid].viagem.progresso) + 14.0).dir
					var ahead := pres.local_of(fw)
					cs.position = ahead + (ahead - lp).normalized() * 4.0 + Vector3(2.5, 0.6, 0.0)
					if cs.body != null:
						(cs.body as Node3D).global_position = cs.position
					var rg: CameraRig = current_scene.get("rig")
					rg.yaw = atan2(lp.x - cs.position.x, lp.z - cs.position.z) + PI
					rg.distance = 7.0
					rg.pitch = -0.2
					pres.stream(cs.position)
					break
	# Voo: FORJA_VOO=<metros> põe o jogador voando nessa altura sobre o chão (Anexo VI §203).
	if _scene.begins_with("mundoplaneta") and not OS.get_environment("FORJA_VOO").is_empty() and _t > 1.0 and current_scene != null and not current_scene.has_meta("pvoo"):
		current_scene.set_meta("pvoo", true)
		var cv: EntityState = current_scene.get("controlled")
		var wv: SimWorld = current_scene.get("world")
		cv.props.define("voo", {"tipo": "float", "base": 1.0})
		cv.flying = true
		cv.position.y = wv.ground_at(cv.position.x, cv.position.z) + float(OS.get_environment("FORJA_VOO"))
		cv.velocity = Vector3.ZERO
		if cv.body != null:
			(cv.body as Node3D).global_position = cv.position
		var rv: CameraRig = current_scene.get("rig")
		rv.pitch = -0.35
		rv.distance = 9.0
	if _scene.begins_with("mundoplaneta") and _t > 2.0 and current_scene != null and current_scene.get("planet_mode") != null and not current_scene.has_meta("pinfo"):
		current_scene.set_meta("pinfo", true)
		print("planeta: ", (current_scene.get("planet_mode") as Node).call("debug_text", current_scene.get("controlled")))
		var sv: Node = (current_scene.get("planet_mode") as Node).get("view")
		for ch in sv.get_children().slice(0, 2):
			var n3 := ch as Node3D
			var mi3 := n3.get_child(0) as MeshInstance3D
			print("chunk ", n3.name, " pos ", n3.global_position, " basis ", n3.global_basis, " aabb ", mi3.get_aabb(), " vis ", n3.is_visible_in_tree())
	if _scene.begins_with("mundo") and not _scene.begins_with("mundoplaneta") and OS.get_environment("FORJA_TELE") == "1" and _t > 1.2 and current_scene != null and not current_scene.has_meta("tele"):
		current_scene.set_meta("tele", true)
		var ce: EntityState = current_scene.get("controlled")
		var wd: SimWorld = current_scene.get("world")
		ce.position += Vector3(900, 0, 300)
		ce.position.y = wd.ground_at(ce.position.x, ce.position.z) + 1.0
		if ce.body != null:
			(ce.body as Node3D).global_position = ce.position
	# Confronto de feixes (Anexo VII §230): os dois Emissores sustentam feixes um contra o outro.
	if _scene == "feixes" and _t > 0.6 and current_scene != null:
		var wf: SimWorld = current_scene.get("world")
		var ents: Array = []
		for e in wf.entities:
			if e.power() != null and e.power().verbs.has("feixe"):
				ents.append(e)
		if ents.size() >= 2:
			var ea: EntityState = ents[0]
			var eb: EntityState = ents[1]
			if not current_scene.has_meta("feixes_pos"):
				current_scene.set_meta("feixes_pos", true)
				ea.position = Vector3(-7, wf.ground_at(-7, 0), 0)
				eb.position = Vector3(7, wf.ground_at(7, 0), 0)
				for e2 in [ea, eb]:
					e2.props.set_base("energia_max", 100000.0)
					e2.props.set_base("energia", 100000.0)
					if e2.body != null:
						(e2.body as Node3D).global_position = e2.position

			var rigf: CameraRig = current_scene.get("rig")
			rigf.lock_target = null
			rigf.distance = 9.0
			rigf.yaw = 0.0
			rigf.pitch = -0.12
			var dab := (eb.center() - ea.center()).normalized()
			ea.facing = Vector3(dab.x, 0, dab.z).normalized()
			eb.facing = -ea.facing
			ea.aim_dir = dab
			eb.aim_dir = -dab
			var fa := float(OS.get_environment("FORJA_FLUXO_A")) if not OS.get_environment("FORJA_FLUXO_A").is_empty() else 90.0
			var fb := float(OS.get_environment("FORJA_FLUXO_B")) if not OS.get_environment("FORJA_FLUXO_B").is_empty() else 70.0
			wf.beams.sustain(ea.power(), ea, "feixe", {"fluxo": fa, "alcance": 30.0, "largura": 0.5, "direcao": dab, "socket": "peito"})
			wf.beams.sustain(eb.power(), eb, "feixe", {"fluxo": fb, "alcance": 30.0, "largura": 0.5, "direcao": -dab, "socket": "peito"})
	# Viajante: alguém parte do lugar mais próximo e aparece andando pela rota.
	if _scene.begins_with("mundo_viagem") and _t > 0.8 and current_scene != null and not current_scene.has_meta("viagem"):
		current_scene.set_meta("viagem", true)
		var wmv: Node = current_scene.get("world_mode")
		var us: UniverseSession = wmv.get("session")
		var rs := us.regions()
		var iid := us.add_instance("base:entidade.aprendiz", str(rs[0].id))
		var r: Dictionary = us.start_travel(iid, str(rs[1].id), "captura")
		print("viagem: ", r)
		wmv.set("_region_t", 0.99)
	if _scene.begins_with("mundo_viagem") and _t > 2.5 and current_scene != null and not current_scene.has_meta("perto"):
		var wmp: Node = current_scene.get("world_mode")
		var trav: Dictionary = wmp.get("_trav")
		if not trav.is_empty():
			current_scene.set_meta("perto", true)
			var te: EntityState = trav.values()[0]
			var pe: EntityState = current_scene.get("controlled")
			var wdp: SimWorld = current_scene.get("world")
			pe.position = te.position + Vector3(6, 0, 6)
			pe.position.y = wdp.ground_at(pe.position.x, pe.position.z) + 1.0
			if pe.body != null:
				(pe.body as Node3D).global_position = pe.position
			print("viajante materializado em ", wdp.to_global(te.position), " controle ", te.controller)
	if _scene.begins_with("mundo_viagem") and _t > 11.5 and current_scene != null and not current_scene.has_meta("relato"):
		current_scene.set_meta("relato", true)
		var wmr: Node = current_scene.get("world_mode")
		print("depuração: ", wmr.call("debug_text", current_scene.get("controlled")))
	# Cinema: escolhe um clipe de ação e põe o cursor no meio da cena (prévia simulada até lá).
	if _scene.begins_with("cinema") and _t > 1.0 and current_scene != null and not current_scene.has_meta("cin"):
		current_scene.set_meta("cin", true)
		var st: Node = current_scene.get("stage")
		current_scene.call("_on_seek", 5.6)
		var sc: Dictionary = current_scene.call("_scene")
		for tr in sc.trilhas:
			if str(tr.tipo) == "ator" and not (tr.clipes as Array).is_empty():
				current_scene.call("_select", "clipe", str(tr.id), str(tr.clipes[0].id))
		if _scene == "cinema_exportar":
			current_scene.call("_export_dialog")
		if _scene == "cinema_replay":
			# Etapa 4: a gravação mais recente da arena vira cena de replay, dirigida no épico.
			var regr: ContentRegistry = root.get_node("Forja").get("registry")
			var reps := ReplayStore.list()
			if not reps.is_empty():
				var rp := CinemaModel.new_project("Replay da arena")
				CinemaModel.replay_scene(rp, str(reps[0].id), ReplayStore.player(str(reps[0].id)))
				AutoDirector.direct_scene(regr, rp, 0, AutoDirector.ESTILOS.epico, 1)
				current_scene.call("_open_project", rp)
				current_scene.call("_on_seek", 14.0)
				current_scene.call("_select", "", "", "")
		if _scene == "cinema_historia":
			# Nova história → Filmar: o capítulo gravado no planeta vira filme (chão e cidades do lugar).
			var regh: ContentRegistry = root.get_node("Forja").get("registry")
			var hs2 := UniverseSession.open(regh, "base:universo.exemplos")
			var hh2 := {}
			for x in StoryPath.all(hs2):
				if not str(x.get("replay", "")).is_empty():
					hh2 = x
			if not hh2.is_empty():
				var fr2 := StoryPath.make_film(regh, hh2, OS.get_environment("FORJA_ESTILO") if not OS.get_environment("FORJA_ESTILO").is_empty() else "anime")
				print("filme: ", fr2)
				if bool(fr2.ok):
					StoryPath.filmed(hs2, hh2, str(fr2.id))
					hs2.save()
					current_scene.call("_open_project", regh.get_def(str(fr2.id)))
					current_scene.call("_on_seek", float(OS.get_environment("FORJA_SEEK")) if not OS.get_environment("FORJA_SEEK").is_empty() else 8.0)
					current_scene.call("_select", "", "", "")
		if _scene == "cinema_dirigir":
			# Etapa 3: uma batalha de verdade dirigida no estilo anime; inspector da cena com o registro.
			var reg: ContentRegistry = root.get_node("Forja").get("registry")
			var bp := CinemaModel.new_project("Batalha dirigida")
			var bsc := CinemaModel.template_scene("batalha", bp, [reg.get_def("base:entidade.rajada"), reg.get_def("base:entidade.cacador_rubro")], "cidade")
			bsc.id = "batalha_demo3"
			bsc.cenario.seed = "batalha_demo3"
			AutoDirector.direct_scene(reg, bp, 0, AutoDirector.ESTILOS.anime, 1)
			current_scene.call("_open_project", bp)
			current_scene.call("_on_seek", 9.6)
			current_scene.call("_select", "", "", "")
		print("cinema t=", st.call("time"))
	# Planeta: FORJA_ALT (km) e FORJA_LATLON ("lat,lon") posicionam a câmera; clica no centro.
	if _scene.begins_with("planeta") and _t > 0.3 and current_scene != null and not current_scene.has_meta("pl"):
		current_scene.set_meta("pl", true)
		if not OS.get_environment("FORJA_ALT").is_empty():
			current_scene.set("alt", float(OS.get_environment("FORJA_ALT")) * 1000.0)
		if not OS.get_environment("FORJA_LATLON").is_empty():
			var ll := OS.get_environment("FORJA_LATLON").split(",")
			current_scene.set("lat", float(ll[0]))
			current_scene.set("lon", float(ll[1]))
		if not OS.get_environment("FORJA_CAMADA").is_empty():
			current_scene.get("globe").call("set_layer", OS.get_environment("FORJA_CAMADA"))
	if _scene.begins_with("planeta") and _t > 1.5 and current_scene != null and not current_scene.has_meta("pk"):
		current_scene.set_meta("pk", true)
		var vpc: Vector2 = current_scene.get("_vp").size
		current_scene.call("_do_pick", vpc * 0.5)
	if _scene == "universo_novo" and _t > 0.5 and current_scene != null and not current_scene.has_meta("aberto"):
		current_scene.set_meta("aberto", true)
		root.get_node("Forja").call("tutorial_stop")
		current_scene.call("_new_universe_dialog")
	if _scene == "menu_config" and _t > 0.5 and current_scene != null and not current_scene.has_meta("aberto"):
		current_scene.set_meta("aberto", true)
		current_scene.call("_show_section", "config")
	if _scene == "menu_meu" and _t > 0.5 and current_scene != null and not current_scene.has_meta("aberto"):
		current_scene.set_meta("aberto", true)
		root.get_node("Forja").call("tutorial_stop")
		current_scene.set("_mode", "meu")
		current_scene.call("_show_section", "jogar")
	if _scene == "menu_acontecimentos" and _t > 0.5 and current_scene != null and not current_scene.has_meta("aberto"):
		current_scene.set_meta("aberto", true)
		current_scene.set("_mode", "acontecimentos")
		current_scene.call("_show_section", "jogar")
	if _scene == "editor_grafo" and _t > 1.0 and current_scene != null and not current_scene.has_meta("bancada"):
		current_scene.set_meta("bancada", true)
		current_scene.call("_run_bench")
		current_scene.call("_step", 3)
	# Replay (Cinema, etapa 4): FORJA_GRAVAR=1 liga a gravação da arena (F7) logo no começo; a
	# última captura encerra e guarda.
	if OS.get_environment("FORJA_GRAVAR") == "1" and _t > 0.5 and current_scene != null and current_scene.has_method("_toggle_record") and not current_scene.has_meta("gravando"):
		current_scene.set_meta("gravando", true)
		current_scene.call("_toggle_record")
		print("gravando replay")
	if _shot == _times.size() - 1 and _t >= _times[_shot] and current_scene != null and current_scene.has_meta("gravando") and not current_scene.has_meta("gravado"):
		current_scene.set_meta("gravado", true)
		current_scene.call("_finish_record", "")
		var reps := ReplayStore.list()
		print("replay guardado: ", reps[0].id if not reps.is_empty() else "(nenhum)", " ", reps[0].duracao if not reps.is_empty() else 0.0, " s")
	if _shot < _times.size() and _t >= _times[_shot]:
		var img := root.get_viewport().get_texture().get_image()
		var p := "res://%s_%d.png" % [_out, _shot]
		img.save_png(ProjectSettings.globalize_path(p))
		if current_scene != null and current_scene.get("planet_mode") != null:
			var spm: Node = current_scene.get("planet_mode")
			if spm.get("road_view") != null:
				print("estradas: ", (spm.get("road_view") as RoadView).stats)
		print("chamadas de desenho: %d • objetos: %d • primitivas: %d" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
		print("captura: ", ProjectSettings.globalize_path(p))
		_shot += 1
	return _shot >= _times.size()


## Universo de prova para as viagens no planeta: três lugares (um vale, um bosque, uma geleira em
## outro continente), um aprendiz indo a pé ao bosque e um voador indo à geleira.
func _travel_universe(reg: ContentRegistry, sd: int) -> String:
	var uid := ""
	for u in reg.list("universo"):
		if str(u.nome) == "Planeta de Prova %d" % sd:
			uid = str(u.id)
	if not uid.is_empty() and WorldStore.exists(uid):
		return uid
	if uid.is_empty():
		uid = str(UniverseSession.create_empty(reg, "Planeta de Prova %d" % sd, "base:universo.exemplos", "Vale da Prova", "cidade").id)
	var ws := WorldStore.open(uid, "user://forja/universos", sd, "epico", "planeta")
	ws.save_meta()
	var us := UniverseSession.open(reg, uid)
	us.add_region("Bosque da Prova", "bosque")
	us.add_region("Geleira da Prova", "geleira")
	var rids := us.regions().map(func(r: Dictionary) -> String: return str(r.id))
	var walker := us.add_instance("base:entidade.aprendiz", str(rids[0]))
	us.add_instance("base:entidade.habitante", str(rids[0]), Vector3(5, 0, 2))
	var flyer := us.add_instance("base:entidade.cometa", str(rids[0]))
	var r1 := us.start_travel(walker, str(rids[1]), "quer conhecer o bosque")
	var r2 := us.start_travel(flyer, str(rids[2]), "procura o gelo")
	print("viagens: ", r1.get("erro", "ok"), " / ", r2.get("erro", "ok"))
	us.advance(0.3, 1)
	us.save()
	return uid

# ------------------------------------------------------------------ Etapa 3: roteiro pela tela

var _rot := 0
var _rot_t := 0.0
var _rot_start := 0


func _find_button(n: Node, prefix: String) -> BaseButton:
	if n is BaseButton and n is Button and (n as Button).text.begins_with(prefix) and (n as Button).is_visible_in_tree():
		return n as BaseButton
	for c in n.get_children():
		var b := _find_button(c, prefix)
		if b != null:
			return b
	return null


func _all_buttons(n: Node, prefix: String, out: Array) -> void:
	if n is Button and (n as Button).text.begins_with(prefix) and (n as Button).is_visible_in_tree():
		out.append(n)
	for c in n.get_children():
		_all_buttons(c, prefix, out)


func _press(prefix: String, nth: int = 0) -> bool:
	var list := []
	_all_buttons(root, prefix, list)
	var b: BaseButton = list[nth] if nth < list.size() else null
	if b == null:
		print("  [roteiro] NÃO ACHEI o botão: ", prefix)
		return false
	b.pressed.emit()
	print("  [roteiro] %5.1f s  apertei: %s" % [_t, (b as Button).text.substr(0, 70)])
	return true


func _status_text() -> String:
	return str(current_scene.get("_status").text) if current_scene != null and current_scene.get("_status") != null else ""


## Aperta, um por segundo, os botões reais do caminho: sugestão em cada passo, viver, filmar.
func _roteiro_historia() -> void:
	if current_scene == null or _t < 2.0 or _t - _rot_t < 1.0:
		return
	_rot_t = _t
	var in_wizard := current_scene.scene_file_path.ends_with("nova_historia.tscn")
	var in_arena := current_scene.scene_file_path.ends_with("arena.tscn")
	match _rot:
		0:
			_rot_start = Time.get_ticks_msec()
			_press("✦ Usar sugestão")
		1: _press("Próximo: herói e vilão")
		2: _press("✦ Usar sugestão")
		3: _press("Próximo: o lugar")
		4: _press("✦ Usar sugestão")
		5: _press("Próximo: o acontecimento")
		6: _press("✦ Usar sugestão")
		7: _press("Montar e seguir: viver")
		8:
			print("  [roteiro] no passo viver: ", _status_text())
			_press("▶ Viver o capítulo")
		9:
			if not in_arena or current_scene.get("_story_inst") == null or (current_scene.get("_story_inst") as Dictionary).is_empty():
				return                   # espera o mundo carregar e o capítulo começar
			var si: Dictionary = current_scene.get("_story_inst")
			var wv = current_scene.get("world")
			var vs: Array = wv.events.members(si, "vilao")
			if vs.is_empty():
				return                   # o vilão ainda não chegou
			print("  [roteiro] %5.1f s  capítulo em andamento; gravando: %s; o vilão cai agora" % [_t, current_scene.get("_rec") != null])
			for e in vs:
				wv.combat.damage(e, 1.0e6, current_scene.get("controlled"), "impacto", "roteiro")
		10:
			if not _press("🎬 Filmar o capítulo"):
				return
		11:
			if not in_wizard:
				return
			_press("🎬 Filmar e guardar o capítulo")
		12:
			print("  [roteiro] fim: ", _status_text())
			var ses: UniverseSession = current_scene.get("session")
			var ch := StoryPath.chapters(ses)
			print("  [roteiro] capítulos: ", ch.map(func(c: Dictionary) -> String: return "%d — %s (replay %s, filme %s)" % [c.capitulo, c.titulo, c.tem_replay, c.tem_filme]))
			print("  [roteiro] tempo de máquina do começo ao fim: %.0f s, %d apertos de botão" % [(Time.get_ticks_msec() - _rot_start) / 1000.0, 11])
		_:
			return
	_rot += 1


var _rot_ids := {}


## Etapa 3, caminho "do zero": ficha simples para herói e vilão (poder de arquétipo), teste no
## Laboratório e volta ao mesmo passo, e o resto do caminho até o capítulo filmado.
func _roteiro_do_zero() -> void:
	if current_scene == null or _t < 2.0 or _t - _rot_t < 1.0:
		return
	_rot_t = _t
	var in_wizard := current_scene.scene_file_path.ends_with("nova_historia.tscn")
	var in_arena := current_scene.scene_file_path.ends_with("arena.tscn")
	var forja = root.get_node("Forja")
	match _rot:
		0:
			_rot_start = Time.get_ticks_msec()
			_press("✦ Usar sugestão")
		1: _press("Próximo: herói e vilão")
		2: _press("Criar", 0)
		3:
			print("  [roteiro] ", _status_text())
			_press("Criar", 1)
		4:
			print("  [roteiro] ", _status_text())
			var h: Dictionary = current_scene.get("h")
			_rot_ids = {"heroi": str(h.heroi), "vilao": str(h.vilao), "hist": str(h.id)}
			_press("Testar no Laboratório", 0)
		5:
			if not in_arena or current_scene.get("controlled") == null:
				return
			var c: EntityState = current_scene.get("controlled")
			print("  [roteiro] %5.1f s  no Laboratório como %s, com %d poder(es); oponentes: %d" % [_t, c.nome, c.powers.size(), (current_scene.get("runner").enemies as Array).size()])
			current_scene.call("_toggle_pause")
		6:
			if not _press("Voltar à história"):
				return
		7:
			if not in_wizard:
				return
			var h2: Dictionary = current_scene.get("h")
			print("  [roteiro] de volta: passo %d, mesma história: %s, mesmo herói: %s" % [int(current_scene.get("step")) + 1, str(h2.get("id", "")) == str(_rot_ids.hist), str(h2.get("heroi", "")) == str(_rot_ids.heroi)])
			_press("Próximo: o lugar")
		8: _press("✦ Usar sugestão")
		9: _press("Próximo: o acontecimento")
		10: _press("Montar e seguir: viver")
		11: _press("▶ Viver o capítulo")
		12:
			if not in_arena or current_scene.get("_story_inst") == null or (current_scene.get("_story_inst") as Dictionary).is_empty():
				if int(_t) % 5 == 0:
					print("  [roteiro] %5.1f s  esperando o capítulo começar (cena %s, espera %s)" % [_t, current_scene.scene_file_path.get_file(), current_scene.get("_story_wait")])
				return
			var si: Dictionary = current_scene.get("_story_inst")
			var wv = current_scene.get("world")
			var vs: Array = wv.events.members(si, "vilao")
			if vs.is_empty():
				if int(_t) % 5 == 0:
					print("  [roteiro] %5.1f s  esperando o vilão: etapas %s, fim %s, desfecho %s, log %s" % [_t, si.get("etapas", {}).keys(), si.get("fim", false), si.get("desfecho", ""), (si.get("log", []) as Array).slice(-3)])
				return
			var me: EntityState = current_scene.get("controlled")
			print("  [roteiro] %5.1f s  vivendo como %s contra %s; gravando: %s" % [_t, me.nome, (vs[0] as EntityState).nome, current_scene.get("_rec") != null])
			for e in vs:
				wv.combat.damage(e, 1.0e6, me, "impacto", "roteiro")
		13:
			if not _press("🎬 Filmar o capítulo"):
				return
		14:
			if not in_wizard:
				return
			_press("🎬 Filmar e guardar o capítulo")
		15:
			print("  [roteiro] fim: ", _status_text())
			var ses: UniverseSession = current_scene.get("session")
			var reg: ContentRegistry = forja.registry
			var h3: Dictionary = current_scene.get("h")
			for k in ["heroi", "vilao"]:
				var d := reg.get_def(str(h3[k]))
				var pid := str(d.poderes[0] if typeof(d.poderes[0]) == TYPE_STRING else d.poderes[0].get("poder", ""))
				print("  [roteiro] %s: %s [%s] • poder %s [%s]" % [k, d.nome, reg.origem_de(str(h3[k])), reg.get_def(pid).get("nome", "?"), reg.origem_de(pid)])
			print("  [roteiro] capítulos: ", StoryPath.chapters(ses).map(func(c2: Dictionary) -> String: return "%d — %s (replay %s, filme %s)" % [c2.capitulo, c2.titulo, c2.tem_replay, c2.tem_filme]))
			print("  [roteiro] tempo de máquina: %.0f s, 13 apertos de botão" % ((Time.get_ticks_msec() - _rot_start) / 1000.0))
		_:
			return
	_rot += 1


## Etapa 3, rascunho (NH-05): começa uma história, sai para o menu no meio e continua pelo Início.
func _roteiro_rascunho() -> void:
	if current_scene == null or _t < 2.0 or _t - _rot_t < 1.0:
		return
	_rot_t = _t
	match _rot:
		0: _press("✦ Usar sugestão")
		1: _press("Próximo: herói e vilão")
		2: _press("✦ Usar sugestão")
		3: _press("Próximo: o lugar")
		4:
			_rot_ids = {"hist": str((current_scene.get("h") as Dictionary).id), "titulo": str((current_scene.get("h") as Dictionary).titulo)}
			_press("Voltar ao menu")
		5:
			if not current_scene.scene_file_path.ends_with("main_menu.tscn"):
				return
			print("  [roteiro] no menu; rascunho esperado: ", _rot_ids.titulo)
		6, 7, 8: pass
		9:
			if not _press("↻  Continuar a história"):
				return
		10:
			if not current_scene.scene_file_path.ends_with("nova_historia.tscn"):
				return
			var h: Dictionary = current_scene.get("h")
			print("  [roteiro] continuou: mesma história %s, passo %d (%s), herói %s" % [str(h.get("id", "")) == str(_rot_ids.hist), int(current_scene.get("step")) + 1, h.get("etapa", "?"), h.get("heroi", "?")])
		_:
			return
	_rot += 1


## Etapa 3, idas e voltas das ferramentas (revisão): Forja de Personagem sem salvar não troca o
## papel; Forja de Eventos volta ao passo 5 e a barra cabe em 1366.
func _roteiro_ferramentas() -> void:
	if current_scene == null or _t < 2.0 or _t - _rot_t < 1.0:
		return
	_rot_t = _t
	var f := current_scene.scene_file_path.get_file()
	match _rot:
		0: _press("✦ Usar sugestão")
		1: _press("Próximo: herói e vilão")
		2: _press("✦ Usar sugestão")
		3:
			var h: Dictionary = current_scene.get("h")
			_rot_ids = {"heroi": str(h.heroi), "vilao": str(h.vilao), "hist": str(h.id)}
			_press("Forja de Personagem", 1)
		4:
			if f != "forja_personagem.tscn":
				return
			print("  [roteiro] na Forja de Personagem, aberto: ", (current_scene.get("cur") as Dictionary).get("nome", "?"))
			_press("↩ Voltar à história")
		5:
			if f != "nova_historia.tscn":
				return
			var h2: Dictionary = current_scene.get("h")
			print("  [roteiro] voltei sem salvar: vilão continua o mesmo: %s; herói o mesmo: %s; passo %d" % [str(h2.vilao) == str(_rot_ids.vilao), str(h2.heroi) == str(_rot_ids.heroi), int(current_scene.get("step")) + 1])
			_press("Próximo: o lugar")
		6: _press("✦ Usar sugestão")
		7: _press("Próximo: o acontecimento")
		8: _press("Montar e ajustar na Forja de Eventos")
		9:
			if f != "forja_eventos.tscn":
				return
			var list := []
			_all_buttons(root, "↩ Voltar à história", list)
			var b: Button = list[0] if not list.is_empty() else null
			print("  [roteiro] na Forja de Eventos; botão de volta inteiro na tela (1366): ", b != null and b.get_global_rect().end.x <= 1366.0 and b.get_global_rect().position.x >= 0.0, " (termina em x=%d)" % (int(b.get_global_rect().end.x) if b != null else -1))
		10: _press("↩ Voltar à história")
		11:
			if f != "nova_historia.tscn":
				return
			print("  [roteiro] de volta da Forja de Eventos: passo %d, mesma história %s" % [int(current_scene.get("step")) + 1, str((current_scene.get("h") as Dictionary).id) == str(_rot_ids.hist)])
		_:
			return
	_rot += 1
