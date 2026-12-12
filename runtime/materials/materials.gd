class_name Materials
extends RefCounted
## Materiais que reagem (Etapa 8). Só leitura e contas: de que material é cada peça de um item, como
## ele reage a pancada, corte, calor, frio, vibração e água, que estado isso deixa no item e o que
## esse estado muda. Tudo vem da definição "material" da biblioteca e das regras em
## content/procgen/materiais.json.
##
## O estado do item fica nas propriedades dele ("mat_<estado>", de 0 a 1), então vai junto na
## gravação sem campo novo — tanto no item de corpo inteiro (PropertySet) quanto no registro do
## universo (dicionário de propriedades).

const PREFIX := "mat_"


static func rules() -> Dictionary:
	return ProcLibrary.shared().section("materiais")


static func families() -> Dictionary:
	return rules().get("familias", {})


static func states() -> Dictionary:
	return rules().get("estados", {})


static func id_of(key: String) -> String:
	if key.is_empty():
		return ""
	return key if key.contains(":") or key.contains("-") else "base:material." + key


static func get_def(reg: ContentRegistry, key: String) -> Dictionary:
	if key.is_empty():
		return {}
	if _override != null:
		return _override.find(id_of(key))
	if reg == null:
		return {}
	var id := id_of(key)
	return reg.get_def(id) if reg.has(id) else {}


static func all(reg: ContentRegistry) -> Array:
	var out: Array = reg.list("material") if reg != null else []
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("nome", "")) < str(b.get("nome", "")))
	return out


static func nome(mat: Dictionary) -> String:
	return str(mat.get("nome", "material"))


static func family(mat: Dictionary) -> String:
	var f := str(mat.get("familia", "metal"))
	return f if families().has(f) else "metal"


static func prop(mat: Dictionary, key: String) -> float:
	return clampf(float(mat.get("propriedades", {}).get(key, 50.0)), 0.0, 100.0)


## Material novo em branco, a partir de um que já existe (a Forja de Materiais parte daqui).
static func blank(nome_: String, base: Dictionary = {}) -> Dictionary:
	var d := {"id": ForjaUUID.v4(), "tipo": "material", "schema_version": DefTypes.SCHEMA_VERSION, "revision": 1,
		"nome": nome_, "descricao": "", "tags": [], "familia": family(base) if not base.is_empty() else "metal",
		"propriedades": {}, "densidade": float(base.get("densidade", 7.8)), "aparencia": (base.get("aparencia", {"cor": "#b8c0cc"}) as Dictionary).duplicate(true)}
	for k in rules().get("propriedades", {}):
		d.propriedades[k] = prop(base, str(k)) if not base.is_empty() else 50.0
	if base.has("reacoes"):
		d.reacoes = (base.reacoes as Array).duplicate(true)
	if bool(base.get("enferruja", false)):
		d.enferruja = true
	return d


# ------------------------------------------------------------------ peças de um item

## Categoria do item para as reações: arma | escudo | armadura | construcao | outro.
static func category(item_def: Dictionary) -> String:
	if item_def.has("escudo"):
		return "escudo"
	var cats: Array = item_def.get("categorias", [])
	var table: Dictionary = rules().get("categorias", {})
	for c in ["arma", "armadura", "construcao"]:
		for x in table.get(c, []):
			if x in cats:
				return c
	if item_def.get("propriedades", {}).has("dano"):
		return "arma"
	if item_def.has("equipavel"):
		return "armadura"
	return "outro"


