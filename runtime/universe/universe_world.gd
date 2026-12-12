class_name UniverseWorld
extends RefCounted
## Meu Universo: o universo vivo e o planeta são uma coisa só. Você está no planeta controlando uma
## INSTÂNCIA do universo (não a definição): o que ela pega, aprende ou perde fica na história. Quem
## mora nas regiões aparece de corpo inteiro quando você chega à cidade delas; o resto vive em dados
## enquanto você anda — o relógio do universo corre na escala escolhida (painel J; padrão da regra
## `escalas.tempo_mundo`, 60: 1 s = 1 min, um dia em 24 min de jogo) e volta a 1:1 em combate, perto
## de ação e em conversa (MU-06). As viagens andam, as regiões distantes
## treinam, disputam e descobrem um dia por vez, e quem quer partir parte a cada hora. Passar o
## tempo, viajar e aprovar técnicas acontecem daqui, dentro do mundo (o painel J só chama isto).
##
## Itens soltos: o que você larga longe de uma região fica no chão do planeta (`solto`: direção e
## altura), aparece quando você passa perto e volta a ser dado quando se afasta.

const LOOSE_IN := 600.0
const LOOSE_OUT := 1000.0
const HORA := 3600.0

var session: UniverseSession
var world: SimWorld
var frame: LocalFrame
var presence: PlanetPresence
var multiscale: Multiscale
var player: EntityState = null
var player_iid := ""
var time_scale := 20.0
var _hour := 0.0
var _look := 0.0
var _loose := {}                    # uid de item solto que está no mundo agora -> true
var _held := {}                     # uid dos itens com você agora (para saber o que você largou)
var _seen := {}                     # técnicas pendentes já avisadas
var _rng := RandomNumberGenerator.new()
const ACAO_RAIO := 60.0             # golpe a até 60 m de você: o tempo volta a 1:1
const ACAO_PERIGO := 30.0           # alguém hostil e de pé a até 30 m: 1:1
const ACAO_CALMA := 8.0             # segundos sem ação para voltar a acelerar
var talking := false                # em conversa: 1:1
var _falls: Array = []              # quem caiu de verdade desde o último passo: [quem caiu, quem derrubou]
var _focus := Vector3.ZERO          # onde você está olhando (o seu corpo, ou o olhar do criador)
var _fios_t := 0.0
var _fios_sujo := false
var _calm := 999.0
var _look_danger := 0.0


func _init(s: UniverseSession, w: SimWorld, fr: LocalFrame) -> void:
	session = s
	world = w
	frame = fr
	presence = PlanetPresence.new(s, w, fr)
	presence.after_unload = sync_player
	multiscale = Multiscale.new(s)
	time_scale = base_scale_of(s)
	_rng.seed = absi(hash(s.universe_id)) + 7
	if w.items != null:
		w.items.changed.connect(_on_item_changed)
	if w.bus != null:
		w.bus.struck.connect(_on_struck)
		w.bus.defeated.connect(_on_defeated)
	w.ask_rule = _ask_rule
	for p in pending_all():
		_seen[_pkey(p)] = true          # o que já esperava antes de entrar não vira aviso novo


func rebase(t: Transform3D, fr: LocalFrame) -> void:
	frame = fr
	presence.rebase(t, fr)


func dir_of(local: Vector3) -> PackedFloat64Array:
	return PlanetMath.normalized(frame.to_global(local))


# ------------------------------------------------------------------ você

## O personagem do criador entra no mundo: é a instância, com o que ela carrega. A partir daqui
## ela está "no mundo" (fora das regiões), num ponto do planeta.
func attach_player(e: EntityState, iid: String) -> void:
	if e == null or not session.instances().has(iid):
		return
	player = e
	player_iid = iid
	session.ready_body(world, e, iid)     # salvo caído (não morto): já se levantou
	e.memory.inst_id = iid
	e.memory.jogador = true
	session.set_player(iid)
	session.to_world(iid, dir_of(e.position))
	var list := []
	for uid in session.items():
		var d: Dictionary = session.items()[uid]
		if str(d.get("portador_inst", "")) == iid and not world.items.items.has(str(uid)):
			var dd := d.duplicate(true)
			dd.portador = e.uid
			list.append(dd)
	world.items.add_from_list(list, {e.uid: e})
	for uid in world.items.items:
		if (world.items.items[uid] as ItemInstance).portador == e:
			_held[uid] = true


## O registro da sua instância a partir do corpo de agora (e os itens que você leva).
func sync_player() -> void:
	if player == null or player_iid.is_empty() or not player in world.entities:
		return
	var old: Dictionary = session.instances().get(player_iid, {})
	var rec := world.entity_record(player, true)
	rec.def = old.get("def", rec.def)
	rec.inst_id = player_iid
	rec.regiao = ""
	rec.mundo = {"dir": PlanetMath.to_array(dir_of(player.position))}
	rec.sim_ate = session.now()
	for k in ["def_rev", "importante", "origem", "controlavel", "destino_assumido", "sem_romance", "equipe_duelo_antes"]:
		if old.has(k):
			rec[k] = old[k]
	session.instances()[player_iid] = rec
	var mine := {}
	var all_items := world.items.to_dict()
	var by_uid := {}
	for d in all_items:
		by_uid[str(d.uid)] = d
	for d in all_items:
		# dentro de um recipiente que você leva também é seu
		var cur: Dictionary = d
		for depth in 8:
			if int(cur.get("portador", 0)) == player.uid:
				mine[str(d.uid)] = true
				break
			var inside := str(cur.get("dentro", ""))
			if inside.is_empty() or not by_uid.has(inside):
				break
			cur = by_uid[inside]
	for uid in mine:
		var dd: Dictionary = by_uid[uid]
		dd.portador_inst = player_iid
		dd.regiao = ""
		dd.erase("solto")
		if dd.has("def_id") and session.registry.has(str(dd.def_id)) and not dd.has("def"):
			dd.def = session.registry.get_def(str(dd.def_id))
		session.items()[str(uid)] = dd
		session._world_items.erase(str(uid))
		_loose.erase(str(uid))


func _on_item_changed(it: ItemInstance, _from: String, to: String) -> void:
	if player == null:
		return
	if it.portador == player:
		_held[it.uid] = true
	elif to == "mundo" and _held.has(it.uid):
		# você largou: não é mais da região de onde veio, fica solto no chão do planeta
		_held.erase(it.uid)
		session._world_items.erase(it.uid)
		_loose[it.uid] = true
	elif it.portador != null:
		_held.erase(it.uid)


## Itens no chão que não são de nenhuma região de corpo inteiro: gravados como soltos no planeta.
func sync_loose() -> void:
	for uid in world.items.items:
		var it: ItemInstance = world.items.items[uid]
		if it.portador != null or it.entidade == null or not str(it.dentro).is_empty():
			continue
		if session._world_items.has(uid) and presence.live.has(str(session._world_items[uid])):
			continue                     # é de uma região: ela grava
		_record_loose(str(uid))


func _record_loose(uid: String) -> void:
	var it: ItemInstance = world.items.items.get(uid)
	if it == null or it.entidade == null:
		return
	for d in world.items.to_dict():
		if str(d.uid) != uid:
			continue
		var dd: Dictionary = d
		var p := it.entidade.position
		dd.regiao = ""
		dd.erase("portador_inst")
		dd.portador = 0
		dd.solto = {"dir": PlanetMath.to_array(dir_of(p)), "alt": maxf(0.0, p.y - world.ground_at(p.x, p.z))}
		if dd.has("def_id") and session.registry.has(str(dd.def_id)) and not dd.has("def"):
			dd.def = session.registry.get_def(str(dd.def_id))
		session.items()[uid] = dd
		_loose[uid] = true
		return


