class_name HeroSheetGenerator
extends RefCounted
## Gerador narrativo de personagens (anexo 04.1, T02). Antes do poder vem a pessoa: contexto
## (universo, era, lugar, cultura, espécie), desejo, conflito, valores, personalidade, limitação,
## experiências marcantes, origem do poder, motivo e objetivo. O poder sai do mesmo gerador da
## Forja (só verbos e operações que compilam) e combina com a origem; nome, aparência e equipamento
## combinam com a biografia. Tudo vem de dados (content/procgen/biografias.json).
##
## Uma FICHA é um rascunho: gerar, refazer campos, travar campos e validar não mudam nada no mundo.
## Só `approve` grava na biblioteca (origem GERADO ou POPULAÇÃO) e põe instâncias no universo.
## A biografia é PASSADO PROPOSTO (rotulado); feitos de verdade só existem depois, na crônica.

const VERSION := 1
const FIELDS := ["perfil", "papel", "genero", "especie", "cultura", "nome", "idade", "lugar", "era", "valores", "personalidade",
	"origem_poder", "desejo", "conflito", "limitacao", "experiencias", "motivo", "objetivo", "poder", "aparencia",
	"equipamento", "evolucao"]
## Refazer um campo refaz junto os que dependem dele (menos os travados).
const DEPENDE := {
	"perfil": ["idade", "origem_poder", "experiencias", "equipamento", "evolucao", "objetivo"],
	"papel": ["desejo", "motivo", "objetivo", "personalidade"],
	"especie": ["idade", "aparencia"],
	"cultura": ["nome"],
	"idade": ["experiencias", "aparencia"],
	"lugar": ["experiencias", "motivo"],
	"valores": ["motivo"],
	"desejo": ["motivo", "objetivo"],
	"origem_poder": ["poder", "experiencias", "equipamento", "aparencia"],
	"genero": ["equipamento"],
	"experiencias": ["evolucao"],
	"poder": ["aparencia", "equipamento", "objetivo"],
}
const TIPOS := {
	"herois": "Protagonistas", "antagonistas": "Antagonistas", "comuns": "Pessoas comuns",
	"familia": "Uma família", "equipe": "Uma equipe", "antagonista_relacionado": "Herói e o seu antagonista",
	"populacao": "População de uma vila", "rivais": "Dois grupos rivais",
}
const RECIPROCO := {"pai": "filho", "mae": "filho", "filho": "pai", "irmao": "irmao", "companheiro": "companheiro",
	"rival": "rival", "lider": "membro", "membro": "lider", "nemesis": "nemesis", "vizinho": "vizinho"}
## Rótulo do vínculo pela ficha de quem fala (m|f escolhe a forma pelo gênero).
const ROTULO_VINCULO := {"pai": "pai de", "mae": "mãe de", "filho": "filho|filha de", "irmao": "irmão|irmã de", "companheiro": "companheiro|companheira de equipe de",
	"rival": "rival de", "lider": "lidera", "membro": "segue", "nemesis": "inimigo|inimiga jurado|jurada de", "vizinho": "vizinho|vizinha de"}
## Campos que só se refazem junto quando ficaram incoerentes (ex.: desejo que pressupõe poder).
const SOFT_DEPENDE := {"origem_poder": ["desejo", "conflito", "limitacao"]}
const SKIN := ["#f1c9a5", "#e0ac7e", "#c4906c", "#a46e4c", "#7d4f35", "#5b3826", "#d8b59a", "#b98a6a"]
const CLOTH := ["#1b1820", "#2a2630", "#3a3440", "#2b2f3a", "#3b2a22", "#24302a", "#3a2230", "#4a4a52", "#5a6b3a", "#6a5a4a"]
const HAIR_COLORS := ["#121015", "#2a1c12", "#5a3a22", "#8a6a3a", "#c9c2b8", "#e8e0d0", "#7a2222"]
const HAIR := ["espetado", "raspado", "longo", "coque", "curto"]
const TRAITS := ["orgulhoso", "calculista", "impulsivo", "leal", "honrado", "sarcástico", "silencioso", "teimoso", "curioso", "protetor", "gentil", "desconfiado"]

var registry: ContentRegistry
var lib: ProcLibrary
var bio: Dictionary
var powers: PowerGenerator
var _cur_perfil: Dictionary = {}   # perfil da ficha em processamento


func _init(p_registry: ContentRegistry, p_lib: ProcLibrary = null) -> void:
	registry = p_registry
	lib = p_lib if p_lib != null else ProcLibrary.shared()
	bio = lib.section("biografia")
	powers = PowerGenerator.new(lib)
	powers.registry = registry


# ================================================================== lote

## opts: tipo (TIPOS), quantidade, universo (id), lugar (texto), tema, escala, perfil (""=qualquer),
##       aleatoriedade (0–1: mais variação de números), tragedia (bool: permite passado trágico),
##       limitacoes (bool). Devolve fichas; NADA muda no mundo.
func generate(seed_value: int, opts: Dictionary = {}) -> Array:
	var tipo := str(opts.get("tipo", "herois"))
	var n := clampi(int(opts.get("quantidade", 3)), 1, 24)
	var rng := ProcRng.new(seed_value).sub("lote:" + tipo)
	var places := _places(opts)
	var base_opts := opts.duplicate(true)
	base_opts.lugares = places
	# A era é do lote (do universo, se ele disser): uma família não vive em eras diferentes.
	if str(base_opts.get("era", "")).is_empty():
		var u := registry.get_def(str(opts.get("universo", ""))) if registry != null else {}
		base_opts.era = str(u.get("era", rng.sub("era").pick(bio.get("eras", ["Era Atual"]))))
	var specs: Array = []   # restrições por ficha
	match tipo:
		"familia":
			specs = _family_specs(rng, n, str(opts.get("lugar", rng.sub("lugar").pick(places))), str(opts.get("especie", "humano")))
		"equipe":
			for i in maxi(n, 2):
				specs.append({"papel": "heroi", "grupo": "equipe"})
		"antagonista_relacionado":
			specs = [{"papel": "heroi"}, {"papel": "antagonista", "perfil": str(rng.sub("antag").pick(["renegado", "guardiao", "entidade_antiga", "sobrevivente"]))}]
		"populacao":
			var lugar := str(opts.get("lugar", rng.pick(places)))
			var ofs: Array = rng.shuffle(bio.get("populacao", {}).get("oficios", ["ferreiro"]))
			for i in n:
				specs.append({"papel": "comum", "perfil": "pessoa_comum", "lugar": lugar, "oficio": str(ofs[i % ofs.size()]),
					"idade": bio.get("populacao", {}).get("idade", [16, 78]), "populacao": true})
		"rivais":
			var k := maxi(1, n / 2)
			var lugar_a := str(rng.sub("a").pick(places))
			var lugar_b := str(rng.sub("b").pick(places))
			var fac_a := _faction(rng.sub("faccao_a"), lugar_a)
			var fac_b := _faction(rng.sub("faccao_b"), lugar_b)
			if fac_b == fac_a:
				fac_b += " do Norte"
			for side in [[fac_a, lugar_a, 1], [fac_b, lugar_b, 2]]:
				for i in k:
					specs.append({"papel": "heroi" if side[2] == 1 else "antagonista", "faccao": side[0], "lugar": side[1], "equipe": side[2],
						"lider": i == 0, "perfil": str(rng.sub("rp:%s:%d" % [side[0], i]).pick(["renegado", "guardiao", "sobrevivente"]))})
		"antagonistas":
			for i in n:
				specs.append({"papel": "antagonista"})
		"comuns":
			for i in n:
				specs.append({"papel": "comum", "perfil": "pessoa_comum"})
		_:
			for i in n:
				specs.append({})
	# Candidatos distintos: perfis, origens e temas espalhados pelo lote (sem obrigar).
	var perfis: Array = rng.sub("perfis").shuffle(_perfil_keys())
	var temas: Array = rng.sub("temas").shuffle(lib.section("temas").keys())
	var origens: Array = rng.sub("origens").shuffle(["dom", "acidente", "treino", "artefato", "antigo", "nenhum"])
	var out := []
	for i in specs.size():
		var r: Dictionary = specs[i]
		if not str(opts.get("perfil", "")).is_empty() and not r.has("perfil"):
			r.perfil = str(opts.perfil)
		if not r.has("perfil"):
			r.perfil_sugerido = str(perfis[i % perfis.size()])
		if not str(opts.get("tema", "")).is_empty():
			r.tema = str(opts.tema)
		else:
			r.tema_sugerido = str(temas[i % temas.size()])
		r.origem_sugerida = str(origens[i % origens.size()])
		var sh := {"forja_ficha": VERSION, "seed": seed_value, "indice": i, "rolagens": {}, "travados": [], "restricoes": r,
			"opcoes": base_opts, "campos": {}, "vinculos": [], "aprovada": false}
		for f in FIELDS:
			_gen_field(sh, f)
		out.append(sh)
	_link(out, tipo)
	_unique_names(out)
	for sh in out:
		sh.problemas = validate(sh, out)
	return out


