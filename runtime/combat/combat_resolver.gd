class_name CombatResolver
extends RefCounted
## Resolvedor CENTRAL de contato, força, dano, resistência, impulso e derrota.
## Nenhum outro sistema altera integridade diretamente. As chaves vêm do RuleSet do universo.

const STRIKE_TIME := 0.36
const STRIKE_ACTIVE := 0.11
const COMBO_MULT := [1.0, 1.15, 1.6]

var world: SimWorld


var _agg: Dictionary = {}

func _init(w: SimWorld) -> void:
	world = w


func rule(path: String, default: Variant) -> Variant:
	var cur: Variant = world.rules
	for part in path.split("."):
		if typeof(cur) != TYPE_DICTIONARY or not cur.has(part):
			return default
		cur = cur[part]
	return cur


func integrity_key() -> String:
	return str(rule("propriedade_integridade", "integridade"))


var last_defense: Dictionary = {}       # último diagnóstico de defesa (para o criador e os testes)


## Dano de um poder: as informações do poder (natureza, elemento, etiquetas, absoluto) viajam com
## o dano, e `componentes_dano` ({"fogo": 0.6, "impacto": 0.4}) divide o golpe por domínio.
func damage_from_power(t: EntityState, amount: float, src: EntityState, pdef: Dictionary, tipo: String, cause: String) -> float:
	var flags := {"natureza": str(pdef.get("natureza", "")), "elemento": str(pdef.get("elemento", "")), "etiquetas": pdef.get("tags", []),
		"poder": str(pdef.get("id", "")), "absoluto": bool(pdef.get("absoluto", false))}
	if pdef.get("material", null) is Dictionary and not (pdef.material as Dictionary).is_empty():
		flags["material"] = pdef.material          # poder que mira materiais (Etapa 8, MT-07)
	var parts: Dictionary = pdef.get("componentes_dano", {})
	if parts.is_empty() or not tipo.is_empty() and tipo != str(pdef.get("tipo_dano", tipo)):
		return damage(t, amount, src, tipo if not tipo.is_empty() else str(pdef.get("tipo_dano", "energia")), cause, 0.0, flags)
	var total_w := 0.0
	for k in parts:
		total_w += maxf(float(parts[k]), 0.0)
	var dealt := 0.0
	for k in parts:
		var share := maxf(float(parts[k]), 0.0) / maxf(total_w, 0.0001)
		dealt += damage(t, amount * share, src, str(k), cause, 0.0, flags)
	return dealt


func resist_key() -> String:
	return str(rule("propriedade_resistencia", "resistencia"))


