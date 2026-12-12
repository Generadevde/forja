class_name WorldCompositions
extends RefCounted
## Composições ambientais (pedido de mundos, seção 11): agrupamentos reutilizáveis de peças
## (pedras, troncos, ruínas, tendas…) descritos em `content/procgen/composicoes.json`. Cada
## elemento diz a peça, quantas, a que distância do centro, de que tamanho e em que arranjo.
## `expand` devolve as peças no chão, sempre as mesmas para a mesma semente.

static func all() -> Dictionary:
	return ProcLibrary.shared().section("composicoes").get("lista", {})


static func has(id: String) -> bool:
	return all().has(id)


static func _range(rng: ProcRng, v: Variant, fallback: float) -> float:
	if v is Array and (v as Array).size() >= 2:
		return rng.range_f(float(v[0]), float(v[1]))
	return float(v) if typeof(v) in [TYPE_FLOAT, TYPE_INT] else fallback


## As peças de uma composição: [{peca, x, z, rot, s}], em metros a partir do centro.
## `scale` aumenta distâncias e tamanhos juntos (a mesma composição serve pequena ou grande).
static func expand(id: String, seed_value: int, scale: float = 1.0) -> Array:
	var out := []
	var comp: Variant = all().get(id, [])
	if not comp is Array:
		return out
	var rng := ProcRng.new(seed_value).sub("comp:" + id)
	var heading := rng.f() * TAU
	var line_end := Vector2.ZERO
	var q := 0
	for el in comp:
		if typeof(el) != TYPE_DICTIONARY:
			continue
		q += 1
		var r := rng.sub("e%d" % q)
		var nn: Variant = el.get("n", [1, 1])
		var n := r.range_i(int(nn[0]), int(nn[1])) if nn is Array and (nn as Array).size() >= 2 else int(nn)
		var arr := str(el.get("arranjo", "espalhado"))
		var step := float(el.get("passo", 2.5))
		var off := float(el.get("desvio", 0.0))
		var side := int(ceil(sqrt(float(maxi(n, 1)))))
		var ring_r := _range(r, el.get("raio", [0, 0]), 0.0)
		var a0 := r.f() * TAU
		for i in n:
			var p := Vector2.ZERO
			var rot := r.f() * TAU
			match arr:
				"centro":
					p = Vector2.ZERO
				"monte":
					p = Vector2.from_angle(r.f() * TAU) * _range(r, el.get("raio", [0, 0.5]), 0.3) * sqrt(r.f())
				"anel":
					var a := a0 + TAU * float(i) / float(maxi(n, 1)) + r.range_f(-0.12, 0.12)
					p = Vector2.from_angle(a) * (ring_r * r.range_f(0.94, 1.06))
					rot = -a + PI * 0.5
				"linha":
					var dir := Vector2.from_angle(heading)
					p = dir * (float(i) - float(n - 1) * 0.5) * step + dir.orthogonal() * off
					rot = -heading
					line_end = dir * (float(n) * 0.5 + 0.6) * step
				"ponta":
					p = line_end
					rot = -heading
				"grade":
					p = (Vector2(float(i % side), float(i / side)) - Vector2.ONE * float(side - 1) * 0.5) * step
					p = p.rotated(heading)
					rot = -heading
				_:
					var rr: Variant = el.get("raio", [0, 5])
					var lo := float(rr[0]) if rr is Array else 0.0
					var hi := float(rr[1]) if rr is Array and (rr as Array).size() >= 2 else float(rr)
					p = Vector2.from_angle(r.f() * TAU) * sqrt(lerpf(lo * lo, hi * hi, r.f()))
			out.append({"peca": str(el.get("peca", "rocha")), "x": p.x * scale, "z": p.y * scale, "rot": rot, "s": _range(r, el.get("escala", [1, 1]), 1.0) * scale})
	return out


## Até onde a composição chega (metros), para saber o espaço que ocupa.
static func extent(id: String) -> float:
	var m := 1.0
	var comp: Variant = all().get(id, [])
	if comp is Array:
		for el in comp:
			if typeof(el) != TYPE_DICTIONARY:
				continue
			var rr: Variant = el.get("raio", [0, 0])
			var hi := float(rr[1]) if rr is Array and (rr as Array).size() >= 2 else 0.0
			var nn: Variant = el.get("n", [1, 1])
			var nmax := float(nn[1]) if nn is Array and (nn as Array).size() >= 2 else 1.0
			if str(el.get("arranjo", "")) in ["linha", "grade"]:
				hi = maxf(hi, nmax * float(el.get("passo", 2.5)) * 0.5 + float(el.get("desvio", 0.0)))
			m = maxf(m, hi)
	return m
