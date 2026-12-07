class_name StatusSystem
extends RefCounted
## Estados definidos em DADOS pelo universo ("estados": {...}): modificadores, dano por segundo,
## impedimentos (mover, golpe, poder), empilhamento, cancelamentos, transformação por pilhas
## e imunidade por tag ("imune:<tag>" nas tags da entidade). Nenhum estado é codificado aqui.
##
## Exemplo de definição:
##   "resfriado": {"rotulo": "Resfriado", "cor": "#7fd6ff", "tags": ["gelo"],
##     "modificadores": [{"chave": "velocidade", "op": "multiplicar", "valor": 0.6}],
##     "max_pilhas": 3, "ao_atingir_pilhas": {"3": "congelado"}, "cancela": ["queimando"]}

var world: SimWorld


func _init(w: SimWorld) -> void:
	world = w


func defs() -> Dictionary:
	return world.universe.get("estados", {})


func apply(t: EntityState, id: String, duration: float, intensity: float, src: EntityState, stacks: int = 1) -> bool:
	var d: Dictionary = defs().get(id, {})
	if d.is_empty() or t == null or t.state == "morto":
		return false
	for tag in d.get("tags", []):
		if ("imune:%s" % tag) in t.tags:
			world.bus.record("estado", t.nome, "%s é imune a %s" % [t.nome, d.get("rotulo", id)], {})
			return false
	if ("imune:%s" % id) in t.tags:
		return false
	for other in d.get("cancela", []):
		if t.statuses.has(other):
			remove(t, str(other))
	var cur: Dictionary = t.statuses.get(id, {})
	var max_st := int(d.get("max_pilhas", 1))
	if cur.is_empty():
		cur = {"pilhas": 0, "restante": 0.0, "intensidade": intensity, "fonte": src.uid if src else 0, "acumulado": 0.0}
		t.statuses[id] = cur
	match str(d.get("empilhamento", "renovar")):
		"acumular":
			cur.restante += duration
		"maior":
			cur.restante = maxf(cur.restante, duration)
		_:
			cur.restante = maxf(cur.restante, duration)
	cur.pilhas = mini(int(cur.pilhas) + stacks, max_st)
	cur.intensidade = maxf(float(cur.intensidade), intensity)
	_refresh_modifiers(t, id)
	world.bus.fx.emit("estado", t.center(), 1.0, Color.html(str(d.get("cor", "#ffffff"))), {"alvo": t.uid, "estado": id})
	world.bus.record("estado", src.nome if src else "?", "%s ficou %s (%d)" % [t.nome, str(d.get("rotulo", id)).to_lower(), cur.pilhas], {"alvo": t.nome, "estado": id})
	# Transformação por pilhas (ex.: 3× resfriado → congelado).
	var by_stacks: Dictionary = d.get("ao_atingir_pilhas", {})
	if by_stacks.has(str(cur.pilhas)):
		var nxt := str(by_stacks[str(cur.pilhas)])
		remove(t, id)
		apply(t, nxt, float(defs().get(nxt, {}).get("duracao_padrao", duration)), intensity, src)
	return true


func remove(t: EntityState, id: String) -> void:
	if not t.statuses.has(id):
		return
	t.statuses.erase(id)
	t.props.remove_modifiers_from("estado:" + id)


func _refresh_modifiers(t: EntityState, id: String) -> void:
	var d: Dictionary = defs().get(id, {})
	t.props.remove_modifiers_from("estado:" + id)
	var st: Dictionary = t.statuses[id]
	for m in d.get("modificadores", []):
		var mod: Dictionary = m.duplicate(true)
		mod.fonte = "estado:" + id
		mod.duracao = -1.0
		if str(mod.get("op", "")) == "somar":
			mod.valor = float(mod.get("valor", 0.0)) * float(st.pilhas) * float(st.intensidade)
		var key := str(mod.get("chave", "")).trim_suffix("@regen")
		if t.props.has(key):
			t.props.add_modifier(mod)


func tick(t: EntityState, dt: float) -> void:
	if t.statuses.is_empty() or dt <= 0.0:
		return
	for id in t.statuses.keys():
		var st: Dictionary = t.statuses[id]
		var d: Dictionary = defs().get(id, {})
		st.restante -= dt
		var dps: Dictionary = d.get("dano_por_segundo", {})
		if not dps.is_empty() and t.state != "morto":
			st.acumulado += float(dps.get("valor", 0.0)) * float(st.pilhas) * float(st.intensidade) * dt
			if st.acumulado >= 1.0:
				var amount: float = floorf(st.acumulado)
				st.acumulado -= amount
				world.combat.damage(t, amount, world.find(int(st.fonte)), str(dps.get("tipo", id)), "estado:" + id, float(dps.get("penetracao", 0.0)))
		if st.restante <= 0.0:
			remove(t, id)


## Bloqueio de ação por estado (mover, golpe, poder).
func blocks(t: EntityState, action: String) -> bool:
	for id in t.statuses:
		if action in defs().get(id, {}).get("impede", []):
			return true
	return false


func labels(t: EntityState) -> Array:
	var out := []
	for id in t.statuses:
		var d: Dictionary = defs().get(id, {})
		out.append({"id": id, "rotulo": str(d.get("rotulo", id)), "cor": str(d.get("cor", "#ffffff")), "pilhas": int(t.statuses[id].pilhas), "restante": float(t.statuses[id].restante)})
	return out
