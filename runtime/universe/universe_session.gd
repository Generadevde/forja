class_name UniverseSession
extends RefCounted
## Universo principal persistente (cap. 32, partes V e IV.30–32). A biblioteca guarda modelos; o
## universo guarda INSTÂNCIAS VIVAS: cada personagem com a sua cópia da definição, propriedades,
## evolução, vida (objetivos, conhecimento, crônica), poderes e itens; cada item com o seu estado.
## Uma região por vez roda em simulação completa (um SimWorld); as outras seguem pela simulação
## distante. Uma instância nunca está nos dois lugares: não conta treino em dobro.
## Gravação atômica (AtomicFile) no mesmo estado do universo usado pelos acontecimentos.

const DAY := 86400.0

var registry: ContentRegistry
var universe_id := ""
var state: UniverseState
var loaded_region := ""
var _world_items := {}      # Mundo Principal: uid do item no chão -> região de onde veio


static func open(reg: ContentRegistry, p_universe_id: String, root: String = "user://forja/universos") -> UniverseSession:
	var s := UniverseSession.new()
	s.registry = reg
	s.universe_id = p_universe_id
	s.state = UniverseState.new(UniverseState.dir_for(p_universe_id, root).path_join("estado.json")).load_or_new()
	for k in ["instancias", "itens_vivos"]:
		if not s.state.data.has(k):
			s.state.data[k] = {}
	# O save diz de qual universo é: a limpeza de fixtures não apaga um universo que tem save.
	s.state.data["universo"] = p_universe_id
	# Com Mundo Principal, as viagens seguem o terreno de verdade.
	if WorldStore.exists(p_universe_id, root):
		var ws := WorldStore.open(p_universe_id, root)
		if ws.is_planet():
			s.attach_planet(ws)         # regiões em lugares do planeta, rotas geodésicas (Júpiter 4)
		else:
			s.attach_world(ws)
	return s


func save() -> Error:
	return state.save()


func universe_def() -> Dictionary:
	return registry.get_def(universe_id)


func regions() -> Array:
	var r: Array = universe_def().get("regioes", [])
	if r.is_empty():
		r = [{"id": "principal", "nome": "Região principal", "bioma": "ruinas"}]
	# FM-09: o que o criador mudou nos lugares (nome, descrição, área, ligações) fica no estado deste
	# universo — vale também para os universos que vêm com a FORJA (somente leitura na biblioteca).
	var ed: Dictionary = state.data.get("lugares_editados", {}) if state != null else {}
	if ed.is_empty():
		return r
	var out := []
	for x in r:
		var e: Dictionary = ed.get(str(x.get("id", "")), {})
		if e.is_empty():
			out.append(x)
		else:
			var m: Dictionary = (x as Dictionary).duplicate()
			m.merge(e, true)
			out.append(m)
	return out


func region(rid: String) -> Dictionary:
	for r in regions():
		if str(r.get("id", "")) == rid:
			return r
	return {}


func now() -> float:
	return float(state.data.get("relogio", 0.0))


func day() -> int:
	return int(state.data.get("dia", 1))


func instances() -> Dictionary:
	return state.data.instancias


func items() -> Dictionary:
	return state.data.itens_vivos


func instances_in(rid: String) -> Array:
	var out := []
	for iid in instances():
		if str(instances()[iid].get("regiao", "")) == rid:
			out.append(str(iid))
	return out


func instance_of_def(def_id: String) -> String:
	for iid in instances():
		if str(instances()[iid].get("def_id", "")) == def_id:
			return str(iid)
	return ""


# ------------------------------------------------------------------ criar

## Coloca um personagem no universo: a instância ganha a SUA cópia da definição.
func add_instance(def_or_id: Variant, rid: String, pos: Vector3 = Vector3.ZERO, team: int = 0, quiet: bool = false) -> String:
	var d: Dictionary = registry.get_def(str(def_or_id)) if typeof(def_or_id) == TYPE_STRING else def_or_id
	if d.is_empty() or region(rid).is_empty():
		return ""
	var w := SimWorld.new(registry, universe_id)
	var e := w.spawn(d, pos, team, "ia")
	var rec := w.entity_record(e, true)
	# Itens iniciais (itens_iniciais) nascem com a instância: viram itens vivos do universo,
	# com quem os carrega ou no chão ao lado — não se perdem com o mundo temporário.
	var born: Array = w.items.to_dict() if w.items != null else []
	w.dispose()
	var iid := "inst_" + ForjaUUID.v4()
	for it in born:
		var ir: Dictionary = it
		ir.regiao = rid
		if int(ir.get("portador", 0)) == e.uid:
			ir.portador_inst = iid
		ir.portador = 0
		if ir.has("def_id") and registry.has(str(ir.def_id)) and not ir.has("def"):
			ir.def = registry.get_def(str(ir.def_id))
		items()[str(ir.uid)] = ir
	rec.inst_id = iid
	rec.regiao = rid
	rec.sim_ate = now()
	rec.def_rev = int(d.get("revision", 1))
	rec.importante = "heroi" in d.get("tags", []) or "vilao" in d.get("tags", []) or bool(d.get("importante", false))
	rec.origem = registry.origem_de(str(d.get("id", ""))) if registry.has(str(d.get("id", ""))) else DefTypes.origin_of(d, false)
	instances()[iid] = rec
	if not quiet:
		state.add_chronicle({"dia": day(), "tipo": "chegada", "texto": "%s passou a existir em %s" % [d.get("nome", "?"), region(rid).get("nome", rid)]})
	return iid


## Universo novo e SEU, sem ninguém (anexo 04.1): nenhum herói de demonstração, nenhum item.
## Regras, propriedades, estados e atividades de treino vêm de `rules_from` (para a simulação
## funcionar igual); os lugares, não: começa com UMA região, com o nome e o bioma dados.
static func create_empty(reg: ContentRegistry, nome: String, rules_from: String = "base:universo.exemplos",
		region_name: String = "Região inicial", bioma: String = "bosque", drama_rules: Dictionary = {}) -> Dictionary:
	var n := nome.strip_edges()
	if n.is_empty():
		return {"ok": false, "erro": "dê um nome ao universo"}
	var src := reg.get_def(rules_from)
	var d := DefTypes.new_def("universo", n)
	d.descricao = "Universo seu, criado vazio. Regras copiadas de %s (edite no Editor de Universo)." % str(src.get("nome", "padrão"))
	for k in ["regras", "propriedades_padrao", "estados", "atividades_treino"]:
		var v: Variant = src.get(k, {})
		d[k] = (v as Dictionary).duplicate(true) if v is Dictionary else {}
	d.regioes = [{"id": _slug(region_name), "nome": region_name.strip_edges() if not region_name.strip_edges().is_empty() else "Região inicial",
		"bioma": bioma, "descricao": ""}]
	d.regras_de = rules_from
	if not drama_rules.is_empty():            # regras de drama já escolhidas na criação (ex.: ninhos que nascem sozinhos)
		if not (d.regras as Dictionary).has("drama"):
			d.regras.drama = {}
		for k in drama_rules:
			d.regras.drama[k] = drama_rules[k]
	var r := reg.save_def(d)
	return {"ok": r.ok, "erro": r.get("erro", ""), "id": str(d.id)}


static func _slug(t: String) -> String:
	var s := t.strip_edges().to_lower().validate_filename().replace(" ", "_")
	return s if not s.is_empty() else "regiao"


## Lugar novo no universo. O Universo de Exemplos é da FORJA (somente leitura): crie um seu.
func add_region(nome: String, bioma: String, descricao: String = "") -> Dictionary:
	if registry.is_base(universe_id):
		return {"ok": false, "erro": "o %s vem com a FORJA e é somente leitura — crie um universo seu (Novo universo vazio)" % str(universe_def().get("nome", "universo"))}
	var n := nome.strip_edges()
	if n.is_empty():
		return {"ok": false, "erro": "dê um nome à região"}
	var d := registry.get_raw(universe_id).duplicate(true)
	var regs: Array = d.get("regioes", [])
	var rid := _slug(n)
	var taken := {}
	for r in regs:
		taken[str(r.get("id", ""))] = true
	var k := 2
	var base_id := rid
	while taken.has(rid):
		rid = "%s_%d" % [base_id, k]
		k += 1
	regs.append({"id": rid, "nome": n, "bioma": bioma, "descricao": descricao})
	d.regioes = regs
	var res := registry.save_def(d)
	if not res.ok:
		return {"ok": false, "erro": res.erro}
	state.add_chronicle({"dia": day(), "tipo": "lugar", "texto": "Surgiu um lugar novo: %s" % n})
	if planet != null:
		attach_planet(planet)          # o lugar novo ganha seu ponto no planeta
	return {"ok": true, "id": rid}


## Espécie de um lugar (Etapa 7, ES-05): "" = misto. Fica na definição do universo, junto da região.
func set_region_species(rid: String, species_id: String) -> bool:
	if registry.is_base(universe_id):
		return false
	var d := registry.get_raw(universe_id).duplicate(true)
	var found := false
	for r in d.get("regioes", []):
		if str(r.get("id", "")) == rid:
			if species_id.is_empty():
				r.erase("especie")
			else:
				r.especie = Species.id_of(species_id)
			found = true
	return found and bool(registry.save_def(d).ok)


## De que espécie é uma organização ou Estado (ES-05): "de pedrenses" se quase todos os membros
## são dela, "mista" se há mais de uma, "" se não há membros conhecidos.
func org_species_label(org: Dictionary) -> String:
	var counts := {}
	var total := 0
	for iid in org.get("membros", {}):
		var rec: Dictionary = instances().get(str(iid), {})
		if rec.is_empty() or str(rec.get("estado", "ativo")) == "morto":
			continue
		var sid := Species.id_in(rec.get("def", {}))
		counts[sid] = int(counts.get(sid, 0)) + 1
		total += 1
	if total == 0:
		return ""
	for k in counts:
		if int(counts[k]) * 4 >= total * 3:
			return "de %s" % Species.plural(Species.get_def(registry, str(k)))
	return "mista"


## Espécie que dá o tom de um lugar: a marcada na região, ou a de quase todos que vivem lá (3/4).
func region_species(rid: String) -> String:
	var own := str(region(rid).get("especie", ""))
	if not own.is_empty():
		return own
	var counts := species_in(rid)
	var total := 0
	for k in counts:
		total += int(counts[k])
	for k in counts:
		if total >= 4 and int(counts[k]) * 4 >= total * 3 and str(k) != Species.HUMANO:
			return str(k)
	return ""


## Arquitetura (cores de parede e telhado) do lugar do planeta `place_id`, pela cultura da espécie
## da região que fica ali. {} = a de sempre.
func architecture_at(place_id: String) -> Dictionary:
	if planet == null:
		return {}
	var map: Dictionary = planet.meta.get("regioes_planeta", {})
	for rid in map:
		if str(map[rid].get("id", "")) != place_id:
			continue
		var sp := Species.get_def(registry, region_species(str(rid)))
		var key := str(sp.get("cultura", {}).get("arquitetura", "padrao"))
		var a: Dictionary = Species.rules().get("arquiteturas", {}).get(key, {})
		return a if not str(a.get("parede", "")).is_empty() else {}
	return {}