func _stream_loose(focus: Vector3) -> void:
	for uid in session.items().keys():
		var d: Dictionary = session.items()[uid]
		if not d.has("solto"):
			continue
		var inworld := world.items.items.has(str(uid))
		var p := presence.local_of(PlanetMath.of(d.solto.dir), float(d.solto.get("alt", 0.05)) + 0.05)
		var dist := Vector2(p.x - focus.x, p.z - focus.z).length()
		if not inworld and dist < LOOSE_IN:
			var dd := d.duplicate(true)
			dd.pos = [p.x, p.y, p.z]
			dd.portador = 0
			dd.erase("portador_inst")
			world.items.add_from_list([dd], {})
			_loose[str(uid)] = true
		elif inworld and _loose.has(str(uid)) and dist > LOOSE_OUT:
			_record_loose(str(uid))
			world.items.forget([str(uid)])
			_loose.erase(str(uid))


# ------------------------------------------------------------------ o tempo corre

## Escala de fora de ação: a do universo (painel) > a regra `escalas.tempo_mundo` > 60 (1 s = 1 min).
static func base_scale_of(s: UniverseSession) -> float:
	if s.state.data.has("escala_mundo"):
		return maxf(1.0, float(s.state.data.escala_mundo))
	return maxf(1.0, float(s.universe_def().get("regras", {}).get("escalas", {}).get("tempo_mundo", 60.0)))


func set_base_scale(x: float) -> void:
	session.state.data.escala_mundo = maxf(1.0, x)
	time_scale = maxf(1.0, x)


## Em ação (combate perto, alguém hostil de pé perto, conversa) o tempo corre 1:1.
func in_action() -> bool:
	return talking or _calm < ACAO_CALMA


func scale_now() -> float:
	return 1.0 if in_action() else time_scale


func _on_struck(a: EntityState, t: EntityState, _force: float) -> void:
	if player == null or not player in world.entities:
		return
	if a == player or t == player or (a != null and a.position.distance_to(player.position) < ACAO_RAIO) or (t != null and t.position.distance_to(player.position) < ACAO_RAIO):
		_calm = 0.0


func _danger_near() -> bool:
	if player == null:
		return false
	for e in world.entities:
		if e != player and e.is_active() and world.hostile(e.team, player.team) and not "objeto" in e.tags \
				and e.position.distance_to(player.position) < ACAO_PERIGO:
			return true
	return false


## Um passo do jogo. Devolve os acontecimentos para a interface.
func tick(dt: float, focus: Vector3) -> Array:
	world.world_time = session.now()
	_focus = focus
	_calm += dt
	_look_danger += dt
	if _look_danger >= 0.5:
		_look_danger = 0.0
		# Perigo perto ou um acontecimento em andamento aqui (mesmo sem luta): 1:1.
		if _danger_near() or (world.events != null and not world.events.active.is_empty()):
			_calm = 0.0
	var sc := scale_now()
	world.life_minutes_per_second = sc / 60.0     # quem vive de corpo inteiro segue o mesmo relógio
	var out := presence.tick(dt, focus, sc)
	out.append_array(_resolve_falls())
	_fol_t += dt
	if _fol_t >= 0.5:
		_fol_t = 0.0
		mark_followers()
	_nar_t += dt
	if _nar_t >= 2.0:
		_nar_t = 0.0
		narrator_live()
	_cre_t += dt
	if _cre_t >= 1.0:
		_cre_t = 0.0
		out.append_array(creatures_live())
	_fios_t += dt
	if _fios_t >= 5.0:
		_fios_t = 0.0
		_live_threads()
	out.append_array(multiscale.tick(dt, dir_of(focus), presence.bodies, presence.live))
	# A cada hora do universo, quem tem motivo decide partir (P-126/P-153).
	_hour += dt * sc
	if _hour >= HORA:
		var hrs := floorf(_hour / HORA)
		_hour -= hrs * HORA
		for iid in session.travel_decisions(hrs, _rng, presence.live):
			var rec: Dictionary = session.instances().get(iid, {})
			out.append({"tipo": "partiu", "inst": iid, "nome": str(rec.get("def", {}).get("nome", "?")), "para": str(rec.get("viagem", {}).get("para", ""))})
	_look += dt
	if _look >= 3.0:
		_look = 0.0
		_stream_loose(focus)
		for p in pending_all():
			var k := _pkey(p)
			if not _seen.has(k):
				_seen[k] = true
				out.append({"tipo": "tecnica", "inst": str(p.iid), "nome": str(p.nome), "tecnica": str(p.app.get("nome", "técnica"))})
	return out


## Passa `hours` horas do universo de uma vez (painel): todos voltam a ser dado, a vida distante
## roda para todas as regiões, as viagens andam, e quem estiver perto reaparece no próximo passo.
## Você descansa (8 h ou mais: volta inteiro). Devolve o relatório e o que foi para a crônica.
func advance_hours(hours: float, seed_value: int = 0) -> Dictionary:
	var chron: Array = session.state.data.get("cronologia", [])
	var before := chron.size()
	sync_player()
	presence.unload_all()
	sync_loose()
	for uid in _loose.keys():
		world.items.forget([uid])
	_loose.clear()
	var rep := session.advance(hours, seed_value)
	world.world_time = session.now()
	if hours >= 8.0 and player != null and player in world.entities:
		var ik := world.combat.integrity_key()
		if player.props.has(ik):
			player.props.set_base(ik, player.props.max_value(ik))
		if player.props.has("energia"):
			player.props.set_base("energia", player.props.max_value("energia"))
	sync_player()
	rep.novos = (session.state.data.get("cronologia", []) as Array).slice(before)
	return rep


## Gente comum passa a morar na região (famílias e vizinhos gerados). Todos voltam a ser dado
## antes (quem estava perto reaparece no passo seguinte, com os novos moradores).
func populate(rid: String, n: int) -> Dictionary:
	sync_player()
	presence.unload_all()
	return SocialWeb.populate(session, rid, n, absi(hash("%s|%s|%d" % [session.universe_id, rid, session.instances().size()])))


## Destinos do mapa: as regiões do universo e os lugares do planeta mais perto de `focus` (sem
## repetir o lugar onde uma região mora), cada um com tipo, nome, rótulo, ponto e distância.
func map_destinations(focus: Vector3, max_places: int = 10) -> Array:
	var out := []
	var here := dir_of(focus)
	var R := session.planet.planet.spec.radius()
	for r in session.regions():
		var pl := session.region_planet(str(r.id))
		if pl.is_empty():
			continue
		var d := PlanetMath.of(pl.dir)
		out.append({"tipo": "regiao", "rid": str(r.id), "nome": str(r.get("nome", r.id)), "dir": d, "km": PlanetMath.angle(here, d) * R / 1000.0,
			"rotulo": str(pl.get("tipo", ""))})
	var places := session.planet_places()
	if places != null:
		var anchors := out.map(func(o: Dictionary) -> PackedFloat64Array: return o.dir)
		var ps: Array = places.near(here, 600000.0, 600)
		ps.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return PlanetMath.angle(here, PlanetMath.of(a.dir)) < PlanetMath.angle(here, PlanetMath.of(b.dir)))
		var added := 0
		for pl2 in ps:
			if added >= max_places:
				break
			var d2 := PlanetMath.of(pl2.dir)
			if anchors.any(func(a: PackedFloat64Array) -> bool: return PlanetMath.angle(a, d2) * R < 1500.0):
				continue                 # o lugar onde uma região do universo mora aparece como a região
			out.append({"tipo": "lugar", "rid": "", "nome": str(pl2.get("nome", "?")), "dir": d2, "km": PlanetMath.angle(here, d2) * R / 1000.0,
				"rotulo": str(PlanetPlaces.TIPOS.get(str(pl2.get("tipo", "")), {}).get("rotulo", pl2.get("tipo", "")))})
			added += 1
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.km) < float(b.km))
	return out


