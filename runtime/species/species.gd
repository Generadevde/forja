class_name Species
extends RefCounted
## Espécies (Etapa 7, ES/CO): o que uma definição de personagem herda da sua espécie —
## anatomia (corpo, colisão, golpes naturais, onde equipa), tempo de vida, aparência,
## nomes e cultura. Tudo vem da definição "especie" da biblioteca e das regras em
## content/procgen/especies.json. Sem estado: só leitura.

const HUMANO := "base:especie.humano"
const NIVEIS := ["fera", "social", "civilizada"]
const ANATOMIAS := ["humanoide", "quadrupede", "alado", "serpente", "multipede", "colosso", "amorfo"]


static func rules() -> Dictionary:
	return ProcLibrary.shared().section("especies")


static func anatomies() -> Dictionary:
	return rules().get("anatomias", {})


## Aceita o id completo ou a chave curta antiga das fichas ("humano", "povo_fera").
static func id_of(key: String) -> String:
	if key.is_empty():
		return HUMANO
	return key if key.contains(":") or key.contains("-") else "base:especie." + key


static func get_def(reg: ContentRegistry, key: String) -> Dictionary:
	if reg == null:
		return {}
	var id := id_of(key)
	return reg.get_def(id) if reg.has(id) else {}


## Espécie de uma definição de personagem (padrão: humano).
static func of(reg: ContentRegistry, def: Dictionary) -> Dictionary:
	return get_def(reg, str(def.get("especie", "")))


static func id_in(def: Dictionary) -> String:
	return id_of(str(def.get("especie", "")))


static func nome(sp: Dictionary) -> String:
	return str(sp.get("nome", "?"))


## "um" ou "uma" para a espécie (campo `genero` "m"/"f"; sem ele, pelo fim da primeira palavra do nome).
static func um(sp: Dictionary) -> String:
	var g := str(sp.get("genero", ""))
	if g.is_empty():
		var first := nome(sp).to_lower().split("-")[0].split(" ")[0]
		g = "f" if first.ends_with("a") else "m"
	return "uma" if g == "f" else "um"


## "1 bicho" / "3 bichos" — número e palavra concordando (as frases não usam mais "(s)").
static func count(n: int, one: String, many: String) -> String:
	return "%d %s" % [n, one if n == 1 else many]


static func plural(sp: Dictionary) -> String:
	var p := str(sp.get("plural", ""))
	return p if not p.is_empty() else nome(sp).to_lower()


static func level(sp: Dictionary) -> String:
	var n := str(sp.get("nivel", "civilizada"))
	return n if n in NIVEIS else "civilizada"


static func civilized(sp: Dictionary) -> bool:
	return sp.is_empty() or level(sp) == "civilizada"


static func is_beast(sp: Dictionary) -> bool:
	return not sp.is_empty() and level(sp) == "fera"


## Anatomia de um corpo: a forma escrita no corpo (formas do metamorfo, por exemplo) ganha da
## espécie; sem nenhuma das duas, humanoide.
static func anatomy_of(reg: ContentRegistry, def: Dictionary) -> String:
	var f := str(def.get("corpo", {}).get("forma", ""))
	if f in ANATOMIAS:
		return f
	if not f.is_empty():
		return f                           # objeto, armadura, boneco…: não é anatomia viva
	var a := str(of(reg, def).get("anatomia", "humanoide"))
	return a if a in ANATOMIAS else "humanoide"


static func anatomy(name: String) -> Dictionary:
	return anatomies().get(name, {})


## Regiões do corpo onde se equipa. null = o padrão humanoide.
static func regions(name: String) -> Variant:
	var a := anatomy(name)
	return a.regioes if a.has("regioes") else null


## Só corpo com braços segura coisas na mão (revisão da Etapa 7: lobo empunhava cajado).
static func has_hands(name: String) -> bool:
	return name.is_empty() or name in ["humanoide", "colosso"]


static func strikes(name: String) -> Array:
	return anatomy(name).get("golpes", [])


static func max_age(sp: Dictionary) -> float:
	return float(sp.get("vida", {}).get("maxima", 110.0))


static func maturity(sp: Dictionary) -> float:
	return float(sp.get("vida", {}).get("maturidade", 12.0))


## Visão no formato antigo das fichas (HeroSheetGenerator): rótulo, idade, altura, pele.
static func sheet_view(sp: Dictionary) -> Dictionary:
	if sp.is_empty():
		return {"rotulo": "human{o}", "idade_max": 110, "maturidade": 12}
	var t: Dictionary = sp.get("tamanho", {})
	var out := {"rotulo": str(sp.get("rotulo", nome(sp).to_lower())), "idade_max": int(max_age(sp)), "maturidade": int(maturity(sp)),
		"altura": t.get("altura", [1.55, 1.95]), "peso": float(t.get("largura", 1.0)), "sem_familia": bool(sp.get("sem_familia", false)),
		"anatomia": str(sp.get("anatomia", "humanoide")), "id": str(sp.get("id", ""))}
	var pele: Array = sp.get("cores", {}).get("pele", [])
	if not pele.is_empty():
		out.pele = pele
	return out


## Sílabas de nomes da espécie: as próprias, uma cultura da biblioteca procedural, ou nada.
static func name_for(sp: Dictionary, rng: ProcRng, fallback_culture: String = "") -> String:
	var lib := ProcLibrary.shared()
	var nm: Variant = sp.get("cultura", {}).get("nomes", "")
	if typeof(nm) == TYPE_DICTIONARY and not (nm as Dictionary).get("inicio", []).is_empty():
		var c: Dictionary = nm
		var n := str(rng.pick(c.get("inicio", ["X"]))) + str(rng.pick(c.get("meio", [""]))) + str(rng.pick(c.get("fim", [""])))
		return n.capitalize() if n.length() > 1 else n
	if typeof(nm) == TYPE_STRING and not str(nm).is_empty():
		return lib.name_for(rng, str(nm))
	return lib.name_for(rng, fallback_culture)


