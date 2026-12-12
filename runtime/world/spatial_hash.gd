class_name SpatialHash
extends RefCounted
## Grade espacial para consultas por raio sem varrer todas as entidades.

var cell: float = 4.0
var _cells: Dictionary = {}


func _init(p_cell: float = 4.0) -> void:
	cell = p_cell


var _big: Array = []            # corpos grandes: ocupam muitas células; entram em toda consulta que os alcança


func clear() -> void:
	_cells.clear()
	_big.clear()


func _key(x: int, z: int) -> int:
	return (x & 0xFFFF) << 16 | (z & 0xFFFF)


func insert(e: EntityState) -> void:
	if e.radius > cell:
		_big.append(e)
		return
	var k := _key(floori(e.position.x / cell), floori(e.position.z / cell))
	if not _cells.has(k):
		_cells[k] = []
	_cells[k].append(e)


func query(center: Vector3, r: float) -> Array:
	var out := []
	var x0 := floori((center.x - r) / cell) - 1
	var x1 := floori((center.x + r) / cell) + 1
	var z0 := floori((center.z - r) / cell) - 1
	var z1 := floori((center.z + r) / cell) + 1
	for x in range(x0, x1 + 1):
		for z in range(z0, z1 + 1):
			var k := _key(x, z)
			if _cells.has(k):
				out.append_array(_cells[k])
	for b in _big:
		var dx: float = b.position.x - center.x
		var dz: float = b.position.z - center.z
		if dx * dx + dz * dz <= (r + b.radius + cell) * (r + b.radius + cell):
			out.append(b)
	return out
