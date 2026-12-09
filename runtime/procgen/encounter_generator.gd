class_name EncounterGenerator
extends RefCounted
## Gera confrontos jogáveis (Fases 1–2 do roteiro integrado):
##   Batalha épica: duelo, chefe com capangas, bando, ou chefe com artefato.
##   Sobrevivência: ondas crescentes geradas por sub-seed, sob demanda.
## Fonte de personagens: "minhas" (biblioteca), "gerado" ou "mistura".
## Tudo é validado (definições, poderes, arena, alcance a pé e condição de vitória)
## antes de chegar ao jogador; se falhar, tenta outra sub-seed e registra o motivo.

const MAX_TRIES := 6
const MAX_ACTIVE_ENEMIES := 8

var lib: ProcLibrary
var registry: ContentRegistry
var entities: EntityGenerator
var arenas: ArenaGenerator
var _include_examples := true   # opção "exemplos" do encontro em andamento


func _init(p_registry: ContentRegistry, p_lib: ProcLibrary = null) -> void:
	registry = p_registry
	lib = p_lib if p_lib != null else ProcLibrary.shared()
	entities = EntityGenerator.new(lib)
	entities.powers.registry = p_registry
	arenas = ArenaGenerator.new(lib)


static func seed_from(text: String) -> int:
	if text.is_valid_int():
		return int(text) & 0x7FFFFFFFFFFF
	return hash(text.strip_edges().to_lower()) & 0x7FFFFFFFFFFF


## opts: modo, dificuldade, escala, fonte, heroi_id, leis (bool), aliados (int), bioma
func generate(seed_value: int, opts: Dictionary = {}) -> Dictionary:
	var log := PackedStringArray()
	for attempt in MAX_TRIES:
		var rng := ProcRng.new(seed_value).sub("tentativa:%d" % attempt)
		var enc := _build(rng, seed_value, opts)
		var problems := validate(enc)
		if problems.is_empty():
			enc.tentativas = attempt + 1
			enc.avisos_validacao = log
			return {"ok": true, "encontro": enc, "problemas": PackedStringArray(), "tentativas": attempt + 1}
		log.append("tentativa %d: %s" % [attempt + 1, "; ".join(problems)])
	return {"ok": false, "encontro": {}, "problemas": log, "tentativas": MAX_TRIES}