## Peças do item, cada uma com o seu material: [{id, rotulo, material, parte}]. `parte` é a fração do
## item que a peça é (soma 1). Item sem peças declaradas tem uma só, do material principal.
static func pieces(item_def: Dictionary) -> Array:
	var out := []
	var total := 0.0
	for p in item_def.get("pecas", []):
		if typeof(p) != TYPE_DICTIONARY or str(p.get("material", "")).is_empty():
			continue
		var w := maxf(0.01, float(p.get("parte", 1.0)))
		total += w
		out.append({"id": str(p.get("id", "peca%d" % out.size())), "rotulo": str(p.get("rotulo", p.get("id", "peça"))), "material": id_of(str(p.material)), "parte": w})
	if out.is_empty():
		# Montado na Oficina de Objetos: cada peça desenhada pode ter o seu material; as do mesmo
		# material contam juntas, pelo volume. Peça sem material usa o do item.
		var m := str(item_def.get("material", ""))
		var by := {}
		var order := []
		for vp in item_def.get("corpo", {}).get("pecas", []):
			if typeof(vp) != TYPE_DICTIONARY:
				continue
			var pm := str(vp.get("material", m))
			if pm.is_empty():
				continue
			var vol := piece_liters(vp)
			if not by.has(pm):
				by[pm] = 0.0
				order.append(pm)
			by[pm] = float(by[pm]) + vol
			total += vol
		if order.size() > 1 or (order.size() == 1 and id_of(str(order[0])) != id_of(m)):
			for pm2 in order:
				out.append({"id": str(pm2).get_slice(".", 1) if str(pm2).contains(".") else str(pm2), "rotulo": "parte", "material": id_of(str(pm2)), "parte": float(by[pm2]) / maxf(0.000001, total)})
			return out
		return [{"id": "corpo", "rotulo": "corpo", "material": id_of(m), "parte": 1.0}] if not m.is_empty() else []
	for p2 in out:
		p2.parte = float(p2.parte) / total
	return out


static func has_material(item_def: Dictionary) -> bool:
	return not pieces(item_def).is_empty()


## Item encantado (`"encantado": true`): o encanto segura a forma — tem material, mas não reage.
## Os artefatos que vêm com a FORJA são assim, para continuarem funcionando como sempre.
static func reacts(item_def: Dictionary) -> bool:
	return has_material(item_def) and not (item_def.get("encantado", false) is bool and item_def.get("encantado", false))


## O material principal (a peça maior).
static func main(reg: ContentRegistry, item_def: Dictionary) -> Dictionary:
	var best := {}
	var bw := -1.0
	for p in pieces(item_def):
		if float(p.parte) > bw:
			bw = float(p.parte)
			best = get_def(reg, str(p.material))
	return best


## Volume de uma peça desenhada na Oficina, em litros (a caixa da peça; esfera e cilindro ocupam menos).
static func piece_liters(vp: Dictionary) -> float:
	var e: Variant = vp.get("escala", [0.2, 0.2, 0.2])
	var v := 0.008
	if e is Array and (e as Array).size() >= 3:
		v = absf(float(e[0]) * float(e[1]) * float(e[2]))
	var k: float = {"esfera": 0.52, "cilindro": 0.79, "cone": 0.26, "capsula": 0.65}.get(str(vp.get("forma", "cubo")), 1.0)
	return v * k * 1000.0 * (2.0 if bool(vp.get("espelhar_x", false)) else 1.0)


## Volume do item inteiro em litros: as peças desenhadas, ou a caixa do corpo quando não há peças.
static func liters(item_def: Dictionary) -> float:
	var corpo: Dictionary = item_def.get("corpo", {})
	var t := 0.0
	for vp in corpo.get("pecas", []):
		if typeof(vp) == TYPE_DICTIONARY:
			t += piece_liters(vp)
	if t > 0.0:
		return t
	var h := float(corpo.get("altura", 0.3))
	var w := float(corpo.get("largura", 0.3))
	# Formas prontas: quanto material vai nelas (uma armadura é casca, não bloco maciço).
	match str(corpo.get("forma", "")):
		"armadura":
			return 1.6 * h / 1.7 * w
		"espada":
			return 0.3 * w
		"escudo":
			return 2.5 * maxf(h, w) / 0.5
	return h * w * minf(h, w) * 0.3 * 1000.0


