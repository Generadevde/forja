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
		"evento.intervalo":
			_out(ins, "dt", ctx, ctx.dt)
		"evento.receber_dano":
			_out(ins, "quantidade", ctx, ctx.event_amount)
			_out(ins, "fonte", ctx, ctx.event_source)
			_tr(ctx, ins, {"quantidade": ctx.event_amount}, null)
		"evento.derrotado":
			_out(ins, "fonte", ctx, ctx.event_source)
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
		"ctx.alvo_mirado":
			var origin := me.socket("peito")
			var hit := w.raycast(origin, me.aim_dir, _num(_p(ins, "alcance_max", ctx), 40.0), me)
			var t: EntityState = hit.entidade
			var filtro := str(_p(ins, "filtro", ctx))
			if t != null and ((filtro == "inimigos" and not w.hostile(t.team, me.team)) or (filtro == "aliados" and not w.allied(t.team, me.team))):
				t = null
			if t == null:
				# Assistência de mira: o mais próximo da linha de visada num cone estreito.
				var cone := w.select_cone(origin, me.aim_dir, _num(_p(ins, "alcance_max", ctx), 40.0), 12.0, filtro, me)
				t = _closest(cone, me.aim_point)
			_out(ins, "saida", ctx, t)
		"ctx.invocados": _out(ins, "saida", ctx, w.effects.summons_of(me))
		"ctx.agarrados": _out(ins, "saida", ctx, w.effects.held_by(me))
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
		"consulta.tem_estado":
			_out(ins, "saida", ctx, _entity(_a(ins, "entidade", ctx), ctx).statuses.has(str(_p(ins, "estado", ctx))))
		"consulta.tempo_desde_dano":
			_out(ins, "saida", ctx, w.clock.time - _entity(_a(ins, "entidade", ctx), ctx).last_damage_time)
		"consulta.fracao":
			var e := _entity(_a(ins, "entidade", ctx), ctx)
			var k := str(_p(ins, "chave", ctx))
			_out(ins, "saida", ctx, e.props.num(k) / maxf(0.0001, e.props.max_value(k)) if e.props.has(k) else 0.0)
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
		"mat.potencia":
			var r := pow(_num(_a(ins, "a", ctx)), _num(_a(ins, "b", ctx), 1.0))
			_out(ins, "saida", ctx, r if not (is_nan(r) or is_inf(r)) else 0.0)
		"mat.minimo": _out(ins, "saida", ctx, minf(_num(_a(ins, "a", ctx)), _num(_a(ins, "b", ctx))))
		"mat.maximo": _out(ins, "saida", ctx, maxf(_num(_a(ins, "a", ctx)), _num(_a(ins, "b", ctx))))
		"mat.absoluto": _out(ins, "saida", ctx, absf(_num(_a(ins, "a", ctx))))
		"mat.interpolar": _out(ins, "saida", ctx, lerpf(_num(_a(ins, "a", ctx)), _num(_a(ins, "b", ctx)), _num(_a(ins, "t", ctx))))
		"mat.aleatorio":
			var lo := _num(_a(ins, "min", ctx))
			var hi := _num(_a(ins, "max", ctx), 1.0)
			_out(ins, "saida", ctx, w.rng.randf_range(minf(lo, hi), maxf(lo, hi)))
		"consulta.reserva":
			var rp := ctx.power.reserve_props(me)
			var rk := ctx.power.reserve_key()
			_out(ins, "saida", ctx, rp.num(rk) if rp.has(rk) else 0.0)
			_out(ins, "maximo", ctx, rp.max_value(rk) if rp.has(rk) else 0.0)
		"consulta.regra":
			_out(ins, "saida", ctx, _num(w.rules.get(str(_p(ins, "chave", ctx)), null), _num(_p(ins, "padrao", ctx))))
		"selecao.filtrar":
			var key := str(_p(ins, "chave", ctx))
			var tag := str(_p(ins, "etiqueta", ctx))
			var lim := _num(_a(ins, "valor", ctx))
			var frac := _truthy(_p(ins, "fracao", ctx))
			var op := str(_p(ins, "op", ctx))
			var kept: Array[EntityState] = []
			for t in _entities(_a(ins, "conjunto", ctx)):
				if not tag.is_empty() and not tag in t.tags:
					continue
				if not key.is_empty():
					if not t.props.has(key):
						continue
					var v := t.props.num(key)
					if frac:
						v /= maxf(0.0001, t.props.max_value(key))
					var ok := false
					match op:
						">": ok = v > lim
						"<": ok = v < lim
						">=": ok = v >= lim
						"<=": ok = v <= lim
					if not ok:
						continue
				kept.append(t)
			_out(ins, "saida", ctx, kept)
			_tr(ctx, ins, {"mantidos": kept.size()}, null)
		# --- seleção
		"selecao.esfera":
			var sel := w.select_sphere(_vec(_a(ins, "centro", ctx), me.center()), _num(_a(ins, "raio", ctx), 1.0), str(_p(ins, "filtro", ctx)), me)
			_out(ins, "saida", ctx, sel)
			_tr(ctx, ins, {"alvos": sel.size()}, null)
		"selecao.cone":
			var sel := w.select_cone(_vec(_a(ins, "origem", ctx), me.socket("peito")), _vec(_a(ins, "direcao", ctx), me.aim_dir),
				_num(_a(ins, "alcance", ctx), 8.0), _num(_p(ins, "angulo", ctx), 35.0), str(_p(ins, "filtro", ctx)), me)
			_out(ins, "saida", ctx, sel)
			_tr(ctx, ins, {"alvos": sel.size()}, null)
		"selecao.massas_esfera":
			var c0 := _vec(_a(ins, "centro", ctx), me.center())
			var rr := _num(_a(ins, "raio", ctx), 5.0)
			var filtro := str(_p(ins, "filtro", ctx))
			var found: Array = []
			for m in w.masses:
				if m.removed or m.position.distance_to(c0) > rr + m.radius():
					continue
				if filtro != "todas" and m.owner == me:
					continue
				if filtro == "inimigos" and (m.owner == null or not w.hostile(m.owner.team, me.team)):
					continue
				found.append(m)
			_out(ins, "saida", ctx, found)
			_tr(ctx, ins, {"massas": found.size()}, null)
		"op.converter_lado":
			var n := 0
			var nat := str(_p(ins, "natureza", ctx))
			var why := ""
			for t in _entities(_a(ins, "alvos", ctx)):
				var r := w.convert_side(t, me, _num(_a(ins, "duracao", ctx), 6.0), nat, ctx.power.def, _num(_p(ins, "resistencia_apos", ctx), 0.0))
				if bool(r.ok):
					n += 1
				else:
					why = str(r.motivo)
			_out(ins, "convertidos", ctx, float(n))
			_tr(ctx, ins, {"convertidos": n}, null if n > 0 else (why if not why.is_empty() else "nenhum alvo"))
		"selecao.mais_proximo":
			_out(ins, "saida", ctx, _closest(_entities(_a(ins, "conjunto", ctx)), _vec(_a(ins, "ponto", ctx), me.center())))
		# --- operações
		"op.criar_massa": _op_criar_massa(ins, ctx)
		"op.defesa":
			var dom := str(_p(ins, "dominio", ctx))
			var val := str(_p(ins, "valor", ctx))
			var d := {
				"dominio": {"todos": true} if dom == "todos" else {dom: val},
				"efeito": str(_p(ins, "efeito", ctx)), "fator": _num(_a(ins, "fator", ctx), 0.5),
				"recurso": str(_p(ins, "recurso", ctx)), "absoluto": _truthy(_p(ins, "absoluto", ctx)),
				"restante": _num(_a(ins, "duracao", ctx), 5.0),
				"fonte": "%s/%s" % [ctx.power.def.get("id", "?"), str(ins.get("no", "?"))],
				"nome": str(_p(ins, "nome", ctx)) if not str(_p(ins, "nome", ctx)).is_empty() else str(ctx.power.def.get("nome", "defesa")),
			}
			var to := str(_p(ins, "para", ctx))
			if not to.is_empty():
				d["para"] = to
			var ch := _num(_p(ins, "chance", ctx), 1.0)
			if ch < 1.0:
				d["condicao"] = {"chance": clampf(ch, 0.0, 1.0)}
			var n := 0
			for t in _entities(_a(ins, "alvos", ctx)):
				# Mesma fonte não empilha: renova.
				var arr: Array = t.memory.get("defesas_temp", [])
				var keep: Array = []
				for x in arr:
					if str(x.get("fonte", "")) != d.fonte:
						keep.append(x)
				keep.append(d.duplicate(true))
				t.memory["defesas_temp"] = keep
				n += 1
			_out(ins, "aplicados", ctx, float(n))
			_tr(ctx, ins, {"defesa": "%s %s:%s" % [d.efeito, dom, val], "aplicados": n}, null if n > 0 else "nenhum alvo")
		"op.aplicar_estado":
			var st := str(_p(ins, "estado", ctx))
			var n := 0
			for t in _entities(_a(ins, "alvos", ctx)):
				if w.status.apply(t, st, _num(_a(ins, "duracao", ctx), 3.0), _num(_a(ins, "intensidade", ctx), 1.0), me, int(_num(_p(ins, "pilhas", ctx), 1.0))):
					n += 1
			_out(ins, "aplicados", ctx, float(n))
			_tr(ctx, ins, {"estado": st, "aplicados": n}, null if n > 0 else "nenhum alvo afetado")
		"op.remover_estado":
			for t in _entities(_a(ins, "alvos", ctx)):
				w.status.remove(t, str(_p(ins, "estado", ctx)))
		"op.curar":
			var total := 0.0
			for t in _entities(_a(ins, "alvos", ctx)):
				total += w.combat.heal(t, _num(_a(ins, "quantidade", ctx)), me, "poder:%s/%s" % [ctx.power.def.get("nome", "?"), ctx.verb_id])
			_out(ins, "total", ctx, total)
			_tr(ctx, ins, {"curado": total}, null)
		"op.consertar":
			# Etapa 8 (MT-06): poder de reparo. Vale para o que os alvos carregam e para itens soltos.
			var fixed := 0
			for t in _entities(_a(ins, "alvos", ctx)):
				var own: ItemInstance = w.items.of_entity(t) if t.memory.has("item_uid") else null
				var list: Array = [own] if own != null else w.items.carried_by(t)
				for it in list:
					if it != null and w.items.material_repair(it, me.nome):
						fixed += 1
			_out(ins, "consertados", ctx, float(fixed))
			_tr(ctx, ins, {"consertados": fixed}, null if fixed > 0 else "nada para consertar")
		"op.reagir_material":
			# Etapa 8 (MT-07): o poder mira o material, não o corpo.
			var hit := 0
			var g := str(_p(ins, "gatilho", ctx))
			var mats: Array = Array(str(_p(ins, "materiais", ctx)).split(",", false)).map(func(x: String) -> String: return x.strip_edges())
			if mats.is_empty():
				mats = ["*"]
			var power := _num(_a(ins, "intensidade", ctx), 200.0)
			for t in _entities(_a(ins, "alvos", ctx)):
				var own2: ItemInstance = w.items.of_entity(t) if t.memory.has("item_uid") else null
				var list2: Array = [own2] if own2 != null else w.items.carried_by(t)
				for it2 in list2:
					if it2 != null and (own2 != null or it2.estado in ["mao", "equipado"]) and not w.items.material_react(it2, g, power, {"materiais": mats}).is_empty():
						hit += 1
			_out(ins, "afetados", ctx, float(hit))
			_tr(ctx, ins, {"afetados": hit, "gatilho": g}, null if hit > 0 else "nenhum item desse material")
		"op.drenar":
			var total := 0.0
			for t in _entities(_a(ins, "alvos", ctx)):
				total += w.combat.damage(t, _num(_a(ins, "quantidade", ctx)), me, "dreno", "poder:%s/%s" % [ctx.power.def.get("nome", "?"), ctx.verb_id])
			var back := w.combat.heal(me, total * clampf(_num(_p(ins, "fracao", ctx), 0.6), 0.0, 1.0), me, "dreno")
			_out(ins, "total", ctx, total)
			_tr(ctx, ins, {"drenado": total, "curado": back}, null)
		"op.criar_campo":
			var dir := Vector3.DOWN
			match str(_p(ins, "direcao", ctx)):
				"cima": dir = Vector3.UP
				"frente": dir = Vector3(me.aim_dir.x, 0, me.aim_dir.z).normalized()
			var id := w.effects.create_field(me, ctx.power, _vec(_a(ins, "posicao", ctx), me.center()), _num(_a(ins, "raio", ctx), 5.0),
				_num(_a(ins, "forca", ctx), 20.0), _num(_a(ins, "duracao", ctx), 4.0),
				{"modo": str(_p(ins, "modo", ctx)), "filtro": str(_p(ins, "filtro", ctx)), "afeta_massas": bool(_p(ins, "afeta_massas", ctx)),
				 "seguir": str(_p(ins, "seguir", ctx)), "escala_tempo": _num(_p(ins, "escala_tempo", ctx), 0.35), "direcao": dir,
				 "estado": str(_p(ins, "estado", ctx))})
			_out(ins, "campo", ctx, float(id))
			_tr(ctx, ins, {"modo": str(_p(ins, "modo", ctx))}, null)
		"op.desfazer_campos":
			_out(ins, "desfeitos", ctx, float(w.effects.remove_fields_of(me)))
		"op.investida":
			w.effects.start_charge(me, _vec(_a(ins, "direcao", ctx), me.aim_dir), _num(_a(ins, "velocidade", ctx), 30.0),
				_num(_a(ins, "distancia", ctx), 10.0), _num(_a(ins, "dano", ctx), 30.0), _num(_p(ins, "empurrao", ctx), 12.0))
			_tr(ctx, ins, {"velocidade": _num(_a(ins, "velocidade", ctx), 30.0)}, null)
		"op.teleportar":
			var to := _vec(_a(ins, "posicao", ctx), me.position)
			var from := me.center()
			var hit := w.raycast(from, (to - from).normalized(), from.distance_to(to), me)
			var dest: Vector3 = hit.pos if hit.entidade == null else (hit.pos as Vector3)
			dest = from.lerp(dest, maxf(0.0, 1.0 - 0.8 / maxf(from.distance_to(dest), 0.8)))
			w.bus.fx.emit("teleporte", me.center(), 1.0, ctx.power.color(), {"dono": me.uid})
			me.position = Vector3(dest.x, maxf(w.ground_at(dest.x, dest.z), dest.y - me.height * 0.55), dest.z)
			me.velocity = Vector3.ZERO
			if me.body != null and is_instance_valid(me.body):
				(me.body as Node3D).global_position = me.position
			w.bus.fx.emit("teleporte", me.center(), 1.0, ctx.power.color(), {"dono": me.uid})
			_out(ins, "ok", ctx, true)
		"op.agarrar":
			var mmax := _num(_p(ins, "massa_max", ctx), 8.0)
			var cands := []
			for t in _entities(_a(ins, "alvos", ctx)):
				var mass := t.props.num("massa", 1.0) if t.props.has("massa") else 1.0
				if t != me and t.held_by_uid == 0 and mass <= mmax and t.state != "morto":
					cands.append(t)
			var t := _closest(cands, me.aim_point)
			if t == null:
				_out(ins, "agarrado", ctx, null)
				_tr(ctx, ins, {}, "nada que possa ser segurado (massa máx. %.1f)" % mmax)
				return
			w.effects.grab(me, t, _num(_a(ins, "distancia", ctx), 3.0))
			_out(ins, "agarrado", ctx, t)
			_tr(ctx, ins, {"alvo": t.nome}, null)
		"op.arremessar":
			var aim_pt: Variant = me.aim_point if bool(_p(ins, "ao_ponto_mirado", ctx)) else null
			var n := w.effects.throw_held(me, _vec(_a(ins, "direcao", ctx), me.aim_dir), _num(_a(ins, "velocidade", ctx), 25.0), _num(_p(ins, "dano_por_impacto", ctx), 0.8), aim_pt)
			_out(ins, "arremessados", ctx, float(n))
			_tr(ctx, ins, {"arremessados": n}, null if n > 0 else "nada sendo segurado")
		"op.invocar": _op_invocar(ins, ctx)
		"op.dispensar":
			var n := 0
			for t in _entities(_a(ins, "alvos", ctx)):
				if t.summoner_uid == me.uid:
					w.effects.dismiss(t, bool(_p(ins, "explodir", ctx)), _num(_p(ins, "potencia", ctx), 60.0))
					n += 1
			_out(ins, "dispensados", ctx, float(n))
			_tr(ctx, ins, {"dispensados": n}, null if n > 0 else "nenhuma invocação")
		"op.transformar":
			var form := str(_p(ins, "forma", ctx))
			var forms: Dictionary = ctx.power.def.get("formas_corpo", {})
			if me.form == form or not forms.has(form):
				_out(ins, "ok", ctx, false)
				_tr(ctx, ins, {}, "forma '%s' não existe ou já ativa" % form)
				return
			if not me.form.is_empty():
				w.revert_form(me)
			_out(ins, "ok", ctx, w.transform_entity(me, form, forms[form], _num(_a(ins, "duracao", ctx), -1.0)))
			_tr(ctx, ins, {"forma": form}, null)
		"op.reverter_forma":
			_out(ins, "ok", ctx, w.revert_form(me))
		"op.copiar_poder":
			var t := _entity(_a(ins, "alvo", ctx), ctx)
			if t == me:
				_out(ins, "ok", ctx, false)
				_tr(ctx, ins, {}, "sem alvo para copiar")
				return
			var pi := w.copy_power(me, t, _num(_a(ins, "duracao", ctx), 20.0))
			_out(ins, "ok", ctx, pi != null)
			_tr(ctx, ins, {"de": t.nome}, null if pi != null else "poder não copiável (sem poder, proibido ou já é cópia)")
		"op.trocar_poder":
			w.switch_power(me, str(_p(ins, "modo", ctx)))
		"op.abrir_portal":
			var pos := _vec(_a(ins, "posicao", ctx), me.socket("frente"))
			var normal := me.center() - pos
			normal.y = 0.0
			if normal.length() < 0.5:
				normal = -me.facing
			var paired := w.effects.open_portal(me, pos, normal, _num(_p(ins, "raio", ctx), 1.3), _num(_a(ins, "duracao", ctx), 10.0))
			_out(ins, "par", ctx, paired)
			_tr(ctx, ins, {"par": paired}, null)
		"op.fechar_portais":
			_out(ins, "fechados", ctx, float(w.effects.close_portals_of(me)))
		"op.voltar_no_tempo":
			var ok := w.effects.rewind(me, _num(_a(ins, "segundos", ctx), 3.0))
			_out(ins, "ok", ctx, ok)
			_tr(ctx, ins, {}, null if ok else "sem histórico (o poder precisa de 'historico_s')")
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
		"op.feixe":
			var bp := {"fluxo": _num(_a(ins, "fluxo", ctx), 40.0), "alcance": _num(_a(ins, "alcance", ctx), 30.0),
				"largura": _num(_a(ins, "largura", ctx), 0.35), "duracao": _num(_a(ins, "duracao", ctx), 0.15),
				"dano": _num(_p(ins, "dano", ctx), 1.0), "empurrao": _num(_p(ins, "empurrao", ctx), 0.0),
				"tipo_dano": str(_p(ins, "tipo_dano", ctx)), "socket": str(_p(ins, "socket", ctx))}
			var dv: Variant = _a(ins, "direcao", ctx)
			if dv != null:
				bp.direcao = _vec(dv, me.aim_dir)
			var bm := w.beams.sustain(ctx.power, me, ctx.verb_id, bp)
			_out(ins, "ponto", ctx, bm.end)
			_out(ins, "atingido", ctx, w.find(bm.hit_uid) if bm.hit_uid != 0 else null)
			_out(ins, "em_confronto", ctx, bm.clash != null)
			_tr(ctx, ins, {"fluxo": bm.flux, "confronto": bm.clash != null}, null)
		"op.parar_feixe":
			var bs: Array[PowerBeam] = []
			var who: Variant = _a(ins, "alvos", ctx)
			if who == null:
				bs = w.beams.beams_of(ctx.power)
			else:
				var owners := _entities(who)
				for bm in w.beams.list:
					if bm.alive and bm.owner in owners:
						bs.append(bm)
			for bm in bs:
				w.beams.stop(bm, "soltou")
			_out(ins, "parados", ctx, float(bs.size()))
			_tr(ctx, ins, {"parados": bs.size()}, null)
		"op.comportamento_projetil":
			var ms := _masses(_a(ins, "massas", ctx))
			var tgt: Variant = _a(ins, "alvo", ctx)
			var n := 0
			for m in ms:
				if m.removed:
					continue
				var bh := m.behavior
				bh.ricochetes = int(_num(_p(ins, "ricochetes", ctx)))
				bh.perda = clampf(_num(_p(ins, "perda", ctx), 0.15), 0.0, 0.95)
				bh.gravidade = _num(_p(ins, "gravidade", ctx))
				bh.retornar_apos = _num(_p(ins, "retornar_apos", ctx))
				bh.restituicao = clampf(_num(_p(ins, "restituicao", ctx), 0.8), 0.0, 1.0)
				bh.erase("voltando")
				if _truthy(_p(ins, "perseguir", ctx)) and tgt is EntityState:
					bh.perseguir = (tgt as EntityState).uid
					bh.taxa = _num(_p(ins, "taxa", ctx), 4.0)
				n += 1
			_out(ins, "afetadas", ctx, float(n))
			_tr(ctx, ins, {"afetadas": n}, null if n > 0 else "nenhuma massa")
		"op.dividir":
			var out := w.split_masses(_masses(_a(ins, "massas", ctx)), int(_num(_a(ins, "quantidade", ctx), 3.0)),
				_num(_a(ins, "angulo", ctx), 40.0), _num(_a(ins, "raio", ctx), 1.5), str(_p(ins, "modo", ctx)))
			_out(ins, "saida", ctx, out)
			_tr(ctx, ins, {"pedacos": out.size()}, null if not out.is_empty() else "nada para dividir")
		"op.orbitar":
			var c: Variant = _a(ins, "centro", ctx)
			var center: EntityState = c if c is EntityState else me
			var n := w.orbit_masses(_masses(_a(ins, "massas", ctx)), center, _num(_a(ins, "raio", ctx), 1.8),
				_num(_a(ins, "velocidade", ctx), 6.0), _num(_a(ins, "duracao", ctx), 8.0), _num(_p(ins, "altura", ctx), 1.1), ctx.verb_id)
			_out(ins, "afetadas", ctx, float(n))
			_tr(ctx, ins, {"orbitando": n, "centro": center.nome}, null if n > 0 else "nenhuma massa")
		"op.alterar_massa":
			var n := 0
			var spd := _num(_a(ins, "velocidade", ctx), 0.0)
			for m in _masses(_a(ins, "massas", ctx)):
				if m.removed:
					continue
				for k in ["elemento", "natureza"]:
					var v := str(_p(ins, k, ctx))
					if not v.is_empty():
						m.override[k] = v
				var fm := str(_p(ins, "forma", ctx))
				if not fm.is_empty():
					w.reshape_mass(m, fm)
				if spd > 0.0 and m.velocity.length_squared() > 0.0001:
					m.velocity = m.velocity.normalized() * spd
				n += 1
				w.bus.fx.emit("moldar", m.position, m.radius(), m.color, {"massa": m.uid})
			_out(ins, "afetadas", ctx, float(n))
			_tr(ctx, ins, {"afetadas": n}, null if n > 0 else "nenhuma massa")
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
				total += w.combat.damage_from_power(t, q, me, ctx.power.def, str(_p(ins, "tipo_dano", ctx)), "poder:%s/%s" % [ctx.power.def.get("nome", "?"), ctx.verb_id])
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


