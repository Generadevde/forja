class_name OrgPresence
extends RefCounted
## Organizações dentro de um mundo carregado (documento de universos vivos §19; anexo III §70):
##  • reserva compartilhada — a organização tem um poço (energia ou outro recurso) que os membros
##    usam: quem está abaixo do limiar recebe dele, quem está cheio repassa a sobra da regeneração;
##    poderes com `reserva_compartilhada: {"escopo": "organizacao", "org": <id>}` gastam direto dele.
##    Respeita POSSE (só membros), CARGO (`cargo_max`: até que posto da hierarquia pode usar),
##    ALCANCE (`alcance_m` da âncora: a sede, o líder ou outro membro; 0 = qualquer distância) e
##    LIMITES (`limite_s` por membro por segundo, `max` do poço);
##  • benefícios por cargo — modificadores de propriedade com fonte "org:<id>";
##  • feitos — vencer uma ameaça ou ferir um inocente mexe no prestígio da organização.
## As organizações são os MESMOS dicionários do estado do universo: o que muda aqui já fica salvo.

const FONTE := "org:"


static func attach(w: SimWorld, orgs: Dictionary, by_iid: Dictionary, anchors: Dictionary = {}) -> void:
	for oid in orgs:
		var org: Dictionary = orgs[oid]
		if not Organizations.active(org):
			continue
		var here := []
		for iid in org.membros:
			if by_iid.has(iid) and str(org.membros[iid].get("situacao", "ativo")) == "ativo":
				here.append(iid)
		if here.is_empty():
			continue
		w.orgs[oid] = org
		if anchors.has(oid):
			w.org_anchor[oid] = anchors[oid]
		for iid in here:
			var e: EntityState = by_iid[iid]
			if not e.memory.has("orgs"):
				e.memory.orgs = {}
			var cargo := int(org.membros[iid].cargo)
			e.memory.orgs[oid] = cargo
			apply_benefits(e, org, cargo)
	if not w.orgs.is_empty() and w.org_listener == null:
		var l := OrgPresence.new()
		l.w = w
		w.org_listener = l
		w.bus.defeated.connect(l._on_defeated)


static func apply_benefits(e: EntityState, org: Dictionary, cargo: int) -> void:
	e.props.remove_modifiers_from(FONTE + str(org.id))
	for bf in org.get("beneficios", []):
		if cargo > int(bf.get("cargo_max", 99)) or not e.props.has(str(bf.get("chave", ""))):
			continue
		e.props.add_modifier({"chave": str(bf.chave), "op": str(bf.get("op", "somar")), "valor": float(bf.get("valor", 0.0)), "fonte": FONTE + str(org.id)})


## Tira alguém da organização no mundo (expulso, saiu): perde o acesso e os benefícios na hora.
static func detach(w: SimWorld, e: EntityState, oid: String) -> void:
	if e.memory.has("orgs"):
		(e.memory.orgs as Dictionary).erase(oid)
	e.props.remove_modifiers_from(FONTE + oid)


static func member_rank(e: EntityState, oid: String) -> int:
	if e == null or not e.memory.has("orgs") or not (e.memory.orgs as Dictionary).has(oid):
		return -1
	return int(e.memory.orgs[oid])


## Pode usar a reserva agora? Posse, cargo e alcance.
static func entitled(w: SimWorld, oid: String, e: EntityState) -> bool:
	var org: Dictionary = w.orgs.get(oid, {})
	var rv: Dictionary = org.get("reserva", {})
	if rv.is_empty():
		return false
	var rank := member_rank(e, oid)
	if rank < 0 or rank > int(rv.get("cargo_max", 99)):
		return false
	var reach := float(rv.get("alcance_m", 0.0))
	if reach <= 0.0:
		return true
	match str(rv.get("ancora", "sede")):
		"sede":
			return w.org_anchor.has(oid) and e.position.distance_to(w.org_anchor[oid]) <= reach
		"lider":
			for o in w.entities:
				if str(o.memory.get("inst_id", "")) == str(org.lider) and o.is_active():
					return o == e or e.position.distance_to(o.position) <= reach
			return false
		"membros":
			for o in w.entities:
				if o != e and o.is_active() and member_rank(o, oid) >= 0 and e.position.distance_to(o.position) <= reach:
					return true
			return false
	return false


## O poço da organização como conjunto de propriedades (o mesmo que os poderes usam).
static func pool(w: SimWorld, oid: String) -> PropertySet:
	var key := "org:" + oid
	if w.shared_pools.has(key):
		return w.shared_pools[key]
	var rv: Dictionary = w.orgs.get(oid, {}).get("reserva", {})
	var res := str(rv.get("recurso", "energia"))
	var ps := PropertySet.new()
	var d := {"tipo": "float", "base": float(rv.get("atual", rv.get("max", 0.0))), "min": 0.0, "max": float(rv.get("max", 0.0))}
	if float(rv.get("regen", 0.0)) != 0.0:
		d["regen"] = float(rv.regen)
	ps.define(res, d)
	w.shared_pools[key] = ps
	return ps


static func tick(w: SimWorld, dt: float) -> void:
	for oid in w.orgs:
		var org: Dictionary = w.orgs[oid]
		var rv: Dictionary = org.get("reserva", {})
		if rv.is_empty() or not Organizations.active(org):
			continue
		var res := str(rv.get("recurso", "energia"))
		var ps := pool(w, oid)
		var cap := float(rv.get("limite_s", 10.0)) * dt
		var thr := float(rv.get("limiar", 0.5))
		var give := float(rv.get("repasse", 0.0))
		for e in w.entities:
			if not e.is_active() or member_rank(e, oid) < 0 or not e.props.has(res):
				continue
			var mx := e.props.max_value(res)
			var cur := e.props.num(res)
			if cur < mx * thr:
				if not entitled(w, oid, e):
					continue
				var take := minf(minf(cap, ps.num(res)), mx - cur)
				if take > 0.0:
					ps.add_base(res, -take)
					e.props.add_base(res, take)
					e.memory.org_recebido = float(e.memory.get("org_recebido", 0.0)) + take
			elif give > 0.0 and cur >= mx - 0.01:
				var regen := e.props.num(res + "@regen")
				if regen > 0.0:
					ps.add_base(res, regen * give * dt)
		rv.atual = ps.num(res)


var w: SimWorld = null                  # só no ouvinte dos feitos (um por mundo, solto no dispose)


func _on_defeated(target: EntityState, source: EntityState) -> void:
	if w == null or source == null or target == null or source == target or not source.memory.has("orgs"):
		return
	var innocent: bool = target.controller == "cidade" or "civil" in target.def.get("tags", []) or "habitante" in target.def.get("tags", [])
	var threat: bool = not innocent and (w.hostile(source.team, target.team) or "vilao" in target.def.get("tags", []))
	for oid in source.memory.orgs:
		var org: Dictionary = w.orgs.get(oid, {})
		if org.is_empty():
			continue
		if innocent:
			Organizations.credit_org(org, "inocente", 1.0, w.world_time, source.nome)
		elif threat:
			Organizations.credit_org(org, "vitoria", 1.0, w.world_time, source.nome)