func _perfil_keys() -> Array:
	var ks: Array = bio.get("perfis", {}).keys()
	ks.erase("pessoa_comum")   # protagonista gerado não é "comum" por padrão (pode escolher)
	ks.sort()
	return ks


func _places(opts: Dictionary) -> Array:
	var out := []
	var u := registry.get_def(str(opts.get("universo", ""))) if registry != null else {}
	for r in u.get("regioes", []):
		out.append(str(r.get("nome", r.get("id", ""))))
	if not str(opts.get("lugar", "")).is_empty():
		out.push_front(str(opts.lugar))
	if out.is_empty():
		out = lib.data.get("lugares", ["Lugar Nenhum"]).duplicate()
	return out


func _faction(rng: ProcRng, lugar: String) -> String:
	var t: Dictionary = lib.section("temas").get(str(rng.pick(lib.section("temas").keys())), {})
	return lib.fill(str(rng.pick(bio.get("faccoes", ["Bando de {lugar}"]))), {"nucleo": str(rng.pick(t.get("nucleos", ["Brasa"]))), "adjetivo": str(rng.pick(t.get("adjetivos", ["Rubra"]))), "lugar": lugar})


func _family_specs(rng: ProcRng, n: int, lugar: String, especie: String = "humano") -> Array:
	var spd := Species.get_def(registry, especie)
	var sobrenome := Species.name_for(spd, rng.sub("sobrenome"))
	var cultura := str(rng.sub("cultura").pick(lib.section("culturas").keys()))
	var kids := clampi(n - 2, 1, 4)
	var out := [{"papel": "comum", "perfil": "pessoa_comum", "idade": [38, 56], "sobrenome": sobrenome, "cultura": cultura, "especie": especie, "familia": "pai", "genero": "m"},
		{"papel": "comum", "perfil": "pessoa_comum", "idade": [36, 52], "sobrenome": sobrenome, "cultura": cultura, "especie": especie, "familia": "mae", "genero": "f"}]
	for i in kids:
		# Um dos filhos é o protagonista da família (aprendiz que começa fraco).
		out.append({"papel": "heroi" if i == 0 else "comum", "perfil": "aprendiz" if i == 0 else "pessoa_comum", "idade": [14, 22],
			"sobrenome": sobrenome, "cultura": cultura, "especie": especie, "familia": "filho"})
	if not lugar.is_empty():
		for s in out:
			s.lugar = lugar
	return out


## Vínculos do lote, sempre com o recíproco (anexo: relações bidirecionais, sem referências soltas).
func _link(sheets: Array, tipo: String) -> void:
	var add := func(a: int, b: int, kind: String) -> void:
		(sheets[a].vinculos as Array).append({"tipo": kind, "indice": b})
		var back := str(RECIPROCO.get(kind, kind))
		if kind in ["pai", "mae"]:
			back = "filho"
		(sheets[b].vinculos as Array).append({"tipo": back, "indice": a})
	match tipo:
		"familia":
			var parents := []
			var kids := []
			for i in sheets.size():
				if str(sheets[i].restricoes.get("familia", "")) in ["pai", "mae"]:
					parents.append(i)
				else:
					kids.append(i)
			for p in parents:
				for k in kids:
					add.call(p, k, str(sheets[p].restricoes.familia))
			for x in kids.size():
				for y in range(x + 1, kids.size()):
					add.call(kids[x], kids[y], "irmao")
		"equipe":
			for x in sheets.size():
				for y in range(x + 1, sheets.size()):
					add.call(x, y, "companheiro")
		"antagonista_relacionado":
			add.call(0, 1, "nemesis")
		"rivais":
			var leaders := {}
			for i in sheets.size():
				if bool(sheets[i].restricoes.get("lider", false)):
					leaders[str(sheets[i].restricoes.faccao)] = i
			for i in sheets.size():
				var fac := str(sheets[i].restricoes.get("faccao", ""))
				if leaders.has(fac) and int(leaders[fac]) != i:
					add.call(int(leaders[fac]), i, "lider")
			var ls: Array = leaders.values()
			if ls.size() == 2:
				add.call(int(ls[0]), int(ls[1]), "rival")
		"populacao":
			# Vizinhos de porta: uma corrente leve, só para a vila não ser de estranhos.
			for i in range(1, sheets.size()):
				if i % 3 != 0:
					add.call(i - 1, i, "vizinho")


func _unique_names(sheets: Array) -> void:
	var seen := {}
	for sh in sheets:
		var guard := 0
		while seen.has(str(sh.campos.nome)) and guard < 8 and not "nome" in sh.travados:
			sh.rolagens.nome = int(sh.rolagens.get("nome", 0)) + 1
			_gen_field(sh, "nome")
			guard += 1
		seen[str(sh.campos.nome)] = true


# ================================================================== campos

func _rng(sh: Dictionary, field: String) -> ProcRng:
	return ProcRng.new(int(sh.seed)).sub("%d:%s:%d" % [int(sh.indice), field, int(sh.rolagens.get(field, 0))])


## Refaz um campo e o que depende dele (menos o que está travado). Nada muda no mundo.
func reroll(sh: Dictionary, field: String, batch: Array = []) -> void:
	if field in sh.travados or not field in FIELDS:
		return
	sh.rolagens[field] = int(sh.rolagens.get(field, 0)) + 1
	var todo := [field]
	var i := 0
	while i < todo.size():
		for dep in DEPENDE.get(todo[i], []):
			if not dep in todo and not dep in sh.travados:
				todo.append(dep)
		i += 1
	for f in FIELDS:
		if f in todo:
			_gen_field(sh, f)
	for src in SOFT_DEPENDE:
		if src in todo:
			for dep in SOFT_DEPENDE[src]:
				if not dep in sh.travados and _needs_power_but_none(sh.campos, dep):
					sh.rolagens[dep] = int(sh.rolagens.get(dep, 0)) + 1
					_gen_field(sh, dep)
	sh.problemas = validate(sh, batch)


## O campo pressupõe poder e a ficha não tem?
func _needs_power_but_none(c: Dictionary, f: String) -> bool:
	if _has_power_origin(c):
		return false
	match f:
		"desejo":
			return bool(c.get("desejo", {}).get("poder", false))
		"conflito":
			return bool(c.get("conflito", {}).get("poder", false)) if c.get("conflito") is Dictionary else false
		"limitacao":
			return bool(c.get("limitacao", {}).get("poder", false))
	return false


func _has_power_origin(c: Dictionary) -> bool:
	return bool(bio.get("origens_poder", {}).get(str(c.get("origem_poder", "nenhum")), {}).get("gera_poder", false))


