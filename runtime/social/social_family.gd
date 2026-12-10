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


## Quantos filhos nascem neste universo (FG-01): regra `filhos` — nenhum, poucos, normal, muitos.
func rate_name() -> String:
	var k := str(sw.rule("filhos"))
	return k if (sw.cfg.get("filhos_regra", {}) as Dictionary).has(k) else "normal"


func rate() -> float:
	return float(sw.cfg.get("filhos_regra", {}).get(rate_name(), {}).get("fator", 1.0))


func step(n: int) -> void:
	_births(n)
	_grow()
	_old_age(n)
	_newcomers()


## Velhice: a partir de certa idade a chance de morrer cresce a cada ano (dados em `velhice`).
func _old_age(n: int) -> void:
	var vc: Dictionary = sw.cfg.get("velhice", {})
	var from := float(vc.get("a_partir", 66))
	for iid in sw._alive.duplicate():
		var k := str(iid)
		var age := sw.age(k)
		# Cada espécie envelhece no seu tempo (Etapa 7): a velhice começa na mesma fração da vida.
		var from_k := from * maxf(0.3, Species.max_age(sw.species_of(k)) / 110.0)
		if age < from_k or k == sw.s.player_iid() or not bool(sw._phys.get(k, false)):
			continue
		if sw.s.instance_origin(k) == "autoral":
			continue                     # os seus personagens não morrem de velhice por trás (cânone protegido)
		var per_year := minf(float(vc.get("maximo_por_ano", 0.5)), (age - from_k + 1.0) * float(vc.get("por_ano_por_ano", 0.022)))
		if sw.rng.randf() < 1.0 - pow(1.0 - per_year / 365.0, float(n)):
			sw.kill(k, "", "velhice", str(sw._region_of.get(k, "")))


