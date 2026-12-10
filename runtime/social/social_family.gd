class_name SocialFamily
extends RefCounted
## Família e gerações (Parte 3, item F): casais têm filhos (ou adotam), que nascem como POPULAÇÃO
## na casa dos pais com o corpo e o jeito misturados dos dois, às vezes com o dom de um deles
## (desperta na adolescência, pelo surgimento) e com as relações da família — inclusive os rancores.
## Crianças crescem (corpo e força) ano a ano; com 18, entram em romance e em tudo o mais. A morte
## com herdeiro, o legado e os artefatos que passam ficam em `SocialWeb.kill` / `_legacy`.

const POR_DIA := 0.0011             # chance por dia de um casal que quer (≈ 1 filho a cada 2–3 anos)
const INTERVALO_DIAS := 600         # entre dois filhos do mesmo casal
const IDADE_MAX := 48.0
const ALTURA_BEBE := 0.55

var sw: SocialWeb


func _init(p_sw: SocialWeb) -> void:
	sw = p_sw


func step(n: int) -> void:
	_births(n)
	_grow()


func _births(n: int) -> void:
	var f := sqrt(sw.factor())
	for key in sw.d.lacos.keys():
		var l: Dictionary = sw.d.lacos.get(key, {})
		if str(l.get("tipo", "")) != "casal":
			continue
		var ab: PackedStringArray = str(key).split("|")
		var a := ab[0]
		var b := ab[1]
		if not (sw._alive_set.has(a) and sw._alive_set.has(b)) or not (bool(sw._phys.get(a, false)) and bool(sw._phys.get(b, false))):
			continue
		if str(sw._region_of.get(a, "")) != str(sw._region_of.get(b, "")):
			continue
		if sw.age(a) > IDADE_MAX or sw.age(b) > IDADE_MAX or not sw.adult(a) or not sw.adult(b):
			continue
		if sw.value(a, b, "afeto") < 50.0 or sw.value(b, a, "afeto") < 50.0:
			continue
		if sw._dia - int(sw.d.ultimos.get("filho|" + str(key), -9999)) < INTERVALO_DIAS:
			continue
		if sw.rng.randf() < 1.0 - pow(1.0 - POR_DIA * f, float(n)):
			sw.d.ultimos["filho|" + str(key)] = sw._dia
			birth(a, b)


static func _genero(rec: Dictionary) -> String:
	return str(rec.get("def", {}).get("identidade", {}).get("genero", ""))