## Espécies que vivem num lugar agora: {id: quantos} (só gente viva; bichos domados não contam).
func species_in(rid: String) -> Dictionary:
	var out := {}
	for iid in instances_in(rid):
		var rec: Dictionary = instances()[iid]
		if bool(rec.get("bicho", false)) or str(rec.get("estado", "ativo")) == "morto":
			continue
		var sid := Species.id_in(rec.get("def", {}))
		out[sid] = int(out.get(sid, 0)) + 1
	return out


# ------------------------------------------------------------------ origem (anexo 04.1)

## Origem da instância: a gravada nela; saves antigos usam a da definição de onde ela veio.
func instance_origin(iid: String) -> String:
	var rec: Dictionary = instances().get(iid, {})
	if rec.has("origem"):
		return str(rec.origem)
	var did := str(rec.get("def_id", ""))
	if registry.has(did):
		return registry.origem_de(did)
	return DefTypes.origin_of(rec.get("def", {}), false)


func item_origin(uid: String) -> String:
	var rec: Dictionary = items().get(uid, {})
	var did := str(rec.get("def_id", ""))
	if registry.has(did):
		return registry.origem_de(did)
	return DefTypes.origin_of(rec.get("def", {}), false)


## Quantos exemplos/testes estão neste universo (personagens e itens).
func demo_count() -> Dictionary:
	var ni := 0
	for iid in instances():
		if instance_origin(str(iid)) in DefTypes.ORIGENS_DEMONSTRACAO:
			ni += 1
	var nt := 0
	for uid in items():
		if item_origin(str(uid)) in DefTypes.ORIGENS_DEMONSTRACAO:
			nt += 1
	return {"personagens": ni, "itens": nt}


## Tira do universo os exemplos e testes sem tocar no que é seu (anexo 04.1). Transacional no
## sentido do save: decide tudo antes, depois aplica. Item SEU que um exemplo levava cai no chão
## onde ele estava (não some); item de exemplo que alguém seu leva continua com ele — é dele agora.
func remove_demo() -> Dictionary:
	var gone := {}
	var names := PackedStringArray()
	for iid in instances():
		if instance_origin(str(iid)) in DefTypes.ORIGENS_DEMONSTRACAO:
			gone[str(iid)] = true
			names.append(str(instances()[iid].get("def", {}).get("nome", iid)))
	var drop_items := PackedStringArray()
	var dropped := PackedStringArray()
	var kept_by_mine := PackedStringArray()
	for uid in items():
		var r: Dictionary = items()[uid]
		var holder := str(r.get("portador_inst", ""))
		var demo := item_origin(str(uid)) in DefTypes.ORIGENS_DEMONSTRACAO
		var nm := str(r.get("def", {}).get("nome", registry.get_raw(str(r.get("def_id", ""))).get("nome", uid)))
		if not holder.is_empty() and not gone.has(holder):
			if demo:
				kept_by_mine.append(nm)
			continue
		if demo:
			drop_items.append(str(uid))
		elif not holder.is_empty():
			dropped.append(nm)
	# Onde estava cada recipiente que vai sair (o que é seu e estava dentro cai ali).
	var spot := {}
	for uid in drop_items:
		var r: Dictionary = items()[uid]
		var h := str(r.get("portador_inst", ""))
		spot[uid] = [str(instances().get(h, {}).get("regiao", r.get("regiao", ""))), instances().get(h, {}).get("pos", r.get("pos", [0.0, 0.0, 0.0]))] \
			if not h.is_empty() else [str(r.get("regiao", "")), r.get("pos", [0.0, 0.0, 0.0])]
	for uid in drop_items:
		items().erase(uid)
	for uid in items():
		var r: Dictionary = items()[uid]
		if spot.has(str(r.get("dentro", ""))):
			var sp: Array = spot[str(r.dentro)]
			if not gone.has(str(r.get("portador_inst", ""))) and r.has("portador_inst"):
				r.dentro = ""      # continua com quem é seu, fora do recipiente que saiu
				continue
			r.erase("portador_inst")
			r.portador = 0
			r.estado = "chao"
			r.dentro = ""
			r.regiao = str(sp[0])
			r.pos = sp[1]
			dropped.append(str(r.get("def", {}).get("nome", registry.get_raw(str(r.get("def_id", ""))).get("nome", uid))))
	# Itens seus que estavam com quem saiu: ficam no chão da região, onde a pessoa estava.
	for uid in items():
		var r: Dictionary = items()[uid]
		var holder := str(r.get("portador_inst", ""))
		if holder.is_empty() or not gone.has(holder):
			continue
		var hrec: Dictionary = instances()[holder]
		r.erase("portador_inst")
		r.portador = 0
		r.estado = "chao"
		r.dentro = ""
		r.regiao = str(hrec.get("regiao", r.get("regiao", "")))
		r.pos = hrec.get("pos", [0.0, 0.0, 0.0])
	for iid in gone:
		instances().erase(iid)
	if not names.is_empty() or not drop_items.is_empty():
		state.add_chronicle({"dia": day(), "tipo": "limpeza", "texto": "Exemplos retirados do universo: %s" % (", ".join(names) if not names.is_empty() else "só itens")})
	return {"personagens": names, "itens_removidos": drop_items.size(), "itens_soltos": dropped, "exemplos_com_os_seus": kept_by_mine}


## Coloca um item numa região (no chão): um exemplar novo, com o estado próprio.
func place_item(def_or_id: Variant, rid: String, pos: Vector3) -> String:
	var d: Dictionary = registry.get_def(str(def_or_id)) if typeof(def_or_id) == TYPE_STRING else def_or_id
	if d.is_empty() or region(rid).is_empty():
		return ""
	var w := SimWorld.new(registry, universe_id)
	var it := w.items.create(d, pos)
	var rec: Dictionary = w.items.to_dict()[0]
	w.dispose()
	rec.regiao = rid
	if registry.has(str(d.get("id", ""))) and not rec.has("def"):
		rec.def = d
	items()[str(rec.uid)] = rec
	return str(rec.uid)


# ------------------------------------------------------------------ região em simulação completa

## Monta a região num mundo: instâncias e itens dela, com tudo o que tinham.
func load_region(w: SimWorld, rid: String, mark_loaded: bool = true) -> Dictionary:
	if mark_loaded:
		loaded_region = rid
	var by_iid := {}
	var by_old_uid := {}
	for iid in instances_in(rid):
		var rec: Dictionary = instances()[iid]
		var e := w.restore_entity(rec, true)
		ready_body(w, e, str(iid))
		if e == null:
			continue
		e.memory.inst_id = iid
		by_iid[iid] = e
		by_old_uid[int(rec.get("uid", 0))] = e
	var list := []
	for uid in items():
		var r: Dictionary = items()[uid]
		if str(r.get("regiao", "")) != rid:
			continue
		var d := r.duplicate(true)
		if r.has("portador_inst"):
			var who: EntityState = by_iid.get(str(r.portador_inst))
			d.portador = who.uid if who != null else 0
			if who != null:
				by_old_uid[who.uid] = who
		list.append(d)
	var uid_map := {}
	for e in by_iid.values():
		uid_map[(e as EntityState).uid] = e
	w.items.add_from_list(list, uid_map)
	w.clock.time = 0.0
	_unstick(w)
	# Organizações dos presentes: reserva compartilhada, benefícios por cargo, feitos (§19, §70).
	var anchors := {}
	for oid in Organizations.all(state.data):
		if str(Organizations.all(state.data)[oid].get("sede", {}).get("regiao", "")) == rid:
			anchors[oid] = Vector3.ZERO
	OrgPresence.attach(w, Organizations.all(state.data), by_iid, anchors)
	return by_iid


# ------------------------------------------------------------------ Mundo Principal (Etapa 2)

## A região mora num lugar do mapa: `offset` é a posição LOCAL (no SimWorld) do centro do lugar.
## Posições guardadas continuam relativas ao centro da região (o mesmo formato da arena da região).
func load_region_at(w: SimWorld, rid: String, offset: Vector3) -> Dictionary:
	var before := {}
	for uid in w.items.items:
		before[uid] = true
	var by := load_region(w, rid, false)
	for oid in w.org_anchor.keys():
		if str(Organizations.all(state.data).get(oid, {}).get("sede", {}).get("regiao", "")) == rid:
			w.org_anchor[oid] = offset
	for iid in by:
		var e: EntityState = by[iid]
		e.position = Vector3(e.position.x + offset.x, 0.0, e.position.z + offset.z)
		e.position.y = w.ground_at(e.position.x, e.position.z) + 0.05
		e.memory.regiao = rid
		if e.body != null and is_instance_valid(e.body):
			(e.body as Node3D).global_position = e.position
	for uid in w.items.items:
		if before.has(uid):
			continue
		_world_items[uid] = rid
		var it: ItemInstance = w.items.items[uid]
		if it.entidade != null:
			var p := it.entidade.position + Vector3(offset.x, 0.0, offset.z)
			p.y = w.ground_at(p.x, p.z) + 0.05
			it.entidade.position = p
	return by


## Guarda a região a partir do Mundo Principal. Devolve quem e o que é dela (para sair do mundo
## quando o jogador se afasta). Itens que alguém de fora pegou não voltam para a região.
func save_region_world(w: SimWorld, rid: String, offset: Vector3) -> Dictionary:
	var mine: Array[EntityState] = []
	var present := {}
	for e in w.entities:
		if str(e.memory.get("regiao", "")) != rid or not e.memory.has("inst_id"):
			continue
		var iid := str(e.memory.inst_id)
		var old: Dictionary = instances().get(iid, {})
		var rec := w.entity_record(e, true)
		rec.def = old.get("def", rec.def)
		rec.inst_id = iid
		rec.regiao = rid
		rec.sim_ate = now()
		for k in KEEP_ON_SAVE:
			if old.has(k):
				rec[k] = old[k]
		rec.pos = [e.position.x - offset.x, maxf(0.0, e.position.y - w.ground_at(e.position.x, e.position.z)), e.position.z - offset.z]
		instances()[iid] = rec
		present[e.uid] = iid
		mine.append(e)
	for uid in items().keys():
		if str(items()[uid].get("regiao", "")) == rid:
			items().erase(uid)
	var uids := []
	for d in w.items.to_dict():
		var rec2: Dictionary = d
		var uid := str(rec2.uid)
		if rec2.has("def_id") and registry.has(str(rec2.def_id)) and not rec2.has("def"):
			rec2.def = registry.get_def(str(rec2.def_id))
		var holder := int(rec2.get("portador", 0))
		if holder != 0:
			if not present.has(holder):
				continue
			rec2.portador_inst = present[holder]
		elif str(_world_items.get(uid, "")) != rid:
			continue
		elif rec2.has("pos"):
			var p: Array = rec2.pos
			rec2.pos = [float(p[0]) - offset.x, 0.0, float(p[2]) - offset.z]
		rec2.regiao = rid
		items()[uid] = rec2
		uids.append(uid)
	return {"entidades": mine, "itens": uids}