## Save contínuo: a cada AUTOSAVE_S segundos de jogo (quem chama grava tudo quando der true).
const AUTOSAVE_S := 300.0
var _autosave_t := 0.0


func autosave_due(dt: float) -> bool:
	_autosave_t += dt
	if _autosave_t >= AUTOSAVE_S:
		_autosave_t = 0.0
		return true
	return false


## Passa o tempo até o próximo acontecimento agendado (no máximo `max_days`); sem nenhum agendado,
## não passa nada. Devolve o relatório de `advance_hours` com `dias`.
func advance_until_event(max_days: int = 365) -> Dictionary:
	var next_day := -1
	for sch in session.state.data.get("agendados", []):
		var dd := int(sch.get("dia", 0))
		if next_day < 0 or dd < next_day:
			next_day = dd
	if next_day < 0:
		return {"dias": 0, "novos": []}
	var days := clampi(next_day - session.day(), 0, max_days)
	if days <= 0:
		return {"dias": 0, "novos": []}
	var rep := advance_hours(days * 24.0)
	rep.dias = days
	return rep


## Descansar (dormir sob um teto, acampar fora): passa o tempo como o painel, se não há perigo
## por perto. Devolve o relatório (com `tipo`: dormiu|acampou) ou {ok: false, erro}.
func rest(hours: float, indoors: bool = false) -> Dictionary:
	if player == null:
		return {"ok": false, "erro": "ninguém para descansar"}
	if _danger_near() or _calm < ACAO_CALMA:
		return {"ok": false, "erro": "não dá para descansar com perigo por perto"}
	var rep := advance_hours(hours)
	rep.ok = true
	rep.tipo = "dormiu" if indoors else "acampou"
	var txt := "%s %s %s" % [player.nome, "dormiu" if indoors else "acampou e descansou", UniverseSession.duration_text(hours)]
	session.state.add_chronicle({"dia": session.day(), "tipo": "descanso", "texto": txt, "quem": player_iid})
	return rep


## Pedir um item a alguém (E perto de quem carrega): pela vida social — quem confia em você e não
## guarda mágoa dá; um item notável (artefato, com poder) só quem gosta muito.
func _ask_rule(giver: EntityState, asker: EntityState, it: ItemInstance) -> bool:
	var gi := str(giver.memory.get("inst_id", ""))
	var ai := str(asker.memory.get("inst_id", ""))
	var notable: bool = "artefato" in it.def.get("categorias", []) or not (it.def.get("poderes", []) as Array).is_empty()
	if gi.is_empty() or ai.is_empty():
		return not notable
	var sw := session.social()
	var co := sw.value(gi, ai, "confianca")
	var af := sw.value(gi, ai, "afeto")
	var re := sw.value(gi, ai, "ressentimento")
	var ok := re < 40.0 and co >= 20.0 and (not notable or af >= 50.0)
	sw.begin_now()
	sw.remember(gi, ai, "deu" if ok else "recusou", it.def_id)
	if ok:
		sw.change(gi, ai, {"afeto": 2.0})
	sw.end_now()
	return ok


## Grava tudo: regiões e viajantes de corpo inteiro, você, o que está solto, e o universo.
func save_all() -> Error:
	if _fios_sujo:
		_fios_sujo = false
		session.threads().refresh()
	for rid in presence.live:
		session.save_region_world(world, str(rid), presence.live[rid])
	for iid in presence.bodies:
		presence.sync(str(iid))
	sync_player()
	sync_loose()
	if player == null:
		session.state.data.olhar = {"dir": PlanetMath.to_array(dir_of(_focus))}
	return session.save()


# ------------------------------------------------------------------ técnicas e avisos (P-104)

func live_entity(iid: String) -> EntityState:
	for e in world.entities:
		if str(e.memory.get("inst_id", "")) == iid:
			return e
	return null


static func _pkey(p: Dictionary) -> String:
	return "%s|%s|%s" % [p.iid, p.poder, p.app.get("id", "")]


## Técnicas que esperam a sua aprovação: de quem está de corpo inteiro (no corpo) e dos outros (no registro).
func pending_all() -> Array:
	var out := []
	var here := {}
	for e in world.entities:
		var iid := str(e.memory.get("inst_id", ""))
		if iid.is_empty() or not session.instances().has(iid):
			continue
		here[iid] = true
		var pend: Dictionary = e.evo.get("pendentes", {}) if e.evo is Dictionary else {}
		for pid in pend:
			for app in pend[pid]:
				out.append({"iid": iid, "nome": e.nome, "poder": str(pid), "app": app, "aqui": true})
	for iid in session.instances():
		if here.has(iid):
			continue
		for p in session.pending_techniques(str(iid)):
			out.append({"iid": str(iid), "nome": str(session.instances()[iid].get("def", {}).get("nome", "?")), "poder": str(p.poder), "app": p.app, "aqui": false})
	return out


func decide(iid: String, pid: String, app_id: String, accept: bool) -> bool:
	var e := live_entity(iid)
	if e == null:
		return session.decide_technique(iid, pid, app_id, accept)
	var pend: Array = e.evo.get("pendentes", {}).get(pid, [])
	for i in pend.size():
		if str(pend[i].get("id", "")) != app_id:
			continue
		var app: Dictionary = pend[i]
		pend.remove_at(i)
		if accept:
			for pw in e.powers:
				if str(pw.def.get("id", "")) == pid:
					world.evolution.unlock_app(e, pw, app, "aprovada pelo criador")
					break
		return true
	return false


# ------------------------------------------------------------------ para o painel

## Regiões por distância: lugar, km, quem mora lá e o que faz.
func region_rows(focus: Vector3) -> Array:
	var out := []
	var here := dir_of(focus)
	var R := session.planet.planet.spec.radius()
	for r in session.regions():
		var rid := str(r.id)
		var pl := session.region_planet(rid)
		var km := PlanetMath.angle(here, PlanetMath.of(pl.dir)) * R / 1000.0 if pl.has("dir") else -1.0
		var gente := []
		for iid in session.instances_in(rid):
			var rec: Dictionary = session.instances()[iid]
			gente.append({"iid": iid, "nome": str(rec.get("def", {}).get("nome", "?")), "atividade": str(rec.get("vida", {}).get("atividade", {}).get("tipo", "")).replace("_", " ")})
		out.append({"id": rid, "nome": str(r.get("nome", rid)), "lugar": str(pl.get("tipo", "")), "km": km, "gente": gente, "aqui": presence.live.has(rid)})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.km) < float(b.km))
	return out


## Onde está cada um agora (texto curto).
func where_text(iid: String) -> String:
	var rec: Dictionary = session.instances().get(iid, {})
	if iid == player_iid:
		return "com você"
	if rec.has("viagem"):
		var v: Dictionary = rec.viagem
		return "viajando para %s (%d%%)" % [session.region(str(v.para)).get("nome", v.para), int(100.0 * float(v.progresso) / maxf(float(v.comprimento), 1.0))]
	if rec.has("parado"):
		return "parado no caminho (%s)" % str(rec.parado.get("motivo", ""))
	var rid := str(rec.get("regiao", ""))
	return str(session.region(rid).get("nome", rid)) if not rid.is_empty() else "no mundo"


