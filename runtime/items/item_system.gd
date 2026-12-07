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
	# Bolsa "dimensional": o que está guardado nela não pesa (só o que está nas mãos e no corpo).
	var dimensional := str(bag_rules(actor).get("modo", "")) == "dimensional"
	for it in carried_by(actor):
		if dimensional and it.estado == "inventario":
			continue
		m += total_mass(it)
	return m


## Massa do item com tudo que está dentro dele (recipientes).
func total_mass(it: ItemInstance, depth: int = 0) -> float:
	var m := it.mass()
	if depth > 16:
		return m
	for c in contents(it):
		m += total_mass(c, depth + 1)
	return m


func contents(container: ItemInstance) -> Array[ItemInstance]:
	var out: Array[ItemInstance] = []
	for uid in items:
		var it: ItemInstance = items[uid]
		if it.estado == "recipiente" and it.dentro == container.uid:
			out.append(it)
	return out


## Onde o item está no espaço agora (no chão, com quem carrega ou dentro de um recipiente).
func world_position(it: ItemInstance, depth: int = 0) -> Variant:
	if it.entidade != null and it.estado == "mundo":
		return it.entidade.position
	if it.portador != null:
		return it.portador.position
	if it.estado == "recipiente" and depth < 16:
		var c: ItemInstance = items.get(it.dentro)
		return world_position(c, depth + 1) if c != null else null
	return null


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
	if carried_mass(actor) + total_mass(it) > carry_limit(actor):
		return "%s é pesado demais para %s (%.1f de %.1f)" % [it.nome(), actor.nome, carried_mass(actor) + total_mass(it), carry_limit(actor)]
	var slot := _free_hand(actor, hand)
	var to := "mao" if not slot.is_empty() else "inventario"
	if to == "inventario":
		var bag_err := bag_check(actor, it)
		if not bag_err.is_empty():
			return "mãos ocupadas e " + bag_err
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
	if carried_mass(to_actor) + total_mass(it) > carry_limit(to_actor):
		return "%s não aguenta carregar %s" % [to_actor.nome, it.nome()]
	var from := it.estado
	var slot := _free_hand(to_actor, "")
	if slot.is_empty():
		var bag_err := bag_check(to_actor, it)
		if not bag_err.is_empty():
			return "%s: %s" % [to_actor.nome, bag_err]
	_release(it)
	it.portador = to_actor
	it.mao = slot
	it.estado = "mao" if not slot.is_empty() else "inventario"
	it.log_event(w.clock.time, "entregue", "%s → %s" % [actor.nome, to_actor.nome])
	w.bus.record("item", actor.nome, "%s entregou %s a %s" % [actor.nome, it.nome(), to_actor.nome], {"item": it.uid})
	changed.emit(it, from, it.estado)
	return ""


## Da bolsa (ou do corpo) para uma mão livre.
func hold(actor: EntityState, it: ItemInstance, hand: String = "") -> String:
	var err := _check_carried(actor, it)
	if not err.is_empty():
		return err
	if it.estado == "mao":
		return ""
	var slot := _free_hand(actor, hand)
	if slot.is_empty():
		return "as duas mãos estão ocupadas"
	var from := it.estado
	if from == "equipado":
		actor.props.remove_modifiers_from("item:" + it.uid)
		it.regioes = []
	it.estado = "mao"
	it.mao = slot
	changed.emit(it, from, "mao")
	return ""


## Recipientes que o personagem pode usar agora: os que carrega e os do chão ao alcance.
func containers_for(actor: EntityState) -> Array[ItemInstance]:
	var out: Array[ItemInstance] = []
	for uid in items:
		var it: ItemInstance = items[uid]
		if not it.def.has("recipiente") or it.estado in ["destruido", "consumido", "recipiente"]:
			continue
		if it.portador == actor:
			out.append(it)
		elif it.estado == "mundo" and it.entidade != null and actor.position.distance_to(it.entidade.position) <= reach(actor, it):
			out.append(it)
	return out


func stow(actor: EntityState, it: ItemInstance) -> String:
	var err := _check_carried(actor, it)
	if not err.is_empty():
		return err
	if it.estado == "inventario":
		return ""
	var bag_err := bag_check(actor, it)
	if not bag_err.is_empty():
		return bag_err
	var from := it.estado
	if from == "equipado":
		actor.props.remove_modifiers_from("item:" + it.uid)
		it.regioes = []
	it.estado = "inventario"
	it.mao = ""
	changed.emit(it, from, "inventario")
	return ""


