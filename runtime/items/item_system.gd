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

## Gatilhos de item (cap. 32, seção 06). Cada um executa ações dos acontecimentos (que podem
## acionar verbos de poderes) quando a condição — com E/OU/NÃO — for verdadeira.
const TRIGGERS := ["ao_criar", "ao_pegar", "ao_soltar", "ao_equipar", "ao_desequipar", "ao_usar", "ao_consumir",
	"ao_acertar", "ao_matar", "ao_receber_impacto", "ao_bloquear", "ao_quebrar", "ao_trocar_dono",
	"ao_portador_cair", "ao_aproximar", "ao_condicao", "intervalo"]
const GRANT_WHEN := ["mao", "equipado", "carregado"]

var w: SimWorld
var items: Dictionary = {}          # uid -> ItemInstance
var _disposing := false
var _powers: Dictionary = {}        # uid do item -> Array[PowerInstance] (estado do poder pertence ao exemplar)
var _trig: Dictionary = {}          # uid do item -> estado dos gatilhos {usos, ultimo, acc, dentro}
var _ground_t: Dictionary = {}      # uid -> segundos no chão (retorno ao dono)
var _reject_t: Dictionary = {}      # uid -> acumulador de rejeição
var _saved_powers: Dictionary = {}  # durante o carregamento
var _mat_cooling: Dictionary = {}   # uid -> true: itens com estado de material que passa com o tempo


func _init(world: SimWorld) -> void:
	w = world
	w.bus.defeated.connect(_on_defeated)
	w.entity_removed.connect(_on_entity_removed)
	changed.connect(_on_changed)


# ------------------------------------------------------------------ criação