func _closest(list: Array, point: Vector3) -> EntityState:
	var best: EntityState = null
	var bd := INF
	for x in list:
		if x is EntityState:
			var d := (x as EntityState).center().distance_to(point)
			if d < bd:
				bd = d
				best = x
	return best


func _op_invocar(ins: Dictionary, ctx: PowerContext) -> void:
	var me := ctx.caster
	var w := ctx.world
	var spec: Variant = _p(ins, "entidade", ctx)
	var d: Dictionary = {}
	if typeof(spec) == TYPE_STRING and str(spec) == "@conjurador":
		# Duplicação: cópia de quem usa (forma atual), sem o poder que copia — nada de cópias de cópias.
		d = me.def.duplicate(true)
		var keep := []
		for pid in d.get("poderes", []):
			if str(pid) != str(ctx.power.def.get("id", "")):
				keep.append(pid)
		d.poderes = keep
		d.id = ""
		d.nome = "%s (cópia)" % me.nome
		d.canon = "gerado"
		d.tags = (d.get("tags", []) as Array).duplicate() + ["duplicata"]
	elif typeof(spec) == TYPE_DICTIONARY:
		d = spec
	elif typeof(spec) == TYPE_STRING and not str(spec).is_empty():
		d = w.registry.get_def(str(spec))
		if d.is_empty():
			d = ctx.power.def.get("invocacoes", {}).get(str(spec), {})
	if d.is_empty():
		_out(ins, "invocados", ctx, [])
		_tr(ctx, ins, {}, "entidade a invocar não encontrada")
		return
	var cap := int(_num(_p(ins, "max_ativas", ctx), 3.0))
	# O limite vale por tipo de invocação (guerreiros não impedem a torre).
	var active := 0
	for s0 in w.effects.summons_of(me):
		if s0.def_id == str(d.get("id", "")) or (s0.def_id.is_empty() and s0.nome == str(d.get("nome", ""))):
			active += 1
	var want := mini(int(_num(_a(ins, "quantidade", ctx), 1.0)), cap - active)
	var out := []
	var center := _vec(_a(ins, "posicao", ctx), me.socket("frente"))
	for i in maxi(0, want):
		var a := TAU * i / maxf(1.0, want) + w.clock.time
		var px := center.x + cos(a) * 1.4 * float(i > 0)
		var pz := center.z + sin(a) * 1.4 * float(i > 0)
		var pos := Vector3(px, w.ground_at(px, pz), pz)
		var s := w.spawn(d, pos, me.team, "ia")
		if s == null:
			continue
		s.summoner_uid = me.uid
		s.summon_timer = _num(_a(ins, "duracao", ctx), 15.0)
		var frac := clampf(_num(_p(ins, "fracao_integridade", ctx), 1.0), 0.01, 1.0)
		if frac < 1.0:
			var ik := w.combat.integrity_key()
			if s.props.has(ik):
				s.props.set_base(ik, s.props.max_value(ik) * frac)
		s.facing = me.facing
		w.bus.fx.emit("invocar", s.center(), s.height, ctx.power.color(), {"dono": me.uid})
		out.append(s)
	_out(ins, "invocados", ctx, out)
	_tr(ctx, ins, {"invocados": out.size(), "ativos": active + out.size()}, null if not out.is_empty() else "limite de invocações (%d)" % cap)