func _build(rng: ProcRng, seed_value: int, opts: Dictionary) -> Dictionary:
	_include_examples = bool(opts.get("exemplos", true))
	var modo := str(opts.get("modo", "batalha"))
	var escala := str(opts.get("escala", "super"))
	var fonte := str(opts.get("fonte", "mistura"))
	var dif: Dictionary = lib.section("dificuldades").get(str(opts.get("dificuldade", "justa")), {"orcamento": 1.0, "rotulo": "Justa"})
	var arena := arenas.generate(rng.sub("arena"), {"bioma": str(opts.get("bioma", ""))})
	var arena_name := str(arena.nome)
	# --- herói do jogador
	var hero: Dictionary = {}
	var hero_id := str(opts.get("heroi_id", ""))
	if not hero_id.is_empty() and registry.has(hero_id):
		hero = registry.get_def(hero_id)
	else:
		hero = entities.generate(rng.sub("heroi"), {"papel": "heroi", "escala": escala, "lugar": arena.lugar})
	var hero_T := threat(hero)
	var budget := hero_T * float(dif.get("orcamento", 1.0))
	var allies := []
	var ally_roles: Dictionary = lib.section("papeis_aliados")
	var ally_keys: Array = ally_roles.keys()
	ally_keys.sort()
	for i in int(opts.get("aliados", 0)):
		var ar := rng.sub("aliado:%d" % i)
		var role_id := str(ally_keys[i % ally_keys.size()]) if not ally_keys.is_empty() else ""
		var arq := str(ar.pick(ally_roles[role_id].get("arquetipos", [""]))) if not role_id.is_empty() else ""
		var a := entities.generate(ar, {"papel": "duelista", "escala": escala, "rival": "?", "lugar": arena.lugar, "forca_rel": 0.6, "arquetipo": arq})
		allies.append({"def": a, "equipe": 0, "papel_aliado": role_id, "rotulo": ally_roles.get(role_id, {}).get("rotulo", "")})
		budget += threat(a) * 0.9
	# --- estrutura do confronto
	var enemies := []
	var objects := []
	var estrutura := "sobrevivencia"
	var boss_name := ""
	if modo == "batalha":
		var pesos := {}
		for k in lib.section("estruturas"):
			pesos[k] = float(lib.section("estruturas")[k].get("peso", 1.0))
		if pesos.is_empty():
			pesos = {"duelo": 1.0, "chefe": 1.4, "bando": 0.9, "chefe_artefato": 0.8}
		estrutura = str(opts.get("estrutura", rng.weighted(pesos)))
		var roles: Array[String] = []
		match estrutura:
			"duelo": roles = ["duelista"]
			"chefe", "chefe_artefato":
				roles = ["chefe"]
				for i in rng.range_i(1, 3):
					roles.append("capanga")
			"bando":
				roles = ["bruto"]
				for i in rng.range_i(3, 5):
					roles.append("capanga")
			"emboscada":
				roles = ["bruto"]
				for i in rng.range_i(3, 4):
					roles.append("capanga")
				roles.append_array(["capanga", "duelista"])
			"torneio":
				roles = ["duelista", "duelista", "chefe"]
			"chefe_fases":
				roles = ["chefe", "capanga"]
		enemies = _cast(rng, roles, budget, escala, fonte, hero, arena, hero_id)
		if not enemies.is_empty():
			boss_name = str(enemies[0].def.nome)
		if estrutura == "chefe_artefato" and not enemies.is_empty() and str(enemies[0].def.get("canon", "")) == "gerado":
			var art := entities.artifact_for(rng.sub("artefato"), enemies[0].def)
			objects.append({"def": art, "equipe": 1, "papel": "artefato"})
		elif estrutura == "chefe_artefato":
			estrutura = "chefe"
	# --- leis alternativas (só se o jogador autorizou)
	var law: Dictionary = {}
	if bool(opts.get("leis", false)) and rng.chance(0.55):
		law = rng.pick(lib.data.get("leis_alternativas", [])) if not lib.data.get("leis_alternativas", []).is_empty() else {}
	# --- posições
	var spawns: Array = arena.spawns
	var hero_entry := {"def": hero, "pos": spawns[0], "equipe": 0}
	var k := 1
	for a in allies:
		var sp: Array = spawns[0]
		a.pos = [sp[0] + rng.range_f(-2.5, 2.5), 0.0, sp[2] + rng.range_f(-2.5, 2.5)]
	for e in enemies:
		e.pos = spawns[mini(k, spawns.size() - 1)]
		k += 1
	var events := []
	match estrutura:
		"emboscada":
			# Cercam o herói por vários lados; os dois últimos chegam depois, pelo flanco.
			var hp: Array = spawns[0]
			var n_now := enemies.size() - 2
			for i in enemies.size():
				var a := TAU * float(i) / float(maxi(1, n_now)) + rng.range_f(-0.3, 0.3)
				var r := rng.range_f(8.0, 11.0)
				var pos := Vector2(float(hp[0]) + cos(a) * r, float(hp[2]) + sin(a) * r).limit_length(float(arena.raio) - 3.0)
				enemies[i].pos = [pos.x, 0.0, pos.y] if i < n_now else spawns[mini(4 + i - n_now, spawns.size() - 1)]
				if i >= n_now:
					enemies[i].atraso = 9.0 + 5.0 * float(i - n_now)
		"torneio":
			for i in enemies.size():
				enemies[i].ordem = i
				enemies[i].pos = spawns[mini(1 + i, spawns.size() - 1)]
		"chefe_fases":
			if not enemies.is_empty():
				events.append(_boss_phases(rng.sub("fases"), enemies, escala, arena, hero))
	for o in objects:
		# Artefato fica atrás do chefe, perto da borda, protegido.
		var bp: Array = enemies[0].pos
		var dir := Vector2(bp[0], bp[2]).normalized()
		var d := float(arena.raio) * 0.8
		o.pos = [dir.x * d, 0.0, dir.y * d]
	var premissas: Array = lib.section("historia").get("premissas", ["{heroi} enfrenta {chefe} em {arena}."])
	var premise := lib.fill(str(rng.pick(premissas)), {"heroi": hero.nome, "chefe": boss_name if not boss_name.is_empty() else "as ondas", "arena": arena_name})
	if modo == "sobrevivencia":
		premise = "%s resiste em %s enquanto as ondas não param." % [hero.nome, arena_name]
	var objective := {"tipo": "derrotar_todos", "texto": "Derrote todos os inimigos."}
	if estrutura == "chefe_artefato":
		objective = {"tipo": "derrotar_todos", "texto": "Destrua %s e derrube %s." % [objects[0].def.nome, boss_name]}
	elif estrutura == "chefe":
		objective.texto = "Derrube %s e seus capangas." % boss_name
	elif estrutura == "duelo":
		objective.texto = "Vença o duelo contra %s." % boss_name
	elif estrutura == "emboscada":
		objective.texto = "Sobreviva à emboscada e derrube todos."
	elif estrutura == "torneio":
		objective.texto = "Vença três rivais em sequência."
	elif estrutura == "chefe_fases":
		objective.texto = "Derrube %s em todas as suas fases." % boss_name
	if modo == "sobrevivencia":
		objective = {"tipo": "sobreviver", "texto": "Sobreviva a %d ondas." % int(opts.get("ondas", 10)), "ondas": int(opts.get("ondas", 10))}
	var title := "%s — %s" % [arena_name, {"duelo": "Duelo", "chefe": "Chefe", "bando": "Bando", "chefe_artefato": "O Artefato", "sobrevivencia": "Sobrevivência",
		"emboscada": "Emboscada", "torneio": "Torneio", "chefe_fases": "Chefe em fases"}.get(estrutura, "")]
	return {
		"forja_encontro": 1, "seed": seed_value, "modo": modo, "estrutura": estrutura, "titulo": title, "premissa": premise,
		"escala": escala, "dificuldade": dif.get("rotulo", ""), "dificuldade_id": str(opts.get("dificuldade", "justa")), "fonte": fonte,
		"arena": arena, "lei": law, "jogador": hero_entry, "aliados": allies, "inimigos": enemies, "objetos": objects,
		"objetivo": objective, "orcamento": {"heroi": hero_T, "alvo": budget, "inimigos": _sum_threat(enemies)}, "eventos": events,
		"opcoes": opts.duplicate(true),
	}