## Corpo físico do item: entidade objeto comum (mesma física, colisão, telecinese, arremesso, dano).
static func body_def(d: Dictionary) -> Dictionary:
	var tags: Array = ["objeto", "item", "solto"]
	for t in d.get("categorias", []):
		tags.append("cat:" + str(t))
	for t in d.get("tags", []):
		tags.append(str(t))
	return {"id": "", "tipo": "entidade", "nome": str(d.get("nome", "Item")), "tags": tags, "preset_propriedades": "objeto", "treino": d.get("treino", {}),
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
	if not w._restoring:
		fire(it, "ao_criar")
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
	if not Species.has_hands(actor.anatomy):
		return ""                         # sem mãos: o que carregar vai na bolsa, nunca empunhado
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
	var refuse := _refusal(actor, it)
	if not refuse.is_empty():
		return refuse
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
	_spawn_body(it, Vector3(p.x, maxf(w.ground_at(p.x, p.z), p.y), p.z), Vector3.ZERO)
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
	if w.evolution != null:
		var cats: Array = it.def.get("categorias", [])
		w.evolution.notify(actor, "ao_consumir_item", {"categoria": str(cats[0]) if not cats.is_empty() else "", "item": it.def_id})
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
	var refuse := _refusal(to_actor, it)
	if not refuse.is_empty():
		return refuse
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
	var old_owner := it.dono_def
	it.dono_def = to_actor.def_id     # entregar transfere a propriedade (pegar de alguém não transfere)
	it.log_event(w.clock.time, "entregue", "%s → %s" % [actor.nome, to_actor.nome])
	w.bus.record("item", actor.nome, "%s entregou %s a %s" % [actor.nome, it.nome(), to_actor.nome], {"item": it.uid})
	changed.emit(it, from, it.estado)
	if old_owner != it.dono_def:
		fire(it, "ao_trocar_dono", {"alvo": actor})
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
		return "as duas mãos estão ocupadas" if Species.has_hands(actor.anatomy) else "%s não tem mãos para empunhar" % actor.nome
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
	# Etapa 7 (CO-04): cada anatomia tem os seus lugares de equipar (sela no dorso do quadrúpede;
	# quem não tem cabeça de gente não usa capacete).
	var by_anatomy: Variant = Species.regions(actor.anatomy)
	if by_anatomy != null:
		return by_anatomy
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
	_apply_equip_mods(actor, it)
	it.estado = "equipado"
	it.mao = ""
	it.regioes = need.duplicate()
	it.log_event(w.clock.time, "equipado", actor.nome)
	w.bus.record("item", actor.nome, "%s equipou %s" % [actor.nome, it.nome()], {"item": it.uid})
	changed.emit(it, from, "equipado")
	return ""


## Modificadores do item equipado, já contando o estado do material (Etapa 8, MT-04): armadura
## amassada defende menos e pesa no movimento. Sem marca nenhuma, é a conta de sempre.
func _apply_equip_mods(actor: EntityState, it: ItemInstance) -> void:
	var spec: Dictionary = it.def.get("equipavel", {})
	actor.props.remove_modifiers_from("item:" + it.uid)
	var fdef := Materials.factor(it.props, "defesa") if it.props != null else 1.0
	var fvel := Materials.factor(it.props, "velocidade") if it.props != null else 1.0
	var rk := w.combat.resist_key()
	for m in spec.get("modificadores", []):
		if actor.props.has(str(m.get("chave", ""))):
			var v := float(m.get("valor", 0.0))
			if fdef < 0.999 and str(m.get("op", "somar")) == "somar" and v > 0.0 and str(m.chave).begins_with(rk):
				v *= fdef
			actor.props.add_modifier({"chave": str(m.chave), "op": str(m.get("op", "somar")), "valor": v, "fonte": "item:" + it.uid})
	if fvel < 0.999 and actor.props.has("velocidade"):
		actor.props.add_modifier({"chave": "velocidade", "op": "multiplicar", "valor": fvel, "fonte": "item:" + it.uid, "id": "material_peso"})


# ------------------------------------------------------------------ materiais que reagem (Etapa 8)

signal material_changed(it: ItemInstance, changes: Array)


## Um gatilho (impacto, corte, calor, frio, vibracao, agua_tempo) bate no item: o material reage,
## o estado fica gravado nas propriedades dele e os efeitos passam a valer. Devolve o que mudou.
func material_react(it: ItemInstance, gatilho: String, intensidade: float, opts: Dictionary = {}) -> Array:
	if it == null or it.props == null or it.estado in ["destruido", "consumido"] or indestructible(it) or not Materials.reacts(it.def):
		return []
	var ch := Materials.react(w.registry, it.def, it.props, gatilho, intensidade, opts)
	if ch.is_empty():
		return ch
	_apply_material(it)
	_mat_cooling[it.uid] = true
	var pos: Variant = world_position(it)
	for c in ch:
		var spec: Dictionary = Materials.states().get(str(c.estado), {})
		# Avisa na primeira marca, ao passar da metade e ao quebrar (não a cada pancada).
		if float(c.antes) < 0.02 or (float(c.antes) < 0.5 and float(c.depois) >= 0.5) or bool(c.quebrou):
			var txt := str(spec.get("frase", "{item} mudou")).replace("{item}", it.nome())
			it.log_event(w.clock.time, str(spec.get("rotulo", c.estado)), it.portador.nome if it.portador != null else "")
			w.bus.record("item", it.portador.nome if it.portador != null else "FORJA", txt, {"item": it.uid, "material": str(c.material), "estado": str(c.estado), "nivel": float(c.depois)})
			if pos != null:
				w.bus.fx.emit("material", pos as Vector3, float(c.depois), Color(1, 1, 1), {"item": it.uid, "estado": str(c.estado), "visual": str(spec.get("visual", "")), "som": str(spec.get("som", "")),
					"familia": _sound_of(Materials.get_def(w.registry, str(c.material)))})
	material_changed.emit(it, ch)
	for c2 in ch:
		if bool(c2.quebrou):
			break_item(it, "material:" + str(c2.estado))
			it.log_event(w.clock.time, "destruido", "material:" + str(c2.estado))
			break
	return ch


## Que som o material faz ao ceder: o escolhido na Forja de Materiais, ou o da família.
static func _sound_of(mat: Dictionary) -> String:
	var s := str(mat.get("som", ""))
	return s if SoundProfiles.MATERIAL.has(s) else Materials.family(mat)


## Um dano de certo tipo chega ao item: dispara os gatilhos daquele tipo (regras: materiais.tipos_dano).
func material_hit(it: ItemInstance, tipo: String, amount: float, opts: Dictionary = {}) -> Array:
	var out := []
	if it == null or amount <= 0.0 or not Materials.reacts(it.def):
		return out
	for pair in Materials.triggers_of(tipo):
		out.append_array(material_react(it, str(pair[0]), amount * float(pair[1]), opts))
	return out


## Passa o estado do material para os números do item (e para quem o veste).
func _apply_material(it: ItemInstance) -> void:
	it.props.remove_modifiers_from("material")
	var fd := Materials.factor(it.props, "dano")
	if fd < 0.999 and it.props.has("dano"):
		it.props.add_modifier({"chave": "dano", "op": "multiplicar", "valor": fd, "fonte": "material"})
	var fi := Materials.factor(it.props, "integridade")
	if fi < 0.999 and it.props.has("integridade_max"):
		it.props.add_modifier({"chave": "integridade_max", "op": "multiplicar", "valor": fi, "fonte": "material"})
	if it.estado == "equipado" and it.portador != null:
		_apply_equip_mods(it.portador, it)


## Linhas da ficha do item sobre o material (MT-05): de que é feito, em que estado está, o que
## isso está custando e quem conserta.
func sheet_lines(it: ItemInstance) -> PackedStringArray:
	var out := Materials.describe(w.registry, it.def, it.props)
	var c := Materials.repair_cost(w.registry, it.def, it.props)
	if not c.is_empty():
		if str(c.oficio).is_empty():
			out.append("Sem conserto.")
		else:
			out.append("Conserto: %s, cerca de %d h (ou um poder de reparo)." % [str(c.oficio_rotulo), int(ceil(float(c.horas)))])
	return out


## Conserto (MT-06): devolve o item ao normal. Quem chama cuida do custo e do tempo.
func material_repair(it: ItemInstance, by: String = "") -> bool:
	if it == null or it.props == null or not Materials.damaged(it.props):
		return false
	Materials.repair(it.props)
	_apply_material(it)
	it.log_event(w.clock.time, "consertado", by)
	w.bus.record("item", by if not by.is_empty() else "FORJA", "%s foi consertado" % it.nome(), {"item": it.uid})
	var pos: Variant = world_position(it)
	if pos != null:
		w.bus.fx.emit("material", pos as Vector3, 0.0, Color(1, 1, 1), {"item": it.uid, "estado": "", "visual": "", "som": "conserto"})
	material_changed.emit(it, [])
	return true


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
	var refuse := _refusal(actor, it)
	if not refuse.is_empty():
		return refuse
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


# ------------------------------------------------------------------ Etapa C: usar, poderes de item, gatilhos, regras

## Usar (tecla U): dispara "ao_usar"; se o item for consumível, é consumido; se só concede poder,
## aciona o verbo ativo desse poder. Uma regra para jogador e IA.
func use(actor: EntityState, it: ItemInstance) -> String:
	var err := _check_carried(actor, it)
	if not err.is_empty():
		return err
	var used := false
	if has_trigger(it, "ao_usar"):
		used = fire(it, "ao_usar", {"alvo": actor}) > 0
		if not used and it.def.get("ao_consumir", []).is_empty():
			return "%s ainda não pode ser usado (recarga ou condição)" % it.nome()
	if not it.def.get("ao_consumir", []).is_empty():
		return consume(actor, it)
	if used:
		it.log_event(w.clock.time, "usado", actor.nome)
		return ""
	for pi in _powers.get(it.uid, []):
		if pi != null and pi.owner == actor and pi in actor.powers:
			pi.press_verb()
			pi.release()
			return ""
	return "%s não tem uso" % it.nome()


func has_trigger(it: ItemInstance, when: String) -> bool:
	for g in it.def.get("gatilhos", []):
		if str(g.get("quando", "")) == when:
			return true
	return false


## Executa os gatilhos "when" do item. Devolve quantos rodaram (condição, recarga e usos respeitados).
func fire(it: ItemInstance, when: String, extra: Dictionary = {}) -> int:
	var list: Array = it.def.get("gatilhos", [])
	if list.is_empty() or w._event_depth >= w.vm.max_depth:
		return 0
	var n := 0
	var st: Dictionary = _trig.get(it.uid, {})
	for i in list.size():
		var g: Dictionary = list[i]
		if str(g.get("quando", "")) != when:
			continue
		var key := str(i)
		var usos: Dictionary = st.get("usos", {})
		var ultimo: Dictionary = st.get("ultimo", {})
		if g.has("vezes") and int(usos.get(key, 0)) >= int(g.vezes):
			continue
		if g.has("recarga") and ultimo.has(key) and w.clock.time - float(ultimo[key]) < float(g.recarga):
			continue
		var inst := instance_for(it, extra)
		if g.has("condicao") and not w.events.eval(g.condicao, inst):
			continue
		w._event_depth += 1
		for a in g.get("acoes", []):
			w.events.act(inst, a)
		w._event_depth -= 1
		usos[key] = int(usos.get(key, 0)) + 1
		ultimo[key] = w.clock.time
		st.usos = usos
		st.ultimo = ultimo
		_trig[it.uid] = st
		if when != "intervalo":
			it.log_event(w.clock.time, "gatilho:" + when, "")
		n += 1
	return n


## Contexto de ações para um item: papéis portador, dono, alvo e corpo (quando no chão).
func instance_for(it: ItemInstance, extra: Dictionary = {}) -> Dictionary:
	var papeis := {}
	if it.portador != null:
		papeis.portador = [it.portador]
	var owner := owner_entity(it)
	if owner != null:
		papeis.dono = [owner]
	if extra.get("alvo") is EntityState:
		papeis.alvo = [extra.alvo]
	if it.entidade != null:
		papeis.corpo = [it.entidade]
	var pos: Variant = world_position(it)
	return {"id": "item:" + it.uid, "nome": it.nome(), "papeis": papeis, "def": {}, "vars": {},
		"centro": pos if pos != null else Vector3.ZERO, "t": w.clock.time, "item": it, "quantidade": float(extra.get("quantidade", 0.0))}


## O dono no mundo agora: a entidade ativa da definição dona (primeira encontrada).
func owner_entity(it: ItemInstance) -> EntityState:
	if it.dono_def.is_empty():
		return null
	for e in w.entities:
		if e.def_id == it.dono_def and e.state != "morto" and not e.memory.has("item_uid"):
			return e
	return null


func indestructible(it: ItemInstance) -> bool:
	return bool(it.def.get("regras", {}).get("indestrutivel", false))


## Vínculo: quem pode carregar. "" = pode; senão o motivo (só quando a rejeição é "recusar").
func allowed(actor: EntityState, it: ItemInstance) -> bool:
	var v: Dictionary = it.def.get("regras", {}).get("vinculo", {})
	if v.is_empty():
		return true
	if v.has("entidade") and actor.def_id != str(v.entidade):
		return false
	if v.has("tag") and not str(v.tag) in actor.tags:
		return false
	# Etapa 7 (ES-03): vínculo por espécie e por linhagem (o nome de família de quem carrega).
	if v.has("especie") and Species.id_in(actor.def) != Species.id_of(str(v.especie)):
		return false
	if v.has("linhagem") and str(actor.def.get("identidade", {}).get("linhagem", "")).to_lower() != str(v.linhagem).to_lower():
		return false
	if v.has("condicao") and not w.combat.condition_ok(actor, v.condicao):
		return false
	return true


func _refusal(actor: EntityState, it: ItemInstance) -> String:
	if allowed(actor, it):
		return ""
	if str(it.def.get("regras", {}).get("rejeicao", "recusar")) == "recusar":
		return "%s rejeita %s" % [it.nome(), actor.nome]
	return ""


func power_of(it: ItemInstance, index: int = 0) -> PowerInstance:
	var pis: Array = _powers.get(it.uid, [])
	return pis[index] if index < pis.size() else null


## Concede ou retira os poderes do item conforme onde ele está (mão, equipado, carregado).
## O PowerInstance é do exemplar: reserva, verbo e memória continuam quando troca de portador.
func _sync_powers(it: ItemInstance) -> void:
	var specs: Array = it.def.get("poderes", [])
	if specs.is_empty():
		return
	var pis: Array = _powers.get(it.uid, [])
	pis.resize(specs.size())
	for i in specs.size():
		var spec: Dictionary = specs[i]
		var when := str(spec.get("quando", "mao"))
		var holder := it.portador
		var want := holder != null and not it.estado in ["destruido", "consumido"] and (
			(when == "mao" and it.estado == "mao") or (when == "equipado" and it.estado == "equipado")
			or (when == "carregado" and it.estado in ["mao", "inventario", "equipado"]))
		if want and holder != null and not allowed(holder, it):
			want = false
		if want and spec.has("condicao") and not w.events.eval(spec.condicao, instance_for(it)):
			want = false
		var pi: PowerInstance = pis[i]
		if pi != null and pi.owner != null and pi in pi.owner.powers and (not want or pi.owner != holder):
			var old := pi.owner
			pi.cancel_channel()
			if pi.held_mass != null and not pi.held_mass.removed:
				w.dissipate_mass(pi.held_mass, 0.0)
			old.powers.erase(pi)
			old.active_power = clampi(old.active_power, 0, maxi(0, old.powers.size() - 1))
			w.entity_changed.emit(old)
		if not want:
			continue
		if pi == null:
			var pd: Dictionary = w.registry.get_def(str(spec.get("poder", ""))) if w.registry != null else {}
			if typeof(spec.get("poder")) == TYPE_DICTIONARY:
				pd = spec.poder
			if pd.is_empty():
				continue
			pi = PowerInstance.build(pd, w.registry, holder)
			pi.world = w
			pi.item_uid = it.uid
			pi.trace_enabled = w.trace_powers
			if str(spec.get("energia", "item")) == "item":
				pi.reserve_owner = it.props
				var rk := pi.reserve_key()
				if not it.props.has(rk):
					it.props.define(rk, pd.get("propriedades_concedidas", {}).get(rk, {"tipo": "float", "base": 100, "min": 0, "max": 100, "regen": 2}))
			pis[i] = pi
		if pi in holder.powers:
			continue
		pi.owner = holder
		if str(spec.get("energia", "item")) != "item":
			for k in pi.def.get("propriedades_concedidas", {}):
				if not holder.props.has(k):
					holder.props.define(k, pi.def.propriedades_concedidas[k])
		holder.powers.append(pi)
		if bool(spec.get("selecionar", when == "mao")):
			holder.active_power = holder.powers.size() - 1
		w.entity_changed.emit(holder)
	_powers[it.uid] = pis


func _has_conditional_power(it: ItemInstance) -> bool:
	for spec in it.def.get("poderes", []):
		if spec.has("condicao"):
			return true
	return false


func _on_changed(it: ItemInstance, from: String, to: String) -> void:
	if _disposing:
		return
	_sync_powers(it)
	if to == "mundo":
		_ground_t[it.uid] = 0.0
	var carried := ["mao", "inventario", "equipado"]
	if from == "mundo" and to in carried:
		fire(it, "ao_pegar")
		if "artefato" in it.def.get("categorias", []) and w.evolution != null:
			w.evolution.notify(it.portador, "ao_adquirir_artefato", {"categoria": "artefato", "item": it.def_id})
	if from in carried and to == "mundo":
		fire(it, "ao_soltar")
	if to == "equipado" and from != "equipado":
		fire(it, "ao_equipar")
	if from == "equipado" and to != "equipado":
		fire(it, "ao_desequipar")
	if to == "consumido":
		fire(it, "ao_consumir")
	if to == "destruido":
		fire(it, "ao_quebrar")


## Portador está caindo: gatilhos "ao_portador_cair" rodam ANTES da queda — uma cura salva.
func bearer_falling(t: EntityState, src: EntityState) -> void:
	for it in carried_by(t):
		fire(it, "ao_portador_cair", {"alvo": src})


## Por quadro: propriedades de itens fora do mundo (recarga de energia, regeneração), gatilhos
## de intervalo/aproximação/condição, rejeição e retorno ao dono. Itens comuns não custam nada.
func tick(dt: float) -> void:
	for uid in items.keys():
		var it: ItemInstance = items.get(uid)
		if it == null or it.estado in ["destruido", "consumido"]:
			continue
		if it.entidade == null and it.props != null:
			it.props.tick(dt)
		# Estados que passam sozinhos (metal amolecido esfria, quebradiço de frio esquenta).
		if it.props != null and _mat_cooling.has(uid):
			if not Materials.cool(it.props, dt):
				_mat_cooling.erase(uid)
			_apply_material(it)
		if it.def.has("gatilhos"):
			_tick_triggers(it, dt)
		# Depois dos gatilhos: um gatilho que muda o item (despertar) já vale neste mesmo passo.
		if it.portador != null and _has_conditional_power(it):
			_sync_powers(it)
		var rules: Dictionary = it.def.get("regras", {})
		if rules.is_empty():
			continue
		if it.portador != null and not allowed(it.portador, it):
			_reject(it, rules, dt)
		if rules.has("retorna_ao_dono") and it.estado == "mundo":
			_ground_t[uid] = float(_ground_t.get(uid, 0.0)) + dt
			if float(_ground_t[uid]) >= float(rules.retorna_ao_dono):
				_return_to_owner(it)


func _tick_triggers(it: ItemInstance, dt: float) -> void:
	var list: Array = it.def.gatilhos
	var st: Dictionary = _trig.get(it.uid, {})
	for i in list.size():
		var g: Dictionary = list[i]
		var key := str(i)
		match str(g.get("quando", "")):
			"intervalo":
				var acc: Dictionary = st.get("acc", {})
				acc[key] = float(acc.get(key, 0.0)) + dt
				st.acc = acc
				_trig[it.uid] = st
				if float(acc[key]) >= maxf(0.1, float(g.get("segundos", 1.0))):
					acc[key] = 0.0
					fire(it, "intervalo")
			"ao_aproximar", "ao_condicao":
				var now := false
				if str(g.quando) == "ao_aproximar":
					var pos: Variant = world_position(it)
					now = pos != null and _near_match(it, pos, g)
				else:
					now = w.events.eval(g.get("condicao_borda", g.get("condicao", {})), instance_for(it))
				var inside: Dictionary = st.get("dentro", {})
				var was := bool(inside.get(key, false))
				inside[key] = now
				st.dentro = inside
				_trig[it.uid] = st
				if now and not was:
					fire(it, str(g.quando), {"alvo": _near_entity(it, g)})


func _near_match(it: ItemInstance, pos: Vector3, g: Dictionary) -> bool:
	return _near_entity(it, g) != null


func _near_entity(it: ItemInstance, g: Dictionary) -> EntityState:
	var pos: Variant = world_position(it)
	if pos == null or not (g.has("tag") or g.has("entidade")):
		return null
	var r := float(g.get("raio", 4.0))
	for e in w.entities:
		if e == it.entidade or e == it.portador or e.state == "morto" or e.memory.has("item_uid"):
			continue
		if g.has("tag") and not str(g.tag) in e.tags:
			continue
		if g.has("entidade") and e.def_id != str(g.entidade):
			continue
		if e.position.distance_to(pos) <= r:
			return e
	return null


## Rejeição: "soltar" (escorrega da mão) ou "ferir" (dano por segundo enquanto carrega).
func _reject(it: ItemInstance, rules: Dictionary, dt: float) -> void:
	var who := it.portador
	_reject_t[it.uid] = float(_reject_t.get(it.uid, 0.0)) + dt
	match str(rules.get("rejeicao", "recusar")):
		"soltar":
			if float(_reject_t[it.uid]) >= 0.5:
				_reject_t[it.uid] = 0.0
				drop(who, it)
				who.memory["item_msg"] = "%s escorregou das mãos de %s" % [it.nome(), who.nome]
		"ferir":
			if float(_reject_t[it.uid]) >= 1.0:
				_reject_t[it.uid] = 0.0
				w.combat.damage(who, float(rules.get("dano_rejeicao", 20.0)), it.entidade, "rejeicao", "item:" + it.nome())
		_:
			# Recusar: só pode ter chegado por um caminho sem checagem (carregar instante antigo): solta.
			drop(who, it)


## Retorna ao dono depois de N segundos no chão (martelo que volta, espada vinculada).
func _return_to_owner(it: ItemInstance) -> void:
	var owner := owner_entity(it)
	if owner == null or not owner.is_active() or it.entidade == null:
		return
	if owner.position.distance_to(it.entidade.position) < reach(owner, it):
		return
	var slot := _free_hand(owner, "mao_d")
	if slot.is_empty() and not bag_check(owner, it).is_empty():
		return
	var from_pos := it.entidade.position
	var body := it.entidade
	it.entidade = null
	w.remove_entity(body)
	it.portador = owner
	it.estado = "mao" if not slot.is_empty() else "inventario"
	it.mao = slot
	_ground_t[it.uid] = 0.0
	it.log_event(w.clock.time, "voltou ao dono", owner.nome)
	w.bus.record("item", owner.nome, "%s voltou para %s" % [it.nome(), owner.nome], {"item": it.uid})
	w.bus.fx.emit("portal", from_pos + Vector3.UP * 0.5, 1.0, Color(0.7, 0.85, 1.0), {"partida": true})
	w.bus.fx.emit("portal", owner.socket("mao_d"), 1.0, Color(0.7, 0.85, 1.0), {})
	changed.emit(it, "mundo", it.estado)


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
	if it.estado in ["destruido", "consumido"] or indestructible(it):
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
			"historia": it.historia.duplicate(true), "criado": it.created_at, "regioes": it.regioes.duplicate(), "dentro": it.dentro,
			"gatilhos": _trig.get(uid, {}).duplicate(true), "chao": float(_ground_t.get(uid, 0.0))}
		var pw := []
		for pi in _powers.get(uid, []):
			pw.append({"verbo": pi.active_verb, "intensidade": pi.intensity, "vars": pi.vars.duplicate(true)} if pi != null else {})
		if not pw.is_empty():
			d.poderes = pw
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
	clear()
	return add_from_list(list, uid_map)


