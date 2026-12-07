class_name EventGenerator
extends RefCounted
## Gera acontecimentos completos ("Quero ser surpreendido enquanto jogo"): escolhe um tipo,
## um lugar habitado, quem chega, quem defende, quem se aproveita, e monta etapas, objetivos,
## desfechos e consequências com textos da biblioteca. O resultado é um "evento" comum:
## valida, joga, salva e edita como qualquer outro.

var lib: ProcLibrary
var registry: ContentRegistry
var entities: EntityGenerator


func _init(p_registry: ContentRegistry, p_lib: ProcLibrary = null) -> void:
	registry = p_registry
	lib = p_lib if p_lib != null else ProcLibrary.shared()
	entities = EntityGenerator.new(lib)
	entities.powers.registry = p_registry


## opts: tipo ("chegada" | "invasao" | ""), fonte ("minhas" | "gerado" | "mistura")
func generate(seed_value: int, opts: Dictionary = {}) -> Dictionary:
	var rng := ProcRng.new(seed_value).sub("evento")
	var cfg: Dictionary = lib.data.get("eventos_procedurais", {})
	var kinds: Array = cfg.keys()
	kinds.sort()
	var kind := str(opts.get("tipo", ""))
	if not cfg.has(kind):
		kind = str(rng.pick(kinds)) if not kinds.is_empty() else "chegada"
	var k: Dictionary = cfg.get(kind, {})
	var lugar := str(rng.pick(lib.data.get("lugares", ["Lugar"])))
	var fonte := str(opts.get("fonte", "mistura"))
	# --- quem
	var heroes := _pick_library(rng.sub("herois"), ["heroi"], 3, fonte)
	if heroes.size() < 2:
		for i in 2 - heroes.size():
			heroes.append(entities.generate(rng.sub("heroi:%d" % i), {"papel": "heroi", "escala": "super", "lugar": lugar}))
	var threat_def := entities.generate(rng.sub("ameaca"), {"papel": "chefe", "escala": str(k.get("escala_ameaca", "lendario")), "lugar": lugar, "rival": "a cidade",
		"forca_rel": float(k.get("forca_ameaca", 2.2))})
	threat_def.derrota = {"politica": "incapacitar", "segundos": 25, "restaurar": 0.3}
	var vil: Dictionary = {}
	if rng.chance(float(k.get("chance_vilao", 0.6))):
		var vl := _pick_library(rng.sub("vilao"), ["vilao"], 1, fonte)
		vil = vl[0] if not vl.is_empty() else entities.generate(rng.sub("vilao_g"), {"papel": "bruto", "escala": "super", "lugar": lugar})
	var vars := {"lugar": lugar, "ameaca": threat_def.nome, "vilao": vil.get("nome", ""), "heroi": heroes[0].get("nome", "?")}
	var parts := []
	for i in heroes.size():
		var hd: Dictionary = heroes[i]
		parts.append({"papel": "herois", "entidade": hd if hd.get("canon", "") == "gerado" else str(hd.id), "equipe": 0, "tags_extra": ["heroi"],
			"comportamento": "observar", "posicao": {"tipo": "ponto", "valor": [-6.0 + 6.0 * i, 0, 11.0 + rng.range_f(-2, 2)]}})
	parts.append({"papel": "civis", "entidade": "base:entidade.habitante", "equipe": 3, "quantidade": rng.range_i(6, 10), "posicao": {"tipo": "anel", "raio": 19, "centro": [0, 0, 4]}})
	var minions := []
	if kind == "invasao":
		var cap := entities.generate(rng.sub("capanga"), {"papel": "capanga", "escala": "super", "lugar": lugar, "rival": heroes[0].nome, "forca_rel": 0.8})
		minions = [{"papel": "invasores", "entidade": cap, "equipe": 1, "quantidade": rng.range_i(3, 5), "surgir": "depois", "posicao": {"tipo": "anel", "raio": 6, "centro": [0, 0, -10], "angulo": rng.range_f(0, TAU)}}]
		parts.append_array(minions)
		var guard := entities.generate(rng.sub("guarda"), {"papel": "duelista", "escala": "humano", "lugar": lugar, "forca_rel": 0.7})
		parts.append({"papel": "guarda", "entidade": guard, "equipe": 0, "quantidade": 3, "surgir": "depois", "tags_extra": ["heroi"], "posicao": {"tipo": "anel", "raio": 4, "centro": [0, 0, 18]}})
	parts.append({"papel": "chegante", "entidade": threat_def, "equipe": 1, "surgir": "depois", "posicao": {"tipo": "ceu", "centro": [0, 0, -8], "altura": 20}})
	if not vil.is_empty():
		parts.append({"papel": "vilao", "entidade": vil if vil.get("canon", "") == "gerado" else str(vil.id), "equipe": 2, "surgir": "depois", "comportamento": "explorar",
			"posicao": {"tipo": "ponto", "valor": [18, 0, -14]}})
	var t := func(key: String) -> String: return lib.fill(str(rng.pick(k.get(key, ["..."]))), vars)
	var stages := [
		{"id": "presagio", "nome": "Presságio", "acoes": [{"acao": "clima", "clima": str(rng.pick(["ceu_escuro", "tempestade", "cinzas"])), "transicao": 4},
			{"acao": "anunciar", "texto": t.call("presagio"), "estilo": "titulo", "duracao": 4}, {"acao": "tremor", "intensidade": 0.4, "duracao": 2.0},
			{"acao": "reacao", "tag": "civil", "comportamento": "observar"}],
			"saidas": [{"quando": {"tipo": "etapa_tempo", "etapa": "presagio", "apos": 5}, "para": "chegada"}]},
		{"id": "chegada", "nome": "Chegada", "acoes": [{"acao": "fenomeno", "fenomeno": str(k.get("fenomeno", "rasgo_ceu")), "ponto": [0, 22, -8], "raio": 8, "cor": str(threat_def.corpo.cores.get("emissao", "#b04dff"))},
			{"acao": "camera", "modo": "olhar", "ponto": [0, 9, -8], "duracao": 3.5}, {"acao": "surgir", "papel": "chegante"}] + ([{"acao": "surgir", "papel": "invasores"}] if kind == "invasao" else []),
			"saidas": [{"quando": {"tipo": "ou", "condicoes": [{"tipo": "no_chao", "papel": "chegante"}, {"tipo": "etapa_tempo", "etapa": "chegada", "apos": 4}]}, "para": "impacto"}]},
		{"id": "impacto", "nome": "Impacto", "acoes": [{"acao": "dano_area", "papel": "chegante", "raio": 7, "dano": 90, "empurrao": 18, "poupar_papel": "chegante"},
			{"acao": "fala", "quem": "chegante", "texto": t.call("fala_chegada")}, {"acao": "reacao", "tag": "civil", "comportamento": "civil"},
			{"acao": "reacao", "papel": "herois", "comportamento": "intervir"}],
			"saidas": [{"quando": {"tipo": "etapa_tempo", "etapa": "impacto", "apos": 8}, "para": "virada"}]},
		{"id": "virada", "nome": "Virada", "acoes": ([{"acao": "surgir", "papel": "vilao"}, {"acao": "fala", "quem": "vilao", "texto": t.call("fala_vilao")}] if not vil.is_empty() else [])
			+ ([{"acao": "surgir", "papel": "guarda"}, {"acao": "anunciar", "texto": t.call("mobilizacao"), "estilo": "legenda"}] if kind == "invasao" else []),
			"saidas": [{"quando": {"tipo": "propriedade", "papel": "chegante", "chave": "integridade", "fracao_abaixo": 0.4}, "para": "furia"}]},
		{"id": "furia", "nome": "Fúria", "acoes": [{"acao": "fala", "quem": "chegante", "texto": t.call("fala_furia")},
			{"acao": "modificar", "papel": "chegante", "chave": "forca", "op": "multiplicar", "valor": 1.35, "duracao": -1},
			{"acao": "fenomeno", "fenomeno": "aura", "papel": "chegante", "raio": 3, "cor": "#ff3df0"}]},
	]
	var name_ev := lib.fill(str(rng.pick(k.get("nomes", ["Algo chega a {lugar}"]))), vars)
	var place_cons := {"tipo": "destruir_local", "local": lugar}
	var def := {
		"id": ProcRng.hex_id("gen:evento.", seed_value, name_ev), "tipo": "evento", "schema_version": DefTypes.SCHEMA_VERSION, "revision": 1,
		"nome": name_ev, "descricao": lib.fill(str(k.get("descricao", "Algo grande acontece em {lugar}.")), vars), "tags": ["gerado", kind],
		"escala": "urbano", "nivel_simulacao": "detalhado", "duracao": float(k.get("duracao", 200)), "desfecho_tempo": "ameaca_parte",
		"local": {"nome": lugar, "bioma": "cidade", "seed": int(rng.range_i(1, 999999)), "centro": [0, 0, 0]},
		"gatilho": {"tipo": "manual"}, "equipes": {"herois": 0, "invasor": 1, "vilao": 2, "civis": 3},
		"relacoes": [["herois", "civis", "aliado"], ["vilao", "invasor", "neutro"]],
		"participantes": parts, "inicio": ["presagio"], "etapas": stages,
		"objetivos": [{"id": "civis", "texto": "Proteger os habitantes de %s" % lugar, "para": "herois",
			"cumprido": {"tipo": "e", "condicoes": [{"tipo": "papel_derrotado", "papel": "chegante"}, {"tipo": "papel_fracao_ativa", "papel": "civis", "acima": 0.5}]}}],
		"desfechos": [
			{"id": "ameaca_derrotada", "nome": "A ameaça cai", "quando": {"tipo": "papel_derrotado", "papel": "chegante"}, "resultado_jogador": "vitoria",
				"texto": t.call("fim_vitoria"), "sentimentos": {"herois": "vitoria_amarga", "civis": "gratidao", "chegante": "rancor", "vilao": "frustracao"},
				"acoes": [{"acao": "partir", "papel": "chegante"}, {"acao": "clima", "clima": "limpo", "transicao": 5}],
				"consequencias": [place_cons.merged({"fracao": 0.3}), {"tipo": "relacao", "a": "chegante", "b": "herois", "valor": "rival"}, {"tipo": "variavel", "nome": "esperanca", "somar": 0.15}]},
			{"id": "lugar_devastado", "nome": "%s devastada" % lugar, "resultado_jogador": "derrota",
				"quando": {"tipo": "ou", "condicoes": [{"tipo": "papel_fracao_ativa", "papel": "civis", "abaixo": 0.2}, {"tipo": "papel_derrotado", "papel": "herois"}]},
				"texto": t.call("fim_derrota"), "sentimentos": {"herois": "culpa", "civis": "medo", "vilao": "triunfo"},
				"acoes": [{"acao": "partir", "papel": "chegante"}, {"acao": "clima", "clima": "cinzas", "transicao": 5}],
				"consequencias": [place_cons.merged({"fracao": 0.8}), {"tipo": "variavel", "nome": "medo", "somar": 0.4}]},
			{"id": "ameaca_parte", "nome": "Partiu", "resultado_jogador": "concluido", "texto": t.call("fim_tempo"), "sentimentos": {"*": "alivio_inquieto"},
				"acoes": [{"acao": "partir", "papel": "chegante"}], "consequencias": [place_cons.merged({"fracao": 0.5})]}],
		"gerado_por": {"gerador": "EventGenerator", "versao": 1, "seed": seed_value, "tipo": kind},
	}
	return def


## Personagens da biblioteca do usuário (e exemplos) com uma das tags pedidas.
func _pick_library(rng: ProcRng, tags: Array, n: int, fonte: String) -> Array:
	if fonte == "gerado" or registry == null:
		return []
	var pool := []
	for d in registry.list("entidade"):
		var dt: Array = d.get("tags", [])
		if "objeto" in dt or "civil" in dt or "invocacao" in dt or "cosmico" in dt:
			continue
		for t in tags:
			if t in dt:
				pool.append(d)
				break
	pool.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
	return rng.shuffle(pool).slice(0, n)


func validate(def: Dictionary) -> PackedStringArray:
	var p := DefTypes.validate(def)
	if def.get("participantes", []).is_empty():
		p.append("sem participantes")
	for part in def.get("participantes", []):
		var spec: Variant = part.get("entidade", "")
		if typeof(spec) == TYPE_DICTIONARY:
			for e in entities.validate(spec, registry):
				p.append("%s: %s" % [part.get("papel", "?"), e])
		elif registry != null and registry.get_def(str(spec)).is_empty():
			p.append("%s: entidade ausente %s" % [part.get("papel", "?"), spec])
	if def.get("desfechos", []).is_empty():
		p.append("sem desfechos")
	return p
