class_name PowerVM
extends RefCounted
## Executa a IR produzida pelo PowerCompiler. Só roda quando há evento (pressionar,
## segurar, soltar, acertar, cancelar) — grafos inativos não custam nada.
## Limites técnicos (instruções, profundidade) são separados das regras narrativas.

var max_instructions := 512
var max_depth := 8
var stats := {"execucoes": 0, "instrucoes": 0, "abortos": 0}


func run(program: Dictionary, entry: String, ctx: PowerContext) -> Dictionary:
	var code: Array = program.get("entradas", {}).get(entry, [])
	if code.is_empty():
		return {"ok": true, "n": 0}
	if ctx.depth > max_depth:
		stats.abortos += 1
		return {"ok": false, "erro": "profundidade de eventos excedida"}
	ctx.regs = []
	ctx.regs.resize(int(program.get("n_regs", 0)))
	stats.execucoes += 1
	var pc := 0
	var n := 0
	while pc < code.size():
		n += 1
		if n > max_instructions:
			stats.abortos += 1
			return {"ok": false, "erro": "orçamento de instruções excedido", "n": n}
		var ins: Dictionary = code[pc]
		match ins.op:
			"_pular":
				pc = ins.j
				continue
			"fluxo.se":
				var c: Variant = _a(ins, "condicao", ctx)
				var ok := _truthy(c)
				_tr(ctx, ins, {"condicao": ok}, null)
				pc = pc + 1 if ok else int(ins.j)
				continue
			_:
				_exec(ins, ctx)
		pc += 1
	stats.instrucoes += n
	return {"ok": true, "n": n}


# ------------------------------------------------------------------ helpers

func _src(s: Array, ctx: PowerContext) -> Variant:
	match int(s[0]):
		0: return s[1]
		1: return ctx.regs[int(s[1])]
		2: return ctx.param(str(s[1]), s[2])
	return null


func _a(ins: Dictionary, port: String, ctx: PowerContext) -> Variant:
	var s: Variant = ins.a.get(port)
	return null if s == null else _src(s, ctx)


func _p(ins: Dictionary, name: String, ctx: PowerContext) -> Variant:
	var s: Variant = ins.p.get(name)
	return null if s == null else _src(s, ctx)


func _num(v: Variant, default: float = 0.0) -> float:
	match typeof(v):
		TYPE_FLOAT, TYPE_INT: return float(v)
		TYPE_BOOL: return 1.0 if v else 0.0
		TYPE_STRING: return float(v) if v.is_valid_float() else default
	return default


func _vec(v: Variant, default: Vector3 = Vector3.ZERO) -> Vector3:
	if typeof(v) == TYPE_VECTOR3:
		return v
	if typeof(v) == TYPE_ARRAY and v.size() >= 3:
		return Vector3(float(v[0]), float(v[1]), float(v[2]))
	return default


func _truthy(v: Variant) -> bool:
	match typeof(v):
		TYPE_NIL: return false
		TYPE_BOOL: return v
		TYPE_INT, TYPE_FLOAT: return v != 0
		TYPE_ARRAY: return not v.is_empty()
		TYPE_OBJECT: return v != null and not (v is EnergyMass and (v as EnergyMass).removed)
		TYPE_STRING: return not v.is_empty()
	return true


func _out(ins: Dictionary, port: String, ctx: PowerContext, v: Variant) -> void:
	if ins.o.has(port):
		ctx.regs[int(ins.o[port])] = v


func _entity(v: Variant, ctx: PowerContext) -> EntityState:
	if v is EntityState:
		return v
	return ctx.caster


func _entities(v: Variant) -> Array[EntityState]:
	var out: Array[EntityState] = []
	if v is EntityState:
		out.append(v)
	elif typeof(v) == TYPE_ARRAY:
		for x in v:
			if x is EntityState:
				out.append(x)
	return out


func _masses(v: Variant) -> Array[EnergyMass]:
	var out: Array[EnergyMass] = []
	if v is EnergyMass:
		if not v.removed:
			out.append(v)
	elif typeof(v) == TYPE_ARRAY:
		for x in v:
			if x is EnergyMass and not x.removed:
				out.append(x)
	return out


