class_name ItemSystem
extends RefCounted
## Itens — Etapa A (cap. 32): objetos com definição reutilizável (tipo "item") e existência
## individual (ItemInstance, id único, estado ÚNICO). Este é o único lugar que muda onde um
## item está; toda mudança é transacional (valida tudo antes de alterar qualquer coisa).
##
## No mundo, o item usa um corpo físico comum (entidade "objeto", como a rocha) que COMPARTILHA
## o PropertySet da instância: dano no chão é dano no item, e pegar/soltar não copia nada.
## Efeitos de consumo reutilizam as ações do EventDirector (nenhum motor de efeitos paralelo).
## Etapa B acrescenta equipado/recipiente/armazenado; os estados já são previstos aqui.

const STATES := ["mundo", "mao", "inventario", "equipado", "recipiente", "armazenado", "vinculado", "transito", "destruido", "consumido"]
const HANDS := ["mao_d", "mao_e"]

signal changed(it: ItemInstance, from_state: String, to_state: String)

var w: SimWorld
var items: Dictionary = {}          # uid -> ItemInstance
var _disposing := false


func _init(world: SimWorld) -> void:
	w = world
	w.bus.defeated.connect(_on_defeated)
	w.entity_removed.connect(_on_entity_removed)


# ------------------------------------------------------------------ criação

## Corpo físico do item: entidade objeto comum (mesma física, colisão, telecinese, arremesso, dano).
static func body_def(d: Dictionary) -> Dictionary:
	var tags: Array = ["objeto", "item", "solto"]
	for t in d.get("categorias", []):
		tags.append("cat:" + str(t))
	for t in d.get("tags", []):
		tags.append(str(t))
	return {"id": "", "tipo": "entidade", "nome": str(d.get("nome", "Item")), "tags": tags, "preset_propriedades": "objeto",
		"universo": str(d.get("universo", "base:universo.exemplos")), "corpo": d.get("corpo", {"forma": "item", "altura": 0.3, "largura": 0.3}),
		"propriedades": d.get("propriedades", {}), "poderes": [], "derrota": {"politica": "morrer"}}


func create(def_or_id: Variant, pos: Vector3, uid: String = "") -> ItemInstance:
	var d: Dictionary = def_or_id if typeof(def_or_id) == TYPE_DICTIONARY else (w.registry.get_def(str(def_or_id)) if w.registry != null else {})
	if d.is_empty() or str(d.get("tipo", "item")) != "item":
		return null
	var it := ItemInstance.new()
	it.uid = uid if not uid.is_empty() else "it_" + ForjaUUID.v4()
	it.def_id = str(d.get("id", ""))
	it.def = d
	it.created_at = w.clock.time
	items[it.uid] = it
	_spawn_body(it, pos, Vector3.ZERO)
	it.props = it.entidade.props
	it.estado = "mundo"
	it.log_event(w.clock.time, "criado", "")
	changed.emit(it, "", "mundo")
	return it


func _spawn_body(it: ItemInstance, pos: Vector3, vel: Vector3) -> void:
	var e := w.spawn(body_def(it.def), pos, -1, "nenhum")
	if it.props != null and it.props.keys().size() > 0:
		e.props = it.props            # o MESMO objeto: nada é copiado
	e.memory["item_uid"] = it.uid
	e.velocity = vel
	e.facing = Vector3.FORWARD
	it.entidade = e


func get_item(uid: String) -> ItemInstance:
	return items.get(uid)


func of_entity(e: EntityState) -> ItemInstance:
	if e == null or not e.memory.has("item_uid"):
		return null
	return items.get(str(e.memory.item_uid))


func carried_by(actor: EntityState) -> Array[ItemInstance]:
	var out: Array[ItemInstance] = []
	for uid in items:
		var it: ItemInstance = items[uid]
		if it.portador == actor and it.estado in ["mao", "inventario", "equipado"]:
			out.append(it)
	return out


func in_hand(actor: EntityState, hand: String = "") -> ItemInstance:
	for it in carried_by(actor):
		if it.estado == "mao" and (hand.is_empty() or it.mao == hand):
			return it
	return null


## Item no mundo mais próximo do alcance do personagem (para "pegar").
func nearest_reachable(actor: EntityState) -> ItemInstance:
	var best: ItemInstance = null
	var bd := INF
	for uid in items:
		var it: ItemInstance = items[uid]
		if it.estado != "mundo" or it.entidade == null:
			continue
		var d := it.entidade.position.distance_to(actor.position)
		if d <= reach(actor, it) and d < bd:
			bd = d
			best = it
	return best


