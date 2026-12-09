class_name EntityGenerator
extends RefCounted
## Gera personagens coerentes: corpo, cores do tema, propriedades pela escala e papel,
## personalidade, origem, motivo e (opcionalmente) poder gerado pelos mesmos verbos.

const SKIN := ["#f1c9a5", "#e0ac7e", "#c4906c", "#a46e4c", "#7d4f35", "#5b3826", "#d8b59a", "#b98a6a"]
const CLOTH := ["#1b1820", "#2a2630", "#3a3440", "#2b2f3a", "#3b2a22", "#24302a", "#3a2230", "#4a4a52"]
const HAIR_COLORS := ["#121015", "#2a1c12", "#5a3a22", "#8a6a3a", "#c9c2b8", "#e8e0d0", "#7a2222"]
const HAIR := ["espetado", "raspado", "longo", "coque", "curto"]
const TRAITS := ["orgulhoso", "calculista", "impulsivo", "leal", "cruel", "honrado", "sarcástico", "silencioso", "teimoso", "curioso", "rancoroso", "protetor"]

var lib: ProcLibrary
var powers: PowerGenerator


func _init(p_lib: ProcLibrary = null) -> void:
	lib = p_lib if p_lib != null else ProcLibrary.shared()
	powers = PowerGenerator.new(lib)


## opts: papel, escala, tema, forca_rel, rival (nome), lugar, equipe.
func generate(rng: ProcRng, opts: Dictionary = {}) -> Dictionary:
	var papel_id := str(opts.get("papel", "duelista"))
	var papel: Dictionary = lib.section("papeis").get(papel_id, {"mult": 1.0, "altura_mult": [1, 1], "poder_chance": 1.0, "peso_visual": 1.0})
	var esc_id := str(opts.get("escala", "super"))
	var escala: Dictionary = lib.section("escalas").get(esc_id, {"mult": 1.0, "altura": [1.65, 2.0]})
	var rel := float(opts.get("forca_rel", 1.0))
	var m := float(escala.get("mult", 1.0)) * float(papel.get("mult", 1.0)) * rel
	var nome := lib.name_for(rng.sub("nome"))
	# --- poder (mesmos verbos da Forja)
	var power: Dictionary = {}
	var tema := str(opts.get("tema", ""))
	if rng.chance(float(papel.get("poder_chance", 1.0))):
		power = powers.generate(rng.sub("poder"), {"tema": tema, "escala": esc_id, "forca_rel": float(papel.get("mult", 1.0)) * rel, "arquetipo": str(opts.get("arquetipo", ""))})
		tema = str(power.get("gerado_por", {}).get("tema", tema))
	var temas := lib.section("temas")
	var t: Dictionary = temas.get(tema, {})
	var nucleo := str(rng.pick(t.get("nucleos", ["Força"])))
	var titulos: Array = lib.section("titulos").get(papel_id, ["o Desconhecido"])
	var titulo := lib.fill(str(rng.pick(titulos)), {"nucleo": nucleo})
	# --- corpo
	var h_range: Array = escala.get("altura", [1.65, 2.0])
	var hm: Array = papel.get("altura_mult", [1.0, 1.0])
	var altura := snappedf(rng.range_f(h_range[0], h_range[1]) * rng.range_f(hm[0], hm[1]), 0.01)
	var peso := float(papel.get("peso_visual", 1.0))
	var detail := str(rng.pick(t.get("cores", ["#d0152d"])))
	var corpo := {
		"altura": altura, "largura": snappedf(rng.range_f(0.9, 1.15) * peso, 0.01), "musculatura": snappedf(clampf(rng.range_f(0.3, 0.9) * peso, 0.0, 1.0), 0.01),
		"cabeca": snappedf(rng.range_f(0.92, 1.08), 0.01), "bracos": snappedf(rng.range_f(0.95, 1.1), 0.01), "pernas": snappedf(rng.range_f(0.95, 1.08), 0.01),
		"capa": rng.chance(0.35 if papel_id != "chefe" else 0.7), "ombreiras": rng.chance(0.45 * peso), "cabelo": str(rng.pick(HAIR)),
		"cores": {"pele": str(rng.pick(SKIN)), "roupa": str(rng.pick(CLOTH)), "roupa2": str(rng.pick(CLOTH)), "detalhe": detail,
			"cabelo": str(rng.pick(HAIR_COLORS)), "emissao": str(power.get("cor", detail))},
	}
	# --- propriedades pela escala × papel
	var props := {
		"integridade_max": {"base": roundf(rng.range_f(420, 560) * m)},
		"integridade": {"base": roundf(rng.range_f(420, 560) * m)},
		"forca": {"base": roundf(rng.range_f(24, 40) * m), "teto": "sem_teto"},
		"resistencia": {"base": roundf(rng.range_f(10, 35) * sqrt(m))},
		"velocidade": {"base": snappedf(rng.range_f(5.6, 7.2) * (0.92 if peso > 1.2 else 1.0), 0.1)},
		"massa": {"base": snappedf(peso * altura / 1.8, 0.05)},
	}
	props.integridade.base = props.integridade_max.base
	# Dicas do molde de arquétipo (corpo, atributos, temperamento) — tudo dado editável.
	var arq := str(power.get("gerado_por", {}).get("arquetipo", ""))
	var tpl: Dictionary = lib.section("arquetipos").get(arq, {})
	var trng := rng.sub("molde")
	for k in tpl.get("propriedades", {}):
		var r: Array = tpl.propriedades[k]
		props[k] = {"base": snappedf(trng.range_f(float(r[0]), float(r[1])), 0.1)}
	if tpl.get("corpo", {}).has("capa"):
		corpo.capa = trng.chance(float(tpl.corpo.capa))
	# --- personalidade e história
	var aggr := clampf(rng.range_f(0.3, 0.95) + (0.15 if papel_id in ["capanga", "bruto"] else 0.0), 0.0, 1.0)
	var pers := {
		"agressividade": snappedf(aggr, 0.01), "cautela": snappedf(rng.range_f(0.1, 0.8), 0.01),
		"paciencia": snappedf(rng.range_f(0.2, 0.9) if papel_id != "capanga" else rng.range_f(0.1, 0.4), 0.01),
		"tracos": rng.shuffle(TRAITS).slice(0, 2),
	}
	for k in tpl.get("personalidade", {}):
		var pr: Array = tpl.personalidade[k]
		pers[k] = snappedf(trng.range_f(float(pr[0]), float(pr[1])), 0.01)
	var hist := lib.section("historia")
	var lugar := str(opts.get("lugar", rng.pick(lib.data.get("lugares", ["Lugar Nenhum"]))))
	var rival := str(opts.get("rival", "um velho inimigo"))
	var origem := lib.fill(str(rng.pick(hist.get("origens", ["surgiu do nada"]))), {"lugar": lugar, "nucleo": nucleo.to_lower()})
	var motivo := lib.fill(str(rng.pick(hist.get("motivos", ["procura um motivo"]))), {"rival": rival, "lugar": lugar})
	var derrota := {"politica": "morrer", "nota": "fora de combate"}
	if papel_id in ["chefe", "heroi"]:
		derrota = {"politica": "incapacitar", "segundos": 6, "restaurar": 0.5}
	var def := {
		"id": ProcRng.hex_id("gen:entidade.", rng.seed_value, nome), "tipo": "entidade", "schema_version": DefTypes.SCHEMA_VERSION, "revision": 1,
		"nome": nome, "titulo": titulo,
		"descricao": "%s %s. %s." % [nome, origem, motivo[0].to_upper() + motivo.substr(1)],
		"tags": ["gerado", papel_id, tema] + (["arquetipo", arq] if not arq.is_empty() else []),
		"universo": "base:universo.exemplos", "canon": "gerado", "origem": "gerado",
		"identidade": {"origem": origem, "motivo": motivo, "lugar": lugar, "biografia": "%s %s, e %s." % [nome, origem, motivo], "tracos": pers.tracos},
		"corpo": corpo, "poderes": [power] if not power.is_empty() else [],
		"propriedades": props, "personalidade": pers, "derrota": derrota,
		"gerado_por": {"gerador": "EntityGenerator", "versao": 1, "seed": rng.seed_value, "papel": papel_id, "escala": esc_id},
	}
	return def