## Concordância: {o}→o/a, {e}→e/a, "pescador|pescadora" escolhe pela ficha; "1 anos" → "1 ano".
func render(text: String, c: Dictionary) -> String:
	var fem := str(c.get("genero", "m")) == "f"
	var t := text.replace("{o}", "a" if fem else "o").replace("{e}", "a" if fem else "e")
	var re := RegEx.create_from_string("([^\\s|,;.()]+)\\|([^\\s|,;.()]+)")
	var out := ""
	var last := 0
	for m in re.search_all(t):
		out += t.substr(last, m.get_start() - last) + (m.get_string(2) if fem else m.get_string(1))
		last = m.get_end()
	out += t.substr(last)
	var plural := RegEx.create_from_string("\\b1 anos\\b")
	return plural.sub(out, "1 ano", true)


func lock(sh: Dictionary, field: String, on: bool) -> void:
	var t: Array = sh.travados
	if on and not field in t:
		t.append(field)
	elif not on:
		t.erase(field)


## Editar à mão trava o campo (o gerador não desfaz o que você escreveu).
func set_text(sh: Dictionary, field: String, value: String, batch: Array = []) -> void:
	match field:
		"nome":
			sh.campos.nome = value.strip_edges()
		"desejo":
			sh.campos.desejo = {"texto": value.strip_edges(), "objetivo": str(sh.campos.get("desejo", {}).get("objetivo", "ficar_mais_forte"))}
		"conflito":
			sh.campos.conflito = {"texto": value.strip_edges()}
		"motivo":
			sh.campos.motivo = value.strip_edges()
		_:
			return
	lock(sh, field, true)
	sh.problemas = validate(sh, batch)


func _gen_field(sh: Dictionary, f: String) -> void:
	_cur_perfil = _perfil_of(sh.campos)
	var c: Dictionary = sh.campos
	var r: Dictionary = sh.restricoes
	var rng := _rng(sh, f)
	var o: Dictionary = sh.opcoes
	var variety := clampf(float(o.get("aleatoriedade", 0.5)), 0.0, 1.0)
	match f:
		"perfil":
			if r.has("perfil"):
				c.perfil = str(r.perfil)
			elif r.has("perfil_sugerido") and int(sh.rolagens.get("perfil", 0)) == 0:
				c.perfil = str(r.perfil_sugerido)
			else:
				var ks := _perfil_keys()
				ks.erase(str(c.get("perfil", "")))
				c.perfil = str(rng.pick(ks))
			_cur_perfil = _perfil_of(c)
		"papel":
			c.papel = str(r.get("papel", _perfil().get("papel", "heroi")))
		"genero":
			c.genero = str(r.get("genero", rng.pick(["m", "f"])))
		"especie":
			if r.has("especie"):
				c.especie = str(r.especie)
			elif not str(o.get("especie", "")).is_empty():
				c.especie = str(o.especie)          # lote de uma espécie só (Etapa 7, ES-02)
			elif _perfil().has("especies"):
				c.especie = str(rng.pick(_perfil().especies))
			else:
				c.especie = str(rng.weighted(bio.get("especies_comuns", {"humano": 1})))
		"cultura":
			c.cultura = str(r.get("cultura", rng.pick(lib.section("culturas").keys())))
			# A espécie pode ter a sua cultura de nomes (uma das da biblioteca).
			var spc: Variant = Species.get_def(registry, str(c.get("especie", ""))).get("cultura", {}).get("nomes", "")
			if typeof(spc) == TYPE_STRING and lib.section("culturas").has(str(spc)):
				c.cultura = str(spc)
		"nome":
			var nm := Species.name_for(Species.get_def(registry, str(c.get("especie", ""))), rng, str(c.get("cultura", "")))
			if str(c.get("especie", "")) == "constructo":
				nm = "%s-%d" % [nm, rng.range_i(2, 99)]
			c.nome = nm + (" " + str(r.sobrenome) if r.has("sobrenome") else "")
		"idade":
			var esp := _especie(c)
			var span: Array = r.get("idade", _perfil().get("idade", [16, 40]))
			var lo := int(span[0])
			var hi := mini(int(span[1]), int(esp.get("idade_max", 110)))
			# Espécie de vida mais curta que a humana: as idades encolhem junto (adulto continua adulto).
			var fmax := clampf(float(esp.get("idade_max", 110)) / 110.0, 0.45, 1.0)
			if fmax < 1.0:
				lo = maxi(int(round(lo * fmax)), mini(lo, 18))
				hi = maxi(lo, mini(int(round(int(span[1]) * fmax)), int(float(esp.get("idade_max", 110)) * 0.92)))
			c.idade = rng.range_i(mini(lo, hi), hi)
		"lugar":
			c.lugar = str(r.get("lugar", rng.pick(o.get("lugares", ["Lugar Nenhum"]))))
		"era":
			var u := registry.get_def(str(o.get("universo", ""))) if registry != null else {}
			c.era = str(o.get("era", u.get("era", ""))) if int(sh.rolagens.get("era", 0)) == 0 else ""
			if c.era.is_empty():
				c.era = str(rng.pick(bio.get("eras", ["Era Atual"])))
		"valores":
			c.valores = rng.shuffle(bio.get("valores", ["lealdade"])).slice(0, 2)
		"personalidade":
			var papel := str(c.get("papel", "heroi"))
			var ag := rng.range_f(0.25, 0.75)
			if papel == "antagonista":
				ag = rng.range_f(0.55, 0.95)
			elif papel == "comum":
				ag = rng.range_f(0.0, 0.2)
			c.personalidade = {
				"agressividade": snappedf(ag, 0.01), "cautela": snappedf(rng.range_f(0.2, 0.8) if papel != "comum" else rng.range_f(0.7, 1.0), 0.01),
				"paciencia": snappedf(rng.range_f(0.2, 0.9), 0.01), "tracos": rng.shuffle(TRAITS).slice(0, 2),
				"vida": {"disciplina": snappedf(rng.range_f(0.3, 0.95), 0.01), "curiosidade": snappedf(rng.range_f(0.2, 0.9), 0.01),
					"ambicao": snappedf(rng.range_f(0.2, 0.95), 0.01), "independencia": snappedf(rng.range_f(0.2, 0.9), 0.01)},
			}
		"desejo":
			var pool: Array = bio.get("desejos_antagonista" if str(c.get("papel", "")) == "antagonista" else "desejos", [])
			var powered := _has_power_origin(c)
			pool = pool.filter(func(x: Dictionary) -> bool: return powered or not bool(x.get("poder", false)))
			var d: Dictionary = (rng.pick(pool) as Dictionary).duplicate() if not pool.is_empty() else {"texto": "seguir em frente", "objetivo": "sobreviver"}
			d.texto = lib.fill(str(d.texto), {"lugar": str(c.get("lugar", ""))})
			c.desejo = d
		"conflito":
			var powered2 := _has_power_origin(c)
			var cpool: Array = (bio.get("conflitos", []) as Array).filter(func(x: Variant) -> bool: return powered2 or not (x is Dictionary and bool(x.get("poder", false))))
			var cf: Variant = rng.pick(cpool) if not cpool.is_empty() else {"texto": "nada é simples"}
			c.conflito = (cf as Dictionary).duplicate() if cf is Dictionary else {"texto": str(cf)}
		"limitacao":
			var powered3 := _has_power_origin(c)
			var lpool: Array = (bio.get("limitacoes", []) as Array).filter(func(x: Dictionary) -> bool: return powered3 or not bool(x.get("poder", false)))
			c.limitacao = (rng.pick(lpool) as Dictionary).duplicate(true) if bool(o.get("limitacoes", true)) and rng.chance(0.6) and not lpool.is_empty() else {}
		"origem_poder":
			var weights: Dictionary = _perfil().get("origens_poder", {"dom": 1, "nenhum": 1}).duplicate()
			if bool(r.get("sem_poder", false)):
				c.origem_poder = "nenhum"
			elif bool(r.get("populacao", false)):
				c.origem_poder = "dom" if rng.chance(float(bio.get("populacao", {}).get("dom_latente", 0.05))) else "nenhum"
			elif int(sh.rolagens.get("origem_poder", 0)) == 0 and weights.has(str(r.get("origem_sugerida", ""))) and str(c.get("papel", "")) != "comum":
				c.origem_poder = str(r.origem_sugerida)
			else:
				if weights.size() > 1:
					weights.erase(str(c.get("origem_poder", "")))
				c.origem_poder = str(rng.weighted(weights))
		"experiencias":
			c.experiencias = _experiences(rng, sh)
			for e in c.experiencias:
				if str(e.tipo) == "oficio":
					c.oficio = str(e.oficio)
		"motivo":
			var vals: Array = c.get("valores", ["lealdade"])
			c.motivo = "Age por %s: quer %s." % [str(vals[0]) if not vals.is_empty() else "si", str(c.get("desejo", {}).get("texto", "seguir em frente"))]
		"objetivo":
			var goals := []
			var want := str(c.get("desejo", {}).get("objetivo", ""))
			if want in NpcLife.GOALS:
				goals.append({"tipo": want, "prioridade": 1.0})
			for g in _perfil().get("objetivos", []):
				if not goals.any(func(x: Dictionary) -> bool: return str(x.tipo) == str(g)):
					goals.append({"tipo": str(g), "prioridade": 0.7 if goals.size() == 1 else 0.5})
			if c.get("poder", {}).is_empty():
				goals = goals.filter(func(x: Dictionary) -> bool: return str(x.tipo) != "dominar_poder")
			c.objetivo = {"texto": "Agora: " + str(c.get("desejo", {}).get("texto", "seguir em frente")), "vida": goals}
		"poder":
			var orig: Dictionary = bio.get("origens_poder", {}).get(str(c.get("origem_poder", "nenhum")), {})
			if not bool(orig.get("gera_poder", false)):
				c.poder = {}
			else:
				var fr: Array = orig.get("forca", [0.25, 0.45])
				var tema := str(r.get("tema", r.get("tema_sugerido", "")))
				var po := {"tema": tema, "escala": str(o.get("escala", "super")), "forca_rel": rng.range_f(float(fr[0]), float(fr[1])) * (1.0 + (variety - 0.5) * 0.4)}
				if int(sh.rolagens.get("poder", 0)) >= 3:
					po.modo_poder = "classico"   # refeito várias vezes: caminho mais simples, sempre compila
				var p := powers.generate(rng, po)
				p.id = ForjaUUID.v4()
				p.origem = "gerado"
				var tags: Array = p.get("tags", []).duplicate()
				tags.erase("exemplo")
				if not "gerado" in tags:
					tags.append("gerado")
				p.tags = tags
				c.poder = p
		"aparencia":
			c.aparencia = _body(rng, c)
		"equipamento":
			c.equipamento = _equipment(rng, sh)
		"evolucao":
			var pf := _perfil()
			var fr2: Array = pf.get("forca", [8, 14])
			var pot: Array = pf.get("potencial", [10, 20])
			var esc: Dictionary = lib.section("escalas").get(str(o.get("escala", "super")), {"mult": 1.0})
			var esc_k := float(esc.get("mult", 1.0)) / 0.35
			var spread := 0.5 + variety
			var forca := roundf(lerpf(float(fr2[0]), float(fr2[1]), clampf(rng.f() * spread, 0.0, 1.0)))
			if str(c.get("papel", "")) == "comum":
				forca = roundf(forca * 0.8)
			var train_years := 0
			for e in c.get("experiencias", []):
				if bool(e.get("treino", false)):
					train_years += int(e.get("anos", 0))
			var tec: Array = pf.get("tecnica", [0, 10])
			c.evolucao = {
				"forca": forca, "potencial": roundf(forca * rng.range_f(float(pot[0]), float(pot[1])) * maxf(1.0, esc_k)),
				"tecnica": clampi(rng.range_i(int(tec[0]), int(tec[1])) + train_years * 3, 0, 90),
				"anos_experiencia": _years(c),
			}