## penetration (0–1): fração da resistência ignorada (ex.: estados como queimando).
func damage(t: EntityState, amount: float, src: EntityState, tipo: String, cause: String, penetration: float = 0.0, flags: Dictionary = {}) -> float:
	if t == null or amount <= 0.0 or t.state == "morto":
		return 0.0
	if "crianca" in t.tags:
		return 0.0                       # crianças nunca são alvo de combate (FG-03): nenhum dano entra
	if t.memory.get("modo_criador", false) == true:
		return 0.0                       # quem está no modo criador não leva dano (FM-01)
	var ik := integrity_key()
	if not t.props.has(ik):
		return 0.0
	# Defesas por domínio (Anexo VII, §231): imune, resistir, vulnerável, absorver, converter,
	# inverter, refletir — só as do domínio deste dano; absolutos pela regra do universo.
	if not DefenseRules.of(t).is_empty():
		var info := {"tipo_dano": tipo, "natureza": str(flags.get("natureza", "")), "elemento": str(flags.get("elemento", "")),
			"etiquetas": flags.get("etiquetas", []), "poder": str(flags.get("poder", "")), "absoluto": bool(flags.get("absoluto", false))}
		var dr := DefenseRules.apply_to_damage(t, amount, info, src, world.rules, world.rng)
		if not (dr.motivos as Array).is_empty():
			last_defense = {"alvo": t.nome, "tipo": tipo, "motivos": dr.motivos, "indeterminado": dr.indeterminado, "t": world.clock.time}
			world.bus.record("defesa", t.nome, "%s: %s" % [t.nome, "; ".join(PackedStringArray(dr.motivos))], {"indeterminado": dr.indeterminado})
		if float(dr.cura) > 0.0:
			heal(t, float(dr.cura), src, "defesa:inverter")
		if float(dr.absorvido) > 0.0 and t.props.has(str(dr.get("recurso", "energia"))):
			t.props.add_base(str(dr.recurso), float(dr.absorvido))
		if float(dr.refletido) > 0.0 and src != null and src != t and not bool(flags.get("reflexo", false)):
			damage(src, float(dr.refletido), t, str(dr.tipo), "reflexo:" + cause, 0.0, {"reflexo": true})
		amount = float(dr.quantidade)
		tipo = str(dr.tipo)
		if amount <= 0.0:
			return 0.0
	if t.memory.has("material_corpo") and not bool(flags.get("absoluto", false)):
		amount *= Materials.structure_factor(t.memory.material_corpo, tipo)     # corpo de pedra, de metal, de cristal…
	var body_item: ItemInstance = world.items.of_entity(t) if world.items != null and t.memory.has("item_uid") else null
	# Materiais que reagem (Etapa 8): a armadura vestida, o próprio item (se o alvo é um item) e, se o
	# poder mira materiais, tudo o que o alvo carrega daquele material.
	if world.items != null and _materials_take(t, amount, tipo, cause, flags, body_item):
		return 0.0                          # poder que só afeta material: o corpo não sente
	if body_item != null:
		world.items.fire(body_item, "ao_receber_impacto", {"alvo": src, "quantidade": amount})
		if world.items.indestructible(body_item):
			return 0.0
	var resist := maxf(0.0, t.props.num(resist_key())) if t.props.has(resist_key()) else 0.0
	# Resistência por tipo ("resistencia_fogo"…): soma à geral só contra aquele tipo de dano.
	var typed := resist_key() + "_" + tipo
	if t.props.has(typed):
		resist += maxf(0.0, t.props.num(typed))
	resist *= 1.0 - clampf(penetration, 0.0, 1.0)
	var k := float(rule("dano.k_resistencia", 100.0))
	var dealt := amount * k / (k + resist)
	dealt = _shield_block(t, dealt, src, tipo)
	if t.memory.has("tita_partes"):
		dealt = _titan_part(t, dealt, src, cause)
	var applied := -t.props.add_base(ik, -dealt)
	t.hurt_timer = 0.22
	t.last_damage_time = world.clock.time
	if src != null:
		t.last_attacker_uid = src.uid
	world.bus.damaged.emit(t, applied, src, cause)
	var tick := cause.begins_with("estado:")
	if not tick or applied >= 5.0:
		world.bus.fx.emit("numero_dano", t.socket("cabeca") + Vector3.UP * 0.3, applied, Color.WHITE, {"alvo": t.uid, "tipo": tipo})
	if applied > 0.0:
		_log_amount("dano", src, t, applied, tipo, cause, tick)
	# Reações (evento "receber_dano" dos poderes); profundidade limitada evita laços dano→reação→dano.
	if applied > 0.0 and world._event_depth < world.vm.max_depth:
		world._event_depth += 1
		for p in t.powers.duplicate():
			p.fire_event("receber_dano", {"quantidade": applied, "fonte": src})
		world._event_depth -= 1
	check_defeat(t, src)
	world.bus.hit_resolved.emit(t, applied, src, tipo, cause, t.is_active())
	return applied