## Direção de chegada a uma região (o centro do lugar dela: a praça/cruzamento principal).
func arrival_dir(rid: String) -> PackedFloat64Array:
	var pl := session.region_planet(rid)
	return PlanetMath.of(pl.dir) if pl.has("dir") else PackedFloat64Array()


## Quanto tempo levaria você até a região, pelos seus meios (planejado de verdade).
func trip(rid: String, focus: Vector3) -> Dictionary:
	# FM-09: saindo de um lugar ligado ao destino, o caminho é conhecido.
	var here := ""
	for r in region_rows(focus):
		if float(r.km) >= 0.0 and float(r.km) < 2.0:
			here = str(r.id)
			break
	return trip_to(arrival_dir(rid), focus, not here.is_empty() and session.linked(here, rid))


func trip_to(dest: PackedFloat64Array, focus: Vector3, ligado: bool = false) -> Dictionary:
	if dest.is_empty() or player_iid.is_empty():
		return {"ok": false, "motivo": "lugar sem ponto no planeta"}
	sync_player()
	var plan := session.plan_planet_trip(session.instances()[player_iid], dir_of(focus), dest, ligado)
	if not plan.has("horas"):
		return {"ok": false, "motivo": "não há caminho com os seus meios"}
	return {"ok": true, "horas": float(plan.horas), "meio": str(plan.meio.get("nome", plan.meio.get("id", ""))), "km": float(plan.rota.comprimento) / 1000.0}


## Vai até uma região: viajando (o tempo da viagem passa para todo mundo) ou direto, como criador.
## Grava tudo com você já na chegada; quem chama recarrega o mundo lá (`store`, chave `who`).
func go_to(rid: String, focus: Vector3, store: WorldStore, who: String, travel: bool) -> Dictionary:
	var dest := arrival_dir(rid)
	if dest.is_empty():
		return {"ok": false, "motivo": "região sem lugar no planeta"}
	return go_to_dir(dest, str(session.region(rid).get("nome", rid)), focus, store, who, travel)


## Vai até qualquer ponto do planeta (um lugar do mapa, uma região): mesma regra de `go_to`.
func go_to_dir(dest: PackedFloat64Array, nome: String, focus: Vector3, store: WorldStore, who: String, travel: bool) -> Dictionary:
	if dest.is_empty():
		return {"ok": false, "motivo": "lugar sem ponto no planeta"}
	var info := {"ok": true, "horas": 0.0}
	if player_iid.is_empty():
		# O criador (sem corpo) vai direto: é um olhar, não uma viagem.
		session.state.data.olhar = {"dir": PlanetMath.to_array(dest)}
		for rid in presence.live:
			session.save_region_world(world, str(rid), presence.live[rid])
		for iid in presence.bodies:
			presence.sync(str(iid))
		sync_loose()
		var e0 := session.save()
		var spec0 := session.planet.planet.spec
		(store.meta.posicoes as Dictionary)[who] = {"planeta": PlanetCoord.from_global(spec0, PlanetMath.scale(dest, spec0.radius())).to_dict(),
			"salvo_em": DefTypes.now_iso(), "universo": session.universe_id}
		store.meta.ultimo = who
		info.ok = e0 == OK and store.save_meta() == OK
		return info
	# Você levou a pessoa para outro lugar por escolha sua: o destino que ela tinha antes deixa de valer.
	(session.instances()[player_iid] as Dictionary).erase("destino_assumido")
	if travel:
		var t := trip_to(dest, focus)
		if not bool(t.ok):
			return t
		info = t
		advance_hours(float(t.horas))
		session.state.add_chronicle({"dia": session.day(), "tipo": "viagem", "texto": "%s chegou a %s (%s, %s)" % [player.nome if player != null else "?",
			nome, t.meio, UniverseSession.duration_text(float(t.horas))], "quem": player_iid})
	if player_iid.is_empty():
		return {"ok": false, "motivo": "ninguém controlado"}
	# Quem segue você e estava no mesmo lugar vai junto (VS-12).
	var from_rid := Ambitions.nearest_region(session, session.planet_dir(player_iid), 3000.0)
	var with_me := []
	for f in session.social().talk.followers(player_iid):
		if live_entity(f) != null or (not from_rid.is_empty() and str(session.instances()[f].get("regiao", "")) == from_rid):
			with_me.append(f)
	var err := save_all()
	(session.instances()[player_iid] as Dictionary).mundo = {"dir": PlanetMath.to_array(dest)}
	var to_rid := Ambitions.nearest_region(session, dest, 3000.0)
	if not to_rid.is_empty():
		session.social().monsters.follow_owner(player_iid, to_rid)     # o bicho domado vai junto (MO-04)
		for f in with_me:
			var fr: Dictionary = session.instances()[f]
			if fr.has("viagem"):
				continue
			fr.regiao = to_rid
			fr.erase("mundo")
			fr.pos = [_rng.randf_range(-6.0, 6.0), 0.0, _rng.randf_range(-6.0, 6.0)]
			for uid in session.items():
				if str(session.items()[uid].get("portador_inst", "")) == str(f):
					session.items()[uid].regiao = to_rid
	err = session.save() if err == OK else err
	var spec := session.planet.planet.spec
	var c := PlanetCoord.from_global(spec, PlanetMath.scale(dest, spec.radius()))
	# Sem eixo nem frente: a chegada monta o referencial do lugar (longe, o eixo antigo não serve).
	(store.meta.posicoes as Dictionary)[who] = {"planeta": c.to_dict(), "salvo_em": DefTypes.now_iso(), "universo": session.universe_id}
	store.meta.ultimo = who
	var e2 := store.save_meta()
	info.ok = err == OK and e2 == OK
	return info


# ------------------------------------------------------------------ conversa e seguidores (Etapa 4)

var _fol_t := 0.0
var talk_with := ""


## Quem segue você e está de corpo inteiro: fica do seu lado na luta e anda perto de você.
## Quem deixou de seguir volta à equipe que tinha.
func mark_followers() -> void:
	if player == null or player_iid.is_empty():
		return
	var fs := session.social().talk.followers(player_iid)
	for e in world.entities:
		var iid := str(e.memory.get("inst_id", ""))
		if e == player or iid.is_empty() or e.memory.has("duelo_narrador"):
			continue
		if bool(session.instances().get(iid, {}).get("bicho", false)):
			continue                     # bicho domado segue o dono dele (creatures_live), não a regra dos recrutados
		if iid in fs:
			var frec: Dictionary = session.social().d.seguidores[player_iid][iid]
			if not frec.has("equipe_antes"):
				frec.equipe_antes = e.team       # gravado: salvar e reabrir não perde a equipe de origem
			if not e.memory.has("segue_uid"):
				e.memory.equipe_antes = int(frec.equipe_antes)
			e.memory.segue_uid = player.uid
			e.team = player.team
		elif e.memory.has("segue_uid"):
			e.memory.erase("segue_uid")
			e.team = int(e.memory.get("equipe_antes", e.team))
			e.memory.erase("equipe_antes")


# ------------------------------------------------------------------ monstros e titãs de corpo inteiro (Etapa 7)

const EQUIPE_MONSTROS := 50
const VER_BICHO := 45.0               # a esta distância você "viu" a criatura (bestiário)
var _cre_t := 0.0
var _packs: Dictionary = {}           # ninho -> [EntityState] do bando que está no mundo agora
var _titans_live: Dictionary = {}     # titã -> {e, inst, partes já avisadas, t do último estrago}
var _beast_falls: Array = []          # bichos e titãs que caíram: [quem caiu, quem derrubou]
var _seen_sp: Dictionary = {}