## Ninguém começa dentro de outro corpo (dois corpos no mesmo ponto se empurram para cima).
static func _unstick(w: SimWorld) -> void:
	for i in w.entities.size():
		var a := w.entities[i]
		for j in range(i + 1, w.entities.size()):
			var b := w.entities[j]
			var d := Vector2(b.position.x - a.position.x, b.position.z - a.position.z)
			var need := a.radius + b.radius + 0.05
			if d.length() < need:
				var dir := d.normalized() if d.length() > 0.001 else Vector2(cos(float(j) * 2.4), sin(float(j) * 2.4))
				b.position.x = a.position.x + dir.x * need
				b.position.z = a.position.z + dir.y * need
				b.position.y = maxf(0.0, minf(b.position.y, a.position.y))


## Marcas da instância que a gravação da região NÃO pode perder (a cena não as conhece).
## `bicho` e `dono`: sem elas o bicho domado virava "gente" depois de um dia (revisão da Etapa 7, P-337).
const KEEP_ON_SAVE := ["def_rev", "importante", "origem", "controlavel", "sem_romance", "equipe_duelo_antes", "bicho", "dono"]


## Guarda de volta o que aconteceu na região (instâncias, itens no chão e carregados).
func save_region(w: SimWorld, region_id: String = "") -> void:
	var rid := region_id if not region_id.is_empty() else loaded_region
	var present := {}
	for e in w.entities:
		if not e.memory.has("inst_id"):
			continue
		var iid := str(e.memory.inst_id)
		var old: Dictionary = instances().get(iid, {})
		var rec := w.entity_record(e, true)
		rec.def = old.get("def", rec.def)       # a cópia da definição é da instância; a forma atual não a troca
		rec.inst_id = iid
		rec.regiao = str(e.memory.get("regiao_destino", rid))
		rec.sim_ate = float(e.memory.get("sim_ate", now()))
		rec.def_rev = old.get("def_rev", 1)
		rec.importante = old.get("importante", false)
		for k in KEEP_ON_SAVE:
			if old.has(k) and not k in ["def_rev", "importante"]:
				rec[k] = old[k]
		instances()[iid] = rec
		present[e.uid] = iid
	# Itens: apaga os desta região e grava o que existe agora no mundo.
	for uid in items().keys():
		if str(items()[uid].get("regiao", "")) == rid:
			items().erase(uid)
	for d in w.items.to_dict():
		var rec2: Dictionary = d
		if rec2.has("def_id") and registry.has(str(rec2.def_id)) and not rec2.has("def"):
			rec2.def = registry.get_def(str(rec2.def_id))
		var holder := int(rec2.get("portador", 0))
		if holder != 0:
			if not present.has(holder):
				continue                      # carregado por alguém de fora do universo (teste): não vira cânone
			rec2.portador_inst = present[holder]
			rec2.regiao = str(instances()[present[holder]].regiao)
		else:
			rec2.regiao = rid
		items()[str(rec2.uid)] = rec2


## O tempo da região carregada também conta no relógio do universo.
func add_played_time(seconds: float) -> void:
	_advance_clock(seconds)
	for iid in instances_in(loaded_region):
		instances()[iid].sim_ate = now()


func _advance_clock(seconds: float) -> void:
	var before := floori(now() / DAY)
	state.data.relogio = now() + seconds
	var after := floori(now() / DAY)
	if after > before:
		state.advance_days(after - before)


# ------------------------------------------------------------------ passagem do tempo

## Avança o universo: relógio, reconstruções, agendados e a vida de quem não está na região
## carregada (simulação distante). Devolve o relatório da simulação distante.
func advance(hours: float, seed_value: int = 0) -> Dictionary:
	var seconds := maxf(0.0, hours) * 3600.0
	var target := now() + seconds
	if not state.data.has("org_desde"):
		state.data.org_desde = now()            # as organizações contam o tempo a partir daqui
	if not social().d.has("desde"):
		social().d.desde = now()                # a vida social também (nada de passado inventado)
	var sim := DistantSim.new(self, seed_value if seed_value != 0 else int(now()) + 17)
	var report := sim.run(target)
	# Viagens: decidir partir (pelos objetivos) e andar o caminho no tempo que passou.
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value if seed_value != 0 else int(now()) + 31
	report.partidas = travel_decisions(hours, rng)
	report.chegadas = advance_travel(seconds)
	_advance_clock(seconds)
	report.populacao = Multiscale.advance_aggregates(self)
	return report


# ------------------------------------------------------------------ viagens (Etapa 2)

const WALK_MS := 1.35          # média a pé numa viagem longa (com paradas), em m/s
const ABSTRACT_KM := 8.0       # sem Mundo Principal: distância estimada entre regiões
var world: WorldStore = null   # se o universo tem Mundo Principal, as rotas são de verdade
var _routes: RoutePlanner = null
var _places: SettlementGenerator = null


func attach_world(ws: WorldStore) -> void:
	world = ws
	_routes = RoutePlanner.new(ws.terrain)
	_places = SettlementGenerator.new(ws.terrain)
	WorldRegions.assign(ws, _places, regions())


## Centro global (x, z) do lugar da região, se o universo tem mundo.
func region_place(rid: String) -> Dictionary:
	if world == null:
		return {}
	return _places.by_id(str(world.meta.get("regioes", {}).get(rid, "")))


## Rota entre duas regiões: pelo terreno (guardada no mundo depois de calculada) ou estimada.
func route_between(a: String, b: String) -> Array:
	var pa := region_place(a)
	var pb := region_place(b)
	if pa.is_empty() or pb.is_empty():
		return [[0.0, 0.0], [ABSTRACT_KM * 1000.0, 0.0]]
	var key := "%s|%s" % [a, b]
	var cache: Dictionary = world.meta.get("rotas", {})
	if cache.has(key):
		return cache[key]
	var r := _routes.route(Vector2(float(pa.x), float(pa.z)), Vector2(float(pb.x), float(pb.z)))
	if r.is_empty():
		return []
	cache[key] = r
	world.meta.rotas = cache
	world.save_meta()
	return r


func travel_speed(rec: Dictionary) -> float:
	var ps := PropertySet.new()
	ps.from_dict(rec.get("props", {}))
	var v := ps.num("velocidade", 6.2) if ps.has("velocidade") else 6.2
	return WALK_MS * clampf(v / 6.2, 0.6, 3.0)


## Começa uma viagem de verdade: sai da região, segue a rota e só chega quando o tempo passar.
## Causa registrada: quem, para onde, por quê, por onde, quanto tempo.
func start_travel(iid: String, to_rid: String, motivo: String = "") -> Dictionary:
	var rec: Dictionary = instances().get(iid, {})
	if rec.is_empty() or region(to_rid).is_empty():
		return {"ok": false, "erro": "região ou personagem inexistente"}
	if rec.has("viagem"):
		return {"ok": false, "erro": "já está viajando"}
	if planet != null:
		return _start_planet_travel(iid, to_rid, motivo)
	var from := str(rec.get("regiao", ""))
	if from == to_rid:
		return {"ok": false, "erro": "já está lá"}
	var rota := route_between(from, to_rid)
	if rota.size() < 2:
		return {"ok": false, "erro": "não há caminho a pé entre %s e %s" % [region(from).get("nome", from), region(to_rid).get("nome", to_rid)]}
	var vel := travel_speed(rec)
	var length := RoutePlanner.length(rota)
	rec.viagem = {"de": from, "para": to_rid, "rota": rota, "progresso": 0.0, "comprimento": length, "velocidade": vel,
		"inicio": now(), "motivo": motivo, "estimada": world == null or region_place(from).is_empty()}
	rec.regiao = ""
	for uid in items():
		if str(items()[uid].get("portador_inst", "")) == iid:
			items()[uid].regiao = ""
	var hours := length / vel / 3600.0
	var nome := str(rec.get("def", {}).get("nome", "?"))
	var txt := "%s partiu de %s para %s (%.1f km, cerca de %s)%s" % [nome, region(from).get("nome", from), region(to_rid).get("nome", to_rid), length / 1000.0, duration_text(hours), (": " + motivo) if not motivo.is_empty() else ""]
	state.add_chronicle({"dia": day(), "tipo": "viagem", "texto": txt, "quem": iid})
	_life_note(rec, "viagem", txt)
	return {"ok": true, "horas": hours, "km": length / 1000.0}


## "40 min", "1 h 20 min", "3 h", "2 dias e 4 h".
static func duration_text(hours: float) -> String:
	var mins := roundi(maxf(hours, 0.0) * 60.0)
	if mins < 60:
		return "%d min" % maxi(mins, 1)
	if mins < 60 * 24:
		var h := mins / 60
		var m := mins % 60
		return "%d h" % h if m < 5 or h >= 6 else "%d h %d min" % [h, m]
	var d := mins / (60 * 24)
	var hh := (mins % (60 * 24)) / 60
	return ("%d dia" % d if d == 1 else "%d dias" % d) + (" e %d h" % hh if hh > 0 else "")


func travelers() -> Array:
	var out := []
	for iid in instances():
		if instances()[iid].has("viagem"):
			out.append(str(iid))
	return out


## Onde (x, z globais) o viajante está agora, pelo progresso na rota.
func travel_position(iid: String) -> Vector2:
	var v: Dictionary = instances()[iid].viagem
	return RoutePlanner.point_at(v.rota, float(v.progresso)).pos


## Anda as viagens pelo tempo passado; `skip` = quem está de corpo inteiro (anda pela física).
func advance_travel(seconds: float, skip: Dictionary = {}) -> Array:
	var arrived := []
	for iid in travelers():
		if skip.has(iid):
			continue
		var v: Dictionary = instances()[iid].viagem
		if bool(v.get("planeta", false)):
			if _advance_planet_travel(iid, seconds):
				arrived.append(iid)
			continue
		v.progresso = float(v.progresso) + float(v.velocidade) * seconds
		if float(v.progresso) >= float(v.comprimento):
			arrive(iid)
			arrived.append(iid)
	return arrived


func arrive(iid: String) -> void:
	var rec: Dictionary = instances()[iid]
	var v: Dictionary = rec.viagem
	var to := str(v.para)
	rec.regiao = to
	rec.pos = [randf_range(-8.0, 8.0), 0.0, randf_range(-8.0, 8.0)]
	for uid in items():
		if str(items()[uid].get("portador_inst", "")) == iid:
			items()[uid].regiao = to
	var hours := (now() - float(v.inicio)) / 3600.0
	var txt := "%s chegou a %s depois de %s de viagem (%.1f km)" % [rec.get("def", {}).get("nome", "?"), region(to).get("nome", to), duration_text(maxf(hours, float(v.comprimento) / float(v.velocidade) / 3600.0)), float(v.comprimento) / 1000.0]
	state.add_chronicle({"dia": day(), "tipo": "chegada", "texto": txt, "quem": iid})
	_life_note(rec, "chegada", txt)
	rec.erase("viagem")
	if state.data.has("social"):
		social().monsters.follow_owner(iid, to)      # o bicho domado chega junto com quem viaja


# ------------------------------------------------------------------ viagens no planeta (Júpiter 4)