## Combate em partes (Etapa 7, TI-03): o titã tem partes com vida própria e pontos fracos. O golpe
## cai na parte mais próxima de onde quem ataca mira (ou de onde está, se é corpo a corpo): ponto
## fraco multiplica o dano; a casca, longe de qualquer parte, absorve quase tudo. Parte quebrada
## deixa de proteger e o titã cambaleia. `t.memory.tita_partes`: {id: vida que resta na parte}.
func _titan_part(t: EntityState, dealt: float, src: EntityState, cause: String) -> float:
	var spec: Dictionary = t.def.get("tita", {})
	var parts: Array = spec.get("partes", [])
	if parts.is_empty() or src == null or src == t:
		return dealt
	var state: Dictionary = t.memory.tita_partes
	var melee := cause in ["golpe", "mordida", "garra", "cauda", "investida", "punho", "pisao"]
	# Onde pegou. Corpo a corpo: a parte mais próxima que a pessoa ALCANÇA de onde está (do chão, uma
	# perna — que vai até o chão; voando na altura da cabeça, a cabeça). À distância: a parte que está
	# na LINHA do disparo (de quem atirou até onde bateu, seguindo adiante). Fora disso é a casca. (Antes exigia estar encostado no ponto da parte, que fica
	# dentro do corpo: do chão ninguém acertava parte nenhuma — revisão da Etapa 7, P-338.)
	var ref: Vector3 = src.center()
	if not melee:
		ref = src.memory.get("ultimo_impacto", src.aim_point)
		src.memory.erase("ultimo_impacto")
	var top := src.position.y + src.height + 1.7 * src.height / 1.8
	var from := src.center()
	var line := (ref - from).normalized() if ref.distance_to(from) > 0.1 else Vector3.ZERO
	var best := {}
	var best_d := 1.0e18
	for p in parts:
		var wp := titan_part_position(t, p)
		var pr := float(p.get("raio", 0.08)) * t.height * 1.6
		var dd := 0.0
		if melee:
			var bottom := t.position.y if float((p.get("pos", [0, 0.5, 0]) as Array)[1]) <= 0.3 else wp.y - pr
			if bottom > top or wp.y + pr < src.position.y - 1.0:
				continue                          # alta (ou baixa) demais para quem bate
			dd = wp.distance_to(ref)
		else:
			var v := wp - from
			var along := v.dot(line)
			dd = (v - line * along).length()
			if along < 0.0 or dd > pr + t.height * 0.04:
				continue                          # o disparo não passou por esta parte
		if dd < best_d:
			best_d = dd
			best = p
	if best.is_empty():
		return dealt * float(spec.get("casca", 0.35))
	var id := str(best.id)
	var left := float(state.get(id, 0.0))
	if left <= 0.0:
		return dealt                       # parte já quebrada: o golpe entra inteiro, sem bônus
	var mult := float(spec.get("fraco_mult", 3.0)) if bool(best.get("fraco", false)) else 1.0
	var out := dealt * mult
	state[id] = left - out
	if float(state[id]) <= 0.0:
		state[id] = 0.0
		t.stagger = maxf(t.stagger, 1.2)
		t.memory["tita_quebrou"] = (t.memory.get("tita_quebrou", []) as Array) + [id]
		world.bus.record("tita", t.nome, "%s: %s quebrou!" % [t.nome, str(best.get("rotulo", id))], {"parte": id, "por": src.nome})
		world.bus.fx.emit("golpe", t.position + Vector3.UP * float((best.get("pos", [0, 0.5, 0]) as Array)[1]) * t.height, 6.0, Color(1, 0.8, 0.4), {"dono": src.uid, "dano": out})
		world.bus.fx.emit("tremor", t.position, 1.0, Color.WHITE, {"dono": t.uid})
	return out


## Posição no mundo de uma parte do titã (para a mira, a IA e a apresentação).
static func titan_part_position(t: EntityState, p: Dictionary) -> Vector3:
	var f := Vector3(t.facing.x, 0.0, t.facing.z).normalized()
	if f.length_squared() < 0.01:
		f = Vector3.FORWARD
	var r := f.cross(Vector3.UP).normalized()
	var pos: Array = p.get("pos", [0, 0.5, 0])
	return t.position + (r * float(pos[0]) + Vector3.UP * float(pos[1]) + f * float(pos[2])) * t.height


