class_name ObjectModel
extends RefCounted
## Oficina de Objetos (cap. 32, seções 03–07) — o modelo. Edita o MESMO JSON de item que o
## ItemSystem interpreta: peças do visual, pontos funcionais, propriedades (inclusive as
## inventadas pelo criador), uso (arma, escudo, equipável, recipiente, consumo), poderes
## concedidos, gatilhos e regras especiais. A tela só desenha e repassa ações; tudo aqui é
## testável sem interface. Desfazer/refazer guardam cópias do JSON inteiro.

const UNDO_MAX := 80
const DAMAGE_TYPES := ["corte", "impacto", "perfuracao", "energia", "fogo", "gelo", "eletrico", "veneno"]
const PROP_TYPES := ["float", "int", "bool", "texto"]
const REJECT_MODES := ["recusar", "soltar", "ferir"]
## Propriedades físicas comuns (nenhuma obrigatória): atalho na aba Propriedades.
const COMMON_PROPS := {
	"massa": {"tipo": "float", "base": 1.0, "min": 0.01, "rotulo": "Massa", "unidade": "kg"},
	"integridade_max": {"tipo": "float", "base": 100.0, "min": 1, "rotulo": "Integridade máxima"},
	"integridade": {"tipo": "float", "base": 100.0, "min": 0, "max_de": "integridade_max", "rotulo": "Integridade"},
	"resistencia": {"tipo": "float", "base": 0.0, "min": 0, "rotulo": "Resistência"},
	"dano": {"tipo": "float", "base": 10.0, "min": 0, "rotulo": "Dano"},
	"alcance": {"tipo": "float", "base": 0.3, "min": 0, "rotulo": "Alcance extra", "unidade": "m"},
	"volume": {"tipo": "float", "base": 0.01, "min": 0, "rotulo": "Volume", "unidade": "m³"},
	"valor": {"tipo": "float", "base": 10.0, "min": 0, "rotulo": "Valor"},
	"temperatura": {"tipo": "float", "base": 20.0, "rotulo": "Temperatura", "unidade": "°C"},
	"energia_max": {"tipo": "float", "base": 100.0, "min": 1, "rotulo": "Energia máxima"},
	"energia": {"tipo": "float", "base": 100.0, "min": 0, "max_de": "energia_max", "regen": 4, "rotulo": "Energia"},
}

var def: Dictionary = {}
var selected := -1                 # peça selecionada
var _undo: Array[String] = []
var _redo: Array[String] = []


static func from_def(d: Dictionary) -> ObjectModel:
	var m := ObjectModel.new()
	m.def = d.duplicate(true)
	m._normalize()
	return m


## Item novo, vazio mas válido: uma peça, massa e integridade.
static func blank(nome: String) -> ObjectModel:
	var d := DefTypes.new_def("item", nome)
	d.merge({"categorias": [], "corpo": {"forma": "pecas", "altura": 0.3, "largura": 0.3,
		"pecas": [{"forma": "cubo", "pos": [0, 0.15, 0], "escala": [0.3, 0.3, 0.3], "cor": "#9a8a7a"}]},
		"propriedades": {"massa": {"base": 1.0}, "integridade_max": {"base": 100}, "integridade": {"base": 100}}}, true)
	return from_def(d)


## Começar de um item existente (modelo): é uma cópia nova, o original não muda.
static func from_template(src: Dictionary) -> ObjectModel:
	var d := src.duplicate(true)
	d.copiado_de = str(src.get("id", ""))
	var fresh := DefTypes.new_def("item", "%s (meu)" % str(src.get("nome", "Item")))
	d.id = fresh.id
	d.nome = fresh.nome
	d.criado_em = fresh.criado_em
	d.atualizado_em = fresh.atualizado_em
	d.revision = 1
	var tags: Array = d.get("tags", [])
	tags.erase("exemplo")
	d.tags = tags
	return from_def(d)


func _normalize() -> void:
	if not def.has("corpo"):
		def.corpo = {}
	var c: Dictionary = def.corpo
	if str(c.get("forma", "")) != "pecas":
		# Formas antigas (desenhadas em código) viram uma peça aproximada: dá para editar a partir dela.
		var h := float(c.get("altura", 0.3))
		var wd := float(c.get("largura", 0.3))
		var col := str(c.get("cores", {}).get("roupa", "#9a8a7a"))
		c.forma_original = str(c.get("forma", "item"))
		c.forma = "pecas"
		c.pecas = [{"forma": "cubo", "pos": [0, h * 0.5, 0], "escala": [wd, h, wd], "cor": col}]
	if not c.has("pecas"):
		c.pecas = []
	if not def.has("propriedades"):
		def.propriedades = {}