func _inst_of(e: EntityState) -> String:
	if e == null:
		return ""
	if e.memory.has("inst_id"):
		return str(e.memory.inst_id)
	# Invocação ou bicho domado: quem conta é o dono.
	var owner := world.find(e.summoner_uid) if e.summoner_uid != 0 else null
	return str(owner.memory.get("inst_id", "")) if owner != null else ""


func _nest_home(nest_id: String, off: Vector3) -> Vector3:
	var a := float(absi(hash("casa" + nest_id)) % 628) / 100.0
	var p := off + Vector3(cos(a), 0.0, sin(a)) * 140.0
	p.y = world.ground_at(p.x, p.z) + 0.05
	return p


## Onde há ninho num lugar de corpo inteiro, parte do bando está no mundo: ronda o ninho, ataca
## quem chega perto e, com fome (ou a mando de alguém), desce sobre o povoado. Cada bicho que cai
## sai do ninho de verdade; ver a criatura abre a página do bestiário. O titã desperto que está
## no lugar aparece de corpo inteiro, com partes, fases e o estrago nas construções.
## Devolve o que aconteceu agora (para avisos e testes).
func creatures_live() -> Array:
	var out := []
	var sw := session.social()
	var mo := sw.monsters
	var mc := SocialMonsters.cfg()
	sw._live = presence.live
	# --- quem caiu
	if not _beast_falls.is_empty():
		var list := _beast_falls
		_beast_falls = []
		sw.begin_now()
		for f in list:
			var t: EntityState = f[0]
			var by := _inst_of(f[1])
			if t.memory.has("ninho"):
				var nid := str(t.memory.ninho)
				var spn := Species.nome(Species.of(session.registry, t.def))
				mo.live_kill(nid, by)
				out.append({"tipo": "monstro_abatido", "nome": spn, "por": sw.nome(by) if not by.is_empty() else "", "restam": int(mo.nest(nid).get("n", 0)), "ninho_acabou": mo.nest(nid).is_empty()})
			elif t.memory.has("tita"):
				var tid := str(t.memory.tita)
				sw.titans.live_fall(tid, by)
				_end_titan_event(tid, "caiu")
				_titans_live.erase(tid)
				out.append({"tipo": "tita_caiu", "nome": t.nome, "por": sw.nome(by) if not by.is_empty() else ""})
		sw.end_now()
		_fios_sujo = true
	# --- bandos
	for nid2 in _packs.keys():
		var n0: Dictionary = mo.nest(str(nid2))
		if n0.is_empty() or not presence.live.has(str(n0.get("regiao", ""))):
			for e0 in _packs[nid2]:
				if is_instance_valid(e0) and e0 in world.entities:
					world.remove_entity(e0)
			_packs.erase(nid2)
	for n in mo.nests():
		var rid := str(n.regiao)
		if not presence.live.has(rid):
			continue
		var nid := str(n.id)
		var sp := Species.get_def(session.registry, str(n.especie))
		if sp.is_empty():
			continue
		var off: Vector3 = presence.live[rid]
		var home := _nest_home(nid, off)
		var pack: Array = (_packs.get(nid, []) as Array).filter(func(e: Variant) -> bool: return is_instance_valid(e) and e in world.entities and (e as EntityState).is_active())
		var want := mini(int(mc.get("max_ao_vivo", 5)), int(n.n)) - pack.size()
		for k in maxi(0, want):
			var def := Species.creature_def(sp, absi(hash(nid)) + int(n.get("mortos", 0)) * 31 + pack.size() * 7 + k)
			var a := float(pack.size()) * 1.3
			var pos := home + Vector3(cos(a), 0.0, sin(a)) * (3.0 + float(pack.size()))
			pos.y = world.ground_at(pos.x, pos.z) + 0.05
			var e := world.spawn(def, pos, EQUIPE_MONSTROS, "ia")
			if e == null:
				break
			e.memory.ninho = nid
			e.memory.casa = home
			e.memory.casa_raio = 22.0
			pack.append(e)
		_packs[nid] = pack
		# Fome ou mando: o bando desce sobre o povoado agora, na sua frente.
		var lord := str(n.get("senhor", ""))
		var wait := int(mc.get("espera_ataque_dias", 45)) / (2 if not lord.is_empty() else 1)
		if not pack.is_empty() and session.day() - int(n.ultimo_ataque) >= wait and (float(n.fome) >= float(mc.get("fome_ataque", 0.55)) or not lord.is_empty()):
			n.ultimo_ataque = session.day()
			n.ataques = int(n.get("ataques", 0)) + 1
			n.fome = clampf(float(n.fome) - 0.4, 0.0, 1.2)
			for e2 in pack:
				(e2 as EntityState).memory.rumo = Vector3(off.x, 0.0, off.z)
			sw.begin_now()
			var key := "ataque_mando" if not lord.is_empty() else "ataque"
			var txt := mo._line(key, mo._vars(n, {"resultado": mo._line("res_ao_vivo", {}, nid), "senhor": sw.nome(lord)}), nid + str(session.day()))
			sw.chron("ataque_monstros", txt, [lord] if not lord.is_empty() else [], rid, {"ninho": nid, "especie": str(n.especie), "ao_vivo": true, "destaque": true})
			sw.end_now()
			_calm = 0.0
			out.append({"tipo": "ataque_monstros", "ninho": nid, "texto": txt})
		# Você (ou quem você encarna) viu a criatura: bestiário.
		if player != null and not player_iid.is_empty() and not _seen_sp.has(str(n.especie)):
			for e3 in pack:
				if (e3 as EntityState).position.distance_to(player.position) < VER_BICHO:
					_seen_sp[str(n.especie)] = true
					sw.begin_now()
					var first := mo.see(str(n.especie), player_iid, rid)
					sw.end_now()
					out.append({"tipo": "bestiario", "especie": str(n.especie), "nome": Species.nome(sp), "novo": first})
					break
	# --- bichos domados: andam e lutam com o dono (o vínculo de invocador de sempre)
	for e4 in world.entities:
		var iid := str(e4.memory.get("inst_id", ""))
		if iid.is_empty() or not bool(session.instances().get(iid, {}).get("bicho", false)):
			continue
		var owner := live_entity(str(session.instances()[iid].get("dono", "")))
		if owner != null and owner.is_active():
			e4.summoner_uid = owner.uid
			e4.memory.segue_uid = owner.uid
			e4.team = owner.team
		else:
			e4.memory.erase("segue_uid")
	# --- titãs
	for tid2 in _titans_live.keys():
		var t0: Dictionary = sw.titans.get_titan(str(tid2))
		var st0: Dictionary = _titans_live[tid2]
		var e5: EntityState = st0.e
		if t0.is_empty() or str(t0.estado) != "desperto" or bool(t0.get("andando", false)) or not presence.live.has(str(t0.regiao)) or not is_instance_valid(e5) or not e5 in world.entities:
			if is_instance_valid(e5) and e5 in world.entities and e5.is_active():
				world.remove_entity(e5)
			_end_titan_event(str(tid2), "impasse")
			_titans_live.erase(tid2)
	for t in sw.titans.awake():
		var tid := str(t.id)
		var rid2 := str(t.regiao)
		if bool(t.get("andando", false)) or not presence.live.has(rid2):
			continue
		var off2: Vector3 = presence.live[rid2]
		if not _titans_live.has(tid):
			var e6 := _spawn_titan(t, off2)
			if e6 == null:
				continue
			out.append({"tipo": "tita_aqui", "tita": tid, "nome": str(t.nome), "texto": "%s, %s, está em %s." % [str(t.nome), str(t.epiteto), sw.place_name(rid2)]})
			_calm = 0.0
		var st: Dictionary = _titans_live[tid]
		var e7: EntityState = st.e
		if not e7.is_active():
			continue
		var ik := world.combat.integrity_key()
		var frac := e7.props.num(ik) / maxf(1.0, e7.props.max_value(ik))
		var by2 := _inst_of(world.find(e7.last_attacker_uid)) if e7.last_attacker_uid != 0 else ""
		var broke: Array = e7.memory.get("tita_quebrou", [])
		if frac < float(t.vida) - 0.002 or broke.size() > int(st.avisadas):
			sw.begin_now()
			for i in range(int(st.avisadas), broke.size()):
				sw.titans.live_damage(tid, 0.0, str(broke[i]), by2)
				out.append({"tipo": "tita_parte", "tita": tid, "parte": str(broke[i]), "por": sw.nome(by2) if not by2.is_empty() else ""})
			st.avisadas = broke.size()
			if frac < float(t.vida) - 0.002:
				sw.titans.live_damage(tid, float(t.vida) - frac, "", by2)
			sw.end_now()
		# O titã anda pelo povoado: o que está no caminho vem abaixo.
		if Vector2(e7.velocity.x, e7.velocity.z).length() > 0.5 and Vector2(e7.position.x - off2.x, e7.position.z - off2.z).length() < 400.0 				and session.now() - float(st.get("estrago_t", -1e18)) >= 2.0 * maxf(1.0, scale_now()):
			st.estrago_t = session.now()
			world.bus.fx.emit("explosao", e7.position, e7.radius * 0.7, Color(0.8, 0.7, 0.6), {"dono": e7.uid, "energia": 2500.0, "sem_dano": true})
	return out