## Escudo em qualquer mão bloqueia parte do dano que vem pela frente (golpes e projéteis com dono).
## O escudo absorve e se desgasta; quebrado, sai da mão.
## Os itens do alvo reagem ao que chegou. Devolve true quando o poder só afeta material (o dano ao
## corpo não acontece). Itens encantados e indestrutíveis não reagem.
func _materials_take(t: EntityState, amount: float, tipo: String, cause: String, flags: Dictionary, body_item: ItemInstance) -> bool:
	var spec: Dictionary = flags.get("material", {})
	var opts := {}
	if cause.begins_with("estado:"):
		opts["acumula"] = true              # fogo que dura: cada instante soma
	if spec.is_empty():
		if body_item != null:
			world.items.material_hit(body_item, tipo, amount, opts)
		elif not "objeto" in t.tags:
			for it in world.items.equipped(t):
				world.items.material_hit(it, tipo, amount, opts)
		return false
	# Poder que mira materiais: só o material alvo reage, com o gatilho que o poder diz.
	opts["materiais"] = spec.get("alvos", ["*"])
	opts["mult"] = float(spec.get("mult", 1.0))
	var g := str(spec.get("gatilho", ""))
	var list: Array = [body_item] if body_item != null else world.items.carried_by(t)
	for it2 in list:
		if it2 == null or (body_item == null and not it2.estado in ["equipado", "mao"]):
			continue
		if g.is_empty():
			world.items.material_hit(it2, tipo, amount, opts)
		else:
			world.items.material_react(it2, g, amount, opts)
	return bool(spec.get("so_material", false)) and not bool(flags.get("absoluto", false))


func _shield_block(t: EntityState, dealt: float, src: EntityState, tipo: String = "impacto") -> float:
	if world.items == null or src == null or src == t:
		return dealt
	for hand in ["mao_e", "mao_d"]:
		var sh := world.items.in_hand(t, hand)
		if sh == null or not sh.def.has("escudo"):
			continue
		var spec: Dictionary = sh.def.escudo
		var to := src.position - t.position
		to.y = 0.0
		if to.length() < 0.05:
			continue
		var cosang := cos(deg_to_rad(float(spec.get("angulo", 70.0))))
		if Vector3(t.facing.x, 0, t.facing.z).normalized().dot(to.normalized()) < cosang:
			continue
		# Escudo trincado ou amassado bloqueia menos (MT-04); sem marca, a conta de sempre.
		var absorbed := dealt * clampf(float(spec.get("absorcao", 0.6)), 0.0, 1.0) * Materials.factor(sh.props, "bloqueio")
		if not world.items.indestructible(sh):
			sh.props.add_base("integridade", -absorbed * float(spec.get("desgaste", 0.5)))
		world.items.material_hit(sh, tipo, absorbed)
		if sh.estado == "destruido":
			return dealt - absorbed            # partiu neste golpe: ainda segurou este
		world.bus.fx.emit("choque", t.socket(hand), 1.0, Color(0.85, 0.9, 1.0), {"dono": t.uid})
		world.items.fire(sh, "ao_bloquear", {"alvo": src, "quantidade": absorbed})
		if world.evolution != null:
			world.evolution.notify(t, "ao_bloquear", {"fonte": src, "quantidade": absorbed})
		if sh.props.num("integridade") <= 0.0:
			world.items.break_item(sh, "bloqueio")
		return dealt - absorbed
	return dealt


func heal(t: EntityState, amount: float, src: EntityState, cause: String) -> float:
	if t == null or amount <= 0.0 or t.state == "morto":
		return 0.0
	var ik := integrity_key()
	if not t.props.has(ik):
		return 0.0
	var applied := t.props.add_base(ik, amount)
	if applied > 0.0:
		var small := applied < 10.0
		if not small:
			world.bus.fx.emit("cura", t.center(), applied, Color(0.4, 1.0, 0.55), {"alvo": t.uid})
		_log_amount("cura", src if src != null else t, t, applied, "", cause, small)
	return applied


## Registro de dano/cura. Ticks pequenos (estados, regeneração contínua) viram UMA linha
## a cada 2 s por alvo e causa — o registro (limitado a 400 linhas) não se enche de migalhas.
func _log_amount(kind: String, src: EntityState, t: EntityState, applied: float, tipo: String, cause: String, quiet: bool) -> void:
	var who := src.nome if src != null else "?"
	if not quiet:
		_write_log(kind, who, t.nome, applied, tipo, cause, "")
		return
	var key := "%s|%d|%s|%s" % [kind, t.uid, who, cause]
	var a: Dictionary = _agg.get(key, {"valor": 0.0, "t0": world.clock.time})
	a.valor = float(a.valor) + applied
	_agg[key] = a
	if world.clock.time - float(a.t0) >= 2.0:
		_agg.erase(key)
		_write_log(kind, who, t.nome, float(a.valor), tipo, cause, " (contínuo)")