## Fases do chefe como ACONTECIMENTO (mesmo motor dos eventos): a 60% ele se transforma e chama
## reforços; a 30% entra em fúria. Nada de script: só dados que o EventDirector interpreta.
func _boss_phases(rng: ProcRng, enemies: Array, escala: String, arena: Dictionary, hero: Dictionary) -> Dictionary:
	var boss: Dictionary = enemies[0].def
	var reinf := entities.generate(rng.sub("reforco"), {"papel": "capanga", "escala": escala, "rival": hero.get("nome", "?"), "lugar": arena.lugar, "forca_rel": 0.7})
	var forma := {"rotulo": "Desperto", "corpo": {"altura": float(boss.get("corpo", {}).get("altura", 1.9)) * 1.25, "ombreiras": true, "capa": true},
		"propriedades": {"resistencia": {"base": float(boss.get("propriedades", {}).get("resistencia", {}).get("base", 30.0)) * 1.4}}}
	return {"id": "fases:%s" % boss.get("id", "chefe"), "nome": "Fases de %s" % boss.get("nome", "?"), "escala": "local",
		"vinculos": {"chefe": 0},
		"participantes": [{"papel": "reforcos", "entidade": reinf, "equipe": 1, "quantidade": 2, "surgir": "depois", "posicao": {"tipo": "perto", "papel": "chefe", "raio": 4.0}}],
		"inicio": ["luta"],
		"etapas": [
			{"id": "luta", "saidas": [{"quando": {"tipo": "propriedade", "papel": "chefe", "chave": "integridade", "fracao_abaixo": 0.6}, "para": "despertar"}]},
			{"id": "despertar", "nome": "Segunda fase", "acoes": [
				{"acao": "transformar", "papel": "chefe", "forma": "desperto", "sobrepor": forma},
				{"acao": "fala", "quem": "chefe", "texto": str(rng.pick(["Agora você me viu de verdade.", "Isso foi só o aquecimento.", "Levantem-se. Todos."]))},
				{"acao": "surgir", "papel": "reforcos"}, {"acao": "tremor", "intensidade": 0.6, "duracao": 1.0}],
				"saidas": [{"quando": {"tipo": "propriedade", "papel": "chefe", "chave": "integridade", "fracao_abaixo": 0.3}, "para": "furia"}]},
			{"id": "furia", "nome": "Fúria", "acoes": [
				{"acao": "modificar", "papel": "chefe", "chave": "forca", "op": "multiplicar", "valor": 1.35, "duracao": -1},
				{"acao": "modificar", "papel": "chefe", "chave": "velocidade", "op": "multiplicar", "valor": 1.25, "duracao": -1},
				{"acao": "fenomeno", "fenomeno": "aura", "papel": "chefe", "raio": 2.5, "cor": str(boss.get("corpo", {}).get("cores", {}).get("emissao", "#ff5a1a"))},
				{"acao": "anunciar", "texto": "%s entra em fúria!" % boss.get("nome", "?"), "estilo": "legenda"}]}],
		"desfechos": [{"id": "caiu", "quando": {"tipo": "papel_derrotado", "papel": "chefe"}}]}