func _op_criar_massa(ins: Dictionary, ctx: PowerContext) -> void:
	var me := ctx.caster
	var w := ctx.world
	var key := str(_p(ins, "fonte_chave", ctx))
	var src_props := me.props
	if key.is_empty():
		key = ctx.power.reserve_key()
		src_props = ctx.power.reserve_props(me)
	var want := maxf(0.0, _num(_a(ins, "quantidade", ctx), 10.0))
	var minimum := _num(_p(ins, "minimo", ctx), 1.0)
	var avail := src_props.num(key) if src_props.has(key) else 0.0
	var take := minf(want, avail)
	if take < minimum or take <= 0.0:
		_out(ins, "massa", ctx, null)
		_out(ins, "criado", ctx, 0.0)
		_tr(ctx, ins, {"pedido": want, "disponivel": avail}, "energia insuficiente em '%s'" % key)
		w.bus.fx.emit("falha", me.socket("mao_d"), 1.0, ctx.power.color(), {"dono": me.uid, "motivo": "sem energia"})
		return
	src_props.add_base(key, -take)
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
	var from_reserve := ek_from.is_empty()
	if from_reserve:
		ek_from = ctx.power.reserve_key()
	var ek_to := str(_p(ins, "chave_para", ctx))
	var e_from := _entity(_a(ins, "entidade_de", ctx), ctx)
	# Reserva do próprio poder (pode estar no item que o concede, não no portador).
	var from_props: PropertySet = ctx.power.reserve_props(me) if from_reserve and e_from == me else (e_from.props if e_from != null else null)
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
		if from_props == null or not from_props.has(ek_from):
			_out(ins, "movido", ctx, 0.0)
			_tr(ctx, ins, {}, "origem: propriedade '%s' não existe" % ek_from)
			return
		avail = maxf(0.0, from_props.num(ek_from))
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
		from_props.add_base(ek_from, -amount)
	match to_kind:
		"massa": (m_to as EnergyMass).amount += amount
		"propriedade": e_to.props.add_base(ek_to, amount)
	_out(ins, "movido", ctx, amount)
	_tr(ctx, ins, {"movido": amount}, null)