func _write_log(kind: String, who: String, target: String, value: float, tipo: String, cause: String, suffix: String) -> void:
	if kind == "dano":
		world.bus.record("dano", who, "%s causou %s de dano (%s) em %s%s" % [who, PropertySet.fmt(value), tipo, target, suffix], {"alvo": target, "valor": value, "causa": cause})
	else:
		world.bus.record("cura", who, "%s recuperou %s (%s)%s" % [target, PropertySet.fmt(value), cause, suffix], {"alvo": target, "valor": value})


## Impulso limitado por segurança física (regra narrativa "sem teto" não lança o corpo para fora do mundo).
func push(t: EntityState, v: Vector3) -> void:
	if t == null or t.state == "morto":
		return
	var mass := maxf(0.1, t.props.num("massa", 1.0)) if t.props.has("massa") else 1.0
	var dv := v / mass
	var cap := float(rule("impulso_max", 45.0))
	if dv.length() > cap:
		dv = dv.normalized() * cap
	t.velocity += dv
	t.on_ground = false if dv.y > 2.0 else t.on_ground
	t.stagger = maxf(t.stagger, clampf(dv.length() / 30.0, 0.0, 0.7))


func check_defeat(t: EntityState, src: EntityState) -> void:
	if not t.is_active():
		return
	var ik := integrity_key()
	if t.props.num(ik) > float(rule("derrota.limite", 0.0)):
		return
	var pol: Dictionary = t.def.get("derrota", {})
	var politica := str(pol.get("politica", "incapacitar"))
	if world._event_depth < world.vm.max_depth:
		world._event_depth += 1
		for p in t.powers.duplicate():
			p.fire_event("derrotado", {"fonte": src})
		world._event_depth -= 1
	if world.items != null and world._event_depth < world.vm.max_depth:
		world.items.bearer_falling(t, src)
	if t.props.num(ik) > float(rule("derrota.limite", 0.0)):
		return   # uma reação de derrota (ex.: cura de emergência, amuleto) evitou a queda
	world.bus.defeated.emit(t, src)
	var by := src.nome if src else "?"
	match politica:
		"morrer":
			t.state = "morto"
			world.bus.record("derrota", t.nome, "%s foi derrotado por %s" % [t.nome, by], {"alvo": t.nome, "politica": politica})
		_:
			t.state = "incapacitado"
			t.revive_timer = float(pol.get("segundos", 6.0))
			world.bus.record("derrota", t.nome, "%s foi incapacitado por %s" % [t.nome, by], {"alvo": t.nome, "politica": politica})
	for p in t.powers:
		p.cancel_channel()
		if p.held_mass != null:
			world.dissipate_mass(p.held_mass, 0.0)
	if t.held_by_uid != 0:
		world.effects.release(t)
	for h in world.effects.held_by(t):
		world.effects.release(h)
	t.charge = {}


## Condição genérica de retorno. Tipos: proximidade_tag, propriedade.
func condition_ok(t: EntityState, cond: Variant) -> bool:
	if typeof(cond) != TYPE_DICTIONARY or cond.is_empty():
		return true
	match str(cond.get("tipo", "")):
		"proximidade_tag":
			var tag := str(cond.get("tag", ""))
			var r := float(cond.get("raio", 5.0))
			for e in world.entities:
				if e != t and e.state != "morto" and tag in e.tags and e.position.distance_to(t.position) <= r:
					return true
			# Itens também contam onde quer que estejam: no chão, carregados, equipados, guardados.
			return world.items != null and world.items.tag_near(tag, t.position, r, t)
		"propriedade":
			var v := t.props.num(str(cond.get("chave", "")))
			var x := float(cond.get("valor", 0.0))
			match str(cond.get("op", ">")):
				">": return v > x
				"<": return v < x
				">=": return v >= x
				"<=": return v <= x
			return false
	return false


func describe_condition(cond: Variant) -> String:
	if typeof(cond) != TYPE_DICTIONARY or cond.is_empty():
		return ""
	match str(cond.get("tipo", "")):
		"proximidade_tag":
			return "precisa de '%s' a menos de %s m" % [cond.get("rotulo", cond.get("tag", "?")), cond.get("raio", 5.0)]
		"propriedade":
			return "precisa de %s %s %s" % [cond.get("chave"), cond.get("op"), cond.get("valor")]
	return "condição desconhecida"