func _births(n: int) -> void:
	var f := sqrt(sw.factor()) * rate()
	if f <= 0.0:
		return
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
		if str(sw.species_of(a).get("reproducao", {}).get("tipo", "filhos")) == "nenhuma" or str(sw.species_of(b).get("reproducao", {}).get("tipo", "filhos")) == "nenhuma":
			continue                     # espécie que não se reproduz (constructo)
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
	# Espécies diferentes não geram filho de sangue (Etapa 7): o casal adota, e a criança é da
	# espécie de um dos dois.
	var adopted := (not ga.is_empty() and ga == gb) or sw.species_id(a) != sw.species_id(b)
	var rng := ProcRng.new(absi(hash("%s|filho|%s|%s|%d" % [sw.seed_str, a, b, sw._dia])))
	var da: Dictionary = ra.get("def", {})
	var db: Dictionary = rb.get("def", {})
	var lib := ProcLibrary.shared()
	var cultura := str(da.get("identidade", {}).get("cultura", db.get("identidade", {}).get("cultura", "")))
	var sobrenome := _surname(str(da.get("nome", "")))
	if sobrenome.is_empty():
		sobrenome = _surname(str(db.get("nome", "")))
	var from_a := rng.sub("corpo").chance(0.5)
	var child_sp := sw.species_id(a if from_a else b)
	var first := Species.name_for(Species.get_def(s.registry, child_sp), rng.sub("nome"), cultura)
	var nome := (first + " " + sobrenome).strip_edges()
	var genero := "f" if rng.sub("genero").chance(0.5) else "m"
	var ca: Dictionary = da.get("corpo", {})
	var cb: Dictionary = db.get("corpo", {})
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
		"especie": child_sp,
		"identidade": {"genero": genero, "cultura": cultura, "linhagem": sobrenome, "lugar": sw.place_name(rid), "pais": [str(ra.get("def_id", "")), str(rb.get("def_id", ""))], "adotado": adopted},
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
	# Às vezes o potencial de um dos pais (a curva de evolução dele) passa para o filho.
	if not adopted:
		for p0 in [a, b]:
			var evo: Dictionary = s.instances()[p0].get("def", {}).get("evolucao", {})
			if not (evo.get("propriedades", {}) as Dictionary).is_empty() and rng.sub("pot:" + p0).chance(0.4):
				d.evolucao = {"modalidade": str(evo.get("modalidade", "organica")), "propriedades": (evo.propriedades as Dictionary).duplicate(true)}
				d.potencial_herdado = true
				d.potencial_de = p0
				break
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
	var inherited := {"pais": [a, b], "adotado": adopted, "corpo_de": a if from_a else b, "personalidade": "a média dos dois, com o jeito próprio", "dom": "", "potencial": "", "rancores": []}
	if not sw.d.has("herdado"):
		sw.d.herdado = {}
	sw.d.herdado[iid] = inherited
	if bool(d.get("potencial_herdado", false)):
		inherited.potencial = str(d.potencial_de)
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
				# O inimigo jurado (ou odiado de verdade) pesa mais: "o filho do inimigo".
				var strong := re >= 70.0 or str(sw.d.juras.get(p, {}).get("alvo", "")) == e
				sw.change(iid, e, {"ressentimento": re * (0.8 if strong else 0.4), "confianca": -10.0})
				sw.remember(iid, e, "rancor_herdado", p)
				if not e in inherited.rancores:
					inherited.rancores.append(e)
				if not inherited.has("forca"):
					inherited.forca = {}
				inherited.forca[e] = maxf(float(inherited.forca.get(e, 0.0)), re * (0.8 if strong else 0.4))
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
				inherited.dom = p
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
		if y >= 16 and y <= 18 and sw.d.get("herdado", {}).has(k) and not bool(sw.d.herdado[k].get("agiu", false)):
			_come_of_age(k)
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
			# Adulto com ficha completa e objetivos próprios (FG-03), pelo jeito que tem.
			var vp: Dictionary = raw.get("vida", {}).get("personalidade", {})
			var goals: Array = []
			if float(vp.get("ambicao", 0.4)) >= 0.6:
				goals.append({"tipo": "ficar_mais_forte", "prioridade": 0.8})
			if float(vp.get("disciplina", 0.4)) >= 0.6:
				goals.append({"tipo": "superar", "prioridade": 0.6})
			if float(vp.get("curiosidade", 0.4)) >= 0.6:
				goals.append({"tipo": "explorar", "prioridade": 0.6})
			if goals.is_empty() or float(vp.get("independencia", 0.4)) < 0.45:
				goals.append({"tipo": "proteger", "prioridade": 0.7})
			goals.append({"tipo": "sobreviver", "prioridade": 0.5})
			var vida: Dictionary = raw.get("vida", {})
			vida.objetivos = goals
			raw.vida = vida
			var fem := str(raw.get("identidade", {}).get("genero", "")) == "f"
			var parents: Array = (sw.fam(k).get("pais", []) as Array).filter(func(x: Variant) -> bool: return sw.s.instances().has(str(x))).map(func(x: Variant) -> String: return sw.nome(str(x)))
			raw.descricao = "%s em %s%s." % ["Nascida e criada" if fem else "Nascido e criado", sw.place_name(str(sw._region_of.get(k, ""))), (", filh%s de %s" % ["a" if fem else "o", " e ".join(parents)]) if not parents.is_empty() else ""]
			sw.chron("maioridade", sw.line("maioridade", {"a": sw.nome(k), "lugar": sw.place_name(str(sw._region_of.get(k, ""))), "o": "a" if fem else "o", "pais": " e ".join(parents) if not parents.is_empty() else "gente do lugar"}, k + "adulto"), [k], str(sw._region_of.get(k, "")))
			sw.deed(k, "cresceu")
		var r := sw.s.registry.save_def(raw)
		if bool(r.ok):
			rec.def = r.def
			rec.def_rev = int(r.def.get("revision", 1))
			rec.props = ps.to_dict()


