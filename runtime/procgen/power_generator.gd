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
var registry: ContentRegistry = null      # com registro, pode gerar a partir dos moldes de arquétipo

const NO_VARY := ["em_si", "max_ativas", "quantidade", "forma", "estado", "modo", "filtro", "direcao", "chave", "operacao", "entidade", "intervalo"]


func _init(p_lib: ProcLibrary = null) -> void:
	lib = p_lib if p_lib != null else ProcLibrary.shared()


## opts: tema (id ou ""), escala (id), forca_rel (multiplicador 0.2–40),
##       arquetipo (id de molde) ou modo_poder ("classico" força o gerador de energia).
func generate(rng: ProcRng, opts: Dictionary = {}) -> Dictionary:
	if registry != null and str(opts.get("modo_poder", "")) != "classico":
		var arqs := lib.section("arquetipos")
		var arq := str(opts.get("arquetipo", ""))
		if arq.is_empty() and not arqs.is_empty() and rng.sub("arquetipo?").chance(float(lib.data.get("chance_arquetipo", 0.0))):
			var keys: Array = arqs.keys()
			keys.sort()
			var tema := str(opts.get("tema", ""))
			var fit := keys.filter(func(k: String) -> bool: return tema.is_empty() or tema in arqs[k].get("temas", []))
			arq = str(rng.sub("arquetipo").pick(fit if not fit.is_empty() else keys))
		if arqs.has(arq):
			var d := generate_archetype(rng.sub("molde:" + arq), arq, opts)
			if not d.is_empty():
				return d
	return _generate_classic(rng, opts)


## Variação de um arquétipo da biblioteca: mesmos verbos, números e nomes novos, cor do tema,
## e às vezes um "enxerto" (uma aplicação de outro arquétipo compatível).
func generate_archetype(rng: ProcRng, arq_id: String, opts: Dictionary = {}) -> Dictionary:
	var tpl: Dictionary = lib.section("arquetipos").get(arq_id, {})
	var base := registry.get_def(str(tpl.get("poder", ""))) if registry != null else {}
	if base.is_empty():
		return {}
	var d: Dictionary = base.duplicate(true)
	var temas := lib.section("temas")
	var tl: Array = tpl.get("temas", [])
	var tema_id := str(opts.get("tema", ""))
	if not temas.has(tema_id) or (not tl.is_empty() and not tema_id in tl):
		tema_id = str(rng.pick(tl)) if not tl.is_empty() else str(rng.pick(temas.keys()))
	var t: Dictionary = temas.get(tema_id, {})
	var escala: Dictionary = lib.section("escalas").get(str(opts.get("escala", "super")), {"mult": 1.0, "intensidade_max": 1.0})
	var rel := float(opts.get("forca_rel", 1.0)) * float(escala.get("mult", 1.0))
	var nucleo := str(rng.pick(tpl.get("nucleos", ["Poder"])))
	var nome := "%s %s" % [nucleo, rng.pick(tpl.get("adjetivos", [""]))]
	var cor := str(rng.pick(t.get("cores", [d.get("cor", "#ffffff")])))
	var vr := float(tpl.get("variacao", 0.25))
	for v in d.get("verbos", []):
		if v.has("params"):
			v.params = _vary(v.params, rng.sub("p:" + str(v.id)), vr, rel)
	var pc: Dictionary = d.get("propriedades_concedidas", {})
	if pc.has("energia_max") and pc.has("energia"):
		var em := roundf(float(pc.energia_max.base) * rng.range_f(0.85, 1.15) * rel)
		pc.energia_max.base = em
		pc.energia.base = em
		pc.energia.regen = snappedf(float(pc.energia.get("regen", 20.0)) * rng.range_f(0.85, 1.15) * rel, 0.1)
		pc.energia.cor = cor
		pc.energia.rotulo = nucleo
	var graft := _graft(d, rng.sub("enxerto"), arq_id)
	d.id = ProcRng.hex_id("gen:poder.", rng.seed_value, nome)
	d.nome = nome
	d.cor = cor
	d.revision = 1
	d.tags = ["gerado", "arquetipo", arq_id, tema_id]
	d.intensidade_max = maxf(float(d.get("intensidade_max", 1.0)), float(escala.get("intensidade_max", 1.0)))
	d.gerado_por = {"gerador": "PowerGenerator", "versao": 2, "seed": rng.seed_value, "tema": tema_id, "arquetipo": arq_id, "enxerto": graft}
	d.descricao = "Poder gerado a partir do arquétipo %s (tema %s)%s. Usa só verbos existentes." % [
		tpl.get("rotulo", arq_id), t.get("rotulo", tema_id), (", com enxerto de " + graft) if not graft.is_empty() else ""]
	return d