## Acrescenta exemplares sem apagar os que já existem (carregar uma região do universo).
func add_from_list(list: Array, uid_map: Dictionary) -> PackedStringArray:
	var problems := _add_from_list(list, uid_map)
	# Itens que chegam já marcados (amassados, tortos…): os efeitos do material voltam a valer.
	for d in list:
		var it: ItemInstance = items.get(str(d.get("uid", "")))
		if it != null and it.props != null and Materials.damaged(it.props):
			_apply_material(it)
			_mat_cooling[it.uid] = true
	return problems


func _add_from_list(list: Array, uid_map: Dictionary) -> PackedStringArray:
	var problems := PackedStringArray()
	for d in list:
		if items.has(str(d.get("uid", ""))):
			problems.append("item repetido ignorado: %s" % d.get("uid", ""))
			continue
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
		if not d.get("gatilhos", {}).is_empty():
			_trig[it.uid] = d.gatilhos.duplicate(true)
		if float(d.get("chao", 0.0)) > 0.0:
			_ground_t[it.uid] = float(d.chao)
		if d.has("poderes"):
			_saved_powers[it.uid] = d.poderes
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
						_apply_equip_mods(who, it)
	# Poderes concedidos voltam do estado do exemplar (verbo, intensidade, memória), sem duplicar.
	for uid in items:
		if not _saved_powers.has(uid) and not (items[uid] as ItemInstance).def.has("poderes"):
			continue
		_sync_powers(items[uid])
		var saved: Array = _saved_powers.get(uid, [])
		var pis: Array = _powers.get(uid, [])
		for i in mini(saved.size(), pis.size()):
			if pis[i] != null and not (saved[i] as Dictionary).is_empty():
				pis[i].active_verb = str(saved[i].get("verbo", pis[i].active_verb))
				pis[i].intensity = float(saved[i].get("intensidade", pis[i].intensity))
				pis[i].vars = saved[i].get("vars", {}).duplicate(true)
	_saved_powers.clear()
	return problems


## Tira exemplares do mundo sem efeito nenhum (a região deles saiu da simulação física e o estado
## já foi guardado no universo). Não derrama, não dispara gatilho, não registra história.
func forget(uids: Array) -> void:
	_disposing = true
	for uid in uids:
		var it: ItemInstance = items.get(str(uid))
		if it == null:
			continue
		for pi in _powers.get(it.uid, []):
			if pi != null and pi.owner != null and pi in pi.owner.powers:
				pi.owner.powers.erase(pi)
		if it.entidade != null and it.entidade in w.entities:
			w.remove_entity(it.entidade)
		it.entidade = null
		it.portador = null
		items.erase(it.uid)
		_powers.erase(it.uid)
		_trig.erase(it.uid)
		_ground_t.erase(it.uid)
		_reject_t.erase(it.uid)
	_disposing = false


func clear() -> void:
	_disposing = true
	for uid in items:
		var it: ItemInstance = items[uid]
		if it.entidade != null and it.entidade in w.entities:
			w.remove_entity(it.entidade)
		it.entidade = null
		it.portador = null
	items.clear()
	_powers.clear()
	_trig.clear()
	_ground_t.clear()
	_reject_t.clear()
	_disposing = false