## Meios de viagem padrão (o universo troca pela regra "meios_viagem"). Sem teletransporte: só se
## chega andando o caminho. "requer" = propriedade que quem viaja precisa ter (verdadeira/positiva).
const MEIOS_PADRAO := [
	{"id": "a_pe", "nome": "a pé", "meio": "terra", "velocidade": WALK_MS, "escala_por": "velocidade"},
	{"id": "voo", "nome": "voando", "meio": "ar", "propriedade": "velocidade_voo", "padrao": 24.0, "fator": 0.6, "requer": "voo"},
]

var planet: WorldStore = null      # universo no Mundo Principal planetário: lugares e rotas na esfera
var _pplaces: PlanetPlaces = null
var points: WorldPoints = null        # pontos de interesse do mundo (pedido de mundos, M2)
var roads: PlanetRoads = null         # estradas geradas e desenhadas (seção 13, FM-10)
var civs: Civilizations = null     # Estados do planeta (anexo II §52–55): o que muda fica em state.data.estados
var _orgs: Organizations = null     # organizações (anexo III §69–72): em state.data.organizacoes


## As organizações do universo (com planeta, o território é o Estado; sem planeta, a região).
func organizations() -> Organizations:
	if _orgs == null or _orgs.civs != civs:
		_orgs = Organizations.new(civs, civs.terrain.seed_value if civs != null else absi(hash(universe_id)) + 1)
	for r in regions():
		_orgs.territory_names["reg:" + str(r.id)] = str(r.get("nome", r.id))
	return _orgs


var _social: SocialWeb = null       # vida social (Parte 3): em state.data.social


## A vida social do universo: sentimentos, memórias, rumores, desejos e o narrador.
func social() -> SocialWeb:
	if _social == null or not is_same(_social.d, state.data.get("social", null)):
		_social = SocialWeb.new(self)
	return _social


var _threads: StoryThreads = null   # fios de história (Etapa 2): em state.data.fios


## Os fios de história do universo (situações em aberto, derivadas do estado).
func threads() -> StoryThreads:
	if _threads == null or not is_same(_threads.d, state.data.get("fios", null)):
		_threads = StoryThreads.new(self)
	return _threads


# ------------------------------------------------------------------ Meu Universo: quem você é

## A instância que o criador controla no mundo ("" se ainda não escolheu).
func player_iid() -> String:
	var iid := str(state.data.get("jogador", ""))
	return iid if instances().has(iid) else ""


func set_player(iid: String) -> void:
	state.data.jogador = iid


## Quem ganha corpo vindo do universo: criança marcada pela idade, e quem foi salvo caído (fora de
## combate, não morto) já se levantou — o tempo passou —, ainda machucado (30% da integridade).
func ready_body(w: SimWorld, e: EntityState, iid: String) -> void:
	if e == null:
		return
	mark_child(e, iid)
	# Estava num duelo do narrador quando o universo foi salvo ou você saiu de perto: volta à equipe de antes.
	var rec0: Dictionary = instances().get(iid, {})
	if rec0.has("equipe_duelo_antes"):
		e.team = int(rec0.equipe_duelo_antes)
		rec0.equipe = int(rec0.equipe_duelo_antes)
		rec0.erase("equipe_duelo_antes")
	if e.state == "incapacitado":
		e.state = "ativo"
		e.revive_timer = 0.0
		var ik := w.combat.integrity_key()
		if e.props.has(ik):
			e.props.set_base(ik, maxf(e.props.num(ik), e.props.max_value(ik) * 0.3))


## Criança de corpo inteiro (menor de 16, pela idade no universo — não só pela etiqueta da ficha):
## nunca é alvo de combate. Quem cresceu perde a marca.
func mark_child(e: EntityState, iid: String) -> void:
	if e == null or iid.is_empty():
		return
	var kid := not social().can_fight(iid)
	if kid and not "crianca" in e.tags:
		e.tags.append("crianca")
	elif not kid and "crianca" in e.tags:
		var t := Array(e.tags)
		t.erase("crianca")
		e.tags = PackedStringArray(t)


## Quem você encarnava volta a viver por conta própria (GP-03): a IA retoma; fica morando na região
## mais perto (até 3 km), ou no mundo onde estava; se viajava quando você assumiu, retoma a viagem.
func release_instance(iid: String) -> void:
	if iid.is_empty() or not instances().has(iid):
		return
	var rec: Dictionary = instances()[iid]
	rec.controle = "ia"                  # a IA retoma a vida dela de onde você parou (GP-03)
	var here := PlanetMath.of(rec.get("mundo", {}).get("dir", [])) if rec.has("mundo") else PackedFloat64Array()
	if planet == null:
		if player_iid() == iid:
			set_player("")
		return
	var R: float = planet.planet.spec.radius()
	var best := ""
	var bd := 3000.0
	if not here.is_empty():
		for r in regions():
			var pl := region_planet(str(r.id))
			if pl.has("dir"):
				var d: float = PlanetMath.angle(here, PlanetMath.of(pl.dir)) * R
				if d < bd:
					bd = d
					best = str(r.id)
	# Viajava quando você assumiu e ainda não chegou: retoma o caminho de onde você a deixou (GP-01, GP-03).
	var took: Dictionary = rec.get("destino_assumido", {})
	rec.erase("destino_assumido")
	var to := str(took.get("para", ""))
	if not to.is_empty() and to != best and not region(to).is_empty() and not here.is_empty():
		var why := str(took.get("motivo", ""))
		var r := start_travel(iid, to, why)
		if bool(r.get("ok", false)):
			rec.erase("mundo")
			_life_note(rec, "viagem", "retomou a viagem para %s" % region(to).get("nome", to))
		else:
			rec.parado = {"dir": PlanetMath.to_array(here), "motivo": "ficou no caminho", "desde": now(), "queria_ir": to}
			rec.erase("mundo")
		if player_iid() == iid:
			set_player("")
		return
	if not best.is_empty():
		rec.regiao = best
		rec.pos = [3.0, 0.0, 3.0]
		rec.erase("mundo")
		for uid in items():
			if str(items()[uid].get("portador_inst", "")) == iid:
				items()[uid].regiao = best
		_life_note(rec, "mundo", "ficou em %s" % region(best).get("nome", best))
	if player_iid() == iid:
		set_player("")


## A instância sai da região (ou da viagem) e passa a estar no mundo, num ponto do planeta: é ali
## que você a controla. Leva o que carrega. Nunca fica em dois lugares (a região não a carrega).
func to_world(iid: String, dir: PackedFloat64Array) -> void:
	var rec: Dictionary = instances().get(iid, {})
	if rec.is_empty():
		return
	var from := str(rec.get("regiao", ""))
	rec.regiao = ""
	rec.mundo = {"dir": PlanetMath.to_array(dir)}
	if rec.has("viagem"):
		# Você assume a viagem: o destino e o motivo ficam guardados para ela retomar quando você sair.
		rec.destino_assumido = {"para": str(rec.viagem.get("para", "")), "motivo": str(rec.viagem.get("motivo", ""))}
		rec.erase("viagem")
		_life_note(rec, "viagem", "o criador assumiu a viagem")
		state.add_chronicle({"dia": day(), "tipo": "mundo", "texto": "%s parou a viagem para %s: você assumiu o caminho dela." % [str(rec.get("def", {}).get("nome", "?")),
			str(region(str(rec.destino_assumido.para)).get("nome", rec.destino_assumido.para))], "quem": iid})
	rec.erase("parado")
	for uid in items():
		if str(items()[uid].get("portador_inst", "")) == iid:
			items()[uid].regiao = ""
	if not from.is_empty():
		_life_note(rec, "mundo", "saiu de %s com você" % region(from).get("nome", from))


## Território de uma instância agora (Estado onde está, ou "reg:<região>").
func territory_of(iid: String) -> String:
	var rec: Dictionary = instances().get(iid, {})
	if civs != null:
		var d := planet_dir(iid)
		if not d.is_empty():
			return civs.id_at(d)
	return "reg:" + str(rec.get("regiao", ""))


## Os personagens do universo como as organizações os veem (força, tags, personalidade, onde estão).
func org_people() -> Array:
	var out := []
	for iid in instances():
		var rec: Dictionary = instances()[iid]
		if bool(rec.get("bicho", false)):
			continue                     # monstro domado não entra em organização
		var d: Dictionary = rec.get("def", {})
		if d.is_empty() and registry.has(str(rec.get("def_id", ""))):
			d = registry.get_def(str(rec.def_id))
		var vida: Dictionary = d.get("vida", {})
		var pers: Dictionary = (d.get("personalidade", {}) as Dictionary).duplicate()
		pers.merge(vida.get("personalidade", {}), true)
		var ps := PropertySet.new()
		ps.from_dict(rec.get("props", {}))
		var poder := ps.num("forca", 10.0) * sqrt(maxf(1.0, ps.max_value("integridade") if ps.has("integridade") else 100.0)) / 10.0 * (1.0 + 0.25 * float((rec.get("poderes", []) as Array).size()))
		var rid := str(rec.get("regiao", ""))
		out.append({"iid": iid, "nome": str(d.get("nome", "?")), "tags": d.get("tags", []), "poder": poder, "poderes": (rec.get("poderes", []) as Array).size(),
			"territorio": territory_of(iid), "regiao": rid, "equipe": int(rec.get("equipe", 0)), "regiao_nome": str(region(rid).get("nome", rid)), "pers": pers,
			"objetivos": (vida.get("objetivos", []) as Array).map(func(o: Variant) -> String: return str(o.get("tipo", "")) if o is Dictionary else str(o)),
			"vivo": str(rec.get("estado", "ativo")) != "morto"})
	return out


## Liga o universo ao planeta: cada região ganha um lugar (perto do começo do mundo, ou onde houver
## o bioma que ela pede). Devolve região -> lugar.
func attach_planet(ws: WorldStore, center: PackedFloat64Array = PackedFloat64Array()) -> Dictionary:
	planet = ws
	_pplaces = PlanetPlaces.new(ws.planet)
	civs = Civilizations.new(ws.planet, _pplaces)
	if center.is_empty():
		var c0: Dictionary = ws.meta.get("centro_planeta", {})
		center = PlanetMath.of(c0.dir) if c0.has("dir") else ws.planet.find_spawn(ws.planet.start_direction()).direction(ws.planet.spec)
	if not ws.meta.has("centro_planeta"):
		ws.meta.centro_planeta = {"dir": PlanetMath.to_array(center)}
	_pplaces.set_fixed(ws.meta.get("regioes_planeta", {}))
	var map := PlanetRegions.assign(ws, _pplaces, regions(), center)
	_pplaces.set_fixed(map)
	points = WorldPoints.new(ws.planet, _pplaces)
	points.hidden = ws.hidden_points()
	roads = PlanetRoads.new(ws.planet, _pplaces)
	return map


