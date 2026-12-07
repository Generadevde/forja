class_name PowerGenerator
extends RefCounted
## Gera poderes usando SOMENTE os verbos (grafos) e operações que já existem na biblioteca.
## O resultado é uma definição "poder" comum: compila, joga, salva e edita na Forja.

const VERB_GRAPHS := {
	"condensar": "base:grafo.condensar", "projetar": "base:grafo.projetar", "revestir": "base:grafo.revestir",
	"moldar": "base:grafo.moldar", "sustentar": "base:grafo.sustentar", "redirecionar": "base:grafo.redirecionar",
	"dissipar": "base:grafo.dissipar", "detonar": "base:grafo.detonar",
}
const VERB_LABELS := {
	"condensar": "Condensar", "projetar": "Projetar", "revestir": "Revestir", "moldar": "Moldar",
	"sustentar": "Sustentar", "redirecionar": "Redirecionar", "dissipar": "Dissipar", "detonar": "Detonar",
}
const SHAPES := {
	"esfera": {"rotulo": "Esfera", "raio_base": 0.24, "raio_mult": 1.0, "dano_mult": 1.0, "velocidade_mult": 1.0, "visual": "esfera"},
	"lanca": {"rotulo": "Lança", "raio_base": 0.24, "raio_mult": 0.55, "dano_mult": 1.35, "velocidade_mult": 1.6, "perfura": 1, "visual": "lanca"},
	"lamina": {"rotulo": "Lâmina", "raio_base": 0.24, "raio_mult": 1.25, "dano_mult": 1.15, "velocidade_mult": 1.25, "perfura": 1, "visual": "lamina"},
	"muralha": {"rotulo": "Muralha", "raio_base": 0.24, "raio_mult": 1.0, "dano_mult": 0.5, "velocidade_mult": 0.6, "bloqueia": true, "largura": 3.2, "altura": 2.4, "absorcao": 0.6, "visual": "muralha"},
}

var lib: ProcLibrary


func _init(p_lib: ProcLibrary = null) -> void:
	lib = p_lib if p_lib != null else ProcLibrary.shared()


## opts: tema (id ou ""), escala (id), forca_rel (multiplicador 0.2–40).
func generate(rng: ProcRng, opts: Dictionary = {}) -> Dictionary:
	var temas := lib.section("temas")
	var tema_id := str(opts.get("tema", ""))
	if not temas.has(tema_id):
		tema_id = str(rng.pick(temas.keys()))
	var t: Dictionary = temas[tema_id]
	var escala: Dictionary = lib.section("escalas").get(str(opts.get("escala", "super")), {"mult": 1.0, "intensidade_max": 1.0})
	var rel := float(opts.get("forca_rel", 1.0)) * float(escala.get("mult", 1.0))
	var nucleo := str(rng.pick(t.nucleos))
	var nome := "%s %s" % [nucleo, rng.pick(t.adjetivos)]
	var cor := str(rng.pick(t.cores))
	# --- verbos: o núcleo jogável sempre existe (carregar + uma forma de causar efeito)
	var weights: Dictionary = t.verbos
	var chosen: Array[String] = []
	var melee := bool(t.get("corpo_a_corpo", false))
	if melee:
		chosen.append_array(["revestir", "detonar"])
	else:
		chosen.append_array(["condensar", "projetar"])
	var extras := rng.range_i(1, 3)
	for i in extras:
		var w := weights.duplicate()
		for c in chosen:
			w.erase(c)
		if w.is_empty():
			break
		var v := str(rng.weighted(w))
		if not v.is_empty() and not v in chosen:
			chosen.append(v)
	# moldar e sustentar sem massa na mão não fazem sentido: garantem condensar
	if ("moldar" in chosen or "sustentar" in chosen) and not "condensar" in chosen:
		chosen.push_front("condensar")
	var order := ["condensar", "projetar", "revestir", "moldar", "sustentar", "redirecionar", "dissipar", "detonar"]
	chosen.sort_custom(func(a, b): return order.find(a) < order.find(b))
	# --- formas coerentes com os verbos
	var formas := {}
	for s in t.formas:
		formas[s] = SHAPES[s].duplicate(true)
	if "sustentar" in chosen and not formas.has("muralha") and rng.chance(0.5):
		formas["muralha"] = SHAPES.muralha.duplicate(true)
	if formas.is_empty():
		formas["esfera"] = SHAPES.esfera.duplicate(true)
	var shape_list: Array = formas.keys()
	# --- números (escalados pela força relativa, sempre finitos)
	var energy_max := roundf(rng.range_f(220, 340) * rel)
	var regen := roundf(rng.range_f(t.regen[0], t.regen[1]) * rel * 10.0) / 10.0
	var vel := roundf(rng.range_f(t.velocidade[0], t.velocidade[1]))
	var pot := snappedf(rng.range_f(t.potencia[0], t.potencia[1]), 0.05)
	var verbos := []
	for v in chosen:
		var entry := {"id": v, "nome": VERB_LABELS[v], "icone": v, "grafo": VERB_GRAPHS[v]}
		match v:
			"condensar": entry.params = {"taxa": roundf(rng.range_f(85, 140) * rel), "inicial": maxf(4.0, roundf(6 * rel)), "forma": shape_list[0]}
			"revestir": entry.params = {"taxa": roundf(rng.range_f(80, 130) * rel), "bonus_forca": snappedf(rng.range_f(0.5, 1.1), 0.05), "bonus_resistencia": snappedf(rng.range_f(0.2, 0.6), 0.05)}
			"projetar": entry.params = {"disparo_rapido": maxf(6.0, roundf(12 * rel))}
			"sustentar": entry.params = {"duracao": roundf(rng.range_f(5, 9))}
		verbos.append(entry)
	var props := {
		"energia_max": {"tipo": "float", "base": energy_max, "min": 1, "teto": "sem_teto", "rotulo": "Energia máxima"},
		"energia": {"tipo": "float", "base": energy_max, "min": 0, "max_de": "energia_max", "regen": regen, "rotulo": nucleo, "cor": cor, "barra": true, "ordem": 1},
	}
	if "revestir" in chosen or "detonar" in chosen:
		props["revestimento"] = {"tipo": "float", "base": 0, "min": 0, "max": roundf(200 * rel), "regen": -roundf(7 * rel * 10.0) / 10.0, "rotulo": "Revestimento", "cor": "#ff9a3d", "barra": "revestir" in chosen, "ordem": 2}
	var def := {
		"id": ProcRng.hex_id("gen:poder.", rng.seed_value, nome), "tipo": "poder", "schema_version": DefTypes.SCHEMA_VERSION, "revision": 1,
		"nome": nome, "descricao": "Poder gerado (tema %s). Usa só verbos existentes: %s." % [t.get("rotulo", tema_id), ", ".join(PackedStringArray(chosen.map(func(x): return VERB_LABELS[x])))],
		"tags": ["gerado", tema_id], "cor": cor, "reserva": "energia",
		"gerado_por": {"gerador": "PowerGenerator", "versao": 1, "seed": rng.seed_value, "tema": tema_id},
		"propriedades_concedidas": props,
		"intensidade_min": 0.15, "intensidade_max": float(escala.get("intensidade_max", 1.0)), "intensidade_inicial": 0.7,
		"energia_referencia": roundf(25 * rel), "massa_max": roundf(400 * rel), "vida_projetil": 3.5, "lentidao_canalizando": 0.7,
		"verbo_padrao": chosen[0], "verbo_primario": "projetar" if "projetar" in chosen else "", "verbo_impacto": "projetar" if "projetar" in chosen else "",
		"colisao_cenario": {"acao": t.get("colisao", "dissipar"), "potencia": 0.45, "empurrao": 0.15, "raio_base": 0.8, "raio_por_unidade": 0.02 / maxf(rel, 0.01)},
		"formas": formas,
		"parametros": {"potencia": pot, "velocidade": vel, "duracao": 7},
		"verbos": verbos,
		"aplicacoes": _apps(chosen, shape_list, rng),
	}
	return def