## Artefato que ancora o retorno de um chefe (mesma mecânica genérica do Vilg Bronze).
func artifact_for(rng: ProcRng, boss: Dictionary) -> Dictionary:
	var tag := "artefato_%x" % (hash(str(boss.id)) & 0xFFFFFF)
	var power_list: Array = boss.get("poderes", [])
	var cor := str(power_list[0].get("cor", "#ffd27a")) if not power_list.is_empty() and typeof(power_list[0]) == TYPE_DICTIONARY else "#ffd27a"
	var nome := "Coração de %s" % boss.nome
	var integ := roundf(float(boss.propriedades.integridade_max.base) * rng.range_f(0.35, 0.5))
	boss.derrota = {"politica": "retorno", "segundos": 5, "restaurar": 0.6,
		"condicao": {"tipo": "proximidade_tag", "tag": tag, "raio": 60, "rotulo": nome}}
	return {
		"id": ProcRng.hex_id("gen:entidade.", rng.seed_value, nome), "tipo": "entidade", "schema_version": DefTypes.SCHEMA_VERSION, "revision": 1,
		"nome": nome, "descricao": "Enquanto este artefato existir, %s se levanta." % boss.nome,
		"tags": ["gerado", "objeto", "artefato", tag], "universo": "base:universo.exemplos", "preset_propriedades": "objeto",
		"corpo": {"forma": "artefato", "altura": 1.4, "largura": 0.9, "cores": {"roupa": "#2a2630", "detalhe": cor, "emissao": cor}},
		"poderes": [], "propriedades": {"integridade_max": {"base": integ}, "integridade": {"base": integ}, "resistencia": {"base": 30}},
		"derrota": {"politica": "morrer"},
	}


func validate(def: Dictionary, registry: ContentRegistry) -> PackedStringArray:
	var problems := DefTypes.validate(def)
	var c: Dictionary = def.get("corpo", {})
	if float(c.get("altura", 0)) < 0.4 or float(c.get("altura", 0)) > 12.0:
		problems.append("altura fora dos limites")
	for k in def.get("propriedades", {}):
		var v: Variant = def.propriedades[k].get("base", 0.0) if typeof(def.propriedades[k]) == TYPE_DICTIONARY else def.propriedades[k]
		if typeof(v) in [TYPE_FLOAT, TYPE_INT] and not is_finite(float(v)):
			problems.append("propriedade %s não finita" % k)
	for p in def.get("poderes", []):
		if typeof(p) == TYPE_DICTIONARY:
			for e in powers.validate(p, registry):
				problems.append("poder: " + e)
	if str(def.get("nome", "")).length() < 2:
		problems.append("nome curto demais")
	return problems