func _tr(ctx: PowerContext, ins: Dictionary, info: Dictionary, fail: Variant) -> void:
	if ctx.trace == null:
		return
	ctx.trace.append({"no": ins.no, "op": ins.op, "info": info, "falha": fail})


# ------------------------------------------------------------------ execução

func _exec(ins: Dictionary, ctx: PowerContext) -> void:
	var w := ctx.world
	var me := ctx.caster
	match str(ins.op):
		# --- eventos: publicam os dados do evento nos registradores
		"evento.pressionar", "evento.cancelar":
			_tr(ctx, ins, {}, null)
		"evento.segurar":
			_out(ins, "dt", ctx, ctx.dt)
			_out(ins, "tempo", ctx, ctx.hold_time)
		"evento.soltar":
			_out(ins, "tempo", ctx, ctx.hold_time)
			_tr(ctx, ins, {"tempo": ctx.hold_time}, null)
		"evento.acertar":
			_out(ins, "massa", ctx, ctx.event_mass)
			_out(ins, "alvo", ctx, ctx.event_target)
			_out(ins, "ponto", ctx, ctx.event_point)
			_tr(ctx, ins, {"alvo": ctx.event_target.nome if ctx.event_target else "-"}, null)
		# --- contexto
		"ctx.conjurador": _out(ins, "saida", ctx, me)
		"ctx.intensidade": _out(ins, "saida", ctx, ctx.intensity)
		"ctx.dt": _out(ins, "saida", ctx, ctx.dt)
		"ctx.tempo_segurando": _out(ins, "saida", ctx, ctx.hold_time)
		"ctx.mira_direcao": _out(ins, "saida", ctx, me.aim_dir)
		"ctx.mira_ponto":
			var reach := _num(_p(ins, "alcance_max", ctx), 30.0)
			var origin := me.socket("peito")
			var to := me.aim_point - origin
			if to.length() > reach:
				to = to.normalized() * reach
			_out(ins, "saida", ctx, origin + to)
		"ctx.socket": _out(ins, "saida", ctx, me.socket(str(_p(ins, "socket", ctx))))
		"ctx.parametro": _out(ins, "saida", ctx, ctx.param(str(_p(ins, "nome", ctx)), _p(ins, "padrao", ctx)))
		"ctx.massa_na_mao":
			var hm := ctx.power.held_mass
			_out(ins, "saida", ctx, hm if hm != null and not hm.removed else null)
		"ctx.massas_proprias":
			var states := str(_p(ins, "estados", ctx)).split(",", false)
			_out(ins, "saida", ctx, w.masses_of(ctx.power, states))
		"ctx.posicao": _out(ins, "saida", ctx, _entity(_a(ins, "entidade", ctx), ctx).center())
		# --- consultas
		"consulta.propriedade":
			_out(ins, "saida", ctx, _entity(_a(ins, "entidade", ctx), ctx).props.num(str(_p(ins, "chave", ctx))))
		"consulta.massa_quantidade":
			var m: Variant = _a(ins, "massa", ctx)
			_out(ins, "saida", ctx, (m as EnergyMass).amount if m is EnergyMass else 0.0)
		"consulta.forma":
			var m: Variant = _a(ins, "massa", ctx)
			_out(ins, "saida", ctx, _num((m as EnergyMass).shape_attr(str(_p(ins, "atributo", ctx)), 0.0)) if m is EnergyMass else 0.0)
		"consulta.existe": _out(ins, "saida", ctx, _truthy(_a(ins, "valor", ctx)))
		"consulta.contar":
			var c: Variant = _a(ins, "conjunto", ctx)
			_out(ins, "saida", ctx, float(c.size()) if typeof(c) == TYPE_ARRAY else (1.0 if c != null else 0.0))
		# --- matemática
		"mat.soma": _out(ins, "saida", ctx, _num(_a(ins, "a", ctx)) + _num(_a(ins, "b", ctx)))
		"mat.subtracao": _out(ins, "saida", ctx, _num(_a(ins, "a", ctx)) - _num(_a(ins, "b", ctx)))
		"mat.produto": _out(ins, "saida", ctx, _num(_a(ins, "a", ctx), 1.0) * _num(_a(ins, "b", ctx), 1.0))
		"mat.divisao":
			var b := _num(_a(ins, "b", ctx))
			_out(ins, "saida", ctx, 0.0 if is_zero_approx(b) else _num(_a(ins, "a", ctx)) / b)
		"mat.limitar":
			_out(ins, "saida", ctx, clampf(_num(_a(ins, "valor", ctx)), _num(_a(ins, "min", ctx), -INF), _num(_a(ins, "max", ctx), INF)))
		"mat.comparar":
			var a := _num(_a(ins, "a", ctx))
			var b := _num(_a(ins, "b", ctx))
			var r := false
			match str(_p(ins, "op", ctx)):
				">": r = a > b
				"<": r = a < b
				">=": r = a >= b
				"<=": r = a <= b
				"==": r = is_equal_approx(a, b)
				"!=": r = not is_equal_approx(a, b)
			_out(ins, "saida", ctx, r)
		"mat.e": _out(ins, "saida", ctx, _truthy(_a(ins, "a", ctx)) and _truthy(_a(ins, "b", ctx)))
		"mat.ou": _out(ins, "saida", ctx, _truthy(_a(ins, "a", ctx)) or _truthy(_a(ins, "b", ctx)))
		"mat.nao": _out(ins, "saida", ctx, not _truthy(_a(ins, "a", ctx)))
		"mat.direcao":
			var d := _vec(_a(ins, "para", ctx)) - _vec(_a(ins, "de", ctx))
			_out(ins, "saida", ctx, d.normalized() if d.length_squared() > 1e-8 else me.aim_dir)
		"mat.distancia": _out(ins, "saida", ctx, _vec(_a(ins, "a", ctx)).distance_to(_vec(_a(ins, "b", ctx))))
		# --- seleção
		"selecao.esfera":
			var sel := w.select_sphere(_vec(_a(ins, "centro", ctx), me.center()), _num(_a(ins, "raio", ctx), 1.0), str(_p(ins, "filtro", ctx)), me)
			_out(ins, "saida", ctx, sel)
			_tr(ctx, ins, {"alvos": sel.size()}, null)
		# --- operações
		"op.criar_massa": _op_criar_massa(ins, ctx)
		"op.transferir": _op_transferir(ins, ctx)
		"op.moldar":
			var m: Variant = _a(ins, "massa", ctx)
			if not m is EnergyMass:
				_tr(ctx, ins, {}, "sem massa")
				return
			var forma := str(_p(ins, "forma", ctx))
			var res := w.reshape_mass(m, forma)
			_tr(ctx, ins, {"forma": (m as EnergyMass).shape}, null if res else "forma não permitida")
		"op.lancar":
			var m: Variant = _a(ins, "massa", ctx)
			if not m is EnergyMass:
				_tr(ctx, ins, {}, "sem massa")
				return
			var dir := _vec(_a(ins, "direcao", ctx), me.aim_dir)
			var spd := _num(_a(ins, "velocidade", ctx), 30.0)
			w.launch_mass(m, dir, spd, ctx.verb_id)
			_tr(ctx, ins, {"velocidade": spd, "energia": (m as EnergyMass).amount}, null)
		"op.ancorar":
			var m: Variant = _a(ins, "massa", ctx)
			if not m is EnergyMass:
				_tr(ctx, ins, {}, "sem massa")
				return
			w.anchor_mass(m, _vec(_a(ins, "posicao", ctx), (m as EnergyMass).position), _num(_a(ins, "duracao", ctx), 6.0), ctx.verb_id)
			_tr(ctx, ins, {"duracao": _num(_a(ins, "duracao", ctx), 6.0)}, null)
		"op.guiar":
			var ms := _masses(_a(ins, "massas", ctx))
			var n := w.steer_masses(ms, _vec(_a(ins, "ponto", ctx), me.aim_point), _num(_a(ins, "forca", ctx), 6.0), _num(_a(ins, "velocidade", ctx), 30.0), ctx.verb_id)
			_out(ins, "afetadas", ctx, float(n))
			_tr(ctx, ins, {"afetadas": n}, null if n > 0 else "nenhuma massa")
		"op.dissipar":
			var ms := _masses(_a(ins, "massas", ctx))
			var back := 0.0
			for m in ms:
				back += w.dissipate_mass(m, clampf(_num(_a(ins, "restituicao", ctx), 0.5), 0.0, 1.0))
			_out(ins, "devolvido", ctx, back)
			_tr(ctx, ins, {"massas": ms.size(), "devolvido": back}, null if not ms.is_empty() else "nada para dissipar")
		"op.detonar":
			var ms := _masses(_a(ins, "massas", ctx))
			var hits := 0
			for m in ms:
				hits += w.detonate_mass(m, _num(_a(ins, "potencia", ctx), 1.0), _num(_a(ins, "empurrao", ctx), 0.3),
					_num(_p(ins, "raio_base", ctx), 1.5), _num(_p(ins, "raio_por_unidade", ctx), 0.04), bool(_p(ins, "incluir_conjurador", ctx)))
			_out(ins, "atingidos", ctx, float(hits))
			_tr(ctx, ins, {"massas": ms.size(), "atingidos": hits}, null if not ms.is_empty() else "nada para detonar")
		"op.dano":
			var total := 0.0
			var q := _num(_a(ins, "quantidade", ctx))
			for t in _entities(_a(ins, "alvos", ctx)):
				total += w.combat.damage(t, q, me, str(_p(ins, "tipo_dano", ctx)), "poder:%s/%s" % [ctx.power.def.get("nome", "?"), ctx.verb_id])
			_out(ins, "total", ctx, total)
			_tr(ctx, ins, {"pedido": q, "causado": total}, null)
		"op.empurrar":
			var origin := _vec(_a(ins, "origem", ctx), me.center())
			var f := _num(_a(ins, "forca", ctx))
			for t in _entities(_a(ins, "alvos", ctx)):
				var d := t.center() - origin
				d.y = maxf(d.y, 0.0) + d.length() * 0.25
				w.combat.push(t, d.normalized() * f)
			_tr(ctx, ins, {"forca": f}, null)
		"op.modificador":
			var e := _entity(_a(ins, "entidade", ctx), ctx)
			var m := {
				"chave": str(_p(ins, "chave", ctx)), "op": str(_p(ins, "operacao", ctx)),
				"valor": _num(_a(ins, "valor", ctx)), "duracao": _num(_a(ins, "duracao", ctx), -1.0),
				"fonte": str(_p(ins, "fonte", ctx)) if not str(_p(ins, "fonte", ctx)).is_empty() else "%s/%s" % [ctx.power.def.get("id", ""), ctx.verb_id],
				"empilhamento": str(_p(ins, "empilhamento", ctx)),
			}
			var vk := str(_p(ins, "vinculo_chave", ctx))
			if not vk.is_empty():
				m.vinculo = {"chave": vk, "escala": _num(_p(ins, "vinculo_escala", ctx), 1.0)}
			if not e.props.has(m.chave.trim_suffix("@regen")):
				_tr(ctx, ins, {}, "propriedade '%s' não existe" % m.chave)
				return
			e.props.add_modifier(m)
			_tr(ctx, ins, {"chave": m.chave}, null)
		"op.alterar_propriedade":
			var e := _entity(_a(ins, "entidade", ctx), ctx)
			var k := str(_p(ins, "chave", ctx))
			var applied := e.props.add_base(k, _num(_a(ins, "delta", ctx)))
			_out(ins, "aplicado", ctx, applied)
			_tr(ctx, ins, {"chave": k, "aplicado": applied}, null)
		"estado.definir":
			ctx.power.vars[str(_p(ins, "nome", ctx))] = _num(_a(ins, "valor", ctx))
		"estado.ler":
			_out(ins, "saida", ctx, ctx.power.vars.get(str(_p(ins, "nome", ctx)), _num(_p(ins, "padrao", ctx))))
		"apresentacao.efeito":
			w.bus.fx.emit(str(_p(ins, "efeito", ctx)), _vec(_a(ins, "posicao", ctx), me.center()), _num(_a(ins, "escala", ctx), 1.0), ctx.power.color(), {"dono": me.uid})
		_:
			_tr(ctx, ins, {}, "nó sem implementação: %s" % ins.op)