# ------------------------------------------------------------------ Etapa B: inventário configurável

const DEFAULT_REGIONS := ["cabeca", "tronco", "bracos", "maos", "pernas", "pes", "costas", "cintura", "pescoco", "dedos"]


## Regras de inventário: definição da entidade > regra do universo > padrão (10 espaços).
## modos: espacos | peso | volume | dimensional | ilimitado | nenhum. Mochilas equipadas somam.
func bag_rules(actor: EntityState) -> Dictionary:
	var r: Dictionary = actor.def.get("inventario", w.rules.get("inventario_padrao", {"modo": "espacos", "espacos": 10}))
	var out := r.duplicate()
	for it in carried_by(actor):
		if it.estado == "equipado" and it.def.has("recipiente"):
			var c: Dictionary = it.def.recipiente
			out.espacos = int(out.get("espacos", 0)) + int(c.get("espacos", 0))
			out.peso_max = float(out.get("peso_max", 0.0)) + float(c.get("peso_max", 0.0))
			out.volume_max = float(out.get("volume_max", 0.0)) + float(c.get("volume_max", 0.0))
	return out


static func volume_of(it: ItemInstance) -> float:
	if it.props != null and it.props.has("volume"):
		return it.props.num("volume")
	var c: Dictionary = it.def.get("corpo", {})
	return float(c.get("altura", 0.3)) * float(c.get("largura", 0.3)) * float(c.get("largura", 0.3))


func bag_items(actor: EntityState) -> Array[ItemInstance]:
	var out: Array[ItemInstance] = []
	for it in carried_by(actor):
		if it.estado == "inventario":
			out.append(it)
	return out


## "" se cabe na bolsa; senão o motivo.
func bag_check(actor: EntityState, it: ItemInstance) -> String:
	var r := bag_rules(actor)
	var bag := bag_items(actor)
	match str(r.get("modo", "espacos")):
		"nenhum":
			return "%s não tem onde guardar (só carrega nas mãos)" % actor.nome
		"ilimitado":
			return ""
		"espacos", "dimensional":
			if bag.size() + 1 > int(r.get("espacos", 10)):
				return "sem espaço na bolsa (%d de %d)" % [bag.size(), int(r.get("espacos", 10))]
		"peso":
			var m := 0.0
			for b in bag:
				m += total_mass(b)
			if m + total_mass(it) > float(r.get("peso_max", 20.0)):
				return "bolsa pesada demais (%.1f + %.1f de %.1f)" % [m, total_mass(it), float(r.get("peso_max", 20.0))]
		"volume":
			var v := 0.0
			for b in bag:
				v += volume_of(b)
			if v + volume_of(it) > float(r.get("volume_max", 0.1)):
				return "não cabe na bolsa (volume)"
	return ""


# ------------------------------------------------------------------ Etapa B: equipamentos por região

## Regiões do corpo: "anatomia.regioes" da definição (qualquer corpo, não só humanoide) ou o padrão
## humanoide. Objetos sem anatomia não equipam nada.
func regions_of(actor: EntityState) -> Array:
	var an: Dictionary = actor.def.get("anatomia", {})
	if an.has("regioes"):
		return an.regioes
	if "objeto" in actor.tags:
		return []
	return DEFAULT_REGIONS


func equipped(actor: EntityState) -> Array[ItemInstance]:
	var out: Array[ItemInstance] = []
	for it in carried_by(actor):
		if it.estado == "equipado":
			out.append(it)
	return out