func _spawn_titan(t: Dictionary, off: Vector3) -> EntityState:
	var def := session.registry.get_def(str(t.def_id))
	if def.is_empty():
		return null
	var a := float(absi(hash("tita" + str(t.id))) % 628) / 100.0
	var h := float(t.get("altura", 60.0))
	var pos := off + Vector3(cos(a), 0.0, sin(a)) * (160.0 + h)
	pos.y = world.ground_at(pos.x, pos.z) + 0.05
	var e := world.spawn(def, pos, EQUIPE_MONSTROS, "ia")
	if e == null:
		return null
	e.memory.tita = str(t.id)
	e.memory.rumo = Vector3(off.x, 0.0, off.z)
	e.memory.casa = Vector3(off.x, pos.y, off.z)
	e.memory.casa_raio = 120.0
	# O que já aconteceu com ele fora da tela continua valendo: vida e partes quebradas.
	var ik := world.combat.integrity_key()
	e.props.set_base(ik, e.props.max_value(ik) * clampf(float(t.vida), 0.02, 1.0))
	var broke := []
	for pid in t.partes:
		if float(t.partes[pid]) <= 0.0 and (e.memory.tita_partes as Dictionary).has(str(pid)):
			e.memory.tita_partes[str(pid)] = 0.0
			broke.append(str(pid))
	e.memory.tita_quebrou = broke
	var inst := {}
	if world.events != null:
		inst = world.events.start(session.social().titans.live_event_def(t), {"chefe": [e]})
	_titans_live[str(t.id)] = {"e": e, "inst": inst, "avisadas": broke.size(), "estrago_t": -1e18}
	return e


func _end_titan_event(tid: String, outcome: String) -> void:
	var st: Dictionary = _titans_live.get(tid, {})
	var inst: Dictionary = st.get("inst", {})
	if world.events != null and not inst.is_empty() and not bool(inst.get("fim", false)) and inst in world.events.active:
		world.events.finish(inst, outcome)


## O titã que está de corpo inteiro agora (para a mira e a interface): {e, tita} ou {}.
func titan_here() -> Dictionary:
	for tid in _titans_live:
		var e: EntityState = _titans_live[tid].e
		if is_instance_valid(e) and e in world.entities and e.is_active():
			return {"e": e, "tita": session.social().titans.get_titan(str(tid))}
	return {}


# ------------------------------------------------------------------ narrador de corpo inteiro (Etapa 5, NR-02)

const EQUIPE_DUELO_X := 41
const EQUIPE_DUELO_Y := 42
var _nar_t := 0.0
var _nar_live: Dictionary = {}        # id da situação -> {inst, corpos: [[entidade, equipe de antes]]}


## As situações do narrador que amadureceram num lugar que está de corpo inteiro viram um
## acontecimento do EventDirector: os dois se enfrentam ali, na sua frente (equipes hostis só entre
## si). Quando acaba, cada um volta à equipe que tinha e a situação fecha com o desfecho.
## Devolve o que começou ou terminou agora (para testes e avisos).
func narrator_live() -> Array:
	var out := []
	if world.events == null:
		return out
	var sw := session.social()
	var nar := sw.narrator
	for sid in _nar_live.keys():
		var st: Dictionary = _nar_live[sid]
		var inst: Dictionary = st.inst
		# Alguém dos dois saiu da tela (você se afastou): o duelo não aconteceu na sua frente.
		var gone := false
		for pr0 in st.corpos:
			var e0: EntityState = pr0[0]
			if not is_instance_valid(e0) or not e0 in world.entities:
				gone = true
		if not bool(inst.get("fim", false)) and not gone:
			continue
		var fallen := false
		for pair in st.corpos:
			var e: EntityState = pair[0]
			var iid2 := str(pair[2])
			if session.instances().has(iid2):
				session.instances()[iid2].equipe = int(pair[1])
				(session.instances()[iid2] as Dictionary).erase("equipe_duelo_antes")
			if is_instance_valid(e) and e in world.entities:
				e.team = int(pair[1])
				e.memory.erase("duelo_narrador")
				if not e.is_active():
					fallen = true
		if not bool(inst.get("fim", false)) and inst in world.events.active:
			world.events.finish(inst, "impasse")
		var txt := ""
		for o in (inst.def as Dictionary).get("desfechos", []):
			if str(o.id) == str(inst.get("desfecho", "")):
				txt = str(o.get("texto", ""))
		sw._live = presence.live
		sw.begin_now()
		if gone or (str(inst.get("desfecho", "")) in ["x_vence", "y_vence"] and not fallen):
			# Sem ninguém caído de verdade não há vencedor: a situação volta a ser resolvida nos dados.
			for sit0 in nar.pending_live():
				if str(sit0.id) == str(sid):
					sit0.estado = "aberta"
					nar.fire(sit0, true)
			txt = ""
		else:
			nar.live_done(str(sid), txt)
		sw.end_now()
		_nar_live.erase(sid)
		out.append({"tipo": "situacao_fim", "id": str(sid), "texto": txt, "ao_vivo": not gone})
	if not _nar_live.is_empty() or not world.events.active.is_empty():
		return out
	for sit in nar.pending_live():
		var rv: Array = nar.rivals_of(sit)
		var ex := live_entity(str(rv[0]))
		var ey := live_entity(str(rv[1]))
		if ex == null or ey == null or not ex.is_active() or not ey.is_active():
			continue
		var teams := {}
		for o2 in world.entities:
			teams[o2.team] = true
		for t in teams:
			world.set_relation(EQUIPE_DUELO_X, int(t), "neutro")
			world.set_relation(EQUIPE_DUELO_Y, int(t), "neutro")
		var def := nar.live_event_def(sit, EQUIPE_DUELO_X, EQUIPE_DUELO_Y)
		var mid := (ex.position + ey.position) * 0.5
		def.local.centro = [mid.x, 0.0, mid.z]
		var corpos := [[ex, ex.team, str(rv[0])], [ey, ey.team, str(rv[1])]]
		# A equipe de antes fica gravada na ficha: salvar no meio do duelo (ou sair de perto) não a perde.
		session.instances()[str(rv[0])].equipe_duelo_antes = ex.team
		session.instances()[str(rv[1])].equipe_duelo_antes = ey.team
		ex.team = EQUIPE_DUELO_X
		ey.team = EQUIPE_DUELO_Y
		ex.memory.duelo_narrador = true
		ey.memory.duelo_narrador = true
		var inst2 := world.events.start(def, {"x": [ex], "y": [ey]})
		_nar_live[str(sit.id)] = {"inst": inst2, "corpos": corpos}
		_calm = 0.0
		out.append({"tipo": "situacao_inicio", "id": str(sit.id), "texto": str(sit.titulo)})
		break
	return out