func _op_criar_massa(ins: Dictionary, ctx: PowerContext) -> void:
	var me := ctx.caster
	var w := ctx.world
	var key := str(_p(ins, "fonte_chave", ctx))
	if key.is_empty():
		key = ctx.power.reserve_key()
	var want := maxf(0.0, _num(_a(ins, "quantidade", ctx), 10.0))
	var minimum := _num(_p(ins, "minimo", ctx), 1.0)
	var avail := me.props.num(key) if me.props.has(key) else 0.0
	var take := minf(want, avail)
	if take < minimum or take <= 0.0:
		_out(ins, "massa", ctx, null)
		_out(ins, "criado", ctx, 0.0)
		_tr(ctx, ins, {"pedido": want, "disponivel": avail}, "energia insuficiente em '%s'" % key)
		w.bus.fx.emit("falha", me.socket("mao_d"), 1.0, ctx.power.color(), {"dono": me.uid, "motivo": "sem energia"})
		return
	me.props.add_base(key, -take)
	var pos := _vec(_a(ins, "posicao", ctx), me.socket("mao_d"))
	var m := w.create_mass(me, ctx.power, pos, take, str(_p(ins, "forma", ctx)), bool(_p(ins, "segurar", ctx)))
	_out(ins, "massa", ctx, m)
	_out(ins, "criado", ctx, take)
	_tr(ctx, ins, {"energia": take, "forma": m.shape}, null)