func _vary(params: Dictionary, rng: ProcRng, vr: float, rel: float) -> Dictionary:
	var out := params.duplicate(true)
	var keys: Array = out.keys()
	keys.sort()
	for k in keys:
		var v: Variant = out[k]
		if k in NO_VARY or typeof(v) == TYPE_BOOL or not typeof(v) in [TYPE_INT, TYPE_FLOAT]:
			continue
		var f := float(v) * rng.range_f(1.0 - vr, 1.0 + vr)
		if k in ["potencia", "dano_mult", "quantidade_cura"]:
			f *= sqrt(maxf(rel, 0.01))
		if k == "fracao":
			f = clampf(f, 0.0, 1.0)
		out[k] = roundf(f) if absf(float(v)) >= 4.0 and is_equal_approx(float(v), roundf(float(v))) else snappedf(f, 0.01)
	return out


func _graft(d: Dictionary, rng: ProcRng, arq_id: String) -> String:
	var cfg: Dictionary = lib.data.get("enxerto", {})
	if not rng.chance(float(cfg.get("chance", 0.0))):
		return ""
	var forb: Array = cfg.get("papeis_proibidos", [])
	var arqs := lib.section("arquetipos")
	var others: Array = arqs.keys().filter(func(k: String) -> bool: return k != arq_id)
	others.sort()
	for oid in rng.shuffle(others):
		var od := registry.get_def(str(arqs[oid].get("poder", "")))
		if od.is_empty():
			continue
		var vmap := {}
		for v in od.get("verbos", []):
			vmap[str(v.id)] = v
		for app in rng.shuffle(od.get("aplicacoes", [])):
			var need: Array = []
			var ok := true
			for st in app.get("passos", []):
				var vd: Dictionary = vmap.get(str(st.get("verbo", "")), {})
				var g := registry.get_def(str(vd.get("grafo", "")))
				var role := str(vd.get("ia", {}).get("papel", g.get("ia", {}).get("papel", "")))
				if vd.is_empty() or g.is_empty() or role in forb:
					ok = false
					break
				if not vd in need:
					need.append(vd)
			if not ok or need.is_empty():
				continue
			var ids := {}
			for vd in need:
				var nv: Dictionary = vd.duplicate(true)
				nv.id = "x_" + str(vd.id)
				nv.nome = "%s (%s)" % [vd.get("nome", vd.id), arqs[oid].get("rotulo", oid)]
				ids[str(vd.id)] = nv.id
				d.verbos.append(nv)
			var na: Dictionary = app.duplicate(true)
			na.id = "x_" + str(app.id)
			na.nome = "%s (%s)" % [app.get("nome", app.id), arqs[oid].get("rotulo", oid)]
			for st in na.passos:
				st.verbo = ids[str(st.verbo)]
				var f := str(st.get("params", {}).get("forma", ""))
				if not f.is_empty() and od.get("formas", {}).has(f):
					d.formas[f] = od.formas[f].duplicate(true)
			if (d.aplicacoes as Array).size() >= 5:
				d.aplicacoes[4] = na
			else:
				(d.aplicacoes as Array).append(na)
			if str(d.get("verbo_primario", "")).is_empty() and str(od.get("verbo_primario", "")) in ids:
				d.verbo_primario = ids[str(od.verbo_primario)]
				d.verbo_impacto = d.verbo_primario
			return str(oid)
	return ""


func _generate_classic(rng: ProcRng, opts: Dictionary = {}) -> Dictionary:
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
	for role in ["ataque_distancia", "explosao", "fortalecer", "controle_area", "investida", "agarrar", "invocar", "dreno", "transformar", "copiar"]:
		if not pi.verbs_with_role(role).is_empty():
			offensive = true
	if not offensive:
		problems.append("poder sem nenhuma forma de causar efeito")
	if def.get("gerado_por", {}).has("arquetipo") and def.get("aplicacoes", []).size() < 3:
		problems.append("arquétipo gerado com menos de 3 aplicações")
	for a in def.get("aplicacoes", []):
		for s in a.get("passos", []):
			if not pi.verbs.has(str(s.get("verbo", ""))):
				problems.append("aplicação %s usa verbo ausente %s" % [a.get("id"), s.get("verbo")])
	for k in def.get("propriedades_concedidas", {}):
		var b := float(def.propriedades_concedidas[k].get("base", 0.0))
		if not is_finite(b):
			problems.append("propriedade %s não finita" % k)
	return problems