## Peso do item pelo material: volume em litros × peso por volume de cada peça (MT-01).
static func mass_for(reg: ContentRegistry, item_def: Dictionary, liters: float) -> float:
	var m := 0.0
	for p in pieces(item_def):
		m += liters * float(p.parte) * float(get_def(reg, str(p.material)).get("densidade", 1.0))
	return m


# ------------------------------------------------------------------ reações

## As reações de um material: as dele (editadas no modo avançado) ou as da família.
static func reactions(mat: Dictionary) -> Array:
	if mat.get("reacoes", null) is Array:
		return mat.reacoes
	return families().get(family(mat), {}).get("reacoes", [])


## Limiar e escala de uma reação para ESTE material: as regras dão os números para um material
## médio (propriedade 50); mais duro, mais resistente ao calor etc. sobem os dois na mesma proporção.
static func threshold(mat: Dictionary, r: Dictionary) -> Array:
	var g: Dictionary = rules().get("gatilhos", {}).get(str(r.get("gatilho", "")), {})
	var key := str(g.get("prop", ""))
	var k := 1.0 if key.is_empty() else maxf(0.04, prop(mat, key) / 50.0)
	return [float(r.get("limiar", 0.0)) * k, maxf(1.0, float(r.get("escala", 100.0)) * k)]


## Gatilhos que um tipo de dano dispara: [[gatilho, fator], …].
static func triggers_of(tipo: String) -> Array:
	var t: Dictionary = rules().get("tipos_dano", {})
	# Tipo fora da tabela (veneno, dreno, psíquico, treino…) não mexe em material nenhum.
	return t.get(tipo, [])


## Nível de um estado no item (0 a 1). `props` é PropertySet ou o dicionário de propriedades gravado.
static func level(props: Variant, estado: String) -> float:
	var key := PREFIX + estado
	if props is PropertySet:
		return _unit((props as PropertySet).num(key)) if (props as PropertySet).has(key) else 0.0
	if props is Dictionary:
		return _unit(float((props as Dictionary).get("base", {}).get(key, 0.0)))
	return 0.0


## Nível sempre entre 0 e 1 (save mexido à mão ou conta estragada não vira "375% menos").
static func _unit(v: float) -> float:
	return 0.0 if is_nan(v) else clampf(v, 0.0, 1.0)


static func set_level(props: Variant, estado: String, v: float) -> void:
	var key := PREFIX + estado
	var val := clampf(v, 0.0, 1.0)
	if props is PropertySet:
		var ps := props as PropertySet
		if not ps.has(key):
			ps.define(key, {"tipo": "float", "base": val, "min": 0.0, "max": 1.0, "rotulo": str(states().get(estado, {}).get("rotulo", estado)), "oculto": true})
		ps.set_base(key, val)
	elif props is Dictionary:
		var d := props as Dictionary
		if not d.has("defs"):
			d.defs = {}
		if not d.has("base"):
			d.base = {}
		if not d.defs.has(key):
			d.defs[key] = {"tipo": "float", "base": val, "min": 0.0, "max": 1.0, "rotulo": str(states().get(estado, {}).get("rotulo", estado)), "oculto": true}
		d.base[key] = val


## Todos os estados do item: {estado: nível}, só os acima de zero.
static func state_of(props: Variant) -> Dictionary:
	var out := {}
	for e in states():
		var l := level(props, str(e))
		if l > 0.001:
			out[e] = l
	return out


static func damaged(props: Variant) -> bool:
	return not state_of(props).is_empty()