func _apps(chosen: Array[String], shapes: Array, rng: ProcRng) -> Array:
	var apps := []
	if "condensar" in chosen and "projetar" in chosen:
		apps.append({"id": "carga", "nome": "Carga", "passos": [{"verbo": "condensar", "modo": "segurar"}, {"verbo": "projetar"}]})
		for s in shapes:
			if s != "esfera" and s != "muralha" and "moldar" in chosen:
				apps.append({"id": "molde_" + s, "nome": SHAPES[s].rotulo, "passos": [{"verbo": "condensar", "modo": "segurar"}, {"verbo": "moldar", "params": {"forma": s}}, {"verbo": "projetar"}]})
				break
	if "revestir" in chosen:
		apps.append({"id": "revestir", "nome": "Revestir", "passos": [{"verbo": "revestir", "modo": "segurar"}]})
	if "sustentar" in chosen and "condensar" in chosen:
		if "muralha" in shapes and "moldar" in chosen:
			apps.append({"id": "muralha", "nome": "Muralha", "passos": [{"verbo": "condensar", "modo": "segurar"}, {"verbo": "moldar", "params": {"forma": "muralha"}}, {"verbo": "sustentar", "params": {"alcance": 4}}]})
		else:
			apps.append({"id": "mina", "nome": "Mina", "passos": [{"verbo": "condensar", "modo": "segurar"}, {"verbo": "sustentar"}]})
	if "detonar" in chosen:
		apps.append({"id": "detonar", "nome": "Detonar", "passos": [{"verbo": "detonar"}]})
	if "redirecionar" in chosen and apps.size() < 5:
		apps.append({"id": "guiar", "nome": "Guiar", "passos": [{"verbo": "redirecionar", "modo": "segurar"}]})
	if "dissipar" in chosen and apps.size() < 5:
		apps.append({"id": "recolher", "nome": "Recolher", "passos": [{"verbo": "dissipar"}]})
	return apps.slice(0, 5)


## Validação funcional: compila todos os verbos, confere aplicações e capacidade de causar efeito.
func validate(def: Dictionary, registry: ContentRegistry) -> PackedStringArray:
	var problems := DefTypes.validate(def)
	var dummy := EntityState.new()
	var pi := PowerInstance.build(def, registry, dummy)
	for r in pi.report:
		for e in r.erros:
			problems.append("verbo %s: %s" % [r.verbo, e.msg])
	var offensive := false
	for role in ["ataque_distancia", "explosao", "fortalecer"]:
		if not pi.verbs_with_role(role).is_empty():
			offensive = true
	if not offensive:
		problems.append("poder sem nenhuma forma de causar efeito")
	for a in def.get("aplicacoes", []):
		for s in a.get("passos", []):
			if not pi.verbs.has(str(s.get("verbo", ""))):
				problems.append("aplicação %s usa verbo ausente %s" % [a.get("id"), s.get("verbo")])
	for k in def.get("propriedades_concedidas", {}):
		var b := float(def.propriedades_concedidas[k].get("base", 0.0))
		if not is_finite(b):
			problems.append("propriedade %s não finita" % k)
	return problems