## Encontro que só monta o palco de um acontecimento: o cenário vem do "local" do evento
## e os participantes surgem pelo EventDirector (o runner não decide quem luta).
func event_encounter(def: Dictionary, opts: Dictionary = {}) -> Dictionary:
	var loc: Dictionary = def.get("local", {})
	var seed_value := int(loc.get("seed", hash(str(def.get("id", "evento"))) & 0x7FFFFFFF))
	var arena := arenas.generate(ProcRng.new(seed_value).sub("arena"), {"bioma": str(loc.get("bioma", ""))})
	if loc.has("nome"):
		arena.lugar = str(loc.nome)
		arena.nome = "%s — %s" % [str(loc.nome), str(arena.get("rotulo_bioma", ""))]
	var objs: Array = def.get("objetivos", [])
	return {
		"forja_encontro": 1, "seed": seed_value, "modo": "evento", "estrutura": "evento", "evento": def,
		"titulo": str(def.get("nome", "Acontecimento")), "premissa": str(def.get("descricao", "")),
		"escala": str(def.get("escala", "local")), "dificuldade": "", "fonte": "evento", "arena": arena, "lei": {},
		"jogador": {}, "aliados": [], "inimigos": [], "objetos": [],
		"objetivo": {"tipo": "evento", "texto": str(objs[0].get("texto", "")) if not objs.is_empty() else "Viva o acontecimento."},
		"orcamento": {}, "opcoes": opts.duplicate(true),
	}


## Pontos de abrigo: portas das casas e prédios do cenário (civis correm para cá).
static func shelters_for(arena: Dictionary) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for o in arena.get("obstaculos", []):
		if not str(o.get("tipo", "")) in ["casa", "predio"]:
			continue
		var p := Vector3(float(o.pos[0]), 0.0, float(o.pos[2]))
		var t: Array = o.get("tamanho", [3, 3, 3])
		var to_c := -p.normalized() if p.length() > 0.1 else Vector3.FORWARD
		out.append(p + to_c * (maxf(float(t[0]), float(t[2])) * 0.5 + 0.9))
	return out


## Escolhe quem luta: biblioteca, gerado ou mistura. Gerados são escalados ao orçamento.
func _cast(rng: ProcRng, roles: Array[String], budget: float, escala: String, fonte: String, hero: Dictionary, arena: Dictionary, hero_id: String) -> Array:
	var pool := library_pool(hero_id)
	var out := []
	var fixed_T := 0.0
	var gen_roles := []
	for i in roles.size():
		var use_lib := fonte == "minhas" or (fonte == "mistura" and rng.chance(0.5))
		if use_lib and not pool.is_empty():
			var d: Dictionary = registry.get_def(str(rng.pick(pool)))
			out.append({"def": d, "equipe": 1, "papel": roles[i], "origem": "biblioteca"})
			fixed_T += threat(d)
		else:
			gen_roles.append(i)
			out.append({})
	if gen_roles.is_empty():
		return out
	# Gera com força relativa 1, mede, e regenera escalado (mesma sub-seed → mesmo personagem).
	var raw_T := 0.0
	for i in gen_roles:
		var d := entities.generate(rng.sub("inimigo:%d" % i), {"papel": roles[i], "escala": escala, "rival": hero.nome, "lugar": arena.lugar})
		raw_T += threat(d)
	var remaining := maxf(budget - fixed_T, budget * 0.25)
	var s := clampf(remaining / maxf(raw_T, 0.001), 0.2, 8.0)
	for i in gen_roles:
		var d := entities.generate(rng.sub("inimigo:%d" % i), {"papel": roles[i], "escala": escala, "rival": hero.nome, "lugar": arena.lugar, "forca_rel": s})
		out[i] = {"def": d, "equipe": 1, "papel": roles[i], "origem": "gerado"}
	return out


