class_name DefTypes
extends RefCounted
## Tipos de definição e validação de esquema.
## Equivalência com o documento mestre:
##   universo = UniverseDefinition (+ RuleSet embutido em "regras")
##   entidade = EntityDefinition (+ BodyDefinition em "corpo")
##   poder    = PowerDefinition
##   grafo    = GraphDefinition (verbos reutilizáveis)
##   snapshot = SaveSnapshot

const SCHEMA_VERSION := 1
const TIPOS := ["universo", "entidade", "poder", "grafo", "evento", "item", "snapshot", "pacote"]
const TIPO_PASTA := {
	"universo": "universos", "entidade": "entidades", "poder": "poderes",
	"grafo": "grafos", "evento": "eventos", "item": "itens", "snapshot": "snapshots", "pacote": "pacotes",
}


static func validate(def: Variant) -> PackedStringArray:
	var e := PackedStringArray()
	if typeof(def) != TYPE_DICTIONARY:
		e.append("definição não é um objeto JSON")
		return e
	var d: Dictionary = def
	var id := str(d.get("id", ""))
	if not ForjaUUID.is_valid(id):
		e.append("id ausente ou inválido: '%s'" % id)
	var tipo := str(d.get("tipo", ""))
	if not tipo in TIPOS:
		e.append("tipo desconhecido: '%s'" % tipo)
	if str(d.get("nome", "")).strip_edges().is_empty():
		e.append("nome vazio")
	var sv := int(d.get("schema_version", 0))
	if sv < 1:
		e.append("schema_version ausente")
	elif sv > SCHEMA_VERSION:
		e.append("feito numa versão mais nova da FORJA (schema %d > %d)" % [sv, SCHEMA_VERSION])
	if d.has("herda") and typeof(d.herda) != TYPE_STRING:
		e.append("'herda' deve ser um id")
	match tipo:
		"entidade":
			_check_type(d, "poderes", TYPE_ARRAY, e)
			_check_type(d, "corpo", TYPE_DICTIONARY, e)
			_check_type(d, "propriedades", TYPE_DICTIONARY, e)
		"poder":
			_check_type(d, "verbos", TYPE_ARRAY, e)
			_check_type(d, "aplicacoes", TYPE_ARRAY, e)
			_check_type(d, "parametros", TYPE_DICTIONARY, e)
			if d.has("verbos"):
				var ids := {}
				for v in d.verbos:
					if typeof(v) != TYPE_DICTIONARY or str(v.get("id", "")).is_empty():
						e.append("verbo sem id")
						continue
					if ids.has(v.id):
						e.append("verbo repetido: %s" % v.id)
					ids[v.id] = true
					if not v.has("grafo") and not v.has("grafo_embutido"):
						e.append("verbo '%s' sem grafo" % v.id)
		"grafo":
			_check_type(d, "nos", TYPE_ARRAY, e)
		"universo":
			_check_type(d, "regras", TYPE_DICTIONARY, e)
			_check_type(d, "propriedades_padrao", TYPE_DICTIONARY, e)
	return e


static func _check_type(d: Dictionary, key: String, t: int, e: PackedStringArray) -> void:
	if d.has(key) and typeof(d[key]) != t:
		e.append("'%s' tem tipo errado" % key)


## IDs que esta definição referencia (para dependências e exclusão segura).
static func references(def: Dictionary) -> PackedStringArray:
	var r := PackedStringArray()
	if def.has("herda") and typeof(def.herda) == TYPE_STRING and not def.herda.is_empty():
		r.append(def.herda)
	match str(def.get("tipo", "")):
		"entidade":
			for p in def.get("poderes", []):
				if typeof(p) == TYPE_STRING:
					r.append(p)
			if typeof(def.get("universo")) == TYPE_STRING and not str(def.universo).is_empty():
				r.append(def.universo)
		"poder":
			for v in def.get("verbos", []):
				if typeof(v) == TYPE_DICTIONARY and typeof(v.get("grafo")) == TYPE_STRING:
					r.append(v.grafo)
	return r


static func now_iso() -> String:
	return Time.get_datetime_string_from_system(true)


## Esqueleto mínimo válido para um novo tipo.
static func new_def(tipo: String, nome: String) -> Dictionary:
	var now := now_iso()
	return {
		"id": ForjaUUID.v4(), "tipo": tipo, "schema_version": SCHEMA_VERSION, "revision": 1,
		"nome": nome, "descricao": "", "tags": [], "criado_em": now, "atualizado_em": now,
	}