func _perfil_of(c: Dictionary) -> Dictionary:
	return bio.get("perfis", {}).get(str(c.get("perfil", "")), {})


func _perfil() -> Dictionary:
	return _cur_perfil


## A espécie da ficha: a da biblioteca (Etapa 7) ou, se não existir lá, a tabela antiga das biografias.
func _especie(c: Dictionary) -> Dictionary:
	var key := str(c.get("especie", "humano"))
	var d := Species.get_def(registry, key)
	if not d.is_empty():
		return Species.sheet_view(d)
	return bio.get("especies", {}).get(key, {"idade_max": 110, "maturidade": 12})


func _years(c: Dictionary) -> int:
	var t := 0
	for e in c.get("experiencias", []):
		t += int(e.get("anos", 0))
	return t


func _experiences(rng: ProcRng, sh: Dictionary) -> Array:
	var c: Dictionary = sh.campos
	var r: Dictionary = sh.restricoes
	var age := int(c.get("idade", 20))
	var pool: Array = (_perfil().get("experiencias", ["oficio"]) as Array).duplicate()
	var defs: Dictionary = bio.get("experiencias", {})
	var allow_tragic := bool(sh.opcoes.get("tragedia", true)) and rng.chance(float(_perfil().get("tragedia", 0.3)))
	var powered := _has_power_origin(c)
	pool = pool.filter(func(k: String) -> bool: return defs.has(k) and (allow_tragic or not bool(defs[k].get("tragica", false))) \
		and int(defs[k].get("idade_min", 0)) < age and (powered or not bool(defs[k].get("poder", false))))
	var want := 2 if age < 25 else 3
	var picked: Array = rng.shuffle(pool).slice(0, want)
	var orig := str(c.get("origem_poder", ""))
	var need := str(bio.get("origens_poder", {}).get(orig, {}).get("exige_experiencia", ""))
	if not need.is_empty() and not need in picked and defs.has(need):
		picked.push_front(need)
	if str(r.get("familia", "")) == "filho":
		picked.erase("irmaos")   # os irmãos dele estão no lote; não inventa outros
	if r.has("oficio") and not "oficio" in picked:
		picked.push_front("oficio")
	if orig == "dom" and not "descoberta" in picked and defs.has("descoberta") and int(defs.descoberta.get("idade_min", 0)) < age:
		picked.append("descoberta")
	var out := []
	var cursor := 0
	for k in picked:
		var ed: Dictionary = defs[k]
		var lo := maxi(int(ed.get("idade_min", 0)), cursor)
		if lo >= age:
			continue
		var hi := mini(age - 1, int(ed.get("idade_max", age - 1)))
		if hi < lo:
			continue
		var at := rng.range_i(lo, hi)
		var anos := 0
		if ed.has("anos"):
			var ar: Array = ed.anos
			anos = clampi(rng.range_i(int(ar[0]), int(ar[1])), 1, maxi(1, age - at))
		var oficio := str(r.get("oficio", rng.pick(bio.get("oficios", ["ferreiro"]))))
		var txt := lib.fill(str(rng.pick(ed.get("textos", ["{idade}"]))), {"idade": at, "anos": anos, "lugar_origem": str(c.get("lugar", "")),
			"parente": str(rng.pick(bio.get("parentes", ["alguém"]))), "mentor": str(rng.pick(bio.get("mentores", ["alguém"]))), "oficio": oficio})
		var e := {"tipo": k, "idade": at, "anos": anos, "texto": txt, "tragica": bool(ed.get("tragica", false)), "treino": bool(ed.get("treino", false))}
		if k == "oficio":
			e.oficio = oficio
		out.append(e)
		cursor = at + anos
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.idade) < int(b.idade))
	return out


