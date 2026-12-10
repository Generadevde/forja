class_name PlanetReplayGround
extends RefCounted
## O chão de um pedaço do planeta guardado numa gravação (`arena.planeta`: semente, tamanho e
## referencial): a mesma superfície para a simulação de uma cena do Cinema, sem nada de tela. A parte
## visual (superfície e cidades) fica em `PlanetSet` (presentation/).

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