## Transação: tira da origem, coloca no destino; o que não couber volta para a origem.
func _op_transferir(ins: Dictionary, ctx: PowerContext) -> void:
	var me := ctx.caster
	var q := maxf(0.0, _num(_a(ins, "quantidade", ctx)))
	var from_kind := str(_p(ins, "de", ctx))
	var to_kind := str(_p(ins, "para", ctx))
	var ek_from := str(_p(ins, "chave_de", ctx))
	if ek_from.is_empty():
		ek_from = ctx.power.reserve_key()
	var ek_to := str(_p(ins, "chave_para", ctx))
	var e_from := _entity(_a(ins, "entidade_de", ctx), ctx)
	var e_to := _entity(_a(ins, "entidade_para", ctx), ctx)
	var m_from: Variant = _a(ins, "massa_de", ctx)
	var m_to: Variant = _a(ins, "massa_para", ctx)
	# Quanto há na origem.
	var avail := 0.0
	if from_kind == "massa":
		if not m_from is EnergyMass or (m_from as EnergyMass).removed:
			_out(ins, "movido", ctx, 0.0)
			_tr(ctx, ins, {}, "origem: sem massa")
			return
		avail = (m_from as EnergyMass).amount
	else:
		if not e_from.props.has(ek_from):
			_out(ins, "movido", ctx, 0.0)
			_tr(ctx, ins, {}, "origem: propriedade '%s' não existe" % ek_from)
			return
		avail = maxf(0.0, e_from.props.num(ek_from))
	var amount := minf(q, avail)
	# Quanto cabe no destino.
	match to_kind:
		"massa":
			if not m_to is EnergyMass or (m_to as EnergyMass).removed:
				_out(ins, "movido", ctx, 0.0)
				_tr(ctx, ins, {}, "destino: sem massa")
				return
			amount = minf(amount, maxf(0.0, float(ctx.power.def.get("massa_max", 400.0)) - (m_to as EnergyMass).amount))
		"propriedade":
			if not e_to.props.has(ek_to):
				_out(ins, "movido", ctx, 0.0)
				_tr(ctx, ins, {}, "destino: propriedade '%s' não existe" % ek_to)
				return
			amount = minf(amount, e_to.props.room(ek_to))
	if amount <= 0.0:
		_out(ins, "movido", ctx, 0.0)
		_tr(ctx, ins, {"pedido": q}, "nada a mover")
		return
	if from_kind == "massa":
		(m_from as EnergyMass).amount -= amount
		if (m_from as EnergyMass).amount <= 0.01:
			ctx.world.remove_mass(m_from, "esvaziada")
	else:
		e_from.props.add_base(ek_from, -amount)
	match to_kind:
		"massa": (m_to as EnergyMass).amount += amount
		"propriedade": e_to.props.add_base(ek_to, amount)
	_out(ins, "movido", ctx, amount)
	_tr(ctx, ins, {"movido": amount}, null)