## "Minhas criações": autoral, gerado e população. Exemplos e testes da FORJA só entram quando a
## opção "exemplos" vier ligada (anexo 04.1: demonstração não enche o seu jogo).
func library_pool(exclude_id: String = "") -> Array:
	var out := []
	for d in registry.list("entidade"):
		var tags: Array = d.get("tags", [])
		if d.id == exclude_id or "objeto" in tags or "alvo" in tags or "artefato" in tags:
			continue
		if not _include_examples and registry.is_demo(str(d.id)):
			continue
		out.append(d.id)
	return out


## Onda k da Sobrevivência (gerada sob demanda com sub-seed própria).
func wave(enc: Dictionary, k: int) -> Array:
	var rng := ProcRng.new(int(enc.seed)).sub("onda:%d" % k)
	var roles: Array[String] = []
	var n := mini(2 + k / 2, MAX_ACTIVE_ENEMIES - 1)
	for i in n:
		roles.append("capanga")
	if k % 3 == 2:
		roles.append("bruto")
	if k % 5 == 4:
		roles[0] = "chefe"
	var hero: Dictionary = enc.jogador.def
	var dif: Dictionary = lib.section("dificuldades").get(str(enc.get("dificuldade_id", "justa")), {"orcamento": 1.0})
	var budget := threat(hero) * float(dif.get("orcamento", 1.0)) * (0.55 + 0.14 * k)
	_include_examples = bool(enc.get("opcoes", {}).get("exemplos", true))
	var list := _cast(rng, roles, budget, str(enc.escala), str(enc.fonte), hero, enc.arena, str(enc.get("opcoes", {}).get("heroi_id", "")))
	var spawns: Array = enc.arena.spawns
	for i in list.size():
		var sp: Array = spawns[1 + (i + k) % (spawns.size() - 1)]
		list[i].pos = [sp[0] + rng.range_f(-1.5, 1.5), 0.0, sp[2] + rng.range_f(-1.5, 1.5)]
	return list


# ------------------------------------------------------------------ validação

func validate(enc: Dictionary) -> PackedStringArray:
	var p := PackedStringArray()
	if enc.is_empty():
		p.append("encontro vazio")
		return p
	for e in arenas.validate(enc.arena):
		p.append("arena: " + e)
	if str(enc.get("modo", "")) == "evento":
		if enc.get("evento", {}).get("participantes", []).is_empty():
			p.append("evento sem participantes")
		return p
	var hero: Dictionary = enc.jogador.def
	for e in _validate_def(hero):
		p.append("herói: " + e)
	if enc.modo == "batalha" and enc.inimigos.is_empty():
		p.append("batalha sem inimigos")
	var tags_present := {}
	for o in enc.objetos:
		for t in o.def.get("tags", []):
			tags_present[t] = o
	for e in enc.inimigos + enc.aliados + enc.objetos:
		if e.is_empty() or not e.has("def"):
			p.append("participante sem definição")
			continue
		for x in _validate_def(e.def):
			p.append("%s: %s" % [e.def.get("nome", "?"), x])
		if not e.has("pos"):
			p.append("%s sem posição" % e.def.get("nome", "?"))
	# Condição de vitória alcançável.
	for e in enc.inimigos:
		var d: Dictionary = e.def
		var pol: Dictionary = d.get("derrota", {})
		if str(pol.get("politica", "")) == "retorno":
			var cond: Dictionary = pol.get("condicao", {})
			if str(cond.get("tipo", "")) == "proximidade_tag":
				var tag := str(cond.get("tag", ""))
				var holder: Variant = tags_present.get(tag)
				var from_companions := false
				for c in d.get("acompanhantes", []):
					var cd := registry.get_def(str(c.get("entidade", "")))
					if tag in cd.get("tags", []) and str(cd.get("derrota", {}).get("politica", "")) == "morrer":
						from_companions = true
				for c in d.get("itens_iniciais", []):
					var idf := registry.get_def(str(c.get("item", "")))
					if tag in idf.get("tags", []):
						from_companions = true
				if holder == null and not from_companions:
					p.append("%s volta sempre: artefato '%s' ausente" % [d.nome, tag])
				elif holder != null and str(holder.def.get("derrota", {}).get("politica", "")) != "morrer":
					p.append("artefato de %s não pode ser destruído" % d.nome)
	var budget: Dictionary = enc.get("orcamento", {})
	if enc.modo == "batalha" and float(budget.get("inimigos", 0.0)) <= 0.0:
		p.append("orçamento de ameaça zerado")
	return p