func begin_strike(e: EntityState) -> void:
	if not e.is_active():
		return
	if e.strike_timer > 0.0:
		if e.strike_timer > STRIKE_TIME * 0.45:
			return
		e.strike_combo = (e.strike_combo + 1) % COMBO_MULT.size()
	else:
		e.strike_combo = 0
	e.strike_timer = STRIKE_TIME
	e.strike_hit_done = false


func tick_entity(e: EntityState, dt: float) -> void:
	e.hurt_timer = maxf(0.0, e.hurt_timer - dt)
	e.stagger = maxf(0.0, e.stagger - dt)
	if e.strike_timer > 0.0:
		e.strike_timer -= dt
		if not e.strike_hit_done and STRIKE_TIME - e.strike_timer >= STRIKE_ACTIVE:
			e.strike_hit_done = true
			resolve_strike(e)
		if e.strike_timer <= 0.0:
			e.strike_timer = 0.0
	if e.state == "incapacitado":
		e.revive_timer -= dt
		if e.revive_timer <= 0.0:
			var pol: Dictionary = e.def.get("derrota", {})
			if condition_ok(e, pol.get("condicao", {})):
				e.state = "ativo"
				var ik := integrity_key()
				e.props.set_base(ik, e.props.max_value(ik) * float(pol.get("restaurar", 0.5)))
				world.bus.revived.emit(e)
				world.bus.record("retorno", e.nome, "%s se levantou" % e.nome, {})
				world.bus.fx.emit("retorno", e.center(), 1.5, Color(1, 0.85, 0.6), {"dono": e.uid})
			else:
				e.revive_timer = 0.5