## Equipa um item que o personagem carrega. Modificadores entram com fonte "item:<uid>" —
## equipar e tirar mil vezes não acumula nada.
func equip(actor: EntityState, it: ItemInstance) -> String:
	var err := _check_carried(actor, it)
	if not err.is_empty():
		return err
	var spec: Dictionary = it.def.get("equipavel", {})
	if spec.is_empty():
		return "%s não é equipável" % it.nome()
	if it.estado == "equipado":
		return ""
	var need: Array = spec.get("regioes", [])
	var have := regions_of(actor)
	for r in need:
		if not r in have:
			return "%s não tem %s para usar %s" % [actor.nome, r, it.nome()]
	for other in equipped(actor):
		for r in need:
			if r in other.regioes:
				return "%s já ocupa %s" % [other.nome(), r]
	var cond: Dictionary = spec.get("condicao", {})
	if not cond.is_empty() and not w.combat.condition_ok(actor, cond):
		return "%s não pode usar %s (%s)" % [actor.nome, it.nome(), w.combat.describe_condition(cond)]
	var from := it.estado
	actor.props.remove_modifiers_from("item:" + it.uid)
	for m in spec.get("modificadores", []):
		if actor.props.has(str(m.get("chave", ""))):
			actor.props.add_modifier({"chave": str(m.chave), "op": str(m.get("op", "somar")), "valor": float(m.get("valor", 0.0)), "fonte": "item:" + it.uid})
	it.estado = "equipado"
	it.mao = ""
	it.regioes = need.duplicate()
	it.log_event(w.clock.time, "equipado", actor.nome)
	w.bus.record("item", actor.nome, "%s equipou %s" % [actor.nome, it.nome()], {"item": it.uid})
	changed.emit(it, from, "equipado")
	return ""


func unequip(actor: EntityState, it: ItemInstance) -> String:
	if it == null or it.portador != actor or it.estado != "equipado":
		return "%s não está equipado" % (it.nome() if it != null else "item")
	actor.props.remove_modifiers_from("item:" + it.uid)
	it.regioes = []
	var slot := _free_hand(actor, "")
	it.estado = "mao" if not slot.is_empty() else "inventario"
	it.mao = slot
	it.log_event(w.clock.time, "desequipado", actor.nome)
	changed.emit(it, "equipado", it.estado)
	return ""


# ------------------------------------------------------------------ Etapa B: recipientes

## Guarda um item carregado num recipiente (carregado ou ao alcance). Sem ciclos, sem guardar em si.
func store(actor: EntityState, it: ItemInstance, container: ItemInstance) -> String:
	var err := _check_carried(actor, it)
	if not err.is_empty():
		return err
	if container == null or not container.def.has("recipiente"):
		return "isso não é um recipiente"
	if container == it:
		return "%s não cabe dentro de si mesmo" % it.nome()
	var cur := container
	var depth := 0
	while cur != null and cur.estado == "recipiente" and depth < 32:
		if cur.dentro == it.uid:
			return "%s está dentro de %s: guardar criaria um ciclo" % [container.nome(), it.nome()]
		cur = items.get(cur.dentro)
		depth += 1
	if container.estado in ["destruido", "consumido"]:
		return "%s não existe mais" % container.nome()
	var pos: Variant = world_position(container)
	if container.portador != actor and (pos == null or actor.position.distance_to(pos) > reach(actor, container)):
		return "%s está longe" % container.nome()
	var spec: Dictionary = container.def.recipiente
	var inside := contents(container)
	if spec.has("espacos") and inside.size() + 1 > int(spec.espacos):
		return "%s está cheio (%d de %d)" % [container.nome(), inside.size(), int(spec.espacos)]
	if spec.has("peso_max"):
		var m := 0.0
		for c in inside:
			m += total_mass(c)
		if m + total_mass(it) > float(spec.peso_max):
			return "%s não aguenta mais peso" % container.nome()
	var from := it.estado
	_release(it)
	it.estado = "recipiente"
	it.dentro = container.uid
	it.log_event(w.clock.time, "guardado", container.nome())
	w.bus.record("item", actor.nome, "%s guardou %s em %s" % [actor.nome, it.nome(), container.nome()], {"item": it.uid})
	changed.emit(it, from, "recipiente")
	return ""


func retrieve(actor: EntityState, it: ItemInstance) -> String:
	if it == null or it.estado != "recipiente":
		return "nada para retirar"
	var container: ItemInstance = items.get(it.dentro)
	var pos: Variant = world_position(container) if container != null else null
	if container != null and container.portador != actor and (pos == null or actor.position.distance_to(pos) > reach(actor, container)):
		return "%s está longe" % container.nome()
	if carried_mass(actor) + total_mass(it) > carry_limit(actor) and (container == null or container.portador != actor):
		return "%s é pesado demais" % it.nome()
	var slot := _free_hand(actor, "")
	if slot.is_empty():
		var bag_err := bag_check(actor, it)
		if not bag_err.is_empty():
			return bag_err
	it.estado = "mao" if not slot.is_empty() else "inventario"
	it.mao = slot
	it.dentro = ""
	it.portador = actor
	it.log_event(w.clock.time, "retirado", actor.nome)
	changed.emit(it, "recipiente", it.estado)
	return ""