func _validate_def(d: Dictionary) -> PackedStringArray:
	if str(d.get("canon", "")) == "gerado":
		return entities.validate(d, registry)
	var out := DefTypes.validate(d)
	for pid in d.get("poderes", []):
		var pd: Dictionary = registry.get_def(str(pid)) if typeof(pid) == TYPE_STRING else pid
		if pd.is_empty():
			out.append("poder ausente %s" % pid)
			continue
		var pi := PowerInstance.build(pd, registry, EntityState.new())
		for r in pi.report:
			for e in r.erros:
				out.append("poder %s/%s: %s" % [pd.nome, r.verbo, e.msg])
	return out


## Estimativa de ameaça para orçamento (não é "nível": só serve para equilibrar a geração).
func threat(d: Dictionary) -> float:
	var universe := registry.get_def(str(d.get("universo", "base:universo.exemplos")))
	var preset: Dictionary = universe.get("propriedades_padrao", {}).get(str(d.get("preset_propriedades", "humanoide")), {})
	var props: Dictionary = d.get("propriedades", {})
	var integ := _pv(props, preset, "integridade_max", 500.0)
	var res := _pv(props, preset, "resistencia", 20.0)
	var forca := _pv(props, preset, "forca", 30.0)
	var offense := forca * 1.2
	for pid in d.get("poderes", []):
		var pd: Dictionary = registry.get_def(str(pid)) if typeof(pid) == TYPE_STRING else pid
		var gp: Dictionary = pd.get("propriedades_concedidas", {})
		var regen := float(gp.get("energia", {}).get("regen", 0.0))
		var pot := float(pd.get("parametros", {}).get("potencia", 1.0))
		offense += regen * pot * 0.9 + float(gp.get("energia_max", {}).get("base", 0.0)) * 0.04
	return sqrt(maxf(1.0, integ * (1.0 + res / 100.0)) * maxf(1.0, offense))


func _pv(props: Dictionary, preset: Dictionary, k: String, default: float) -> float:
	if props.has(k):
		var v: Variant = props[k]
		return float(v.get("base", default)) if typeof(v) == TYPE_DICTIONARY else float(v)
	return float(preset.get(k, {}).get("base", default))


func _sum_threat(list: Array) -> float:
	var s := 0.0
	for e in list:
		if e.has("def"):
			s += threat(e.def)
	return s


## Validação por simulação: roda o confronto headless com o herói controlado pela IA
## e confirma que há engajamento real (ninguém preso, ambos os lados causam dano).
func simulate(enc: Dictionary, seconds: float = 25.0) -> Dictionary:
	var w := SimWorld.new(registry)
	var runner := EncounterRunner.new()
	runner.setup(w, enc, "ia")
	var dmg := {0: 0.0, 1: 0.0}
	var on_dmg := func(_t: EntityState, amount: float, src: EntityState, _c: String) -> void:
		if src != null and dmg.has(src.team):
			dmg[src.team] += amount
	w.bus.damaged.connect(on_dmg)
	var steps := int(seconds * 30.0)
	for i in steps:
		w.step(w.clock.step(1.0 / 30.0))
		runner.tick(1.0 / 30.0)
		if runner.status != "em_andamento":
			break
	var res := {"dano_jogador": dmg[0], "dano_inimigos": dmg[1], "status": runner.status, "tempo": w.clock.time,
		"engajou": dmg[0] > 0.0 and dmg[1] > 0.0}
	runner.dispose()
	w.dispose()
	return res