func _body(rng: ProcRng, c: Dictionary) -> Dictionary:
	var esp := _especie(c)
	var h: Array = esp.get("altura", [1.55, 1.95])
	var age := int(c.get("idade", 20))
	var grow := clampf(0.86 + (age - 12) * 0.02, 0.86, 1.0) if str(c.get("especie", "")) in ["humano", "povo_fera"] else 1.0
	var detail := "#d0152d"
	var emis := "#ffffff"
	if not c.get("poder", {}).is_empty():
		detail = str(c.poder.get("cor", detail))
		emis = detail
	else:
		detail = str(rng.pick(["#c9a24a", "#7a8a9a", "#8a5a3a", "#5a7a5a", "#9a6a8a"]))
	var skin: Array = esp.get("pele", SKIN)
	if str(esp.get("anatomia", "humanoide")) != "humanoide":
		# Povo de outra anatomia: o corpo vem da espécie (cores, tamanho, forma).
		var b := Species.body_for(Species.get_def(registry, str(c.get("especie", ""))), rng)
		b.cores.roupa = str(rng.pick(CLOTH))
		b.cores.roupa2 = str(rng.pick(CLOTH))
		if not c.get("poder", {}).is_empty():
			b.cores.emissao = str(c.poder.get("cor", b.cores.emissao))
		return b
	return {"forma": "humanoide", "altura": snappedf(rng.range_f(float(h[0]), float(h[1])) * grow, 0.01),
		"largura": snappedf(rng.range_f(0.9, 1.12) * float(esp.get("peso", 1.0)), 0.01),
		"musculatura": snappedf(clampf(rng.range_f(0.2, 0.75), 0.0, 1.0), 0.01),
		"capa": str(c.get("perfil", "")) in ["guardiao", "entidade_antiga"] and rng.chance(0.6),
		"ombreiras": str(c.get("perfil", "")) == "guardiao" and rng.chance(0.6), "cabelo": str(rng.pick(HAIR)),
		"cores": {"pele": str(rng.pick(skin)), "roupa": str(rng.pick(CLOTH)), "roupa2": str(rng.pick(CLOTH)), "detalhe": detail,
			"cabelo": str(rng.pick(HAIR_COLORS)), "emissao": emis}}


func _equipment(rng: ProcRng, sh: Dictionary) -> Array:
	var c: Dictionary = sh.campos
	var out := []
	var temps: Dictionary = bio.get("equipamentos", {})
	var vars := {"oficio": str(c.get("oficio", "caça")), "oficio_curto": "caça" if str(c.get("oficio", "")).is_empty() else str(c.oficio), "lugar_origem": str(c.get("lugar", ""))}
	var chances: Dictionary = _perfil().get("equipamento", {})
	var keys: Array = chances.keys()
	keys.sort()
	var hand_used := false
	for k in keys:
		if not temps.has(k) or not rng.sub("eq:" + str(k)).chance(float(chances[k])):
			continue
		var t: Dictionary = temps[k]
		if str(t.get("local", "")) == "mao":
			if hand_used:
				continue
			hand_used = true
		var it := _item_from(t, vars, rng.sub("item:" + str(k)))
		if not it.is_empty():
			it.nome = render(str(it.nome), c)
			out.append({"chave": k, "def": it, "local": str(t.get("local", "bolsa"))})
	# O artefato de onde vem o poder (anexo: equipamento coerente com a origem).
	if str(c.get("origem_poder", "")) == "artefato" and not c.get("poder", {}).is_empty():
		var nome := str(rng.pick(bio.get("artefatos", ["um objeto antigo"])))
		var bare := nome.trim_prefix("um ").trim_prefix("uma ")
		var art := _item_from({"base": "base:item.cristal_vermelho", "nome": bare.left(1).to_upper() + bare.substr(1), "local": "bolsa", "sem_consumo": true}, vars, rng.sub("artefato"))
		art.descricao = "De onde vem o poder de %s: %s. Carregado, concede %s." % [str(c.get("nome", "?")), nome, str(c.poder.get("nome", "o poder"))]
		art.poderes = [{"poder": str(c.poder.id), "quando": "carregado", "energia": "portador"}]
		art.categorias = ["artefato", "foco"]
		art.vinculo = {"modo": "nenhum"}
		out.append({"chave": "artefato", "def": art, "local": "bolsa", "artefato": true})
	return out


## Item novo a partir de um modelo da FORJA: nome, tamanho e dano próprios; a cópia é GERADA (sua),
## nunca o exemplo em si.
func _item_from(t: Dictionary, vars: Dictionary, rng: ProcRng) -> Dictionary:
	var src := registry.get_def(str(t.get("base", ""))) if registry != null else {}
	if src.is_empty():
		return {}
	var d := src.duplicate(true)
	d.id = ForjaUUID.v4()
	d.nome = lib.fill(str(t.get("nome", src.get("nome", "Item"))), vars)
	d.origem = "gerado"
	var tags: Array = d.get("tags", []).duplicate()
	tags.erase("exemplo")
	tags.append("gerado")
	d.tags = tags
	d.erase("universo")
	d.revision = 1
	var sc := float(t.get("escala", 1.0))
	if d.has("corpo"):
		var cp: Dictionary = d.corpo
		for k in ["altura", "largura"]:
			if cp.has(k):
				cp[k] = snappedf(float(cp[k]) * sc, 0.01)
		if t.has("cores"):
			cp.cores = ContentRegistry.deep_merge(cp.get("cores", {}), t.cores)
	var props: Dictionary = d.get("propriedades", {})
	if t.has("dano") and props.has("dano"):
		props.dano.base = float(t.dano) * rng.range_f(0.9, 1.1)
		props.dano.base = snappedf(float(props.dano.base), 0.5)
	if t.has("alcance") and props.has("alcance"):
		props.alcance.base = float(t.alcance)
	if props.has("massa"):
		props.massa.base = snappedf(float(props.massa.base) * sc, 0.05)
	if t.has("tipo_dano"):
		d.tipo_dano = str(t.tipo_dano)
	if bool(t.get("sem_consumo", false)):
		d.erase("ao_consumir")
		var cats: Array = d.get("categorias", []).duplicate()
		cats.erase("consumivel")
		cats.erase("energetico")
		d.categorias = cats
		props.erase("energia_armazenada")
	return d


# ================================================================== validação

