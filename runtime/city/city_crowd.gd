class_name CityCrowd
extends RefCounted
## Gente na rua (anexo II §56; Júpiter §201, nível 0): perto do foco, moradores de corpo inteiro
## andando pelas calçadas — quantos, pela densidade do distrito e pela hora; com perigo por perto
## (alguém hostil, explosão ouvida) passam para a IA civil de verdade (fogem, se abrigam, pedem
## ajuda); quando o foco se afasta, saem (voltam a ser só o número da população do lugar).
## Andam no referencial da cidade (contornando as quadras pela borda da calçada e atravessando nas
## esquinas); `xf` leva cidade → física.

const CALCADA := 0.8                 # anda a 0,8 m da borda da quadra, dentro da faixa livre da calçada (CityPlan.CALCADA_M)

var world: SimWorld
var plan: CityPlan
var xf := Transform3D.IDENTITY
var def: Dictionary = {}
var max_people := 24
var radius := 140.0
var people: Dictionary = {}          # uid -> {quadra: Vector2i, canto: int, alvo: Vector3 (cidade)}
var rng := RandomNumberGenerator.new()
var team := 0


func _init(w: SimWorld, p: CityPlan, d: Dictionary) -> void:
	world = w
	plan = p
	def = d
	rng.seed = plan.seed_value + 77


## Quantas pessoas querem estar na rua agora em volta do ponto (densidade × hora do dia).
func wanted(focus: Vector3, hour: float) -> int:
	var dist := plan.district_at(focus.x, focus.z)
	var dens := float(dist.densidade) if str(dist.tipo) != "parque" else 0.5
	var day := 1.0 if hour >= 7.0 and hour <= 20.0 else (0.25 if hour >= 22.0 or hour < 5.0 else 0.55)
	if not plan.inside(focus.x, focus.z):
		return 0
	return int(round(max_people * clampf(dens, 0.1, 1.0) * day))


func tick(dt: float, focus: Vector3, hour: float = 12.0) -> void:
	var want := wanted(focus, hour)
	var inv := xf.affine_inverse()
	for uid in people.keys():
		var e := world.find(int(uid))
		if e == null or e.state == "morto":
			people.erase(uid)
			continue
		var lp := inv * e.position
		if Vector2(lp.x - focus.x, lp.z - focus.z).length() > radius * 1.5 or (people.size() > want + 4 and e.controller == "cidade"):
			world.remove_entity(e)
			people.erase(uid)
			continue
		if e.controller == "cidade":
			if _danger(e):
				e.controller = "ia"            # a IA civil assume (fugir, abrigar, pedir ajuda)
				continue
			_walk(e, people[uid], lp)
	var tries := 0
	while people.size() < want and tries < 6:
		tries += 1
		_spawn(focus)


func _danger(e: EntityState) -> bool:
	for o in world.spatial.query(e.position, 25.0):
		if o != e and o.is_active() and world.hostile(o.team, e.team) and not "objeto" in o.tags and not "civil" in o.tags:
			return true
	var heard: Dictionary = e.memory.get("ouviu", {})
	return not heard.is_empty() and float(heard.get("db", 0.0)) >= 80.0 and world.clock.time - float(heard.get("t", -99.0)) < 3.0


## Cantos da calçada da quadra (no sentido horário), no referencial da cidade.
func _corners(bl: Vector2i) -> Array:
	var r := plan.block_rect(bl.x, bl.y).grow(-CALCADA)
	return [Vector2(r.position.x, r.position.y), Vector2(r.end.x, r.position.y), Vector2(r.end.x, r.end.y), Vector2(r.position.x, r.end.y)]


func _spawn(focus: Vector3) -> void:
	var ang := rng.randf_range(0.0, TAU)
	var dd := rng.randf_range(radius * 0.35, radius)
	var p := Vector2(focus.x + cos(ang) * dd, focus.z + sin(ang) * dd)
	var bl := Vector2i(floori(p.x / plan.passo), floori(p.y / plan.passo))
	var rc := plan.block_rect(bl.x, bl.y)
	var c := rc.get_center()
	if not plan.inside(c.x, c.y) or plan.is_water(c.x, c.y):
		return
	var cs := _corners(bl)
	var k := rng.randi_range(0, 3)
	var a: Vector2 = cs[k]
	var b: Vector2 = cs[(k + 1) % 4]
	var q := a.lerp(b, rng.randf())
	var pos := xf * Vector3(q.x, plan.height(q.x, q.y) + 0.05, q.y)
	var d := def.duplicate(true)
	var cores: Dictionary = (d.get("corpo", {}) as Dictionary).get("cores", {}).duplicate()
	var tons := [Color("#5a6a7a"), Color("#7a4a3a"), Color("#3a5a3a"), Color("#6a6a5a"), Color("#4a3a6a"), Color("#8a7a5a"), Color("#2f3f5f")]
	cores.roupa = (tons[rng.randi_range(0, tons.size() - 1)] as Color).to_html(false)
	cores.pele = Color.from_hsv(0.07, rng.randf_range(0.25, 0.6), rng.randf_range(0.35, 0.9)).to_html(false)
	if d.has("corpo"):
		d.corpo.cores = cores
		d.corpo.altura = rng.randf_range(1.55, 1.9)
	var e := world.spawn(d, pos, team, "cidade")
	if e == null:
		return
	e.memory.morador = plan.id
	people[e.uid] = {"quadra": bl, "canto": (k + 1) % 4, "sentido": 1 if rng.randf() < 0.5 else -1}


## Anda até o próximo canto da calçada; na esquina, às vezes atravessa para a quadra vizinha.
func _walk(e: EntityState, st: Dictionary, lp: Vector3) -> void:
	var cs := _corners(st.quadra)
	var goal: Vector2 = cs[int(st.canto)]
	var to := Vector2(goal.x - lp.x, goal.y - lp.z)
	if to.length() < 1.2:
		var crossed := false
		if rng.randf() < 0.3:
			# atravessa: a quadra do outro lado da rua, no canto correspondente
			var k := int(st.canto)
			var step: Vector2i = [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1)][k] if rng.randf() < 0.5 else [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)][k]
			var nb: Vector2i = st.quadra + step
			var nc := plan.block_rect(nb.x, nb.y).get_center()
			if plan.inside(nc.x, nc.y) and not plan.is_water(nc.x, nc.y):
				st.quadra = nb
				var ncs := _corners(nb)
				var best := 0
				for i in 4:
					if (ncs[i] as Vector2).distance_to(goal) < (ncs[best] as Vector2).distance_to(goal):
						best = i
				st.canto = best
				crossed = true                 # primeiro chega ao canto do outro lado da rua
		if not crossed:
			st.canto = posmod(int(st.canto) + int(st.sentido), 4)
		goal = _corners(st.quadra)[int(st.canto)]
		to = Vector2(goal.x - lp.x, goal.y - lp.z)
	var dir := xf.basis * Vector3(to.x, 0.0, to.y).normalized()
	dir.y = 0.0
	dir = dir.normalized()
	var it := e.intent
	it.move_basis_yaw = 0.0
	it.move = Vector2(dir.x, -dir.z) * clampf(1.4 / maxf(e.props.num("velocidade", 6.0), 0.1), 0.15, 1.0)
	it.aim_dir = dir
	it.sprint = false


func clear() -> void:
	for uid in people.keys():
		var e := world.find(int(uid))
		if e != null:
			world.remove_entity(e)
	people.clear()