## Golpe físico: cone à frente; força vem da propriedade "forca" (modificável por revestimentos).
func resolve_strike(e: EntityState) -> void:
	var s := e.height / 1.8
	var reach := 1.7 * s
	var held := world.items.in_hand(e, "mao_d") if world.items != null else null
	if held != null and held.props.has("alcance"):
		reach += held.props.num("alcance")
	var f := Vector3(e.facing.x, 0, e.facing.z).normalized()
	# Golpe natural da anatomia (Etapa 7, CO-02): mordida, garra, cauda, investida — um por vez,
	# na ordem do combo. Quem tem arma na mão ou corpo humanoide usa o golpe comum.
	var nat := {}
	if not e.natural.is_empty() and held == null:
		# Quem joga escolhe pelo combo; a IA alterna os golpes do corpo, um depois do outro (antes
		# só saía o primeiro: lobo só mordia — revisão da Etapa 7, P-340 b).
		var ni := e.strike_combo
		if e.controller != "jogador":
			ni = int(e.memory.get("golpe_seq", 0))
			e.memory["golpe_seq"] = ni + 1
		nat = e.natural[ni % e.natural.size()]
		reach = e.radius + float(nat.get("alcance", 1.0)) * clampf(s, 0.7, 6.0)
		e.memory["ultimo_golpe"] = str(nat.get("id", ""))
		if nat.has("avanco") and e.on_ground:
			e.velocity += f * float(nat.avanco)
	# Arma entortada erra mais (MT-04). Sem sorteio: uma sequência fixa por arma decide quais golpes
	# saem tortos, na proporção do estado — a mesma luta dá sempre o mesmo resultado.
	if held != null and held.props != null:
		var miss := Materials.miss_chance(held.props)
		if miss > 0.0:
			var k := int(e.memory.get("golpes_arma", 0)) + 1
			e.memory["golpes_arma"] = k
			if fmod(float(k) * 0.6180339887, 1.0) < miss:
				world.bus.fx.emit("golpe_vazio", e.socket("frente"), 1.0, _strike_color(e), {"dono": e.uid, "errou": true})
				world.bus.record("item", e.nome, "%s errou o golpe: o material de %s está torto" % [e.nome, held.nome()], {"item": held.uid})
				return
	var sweep := bool(nat.get("varre", false))
	# Corpo grande bate em quem está no chão: o golpe sai da altura dos pés, não do centro lá em cima
	# (o punho de um titã passava 20 m acima de todo mundo).
	var origin := e.center() if not sweep and not e.is_big() else e.position + Vector3.UP * minf(e.height * 0.3, 1.2)
	var hit_any := false
	for t in world.select_sphere(origin + (f * reach * 0.5 if not sweep else Vector3.ZERO), reach if not sweep else reach + e.radius, "outros", e):
		var to: Vector3 = t.center() - e.center()
		to.y = 0.0
		if to.length() > reach + t.radius or (not sweep and to.length() > 0.3 and f.dot(to.normalized()) < 0.35):
			continue
		var force: float = e.props.num("forca", 10.0) * float(COMBO_MULT[e.strike_combo]) * float(nat.get("mult", 1.0))
		# Técnica marcial (aprendida treinando ou observando): até +50% no golpe.
		if e.props.has("tecnica"):
			force *= 1.0 + clampf(e.props.num("tecnica"), 0.0, 100.0) / 200.0
		var tipo := str(nat.get("tipo", "impacto"))
		var weapon := world.items.in_hand(e, "mao_d") if world.items != null else null
		if weapon != null and weapon.props.has("dano"):
			# A arma soma o próprio dano ao golpe (mesmo resolvedor, sem sistema paralelo).
			force += weapon.props.num("dano") * float(COMBO_MULT[e.strike_combo])
			tipo = str(weapon.def.get("tipo_dano", "corte"))
		var was_active: bool = t.is_active()
		var dealt := damage(t, force, e, tipo, str(nat.get("id", "golpe")) if not nat.is_empty() else "golpe")
		if weapon != null:
			world.items.fire(weapon, "ao_acertar", {"alvo": t, "quantidade": dealt})
			if was_active and not t.is_active():
				# quantidade = energia máxima de quem caiu (espadas que absorvem energia dos derrotados)
				world.items.fire(weapon, "ao_matar", {"alvo": t, "quantidade": t.props.num("energia_max") if t.props.has("energia_max") else 0.0})
			if weapon.estado != "destruido":
				# A pancada volta para a arma: quanto mais forte o golpe e mais duro o alvo, mais ela sofre.
				world.items.material_react(weapon, "impacto", force * (1.0 + (maxf(0.0, t.props.num(resist_key())) if t.props.has(resist_key()) else 0.0) / 100.0))
			if weapon.estado != "destruido" and weapon.props.has("dano") and not world.items.indestructible(weapon):
				weapon.props.add_base("integridade", -float(weapon.def.get("desgaste_por_golpe", 1.0)))
				if weapon.props.has("integridade") and weapon.props.num("integridade") <= 0.0:
					world.items.break_item(weapon, "desgaste")
		var dir := f if not sweep or to.length() < 0.2 else to.normalized()
		push(t, (dir + Vector3.UP * 0.25) * force * float(rule("impulso_golpe", 0.35)) * float(nat.get("impulso", 1.0)))
		world.bus.struck.emit(e, t, force)
		world.bus.fx.emit("golpe", t.center() - dir * t.radius, clampf(force / 60.0, 0.5, 3.0), _strike_color(e), {"dono": e.uid, "dano": dealt, "golpe": str(nat.get("id", ""))})
		world.clock.hitstop(clampf(0.03 + force / 2500.0, 0.03, 0.11) * float(rule("hitstop_mult", 1.0)))
		hit_any = true
	if nat.has("tremor"):
		world.bus.fx.emit("tremor", e.position, float(nat.tremor) * clampf(s / 3.0, 0.3, 4.0), _strike_color(e), {"dono": e.uid})
		if e.def.has("tita"):
			# O pisão de um titã derruba o que estiver em volta (a destruição de prédios é a de sempre:
			# quem mostra a cidade ouve "explosao" e aplica o estrago nas construções).
			world.bus.fx.emit("explosao", e.position + f * e.radius, e.radius * 0.8, _strike_color(e), {"dono": e.uid, "energia": e.props.num("forca", 100.0) * 12.0, "sem_dano": true})
	if not hit_any:
		world.bus.fx.emit("golpe_vazio", e.socket(str(nat.get("parte", "frente"))), 1.0, _strike_color(e), {"dono": e.uid})


func _strike_color(e: EntityState) -> Color:
	var p := e.power()
	return p.color() if p != null else Color(1, 0.9, 0.75)