## Problemas da ficha, em português, com código e se dá para corrigir sozinho.
func validate(sh: Dictionary, batch: Array = []) -> Array:
	_cur_perfil = _perfil_of(sh.campos)
	var c: Dictionary = sh.campos
	var p := []
	var esp := _especie(c)
	var age := int(c.get("idade", 0))
	if str(c.get("nome", "")).strip_edges().is_empty():
		p.append({"codigo": "nome_vazio", "texto": "Sem nome.", "corrigivel": true})
	if age > int(esp.get("idade_max", 110)):
		p.append({"codigo": "idade_especie", "texto": "%d anos é mais do que um(a) %s vive (máx. %d)." % [age, esp.get("rotulo", "?"), int(esp.get("idade_max", 110))], "corrigivel": true})
	var years := _years(c)
	var budget := age - int(esp.get("maturidade", 12))
	var justified := str(c.get("perfil", "")) == "entidade_antiga" or str(c.get("especie", "")) == "constructo"
	if years > maxi(budget, 0) and not justified:
		p.append({"codigo": "experiencia_idade", "texto": "%d anos de experiência com só %d de idade (começou antes dos %d?)." % [years, age, int(esp.get("maturidade", 12))], "corrigivel": true})
	for e in c.get("experiencias", []):
		if int(e.get("idade", 0)) > age or int(e.get("idade", 0)) + int(e.get("anos", 0)) > age + 1:
			p.append({"codigo": "experiencia_futuro", "texto": "\"%s\" acontece depois da idade atual." % str(e.get("texto", "")), "corrigivel": true})
			break
	var ev: Dictionary = c.get("evolucao", {})
	if float(ev.get("potencial", 0.0)) < float(ev.get("forca", 0.0)):
		p.append({"codigo": "potencial", "texto": "Potencial menor que a força de agora.", "corrigivel": true})
	var orig: Dictionary = bio.get("origens_poder", {}).get(str(c.get("origem_poder", "")), {})
	var has_power: bool = not c.get("poder", {}).is_empty()
	if bool(orig.get("gera_poder", false)) != has_power:
		p.append({"codigo": "poder_origem", "texto": "A origem \"%s\" não combina com %s." % [orig.get("rotulo", c.get("origem_poder", "?")), "ter poder" if has_power else "não ter poder"], "corrigivel": true})
	if has_power and registry != null:
		var errs := powers.validate(c.poder, registry)
		if not errs.is_empty():
			p.append({"codigo": "poder_invalido", "texto": "O poder não compila: %s" % errs[0], "corrigivel": true})
	if not has_power:
		var needs := PackedStringArray()
		for f in ["desejo", "conflito", "limitacao"]:
			if _needs_power_but_none(c, f):
				needs.append(f)
		if (c.get("experiencias", []) as Array).any(func(e: Dictionary) -> bool: return bool(bio.get("experiencias", {}).get(str(e.tipo), {}).get("poder", false))):
			needs.append("experiencias")
		if not needs.is_empty():
			p.append({"codigo": "requer_poder", "texto": "Sem poder, mas %s fala de poder." % ", ".join(needs), "corrigivel": true, "campos": needs})
	var need := str(orig.get("exige_experiencia", ""))
	if not need.is_empty() and not (c.get("experiencias", []) as Array).any(func(e: Dictionary) -> bool: return str(e.tipo) == need):
		p.append({"codigo": "treino_sem_mentor", "texto": "Aprendeu por treino, mas o passado não tem com quem treinou.", "corrigivel": true})
	if bool(orig.get("artefato", false)) and not (c.get("equipamento", []) as Array).any(func(e: Dictionary) -> bool: return bool(e.get("artefato", false))):
		p.append({"codigo": "artefato_ausente", "texto": "O poder vem de um artefato que ele não carrega.", "corrigivel": true})
	# Vínculos: alvo existe no lote e tem o recíproco.
	for v in sh.get("vinculos", []):
		var j := int(v.get("indice", -1))
		if batch.is_empty():
			break
		if j < 0 or j >= batch.size():
			p.append({"codigo": "vinculo_inexistente", "texto": "Vínculo com alguém que não está no lote.", "corrigivel": true})
			continue
		var other: Dictionary = batch[j]
		if not (other.get("vinculos", []) as Array).any(func(w: Dictionary) -> bool: return int(w.get("indice", -1)) == int(sh.indice)):
			p.append({"codigo": "vinculo_reciproco", "texto": render("%s é %s %s, mas não o contrário." % [c.nome, ROTULO_VINCULO.get(str(v.tipo), str(v.tipo)), other.campos.nome], c), "corrigivel": true})
		if str(v.tipo) in ["pai", "mae"] and int(other.campos.get("idade", 0)) + 14 > age:
			p.append({"codigo": "familia_idade", "texto": "%s tem %d anos e um(a) filho(a) de %d." % [c.nome, age, int(other.campos.get("idade", 0))], "corrigivel": true})
		if bool(esp.get("sem_familia", false)) and str(v.tipo) in ["pai", "mae", "filho", "irmao"]:
			p.append({"codigo": "constructo_familia", "texto": "Constructo não tem família de sangue.", "corrigivel": true})
	if not batch.is_empty():
		for other in batch:
			if int(other.indice) != int(sh.indice) and str(other.campos.get("nome", "")) == str(c.get("nome", "")):
				p.append({"codigo": "nome_repetido", "texto": "Nome repetido no lote: %s." % c.nome, "corrigivel": true})
				break
	return p


## Corrige o que der (sem mexer em campo travado quando há outro jeito) e revalida.
func fix(sh: Dictionary, batch: Array = []) -> Array:
	for _round in 3:
		var probs := validate(sh, batch)
		if probs.is_empty():
			break
		for pr in probs:
			_fix_one(sh, str(pr.codigo), batch)
	sh.problemas = validate(sh, batch)
	return sh.problemas


func _fix_one(sh: Dictionary, code: String, batch: Array) -> void:
	var c: Dictionary = sh.campos
	var esp := _especie(c)
	match code:
		"nome_vazio", "nome_repetido":
			sh.rolagens.nome = int(sh.rolagens.get("nome", 0)) + 1
			_gen_field(sh, "nome")
		"idade_especie":
			c.idade = int(esp.get("idade_max", 110))
		"experiencia_idade", "experiencia_futuro":
			# Encaixa o passado na idade: começa depois da maturidade e cabe até hoje.
			var age := int(c.get("idade", 20))
			var room := maxi(age - int(esp.get("maturidade", 12)), 0)
			var years := _years(c)
			var k := float(room) / float(years) if years > room and years > 0 else 1.0
			var cursor := int(esp.get("maturidade", 12))
			for e in c.get("experiencias", []):
				if int(e.get("anos", 0)) > 0:
					e.anos = maxi(0, int(floor(int(e.anos) * k)))
				e.idade = clampi(maxi(int(e.idade), cursor if int(e.get("anos", 0)) > 0 else 0), 0, maxi(age - 1, 0))
				if int(e.idade) + int(e.get("anos", 0)) > age:
					e.anos = maxi(0, age - int(e.idade))
				cursor = int(e.idade) + int(e.get("anos", 0))
				e.texto = _retext(e, c)
			_gen_field(sh, "evolucao")
		"potencial":
			c.evolucao.potencial = roundf(float(c.evolucao.forca) * 1.5)
		"poder_origem", "poder_invalido":
			if "poder" in sh.travados and code == "poder_origem":
				sh.rolagens.origem_poder = int(sh.rolagens.get("origem_poder", 0)) + 1
				_gen_field(sh, "origem_poder")
			sh.rolagens.poder = int(sh.rolagens.get("poder", 0)) + (3 if code == "poder_invalido" else 1)
			_gen_field(sh, "poder")
			_gen_field(sh, "equipamento")
			_gen_field(sh, "objetivo")
		"treino_sem_mentor":
			sh.rolagens.experiencias = int(sh.rolagens.get("experiencias", 0)) + 1
			_gen_field(sh, "experiencias")
			_gen_field(sh, "evolucao")
		"artefato_ausente":
			_gen_field(sh, "equipamento")
		"requer_poder":
			for f in ["desejo", "conflito", "limitacao", "experiencias"]:
				var bad := _needs_power_but_none(c, f) if f != "experiencias" else (c.get("experiencias", []) as Array).any(func(e: Dictionary) -> bool: return bool(bio.get("experiencias", {}).get(str(e.tipo), {}).get("poder", false)))
				if bad:
					sh.rolagens[f] = int(sh.rolagens.get(f, 0)) + 1
					_gen_field(sh, f)
			_gen_field(sh, "evolucao")
		"vinculo_inexistente":
			sh.vinculos = (sh.vinculos as Array).filter(func(v: Dictionary) -> bool: return int(v.get("indice", -1)) >= 0 and int(v.indice) < batch.size())
		"vinculo_reciproco":
			for v in sh.vinculos:
				var j := int(v.indice)
				if j < 0 or j >= batch.size():
					continue
				var other: Dictionary = batch[j]
				if not (other.vinculos as Array).any(func(w: Dictionary) -> bool: return int(w.get("indice", -1)) == int(sh.indice)):
					(other.vinculos as Array).append({"tipo": str(RECIPROCO.get(str(v.tipo), str(v.tipo))) if not str(v.tipo) in ["pai", "mae"] else "filho", "indice": int(sh.indice)})
		"familia_idade":
			for v in sh.vinculos:
				if str(v.tipo) in ["pai", "mae"] and int(v.indice) < batch.size():
					c.idade = maxi(int(c.idade), int(batch[int(v.indice)].campos.get("idade", 0)) + 18)
		"constructo_familia":
			sh.vinculos = (sh.vinculos as Array).filter(func(v: Dictionary) -> bool: return not str(v.tipo) in ["pai", "mae", "filho", "irmao"])