## Obras do criador perto do lugar de uma região (CN-09), inteiras (menos da metade em ruínas) e
## não decorativas; `funcs` filtra pela função (a escolhida ou a dos móveis).
func builds_near_region(rid: String, funcs: Array = [], raio_m: float = 0.0) -> Array:
	if planet == null or planet.planet == null:
		return []
	var b := planet.builds()
	if b.is_empty():
		return []
	var pl := region_planet(rid)
	if pl.is_empty():
		return []
	var d := PlanetMath.of(pl.dir)
	var R := planet.planet.spec.radius()
	var lim := raio_m if raio_m > 0.0 else float(WorldBuilds.cfg().get("vida", {}).get("raio_lugar_m", 2500.0)) + float(pl.get("raio", 100.0))
	var out := []
	for o in b.obras:
		if str(o.get("modo", "fisica")) == "decorativa" or WorldBuilds.ruin_fraction(o) >= 0.5:
			continue
		if not funcs.is_empty() and not (WorldBuilds.function_of(o) in funcs):
			continue
		if PlanetMath.angle(d, PlanetMath.of(o.dir)) * R <= lim:
			out.append(o)
	return out


## Quem mora nas casas (e dorme nos quartéis) do criador perto do lugar (CN-09): gente adulta da
## região, sem casa ainda, em ordem fixa; cada casa cabe 2 por cama (ou 2 sem cama). Gravado em
## `moradias` {obra: {regiao, moradores}}; quem muda vai para a crônica. Devolve {inst: obra}.
func assign_homes(rid: String) -> Dictionary:
	if typeof(state.data.get("moradias")) != TYPE_DICTIONARY:
		state.data["moradias"] = {}
	var mor: Dictionary = state.data.moradias
	var b := planet.builds() if planet != null else null
	var vc: Dictionary = WorldBuilds.cfg().get("vida", {})
	# Casas que caíram ou sumiram e gente que morreu ou saiu: a moradia acaba.
	var alive := {}
	for x in instances_in(rid):
		alive[str(x)] = true
	for oid in mor.keys():
		var o: Dictionary = b.get_obra(str(oid)) if b != null else {}
		if o.is_empty() or WorldBuilds.ruin_fraction(o) >= 0.5:
			mor.erase(oid)
			continue
		if str(mor[oid].get("regiao", "")) == rid:
			mor[oid].moradores = (mor[oid].moradores as Array).filter(func(x: Variant) -> bool: return alive.has(str(x)))
	var housed := {}
	for oid in mor:
		for x in mor[oid].moradores:
			housed[str(x)] = str(oid)
	var houses := builds_near_region(rid, ["casa", "quartel"])
	if houses.is_empty():
		return _homes_of(rid)
	var people := []
	var sw := social()
	for x in instances_in(rid):
		var iid := str(x)
		var rec: Dictionary = instances().get(iid, {})
		if housed.has(iid) or iid == player_iid() or bool(rec.get("bicho", false)) or str(rec.get("estado", "ativo")) == "morto" or sw.age(iid) < 16.0:
			continue
		people.append(iid)
	people.sort()
	var lugar := str(region(rid).get("nome", rid))
	for o in houses:
		var oid2 := str(o.id)
		if mor.has(oid2) and str(mor[oid2].get("regiao", "")) != rid:
			continue                                # a casa já é de gente de outro lugar
		if not mor.has(oid2):
			mor[oid2] = {"regiao": rid, "moradores": []}
		var beds := 0
		for p in o.pecas:
			if str(p.get("tipo", "")) == "cama" and not bool(p.get("ruina", false)):
				beds += 1
		var per_bed := int(b.rule("moradores_por_cama")) if b != null else int(vc.get("moradores_por_cama", 2))
		var cap := beds * per_bed if beds > 0 else int(vc.get("moradores_sem_cama", 2))
		if WorldBuilds.function_of(o) == "quartel":
			cap = maxi(beds, 1)
		var f := WorldBuilds.function_of(o)
		while (mor[oid2].moradores as Array).size() < cap and not people.is_empty():
			var who := str(people.pop_front())
			(mor[oid2].moradores as Array).append(who)
			var moldes: Array = vc.get("moradia_cronica", {}).get(f, vc.get("moradia_cronica", {}).get("casa", ["{quem} foi morar perto de {lugar}."]))
			var txt := str(moldes[absi(hash(who + oid2)) % moldes.size()]).replace("{quem}", str(instances()[who].get("def", {}).get("nome", who))).replace("{lugar}", lugar)
			sw.begin_now()
			sw.chron("mudanca", txt, [who], rid, {"obra": oid2})
			sw.end_now()
	return _homes_of(rid)


func _homes_of(rid: String) -> Dictionary:
	var out := {}
	for oid in state.data.get("moradias", {}):
		var m: Dictionary = state.data.moradias[oid]
		if str(m.get("regiao", "")) == rid:
			for x in m.moradores:
				out[str(x)] = str(oid)
	return out


## Onde quem mora na obra sai de casa: em frente à porta (do lado de fora), ou na âncora da obra.
func home_door(oid: String) -> PackedFloat64Array:
	if planet == null:
		return PackedFloat64Array()
	var b := planet.builds()
	var o := b.get_obra(oid)
	if o.is_empty():
		return PackedFloat64Array()
	var cf := b.frame_of(o)
	var centre := Vector3.ZERO
	for p in o.pecas:
		centre += WorldBuilds._v3(p.pos)
	centre /= float(maxi(1, (o.pecas as Array).size()))
	for p in o.pecas:
		if str(p.get("tipo", "")) == "porta" and not bool(p.get("ruina", false)):
			var xf := WorldBuilds.piece_transform(p)
			var a := xf * Vector3(0, 0, 1.3)
			var bb := xf * Vector3(0, 0, -1.3)
			var out := a if Vector2(a.x - centre.x, a.z - centre.z).length() > Vector2(bb.x - centre.x, bb.z - centre.z).length() else bb
			return cf.to_global(Vector3(out.x, 0.0, out.z))
	return cf.to_global(Vector3.ZERO)


## A oficina do ofício perto do lugar (CN-09: o ferreiro usa a ferraria): o nome da obra ou "".
func workshop_near(rid: String, oficio: String) -> String:
	var kind := str(WorldBuilds.cfg().get("vida", {}).get("oficinas", {}).get(oficio, ""))
	if kind.is_empty():
		return ""
	var list := builds_near_region(rid, [kind])
	return str(list[0].get("nome", kind)) if not list.is_empty() else ""


## CN-09: exércitos atacam muralhas. Uma vez por semana, cada lugar do universo que tem muralha do
## criador perto e cujo Estado está em guerra pode ser atacado pelo inimigo (chance por semente). As
## peças de muralha (paredes, colunas, portas e cubos das obras físicas perto do lugar) levam o golpe
## pela dureza do material; muralha que aguenta assusta pouco a população, muralha que cai assusta
## muito. Lugar sem obra do criador não muda (a guerra dos Estados segue como antes). Tudo na
## crônica. Devolve [{tipo: "ataque", regiao, texto, quebradas, obra}].
func war_raids() -> Array:
	var out := []
	if planet == null or planet.planet == null or civs == null or planet.builds().is_empty():
		return out
	var week := int(floor(now() / (7.0 * 86400.0)))
	if int(state.data.get("ataques_semana", -1)) >= week:
		return out
	state.data["ataques_semana"] = week
	var vc: Dictionary = WorldBuilds.cfg().get("vida", {})
	var ac: Dictionary = vc.get("ataque_muralha", {})
	var wall_types: Array = vc.get("pecas_de_muralha", ["parede"])
	var b := planet.builds()
	var reg := registry
	var hard := func(mat: String) -> float: return Materials.prop(Materials.get_def(reg, mat), "dureza")
	var changed := false
	for r in regions():
		var rid := str(r.id)
		var st := Multiscale.state_of_region(self, rid)
		if st.is_empty() or (st.get("guerras", {}) as Dictionary).is_empty():
			continue
		var rng := ProcRng.new(absi(hash(rid + "|ataque|" + str(week))))
		if not rng.chance(float(ac.get("chance_semana", 0.35))):
			continue
		var foes: Array = (st.guerras as Dictionary).keys()
		foes.sort()
		var inimigo := str(civs.base(str(foes[0])).get("nome", foes[0]))
		var lugar := str(r.get("nome", rid))
		# A obra com mais peças de muralha perto do lugar recebe o ataque.
		var best: Dictionary = {}
		var best_n := 0
		for o in builds_near_region(rid):
			var n := 0
			for p in o.pecas:
				if str(p.get("tipo", "")) in wall_types and not bool(p.get("ruina", false)):
					n += 1
			if n > best_n:
				best_n = n
				best = o
		if best.is_empty():
			continue
		var key := "frases_resistiu"
		var broken := 0
		var targets := []
		for p in best.pecas:
			if str(p.get("tipo", "")) in wall_types and not bool(p.get("ruina", false)):
				targets.append(p)
		var hit: Dictionary = targets[rng.range_i(0, targets.size() - 1)]
		var g := b.frame_of(best).to_global(WorldBuilds.piece_center(hit))
		var res := b.damage_at(g, float(ac.get("raio", 6.0)), float(ac.get("energia", 320.0)), hard)
		broken = int(res.quebradas)
		changed = true
		if (res.arruinadas as Array).has(str(best.id)) or WorldBuilds.ruin_fraction(best) >= 0.5:
			key = "frases_caiu"
			Multiscale.note_violence(self, rid, 0.25)
		else:
			key = "frases_resistiu"
			Multiscale.note_violence(self, rid, maxf(0.02, 0.25 - minf(float(ac.get("protecao_max", 0.6)), float(best_n) * float(ac.get("protecao_por_peca", 0.02)))))
		var moldes: Array = ac.get(key, ["O exército de {inimigo} atacou {lugar}."])
		var txt := str(moldes[rng.range_i(0, moldes.size() - 1)]).replace("{inimigo}", inimigo).replace("{lugar}", lugar).replace("{quebradas}", str(broken))
		var sw := social()
		sw.begin_now()
		sw.chron("ataque", txt, [], rid, {"obra": str(best.get("id", "")), "quebradas": broken})
		sw.end_now()
		out.append({"tipo": "ataque", "regiao": rid, "texto": txt, "quebradas": broken, "obra": str(best.get("id", ""))})
	if changed:
		planet.save_builds()
	return out


## Obras novas do criador (com peças bastantes e função, ou postas por planta) entram na crônica
## uma vez: "Ergueu-se a Taverna perto de X." Devolve os textos.
func record_new_builds() -> Array:
	var out := []
	if planet == null or planet.planet == null:
		return out
	var b := planet.builds()
	var vc: Dictionary = WorldBuilds.cfg().get("vida", {})
	if typeof(state.data.get("obras_na_cronica")) != TYPE_DICTIONARY:
		state.data["obras_na_cronica"] = {}
	var seen: Dictionary = state.data.obras_na_cronica
	var R := planet.planet.spec.radius()
	for o in b.obras:
		var oid := str(o.id)
		if seen.has(oid) or str(o.get("modo", "fisica")) == "decorativa":
			continue
		if (o.pecas as Array).size() < int(vc.get("construcao_minimo_pecas", 6)) or WorldBuilds.function_of(o).is_empty():
			continue
		seen[oid] = day()
		var d := PlanetMath.of(o.dir)
		var lugar := "do nada"
		var best := INF
		for r in regions():
			var pl := region_planet(str(r.id))
			if pl.is_empty():
				continue
			var dist := PlanetMath.angle(d, PlanetMath.of(pl.dir)) * R
			if dist < best:
				best = dist
				lugar = str(r.get("nome", r.id))
		if best > 20000.0:
			lugar = str(planet.planet.hierarchy.subregion_of(d).nome)
		var moldes: Array = vc.get("construcao_cronica", ["Ergueu-se {obra} perto de {lugar}."])
		var txt := str(moldes[absi(hash(oid)) % moldes.size()]).replace("{obra}", str(o.get("nome", "uma construção"))).replace("{lugar}", lugar)
		var sw := social()
		sw.begin_now()
		sw.chron("construcao", txt, [], "", {"obra": oid})
		sw.end_now()
		out.append(txt)
	return out