# ------------------------------------------------------------------ regras de posse

static func reach(actor: EntityState, it: ItemInstance) -> float:
	return actor.radius + 1.6 + (it.entidade.radius if it.entidade != null else 0.3)


## Carga máxima: propriedade "carga_max" se existir; senão, pela força (superforça carrega muito).
static func carry_limit(actor: EntityState) -> float:
	if actor.props.has("carga_max"):
		return actor.props.num("carga_max")
	return maxf(3.0, actor.props.num("forca", 20.0) * 0.25)


func carried_mass(actor: EntityState) -> float:
	var m := 0.0
	for it in carried_by(actor):
		m += it.mass()
	return m


func _free_hand(actor: EntityState, prefer: String) -> String:
	var order: Array = [prefer] if prefer in HANDS else []
	for h in HANDS:
		if not h in order:
			order.append(h)
	for h in order:
		if in_hand(actor, str(h)) == null:
			return str(h)
	return ""


# ------------------------------------------------------------------ transições (transacionais)

## Pegar: do mundo para uma mão livre (ou para o inventário se as mãos estiverem ocupadas).
## Devolve "" ou o motivo — e se recusar, NADA mudou.
func pick_up(actor: EntityState, it: ItemInstance, hand: String = "") -> String:
	if actor == null or it == null:
		return "nada para pegar"
	if not actor.is_active():
		return "%s não pode agir agora" % actor.nome
	if it.estado != "mundo" or it.entidade == null:
		return "%s não está no chão" % it.nome()
	if it.entidade.state == "morto":
		return "%s está destruído" % it.nome()
	if actor.position.distance_to(it.entidade.position) > reach(actor, it):
		return "%s está longe demais" % it.nome()
	if carried_mass(actor) + it.mass() > carry_limit(actor):
		return "%s é pesado demais para %s (%.1f de %.1f)" % [it.nome(), actor.nome, carried_mass(actor) + it.mass(), carry_limit(actor)]
	var slot := _free_hand(actor, hand)
	var to := "mao" if not slot.is_empty() else "inventario"
	# Tudo validado: agora muda.
	var body := it.entidade
	it.entidade = null
	w.remove_entity(body)
	it.estado = to
	it.mao = slot
	it.portador = actor
	if it.dono_def.is_empty():
		it.dono_def = actor.def_id
	it.log_event(w.clock.time, "pego", actor.nome)
	w.bus.record("item", actor.nome, "%s pegou %s" % [actor.nome, it.nome()], {"item": it.uid})
	changed.emit(it, "mundo", to)
	return ""


func drop(actor: EntityState, it: ItemInstance, pos: Variant = null) -> String:
	var err := _check_carried(actor, it)
	if not err.is_empty():
		return err
	var p: Vector3 = pos if pos is Vector3 else actor.position + Vector3(actor.facing.x, 0, actor.facing.z).normalized() * (actor.radius + 0.7)
	var from := it.estado
	_release(it)
	_spawn_body(it, Vector3(p.x, maxf(w.ground_y, p.y), p.z), Vector3.ZERO)
	it.estado = "mundo"
	it.log_event(w.clock.time, "solto", actor.nome)
	w.bus.record("item", actor.nome, "%s soltou %s" % [actor.nome, it.nome()], {"item": it.uid})
	changed.emit(it, from, "mundo")
	return ""


## Arremessar: o corpo usa o mesmo arremesso da telecinese (dano por massa × velocidade no impacto).
func throw(actor: EntityState, it: ItemInstance, dir: Vector3, speed: float = -1.0) -> String:
	var err := _check_carried(actor, it)
	if not err.is_empty():
		return err
	var from := it.estado
	var spd := speed if speed > 0.0 else clampf(actor.props.num("forca", 20.0) * 0.6, 8.0, 45.0) / sqrt(maxf(0.2, it.mass()))
	var start := actor.socket("mao_d") + dir.normalized() * (actor.radius + 0.4)
	_release(it)
	_spawn_body(it, Vector3(start.x, start.y - 0.2, start.z), dir.normalized() * spd)
	var e := it.entidade
	e.on_ground = false
	e.thrown = {"por": actor.uid, "coef": float(it.def.get("dano_arremesso", 0.8)), "t": 2.0, "hit": {}}
	e.memory["vel_anterior"] = e.velocity.length()
	it.estado = "mundo"
	it.log_event(w.clock.time, "arremessado", actor.nome)
	w.bus.record("item", actor.nome, "%s arremessou %s" % [actor.nome, it.nome()], {"item": it.uid})
	changed.emit(it, from, "mundo")
	return ""