func _retext(e: Dictionary, c: Dictionary) -> String:
	var t := str(e.get("texto", ""))
	# Reescreve só números de idade/anos dos modelos conhecidos (o resto do texto fica).
	var re := RegEx.create_from_string("aos \\d+ anos")
	t = re.sub(t, "aos %d anos" % int(e.idade))
	var re2 := RegEx.create_from_string("\\d+ anos (ajudando|como|com|na guarda)")
	var m := re2.search(t)
	if m != null:
		t = t.replace(m.get_string(), "%d anos %s" % [int(e.get("anos", 0)), m.get_string(1)])
	var re3 := RegEx.create_from_string("por \\d+ anos")
	t = re3.sub(t, "por %d anos" % int(e.get("anos", 0)))
	return t


# ================================================================== leitura

## Resumo narrativo (PASSADO PROPOSTO, antes da simulação).
func summary(sh: Dictionary) -> String:
	var c: Dictionary = sh.campos
	var esp := _especie(c)
	var parts := PackedStringArray()
	parts.append("%s, %d anos, %s de %s (%s)." % [c.get("nome", "?"), int(c.get("idade", 0)), esp.get("rotulo", "?"), c.get("lugar", "?"), c.get("era", "?")])
	var ex := PackedStringArray()
	for e in c.get("experiencias", []):
		ex.append(str(e.texto))
	if not ex.is_empty():
		var s := "; ".join(ex)
		parts.append(s[0].to_upper() + s.substr(1) + ".")
	parts.append("Quer %s, mas %s." % [str(c.get("desejo", {}).get("texto", "?")), _conflict_text(c)])
	var vals: Array = c.get("valores", [])
	if not vals.is_empty():
		parts.append("Valoriza %s." % " e ".join(PackedStringArray(vals)))
	var orig: Dictionary = bio.get("origens_poder", {}).get(str(c.get("origem_poder", "")), {})
	var nucleo := str(c.get("poder", {}).get("nome", "")).split(" ")[0] if not c.get("poder", {}).is_empty() else ""
	var art := ""
	for e in c.get("equipamento", []):
		if bool(e.get("artefato", false)):
			art = str(e.def.get("nome", "")).to_lower()
	parts.append(lib.fill(str(orig.get("texto", "")), {"nucleo": nucleo.to_lower(), "lugar_origem": str(c.get("lugar", "")), "artefato": art if not art.is_empty() else "um objeto"}))
	if not c.get("limitacao", {}).is_empty():
		parts.append("Limitação: %s." % str(c.limitacao.texto))
	return render(" ".join(parts), c)


func _conflict_text(c: Dictionary) -> String:
	var cf: Variant = c.get("conflito", "")
	return str(cf.get("texto", "")) if cf is Dictionary else str(cf)


func relations_text(sh: Dictionary, batch: Array) -> PackedStringArray:
	var out := PackedStringArray()
	for v in sh.get("vinculos", []):
		var j := int(v.get("indice", -1))
		if j >= 0 and j < batch.size():
			out.append(render("%s %s" % [ROTULO_VINCULO.get(str(v.tipo), str(v.tipo)), batch[j].campos.get("nome", "?")], sh.campos))
	return out


# ================================================================== definição e aprovação

## A ficha vira uma definição de personagem (ainda não gravada). ids: índice da ficha -> id da
## definição, para os vínculos apontarem só para quem foi aprovado.
func to_def(sh: Dictionary, ids: Dictionary = {}, batch: Array = []) -> Dictionary:
	_cur_perfil = _perfil_of(sh.campos)
	var c: Dictionary = sh.campos
	var r: Dictionary = sh.restricoes
	var papel: Dictionary = bio.get("papeis", {}).get(str(c.get("papel", "heroi")), {})
	var ev: Dictionary = c.get("evolucao", {})
	var forca := float(ev.get("forca", 10.0))
	var lim: Dictionary = c.get("limitacao", {}).get("efeito", {}) if not c.get("limitacao", {}).is_empty() else {}
	var has_power: bool = not c.get("poder", {}).is_empty()
	var props := {
		"forca": {"base": forca, "teto": "sem_teto"},
		"integridade_max": {"base": roundf(120.0 + forca * 8.0)},
		"integridade": {"base": roundf(120.0 + forca * 8.0)},
		"resistencia": {"base": roundf(3.0 + forca * 0.4)},
		"velocidade": {"base": 6.2},
		"tecnica": {"base": float(ev.get("tecnica", 5))},
		"idade": {"tipo": "float", "base": float(c.get("idade", 20)), "min": 0, "rotulo": "Idade", "unidade": "anos"},
	}
	if has_power:
		props.energia_max = {"base": 140.0}
		props.energia = {"base": 140.0}
	if lim.has("chave") and props.has(str(lim.chave)):
		props[str(lim.chave)].base = snappedf(float(props[str(lim.chave)].base) * float(lim.get("mult", 1.0)), 0.1)
		if str(lim.chave) == "integridade_max":
			props.integridade.base = props.integridade_max.base
		if str(lim.chave) == "energia_max":
			props.energia.base = props.energia_max.base
	var pot := float(ev.get("potencial", forca * 10.0))
	var evo := {"modalidade": "organica", "nota": "Gerado para crescer: começa pelo que a biografia permite e evolui pelo que acontecer de verdade.",
		"propriedades": {
			"forca": {"curva": {"tipo": "retornos_decrescentes", "maximo": pot - forca, "escala": 900}, "potencial": pot, "regressao_dia": 0.05},
			"integridade_max": {"curva": {"tipo": "retornos_decrescentes", "maximo": (pot - forca) * 4.0, "escala": 1800}, "potencial": 120.0 + pot * 8.0},
			"tecnica": {"curva": {"tipo": "linear", "taxa": 1.0}, "potencial": 90},
		}}
	var power_id := ""
	var artifact := false
	for e in c.get("equipamento", []):
		if bool(e.get("artefato", false)):
			artifact = true
	if has_power:
		power_id = str(c.poder.id)
		evo.maestria = {power_id: {"aspectos": {"custo": -0.4, "potencia": 1.0, "alcance": 0.5, "intensidade": 0.5}, "max": 100, "por_uso": 0.3,
			"descoberta": {"modo": "aprovacao", "minima": 25, "a_cada": 25}}}
	var goals: Array = (c.get("objetivo", {}).get("vida", []) as Array).duplicate(true)
	for g in goals:
		if str(g.tipo) == "dominar_poder":
			g.poder = power_id
			g.maestria = 60
	var links := []
	for v in sh.get("vinculos", []):
		var j := int(v.get("indice", -1))
		if ids.has(j):
			links.append({"tipo": str(v.tipo), "com": str(ids[j]), "nome": str(batch[j].campos.get("nome", "")) if j < batch.size() else ""})
	var tags: Array = ["gerado", str(c.get("perfil", ""))]
	for t in papel.get("tags", []):
		tags.append(t)
	if bool(r.get("populacao", false)):
		tags.append("populacao")
	var oficio := render(str(c.get("oficio", "")), c)
	var titulo := str(_perfil().get("rotulo_f" if str(c.get("genero", "m")) == "f" and _perfil().has("rotulo_f") else "rotulo", ""))
	if not oficio.is_empty():
		titulo = oficio
	if r.has("faccao"):
		titulo = "%s da %s" % [titulo, r.faccao] if not bool(r.get("lider", false)) else "líder da %s" % r.faccao
	var d := {
		"id": str(sh.get("def_id", ForjaUUID.v4())), "tipo": "entidade", "schema_version": DefTypes.SCHEMA_VERSION, "revision": 1,
		"nome": str(c.get("nome", "?")), "titulo": titulo,
		"descricao": render("%s Quer %s." % [str(c.get("motivo", "")).split(":")[0] + ".", str(c.get("desejo", {}).get("texto", ""))], c),
		"tags": tags, "universo": str(sh.opcoes.get("universo", "")), "canon": "canon",
		"especie": Species.id_of(str(c.get("especie", "humano"))),
		"origem": "populacao" if bool(r.get("populacao", false)) else "gerado",
		"identidade": {
			"especie": str(_especie(c).get("rotulo", "")), "origem": str(bio.get("origens_poder", {}).get(str(c.get("origem_poder", "")), {}).get("rotulo", "")),
			"lugar": str(c.get("lugar", "")), "cultura": str(c.get("cultura", "")), "era": str(c.get("era", "")),
			"objetivos": render(str(c.get("objetivo", {}).get("texto", "")), c), "desejo": render(str(c.get("desejo", {}).get("texto", "")), c),
			"conflito": render(_conflict_text(c), c), "valores": c.get("valores", []).duplicate(), "motivo": render(str(c.get("motivo", "")), c),
			"genero": str(c.get("genero", "")), "linhagem": str(r.get("sobrenome", "")),
			"limitacao": str(c.get("limitacao", {}).get("texto", "")), "faccao": str(r.get("faccao", "")),
			"biografia": "Passado proposto (antes da simulação): " + summary(sh),
			"passado_proposto": true, "experiencias": (c.get("experiencias", []) as Array).map(func(e: Dictionary) -> Dictionary:
				var x := e.duplicate(true)
				x.texto = render(str(x.texto), c)
				return x), "vinculos": links,
			"tracos": c.get("personalidade", {}).get("tracos", []).duplicate(),
		},
		# Feitos de verdade só vêm da simulação (crônica). Nada de batalhas inventadas.
		"feitos": [],
		"corpo": (c.get("aparencia", {}) as Dictionary).duplicate(true),
		"poderes": [c.poder.duplicate(true)] if has_power and not artifact else [],
		"propriedades": props,
		"personalidade": {"agressividade": c.personalidade.agressividade, "cautela": c.personalidade.cautela, "paciencia": c.personalidade.paciencia, "tracos": c.personalidade.tracos.duplicate()},
		"derrota": {"politica": "incapacitar", "segundos": 8, "restaurar": 0.4},
		"evolucao": evo,
		"vida": {"objetivos": goals, "personalidade": (c.personalidade.get("vida", {}) as Dictionary).duplicate(), "percepcao": 30},
		"gerado_por": {"gerador": "HeroSheetGenerator", "versao": VERSION, "seed": int(sh.seed), "indice": int(sh.indice), "perfil": str(c.get("perfil", "")), "rolagens": (sh.rolagens as Dictionary).duplicate()},
	}
	var initial := []
	for e in c.get("equipamento", []):
		initial.append({"item_def": e.def, "local": str(e.get("local", "bolsa"))})
	if not initial.is_empty():
		d.itens_iniciais = initial
	if artifact and has_power:
		d.poder_de_artefato = power_id
	return d


