class_name PlanetPresence
extends RefCounted
## O universo vivo em volta de quem joga no PLANETA (nível A ↔ C da Era dos Universos Vivos, no
## Projeto Júpiter). Quem mora numa região aparece de corpo inteiro quando você chega perto do lugar
## dela; quem está viajando aparece no ponto da rota onde estaria agora e segue andando (ou voando)
## pela física; ao se afastar, volta a ser só dado, com tudo o que fez gravado no universo. O relógio
## do universo anda com o jogo e as viagens longe de você andam nos dados. Nada aqui desenha: o
## PlanetMode só chama `tick` e mostra o que aconteceu.

const REGION_IN := 650.0
const REGION_OUT := 1000.0
const TRAV_IN := 600.0
const TRAV_OUT := 950.0
const FLY_ALT := 150.0

var session: UniverseSession
var world: SimWorld
var frame: LocalFrame
var spec: PlanetSpec
var live := {}          # região -> deslocamento local do lugar (Vector3)
var bodies := {}        # instância viajando de corpo inteiro -> EntityState
var _t := 99.0
var after_unload: Callable            # chamado depois que uma região sai do mundo (o que você levou dela é regravado)


func _init(s: UniverseSession, w: SimWorld, fr: LocalFrame) -> void:
	session = s
	world = w
	frame = fr
	spec = s.planet.planet.spec


## A origem física mudou (o mundo já foi transformado): os deslocamentos guardados também.
func rebase(t: Transform3D, fr: LocalFrame) -> void:
	frame = fr
	for rid in live:
		live[rid] = t * (live[rid] as Vector3)


## Posição local de uma direção do planeta, no chão (ou `above` metros acima dele).
func local_of(d: PackedFloat64Array, above: float = 0.0) -> Vector3:
	var l := frame.to_local(PlanetMath.scale(d, spec.radius()))
	l.y = world.ground_at(l.x, l.z) + above
	return l


## Um passo do jogo. Devolve os acontecimentos para a interface: [{tipo: "chegada"|"apareceu"…}].
## `scale`: quantos segundos do universo passam por segundo de jogo (o relógio e as viagens nos
## dados andam nessa escala; os corpos de perto andam pela física).
func tick(dt: float, focus: Vector3, scale: float = 1.0) -> Array:
	var out := []
	session._advance_clock(dt * scale)
	for iid in session.advance_travel(dt * scale, bodies):
		out.append(_on_arrived(str(iid)))
	out.append_array(_drive())
	_t += dt
	if _t >= 1.0:
		_t = 0.0
		out.append_array(stream(focus))
	return out


## Quem entra e sai do corpo inteiro, pela distância até `focus` (posição local de quem joga).
func stream(focus: Vector3) -> Array:
	var out := []
	for r in session.regions():
		var rid := str(r.id)
		var pl := session.region_planet(rid)
		if pl.is_empty():
			continue
		var off := local_of(PlanetMath.of(pl.dir))
		var d := Vector2(off.x - focus.x, off.z - focus.z).length()
		if not live.has(rid) and d < REGION_IN and absf(off.y - focus.y) < 3000.0:
			var by := session.load_region_at(world, rid, off)
			_place_residents(rid, by)
			live[rid] = off
			out.append({"tipo": "regiao", "regiao": rid, "quantos": session.instances_in(rid).size()})
		elif live.has(rid) and d > REGION_OUT:
			var res := session.save_region_world(world, rid, live[rid])
			for e in res.entidades:
				world.remove_entity(e)
			world.items.forget(res.itens)
			live.erase(rid)
			if after_unload.is_valid():
				after_unload.call()
	for iid in session.travelers():
		if bodies.has(iid):
			var e: EntityState = bodies[iid]
			if Vector2(e.position.x - focus.x, e.position.z - focus.z).length() > TRAV_OUT:
				park(str(iid))
			continue
		var v: Dictionary = session.instances()[iid].viagem
		if not bool(v.get("planeta", false)):
			continue
		var flying := str(v.get("tipo_meio", "terra")) == "ar"
		var p := local_of(session.planet_dir(str(iid)), FLY_ALT if flying else 0.05)
		if Vector2(p.x - focus.x, p.z - focus.z).length() > TRAV_IN or absf(p.y - focus.y) > 4000.0:
			continue
		var e2 := _materialize(str(iid), p, flying)
		if e2 != null:
			out.append({"tipo": "viajante", "inst": iid, "nome": e2.nome})
	return out