func to_def() -> Dictionary:
	_fit_body()
	return def.duplicate(true)


func pieces() -> Array:
	return def.corpo.pecas


func points() -> Array:
	if not def.corpo.has("pontos"):
		def.corpo.pontos = []
	return def.corpo.pontos


# ------------------------------------------------------------------ desfazer / refazer

## Chame antes de cada mudança (a tela faz isso; os métodos daqui já fazem).
func checkpoint() -> void:
	_undo.append(JSON.stringify(def))
	if _undo.size() > UNDO_MAX:
		_undo.pop_front()
	_redo.clear()


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


func undo() -> bool:
	if _undo.is_empty():
		return false
	_redo.append(JSON.stringify(def))
	def = JSON.parse_string(_undo.pop_back())
	selected = mini(selected, pieces().size() - 1)
	return true


func redo() -> bool:
	if _redo.is_empty():
		return false
	_undo.append(JSON.stringify(def))
	def = JSON.parse_string(_redo.pop_back())
	selected = mini(selected, pieces().size() - 1)
	return true


# ------------------------------------------------------------------ peças

func add_piece(forma: String, at: Vector3 = Vector3(0, 0.15, 0)) -> int:
	checkpoint()
	if not forma in PieceBuilder.SHAPES:
		forma = "cubo"
	pieces().append({"forma": forma, "pos": [snappedf(at.x, 0.001), snappedf(at.y, 0.001), snappedf(at.z, 0.001)],
		"escala": [0.2, 0.2, 0.2], "cor": "#9a9aa2"})
	selected = pieces().size() - 1
	return selected


func remove_piece(i: int) -> void:
	if i < 0 or i >= pieces().size():
		return
	checkpoint()
	pieces().remove_at(i)
	selected = mini(selected, pieces().size() - 1)


func duplicate_piece(i: int, offset: Vector3 = Vector3(0.1, 0, 0)) -> int:
	if i < 0 or i >= pieces().size():
		return -1
	checkpoint()
	var p: Dictionary = (pieces()[i] as Dictionary).duplicate(true)
	var pos := PieceBuilder.v3(p.get("pos"), Vector3.ZERO) + offset
	p.pos = [pos.x, pos.y, pos.z]
	pieces().insert(i + 1, p)
	selected = i + 1
	return selected


func move_piece_order(i: int, delta: int) -> void:
	var j := i + delta
	if i < 0 or j < 0 or i >= pieces().size() or j >= pieces().size():
		return
	checkpoint()
	var p: Variant = pieces()[i]
	pieces()[i] = pieces()[j]
	pieces()[j] = p
	selected = j


## Muda um campo da peça. Vetores ("pos", "rot", "escala") recebem Vector3; com encaixe > 0 arredonda.
func set_piece(i: int, key: String, value: Variant, snap: float = 0.0, record: bool = true) -> void:
	if i < 0 or i >= pieces().size():
		return
	if record:
		checkpoint()
	var p: Dictionary = pieces()[i]
	if value is Vector3:
		var v: Vector3 = value
		if snap > 0.0:
			v = v.snapped(Vector3.ONE * snap)
		if key == "escala":
			v = v.clamp(Vector3.ONE * 0.005, Vector3.ONE * 20.0)
		p[key] = [v.x, v.y, v.z]
	else:
		p[key] = value


## Move/gira/escala por um passo (teclado): eixo 0..2.
func nudge(i: int, key: String, axis: int, step: float) -> void:
	if i < 0 or i >= pieces().size():
		return
	var p: Dictionary = pieces()[i]
	var d := Vector3.ONE * 0.2 if key == "escala" else Vector3.ZERO
	var v := PieceBuilder.v3(p.get(key), d)
	v[axis] += step
	set_piece(i, key, v)


## Agrupar: peças com o mesmo nome de grupo se movem juntas.
func move_group(group: String, delta: Vector3) -> void:
	checkpoint()
	for p in pieces():
		if str(p.get("grupo", "")) == group:
			var v := PieceBuilder.v3(p.get("pos"), Vector3.ZERO) + delta
			p.pos = [v.x, v.y, v.z]


func groups() -> Array:
	var out := []
	for p in pieces():
		var g := str(p.get("grupo", ""))
		if not g.is_empty() and not g in out:
			out.append(g)
	return out