# ------------------------------------------------------------------ editor de lugares (FM-09)

## Muda nome, descrição, área (raio em m) e ligações de um lugar do universo. As ligações valem
## para os dois lados. Fica no estado do universo (e o nome também no lugar do planeta). Devolve
## {ok, erro?, mudou: [campos]}.
func edit_place(rid: String, changes: Dictionary) -> Dictionary:
	if region(rid).is_empty():
		return {"ok": false, "erro": "lugar desconhecido"}
	if typeof(state.data.get("lugares_editados")) != TYPE_DICTIONARY:
		state.data["lugares_editados"] = {}
	var ed: Dictionary = state.data.lugares_editados
	var e: Dictionary = (ed.get(rid, {}) as Dictionary).duplicate(true)
	var old := region(rid)
	var did := []
	if changes.has("nome"):
		var n := str(changes.nome).strip_edges()
		if n.is_empty() or n.length() > 60:
			return {"ok": false, "erro": "o nome precisa ter de 1 a 60 letras"}
		if n != str(old.get("nome", "")):
			e.nome = n
			did.append("nome")
	if changes.has("descricao"):
		var dsc := str(changes.descricao).strip_edges()
		if dsc.length() > 2000:
			return {"ok": false, "erro": "descrição com mais de 2000 letras"}
		if dsc != str(old.get("descricao", "")):
			e.descricao = dsc
			did.append("descricao")
	if changes.has("raio_m"):
		var rr := float(changes.raio_m)
		if rr < 30.0 or rr > 20000.0:
			return {"ok": false, "erro": "a área precisa ter raio de 30 m a 20 km"}
		e.raio_m = rr
		did.append("raio_m")
	var links_change := {}
	if changes.has("ligacoes"):
		var want := {}
		for x in changes.ligacoes:
			var o := str(x)
			if o == rid or region(o).is_empty():
				return {"ok": false, "erro": "ligação com lugar que não existe: %s" % o}
			want[o] = true
		var had := {}
		for x in old.get("ligacoes", []):
			had[str(x)] = true
		for o in want:
			if not had.has(o):
				links_change[o] = true
		for o in had:
			if not want.has(o):
				links_change[o] = false
		var lst: Array = want.keys()
		lst.sort()
		e.ligacoes = lst
		if not links_change.is_empty():
			did.append("ligacoes")
	ed[rid] = e
	# As ligações são dos dois lados.
	for o in links_change:
		var eo: Dictionary = (ed.get(o, {}) as Dictionary).duplicate(true)
		var cur: Array = (eo.get("ligacoes", region(o).get("ligacoes", [])) as Array).duplicate()
		if bool(links_change[o]) and not rid in cur:
			cur.append(rid)
		elif not bool(links_change[o]):
			cur.erase(rid)
		cur.sort()
		eo.ligacoes = cur
		ed[o] = eo
	# O lugar do planeta mostra o nome novo e a área nova.
	if planet != null and planet.meta.get("regioes_planeta", {}).has(rid):
		var pl: Dictionary = planet.meta.regioes_planeta[rid]
		if e.has("nome"):
			pl.nome = str(e.nome)
			pl.nome_lugar = str(e.nome)        # o planeta inteiro (mapa, pontos, cidade) usa o nome novo
		if e.has("raio_m"):
			pl.raio = float(e.raio_m)
		planet.save_meta()
	if "nome" in did:
		state.add_chronicle({"dia": day(), "tipo": "lugar", "texto": "%s passou a se chamar %s." % [str(old.get("nome", rid)), str(e.nome)]})
	for o in links_change:
		if bool(links_change[o]):
			state.add_chronicle({"dia": day(), "tipo": "lugar", "texto": "Abriu-se um caminho entre %s e %s." % [str(region(rid).get("nome", rid)), str(region(o).get("nome", o))]})
	return {"ok": true, "mudou": did}


## Muda o lugar do planeta de uma região (FM-09: mover). A região passa a ocupar a célula de lugar do
## ponto novo; quem mora nela vai junto (as posições são relativas ao lugar). Não move a região que
## está carregada de corpo inteiro (`live`). Devolve {ok, erro?, lugar}.
func move_place(rid: String, d: PackedFloat64Array, live: Dictionary = {}) -> Dictionary:
	if planet == null or planet.planet == null:
		return {"ok": false, "erro": "este universo não está num planeta"}
	if region(rid).is_empty():
		return {"ok": false, "erro": "lugar desconhecido"}
	if live.has(rid):
		return {"ok": false, "erro": "afaste-se do lugar (mais de 1 km) antes de mudá-lo de posição"}
	var map: Dictionary = planet.meta.get("regioes_planeta", {})
	if not map.has(rid):
		return {"ok": false, "erro": "o lugar ainda não tem posição no planeta"}
	var k := PlanetPlaces.cell_key(d)
	for o in map:
		if str(o) != rid and str(map[o].get("id", "")) == "pl_%d" % k:
			return {"ok": false, "erro": "já há outro lugar do universo ali (%s)" % str(region(str(o)).get("nome", o))}
	var pl: Dictionary = (map[rid] as Dictionary).duplicate(true)
	var h := planet.planet.height_dir(d)
	if h < 0.0:
		return {"ok": false, "erro": "o ponto novo fica no mar"}
	pl.id = "pl_%d" % k
	pl.dir = PlanetMath.to_array(d)
	pl.altura = h
	pl.planeta = PlanetCoord.from_global(planet.planet.spec, PlanetMath.scale(d, planet.planet.spec.radius() + h)).to_dict()
	pl.bioma = planet.planet.gen.biome(d, h)
	pl.movido = true
	map[rid] = pl
	planet.meta.regioes_planeta = map
	planet.save_meta()
	if _pplaces != null:
		_pplaces.set_fixed(map)
	state.add_chronicle({"dia": day(), "tipo": "lugar", "texto": "%s mudou de lugar." % str(region(rid).get("nome", rid))})
	return {"ok": true, "lugar": pl}


## As regiões ligadas entre si (FM-09) — para a viagem e o mapa.
func linked(a: String, b: String) -> bool:
	return b in (region(a).get("ligacoes", []) as Array)


## Uma construção do criador passou da metade em ruínas (CN-04): vai para a crônica. Devolve o texto.
func record_ruin(nome: String, d: PackedFloat64Array) -> String:
	var onde := "no mundo"
	if planet != null and planet.planet != null:
		onde = "em %s" % str(planet.planet.hierarchy.subregion_of(d).nome)
	var moldes: Array = WorldBuilds.cfg().get("ruinas_cronica", ["{obra} {onde} ficou em ruínas."])
	var rng := ProcRng.new(absi(hash(nome + str(d))))
	var text := str(rng.pick(moldes)).replace("{obra}", nome).replace("{onde}", onde)
	var sw := social()
	sw.begin_now()
	sw.chron("destruicao", text, [], "", {"obra": nome})
	sw.end_now()
	return text


## Quem joga achou um ponto de interesse. Fica gravado no universo (`achados`); os grandes e os
## extraordinários vão para a crônica. Devolve {novo, texto}.
func discover(p: Dictionary, who_name: String, who_iid: String = "") -> Dictionary:
	if typeof(state.data.get("achados")) != TYPE_DICTIONARY:
		state.data["achados"] = {}
	var id := str(p.get("id", ""))
	if id.is_empty() or (state.data.achados as Dictionary).has(id):
		return {"novo": false, "texto": ""}
	var onde := str(p.get("perto_de", ""))
	if planet != null and planet.planet != null:
		var d := PlanetMath.of(p.dir)
		onde = ("perto de %s" % onde) if not onde.is_empty() else "em %s" % str(planet.planet.hierarchy.subregion_of(d).nome)
	elif not onde.is_empty():
		onde = "perto de %s" % onde
	else:
		onde = "no mundo"
	var moldes: Array = WorldPoints.cfg().get("achados", ["{quem} achou {onde}: {ponto}."])
	var rng := ProcRng.new(absi(hash(id)))
	var text := str(rng.pick(moldes)).replace("{quem}", who_name).replace("{ponto}", str(p.get("rotulo", "algo"))).replace("{onde}", onde)
	state.data.achados[id] = {"tipo": str(p.get("tipo", "")), "rotulo": str(p.get("rotulo", "")), "escala": str(p.get("escala", "")), "dia": day(), "dir": p.get("dir", []), "onde": onde}
	if str(p.get("escala", "")) in ["grande", "extraordinario"]:
		var sw := social()
		sw.begin_now()
		sw.chron("descoberta", text, [who_iid] if not who_iid.is_empty() else [], "", {"ponto": id})
		sw.end_now()
	return {"novo": true, "texto": text}


func planet_places() -> PlanetPlaces:
	return _pplaces


## O lugar da região no planeta ({dir, planeta, nome…}) ou vazio.
func region_planet(rid: String) -> Dictionary:
	if planet == null:
		return {}
	return planet.meta.get("regioes_planeta", {}).get(rid, {})


## Os meios que esta instância pode usar, com a velocidade de cruzeiro de cada um (m/s).
func travel_means(rec: Dictionary) -> Array:
	var list: Array = universe_def().get("regras", {}).get("meios_viagem", MEIOS_PADRAO)
	var ps := PropertySet.new()
	ps.from_dict(rec.get("props", {}))
	var out := []
	for m in list:
		var md: Dictionary = m
		var req := str(md.get("requer", ""))
		if not req.is_empty() and not (ps.has(req) and ps.num(req) > 0.0):
			continue
		var spd := float(md.get("velocidade", 1.0))
		if md.has("propriedade"):
			spd = (ps.num(str(md.propriedade)) if ps.has(str(md.propriedade)) else float(md.get("padrao", 1.0))) * float(md.get("fator", 1.0))
		elif str(md.get("escala_por", "")) == "velocidade":
			var v := ps.num("velocidade", 6.2) if ps.has("velocidade") else 6.2
			spd *= clampf(v / 6.2, 0.6, 3.0)
		if spd <= 0.0:
			continue
		var c := md.duplicate(true)
		c.velocidade_ms = spd
		out.append(c)
	return out


## Áreas que o universo marcou como intransitáveis (desastre, guerra, barreira): {id, centro, raio_m,
## meios, motivo, desde}. Quem está viajando e chega nelas muda o caminho.
func blockades() -> Array:
	if not state.data.has("bloqueios"):
		state.data.bloqueios = []
	return state.data.bloqueios