## Um gatilho bate no item. Devolve o que mudou: [{estado, peca, material, antes, depois, quebrou}].
## Nada é sorteado: a mesma pancada dá sempre o mesmo resultado.
static func react(reg: ContentRegistry, item_def: Dictionary, props: Variant, gatilho: String, intensidade: float, opts: Dictionary = {}) -> Array:
	var out := []
	if intensidade <= 0.0 or not reacts(item_def):
		return out
	var cat := category(item_def)
	var only: Array = opts.get("materiais", [])
	var fragile := 1.0
	for e in state_of(props):
		fragile *= lerpf(1.0, float(states().get(e, {}).get("efeitos", {}).get("fragil", 1.0)), float(level(props, str(e))))
	var ps := pieces(item_def)
	var multi := ps.size() > 1          # várias peças (declaradas ou desenhadas na Oficina): cada uma pesa a sua parte
	for p in ps:
		var mat := get_def(reg, str(p.material))
		if mat.is_empty() or (not only.is_empty() and not matches(mat, only)):
			continue
		for r in reactions(mat):
			if typeof(r) != TYPE_DICTIONARY or str(r.get("gatilho", "")) != gatilho:
				continue
			if r.has("categorias") and not cat in (r.categorias as Array):
				continue
			if r.has("so_se") and not bool(mat.get(str(r.so_se), false)):
				continue
			var th := threshold(mat, r)
			var lim := float(th[0]) * (fragile if gatilho in ["impacto", "vibracao", "corte"] else 1.0)
			if bool(opts.get("acumula", false)):
				lim = 0.0                       # calor que dura (queimando): cada instante soma, sem limiar
			if intensidade <= lim:
				continue
			var st := str(r.get("estado", ""))
			var before := level(props, st)
			var after := clampf(before + (intensidade - lim) / float(th[1]) * (float(p.parte) if multi else 1.0) * float(opts.get("mult", 1.0)), 0.0, 1.0)
			if after <= before:
				continue
			set_level(props, st, after)
			var qe := float(states().get(st, {}).get("quebra_em", 99.0))
			# Mudança miúda (ferrugem de um dia, um instante de fogo) soma em silêncio; só avisa
			# quando o nível cruza um ponto percentual ou o item quebra.
			if int(floor(after * 100.0 + 0.0001)) == int(floor(before * 100.0 + 0.0001)) and after < qe:
				continue
			out.append({"estado": st, "peca": str(p.id), "material": str(mat.get("id", "")), "antes": before, "depois": after, "quebrou": after >= qe})
	return out


## O material casa com a lista de alvos? Cada alvo é um id de material, "familia:<nome>" ou "*".
static func matches(mat: Dictionary, targets: Array) -> bool:
	for t in targets:
		var s := str(t)
		if s == "*" or s == str(mat.get("id", "")) or id_of(s) == str(mat.get("id", "")) or s == "familia:" + family(mat):
			return true
	return false


## Quanto um corpo ou uma construção feita deste material sente um tipo de dano: 1 = como sempre;
## pedra dura sente menos pancada, madeira sente mais fogo. Sem material, 1.
static func structure_factor(mat: Dictionary, tipo: String) -> float:
	if mat.is_empty():
		return 1.0
	var num := 0.0
	var den := 0.0
	var gs: Dictionary = rules().get("gatilhos", {})
	for pair in triggers_of(tipo):
		var key := str(gs.get(str(pair[0]), {}).get("prop", ""))
		if key.is_empty():
			continue
		num += float(pair[1]) * 50.0 / maxf(5.0, prop(mat, key))
		den += float(pair[1])
	return clampf(num / den, 0.25, 4.0) if den > 0.0 else 1.0


# ------------------------------------------------------------------ o que o estado muda

## Fator de um efeito (dano, defesa, velocidade, bloqueio, integridade): 1 = normal. Cada estado dá o
## fator que vale no nível 1; em níveis menores, proporcional.
static func factor(props: Variant, efeito: String) -> float:
	var f := 1.0
	var st := states()
	for e in st:
		var l := level(props, str(e))
		if l <= 0.001:
			continue
		var ef: Dictionary = st[e].get("efeitos", {})
		if ef.has(efeito):
			f *= lerpf(1.0, float(ef[efeito]), l)
	return f


## Chance de o golpe errar por causa do estado da arma (0 a 0,9).
static func miss_chance(props: Variant) -> float:
	var c := 0.0
	var st := states()
	for e in st:
		var l := level(props, str(e))
		if l > 0.001:
			c += float(st[e].get("efeitos", {}).get("erro", 0.0)) * l
	return clampf(c, 0.0, 0.9)


