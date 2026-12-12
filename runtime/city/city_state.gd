class_name CityState
extends RefCounted
## O que mudou numa cidade (anexo II §49–51, primeira parte; persistência, §68 item 3): edifícios
## danificados ou destruídos, guardados pelo id estável ("lugar:quadra:lote") num arquivo por
## cidade. A cidade gerada nunca é gravada inteira — só as diferenças.
##
## Estrutura de um prédio = área construída (pavimentos × planta) × rigidez do tipo: uma casa cai
## com uma explosão que mal arranha uma torre de 60 andares.

const RIGIDEZ := {"torre_escritorios": 0.16, "residencial_alto": 0.14, "residencial_medio": 0.12, "comercio": 0.1, "sobrado": 0.11,
	"casa": 0.12, "casa_grande": 0.12, "casa_simples": 0.08, "fabrica": 0.09, "armazem": 0.07, "templo": 0.2, "hospital": 0.18,
	"escola": 0.14, "universidade": 0.15, "estacao": 0.16, "sede_governo": 0.22, "delegacia": 0.18, "bombeiros": 0.16, "estadio": 0.2,
	"mercado": 0.09, "monumento": 0.3}

var place_id := ""
var path := ""
var edificios: Dictionary = {}       # id -> {estado: danificado|destruido, integridade: 0..1}


static func open(dir: String, p_place_id: String) -> CityState:
	var s := CityState.new()
	s.place_id = p_place_id
	s.path = dir.path_join("cidades").path_join(p_place_id.replace(":", "_") + ".json") if not dir.is_empty() else ""
	if not s.path.is_empty():
		var r := AtomicFile.read_json(s.path)
		if r.ok and typeof(r.data) == TYPE_DICTIONARY:
			s.edificios = (r.data as Dictionary).get("edificios", {})
	return s


func save() -> Error:
	if path.is_empty():
		return OK
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	return AtomicFile.write_json(path, {"forja_cidade": 1, "lugar": place_id, "edificios": edificios})


func state_of(bid: String) -> Dictionary:
	return edificios.get(bid, {})


## CN-06: o criador apagou o prédio (não desenha, não colide, não leva dano). `on` false devolve.
func set_removed(bid: String, on: bool) -> void:
	if on:
		edificios[bid] = {"estado": "removido"}
	elif str(state_of(bid).get("estado", "")) == "removido":
		edificios.erase(bid)


func removed(bid: String) -> bool:
	return str(state_of(bid).get("estado", "")) == "removido"


func integrity(bid: String) -> float:
	return float(state_of(bid).get("integridade", 1.0))


static func structure(b: Dictionary) -> float:
	var area := float(b.tam[0]) * float(b.tam[2]) * maxf(float(b.andares), 1.0)
	return maxf(area * float(RIGIDEZ.get(str(b.tipo), 0.12)), 4.0)


## Explosão no referencial da cidade: dano pela energia, caindo com a distância até a parede mais
## perto. Devolve os ids que mudaram.
## `material`: de que as construções do lugar são feitas (arquitetura do povo, Etapa 8) — pedra
## aguenta mais a pancada, madeira e palha queimam e caem mais fácil. Vazio = como sempre foi.
func apply_blast(plan: CityPlan, center: Vector3, radius: float, energy: float, material: Dictionary = {}, tipo: String = "explosao") -> Array:
	var changed := []
	var mfac := Materials.structure_factor(material, tipo)
	if radius <= 0.0 or energy <= 0.0:
		return changed
	var t0 := plan.tile_of(center.x - radius - CityPlan.TILE * 0.5, center.z - radius - CityPlan.TILE * 0.5)
	var t1 := plan.tile_of(center.x + radius + CityPlan.TILE * 0.5, center.z + radius + CityPlan.TILE * 0.5)
	for tx in range(t0.x, t1.x + 1):
		for tz in range(t0.y, t1.y + 1):
			for b in plan.tile(Vector2i(tx, tz)).edificios:
				var bid := str(b.id)
				if str(state_of(bid).get("estado", "")) in ["destruido", "removido"]:
					continue
				var w := float(b.tam[0]) * 0.5
				var d := float(b.tam[2]) * 0.5
				var q := Vector2(clampf(center.x, float(b.x) - w, float(b.x) + w), clampf(center.z, float(b.z) - d, float(b.z) + d))
				var top := float(b.base) + float(b.tam[1]) + float(b.chao_alto) - float(b.base)
				var qy := clampf(center.y, float(b.base), top)
				var dist := Vector3(q.x, qy, q.y).distance_to(center)
				if dist > radius:
					continue
				var dmg := energy * (1.0 - dist / radius * 0.7) / structure(b) * mfac
				var integ := maxf(integrity(bid) - dmg, 0.0)
				var st := "intacto" if integ > 0.8 else ("danificado" if integ > 0.0 else "destruido")
				if integ < integrity(bid) - 0.001:
					if st == "intacto" and not edificios.has(bid):
						edificios[bid] = {"estado": "intacto", "integridade": integ}
					else:
						edificios[bid] = {"estado": st, "integridade": snappedf(integ, 0.001)}
					changed.append(bid)
	return changed


## Quadra do id (para saber que ladrilho redesenhar).
static func block_of(bid: String) -> Vector2i:
	var parts := bid.split(":")
	if parts.size() < 4:
		return Vector2i.ZERO
	return Vector2i(int(parts[parts.size() - 3]), int(parts[parts.size() - 2]))