## Pivô do item na base: desloca tudo para o objeto ficar apoiado no chão e centrado.
func rest_on_ground() -> void:
	if pieces().is_empty():
		return
	checkpoint()
	var b := PieceBuilder.bounds(pieces())
	var shift := Vector3(-(b.position.x + b.size.x * 0.5), -b.position.y, -(b.position.z + b.size.z * 0.5))
	for p in pieces():
		var v := PieceBuilder.v3(p.get("pos"), Vector3.ZERO) + shift
		p.pos = [snappedf(v.x, 0.0001), snappedf(v.y, 0.0001), snappedf(v.z, 0.0001)]
	for pt in points():
		var v2 := PieceBuilder.v3(pt.get("pos"), Vector3.ZERO) + shift
		pt.pos = [v2.x, v2.y, v2.z]


## Altura/largura do corpo físico (colisão, alcance, empilhar) vêm das peças.
func _fit_body() -> void:
	if pieces().is_empty():
		return
	var b := PieceBuilder.bounds(pieces())
	def.corpo.altura = snappedf(maxf(0.02, b.position.y + b.size.y), 0.001)
	def.corpo.largura = snappedf(maxf(0.02, maxf(b.size.x, b.size.z)), 0.001)


func add_point(kind: String, at: Vector3) -> void:
	checkpoint()
	points().append({"tipo": kind if kind in PieceBuilder.POINT_KINDS else "efeito", "nome": kind, "pos": [at.x, at.y, at.z]})


func remove_point(i: int) -> void:
	if i < 0 or i >= points().size():
		return
	checkpoint()
	points().remove_at(i)


# ------------------------------------------------------------------ propriedades

func set_prop(key: String, spec: Dictionary) -> void:
	checkpoint()
	def.propriedades[key] = spec


func remove_prop(key: String) -> void:
	if not def.propriedades.has(key):
		return
	checkpoint()
	def.propriedades.erase(key)


## Propriedade inventada pelo criador (almas guardadas, corrupção…). Chave limpa, sem espaço.
func add_custom_prop(label: String, tipo: String, base: Variant, minimum: Variant = null, maximum: Variant = null, unit: String = "") -> String:
	var key := label.strip_edges().to_lower().replace(" ", "_")
	for ch in ["á", "à", "â", "ã", "é", "ê", "í", "ó", "ô", "õ", "ú", "ç"]:
		key = key.replace(ch, {"á": "a", "à": "a", "â": "a", "ã": "a", "é": "e", "ê": "e", "í": "i", "ó": "o", "ô": "o", "õ": "o", "ú": "u", "ç": "c"}[ch])
	var clean := ""
	for c in key:
		if c in "abcdefghijklmnopqrstuvwxyz0123456789_":
			clean += c
	if clean.is_empty():
		return ""
	var spec := {"tipo": tipo if tipo in PROP_TYPES else "float", "base": base, "rotulo": label.strip_edges()}
	if minimum != null:
		spec.min = minimum
	if maximum != null:
		spec.max = maximum
	if not unit.is_empty():
		spec.unidade = unit
	set_prop(clean, spec)
	return clean


func prop_value(key: String, field: String = "base", default: Variant = 0.0) -> Variant:
	var p: Variant = def.propriedades.get(key)
	if typeof(p) == TYPE_DICTIONARY:
		return (p as Dictionary).get(field, default)
	if field == "base" and p != null:
		return p
	return default


func set_prop_field(key: String, field: String, value: Variant) -> void:
	checkpoint()
	var p: Variant = def.propriedades.get(key, {})
	var d: Dictionary = p if typeof(p) == TYPE_DICTIONARY else {"base": p}
	d[field] = value
	def.propriedades[key] = d


# ------------------------------------------------------------------ uso, poderes, gatilhos, regras

## Liga/desliga um bloco de uso ("escudo", "equipavel", "recipiente", "arma").
func set_section(name: String, on: bool) -> void:
	checkpoint()
	match name:
		"arma":
			if on:
				if not def.propriedades.has("dano"):
					def.propriedades.dano = COMMON_PROPS.dano.duplicate()
				def.tipo_dano = str(def.get("tipo_dano", "corte"))
			else:
				def.propriedades.erase("dano")
				def.propriedades.erase("alcance")
				def.erase("tipo_dano")
				def.erase("desgaste_por_golpe")
		"escudo":
			if on:
				def.escudo = def.get("escudo", {"absorcao": 0.6, "angulo": 70, "desgaste": 0.5})
			else:
				def.erase("escudo")
		"equipavel":
			if on:
				def.equipavel = def.get("equipavel", {"regioes": ["tronco"], "modificadores": []})
			else:
				def.erase("equipavel")
		"recipiente":
			if on:
				def.recipiente = def.get("recipiente", {"espacos": 6})
			else:
				def.erase("recipiente")
		"consumivel":
			if on:
				def.ao_consumir = def.get("ao_consumir", [{"acao": "curar", "papel": "portador", "fracao": 0.3}])
			else:
				def.erase("ao_consumir")