func add_blockade(centro: PackedFloat64Array, raio_m: float, motivo: String, meios: Array = ["terra"]) -> String:
	var id := "bl_%d_%d" % [int(now()), blockades().size()]
	blockades().append({"id": id, "centro": PlanetMath.to_array(PlanetMath.normalized(centro)), "raio_m": raio_m, "meios": meios, "motivo": motivo, "desde": now()})
	state.add_chronicle({"dia": day(), "tipo": "bloqueio", "texto": "Área intransitável (%.0f km): %s" % [raio_m / 1000.0, motivo]})
	return id


func remove_blockade(id: String) -> void:
	state.data.bloqueios = blockades().filter(func(b: Dictionary) -> bool: return str(b.get("id", "")) != id)


## Onde a instância está no planeta (direção unitária): no lugar da região, no ponto da viagem ou
## onde parou. Vazio se o universo não está num planeta.
func planet_dir(iid: String) -> PackedFloat64Array:
	var rec: Dictionary = instances().get(iid, {})
	if planet == null or rec.is_empty():
		return PackedFloat64Array()
	if rec.has("viagem") and bool(rec.viagem.get("planeta", false)):
		return PlanetRoute.point_at(planet.planet.spec, rec.viagem.rota, float(rec.viagem.progresso)).dir
	if rec.has("parado"):
		return PlanetMath.of(rec.parado.dir)
	if rec.has("mundo") and str(rec.get("regiao", "")).is_empty():
		return PlanetMath.of(rec.mundo.dir)
	var pl := region_planet(str(rec.get("regiao", "")))
	return PlanetMath.of(pl.dir) if pl.has("dir") else PackedFloat64Array()


## Planeja: avalia os meios (rota de cada um e quanto tempo leva) e fica com o mais rápido possível.
func plan_planet_trip(rec: Dictionary, a: PackedFloat64Array, b: PackedFloat64Array, ligado: bool = false) -> Dictionary:
	var tried := []
	var best := {}
	for m in travel_means(rec):
		var pr := PlanetRoute.new(planet.planet, str(m.get("meio", "terra")), blockades())
		var r := pr.plan(a, b)
		# FM-09: lugares ligados pelo criador têm caminho conhecido (anda como em estrada).
		if ligado and str(m.get("meio", "terra")) == "terra" and bool(r.get("ok", false)):
			r = r.duplicate()
			r.por_estrada = true
		# A pé ou a cavalo: pela rede de estradas, quando sai mais rápido (FM-10).
		if str(m.get("meio", "terra")) == "terra" and roads != null:
			var rr := roads.route(a, b)
			if bool(rr.ok):
				var hr := float(rr.comprimento) / (float(m.velocidade_ms) * PlanetRoads.VELOCIDADE_MULT) / 3600.0
				if not bool(r.ok) or hr < float(r.comprimento) / float(m.velocidade_ms) / 3600.0:
					r = {"ok": true, "pontos": rr.pontos, "comprimento": float(rr.comprimento), "por_estrada": true}
		if not bool(r.ok):
			tried.append({"meio": str(m.id), "nome": str(m.get("nome", m.id)), "ok": false, "motivo": "sem caminho" if str(r.get("motivo", "")) == "sem_caminho" else "rota longa demais para planejar"})
			continue
		var vel := float(m.velocidade_ms) * (PlanetRoads.VELOCIDADE_MULT if bool(r.get("por_estrada", false)) else 1.0)
		var hours := float(r.comprimento) / vel / 3600.0
		tried.append({"meio": str(m.id), "nome": str(m.get("nome", m.id)) + (" (pela estrada)" if bool(r.get("por_estrada", false)) else ""), "ok": true, "horas": hours, "km": float(r.comprimento) / 1000.0})
		if best.is_empty() or hours < float(best.horas):
			best = {"meio": m, "rota": r, "horas": hours}
	best.avaliados = tried
	return best


func _means_text(tried: Array) -> String:
	var parts := []
	for t in tried:
		parts.append("%s: %s" % [t.nome, duration_text(float(t.horas)) if bool(t.ok) else str(t.motivo)])
	return "; ".join(parts)


func _start_planet_travel(iid: String, to_rid: String, motivo: String) -> Dictionary:
	var rec: Dictionary = instances()[iid]
	var from := str(rec.get("regiao", ""))
	if from == to_rid:
		return {"ok": false, "erro": "já está lá"}
	var a := planet_dir(iid)
	var dest := region_planet(to_rid)
	if a.is_empty() or dest.is_empty():
		return {"ok": false, "erro": "região sem lugar no planeta"}
	var plan := plan_planet_trip(rec, a, PlanetMath.of(dest.dir), linked(from, to_rid))
	if not plan.has("meio"):
		var why := "não há caminho de %s até %s (%s)" % [region(from).get("nome", "onde está") if not from.is_empty() else "onde está", region(to_rid).get("nome", to_rid), _means_text(plan.avaliados)]
		return {"ok": false, "erro": why, "avaliados": plan.avaliados}
	var m: Dictionary = plan.meio
	var r: Dictionary = plan.rota
	rec.viagem = {"planeta": true, "de": from, "para": to_rid, "rota": r.pontos, "progresso": 0.0, "comprimento": float(r.comprimento),
		"velocidade": float(m.velocidade_ms) * (PlanetRoads.VELOCIDADE_MULT if bool(r.get("por_estrada", false)) else 1.0), "por_estrada": bool(r.get("por_estrada", false)), "meio": str(m.id), "meio_nome": str(m.get("nome", m.id)), "tipo_meio": str(m.get("meio", "terra")),
		"inicio": now(), "planejada_em": now(), "motivo": motivo, "avaliados": plan.avaliados, "replanos": 0}
	rec.regiao = ""
	rec.erase("parado")
	for uid in items():
		if str(items()[uid].get("portador_inst", "")) == iid:
			items()[uid].regiao = ""
	var nome := str(rec.get("def", {}).get("nome", "?"))
	var txt := "%s partiu de %s para %s %s (%.0f km, cerca de %s)%s" % [nome, region(from).get("nome", "onde estava") if not from.is_empty() else "onde estava",
		region(to_rid).get("nome", to_rid), str(m.get("nome", m.id)), float(r.comprimento) / 1000.0, duration_text(float(plan.horas)), (": " + motivo) if not motivo.is_empty() else ""]
	state.add_chronicle({"dia": day(), "tipo": "viagem", "texto": txt, "quem": iid})
	_life_note(rec, "viagem", txt)
	return {"ok": true, "horas": float(plan.horas), "km": float(r.comprimento) / 1000.0, "meio": str(m.id), "avaliados": plan.avaliados}


## Anda `seconds` de viagem pelo planeta: para antes de uma área bloqueada e refaz o caminho dali;
## sem caminho, volta para casa; sem caminho de volta, fica onde está (fracasso registrado).
## Devolve true se chegou.
func _advance_planet_travel(iid: String, seconds: float) -> bool:
	var spec := planet.planet.spec
	var guard := 0
	while seconds > 0.0 and guard < 8:
		guard += 1
		var rec: Dictionary = instances()[iid]
		var v: Dictionary = rec.viagem
		var p0 := float(v.progresso)
		var p1 := minf(p0 + float(v.velocidade) * seconds, float(v.comprimento))
		var hit := -1.0
		var hit_bl := {}
		for bl in blockades():
			if not str(v.get("tipo_meio", "terra")) in (bl.get("meios", ["terra"]) as Array):
				continue
			var d := PlanetRoute.first_block(spec, v.rota, p0, p1, bl)
			if d >= 0.0 and (hit < 0.0 or d < hit):
				hit = d
				hit_bl = bl
		if hit < 0.0:
			v.progresso = p1
			if p1 >= float(v.comprimento) - 0.01:
				arrive(iid)
				return true
			return false
		# Chegou na beira do bloqueio: para um pouco antes e refaz o caminho dali.
		if hit <= p0 + 0.5 and float(v.get("planejada_em", -1.0)) == now() and int(v.get("replanos", 0)) > 0:
			hit_bl = hit_bl.duplicate()
			hit_bl.motivo = str(hit_bl.get("motivo", "área bloqueada")) + " (cercado)"
			_strand(iid, PlanetRoute.point_at(spec, v.rota, p0).dir, hit_bl)
			return false
		var stop := maxf(p0, hit - minf(float(hit_bl.raio_m) * 0.25, 2000.0))
		seconds -= (stop - p0) / float(v.velocidade)
		v.progresso = stop
		if not _replan_planet(iid, hit_bl):
			return false
	return false


func _replan_planet(iid: String, bl: Dictionary) -> bool:
	var rec: Dictionary = instances()[iid]
	var v: Dictionary = rec.viagem
	var here := planet_dir(iid)
	var nome := str(rec.get("def", {}).get("nome", "?"))
	var to := str(v.para)
	var dest := region_planet(to)
	var plan := plan_planet_trip(rec, here, PlanetMath.of(dest.dir))
	if plan.has("meio"):
		_set_route(v, plan)
		var txt := "%s encontrou o caminho fechado (%s) e mudou o percurso para %s: %s" % [nome, bl.get("motivo", "área bloqueada"), region(to).get("nome", to), _means_text(plan.avaliados)]
		state.add_chronicle({"dia": day(), "tipo": "desvio", "texto": txt, "quem": iid})
		_life_note(rec, "desvio", txt)
		return true
	var home := str(v.de)
	if not home.is_empty() and home != to and not region_planet(home).is_empty():
		var back := plan_planet_trip(rec, here, PlanetMath.of(region_planet(home).dir))
		if back.has("meio"):
			_set_route(v, back)
			v.para = home
			v.de = ""
			v.motivo = "desistiu de ir a %s e volta para casa" % region(to).get("nome", to)
			var txt2 := "%s não achou outro caminho para %s (%s) e voltou para %s" % [nome, region(to).get("nome", to), bl.get("motivo", "área bloqueada"), region(home).get("nome", home)]
			state.add_chronicle({"dia": day(), "tipo": "fracasso", "texto": txt2, "quem": iid})
			_life_note(rec, "fracasso", txt2)
			return true
	_strand(iid, here, bl)
	return false


## Nenhum caminho: fica onde está (posição persistente fora de qualquer região).
func _strand(iid: String, here: PackedFloat64Array, bl: Dictionary) -> void:
	var rec: Dictionary = instances()[iid]
	var to := str(rec.viagem.get("para", ""))
	var nome := str(rec.get("def", {}).get("nome", "?"))
	rec.parado = {"dir": PlanetMath.to_array(here), "motivo": str(bl.get("motivo", "área bloqueada")), "desde": now(), "queria_ir": to}
	rec.erase("viagem")
	var txt3 := "%s ficou preso no caminho para %s: %s" % [nome, region(to).get("nome", to), bl.get("motivo", "área bloqueada")]
	state.add_chronicle({"dia": day(), "tipo": "fracasso", "texto": txt3, "quem": iid})
	_life_note(rec, "fracasso", txt3)


