class_name PowerInteraction
extends RefCounted
## Resolvedor de interação entre manifestações (Anexo VII, §229; reações de substâncias, §224).
##
## Quando duas manifestações se encontram (projétil com projétil, projétil com muralha), o
## resultado sai de, nesta ordem:
##   1. regras EXPLÍCITAS do poder (`interacoes`: [{"com": {natureza|elemento|etiqueta|poder|forma},
##      "resultado": anular|absorver|refletir|desviar|fundir|amplificar|atravessar|converter|
##      dissipar|fragmentar, "fator": …, "prioridade": …}]);
##   2. reações do UNIVERSO (`regras.reacoes`: [{"a": {…}, "b": {…}, "resultado": …}]), p. ex.
##      água anulando fogo — cada universo tem as suas leis;
##   3. colisão GENÉRICA: pressão = magnitude × densidade × (0,5 + estabilidade). Quase empate
##      (até 15%) anula as duas com uma explosão; senão a mais forte segue, gasta.
## Uma técnica pequena vence uma enorme quando tem a propriedade certa (regra explícita) — o
## número de poder não decide sozinho. Cada choque registra o motivo.

const MAX_LOG := 64

var w: SimWorld
var log: Array = []


func _init(p_world: SimWorld) -> void:
	w = p_world


static func traits(m: EnergyMass) -> Dictionary:
	var d: Dictionary = m.power.def if m.power != null else {}
	var t := traits_of(d, m.amount, m.shape, float(m.shape_attr("densidade", d.get("densidade", 1.0))))
	# A manifestação pode ter mudado de elemento/natureza no caminho (op.alterar_massa).
	for k in m.override:
		t[k] = m.override[k]
	return t


## Traços de qualquer manifestação (massa, feixe…) a partir da definição do poder.
static func traits_of(d: Dictionary, magnitude: float, forma: String, densidade: float = -1.0) -> Dictionary:
	return {
		"magnitude": maxf(magnitude, 0.0),
		"densidade": maxf(densidade if densidade > 0.0 else float(d.get("densidade", 1.0)), 0.01),
		"estabilidade": clampf(float(d.get("estabilidade", 0.5)), 0.0, 1.0),
		"natureza": str(d.get("natureza", "energia")),
		"elemento": str(d.get("elemento", "")),
		"etiquetas": d.get("tags", []),
		"poder": str(d.get("id", "")),
		"forma": forma,
		"absoluto": bool(d.get("absoluto", false)),
	}


static func pressure(t: Dictionary) -> float:
	return float(t.magnitude) * float(t.densidade) * (0.5 + float(t.estabilidade))


static func _match(cond: Dictionary, t: Dictionary) -> bool:
	if cond.is_empty():
		return true
	if cond.has("natureza") and str(cond.natureza) != str(t.natureza):
		return false
	if cond.has("elemento") and str(cond.elemento) != str(t.elemento):
		return false
	if cond.has("etiqueta") and not str(cond.etiqueta) in t.etiquetas:
		return false
	if cond.has("poder") and str(cond.poder) != str(t.poder):
		return false
	if cond.has("forma") and str(cond.forma) != str(t.forma):
		return false
	return true


func _name(m: EnergyMass) -> String:
	var who := m.owner.nome if m.owner != null else "?"
	return "%s de %s" % [m.power.def.get("nome", "poder") if m.power != null else "energia", who]


## Regra que decide o choque: a do poder (maior prioridade) antes da do universo.
func _rule(a: EnergyMass, ta: Dictionary, b: EnergyMass, tb: Dictionary) -> Dictionary:
	var r := rule_between(a.power.def if a.power != null else {}, ta, b.power.def if b.power != null else {}, tb)
	if r.is_empty():
		return {}
	r.ativo = a if int(r.lado) == 0 else b
	r.outro = b if int(r.lado) == 0 else a
	return r


## A mesma decisão para quaisquer duas manifestações (massas, feixes): devolve a regra, o lado
## que a aplica (0 = primeiro, 1 = segundo) e de onde ela veio.
func rule_between(da: Dictionary, ta: Dictionary, db: Dictionary, tb: Dictionary) -> Dictionary:
	var best := {}
	var best_p := -INF
	for k in 2:
		var src_def: Dictionary = da if k == 0 else db
		var other_t: Dictionary = tb if k == 0 else ta
		for r in src_def.get("interacoes", []):
			if _match(r.get("com", {}), other_t) and float(r.get("prioridade", 0.0)) > best_p:
				best_p = float(r.get("prioridade", 0.0))
				best = {"regra": r, "lado": k, "fonte": "regra do poder %s" % src_def.get("nome", "?")}
	if not best.is_empty():
		return best
	for r in w.rules.get("reacoes", []):
		if _match(r.get("a", {}), ta) and _match(r.get("b", {}), tb):
			return {"regra": r, "lado": 0, "fonte": "reação do universo"}
		if _match(r.get("a", {}), tb) and _match(r.get("b", {}), ta):
			return {"regra": r, "lado": 1, "fonte": "reação do universo"}
	return {}