## CN-09: quem mora nas casas do criador aparece saindo de casa (em frente à porta).
func _place_residents(rid: String, by: Dictionary) -> void:
	var homes := session.assign_homes(rid)
	for iid in homes:
		if not by.has(iid):
			continue
		var door := session.home_door(str(homes[iid]))
		if door.size() != 3:
			continue
		var e: EntityState = by[iid]
		var h := absi(hash(str(iid)))
		var p := frame.to_local(door) + Vector3(float(h % 5) * 0.4 - 0.8, 0.0, float((h / 5) % 5) * 0.4 - 0.8)
		p.y = world.ground_at(p.x, p.z) + 0.05
		e.position = p
		e.memory["casa"] = str(homes[iid])
		if e.body != null and is_instance_valid(e.body):
			(e.body as Node3D).global_position = p


func _materialize(iid: String, p: Vector3, flying: bool) -> EntityState:
	var rec: Dictionary = session.instances()[iid]
	var e := world.restore_entity(rec, true)
	if e == null:
		return null
	session.ready_body(world, e, iid)
	e.memory.inst_id = iid
	e.memory.viajante = true
	e.position = p
	e.velocity = Vector3.ZERO
	e.flying = flying
	if e.body != null and is_instance_valid(e.body):
		(e.body as Node3D).global_position = p
	e.controller = "rota"
	var list := []
	for uid in session.items():
		if str(session.items()[uid].get("portador_inst", "")) == iid:
			var d: Dictionary = (session.items()[uid] as Dictionary).duplicate(true)
			d.portador = e.uid
			list.append(d)
	world.items.add_from_list(list, {e.uid: e})
	bodies[iid] = e
	return e


## Segue a rota de corpo inteiro: mira um ponto adiante no caminho; a física faz o resto.
func _drive() -> Array:
	var out := []
	for iid in bodies.keys():
		var e: EntityState = bodies[iid]
		var rec: Dictionary = session.instances().get(iid, {})
		if not e in world.entities or not rec.has("viagem"):
			bodies.erase(iid)
			continue
		var here := PlanetMath.normalized(frame.to_global(e.position))
		if e.controller != "rota":
			# Alguém assumiu o controle: a rota espera. Ao soltar, o caminho é refeito dali.
			if e.controller == "jogador":
				e.memory.assumido = true
			elif bool(e.memory.get("assumido", false)):
				e.memory.erase("assumido")
				if session.replan_from(str(iid), here, "seguiu de onde o criador o deixou"):
					e.controller = "rota"
					out.append({"tipo": "retomou", "inst": iid, "nome": e.nome})
			continue
		var v: Dictionary = rec.viagem
		var flying := str(v.get("tipo_meio", "terra")) == "ar"
		v.progresso = PlanetRoute.progress_near(spec, v.rota, float(v.progresso), here)
		var spd := float(v.velocidade)
		var ahead := float(v.progresso) + (maxf(spd * 2.0, 200.0) if flying else 30.0)
		var left := float(v.comprimento) - float(v.progresso)
		var tgt_dir: PackedFloat64Array = PlanetRoute.point_at(spec, v.rota, minf(ahead, float(v.comprimento))).dir
		var tgt := local_of(tgt_dir, FLY_ALT * clampf(left / 600.0, 0.0, 1.0) if flying else 0.0)
		var it := e.intent
		it.move_basis_yaw = 0.0
		it.sprint = false
		if flying:
			e.flying = true
			var d3 := (tgt - e.position).normalized()
			it.look_dir = d3
			it.aim_dir = d3
			var cap := e.props.num("velocidade_voo", 24.0) if e.props.has("velocidade_voo") else 24.0
			it.move = Vector2(0.0, clampf(spd / maxf(cap, 0.1), 0.15, 1.0))
		else:
			var dir := Vector3(tgt.x - e.position.x, 0.0, tgt.z - e.position.z).normalized()
			it.move = Vector2(dir.x, -dir.z) * clampf(spd / maxf(e.props.num("velocidade", 6.0), 0.1), 0.15, 1.0)
			it.aim_dir = dir
		if left <= 20.0:
			park(str(iid))
			session.arrive(str(iid))
			out.append(_on_arrived(str(iid)))
	return out