## Dá para conversar com `iid` agora? "" se sim; senão o motivo.
func can_talk(iid: String) -> String:
	if player == null or player_iid.is_empty():
		return "sem corpo, você só observa: encarne alguém para conversar"
	if iid == player_iid or not session.instances().has(iid):
		return "não há com quem falar"
	var e := live_entity(iid)
	if e == null or not e.is_active():
		return "a pessoa não está aqui"
	if world.hostile(e.team, player.team) and _danger_near():
		return "no meio da luta não dá para conversar"
	return ""


## Começa a conversa: enquanto durar, o tempo corre 1:1 (MU-06).
func talk_begin(iid: String) -> Dictionary:
	var why := can_talk(iid)
	if not why.is_empty():
		return {"ok": false, "erro": why}
	sync_player()
	talk_with = iid
	talking = true
	var sw := session.social()
	return {"ok": true, "nome": sw.nome(iid), "abertura": sw.talk.greeting(player_iid, iid), "opcoes": sw.talk.options(player_iid, iid) + _repair_options(iid)}


func talk_end() -> void:
	talk_with = ""
	talking = false


## Diz algo na conversa aberta. O presente passa de mão em mão de verdade.
func talk_say(opt: String, arg: String = "") -> Dictionary:
	if talk_with.is_empty() or player == null:
		return {"ok": false, "resposta": "Não há conversa aberta."}
	var other := live_entity(talk_with)
	if other == null or not other.is_active():
		return {"ok": false, "resposta": "A pessoa já não está aqui."}
	var sw := session.social()
	sync_player()
	if opt == "consertar":
		return _talk_repair(arg)
	var live_item: ItemInstance = null
	if opt == "presentear":
		live_item = world.items.get_item(arg)
		if live_item == null or live_item.portador != player:
			return {"ok": false, "resposta": "Você não tem isso."}
	sw.begin_now()
	var r := sw.talk.say(player_iid, talk_with, opt, arg)
	sw.end_now()
	if bool(r.get("ok", false)) and live_item != null and r.has("item"):
		var err := world.items.give(player, live_item, other)
		if not err.is_empty():
			# Não coube na mão nem na bolsa: fica no chão, aos pés dela (o presente foi dado).
			world.items.drop(player, live_item, other.position + Vector3(0.6, 0.3, 0.0))
		presence.sync(talk_with)
	mark_followers()
	if bool(r.get("ok", false)):
		r.opcoes = sw.talk.options(player_iid, talk_with) + _repair_options(talk_with)
		if str(r.get("opcao", "")) == "ameacar" and str(r.get("resultado", "")) == "desafia" and sw.bond(player_iid, talk_with) == "rivais":
			r.efeito = str(r.get("efeito", "")) + " Vocês agora são rivais."
	return r


## Conserto pedido na conversa (Etapa 8, MT-06): se a pessoa tem o ofício certo, a opção aparece com
## os seus itens estragados; sem ofício, a opção não aparece.
func _repair_options(iid: String) -> Array:
	var sw := session.social()
	if player == null or sw.crafts.craft_of(iid).is_empty():
		return []
	var choices := []
	var why := ""
	for it in world.items.carried_by(player):
		if it.props == null or not Materials.damaged(it.props):
			continue
		var c := sw.crafts.can_serve(iid, it.def, it.props)
		if bool(c.get("ok", false)):
			choices.append({"id": it.uid, "rotulo": "%s (%s)" % [it.nome(), _hours_text(float(c.horas))]})
		else:
			why = str(c.get("erro", ""))
	if choices.is_empty() and why.is_empty():
		why = "Você não carrega nada que precise de conserto."
	return [{"id": "consertar", "rotulo": "Pedir conserto (%s)" % sw.crafts.craft_label(iid), "escolhas": choices, "motivo": why if choices.is_empty() else ""}]


static func _hours_text(h: float) -> String:
	return "%d h" % int(ceil(h)) if h < 24.0 else "%d dia%s" % [int(ceil(h / 24.0)), "" if int(ceil(h / 24.0)) == 1 else "s"]


## O artesão conserta o seu item. O custo é o tempo: as horas passam no universo enquanto você espera.
func _talk_repair(uid: String) -> Dictionary:
	var sw := session.social()
	var it := world.items.get_item(uid)
	if it == null or it.portador != player:
		return {"ok": false, "resposta": "Você não tem isso."}
	var c := sw.crafts.can_serve(talk_with, it.def, it.props)
	if not bool(c.get("ok", false)):
		return {"ok": false, "resposta": str(c.get("erro", "Não dá."))}
	var who := sw.nome(talk_with)
	world.items.material_repair(it, who)
	sw.begin_now()
	sw.deed(talk_with, "consertou", {"b": it.nome()})
	sw.change(player_iid, talk_with, {"confianca": 3.0, "admiracao": 1.0})
	sw.end_now()
	var crafter := talk_with
	var hours := float(c.horas)
	talk_end()
	advance_hours(hours)
	return {"ok": true, "opcao": "consertar", "resultado": "feito", "fala": "Dá para consertar isto?",
		"resposta": "%s pega %s, olha de perto e põe mãos à obra." % [who, it.nome()],
		"efeito": "%s consertou %s. Levou %s." % [who, it.nome(), _hours_text(hours)], "horas": hours, "artesao": crafter, "fim": true, "opcoes": []}


## Manda alguém viajar (painel). Quem está de corpo inteiro volta a ser dado antes de partir.
func send_travel(iid: String, rid: String) -> Dictionary:
	if iid == player_iid:
		return {"ok": false, "erro": "você mesmo vai pelo painel de regiões"}
	if live_entity(iid) != null:
		presence.unload_all()
	return session.start_travel(iid, rid, "mandado pelo criador")


# ------------------------------------------------------------------ encarnar (Etapa 2)

## "" se dá para encarnar esta pessoa; senão, o motivo (GP-01: qualquer pessoa viva).
func can_incarnate(iid: String) -> String:
	var rec: Dictionary = session.instances().get(iid, {})
	if rec.is_empty():
		return "essa pessoa não está no universo"
	if str(rec.get("estado", "ativo")) == "morto":
		return "essa pessoa morreu"
	if iid == player_iid:
		return "você já é essa pessoa"
	if not session.social().can_fight(iid):
		return "crianças não são encarnadas (elas não lutam nem são alvo)"
	return ""


## Encarnar: você passa a ser essa pessoa — a instância dela, com o que carrega, os poderes, a
## evolução, as relações e a memória (GP-02). Quem você era volta a viver por conta própria
## (GP-03). Grava tudo; quem chama recarrega o mundo no corpo novo.
func incarnate(iid: String) -> Dictionary:
	var why := can_incarnate(iid)
	if not why.is_empty():
		return {"ok": false, "erro": why}
	return switch_to(iid)