## Choque entre duas manifestações. Aplica o resultado e devolve o que aconteceu e por quê.
func resolve(a: EnergyMass, b: EnergyMass, point: Vector3) -> Dictionary:
	var ta := traits(a)
	var tb := traits(b)
	var rule := _rule(a, ta, b, tb)
	var out: Dictionary
	if not rule.is_empty():
		out = _apply_rule(rule.ativo, rule.outro, rule.regra, point)
		out.motivo = "%s: %s" % [rule.fonte, out.motivo]
	else:
		out = _collide(a, ta, b, tb, point)
	out.ponto = point
	out.t = w.clock.time
	out.a = _name(a)
	out.b = _name(b)
	log.append(out)
	if log.size() > MAX_LOG:
		log.pop_front()
	w.bus.record("poder", a.owner.nome if a.owner != null else "?", "Choque de poderes: %s" % out.motivo, {"resultado": out.resultado})
	return out


func _apply_rule(act: EnergyMass, other: EnergyMass, r: Dictionary, point: Vector3) -> Dictionary:
	var res := str(r.get("resultado", "anular"))
	var f := float(r.get("fator", 1.0))
	var na := _name(act)
	var nb := _name(other)
	match res:
		"anular":
			act.amount -= other.amount * float(r.get("custo", 0.0))
			w.remove_mass(other, "anulada")
			w.bus.fx.emit("choque", point, maxf(other.radius(), 0.6) * 2.0, act.color, {"massa": act.uid})
			if act.amount <= 0.5:
				w.remove_mass(act, "gasta")
			return {"resultado": "anular", "vencedor": na, "motivo": "%s anulou %s" % [na, nb]}
		"absorver":
			var gain := other.amount * f
			if act.state == "na_mao" or act.state == "ancorada" or act.state == "projetil":
				act.amount += gain
			w.remove_mass(other, "absorvida")
			return {"resultado": "absorver", "vencedor": na, "motivo": "%s absorveu %s (+%.0f)" % [na, nb, gain]}
		"refletir":
			_reflect(other, point, act)
			return {"resultado": "refletir", "vencedor": na, "motivo": "%s refletiu %s" % [na, nb]}
		"desviar":
			var ang := deg_to_rad(float(r.get("angulo", 60.0)))
			other.velocity = other.velocity.rotated(Vector3.UP, ang)
			other.orient = other.velocity.normalized()
			other.hit_set.clear()
			return {"resultado": "desviar", "vencedor": na, "motivo": "%s desviou %s (%.0f°)" % [na, nb, rad_to_deg(ang)]}
		"fundir":
			act.amount += other.amount * f
			act.color = act.color.lerp(other.color, 0.4)
			w.remove_mass(other, "fundida")
			return {"resultado": "fundir", "vencedor": na, "motivo": "%s se fundiu com %s" % [na, nb]}
		"amplificar":
			other.amount *= maxf(f, 1.0)
			return {"resultado": "amplificar", "vencedor": nb, "motivo": "%s amplificou %s (×%.2f)" % [na, nb, maxf(f, 1.0)]}
		"atravessar":
			return {"resultado": "atravessar", "vencedor": "", "motivo": "%s e %s se atravessam" % [na, nb], "ignorar": true}
		"converter":
			other.owner = act.owner
			other.power = act.power
			other.color = act.color
			other.hit_set.clear()
			return {"resultado": "converter", "vencedor": na, "motivo": "%s tomou %s para si" % [na, nb]}
		"dissipar":
			w.remove_mass(other, "dissipada")
			w.remove_mass(act, "dissipada")
			return {"resultado": "dissipar", "vencedor": "", "motivo": "%s e %s se dissiparam" % [na, nb]}
		"fragmentar":
			var n := clampi(int(r.get("pedacos", 3)), 2, 8)
			var part := other.amount / n
			var base := other.velocity
			for k in n:
				var m2 := w.create_mass(other.owner, other.power, other.position, part, other.shape, false)
				if m2 != null:
					m2.state = "projetil"
					m2.velocity = base.rotated(Vector3.UP, deg_to_rad(-40.0 + 80.0 * k / maxf(n - 1, 1))) * 0.8
					m2.life = 2.0
					m2.hit_set = other.hit_set.duplicate()
			w.remove_mass(other, "fragmentada")
			return {"resultado": "fragmentar", "vencedor": na, "motivo": "%s fragmentou %s em %d" % [na, nb, n]}
	return {"resultado": "nenhum", "vencedor": "", "motivo": "regra sem efeito (%s)" % res, "ignorar": true}


