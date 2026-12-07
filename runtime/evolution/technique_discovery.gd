class_name TechniqueDiscovery
extends RefCounted
## Descoberta de técnicas (cap. 32, seção 21). Gera APLICAÇÕES novas só com o que o poder já tem:
## verbos que ele possui, formas que ele declara, encadeamentos de aplicações que já funcionam.
## Nunca inventa operação: o resultado é um dado válido (mesmo formato de "aplicacoes"),
## compilável porque usa os grafos dos verbos existentes. Pode ser automática ou ir para aprovação.

const SHAPE_NAMES := {"esfera": "Esfera", "lanca": "Lança", "lamina": "Lâmina", "muralha": "Muralha"}


## Proposta de técnica nova para o poder, diferente das que ele já tem e das pendentes.
## Devolve {} se não há combinação nova válida.
static func propose(p: PowerInstance, rng: RandomNumberGenerator, exclude: Array = []) -> Dictionary:
	var have := {}
	for a in p.apps:
		have[_signature(a)] = true
	for a in p.def.get("aplicacoes_bloqueadas", []):
		have[_signature(a)] = true
	for a in exclude:
		have[_signature(a)] = true
	var candidates: Array = []
	var shapes: Array = p.shapes()
	# 1) Exploração de parâmetros: uma aplicação que molda uma forma, com outra forma que o poder tem.
	for a in p.apps:
		for i in (a.get("passos", []) as Array).size():
			var st: Dictionary = a.passos[i]
			if not st.get("params", {}).has("forma"):
				continue
			for f in shapes:
				if str(f) == str(st.params.forma):
					continue
				var na: Dictionary = (a as Dictionary).duplicate(true)
				na.passos[i].params.forma = str(f)
				na.nome = "%s (%s)" % [str(a.get("nome", "")), SHAPE_NAMES.get(str(f), str(f))]
				candidates.append(na)
	# 2) Combinação válida de verbos: duas aplicações que já funcionam, em sequência (até 6 passos).
	for a in p.apps:
		for b in p.apps:
			if a == b:
				continue
			var steps: Array = (a.get("passos", []) as Array) + (b.get("passos", []) as Array)
			if steps.size() > 6:
				continue
			candidates.append({"nome": "%s + %s" % [a.get("nome", ""), b.get("nome", "")], "passos": steps.duplicate(true)})
	# 3) Repetição rápida de uma aplicação curta (rajada).
	for a in p.apps:
		var st2: Array = a.get("passos", [])
		if st2.size() <= 3:
			candidates.append({"nome": "%s em rajada" % a.get("nome", ""), "passos": (st2 + st2).duplicate(true)})
	var fresh: Array = []
	for c in candidates:
		if not have.has(_signature(c)) and valid(p, c).is_empty():
			fresh.append(c)
	if fresh.is_empty():
		return {}
	var pick: Dictionary = fresh[rng.randi() % fresh.size()]
	pick.id = "descoberta_%s" % _signature(pick).sha256_text().left(8)
	pick.descoberta = true
	return pick


static func _signature(a: Dictionary) -> String:
	return JSON.stringify(a.get("passos", []))


## "" se a aplicação é executável por este poder; senão o motivo.
static func valid(p: PowerInstance, app: Dictionary) -> String:
	var steps: Array = app.get("passos", [])
	if steps.is_empty():
		return "aplicação sem passos"
	for st in steps:
		var v := str(st.get("verbo", ""))
		if not p.verbs.has(v):
			return "verbo '%s' não existe neste poder" % v
		if not (p.verbs[v].erros as Array).is_empty():
			return "verbo '%s' tem erro de compilação" % v
		var f: Variant = st.get("params", {}).get("forma")
		if f != null and not str(f) in p.shapes():
			return "forma '%s' não existe neste poder" % f
	return ""