## Corpo de um indivíduo da espécie (aparência sorteada dentro do que a espécie permite).
static func body_for(sp: Dictionary, rng: ProcRng) -> Dictionary:
	var t: Dictionary = sp.get("tamanho", {})
	var h: Array = t.get("altura", [1.0, 1.4])
	var cores: Dictionary = sp.get("cores", {})
	var out := {"forma": str(sp.get("anatomia", "humanoide")), "altura": snappedf(rng.range_f(float(h[0]), float(h[1])), 0.01),
		"largura": snappedf(float(t.get("largura", 1.0)) * rng.range_f(0.93, 1.08), 0.01),
		"cores": {"pele": str(rng.pick(cores.get("pele", ["#6a6a70"]))), "detalhe": str(rng.pick(cores.get("detalhe", ["#d8d4c8"]))),
			"olhos": str(rng.pick(cores.get("olhos", ["#e8c84a"]))), "emissao": str(rng.pick(cores.get("olhos", ["#e8c84a"])))}}
	for k in ["pernas", "asas", "cauda", "chifres", "segmentos"]:
		if sp.get("corpo", {}).has(k):
			out[k] = sp.corpo[k]
	return out


## Definição de entidade para um bicho da espécie (monstro de ninho, forma domada).
## Não vai para a biblioteca: nasce na hora, a partir da espécie.
static func creature_def(sp: Dictionary, seed_value: int, opts: Dictionary = {}) -> Dictionary:
	var rng := ProcRng.new(seed_value).sub("bicho")
	var big := float(opts.get("escala", 1.0))
	var corpo := body_for(sp, rng)
	corpo.altura = float(corpo.altura) * big
	var agg := 0.85 if str(sp.get("dieta", "carnivoro")) != "herbivoro" else 0.35
	return {"id": "", "tipo": "entidade", "schema_version": DefTypes.SCHEMA_VERSION, "revision": 1,
		"nome": str(opts.get("nome", nome(sp))), "titulo": str(sp.get("ninho", {}).get("rotulo", "")), "descricao": str(sp.get("descricao", "")),
		"tags": ["monstro", "fera"] + (opts.get("tags", []) as Array), "especie": str(sp.get("id", "")), "origem": "populacao",
		"corpo": corpo, "poderes": [], "propriedades": {},
		"personalidade": {"agressividade": agg, "cautela": 0.25, "paciencia": 0.3},
		"derrota": {"politica": "morrer"}}


## Relação entre duas espécies nas Regras do universo: neutra | alianca | comercio | desconfianca | odio.
static func pair_key(a: String, b: String) -> String:
	var x := id_of(a)
	var y := id_of(b)
	return x + "|" + y if x <= y else y + "|" + x


static func relation(table: Dictionary, a: String, b: String) -> String:
	if id_of(a) == id_of(b):
		return "neutra"
	return str(table.get(pair_key(a, b), "neutra"))


static func relation_feel(kind: String) -> Dictionary:
	return rules().get("relacoes", {}).get(kind, {}).get("sentir", {})


## Todas as espécies da biblioteca (opcionalmente só de um nível).
static func all(reg: ContentRegistry, nivel: String = "") -> Array:
	var out := []
	for d in reg.list("especie"):
		if nivel.is_empty() or level(d) == nivel:
			out.append(d)
	return out


## Espécie nova em branco (a Forja de Espécies parte daqui).
static func blank(nome_: String, nivel: String, anatomia: String) -> Dictionary:
	var a := anatomy(anatomia)
	var h: Array = a.get("altura", [1.0, 2.0])
	var mid := snappedf(clampf((float(h[0]) + minf(float(h[1]), 6.0)) * 0.5, 0.4, 6.0), 0.05)
	var d := {"id": ForjaUUID.v4(), "tipo": "especie", "schema_version": DefTypes.SCHEMA_VERSION, "revision": 1,
		"nome": nome_, "plural": "", "descricao": "", "tags": [], "origem": "autoral",
		"nivel": nivel, "anatomia": anatomia, "tamanho": {"altura": [snappedf(mid * 0.9, 0.05), snappedf(mid * 1.1, 0.05)], "largura": 1.0},
		"vida": {"maxima": 80, "maturidade": 14} if nivel == "civilizada" else {"maxima": 20, "maturidade": 2},
		"reproducao": {"tipo": "filhos"} if nivel == "civilizada" else {"tipo": "ninhada", "filhotes": [2, 4], "intervalo_dias": 160},
		"dieta": "onivoro" if nivel == "civilizada" else "carnivoro", "habitat": [], "tracos": [],
		"propriedades": {}, "poderes": [],
		"cores": {"pele": ["#7a8a6a"], "detalhe": ["#d8d4c8"], "olhos": ["#e8c84a"]}}
	if nivel == "civilizada":
		d.cultura = {"nomes": "fluida", "arquitetura": "padrao", "valores": []}
	else:
		d.ninho = {"rotulo": "ninho", "inicial": 5}
		d.perigo = 1.0
		d.propriedades = {"forca": {"base": 24}, "integridade_max": {"base": 240}, "integridade": {"base": 240}, "resistencia": {"base": 12}}
	return d