## Refaz o caminho de quem está viajando a partir de `here` (o criador o levou para outro ponto,
## ou ele mesmo desviou). Mantém o destino; registra o motivo.
func replan_from(iid: String, here: PackedFloat64Array, motivo: String) -> bool:
	var rec: Dictionary = instances().get(iid, {})
	if planet == null or not rec.has("viagem"):
		return false
	var v: Dictionary = rec.viagem
	var to := str(v.para)
	var plan := plan_planet_trip(rec, here, PlanetMath.of(region_planet(to).dir))
	if not plan.has("meio"):
		return false
	_set_route(v, plan)
	var txt := "%s %s: novo caminho para %s (%s)" % [rec.get("def", {}).get("nome", "?"), motivo, region(to).get("nome", to), _means_text(plan.avaliados)]
	state.add_chronicle({"dia": day(), "tipo": "desvio", "texto": txt, "quem": iid})
	_life_note(rec, "desvio", txt)
	return true


func _set_route(v: Dictionary, plan: Dictionary) -> void:
	var m: Dictionary = plan.meio
	v.rota = plan.rota.pontos
	v.progresso = 0.0
	v.comprimento = float(plan.rota.comprimento)
	v.velocidade = float(m.velocidade_ms)
	v.meio = str(m.id)
	v.meio_nome = str(m.get("nome", m.id))
	v.tipo_meio = str(m.get("meio", "terra"))
	v.planejada_em = now()
	v.avaliados = plan.avaliados
	v.replanos = int(v.get("replanos", 0)) + 1


func _life_note(rec: Dictionary, kind: String, txt: String) -> void:
	var vida: Dictionary = rec.get("vida", {})
	if vida.is_empty():
		return
	var cr: Array = vida.get("cronica", [])
	cr.append({"t": now(), "tipo": kind, "texto": txt})
	vida.cronica = cr


## Partidas pelos objetivos (sem onisciência: só o que é conhecido de ouvir falar — quem é
## famoso pela técnica — ou a vontade de conhecer). Registra o motivo.
func travel_decisions(hours: float, rng: RandomNumberGenerator, skip_regions: Dictionary = {}) -> Array:
	var started := []
	var days := hours / 24.0
	if days <= 0.0 or regions().size() < 2:
		return started
	for iid in instances().keys():
		var rec: Dictionary = instances()[iid]
		if skip_regions.has(str(rec.get("regiao", ""))) or str(iid) == player_iid():
			continue                    # de corpo inteiro perto de você agora, ou você mesmo
		if rec.has("parado") and not rec.has("viagem") and planet != null and rng.randf() < 1.0 - pow(0.8, days):
			var want := str(rec.parado.get("queria_ir", ""))
			if not region(want).is_empty() and bool(start_travel(str(iid), want, "tenta de novo chegar a %s" % region(want).get("nome", want)).ok):
				started.append(iid)
			continue
		if rec.has("viagem") or str(rec.get("estado", "ativo")) != "ativo" or str(rec.get("regiao", "")).is_empty():
			continue
		var goals: Array = rec.get("def", {}).get("vida", {}).get("objetivos", [])
		var here := str(rec.regiao)
		for g in goals:
			var kind := str(g.get("tipo", ""))
			if kind == "encontrar_mentor" and str(rec.get("vida", {}).get("mestre", "")).is_empty():
				var mine := _num(rec, "tecnica")
				var best_rid := ""
				var best_who := ""
				var best_t := mine + 15.0
				var local_ok := false
				for other in instances():
					if other == iid or instances()[other].has("viagem"):
						continue
					var t := _num(instances()[other], "tecnica")
					if t >= mine + 15.0 and str(instances()[other].get("regiao", "")) == here:
						local_ok = true
					if t > best_t and str(instances()[other].get("regiao", "")) != here:
						best_t = t
						best_rid = str(instances()[other].regiao)
						best_who = str(instances()[other].get("def", {}).get("nome", "?"))
				if not local_ok and not best_rid.is_empty() and rng.randf() < 1.0 - pow(0.75, days):
					var r := start_travel(iid, best_rid, "procura um mestre — ouviu falar de %s, em %s" % [best_who, region(best_rid).get("nome", best_rid)])
					if r.ok:
						started.append(iid)
						break
			elif kind == "explorar" and rng.randf() < 1.0 - pow(0.97, days):
				var opts := regions().filter(func(r: Dictionary) -> bool: return str(r.id) != here)
				var dest: Dictionary = opts[rng.randi() % opts.size()]
				var r2 := start_travel(iid, str(dest.id), "quer conhecer %s" % dest.get("nome", dest.id))
				if r2.ok:
					started.append(iid)
					break
	return started


func _num(rec: Dictionary, key: String) -> float:
	var ps := PropertySet.new()
	ps.from_dict(rec.get("props", {}))
	return ps.num(key) if ps.has(key) else 0.0


## Avança até um acontecimento agendado (ou no máximo "max_days"). Devolve os dias avançados.
func advance_until_event(max_days: int = 3650) -> int:
	var next_day := -1
	for s in state.data.get("agendados", []):
		var dd := int(s.get("dia", 0))
		if next_day < 0 or dd < next_day:
			next_day = dd
	var days := clampi((next_day - day()) if next_day >= 0 else max_days, 0, max_days)
	if days > 0:
		advance(days * 24.0)
	return days


# ------------------------------------------------------------------ técnicas propostas (seção 21)

## Técnicas descobertas que esperam a aprovação do criador: [{poder, app}].
func pending_techniques(iid: String) -> Array:
	var out := []
	var pend: Dictionary = instances().get(iid, {}).get("evolucao", {}).get("pendentes", {})
	for pid in pend:
		for app in pend[pid]:
			out.append({"poder": str(pid), "app": app})
	return out


func decide_technique(iid: String, pid: String, app_id: String, accept: bool) -> bool:
	var evo: Dictionary = instances().get(iid, {}).get("evolucao", {})
	var pend: Array = evo.get("pendentes", {}).get(pid, [])
	for i in pend.size():
		if str(pend[i].get("id", "")) != app_id:
			continue
		var app: Dictionary = pend[i]
		pend.remove_at(i)
		if accept:
			if not evo.has("aplicacoes"):
				evo.aplicacoes = {}
			var lst: Array = evo.aplicacoes.get(pid, [])
			lst.append(app)
			evo.aplicacoes[pid] = lst
			(evo.hist as Array).append({"t": 0.0, "tipo": "aplicacao", "chave": app_id, "para": str(app.get("nome", "")), "motivo": "aprovada pelo criador"})
		return true
	return false


# ------------------------------------------------------------------ definição × instância (seção 34)

## Instâncias cuja definição na biblioteca mudou depois que elas nasceram.
func outdated() -> Array:
	var out := []
	for iid in instances():
		var rec: Dictionary = instances()[iid]
		var lib := registry.get_def(str(rec.get("def_id", "")))
		if not lib.is_empty() and int(lib.get("revision", 1)) > int(rec.get("def_rev", 1)):
			out.append(str(iid))
	return out


## Aplica à instância só os campos escolhidos da definição nova (corpo, poderes, evolucao, vida,
## propriedades). Nada mais muda: anos de evolução continuam.
func apply_definition(iid: String, fields: Array) -> bool:
	var rec: Dictionary = instances().get(iid, {})
	var lib := registry.get_def(str(rec.get("def_id", "")))
	if rec.is_empty() or lib.is_empty():
		return false
	var d: Dictionary = rec.def
	for f in fields:
		if lib.has(f):
			var v: Variant = lib[f]
			d[f] = v.duplicate(true) if (v is Dictionary or v is Array) else v
	rec.def = d
	rec.def_rev = int(lib.get("revision", 1))
	return true


## Variante: a instância vira uma definição nova na biblioteca (com o estado atual como base).
func make_variant(iid: String, nome: String) -> Dictionary:
	var rec: Dictionary = instances().get(iid, {})
	if rec.is_empty():
		return {}
	var d: Dictionary = (rec.def as Dictionary).duplicate(true)
	d.id = ForjaUUID.v4()
	d.nome = nome
	d.variante_de = str(rec.get("def_id", ""))
	d.origem = "autoral"   # você decidiu guardar: é sua, mesmo vinda de um exemplo
	var props: Dictionary = d.get("propriedades", {})
	var ps: Dictionary = rec.get("props", {}).get("base", {})
	for k in ps:
		var cur: Variant = props.get(k, {})
		if typeof(cur) == TYPE_DICTIONARY:
			(cur as Dictionary).base = ps[k]
			props[k] = cur
	d.propriedades = props
	var r := registry.save_def(d)
	return d if r.ok else {}


## Realidade alternativa de verdade: um universo novo na biblioteca (a definição copiada, "X —
## nome"), o estado de hoje (instâncias, itens, crônica, vida social…) e o planeta com o que mudou
## nele. Abre pelo seletor do Meu Universo como qualquer universo; o original não muda.
func fork_universe(nome: String, root: String = "user://forja/universos") -> Dictionary:
	var n := nome.strip_edges()
	if n.is_empty():
		return {"ok": false, "erro": "dê um nome à realidade"}
	var src := registry.get_def(universe_id)
	var d := registry.duplicate_def(universe_id, "%s — %s" % [str(src.get("nome", universe_id)), n])
	if d.is_empty():
		return {"ok": false, "erro": "universo sem definição"}
	d.realidade_de = universe_id
	d.realidade_dia = day()
	var r := registry.save_def(d)
	if not bool(r.ok):
		return {"ok": false, "erro": str(r.get("erro", ""))}
	var new_id := str(d.id)
	var alt := fork(new_id, root)
	var err := alt.save()
	if err != OK:
		return {"ok": false, "erro": error_string(err)}
	var wsrc := ProjectSettings.globalize_path(WorldStore.dir_for(universe_id, root))
	if DirAccess.dir_exists_absolute(wsrc):
		_copy_dir(wsrc, ProjectSettings.globalize_path(WorldStore.dir_for(new_id, root)))
	return {"ok": true, "id": new_id, "nome": str(d.nome)}


static func _copy_dir(src: String, dst: String) -> void:
	DirAccess.make_dir_recursive_absolute(dst)
	var dir := DirAccess.open(src)
	if dir == null:
		return
	for f in dir.get_files():
		DirAccess.copy_absolute(src.path_join(f), dst.path_join(f))
	for sub in dir.get_directories():
		_copy_dir(src.path_join(sub), dst.path_join(sub))


## Realidade alternativa: cópia completa do universo com ancestralidade. O original não muda.
func fork(new_universe_id: String, root: String = "user://forja/universos") -> UniverseSession:
	var s := UniverseSession.new()
	s.registry = registry
	s.universe_id = universe_id
	s.state = UniverseState.new(UniverseState.dir_for(new_universe_id, root).path_join("estado.json"))
	s.state.data = state.data.duplicate(true)
	s.state.data.ancestral = {"universo": universe_id, "dia": day(), "relogio": now()}
	s.state.add_chronicle({"dia": day(), "tipo": "realidade", "texto": "Esta realidade se separou de %s no dia %d" % [universe_id, day()]})
	return s