## Estados que passam sozinhos (amolecido esfria, quebradiço esquenta): caem com o tempo.
static func cool(props: Variant, seconds: float) -> bool:
	var changed := false
	var st := states()
	for e in st:
		if bool(st[e].get("passa", false)):
			var l := level(props, str(e))
			if l > 0.0:
				set_level(props, str(e), maxf(0.0, l - seconds / 60.0))
				changed = true
	return changed


## Texto da ficha: material e estado, com o que cada estado está custando.
static func describe(reg: ContentRegistry, item_def: Dictionary, props: Variant) -> PackedStringArray:
	var out := PackedStringArray()
	var ps := pieces(item_def)
	if ps.is_empty():
		return out
	if ps.size() == 1:
		out.append("Material: %s%s" % [nome(get_def(reg, str(ps[0].material))).to_lower(), " (encantado: não amassa nem queima)" if bool(item_def.get("encantado", false)) else ""])
	else:
		var parts := PackedStringArray()
		for p in ps:
			parts.append("%s de %s" % [str(p.rotulo), nome(get_def(reg, str(p.material))).to_lower()])
		out.append("Materiais: " + ", ".join(parts))
	var labels: Dictionary = rules().get("efeitos_rotulos", {})
	var sts := state_of(props)
	var keys := sts.keys()
	keys.sort()
	for e in keys:
		var spec: Dictionary = states().get(e, {})
		var costs := PackedStringArray()
		var ef: Dictionary = spec.get("efeitos", {})
		var ek := ef.keys()
		ek.sort()
		for k in ek:
			var pct := 0
			if str(k) == "erro":
				pct = int(round(float(ef[k]) * float(sts[e]) * 100.0))
			elif str(k) == "fragil":
				pct = 1
			else:
				pct = int(round((1.0 - lerpf(1.0, float(ef[k]), float(sts[e]))) * 100.0))
			if pct > 0 and labels.has(k):
				costs.append(str(labels[k]).replace("{pct}", str(pct)))
		out.append("%s (%d%%)%s" % [_cap(str(spec.get("rotulo", e))), int(round(float(sts[e]) * 100.0)), ": " + ", ".join(costs) if not costs.is_empty() else ""])
	return out


static func _cap(s: String) -> String:
	return s.left(1).to_upper() + s.substr(1)


# ------------------------------------------------------------------ conserto

## Quem conserta e quanto custa devolver o item ao normal: {oficio, horas, esforco}. Vazio se está inteiro.
## O ofício é o do material da peça maior entre as estragadas.
static func repair_cost(reg: ContentRegistry, item_def: Dictionary, props: Variant) -> Dictionary:
	var sts := state_of(props)
	if sts.is_empty():
		return {}
	var total := 0.0
	for e in sts:
		total += float(sts[e])
	var mat := main(reg, item_def)
	var of := str(families().get(family(mat), {}).get("oficio", ""))
	var spec: Dictionary = rules().get("oficios", {}).get(of, {"horas_por_nivel": 6, "esforco_por_nivel": 2})
	return {"oficio": of, "oficio_rotulo": str(spec.get("rotulo", of)), "horas": maxf(1.0, float(spec.get("horas_por_nivel", 6)) * total),
		"esforco": maxf(1.0, float(spec.get("esforco_por_nivel", 2)) * total), "nivel": total}


## Devolve o item ao normal (todas as marcas somem).
static func repair(props: Variant) -> void:
	for e in states():
		if level(props, str(e)) > 0.0:
			set_level(props, str(e), 0.0)


# ------------------------------------------------------------------ bancada de teste (Forja de Materiais)

