class_name ForjaUUID
extends RefCounted
## Identificadores estáveis. Conteúdo criado pelo usuário recebe UUID v4.
## Conteúdo base usa IDs legíveis com prefixo "base:" (estáveis entre versões).

static var _crypto: Crypto = null
static var _id_regex: RegEx = null


static var _test_rng: RandomNumberGenerator = null


## Só para testes de aceite "com seed fixa": a sequência de ids passa a ser determinística (e a
## simulação inteira, que percorre as pessoas pelo id, também). `clear_test_seed` volta ao normal.
static func set_test_seed(seed_value: int) -> void:
	_test_rng = RandomNumberGenerator.new()
	_test_rng.seed = seed_value


static func clear_test_seed() -> void:
	_test_rng = null


static func v4() -> String:
	var b: PackedByteArray
	if _test_rng != null:
		b = PackedByteArray()
		b.resize(16)
		for i in 16:
			b[i] = _test_rng.randi() % 256
	else:
		if _crypto == null:
			_crypto = Crypto.new()
		b = _crypto.generate_random_bytes(16)
	b[6] = (b[6] & 0x0f) | 0x40
	b[8] = (b[8] & 0x3f) | 0x80
	var h := b.hex_encode()
	return "%s-%s-%s-%s-%s" % [h.substr(0, 8), h.substr(8, 4), h.substr(12, 4), h.substr(16, 4), h.substr(20, 12)]


## IDs aceitos: UUID ou nome com [a-z0-9_.:-]. Sem barras, espaços ou "..".
static func is_valid(id: String) -> bool:
	if id.is_empty() or id.length() > 96 or id.contains(".."):
		return false
	if _id_regex == null:
		_id_regex = RegEx.new()
		_id_regex.compile("^[a-z0-9][a-z0-9_.:-]*$")
	return _id_regex.search(id) != null


## Nome de arquivo seguro para um ID (":" vira "_").
static func file_name(id: String) -> String:
	return id.replace(":", "_") + ".json"