## Consumir: aplica "ao_consumir" (mesmas ações dos acontecimentos, no papel "portador").
func consume(actor: EntityState, it: ItemInstance) -> String:
	var err := _check_carried(actor, it)
	if not err.is_empty():
		return err
	var effects: Array = it.def.get("ao_consumir", [])
	if effects.is_empty():
		return "%s não pode ser consumido" % it.nome()
	var from := it.estado
	var inst := {"id": "item:" + it.uid, "nome": it.nome(), "papeis": {"portador": [actor]}, "def": {}, "vars": {}, "centro": actor.center(), "t": 0.0}
	for a in effects:
		w.events.act(inst, a)
	_release(it)
	it.estado = "consumido"
	it.log_event(w.clock.time, "consumido", actor.nome)
	w.bus.record("item", actor.nome, "%s consumiu %s" % [actor.nome, it.nome()], {"item": it.uid})
	changed.emit(it, from, "consumido")
	return ""


## Entregar a outro personagem (transação: se o outro não puder carregar, nada muda).
func give(actor: EntityState, it: ItemInstance, to_actor: EntityState) -> String:
	var err := _check_carried(actor, it)
	if not err.is_empty():
		return err
	if to_actor == null or not to_actor.is_active():
		return "ninguém para receber"
	if actor.position.distance_to(to_actor.position) > actor.radius + to_actor.radius + 2.0:
		return "%s está longe" % to_actor.nome
	if carried_mass(to_actor) + it.mass() > carry_limit(to_actor):
		return "%s não aguenta carregar %s" % [to_actor.nome, it.nome()]
	var from := it.estado
	var slot := _free_hand(to_actor, "")
	it.portador = to_actor
	it.mao = slot
	it.estado = "mao" if not slot.is_empty() else "inventario"
	it.log_event(w.clock.time, "entregue", "%s → %s" % [actor.nome, to_actor.nome])
	w.bus.record("item", actor.nome, "%s entregou %s a %s" % [actor.nome, it.nome(), to_actor.nome], {"item": it.uid})
	changed.emit(it, from, it.estado)
	return ""


func stow(actor: EntityState, it: ItemInstance) -> String:
	var err := _check_carried(actor, it)
	if not err.is_empty():
		return err
	if it.estado == "inventario":
		return ""
	var from := it.estado
	it.estado = "inventario"
	it.mao = ""
	changed.emit(it, from, "inventario")
	return ""


func _check_carried(actor: EntityState, it: ItemInstance) -> String:
	if it == null:
		return "nenhum item"
	if it.portador != actor or not it.estado in ["mao", "inventario", "equipado"]:
		return "%s não está com %s" % [it.nome(), actor.nome if actor != null else "?"]
	return ""


func _release(it: ItemInstance) -> void:
	it.portador = null
	it.mao = ""


func _on_defeated(t: EntityState, src: EntityState) -> void:
	var it := of_entity(t)
	if it == null or it.estado != "mundo":
		return
	it.estado = "destruido"
	it.log_event(w.clock.time, "destruido", src.nome if src != null else "")
	w.bus.record("item", "FORJA", "%s foi destruído" % it.nome(), {"item": it.uid})
	changed.emit(it, "mundo", "destruido")


## Quem sai de cena (invocação dispensada, partida) deixa cair o que carregava.
func _on_entity_removed(e: EntityState) -> void:
	if _disposing:
		return
	var it := of_entity(e)
	if it != null and it.entidade == e and it.estado == "mundo":
		it.entidade = null
		if it.estado == "mundo":
			it.estado = "destruido" if e.state == "morto" else "transito"
	for c in carried_by(e):
		var from := c.estado
		var pos := e.position
		_release(c)
		_spawn_body(c, pos + Vector3(0.4, 0, 0.4), Vector3.ZERO)
		c.estado = "mundo"
		c.log_event(w.clock.time, "caiu", e.nome)
		changed.emit(c, from, "mundo")


# ------------------------------------------------------------------ consistência