## Testa um material sem mundo nenhum: uma peça de amostra da categoria pedida leva o gatilho com
## a intensidade dada. Devolve {mudancas, estados, linhas}.
static func bench(reg: ContentRegistry, mat: Dictionary, acao: String, categoria: String = "armadura", intensidade: float = -1.0, props: Variant = null) -> Dictionary:
	var spec: Array = rules().get("bancada", {}).get(acao, ["impacto", 300])
	var item := sample_item(mat, categoria)
	var p: Variant = props if props != null else {"defs": {}, "base": {}}
	var mid := str(mat.get("id", ""))
	var tmp := BenchRegistry.new(reg, mat)
	var ch := react_with(tmp, item, p, str(spec[0]), float(spec[1]) if intensidade < 0.0 else intensidade)
	return {"mudancas": ch, "estados": state_of(p), "props": p, "linhas": describe_with(tmp, item, p), "material": mid}


## Item de amostra de um material, por categoria (a bancada e o botão "Testar no Laboratório" usam).
static func sample_item(mat: Dictionary, categoria: String) -> Dictionary:
	var mid := str(mat.get("id", ""))
	var cor := str(mat.get("aparencia", {}).get("cor", "#b8c0cc"))
	var d := {"id": "amostra:" + categoria, "tipo": "item", "schema_version": 1, "revision": 1, "nome": "%s de %s" % [{"arma": "Espada", "escudo": "Escudo", "armadura": "Armadura"}.get(categoria, "Peça"), nome(mat).to_lower()],
		"material": mid, "origem": "teste", "tags": ["amostra"], "categorias": [], "corpo": {"forma": "caixa", "altura": 0.5, "largura": 0.5, "cores": {"roupa": cor, "detalhe": cor}},
		"propriedades": {"massa": {"base": 5.0}, "integridade_max": {"base": 300}, "integridade": {"base": 300}, "resistencia": {"base": 20}}}
	match categoria:
		"arma":
			d.categorias = ["arma", "lamina"]
			d.corpo = {"forma": "espada", "altura": 0.12, "largura": 0.95, "cores": {"roupa": cor, "detalhe": "#5a3a22"}}
			d.propriedades.dano = {"tipo": "float", "base": 28, "min": 0, "teto": "sem_teto", "rotulo": "Dano"}
			d.propriedades.alcance = {"tipo": "float", "base": 1.1, "min": 0, "rotulo": "Alcance", "unidade": "m"}
			d.tipo_dano = "corte"
		"escudo":
			d.categorias = ["escudo"]
			d.escudo = {"absorcao": 0.6, "angulo": 70.0, "desgaste": 0.5}
			d.corpo.forma = "escudo"
		"armadura":
			d.categorias = ["armadura"]
			d.corpo = {"forma": "armadura", "altura": 1.7, "largura": 1.0, "cores": {"roupa": cor, "detalhe": cor}}
			d.equipavel = {"regioes": ["tronco", "bracos", "pernas"], "modificadores": [{"chave": "resistencia", "op": "somar", "valor": 35}, {"chave": "velocidade", "op": "multiplicar", "valor": 0.9}]}
	return d


## Mesmas contas de `react`/`describe` quando o material ainda não está gravado na biblioteca
## (a Forja testa o que está na tela).
static func react_with(lookup: Variant, item_def: Dictionary, props: Variant, gatilho: String, intensidade: float, opts: Dictionary = {}) -> Array:
	_override = lookup
	var r := react(null, item_def, props, gatilho, intensidade, opts)
	_override = null
	return r


static func describe_with(lookup: Variant, item_def: Dictionary, props: Variant) -> PackedStringArray:
	_override = lookup
	var r := describe(null, item_def, props)
	_override = null
	return r


static var _override: Variant = null


class BenchRegistry extends RefCounted:
	var reg: ContentRegistry
	var mat: Dictionary
	func _init(r: ContentRegistry, m: Dictionary) -> void:
		reg = r
		mat = m
	func find(id: String) -> Dictionary:
		if id == str(mat.get("id", "")):
			return mat
		return reg.get_def(id) if reg != null and reg.has(id) else {}
