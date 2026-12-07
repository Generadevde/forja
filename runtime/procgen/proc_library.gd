class_name ProcLibrary
extends RefCounted
## Regras do gerador (temas, culturas, biomas, histórias, leis). Vêm de JSON:
## res://content/procgen/*.json + user://forja/procgen/*.json (o usuário amplia sem código).

var data: Dictionary = {}
var errors: PackedStringArray = PackedStringArray()
static var _cached: ProcLibrary = null


static func shared() -> ProcLibrary:
	if _cached == null:
		_cached = ProcLibrary.new()
		_cached.load_all()
	return _cached


func load_all() -> void:
	data = {}
	for dir in ["res://content/procgen", "user://forja/procgen"]:
		var d := DirAccess.open(dir)
		if d == null:
			continue
		var files := d.get_files()
		files.sort()
		for f in files:
			if not f.ends_with(".json"):
				continue
			var r := AtomicFile.read_plain_json(dir.path_join(f))
			if not r.ok or typeof(r.data) != TYPE_DICTIONARY:
				errors.append("%s: %s" % [f, r.get("erro", "formato inválido")])
				continue
			data = ContentRegistry.deep_merge(data, r.data)


func section(name: String) -> Dictionary:
	return data.get(name, {})


func name_for(rng: ProcRng, culture: String = "") -> String:
	var cults := section("culturas")
	if cults.is_empty():
		return "Sem Nome"
	var c: Dictionary = cults.get(culture, cults[rng.pick(cults.keys())])
	var n := str(rng.pick(c.get("inicio", ["X"]))) + str(rng.pick(c.get("meio", [""]))) + str(rng.pick(c.get("fim", [""])))
	return n.capitalize() if n.length() > 1 else n


func fill(template: String, vars: Dictionary) -> String:
	var s := template
	for k in vars:
		s = s.replace("{%s}" % k, str(vars[k]))
	return s