## Sair do corpo e voltar ao papel de criador: um olhar sem corpo, no mesmo lugar. A pessoa segue
## a vida dela pela IA, de onde você parou (GP-03). Grava tudo; quem chama recarrega o mundo.
func leave_body() -> Dictionary:
	if player_iid.is_empty():
		return {"ok": false, "erro": "você já é o criador"}
	if player != null:
		_focus = player.position
	session.state.data.olhar = {"dir": PlanetMath.to_array(dir_of(_focus))}
	if save_all() != OK:
		return {"ok": false, "erro": "falha ao salvar"}
	session.state.data.ultimo_encarnado = player_iid
	release_player()
	session.set_player("")
	player = null
	player_iid = ""
	return {"ok": session.save() == OK}


## Você é o criador agora (sem corpo)?
func is_creator() -> bool:
	return player == null


func _on_defeated(t: EntityState, src: EntityState) -> void:
	if t != null and t.memory.has("inst_id"):
		_falls.append([t, src])
	elif t != null and (t.memory.has("ninho") or t.memory.has("tita")):
		_beast_falls.append([t, src])


## O que aconteceu de verdade perto de você entra na história (GP-05, GP-10): quem caiu, por
## quem; juras cumpridas ou frustradas; e a morte — a de quem você encarna devolve você ao papel
## de criador (regra do universo "morte_encarnado": definitiva | ferido).
func _resolve_falls() -> Array:
	var out := []
	if _falls.is_empty():
		return out
	var list := _falls
	_falls = []
	var sw := session.social()
	for f in list:
		var t: EntityState = f[0]
		var src: EntityState = f[1]
		var l := str(t.memory.get("inst_id", ""))
		if l.is_empty() or not session.instances().has(l) or str(session.instances()[l].get("estado", "")) == "morto":
			continue
		var w := str(src.memory.get("inst_id", "")) if src != null else ""
		var rid := Ambitions.nearest_region(session, dir_of(t.position))
		var lugar := str(session.region(rid).get("nome", "algum lugar"))
		if t == player:
			var friendly := src != null and not world.hostile(src.team, t.team)
			var rule := str(sw.rule("morte_encarnado"))
			if friendly or rule != "definitiva":
				sw.begin_now()
				sw.live_defeat(w, l, false, rid)
				if not friendly and int(sw.d.ultimos.get("ferido|" + l, -999)) != session.day():
					sw.d.ultimos["ferido|" + l] = session.day()
					sw.chron("ferido", sw.line("ferido", {"v": sw.nome(l), "lugar": lugar}, l + str(session.day())), [l] + ([w] if session.instances().has(w) else []), rid)
				sw.end_now()
				out.append({"tipo": "encarnado_caiu", "inst": l, "nome": t.nome, "por": src.nome if src != null else ""})
				continue
			# Morte de verdade: o registro fica como estava no último instante, e a pessoa morre.
			sync_player()
			session.state.data.olhar = {"dir": PlanetMath.to_array(dir_of(t.position))}
			session.state.data.ultimo_encarnado = l
			t.state = "morto"
			t.memory.erase("inst_id")
			t.memory.erase("jogador")
			sw.begin_now()
			sw.live_defeat(w, l, true, rid)
			sw.end_now()
			session.set_player("")
			player = null
			player_iid = ""
			_held.clear()
			out.append({"tipo": "encarnado_morreu", "inst": l, "nome": t.nome, "por": src.nome if src != null else "", "lugar": lugar})
		else:
			var died := t.state == "morto"
			sw.begin_now()
			var res := sw.live_defeat(w, l, died, rid, false)
			sw.end_now()
			if died:
				# O corpo fica no chão como está; o que carregava cai ali mesmo e a pessoa sai do mundo vivo.
				for uid in world.items.items.keys():
					var it: ItemInstance = world.items.items[uid]
					if it.portador == t:
						world.items.drop(t, it)
						if not rid.is_empty():
							session._world_items[str(uid)] = str(t.memory.get("regiao", rid))
				t.memory.erase("inst_id")
				presence.bodies.erase(l)
				out.append({"tipo": "morreu", "inst": l, "nome": t.nome, "por": src.nome if src != null else ""})
			elif not str(res.get("tipo", "")).is_empty():
				out.append({"tipo": "derrota", "inst": l, "nome": t.nome, "por": src.nome if src != null else "", "subtipo": str(res.tipo)})
	_fios_sujo = true                    # os fios se atualizam no próximo intervalo (sem soluço a cada queda)
	_fios_t = maxf(_fios_t, 3.0)
	return out


## Acontecimentos em andamento aqui viram fios "agora" (GP-11).
func _live_threads() -> void:
	var evs := []
	if world.events != null:
		for inst in world.events.active:
			var df: Dictionary = inst.get("def", {})
			var people := []
			for role in inst.get("papeis", {}):
				for e in inst.papeis[role]:
					if e is EntityState and (e as EntityState).memory.has("inst_id") and not str((e as EntityState).memory.inst_id) in people:
						people.append(str((e as EntityState).memory.inst_id))
			evs.append({"id": str(df.get("id", inst.get("id", "evento"))), "nome": str(df.get("nome", "Acontecimento")),
				"envolvidos": people, "regiao": Ambitions.nearest_region(session, dir_of(_focus), 3000.0)})
	var th := session.threads()
	var had := not th.live_events.is_empty()
	th.live_events = evs
	if had or not evs.is_empty() or _fios_sujo:
		_fios_sujo = false
		th.refresh()


## Você passa a controlar outra instância. Quem você era fica: mora na região mais perto (até
## 3 km) ou fica onde estava no mundo. Grava tudo; quem chama recarrega o mundo.
func switch_to(iid: String) -> Dictionary:
	if not session.instances().has(iid) or iid == player_iid:
		return {"ok": false, "erro": "personagem inválido"}
	if save_all() != OK:
		return {"ok": false, "erro": "falha ao salvar"}
	if not player_iid.is_empty():
		session.state.data.ultimo_encarnado = player_iid
	release_player()
	session.set_player(iid)
	return {"ok": session.save() == OK}


func release_player() -> void:
	session.release_instance(player_iid)


# ------------------------------------------------------------------ abrir

## O universo sempre abre no planeta: cria o mundo planetário se não houver; um mundo PLANO antigo
## vai para "mundo_plano" (nada é apagado; dá para voltar renomeando a pasta) e nasce o planeta
## com a mesma seed. Instâncias e itens não mudam (posições são relativas às regiões).
static func ensure_planet(universe_id: String, root: String = "user://forja/universos") -> Dictionary:
	var out := {"ok": true, "migrado": false, "criado": false}
	if WorldStore.exists(universe_id, root):
		var ws := WorldStore.open(universe_id, root)
		if ws.is_planet():
			return out
		var src := ProjectSettings.globalize_path(WorldStore.dir_for(universe_id, root))
		var dst := src.get_base_dir().path_join("mundo_plano")
		if DirAccess.dir_exists_absolute(dst):
			dst += "_" + str(Time.get_unix_time_from_system())
		var err := DirAccess.rename_absolute(src, dst)
		if err != OK:
			return {"ok": false, "erro": "não consegui guardar o mundo plano antigo (%s)" % error_string(err)}
		var nw := WorldStore.open(universe_id, root, int(ws.meta.get("seed", 0)), "epico", "planeta")
		nw.meta.mundo_plano_antigo = dst.get_file()
		nw.save_meta()
		out.migrado = true
		return out
	WorldStore.open(universe_id, root, 0, "epico", "planeta").save_meta()
	out.criado = true
	return out