## Nasce (ou é adotado) um filho do casal, na região deles. Devolve a instância.
func birth(a: String, b: String) -> String:
	var s := sw.s
	var ra: Dictionary = s.instances().get(a, {})
	var rb: Dictionary = s.instances().get(b, {})
	if ra.is_empty() or rb.is_empty():
		return ""
	var ga := _genero(ra)
	var gb := _genero(rb)
	var adopted := not ga.is_empty() and ga == gb
	var rng := ProcRng.new(absi(hash("%s|filho|%s|%s|%d" % [sw.seed_str, a, b, sw._dia])))
	var da: Dictionary = ra.get("def", {})
	var db: Dictionary = rb.get("def", {})
	var lib := ProcLibrary.shared()
	var cultura := str(da.get("identidade", {}).get("cultura", db.get("identidade", {}).get("cultura", "")))
	var sobrenome := _surname(str(da.get("nome", "")))
	if sobrenome.is_empty():
		sobrenome = _surname(str(db.get("nome", "")))
	var first := lib.name_for(rng.sub("nome"), cultura)
	var nome := (first + " " + sobrenome).strip_edges()
	var genero := "f" if rng.sub("genero").chance(0.5) else "m"
	var ca: Dictionary = da.get("corpo", {})
	var cb: Dictionary = db.get("corpo", {})
	var from_a := rng.sub("corpo").chance(0.5)
	var corpo: Dictionary = (ca if from_a else cb).duplicate(true)
	if not adopted:
		var cores: Dictionary = (corpo.get("cores", {}) as Dictionary).duplicate()
		var other: Dictionary = (cb if from_a else ca).get("cores", {})
		for k in ["cabelo", "pele"]:
			if other.has(k) and rng.sub("cor:" + k).chance(0.5):
				cores[k] = other[k]
		corpo.cores = cores
	var adult_h := (float(ca.get("altura", 1.7)) + float(cb.get("altura", 1.7))) * 0.5 * rng.sub("altura").range_f(0.94, 1.06)
	corpo.altura = ALTURA_BEBE
	corpo.musculatura = 0.05
	var pa: Dictionary = da.get("personalidade", {})
	var pb: Dictionary = db.get("personalidade", {})
	var pers := {}
	for k in ["agressividade", "cautela", "paciencia"]:
		pers[k] = clampf((float(pa.get(k, 0.5)) + float(pb.get(k, 0.5))) * 0.5 + rng.sub("p:" + k).range_f(-0.2, 0.2), 0.0, 1.0)
	var va: Dictionary = da.get("vida", {}).get("personalidade", {})
	var vb: Dictionary = db.get("vida", {}).get("personalidade", {})
	var vida_p := {}
	for k in ["disciplina", "curiosidade", "ambicao", "independencia", "disposicao_ensinar"]:
		vida_p[k] = clampf((float(va.get(k, 0.4)) + float(vb.get(k, 0.4))) * 0.5 + rng.sub("v:" + k).range_f(-0.25, 0.25), 0.0, 1.0)
	var rid := str(sw._region_of.get(a, ra.get("regiao", "")))
	var d := {
		"id": ForjaUUID.v4(), "tipo": "entidade", "schema_version": DefTypes.SCHEMA_VERSION, "revision": 1,
		"nome": nome, "titulo": "criança de %s" % sw.place_name(rid),
		"descricao": "%s de %s e %s, nascid%s em %s." % ["Filh" + ("a" if genero == "f" else "o") + (" adotiv" + ("a" if genero == "f" else "o") if adopted else ""), sw.nome(a), sw.nome(b), "a" if genero == "f" else "o", sw.place_name(rid)],
		"tags": ["gerado", "populacao", "crianca", "civil"], "universo": s.universe_id, "canon": "canon", "origem": "populacao",
		"identidade": {"genero": genero, "cultura": cultura, "lugar": sw.place_name(rid), "pais": [str(ra.get("def_id", "")), str(rb.get("def_id", ""))], "adotado": adopted},
		"feitos": [],
		"corpo": corpo,
		"altura_adulta": snappedf(adult_h, 0.01),
		"propriedades": {
			"forca": {"base": 2.0, "teto": "sem_teto"}, "integridade_max": {"base": 60.0}, "integridade": {"base": 60.0},
			"resistencia": {"base": 1.0}, "velocidade": {"base": 3.5}, "tecnica": {"base": 0.0},
			"idade": {"tipo": "float", "base": 0.0, "min": 0, "rotulo": "Idade", "unidade": "anos"},
		},
		"personalidade": pers,
		"derrota": {"politica": "incapacitar", "segundos": 8, "restaurar": 0.4},
		"vida": {"objetivos": [{"tipo": "sobreviver", "prioridade": 1.0}], "personalidade": vida_p, "percepcao": 20},
		"poderes": [],
	}
	var r := s.registry.save_def(d)
	if not bool(r.ok):
		return ""
	var iid := s.add_instance(r.def, rid, Vector3(rng.range_f(-4.0, 4.0), 0.0, rng.range_f(-4.0, 4.0)), int(ra.get("equipe", 0)), true)
	if iid.is_empty():
		return ""
	s.instances()[iid].importante = false
	sw.d.idade[iid] = 0.0
	sw.d.conhecidos[iid] = sw._dia
	var fam_c := sw.fam(iid)
	for p in [a, b]:
		SocialWeb._add_unique(fam_c.pais, p)
		SocialWeb._add_unique(sw.fam(p).filhos, iid)
		for sib in sw.fam(p).filhos:
			if str(sib) != iid:
				SocialWeb._add_unique(fam_c.irmaos, str(sib))
				SocialWeb._add_unique(sw.fam(str(sib)).irmaos, iid)
		sw.change(p, iid, {"afeto": 80.0, "confianca": 70.0})
		sw.change(iid, p, {"afeto": 75.0, "confianca": 75.0, "admiracao": 30.0})
		# Rancores da família passam para quem nasce nela (mais fracos).
		for enemy in sw.d.sent.get(p, {}):
			var e := str(enemy)
			if e == iid or e == a or e == b:
				continue
			var re := sw.value(p, e, "ressentimento")
			if re >= 55.0:
				sw.change(iid, e, {"ressentimento": re * 0.4, "confianca": -10.0})
				sw.remember(iid, e, "rancor_herdado", p)
	for sib in fam_c.irmaos:
		sw.change(iid, str(sib), {"afeto": 50.0, "confianca": 55.0})
		sw.change(str(sib), iid, {"afeto": 50.0, "confianca": 55.0})
	# Às vezes, o dom de um dos pais (acorda na adolescência).
	if not adopted:
		for p in [a, b]:
			var pr: Dictionary = s.instances()[p]
			var pws: Array = (pr.get("def", {}).get("poderes", []) as Array).duplicate()
			pws.append_array(pr.get("evolucao", {}).get("poderes_ganhos", []))
			if not pws.is_empty() and rng.sub("dom:" + p).chance(0.35):
				var pw: Variant = pws[0]
				sw.d.heranca[iid] = str(pw.get("id", "")) if pw is Dictionary else str(pw)
				break
	sw._alive.append(iid)
	sw._alive_set[iid] = true
	sw._region_of[iid] = rid
	if not sw._by_region.has(rid):
		sw._by_region[rid] = []
	(sw._by_region[rid] as Array).append(iid)
	sw._phys[iid] = true
	var kind := "adocao" if adopted else "nascimento"
	sw.chron("nascimento", sw.line(kind, {"a": sw.nome(a), "b": sw.nome(b), "c": nome, "lugar": sw.place_name(rid)}, iid), [iid, a, b], rid)
	for p in [a, b]:
		sw.deed(p, "adotou" if adopted else "teve_filho", {"b": nome})
	sw.rumor("boato", "%s e %s tiveram %s" % [sw.nome(a), sw.nome(b), nome] if not adopted else "%s e %s adotaram %s" % [sw.nome(a), sw.nome(b), nome], [a, b], rid)
	return iid