func has_section(name: String) -> bool:
	match name:
		"arma": return def.propriedades.has("dano")
		"consumivel": return def.has("ao_consumir")
	return def.has(name)


func set_field(path: String, value: Variant) -> void:
	checkpoint()
	var parts := path.split(".")
	var cur: Dictionary = def
	for i in parts.size() - 1:
		if not cur.has(parts[i]) or typeof(cur[parts[i]]) != TYPE_DICTIONARY:
			cur[parts[i]] = {}
		cur = cur[parts[i]]
	if value == null:
		cur.erase(parts[-1])
	else:
		cur[parts[-1]] = value


func get_field(path: String, default: Variant = null) -> Variant:
	var cur: Variant = def
	for part in path.split("."):
		if typeof(cur) != TYPE_DICTIONARY or not (cur as Dictionary).has(part):
			return default
		cur = cur[part]
	return cur


func powers() -> Array:
	if not def.has("poderes"):
		def.poderes = []
	return def.poderes


func add_power(power_id: String) -> void:
	checkpoint()
	powers().append({"poder": power_id, "quando": "mao", "energia": "item"})
	if not def.propriedades.has("energia"):
		def.propriedades.energia_max = COMMON_PROPS.energia_max.duplicate()
		def.propriedades.energia = COMMON_PROPS.energia.duplicate()


func triggers() -> Array:
	if not def.has("gatilhos"):
		def.gatilhos = []
	return def.gatilhos


func add_trigger(when: String) -> int:
	checkpoint()
	var g := {"quando": when if when in ItemSystem.TRIGGERS else "ao_usar", "acoes": [{"acao": "anunciar", "texto": "%s!" % str(def.get("nome", "Item"))}]}
	if when == "intervalo":
		g.segundos = 2.0
	if when == "ao_aproximar":
		g.tag = "vilao"
		g.raio = 4.0
	triggers().append(g)
	return triggers().size() - 1


func remove_at(list_key: String, i: int) -> void:
	var l: Array = def.get(list_key, [])
	if i < 0 or i >= l.size():
		return
	checkpoint()
	l.remove_at(i)


func rules() -> Dictionary:
	if not def.has("regras"):
		def.regras = {}
	return def.regras


# ------------------------------------------------------------------ validação

