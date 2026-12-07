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


func _init(p_registry: ContentRegistry, p_lib: ProcLibrary = null) -> void:
	registry = p_registry
	lib = p_lib if p_lib != null else ProcLibrary.shared()
	entities = EntityGenerator.new(lib)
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
	for i in int(opts.get("aliados", 0)):
		var a := entities.generate(rng.sub("aliado:%d" % i), {"papel": "duelista", "escala": escala, "rival": "?", "lugar": arena.lugar, "forca_rel": 0.6})
		allies.append({"def": a, "equipe": 0})
		budget += threat(a) * 0.9
	# --- estrutura do confronto
	var enemies := []
	var objects := []
	var estrutura := "sobrevivencia"
	var boss_name := ""
	if modo == "batalha":
		estrutura = str(rng.weighted({"duelo": 1.0, "chefe": 1.4, "bando": 0.9, "chefe_artefato": 0.8}))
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
	if modo == "sobrevivencia":
		objective = {"tipo": "sobreviver", "texto": "Sobreviva a %d ondas." % int(opts.get("ondas", 10)), "ondas": int(opts.get("ondas", 10))}
	var title := "%s — %s" % [arena_name, {"duelo": "Duelo", "chefe": "Chefe", "bando": "Bando", "chefe_artefato": "O Artefato", "sobrevivencia": "Sobrevivência"}.get(estrutura, "")]
	return {
		"forja_encontro": 1, "seed": seed_value, "modo": modo, "estrutura": estrutura, "titulo": title, "premissa": premise,
		"escala": escala, "dificuldade": dif.get("rotulo", ""), "dificuldade_id": str(opts.get("dificuldade", "justa")), "fonte": fonte,
		"arena": arena, "lei": law, "jogador": hero_entry, "aliados": allies, "inimigos": enemies, "objetos": objects,
		"objetivo": objective, "orcamento": {"heroi": hero_T, "alvo": budget, "inimigos": _sum_threat(enemies)},
		"opcoes": opts.duplicate(true),
	}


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


func library_pool(exclude_id: String = "") -> Array:
	var out := []
	for d in registry.list("entidade"):
		var tags: Array = d.get("tags", [])
		if d.id == exclude_id or "objeto" in tags or "alvo" in tags or "artefato" in tags:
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