## Aos 16 quem cresceu com um rancor de família age por ele (FG-02, "o filho do inimigo"): jura
## vingança contra quem os pais odiavam, ou contra quem matou um deles — se o rancor ainda pesa.
func _come_of_age(k: String) -> void:
	if sw.d.juras.has(k) or k == sw.s.player_iid() or not sw.can_fight(k):
		return
	var best := ""
	var bv := 45.0
	# Os rancores que vieram da família ficam guardados em `herdado` (a memória comum se perde em 16 anos).
	for e0 in sw.d.get("herdado", {}).get(k, {}).get("rancores", []):
		var e := str(e0)
		if not sw._alive_set.has(e) or not sw.can_fight(e) or sw.blood(k, e):
			continue
		# Cresceu ouvindo esse nome em casa: o que herdou não se apaga como uma mágoa comum.
		var re := maxf(sw.value(k, e, "ressentimento"), float(sw.d.herdado[k].get("forca", {}).get(e, 0.0)))
		if re >= bv:
			bv = re
			best = e
	if best.is_empty():
		return
	var n0 := sw._buf.size()
	if sw.value(k, best, "ressentimento") < bv:
		sw.change(k, best, {"ressentimento": bv - sw.value(k, best, "ressentimento")})
	sw._avenge(k, best)
	if not sw.d.juras.has(k):
		return
	sw.d.juras[k].herdado = true
	sw.d.herdado[k].agiu = true
	for i in range(n0, sw._buf.size()):
		sw._buf[i].rancor_herdado = true
	var rid := str(sw._region_of.get(k, ""))
	sw.chron("jura", sw.line("rancor_agiu", {"a": sw.nome(k), "b": sw.nome(best), "motivo": str(sw.d.juras[k].get("motivo", ""))}, k + best + "herdado"), [k, best], rid, {"rancor_herdado": true, "peso": 7})
	sw.deed(k, "agiu_por_rancor", {"b": sw.nome(best)})


## Gente nova chega para morar quando um lugar esvazia (mortes, mudanças): sem isso, em décadas a
## cidade some. Só onde você povoou (`social.povoado`), até o piso (dados em `moradores`).
func _newcomers() -> void:
	var mc: Dictionary = sw.cfg.get("moradores", {})
	# Só chega gente enquanto o universo todo tem menos gente do que tinha (quem se mudou de cidade não conta como falta).
	var total := 0
	for k0 in sw.d.get("povoado", {}):
		total += int(sw.d.povoado[k0])
	if sw._alive.size() >= total:
		return
	for rid in sw.d.get("povoado", {}).keys():
		var r := str(rid)
		if sw.s.region(r).is_empty() or sw._live.has(r):
			continue
		if sw._dia - int(sw.d.ultimos.get("morador|" + r, -9999)) < int(mc.get("intervalo_dias", 45)):
			continue
		var adults := 0
		for x in sw._by_region.get(r, []):
			if sw.can_fight(str(x)):
				adults += 1
		if float(adults) >= float(sw.d.povoado[rid]) * float(mc.get("piso", 0.7)):
			continue
		sw.d.ultimos["morador|" + r] = sw._dia
		sw.d.moradores_n = int(sw.d.get("moradores_n", 0)) + 1
		var res := SocialWeb.populate(sw.s, r, 1, absi(hash(sw.seed_str + r + str(sw.d.moradores_n))), false)
		for iid in res.get("instancias", []):
			var k := str(iid)
			sw._meet(k)
			sw._alive.append(k)
			sw._alive_set[k] = true
			sw._region_of[k] = r
			if not sw._by_region.has(r):
				sw._by_region[r] = []
			(sw._by_region[r] as Array).append(k)
			sw._phys[k] = true
			sw._full[k] = true
			sw.chron("morador", sw.line("chegou_morar", {"a": sw.nome(k), "lugar": sw.place_name(r)}, k), [k], r)
