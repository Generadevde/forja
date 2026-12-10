class_name PlanetSet
extends RefCounted
## Um pedaço do planeta como cenário fora do jogo (Cinema: remontar uma gravação feita no Meu
## Universo). Vem do `arena.planeta` que a gravação guarda (semente, tamanho, referencial e as cidades
## que estavam abertas): o mesmo chão (PlanetGround) para a simulação da cena e a mesma superfície e
## cidades para a tela. As posições da gravação são desse referencial.

static var _terrains := {}


static func has_planet(ar: Dictionary) -> bool:
	return ar.has("planeta") and (ar.planeta as Dictionary).has("frame")


static func terrain_of(ar: Dictionary) -> PlanetTerrain:
	var pl: Dictionary = ar.planeta
	var key := "%d|%s" % [int(pl.get("seed", 1)), JSON.stringify(pl.get("spec", {}))]
	if not _terrains.has(key):
		_terrains[key] = PlanetTerrain.new(PlanetSpec.new(pl.get("spec", {})), int(pl.get("seed", 1)))
	return _terrains[key]


static func frame_of(ar: Dictionary, t: PlanetTerrain) -> LocalFrame:
	return LocalFrame.from_dict(t.spec, ar.planeta.frame)


static func ground_of(ar: Dictionary) -> PlanetGround:
	var t := terrain_of(ar)
	return PlanetGround.new(t, frame_of(ar, t))


## Superfície (anel perto montado na hora) e cidades, dentro de `parent`.
static func build_visuals(parent: Node3D, ar: Dictionary) -> void:
	var t := terrain_of(ar)
	var fr := frame_of(ar, t)
	var g := PlanetGround.new(t, fr)
	var view := PlanetSurfaceView.new()
	view.name = "SuperficiePlaneta"
	parent.add_child(view)
	view.setup(t, g, fr)
	var zones := []
	for pl in ar.planeta.get("cidades", []):
		var cf := LocalFrame.at_global(t.spec, PlanetMath.of(pl.dir), float(pl.get("altura", 0.0)))
		var pg := PlanetGround.new(t, cf)
		var ground := func(x: float, z: float) -> float: return pg.surface_at(x, z)
		var water := func(x: float, z: float) -> bool: return t.height_dir(PlanetMath.normalized(cf.to_global(Vector3(x, 0.0, z)))) < 1.0
		var plan := CityPlan.new(pl, ground, water)
		var cv := CityView.new()
		var loja := str(ar.planeta.get("loja", ""))
		if not loja.is_empty():
			cv.state = CityState.open(loja, str(pl.id))
		parent.add_child(cv)
		cv.setup(plan, null)
		cv.set_frame_transform(cf.rebase_transform(fr))
		var focus: Vector3 = cv.transform.affine_inverse() * Vector3.ZERO
		for k in 40:
			cv.update(focus)
		zones.append([PlanetMath.of(pl.dir), cos(plan.raio * 1.04 / t.spec.radius())])
	view.set_tree_exclusions(zones)
	view.prime(Vector3.ZERO)