## Recipiente destruído: o conteúdo cai no lugar onde ele estava.
func _spill(container: ItemInstance, at: Vector3) -> void:
	for c in contents(container):
		c.dentro = ""
		_spawn_body(c, at + Vector3(randf_range(-0.6, 0.6), 0.2, randf_range(-0.6, 0.6)), Vector3.ZERO)
		c.estado = "mundo"
		c.log_event(w.clock.time, "derramado", container.nome())
		changed.emit(c, "recipiente", "mundo")


## Item com uma etiqueta: está a menos de r de pos? Vale no chão, carregado, equipado ou num recipiente.
func tag_near(tag: String, pos: Vector3, r: float, exclude: EntityState = null) -> bool:
	for uid in items:
		var it: ItemInstance = items[uid]
		if it.estado in ["destruido", "consumido"] or not tag in it.def.get("tags", []):
			continue
		var p: Variant = world_position(it)
		if p != null and (p as Vector3).distance_to(pos) <= r:
			return true
	return false


func _check_carried(actor: EntityState, it: ItemInstance) -> String:
	if it == null:
		return "nenhum item"
	if it.portador != actor or not it.estado in ["mao", "inventario", "equipado"]:
		return "%s não está com %s" % [it.nome(), actor.nome if actor != null else "?"]
	return ""


func _release(it: ItemInstance) -> void:
	if it.estado == "equipado" and it.portador != null:
		it.portador.props.remove_modifiers_from("item:" + it.uid)
	it.portador = null
	it.mao = ""
	it.regioes = []


func _on_defeated(t: EntityState, src: EntityState) -> void:
	var it := of_entity(t)
	if it == null or it.estado != "mundo":
		return
	it.estado = "destruido"
	it.log_event(w.clock.time, "destruido", src.nome if src != null else "")
	w.bus.record("item", "FORJA", "%s foi destruído" % it.nome(), {"item": it.uid})
	changed.emit(it, "mundo", "destruido")
	_spill(it, t.position)


## Item carregado que quebra (arma gasta, escudo partido): sai da mão, solta o conteúdo, fica destruído.
func break_item(it: ItemInstance, cause: String) -> void:
	if it.estado in ["destruido", "consumido"]:
		return
	var from := it.estado
	var pos: Variant = world_position(it)
	if it.entidade != null and it.entidade in w.entities:
		var body := it.entidade
		it.entidade = null
		w.remove_entity(body)
	var who := it.portador
	_release(it)
	it.estado = "destruido"
	it.dentro = ""
	it.log_event(w.clock.time, "quebrou", cause)
	w.bus.record("item", who.nome if who else "FORJA", "%s quebrou" % it.nome(), {"item": it.uid})
	w.bus.fx.emit("impacto", (pos as Vector3) + Vector3.UP if pos != null else Vector3.ZERO, 1.2, Color(0.9, 0.85, 0.7), {})
	changed.emit(it, from, "destruido")
	if pos != null:
		_spill(it, pos)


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
			"recipiente":
				var c: ItemInstance = items.get(it.dentro)
				if c == null or c.estado in ["destruido", "consumido"]:
					p.append("%s: dentro de recipiente inexistente" % uid)
				if it.portador != null or it.entidade != null:
					p.append("%s: dentro de recipiente e também carregado/no chão" % uid)
				var cur: ItemInstance = c
				var depth := 0
				while cur != null and cur.estado == "recipiente" and depth < 40:
					if cur.uid == uid:
						p.append("%s: ciclo de recipientes" % uid)
						break
					cur = items.get(cur.dentro)
					depth += 1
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
			"historia": it.historia.duplicate(true), "criado": it.created_at, "regioes": it.regioes.duplicate(), "dentro": it.dentro}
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
		it.regioes = d.get("regioes", []).duplicate()
		it.dentro = str(d.get("dentro", ""))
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
					if it.estado == "equipado":
						# Os modificadores vieram no snapshot do portador; reaplicar garante a fonte certa sem duplicar.
						var spec: Dictionary = it.def.get("equipavel", {})
						who.props.remove_modifiers_from("item:" + it.uid)
						for m in spec.get("modificadores", []):
							if who.props.has(str(m.get("chave", ""))):
								who.props.add_modifier({"chave": str(m.chave), "op": str(m.get("op", "somar")), "valor": float(m.get("valor", 0.0)), "fonte": "item:" + it.uid})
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
