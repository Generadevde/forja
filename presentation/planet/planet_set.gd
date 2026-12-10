class_name PlanetSet
extends RefCounted
## Um pedaço do planeta como cenário fora do jogo (Cinema: remontar uma gravação feita no Meu
## Universo). Vem do `arena.planeta` que a gravação guarda (semente, tamanho, referencial e as cidades
## que estavam abertas): o mesmo chão (PlanetGround) para a simulação da cena e a mesma superfície e
## cidades para a tela. As posições da gravação são desse referencial.

## O chão (dados) vem de `PlanetReplayGround` (runtime/); aqui só a parte de tela.
static func has_planet(ar: Dictionary) -> bool:
	return PlanetReplayGround.has_planet(ar)


static func terrain_of(ar: Dictionary) -> PlanetTerrain:
	return PlanetReplayGround.terrain_of(ar)


static func frame_of(ar: Dictionary, t: PlanetTerrain) -> LocalFrame:
	return PlanetReplayGround.frame_of(ar, t)


static func ground_of(ar: Dictionary) -> PlanetGround:
	return PlanetReplayGround.ground_of(ar)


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