static func _surname(full: String) -> String:
	var parts := full.split(" ", false)
	if parts.size() < 2 or full.contains(","):
		return ""
	return parts[parts.size() - 1]


## Crianças crescem: uma vez por ano (no aniversário do registro), corpo e força acompanham a idade.
func _grow() -> void:
	for iid in sw._alive:
		var k := str(iid)
		var age := sw.age(k)
		if age >= 18.5:
			continue
		var y := int(floor(age))
		if int(sw.d.ultimos.get("cresce|" + k, -1)) >= y:
			continue
		sw.d.ultimos["cresce|" + k] = y
		var rec: Dictionary = sw.s.instances().get(k, {})
		var did := str(rec.get("def_id", ""))
		if rec.is_empty() or not sw.s.registry.has(did) or sw.s.registry.origem_de(did) == "autoral":
			continue
		var raw := sw.s.registry.get_raw(did)
		if not raw.has("altura_adulta"):
			continue
		var t := clampf(age / 18.0, 0.0, 1.0)
		var corpo: Dictionary = raw.get("corpo", {})
		corpo.altura = snappedf(lerpf(ALTURA_BEBE, float(raw.altura_adulta), t), 0.01)
		corpo.musculatura = snappedf(lerpf(0.05, 0.2, t), 0.01)
		raw.corpo = corpo
		var props: Dictionary = raw.get("propriedades", {})
		var ps := PropertySet.new()
		ps.from_dict(rec.get("props", {}))
		var gro := {"forca": lerpf(2.0, 9.0, t), "integridade_max": lerpf(60.0, 160.0, t), "resistencia": lerpf(1.0, 8.0, t), "velocidade": lerpf(3.5, 6.2, t)}
		for key in gro:
			if props.has(key):
				props[key].base = snappedf(float(gro[key]), 0.1)
			if ps.has(key) and ps.base.has(key):
				ps.base[key] = maxf(float(ps.base[key]), float(gro[key]))
		if props.has("integridade"):
			props.integridade.base = props.integridade_max.base
		if ps.base.has("idade"):
			ps.base.idade = age
		raw.propriedades = props
		if age >= 18.0:
			var tags: Array = raw.get("tags", [])
			tags.erase("crianca")
			raw.tags = tags
			raw.titulo = "gente de %s" % sw.place_name(str(sw._region_of.get(k, "")))
		var r := sw.s.registry.save_def(raw)
		if bool(r.ok):
			rec.def = r.def
			rec.def_rev = int(r.def.get("revision", 1))
			rec.props = ps.to_dict()