## Escreve no universo o estado de quem está de corpo inteiro (sem tirá-lo do mundo).
func sync(iid: String) -> void:
	var e: EntityState = bodies.get(iid)
	if e == null:
		return
	var old: Dictionary = session.instances()[iid]
	var rec := world.entity_record(e, true)
	rec.def = old.get("def", rec.def)
	rec.inst_id = iid
	rec.regiao = ""
	for k in ["viagem", "parado", "def_rev", "importante", "origem", "controlavel", "controle", "morte", "regiao_morte", "sem_romance", "equipe_duelo_antes", "bicho", "dono"]:
		if old.has(k):
			rec[k] = old[k]
	rec.sim_ate = session.now()
	session.instances()[iid] = rec
	for d in world.items.to_dict():
		if int(d.get("portador", 0)) == e.uid:
			var dd: Dictionary = d
			dd.portador_inst = iid
			dd.regiao = ""
			session.items()[str(dd.uid)] = dd


## Longe de você o viajante volta a ser só dado (continua a viagem pelo relógio).
func park(iid: String) -> void:
	var e: EntityState = bodies.get(iid)
	if e == null:
		return
	sync(iid)
	var held := []
	for uid in world.items.items:
		if (world.items.items[uid] as ItemInstance).portador == e:
			held.append(uid)
	world.items.forget(held)
	world.remove_entity(e)
	bodies.erase(iid)


## Chegou: se o lugar de destino está de corpo inteiro agora, ele aparece lá.
func _on_arrived(iid: String) -> Dictionary:
	var rec: Dictionary = session.instances().get(iid, {})
	var rid := str(rec.get("regiao", ""))
	var ev := {"tipo": "chegada", "inst": iid, "nome": str(rec.get("def", {}).get("nome", "?")), "regiao": rid, "nome_regiao": str(session.region(rid).get("nome", rid))}
	if not live.has(rid):
		return ev
	var e := world.restore_entity(rec, true)
	if e == null:
		return ev
	session.ready_body(world, e, iid)
	var off: Vector3 = live[rid]
	var p: Array = rec.get("pos", [0.0, 0.0, 0.0])
	e.position = Vector3(off.x + float(p[0]), 0.0, off.z + float(p[2]))
	e.position.y = world.ground_at(e.position.x, e.position.z) + 0.05
	if e.body != null and is_instance_valid(e.body):
		(e.body as Node3D).global_position = e.position
	e.memory.inst_id = iid
	e.memory.regiao = rid
	var list := []
	for uid in session.items():
		if str(session.items()[uid].get("portador_inst", "")) == iid:
			var d: Dictionary = (session.items()[uid] as Dictionary).duplicate(true)
			d.portador = e.uid
			list.append(d)
	world.items.add_from_list(list, {e.uid: e})
	return ev


## Todos voltam a ser só dado agora (passar o tempo, viajar longe): regiões e viajantes de corpo
## inteiro são gravados e saem do mundo; o próximo `stream` traz de volta quem estiver perto.
func unload_all() -> void:
	for rid in live.keys():
		var res := session.save_region_world(world, str(rid), live[rid])
		for e in res.entidades:
			world.remove_entity(e)
		world.items.forget(res.itens)
		live.erase(rid)
	for iid in bodies.keys():
		park(str(iid))
	_t = 99.0
	if after_unload.is_valid():
		after_unload.call()


## Grava tudo o que está de corpo inteiro (regiões e viajantes) e o universo.
func save() -> Error:
	for rid in live:
		session.save_region_world(world, str(rid), live[rid])
	for iid in bodies:
		sync(str(iid))
	return session.save()