## Invariantes: um item em um lugar só; mãos sem duplicata; corpo ↔ instância coerentes.
func check_invariants() -> PackedStringArray:
	var p := PackedStringArray()
	var hands := {}
	var bodies := {}
	for uid in items:
		var it: ItemInstance = items[uid]
		if not it.estado in STATES:
			p.append("%s: estado inválido '%s'" % [uid, it.estado])
		match it.estado:
			"mundo":
				if it.entidade == null or not it.entidade in w.entities:
					p.append("%s: no mundo sem corpo" % uid)
				elif str(it.entidade.memory.get("item_uid", "")) != uid:
					p.append("%s: corpo aponta para outro item" % uid)
				if it.portador != null:
					p.append("%s: no mundo e com portador ao mesmo tempo" % uid)
				if it.entidade != null:
					bodies[it.entidade.uid] = true
			"mao", "inventario", "equipado":
				if it.portador == null:
					p.append("%s: carregado sem portador" % uid)
				if it.entidade != null:
					p.append("%s: carregado e com corpo no mundo ao mesmo tempo" % uid)
				if it.estado == "mao":
					var k := "%d|%s" % [it.portador.uid if it.portador else 0, it.mao]
					if hands.has(k):
						p.append("%s: mão já ocupada por %s" % [uid, hands[k]])
					hands[k] = uid
			"destruido", "consumido":
				if it.portador != null:
					p.append("%s: %s mas ainda com portador" % [uid, it.estado])
	for e in w.entities:
		if e.memory.has("item_uid") and not bodies.has(e.uid) and e.state != "morto":
			p.append("corpo de item órfão: %s" % e.nome)
	return p


# ------------------------------------------------------------------ persistência

func to_dict() -> Array:
	var out := []
	for uid in items:
		var it: ItemInstance = items[uid]
		var d := {"uid": it.uid, "def_id": it.def_id, "estado": it.estado, "mao": it.mao, "dono": it.dono_def,
			"portador": it.portador.uid if it.portador != null else 0, "props": it.props.to_dict() if it.props != null else {},
			"historia": it.historia.duplicate(true), "criado": it.created_at}
		if it.def_id.is_empty() or w.registry == null or not w.registry.has(it.def_id):
			d.def = it.def
		if it.entidade != null:
			var e := it.entidade
			d.pos = [e.position.x, e.position.y, e.position.z]
			d.vel = [e.velocity.x, e.velocity.y, e.velocity.z]
		out.append(d)
	return out


## uid_map: uid de entidade no save -> EntityState recriada (portadores).
func from_dict(list: Array, uid_map: Dictionary) -> PackedStringArray:
	var problems := PackedStringArray()
	clear()
	for d in list:
		var def: Dictionary = d.get("def", {})
		if def.is_empty() and w.registry != null:
			def = w.registry.get_def(str(d.get("def_id", "")))
		if def.is_empty():
			problems.append("item sem definição: %s" % d.get("def_id", "?"))
			continue
		var it := ItemInstance.new()
		it.uid = str(d.uid)
		it.def_id = str(d.get("def_id", ""))
		it.def = def
		it.estado = str(d.get("estado", "mundo"))
		it.mao = str(d.get("mao", ""))
		it.dono_def = str(d.get("dono", ""))
		it.historia = d.get("historia", []).duplicate(true)
		it.created_at = float(d.get("criado", 0.0))
		items[it.uid] = it
		if it.estado == "mundo":
			_spawn_body(it, SimWorld._v(d.get("pos", [0, 0, 0])), SimWorld._v(d.get("vel", [0, 0, 0])))
			it.props = it.entidade.props
			it.props.from_dict(d.get("props", {}))
		else:
			var tmp := w.spawn(body_def(def), Vector3(0, -1000, 0), -1, "nenhum")
			it.props = tmp.props
			_disposing = true
			w.remove_entity(tmp)
			_disposing = false
			it.props.from_dict(d.get("props", {}))
			if it.estado in ["mao", "inventario", "equipado"]:
				var who: EntityState = uid_map.get(int(d.get("portador", 0)))
				if who == null:
					problems.append("%s: portador sumiu; item volta ao chão" % it.nome())
					_spawn_body(it, Vector3.ZERO, Vector3.ZERO)
					it.entidade.props = it.props
					it.estado = "mundo"
					it.mao = ""
				else:
					it.portador = who
	return problems


func clear() -> void:
	_disposing = true
	for uid in items:
		var it: ItemInstance = items[uid]
		if it.entidade != null and it.entidade in w.entities:
			w.remove_entity(it.entidade)
		it.entidade = null
		it.portador = null
	items.clear()
	_disposing = false
