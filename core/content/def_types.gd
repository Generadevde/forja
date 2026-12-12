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
const TIPOS := ["universo", "entidade", "poder", "grafo", "evento", "item", "snapshot", "pacote", "estilo_visual", "cinematica", "grupo", "especie", "material"]
const TIPO_PASTA := {
	"universo": "universos", "entidade": "entidades", "poder": "poderes",
	"grafo": "grafos", "evento": "eventos", "item": "itens", "snapshot": "snapshots", "pacote": "pacotes",
	"estilo_visual": "estilos", "cinematica": "cinema", "grupo": "grupos", "especie": "especies", "material": "materiais",
}
## Origem de uma definição (anexo 04.1). Quem a fez — não a situação na história ("canon").
##   autoral   — feita ou importada por você (inclui cópias suas de exemplos)
##   gerado    — proposta pelo gerador e aceita por você
##   populacao — habitante de um mundo criado (gente comum, não protagonista)
##   teste     — fixture descartável (pode ser removida em lote)
##   exemplo   — demonstração que vem com a FORJA (somente leitura; pode ficar escondida)
const ORIGENS := ["autoral", "gerado", "populacao", "teste", "exemplo"]
const ORIGEM_ROTULO := {"autoral": "AUTORAL", "gerado": "GERADO", "populacao": "POPULAÇÃO", "teste": "TESTE", "exemplo": "EXEMPLO"}
## Origens que somem das listas quando "mostrar exemplos" está desligado.
const ORIGENS_DEMONSTRACAO := ["exemplo", "teste"]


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
	if d.has("origem") and not str(d.origem) in ORIGENS:
		e.append("origem desconhecida: '%s' (use %s)" % [str(d.origem), ", ".join(PackedStringArray(ORIGENS))])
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
		"especie":
			if not str(d.get("nivel", "civilizada")) in ["fera", "social", "civilizada"]:
				e.append("nível de espécie desconhecido: '%s'" % str(d.get("nivel")))
			if not str(d.get("anatomia", "humanoide")) in ["humanoide", "quadrupede", "alado", "serpente", "multipede", "colosso", "amorfo"]:
				e.append("anatomia desconhecida: '%s'" % str(d.get("anatomia")))
			_check_type(d, "tamanho", TYPE_DICTIONARY, e)
			_check_type(d, "vida", TYPE_DICTIONARY, e)
		"material":
			# Etapa 8 (MT-01): família conhecida, propriedades de 0 a 100, peso por volume positivo.
			_check_type(d, "propriedades", TYPE_DICTIONARY, e)
			_check_type(d, "reacoes", TYPE_ARRAY, e)
			var mp: Variant = d.get("propriedades", {})
			if mp is Dictionary:
				for k in mp:
					if not (typeof(mp[k]) in [TYPE_FLOAT, TYPE_INT]) or float(mp[k]) < 0.0 or float(mp[k]) > 100.0:
						e.append("propriedade '%s' do material fora de 0 a 100" % str(k))
			if d.has("densidade") and (not (typeof(d.densidade) in [TYPE_FLOAT, TYPE_INT]) or float(d.densidade) <= 0.0):
				e.append("peso por volume tem de ser maior que zero")
			if d.has("aparencia") and typeof(d.aparencia) == TYPE_DICTIONARY and d.aparencia.has("cor") and not Color.html_is_valid(str(d.aparencia.cor)):
				e.append("cor do material inválida: %s" % str(d.aparencia.cor))
		"estilo_visual":
			_check_type(d, "paleta", TYPE_DICTIONARY, e)
			_check_type(d, "luz", TYPE_DICTIONARY, e)
			for k in d.get("paleta", {}):
				if not Color.html_is_valid(str(d.paleta[k])):
					e.append("cor inválida em paleta.%s: %s" % [k, d.paleta[k]])
		"cinematica":
			# A estrutura fina (cenas, trilhas, clipes) é do CinemaModel.validate.
			_check_type(d, "cenas", TYPE_ARRAY, e)
			_check_type(d, "config", TYPE_DICTIONARY, e)
			_check_type(d, "elenco", TYPE_DICTIONARY, e)
	return e


static func _check_type(d: Dictionary, key: String, t: int, e: PackedStringArray) -> void:
	if d.has(key) and typeof(d[key]) != t:
		e.append("'%s' tem tipo errado" % key)


## Materiais citados por um item: o principal (`material`) e os das peças (`pecas[].material`).
static func material_ids(def: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	if typeof(def.get("material")) == TYPE_STRING and not str(def.material).is_empty():
		out.append(str(def.material))
	for p in def.get("pecas", []):
		if typeof(p) == TYPE_DICTIONARY and typeof(p.get("material")) == TYPE_STRING and not str(p.material).is_empty() and not str(p.material) in out:
			out.append(str(p.material))
	return out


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
			# Espécie (Etapa 7): só as que você criou seguram a exclusão; humano é o padrão implícito.
			if typeof(def.get("especie")) == TYPE_STRING and not str(def.especie).is_empty() and not str(def.especie).begins_with("base:"):
				r.append(def.especie)
		"especie":
			for p in def.get("poderes", []):
				if typeof(p) == TYPE_STRING:
					r.append(p)
		"item":
			# Materiais criados por você seguram a exclusão (os que vêm com a FORJA não precisam).
			for mid in material_ids(def):
				if not mid.begins_with("base:"):
					r.append(mid)
		"poder":
			for v in def.get("verbos", []):
				if typeof(v) == TYPE_DICTIONARY and typeof(v.get("grafo")) == TYPE_STRING:
					r.append(v.grafo)
		"cinematica":
			# O elenco fica congelado dentro da produção: apagar um personagem da biblioteca não
			# quebra o filme. Só o universo das regras é referência dura.
			if typeof(def.get("universo")) == TYPE_STRING and not str(def.universo).is_empty():
				r.append(def.universo)
	return r


static func now_iso() -> String:
	return Time.get_datetime_string_from_system(true)


## Esqueleto mínimo válido para um novo tipo. Quem cria pelos editores é o autor.
static func new_def(tipo: String, nome: String) -> Dictionary:
	var now := now_iso()
	return {
		"id": ForjaUUID.v4(), "tipo": tipo, "schema_version": SCHEMA_VERSION, "revision": 1,
		"nome": nome, "descricao": "", "tags": [], "criado_em": now, "atualizado_em": now, "origem": "autoral",
	}


## Origem efetiva. O campo explícito manda. Sem ele: conteúdo que vem com a FORJA é exemplo
## (alvos de treino são teste); conteúdo do usuário é autoral, exceto o que o gerador salvou.
## "canon": "teste" antigo NÃO vira teste — era o padrão da Forja de Personagem, e tratar como
## fixture poderia apagar criação sua.
static func origin_of(d: Dictionary, is_base: bool) -> String:
	var o := str(d.get("origem", ""))
	if o in ORIGENS:
		return o
	var tags: Array = d.get("tags", [])
	if is_base:
		return "teste" if "alvo" in tags else "exemplo"
	if str(d.get("canon", "")) in ["gerado", "gerado_salvo"] or "gerado" in tags:
		return "gerado"
	return "autoral"


static func origin_label(o: String) -> String:
	return str(ORIGEM_ROTULO.get(o, o.to_upper()))