func _collide(a: EnergyMass, ta: Dictionary, b: EnergyMass, tb: Dictionary, point: Vector3) -> Dictionary:
	var pa := pressure(ta)
	var pb := pressure(tb)
	var hi := maxf(pa, pb)
	var lo := maxf(minf(pa, pb), 0.0001)
	if hi / lo <= 1.15:
		var total := a.amount + b.amount
		w.remove_mass(a, "anulada")
		w.remove_mass(b, "anulada")
		w.bus.fx.emit("explosao", point, clampf(0.8 + total * 0.03, 0.8, 8.0), a.color.lerp(b.color, 0.5), {})
		return {"resultado": "anulacao_mutua", "vencedor": "", "motivo": "%s e %s se anularam (pressões quase iguais: %.0f × %.0f)" % [_name(a), _name(b), pa, pb]}
	var win := a if pa > pb else b
	var lose := b if pa > pb else a
	var keep := 1.0 - minf(pa, pb) / hi
	win.amount *= keep
	w.remove_mass(lose, "vencida")
	w.bus.fx.emit("choque", point, maxf(lose.radius(), 0.6) * 2.0, win.color, {"massa": win.uid})
	if win.amount <= 0.5:
		w.remove_mass(win, "gasta")
	return {"resultado": "colisao", "vencedor": _name(win), "motivo": "%s venceu %s no choque (pressão %.0f × %.0f: magnitude × densidade × estabilidade); seguiu com %.0f%%" % [_name(win), _name(lose), maxf(pa, pb), minf(pa, pb), keep * 100.0]}


## Reflexão: volta pela normal do contato e passa a ser de quem refletiu.
func _reflect(m: EnergyMass, point: Vector3, by: EnergyMass) -> void:
	var n := (m.position - by.position)
	if n.length_squared() < 0.0001:
		n = -m.velocity
	n = n.normalized()
	m.velocity = m.velocity.bounce(n) if m.velocity.dot(n) < 0.0 else -m.velocity
	m.orient = m.velocity.normalized()
	m.owner = by.owner
	m.hit_set.clear()


## Defesa de uma ENTIDADE contra a manifestação que chega (imune, absorver, refletir, desviar).
## Devolve vazio se nenhuma defesa vale — aí o golpe segue o caminho normal.
func on_entity_hit(t: EntityState, m: EnergyMass, point: Vector3) -> Dictionary:
	var dres := DefenseRules.against_mass(t, m, w.rules, w.rng)
	if dres.is_empty():
		return {}
	var acao := str(dres.acao)
	var txt := ""
	match acao:
		"imune", "indeterminado":
			w.remove_mass(m, "sem efeito")
			txt = "%s não fez efeito em %s: %s" % [_name(m), t.nome, dres.motivo]
		"absorver":
			var d: Dictionary = dres.defesa
			var key := str(d.get("recurso", "energia"))
			var gain := m.amount * float(d.get("fator", 1.0))
			if t.props.has(key):
				t.props.add_base(key, gain)
			w.remove_mass(m, "absorvida")
			txt = "%s absorveu %s (+%.0f de %s)" % [t.nome, _name(m), gain, key]
		"refletir":
			var n := (point - t.center()).normalized()
			m.velocity = m.velocity.bounce(n) if m.velocity.dot(n) < 0.0 else -m.velocity
			m.orient = m.velocity.normalized()
			m.owner = t
			m.hit_set.clear()
			m.hit_set[t.uid] = true
			txt = "%s refletiu %s" % [t.nome, _name(m)]
		"desviar":
			m.velocity = m.velocity.rotated(Vector3.UP, deg_to_rad(float(dres.defesa.get("angulo", 70.0))))
			m.orient = m.velocity.normalized()
			m.hit_set[t.uid] = true
			txt = "%s desviou %s" % [t.nome, _name(m)]
		"atravessar":
			m.hit_set[t.uid] = true
			txt = "%s atravessou %s sem efeito (%s)" % [_name(m), t.nome, dres.motivo]
	var out := {"resultado": acao, "motivo": txt, "t": w.clock.time, "alvo": t.nome}
	log.append(out)
	if log.size() > MAX_LOG:
		log.pop_front()
	w.bus.record("poder", t.nome, txt, {"resultado": acao})
	return out