## Problemas que impedem usar o item (texto em português, com o "como corrigir" da ajuda).
func validate(reg: ContentRegistry) -> PackedStringArray:
	var out := PackedStringArray()
	if str(def.get("nome", "")).strip_edges().is_empty():
		out.append("O item precisa de um nome")
	if pieces().is_empty():
		out.append("O item não tem nenhuma peça: adicione pelo menos uma para ele aparecer")
	for i in pieces().size():
		var p: Dictionary = pieces()[i]
		if not str(p.get("forma", "cubo")) in PieceBuilder.SHAPES:
			out.append("Peça %d: forma '%s' desconhecida" % [i + 1, p.get("forma", "")])
	var m := float(prop_value("massa", "base", 1.0))
	if m <= 0.0:
		out.append("Massa precisa ser maior que zero")
	for mid in DefTypes.material_ids(def):
		if not reg.has(Materials.id_of(mid)):
			out.append("Material '%s' não existe na biblioteca" % mid)
	for i2 in pieces().size():
		var pm := str((pieces()[i2] as Dictionary).get("material", ""))
		if not pm.is_empty() and not reg.has(Materials.id_of(pm)):
			out.append("Peça %d: material '%s' não existe na biblioteca" % [i2 + 1, pm])
	for k in def.propriedades:
		var spec: Variant = def.propriedades[k]
		if typeof(spec) == TYPE_DICTIONARY:
			var sd: Dictionary = spec
			if sd.has("min") and sd.has("max") and float(sd.min) > float(sd.max):
				out.append("Propriedade %s: mínimo maior que o máximo" % k)
			if sd.has("max_de") and not def.propriedades.has(str(sd.max_de)):
				out.append("Propriedade %s: o máximo vem de '%s', que não existe neste item" % [k, sd.max_de])
	for p in def.get("poderes", []):
		if reg != null and not reg.has(str(p.get("poder", ""))):
			out.append("Poder '%s' não existe na biblioteca" % p.get("poder", ""))
		if not str(p.get("quando", "mao")) in ItemSystem.GRANT_WHEN:
			out.append("Poder: 'quando' precisa ser mão, equipado ou carregado")
	for i in def.get("gatilhos", []).size():
		var g: Dictionary = def.gatilhos[i]
		var w := str(g.get("quando", ""))
		if not w in ItemSystem.TRIGGERS:
			out.append("Gatilho %d: momento '%s' desconhecido" % [i + 1, w])
		if (g.get("acoes", []) as Array).is_empty():
			out.append("Gatilho %d (%s) não faz nada: adicione uma ação" % [i + 1, w])
		for a in g.get("acoes", []):
			if not str(a.get("acao", "")) in EventDirector.ACTIONS:
				out.append("Gatilho %d: ação '%s' desconhecida" % [i + 1, a.get("acao", "")])
		if g.has("condicao"):
			out.append_array(_check_cond(g.condicao, "Gatilho %d" % (i + 1)))
		if w == "ao_aproximar" and not (g.has("tag") or g.has("entidade")):
			out.append("Gatilho %d: diga de quem se aproximar (etiqueta ou personagem)" % (i + 1))
	for a in def.get("ao_consumir", []):
		if not str(a.get("acao", "")) in EventDirector.ACTIONS:
			out.append("Consumo: ação '%s' desconhecida" % a.get("acao", ""))
	if def.has("equipavel"):
		var regs: Array = def.equipavel.get("regioes", [])
		if regs.is_empty():
			out.append("Equipável sem região do corpo: marque onde ele é usado")
		for mm in def.equipavel.get("modificadores", []):
			if str(mm.get("chave", "")).is_empty():
				out.append("Modificador sem propriedade escolhida")
	var r: Dictionary = def.get("regras", {})
	if r.has("rejeicao") and not str(r.rejeicao) in REJECT_MODES:
		out.append("Rejeição precisa ser recusar, soltar ou ferir")
	if r.has("vinculo"):
		var v: Dictionary = r.vinculo
		if v.has("entidade") and reg != null and not reg.has(str(v.entidade)):
			out.append("Vínculo: personagem '%s' não existe" % v.entidade)
		if v.has("especie") and reg != null and not reg.has(Species.id_of(str(v.especie))):
			out.append("Vínculo: a espécie '%s' não existe" % v.especie)
		if v.has("linhagem") and str(v.linhagem).strip_edges().is_empty():
			out.append("Vínculo por linhagem: escreva o nome de família")
	return out


func _check_cond(c: Variant, where: String) -> PackedStringArray:
	var out := PackedStringArray()
	if typeof(c) != TYPE_DICTIONARY:
		return out
	var t := str((c as Dictionary).get("tipo", "sempre"))
	if not t in EventDirector.CONDITIONS:
		out.append("%s: condição '%s' desconhecida" % [where, t])
	for x in (c as Dictionary).get("condicoes", []):
		out.append_array(_check_cond(x, where))
	if (c as Dictionary).has("condicao"):
		out.append_array(_check_cond(c.condicao, where))
	return out


## Resumo em uma frase (modo simples e lista da biblioteca).
func summary() -> String:
	var parts := PackedStringArray()
	if has_section("arma"):
		parts.append("arma (dano %s)" % str(prop_value("dano")))
	if def.has("escudo"):
		parts.append("escudo")
	if def.has("equipavel"):
		parts.append("equipa em " + ", ".join(def.equipavel.get("regioes", [])))
	if def.has("recipiente"):
		parts.append("guarda %s itens" % str(def.recipiente.get("espacos", "?")))
	if def.has("ao_consumir"):
		parts.append("consumível")
	if not def.get("poderes", []).is_empty():
		parts.append("%d poder(es)" % def.poderes.size())
	if not def.get("gatilhos", []).is_empty():
		parts.append("%d gatilho(s)" % def.gatilhos.size())
	if not def.get("regras", {}).is_empty():
		parts.append("regras especiais")
	if parts.is_empty():
		return "Objeto simples"
	var txt := "; ".join(parts)
	return txt.left(1).to_upper() + txt.substr(1)