## Aprova as fichas escolhidas: grava na biblioteca e põe cada uma no universo, na região dada.
## Tudo ou nada: se uma ficha tem problema, nada é gravado; se uma gravação falha, o que já foi
## gravado volta para fora. Fichas não aprovadas não mudam nada. controlavel: entra na lista de
## "Entrar controlando".
func approve(sheets: Array, indices: Array, session: UniverseSession, region_id: String, controlavel: bool = true) -> Dictionary:
	var notes := PackedStringArray()
	if session == null or session.region(region_id).is_empty():
		return {"ok": false, "erro": "escolha um lugar do universo para eles entrarem"}
	var chosen := []
	for i in indices:
		var k := int(i)
		if k < 0 or k >= sheets.size():
			return {"ok": false, "erro": "ficha %d não existe" % k}
		if bool(sheets[k].get("aprovada", false)):
			return {"ok": false, "erro": "%s já foi aprovado(a)" % sheets[k].campos.get("nome", "?")}
		var probs := validate(sheets[k], sheets)
		if not probs.is_empty():
			return {"ok": false, "erro": "%s: %s (corrija antes de aprovar)" % [sheets[k].campos.get("nome", "?"), probs[0].texto], "problemas": probs}
		chosen.append(k)
	if chosen.is_empty():
		return {"ok": false, "erro": "nenhuma ficha escolhida"}
	var ids := {}
	for k in chosen:
		sheets[k].def_id = str(sheets[k].get("def_id", ForjaUUID.v4()))
		ids[k] = str(sheets[k].def_id)
	for k in chosen:
		for v in sheets[k].vinculos:
			if not ids.has(int(v.indice)):
				notes.append("Vínculo de %s com %s ficou de fora (não aprovado)." % [sheets[k].campos.nome, sheets[int(v.indice)].campos.get("nome", "?")])
	var saved := []
	var fail := ""
	var defs := []
	for k in chosen:
		var d := to_def(sheets[k], ids, sheets)
		# Poder (também o do artefato) e itens viram definições próprias, GERADAS.
		var c: Dictionary = sheets[k].campos
		if not c.get("poder", {}).is_empty():
			var pr := registry.save_def(c.poder.duplicate(true))
			if not pr.ok:
				fail = "poder de %s: %s" % [d.nome, pr.erro]
				break
			saved.append(str(c.poder.id))
			if not d.poderes.is_empty():
				d.poderes = [str(c.poder.id)]
		var initial := []
		for spec in d.get("itens_iniciais", []):
			var idf: Dictionary = (spec.item_def as Dictionary).duplicate(true)
			idf.origem = d.origem
			var ir := registry.save_def(idf)
			if not ir.ok:
				fail = "item de %s: %s" % [d.nome, ir.erro]
				break
			saved.append(str(idf.id))
			var where := str(spec.local)
			initial.append({"item": str(idf.id), "local": "inventario" if where == "bolsa" else where})
		if not fail.is_empty():
			break
		if not initial.is_empty():
			d.itens_iniciais = initial
		var er := registry.save_def(d)
		if not er.ok:
			fail = "%s: %s" % [d.nome, er.erro]
			break
		saved.append(str(d.id))
		defs.append([k, er.def])
	if not fail.is_empty():
		for id in saved:
			registry.delete_def(str(id), true)
		return {"ok": false, "erro": "nada foi gravado — " + fail}
	var iids := []
	var n := defs.size()
	for idx in n:
		var k := int(defs[idx][0])
		var d2: Dictionary = defs[idx][1]
		var r: Dictionary = sheets[k].restricoes
		var papel: Dictionary = bio.get("papeis", {}).get(str(sheets[k].campos.get("papel", "heroi")), {})
		var a := TAU * float(idx) / float(maxi(n, 1))
		var dist := 4.0 + 1.5 * float(idx % 3)
		var team := int(r.get("equipe", papel.get("equipe", 0)))
		var iid := session.add_instance(d2.id, region_id, Vector3(cos(a), 0, sin(a)) * dist, team)
		if iid.is_empty():
			continue
		var rec: Dictionary = session.instances()[iid]
		rec.importante = bool(papel.get("importante", true)) and not bool(r.get("populacao", false))
		rec.controlavel = controlavel
		iids.append(iid)
		sheets[k].aprovada = true
	return {"ok": true, "entidades": defs.map(func(x: Array) -> String: return str(x[1].id)), "instancias": iids, "notas": notes}


# ================================================================== rascunho

## Rascunho guardado fora do mundo (não é cânone nem entra em universo).
static func save_draft(sheets: Array, path: String = "user://forja/rascunhos/geracao.json") -> Error:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	return AtomicFile.write_json(path, {"forja_rascunho": 1, "salvo_em": DefTypes.now_iso(), "fichas": sheets})


static func load_draft(path: String = "user://forja/rascunhos/geracao.json") -> Array:
	var r := AtomicFile.read_json(path)
	if not r.ok or typeof(r.data) != TYPE_DICTIONARY:
		return []
	return r.data.get("fichas", [])
