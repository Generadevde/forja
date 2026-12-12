class_name SocialTitans
extends RefCounted
## Titãs (Etapa 7, TI-01 a TI-04): entidades colossais, únicas, com nome e história. Dormem sob um
## lugar até serem despertados — por você (mão invisível), por um vilão ou pela regra do universo.
## Desperto, o titã é um acontecimento que anda: segue uma rota de região em região; as cidades
## evacuam, as forças do lugar reagem e os heróis decidem se enfrentam. A luta é por partes (pontos
## fracos) e por fases. Regras e frases em content/procgen/especies.json → titas.
## Estado em `social.titas`: {seq, lista: {id: titã}, ultimo_despertar}.

var sw: SocialWeb
var d: Dictionary
var rng := RandomNumberGenerator.new()   # sorteio próprio: não mexe na sequência do resto da vida social


func _init(p_sw: SocialWeb) -> void:
	sw = p_sw
	if not sw.d.has("titas"):
		sw.d.titas = {"seq": 0, "lista": {}, "ultimo_despertar": -9999}
	d = sw.d.titas
	if not d.has("lista"):
		d.lista = {}


static func cfg() -> Dictionary:
	return Species.rules().get("titas", {})


func _line(key: String, vars: Dictionary, salt: String) -> String:
	var opts: Array = cfg().get("frases", {}).get(key, [])
	if opts.is_empty():
		return key
	return sw._fill(str(opts[absi(hash(sw.seed_str + "|ti|" + key + "|" + salt)) % opts.size()]), vars)


func _vars(t: Dictionary, extra: Dictionary = {}) -> Dictionary:
	var v := {"nome": str(t.nome), "epiteto": str(t.epiteto), "lugar": sw.place_name(str(t.regiao))}
	v.merge(extra, true)
	return v


# ------------------------------------------------------------------ consulta

func all() -> Array:
	var out := []
	var ids: Array = d.lista.keys()
	ids.sort()
	for id in ids:
		out.append(d.lista[id])
	return out


func get_titan(id: String) -> Dictionary:
	return d.lista.get(id, {})


func awake() -> Array:
	return all().filter(func(t: Dictionary) -> bool: return str(t.estado) == "desperto")


func awake_in(rid: String) -> Dictionary:
	for t in awake():
		if str(t.regiao) == rid and not bool(t.get("andando", false)):
			return t
	return {}


func rate_name() -> String:
	var r: Variant = sw.rule("titas")
	return str(r) if r != null and cfg().get("regra", {}).has(str(r)) else "normal"


## Despertares por ano pela regra do universo.
func rate() -> float:
	return float(cfg().get("regra", {}).get(rate_name(), 0.33))


## Força do titã na régua de SocialWeb.strength (cresce com a altura; cai com as partes quebradas).
func strength(t: Dictionary) -> float:
	var h := float(t.get("altura", 60.0))
	return 2600.0 * pow(h / 40.0, 1.4) * (0.4 + 0.6 * float(t.get("vida", 1.0)))


func phase(t: Dictionary) -> int:
	var ph := 0
	for f in cfg().get("fases", []):
		if float(t.get("vida", 1.0)) < float(f.get("abaixo", 0.0)):
			ph += 1
	return ph


func phase_label(t: Dictionary) -> String:
	var ph := phase(t)
	var fs: Array = cfg().get("fases", [])
	return str(fs[ph - 1].get("rotulo", "")) if ph > 0 and ph <= fs.size() else ""


# ------------------------------------------------------------------ criar

## Ficha de entidade do titã (GERADO): colosso de dezenas a centenas de metros, com partes.
static func make_def(seed_value: int, opts: Dictionary = {}) -> Dictionary:
	var c := cfg()
	var rng := ProcRng.new(seed_value).sub("tita")
	var nm: Dictionary = c.get("nomes", {})
	var nome := str(opts.get("nome", ""))
	if nome.is_empty():
		nome = (str(rng.pick(nm.get("inicio", ["Org"]))) + str(rng.pick(nm.get("meio", [""]))) + str(rng.pick(nm.get("fim", ["roth"])))).capitalize()
	var hr: Array = c.get("altura", [35.0, 140.0])
	var h := float(opts.get("altura", snappedf(rng.range_f(float(hr[0]), float(hr[1])), 1.0)))
	var tone := str(rng.pick(["#6a6458", "#5a5a66", "#4a5a4a", "#6a4a3a", "#3a4252"]))
	var glow := str(rng.pick(["#ff7a1a", "#3ad8ff", "#c83aff", "#e8e04a", "#ff3a4a"]))
	var k := pow(h / 40.0, 1.4)
	var parts := []
	for p in c.get("partes", []):
		parts.append((p as Dictionary).duplicate(true))
	return {"id": ForjaUUID.v4(), "tipo": "entidade", "schema_version": DefTypes.SCHEMA_VERSION, "revision": 1,
		"nome": nome, "titulo": str(opts.get("epiteto", rng.pick(c.get("epitetos", ["o Antigo"])))),
		"descricao": "Titã de %d metros." % int(h), "tags": ["tita", "gerado", "monstro"], "origem": "gerado", "canon": "canon",
		"universo": str(opts.get("universo", "")), "importante": true,
		"corpo": {"forma": str(opts.get("anatomia", "colosso")), "altura": h, "largura": 1.1, "musculatura": 1.0,
			"cores": {"pele": tone, "detalhe": glow, "olhos": glow, "emissao": glow, "cabelo": tone}},
		"tita": {"partes": parts, "fraco_mult": float(c.get("fraco_mult", 3.0)), "fases": c.get("fases", []).duplicate(true)},
		"poderes": [],
		"propriedades": {"forca": {"base": roundf(220.0 * k)}, "integridade_max": {"base": roundf(9000.0 * k)}, "integridade": {"base": roundf(9000.0 * k)},
			"resistencia": {"base": roundf(120.0 + 60.0 * k)}, "velocidade": {"base": clampf(3.0 + h / 30.0, 3.5, 9.0)}, "massa": {"base": 400.0}},
		"personalidade": {"agressividade": 1.0, "cautela": 0.0, "paciencia": 0.2},
		"derrota": {"politica": "morrer"},
		"gerado_por": {"gerador": "SocialTitans", "seed": seed_value}}


## Um titã adormecido sob a região. Fica na biblioteca como GERADO (você pode promover a AUTORAL).
func create(rid: String, opts: Dictionary = {}) -> Dictionary:
	if sw.s.region(rid).is_empty():
		return {"ok": false, "erro": "região inexistente"}
	d.seq = int(d.get("seq", 0)) + 1
	var id := "tita_%d" % int(d.seq)
	var def: Dictionary = opts.get("def", {})
	if def.is_empty():
		var o := opts.duplicate()
		o.universo = sw.s.universe_id
		def = make_def(absi(hash("%s|tita|%d" % [sw.seed_str, int(d.seq)])), o)
		var r := sw.s.registry.save_def(def)
		if not bool(r.ok):
			return {"ok": false, "erro": str(r.get("erro", "não deu para gravar"))}
		def = r.def
	var hist: Array = cfg().get("historias", ["{nome} dorme sob {lugar}."])
	var t := {"id": id, "def_id": str(def.id), "nome": str(def.nome), "epiteto": str(def.get("titulo", "")), "altura": float(def.get("corpo", {}).get("altura", 60.0)),
		"historia": sw._fill(str(hist[absi(hash(sw.seed_str + id)) % hist.size()]), {"nome": str(def.nome), "lugar": sw.place_name(rid)}),
		"estado": "dormindo", "regiao": rid, "origem": rid, "vida": 1.0, "partes": {}, "rota": [], "passo": 0, "criado": sw._dia,
		"enfrentou": [], "evacuados": {}, "destruicao": {}}
	for p in def.get("tita", {}).get("partes", []):
		t.partes[str(p.id)] = 1.0
	d.lista[id] = t
	return {"ok": true, "id": id}


# ------------------------------------------------------------------ despertar (TI-04)

func _populated() -> Array:
	var out := []
	for r in sw.s.regions():
		var rid := str(r.get("id", ""))
		var n := 0
		for x in sw._by_region.get(rid, []):
			n += 1
		if n > 0:
			out.append([rid, n])
	out.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]) > int(b[1]) if int(a[1]) != int(b[1]) else str(a[0]) < str(b[0]))
	return out.map(func(x: Array) -> String: return str(x[0]))


## A rota: de onde dormia até as cidades (as mais povoadas primeiro, no máximo três paradas).
func _route(from: String) -> Array:
	var route := [from]
	for rid in _populated():
		if str(rid) != from and route.size() < 4:
			route.append(str(rid))
	return route


## Desperta o titã. modo: regra | mao | vilao; por: quem (instância) no caso do vilão.
func awaken(id: String, modo: String = "regra", por: String = "") -> Dictionary:
	var t := get_titan(id)
	if t.is_empty():
		return {"ok": false, "erro": "titã inexistente"}
	if str(t.estado) != "dormindo":
		return {"ok": false, "erro": "%s já está %s" % [str(t.nome), str(t.estado)]}
	# Dormiu, descansou: recupera meio corpo por ano de sono, e quem já o enfrentou pode enfrentar de novo
	# (antes ficava para sempre em 5% de vida, despertando sem que ninguém mais reagisse — P-340 d).
	t.vida = minf(1.0, float(t.get("vida", 1.0)) + float(sw._dia - int(t.get("dormiu", sw._dia))) / 360.0 * 0.5)
	t.enfrentou = []
	t.estado = "desperto"
	t.despertou = sw._dia
	t.por = por
	t.modo = modo
	t.rota = _route(str(t.regiao))
	t.passo = 0
	t.andando = false
	t.dias_aqui = 0
	d.ultimo_despertar = sw._dia
	var who: Array = [por] if not por.is_empty() else []
	sw.chron("tita_desperta", _line("desperta_" + modo, _vars(t, {"quem": sw.nome(por)}), id), who, str(t.regiao),
		{"tita": id, "destaque": true, "altura": float(t.altura)})
	if not por.is_empty():
		sw.deed(por, "despertou_tita", {"b": str(t.nome)})
	# Acordou dentro de um lugar com gente (ou não há outro lugar para onde ir): fica ali uns dias,
	# e a cidade reage na hora. Senão, põe-se a caminho da cidade mais próxima da rota.
	if not (sw._by_region.get(str(t.regiao), []) as Array).is_empty() or (t.rota as Array).size() <= 1:
		_arrive(t, true)
	else:
		_depart(t)
	return {"ok": true, "id": id}


# ------------------------------------------------------------------ o passo do dia

func step(days: int) -> void:
	rng.seed = absi(hash("%s|ti|%d" % [sw.seed_str, sw._dia]))
	var c := cfg()
	# A regra do universo: um despertar a cada tantos anos (só onde há gente para ver).
	var r := rate()
	if r > 0.0 and awake().is_empty() and sw._dia - int(d.get("ultimo_despertar", -9999)) >= 200 and not _populated().is_empty():
		if rng.randf() < 1.0 - pow(1.0 - r / 365.0, float(days)):
			var dorm := all().filter(func(t: Dictionary) -> bool: return str(t.estado) == "dormindo")
			var id := ""
			if not dorm.is_empty():
				id = str(dorm[rng.randi() % dorm.size()].id)
			else:
				# Ninguém dormia: um titã que ninguém conhecia acorda no lugar mais vazio.
				var regs := sw.s.regions()
				var pop := _populated()
				var wild := regs.filter(func(x: Dictionary) -> bool: return not str(x.get("id", "")) in pop)
				var where := str((wild if not wild.is_empty() else regs)[rng.randi() % (wild if not wild.is_empty() else regs).size()].get("id", ""))
				var cr := create(where)
				if bool(cr.ok):
					id = str(cr.id)
			if not id.is_empty():
				awaken(id, "regra")
	var weekly := (sw._dia % 7) < days or days >= 7
	if weekly:
		_villains(days)
	for t in awake():
		var left := days
		while left > 0 and str(t.estado) == "desperto":
			if bool(t.get("andando", false)):
				var need := int(t.get("chega", sw._dia)) - (sw._dia - left)
				if need > left:
					break
				left -= maxi(need, 0)
				_arrive(t, false)
			else:
				var stay := int(c.get("dias_na_cidade", 5)) - int(t.get("dias_aqui", 0))
				var k := mini(left, maxi(stay, 1))
				_stay(t, k)
				left -= k
				if str(t.estado) == "desperto" and int(t.get("dias_aqui", 0)) >= int(c.get("dias_na_cidade", 5)):
					_depart(t)


## Vilão forte e ambicioso que vive onde um titã dorme pode acordá-lo (TI-04).
func _villains(days: int) -> void:
	var weeks := maxi(1, days / 7)
	for t in all():
		if str(t.estado) != "dormindo" or not awake().is_empty():
			continue
		for x in sw._by_region.get(str(t.regiao), []):
			var v := str(x)
			if sw.plans.is_villain(v) and sw.can_fight(v) and v != sw.s.player_iid() and float(sw.traits(v).amb) >= 0.6 \
					and rng.randf() < 1.0 - pow(0.97, float(weeks)):
				awaken(str(t.id), "vilao", v)
				return


func _depart(t: Dictionary) -> void:
	var rota: Array = t.get("rota", [])
	var from := str(t.regiao)
	var left := float(t.destruicao.get(from, 0.0))
	if left >= 0.1 and not bool(t.get("contou_ruina", {}).get(from, false)):
		if not t.has("contou_ruina"):
			t.contou_ruina = {}
		t.contou_ruina[from] = true
		sw.chron("tita", _line("destroi_fim", _vars(t, {"lugar": sw.place_name(from), "pct": int(round(left * 100.0)),
			"estrago": "alguns estragos" if left < 0.3 else ("metade do lugar no chão" if left < 0.7 else "quase tudo em ruínas")}), str(t.id) + from + "df"), [], from, {"tita": str(t.id), "destruicao": left})
	_return_people(t, from)
	if int(t.passo) + 1 >= rota.size():
		t.estado = "dormindo"
		t.dormiu = sw._dia
		t.andando = false
		sw.chron("tita", _line("dorme", _vars(t), str(t.id) + str(sw._dia)), [], from, {"tita": str(t.id)})
		return
	t.passo = int(t.passo) + 1
	var to := str(rota[int(t.passo)])
	var span: Array = cfg().get("dias_por_trecho", [6, 14])
	t.andando = true
	t.destino = to
	t.chega = sw._dia + int(span[0]) + absi(hash(sw.seed_str + str(t.id) + to)) % (int(span[1]) - int(span[0]) + 1)
	sw.chron("tita", _line("anda", _vars(t, {"origem": sw.place_name(from), "destino": sw.place_name(to)}), str(t.id) + to), [], from,
		{"tita": str(t.id), "destino": to, "destaque": true})
	# A notícia corre na frente: a cidade no caminho evacua antes de ele chegar (TI-02).
	_evacuate(t, to)


func _arrive(t: Dictionary, woke_here: bool) -> void:
	if not woke_here:
		t.regiao = str(t.get("destino", t.regiao))
		t.andando = false
		sw.chron("tita", _line("chega", _vars(t), str(t.id) + str(t.regiao) + str(sw._dia)), [], str(t.regiao), {"tita": str(t.id), "destaque": true})
	else:
		_evacuate(t, str(t.regiao))
	t.dias_aqui = 0
	t.reagiu = false


## Quem mora no lugar foge para o povoado mais perto que não esteja no caminho. Heróis ficam
## para decidir; quem você encarna não é movido.
func _evacuate(t: Dictionary, rid: String) -> void:
	if (t.evacuados as Dictionary).has(rid):
		return
	var people: Array = (sw._by_region.get(rid, []) as Array).duplicate()
	people.sort()
	if people.is_empty():
		return
	var rota: Array = t.get("rota", [])
	var refuge := ""
	for r in sw.s.regions():
		var id := str(r.get("id", ""))
		if id != rid and not id in rota.slice(int(t.passo)):
			refuge = id
			break
	if refuge.is_empty():
		# Todo lugar está no caminho: foge para o que o titã alcança por último.
		var later: Array = rota.slice(int(t.passo))
		later.reverse()
		for id2 in later:
			if str(id2) != rid and str(id2) != str(t.regiao):
				refuge = str(id2)
				break
	if refuge.is_empty():
		for r in sw.s.regions():
			var id3 := str(r.get("id", ""))
			if id3 != rid and id3 != str(t.regiao):
				refuge = id3
				break
	if refuge.is_empty():
		t.evacuados[rid] = {"para": "", "quem": []}
		sw.chron("evacuacao", _line("sem_fuga", _vars(t, {"lugar": sw.place_name(rid)}), str(t.id) + rid), [], rid, {"tita": str(t.id)})
		return
	var moved := []
	for x in people:
		var k := str(x)
		if k == sw.s.player_iid() or not bool(sw._phys.get(k, false)):
			continue
		if sw.can_fight(k) and (sw.plans.is_hero(k) or sw.plans.is_villain(k)):
			continue                     # heróis (e vilões) não fogem: decidem o que fazer
		sw._relocate(k, refuge, rid)
		moved.append(k)
	t.evacuados[rid] = {"para": refuge, "quem": moved}
	if not moved.is_empty():
		sw.chron("evacuacao", _line("evacua", _vars(t, {"lugar": sw.place_name(rid), "destino": sw.place_name(refuge), "n": moved.size(),
			"fugiram": "1 morador fugiu" if moved.size() == 1 else "%d moradores fugiram" % moved.size(),
			"deixaram": "1 pessoa deixou" if moved.size() == 1 else "%d pessoas deixaram" % moved.size()}), str(t.id) + rid), [], rid,
			{"tita": str(t.id), "destaque": true, "n": moved.size()})


## "a cabeça", "o peito", "a perna direita": artigo pelo fim da primeira palavra.
static func _with_article(label: String) -> String:
	var l := label.strip_edges()
	if l.is_empty():
		return "um ponto"
	var first := l.split(" ")[0]
	return ("a " if first.ends_with("a") else "o ") + l


func _return_people(t: Dictionary, rid: String) -> void:
	var ev: Dictionary = t.evacuados.get(rid, {})
	t.evacuados.erase(rid)
	var back := 0
	for x in ev.get("quem", []):
		var k := str(x)
		if sw._alive_set.has(k) and str(sw._region_of.get(k, "")) == str(ev.get("para", "")) and not sw.s.instances()[k].has("viagem"):
			sw._relocate(k, rid, str(ev.para))
			back += 1
	# Heróis que vieram de outro lugar enfrentar o titã voltam para casa.
	var came: Dictionary = t.get("vieram", {}).get(rid, {})
	if t.has("vieram"):
		(t.vieram as Dictionary).erase(rid)
	for x in came:
		var h := str(x)
		if sw._alive_set.has(h) and str(sw._region_of.get(h, "")) == rid and not sw.s.instances()[h].has("viagem") and h != sw.s.player_iid():
			sw._relocate(h, str(came[x]), rid)
	if back > 0:
		sw.chron("evacuacao", _line("volta", _vars(t, {"lugar": sw.place_name(rid), "n": back, "voltaram": "1 morador voltou" if back == 1 else "%d moradores voltaram" % back}), str(t.id) + rid + "v"), [], rid, {"tita": str(t.id)})


## Os dias do titã num lugar: destrói, as forças do lugar reagem (uma vez) e os heróis decidem.
func _stay(t: Dictionary, days: int) -> void:
	var c := cfg()
	var rid := str(t.regiao)
	t.dias_aqui = int(t.get("dias_aqui", 0)) + days
	var has_town := (t.evacuados as Dictionary).has(rid) or not (sw._by_region.get(rid, []) as Array).is_empty()
	# Lugar sem povoado nenhum (só gente de passagem numa geleira) não tem o que derrubar.
	if has_town and sw.s.region(rid).has("bioma") and not str(sw.s.region(rid).get("bioma", "")) in ["cidade", "vila", "bosque", "ruinas", "deserto", "litoral", "planicie"] \
			and (t.evacuados.get(rid, {}).get("quem", []) as Array).size() + (sw._by_region.get(rid, []) as Array).size() < 4:
		has_town = false
	if has_town:
		var before := float(t.destruicao.get(rid, 0.0))
		# Titã maior derruba mais depressa (o de 40 m é a referência).
		var now := clampf(before + float(c.get("destruicao_por_dia", 0.12)) * float(days) * clampf(float(t.get("altura", 60.0)) / 60.0, 0.5, 2.5), 0.0, 0.95)
		t.destruicao[rid] = now
		if before < 0.3 and now >= 0.3:
			sw.chron("tita", _line("destroi", _vars(t, {"pct": int(now * 100.0)}), str(t.id) + rid + "d"), [], rid, {"tita": str(t.id), "destruicao": now})
			var pop: Dictionary = sw.s.state.data.get("populacao", {}).get(rid, {})
			if not pop.is_empty():
				pop.seguranca = minf(float(pop.get("seguranca", 1.0)), 0.3)
	if not bool(t.get("reagiu", false)) and has_town:
		t.reagiu = true
		_state_reacts(t)
	if sw._live.has(rid):
		return                           # com você na cena, quem enfrenta é quem está lá, de corpo inteiro
	_heroes_decide(t)


## As forças organizadas do território (exército, milícia, liga) enfrentam o titã: ferem, não param.
func _state_reacts(t: Dictionary) -> void:
	var rid := str(t.regiao)
	var data: Dictionary = sw.s.state.data
	var terr := {"reg:" + rid: true}
	for x in sw._by_region.get(rid, []) + (t.evacuados.get(rid, {}).get("quem", []) as Array):
		terr[sw.s.territory_of(str(x))] = true
	for oid in Organizations.all(data):
		var org: Dictionary = Organizations.all(data)[oid]
		if not Organizations.active(org) or not terr.has(str(org.get("territorio", ""))):
			continue
		if not str(org.get("tipo", "")) in ["exercito", "milicia", "liga_governamental", "protecao_civil", "liga_herois"]:
			continue
		var dmg: Array = cfg().get("dano_estado", [0.06, 0.16])
		t.vida = maxf(0.05, float(t.vida) - rng.randf_range(float(dmg[0]), float(dmg[1])))
		sw.chron("tita", _line("estado", _vars(t, {"org": str(org.get("nome", "as forças do lugar"))}), str(t.id) + str(oid)), [], rid, {"tita": str(t.id), "organizacao": str(oid)})
		Organizations.credit_org(org, "protecao", 2.0, sw._t, str(t.nome))
		return


## Cada herói ao alcance (no lugar, ou no refúgio ao lado) decide uma vez: enfrenta ou cuida dos outros.
func _heroes_decide(t: Dictionary) -> void:
	var rid := str(t.regiao)
	var near: Array = (sw._by_region.get(rid, []) as Array).duplicate()
	var refuge := str(t.evacuados.get(rid, {}).get("para", ""))
	if not refuge.is_empty():
		near.append_array(sw._by_region.get(refuge, []))
	near.sort()
	for x in near:
		var h := str(x)
		if str(t.estado) != "desperto":
			return
		if h in t.enfrentou or h == sw.s.player_iid() or not sw.can_fight(h) or not bool(sw._phys.get(h, false)) or not sw._full.has(h):
			continue
		var tr := sw.traits(h)
		var hero := sw.plans.is_hero(h) or (float(tr.dev) >= 0.7 and sw.strength(h) >= 900.0)
		if not hero or sw.plans.is_villain(h):
			continue
		(t.enfrentou as Array).append(h)
		var per: Dictionary = sw.s.instances()[h].get("def", {}).get("personalidade", {})
		var courage := float(tr.dev) * 0.5 + (1.0 - float(per.get("cautela", 0.5))) * 0.4 + float(tr.agr) * 0.2 + clampf(sw.strength(h) / strength(t), 0.0, 1.0) * 0.4
		if courage < float(cfg().get("coragem_minima", 0.45)):
			sw.chron("tita", _line("heroi_recua", _vars(t, {"heroi": sw.nome(h)}), str(t.id) + h), [h], rid, {"tita": str(t.id)})
			sw.deed(h, "evacuou_tita", {"b": str(t.nome), "lugar": sw.place_name(rid)})
			continue
		var de := str(sw._region_of.get(h, ""))
		if de != rid:
			# Veio de fora enfrentar: fica anotado de onde, para voltar para casa quando o titã partir ou cair.
			# (Quem foi evacuado DAQUI e voltou para lutar já está em casa.)
			if not h in (t.evacuados.get(rid, {}).get("quem", []) as Array):
				if not t.has("vieram"):
					t.vieram = {}
				if not (t.vieram as Dictionary).has(rid):
					t.vieram[rid] = {}
				t.vieram[rid][h] = de
			sw._relocate(h, rid, de)
		sw.chron("tita", _line("heroi_vai", _vars(t, {"heroi": sw.nome(h)}), str(t.id) + h + "vai"), [h], rid, {"tita": str(t.id)})
		face(t, h)


## Um combate fora da tela, por partes: o herói mira uma parte; ponto fraco dói o triplo.
## Devolve {parte, dano, caiu (o titã), heroi_caiu}.
func face(t: Dictionary, h: String) -> Dictionary:
	var c := cfg()
	var rid := str(t.regiao)
	var def: Dictionary = sw.s.registry.get_def(str(t.def_id)) if sw.s.registry.has(str(t.def_id)) else {}
	var parts: Array = def.get("tita", {}).get("partes", c.get("partes", []))
	var open := parts.filter(func(p: Dictionary) -> bool: return float(t.partes.get(str(p.id), 1.0)) > 0.0)
	if open.is_empty():
		open = parts
	var ratio := sw.strength(h) / maxf(1.0, strength(t))
	# Quem é forte ou paciente acha o ponto fraco; os outros batem onde alcançam.
	var weak := open.filter(func(p: Dictionary) -> bool: return bool(p.get("fraco", false)))
	var aim_weak := not weak.is_empty() and rng.randf() < clampf(0.25 + ratio * 0.5 + float(sw.traits(h).pac) * 0.3, 0.1, 0.9)
	var part: Dictionary = (weak if aim_weak else open)[rng.randi() % (weak if aim_weak else open).size()]
	var dmg := clampf(ratio * rng.randf_range(0.5, 1.1), 0.03, 0.6) * (float(c.get("fraco_mult", 3.0)) if bool(part.get("fraco", false)) else 1.0) * float(part.get("vida", 0.2))
	dmg = clampf(dmg, 0.02, 0.7)
	t.partes[str(part.id)] = 0.0
	t.vida = float(t.vida) - dmg
	var label := str(part.get("rotulo", "uma parte"))
	sw.deed(h, "enfrentou_tita", {"b": str(t.nome), "lugar": sw.place_name(rid)})
	if float(t.vida) <= 0.0:
		_fall(t, h, label)
		return {"parte": str(part.id), "dano": dmg, "caiu": true, "heroi_caiu": false}
	# O troco: quanto mais fraco o herói diante do titã (e mais furioso o titã), maior o risco.
	var risk := clampf(0.55 - ratio * 0.5 + 0.1 * float(phase(t)), 0.05, 0.8)
	var down := rng.randf() < risk
	if down and bool(sw.rule("mortes")) and sw.s.instance_origin(h) != "autoral" and rng.randf() < 0.5:
		var e := sw.chron("tita", _line("heroi_cai", _vars(t, {"heroi": sw.nome(h)}), str(t.id) + h + "cai"), [h], rid, {"tita": str(t.id), "destaque": true})
		var prev := sw._cause
		sw._cause = str(e.get("texto", ""))
		sw.kill(h, "", ", enfrentando %s" % str(t.nome), rid)
		sw._cause = prev
		return {"parte": str(part.id), "dano": dmg, "caiu": false, "heroi_caiu": true}
	sw.chron("tita", _line("heroi_fere", _vars(t, {"heroi": sw.nome(h), "parte": label, "a_parte": _with_article(label)}), str(t.id) + h + str(part.id)), [h], rid,
		{"tita": str(t.id), "parte": str(part.id), "destaque": true})
	return {"parte": str(part.id), "dano": dmg, "caiu": false, "heroi_caiu": false}


func _fall(t: Dictionary, h: String, part_label: String) -> void:
	var rid := str(t.regiao)
	t.estado = "derrubado"
	t.vida = 0.0
	t.caiu = {"dia": sw._dia, "por": h, "regiao": rid}
	t.andando = false
	sw.chron("tita_caiu", _line("derrubado", _vars(t, {"heroi": sw.nome(h) if not h.is_empty() else "alguém", "parte": part_label, "a_parte": _with_article(part_label)}), str(t.id) + "fim"), [h] if not h.is_empty() else [], rid,
		{"tita": str(t.id), "destaque": true})
	if not h.is_empty():
		sw.deed(h, "derrubou_tita", {"b": str(t.nome), "lugar": sw.place_name(rid)})
		sw.add_title(h, "quem derrubou %s" % str(t.nome))
		for x in sw._alive:
			if str(x) != h and (str(sw._region_of.get(str(x), "")) == rid or str(x) in t.evacuados.get(rid, {}).get("quem", [])):
				sw.change(str(x), h, {"admiracao": 25.0, "confianca": 10.0})
	_return_people(t, rid)
	for other in (t.evacuados as Dictionary).keys():
		_return_people(t, str(other))


# ------------------------------------------------------------------ de corpo inteiro

## O titã levou dano na cena: `frac` da vida total; `part` = parte quebrada ("" = corpo).
func live_damage(id: String, frac: float, part: String, by: String) -> void:
	var t := get_titan(id)
	if t.is_empty() or str(t.estado) != "desperto":
		return
	if not part.is_empty():
		t.partes[part] = 0.0
	t.vida = float(t.vida) - frac
	if not by.is_empty() and not by in t.enfrentou:
		(t.enfrentou as Array).append(by)
		sw.deed(by, "enfrentou_tita", {"b": str(t.nome), "lugar": sw.place_name(str(t.regiao))})


func live_fall(id: String, by: String) -> void:
	var t := get_titan(id)
	if t.is_empty() or str(t.estado) != "desperto":
		return
	_fall(t, by, "o ponto fraco")


## As fases do titã como ACONTECIMENTO do EventDirector (o mesmo motor do "chefe em fases" do
## gerador de confrontos): ao cair abaixo de cada limite ele fica mais forte e mais rápido, a terra
## treme e a tela avisa. Quem chama liga o papel "chefe" ao corpo do titã.
func live_event_def(t: Dictionary) -> Dictionary:
	var fs: Array = cfg().get("fases", [])
	var stages := [{"id": "luta", "nome": str(t.nome), "acoes": [{"acao": "anunciar", "texto": "%s, %s" % [str(t.nome), str(t.epiteto)], "estilo": "legenda", "duracao": 5}],
		"saidas": [{"quando": {"tipo": "propriedade", "papel": "chefe", "chave": "integridade", "fracao_abaixo": float(fs[0].abaixo)}, "para": "fase_1"}] if not fs.is_empty() else []}]
	for i in fs.size():
		var f: Dictionary = fs[i]
		var st := {"id": "fase_%d" % (i + 1), "nome": str(f.get("rotulo", "Fase")), "acoes": [
			{"acao": "modificar", "papel": "chefe", "chave": "forca", "op": "multiplicar", "valor": float(f.get("forca", 1.2)) / (float(fs[i - 1].get("forca", 1.0)) if i > 0 else 1.0), "duracao": -1},
			{"acao": "modificar", "papel": "chefe", "chave": "velocidade", "op": "multiplicar", "valor": float(f.get("velocidade", 1.1)) / (float(fs[i - 1].get("velocidade", 1.0)) if i > 0 else 1.0), "duracao": -1},
			{"acao": "tremor", "intensidade": 0.8, "duracao": 1.5},
			{"acao": "anunciar", "texto": "%s: %s!" % [str(t.nome), str(f.get("rotulo", "fúria")).to_lower()], "estilo": "legenda", "duracao": 4}], "saidas": []}
		if i + 1 < fs.size():
			st.saidas = [{"quando": {"tipo": "propriedade", "papel": "chefe", "chave": "integridade", "fracao_abaixo": float(fs[i + 1].abaixo)}, "para": "fase_%d" % (i + 2)}]
		stages.append(st)
	return {"id": "tita:" + str(t.id), "tipo": "evento", "nome": "%s, %s" % [str(t.nome), str(t.epiteto)], "descricao": str(t.historia), "tags": ["tita"],
		"escala": "local", "nivel_simulacao": "detalhado", "duracao": 100000.0, "desfecho_tempo": "impasse",
		"local": {"nome": sw.place_name(str(t.regiao)), "centro": [0, 0, 0]}, "gatilho": {"tipo": "manual"},
		"vinculos": {"chefe": 0}, "participantes": [{"papel": "chefe", "comportamento": "combater"}],
		"inicio": ["luta"], "etapas": stages, "objetivos": [],
		"desfechos": [{"id": "caiu", "nome": "%s caiu" % str(t.nome), "quando": {"tipo": "papel_derrotado", "papel": "chefe"}, "texto": "%s caiu." % str(t.nome)},
			{"id": "impasse", "nome": "Sem desfecho", "texto": ""}]}


func describe(t: Dictionary) -> String:
	var st := {"dormindo": "dorme sob %s" % sw.place_name(str(t.regiao)), "derrubado": "caiu em %s" % sw.place_name(str(t.get("caiu", {}).get("regiao", t.regiao))),
		"desperto": ("a caminho de %s (chega no dia %d)" % [sw.place_name(str(t.get("destino", ""))), int(t.get("chega", 0))]) if bool(t.get("andando", false)) else "em %s" % sw.place_name(str(t.regiao))}
	var broken := 0
	for p in t.partes:
		if float(t.partes[p]) <= 0.0:
			broken += 1
	var ph := phase_label(t)
	return "%s, %s — %d m — %s%s%s" % [str(t.nome), str(t.epiteto), int(t.altura), str(st.get(str(t.estado), "")),
		" • vida %d%%, %d parte(s) quebrada(s)" % [int(maxf(0.0, float(t.vida)) * 100.0), broken] if str(t.estado) == "desperto" else "",
		" • " + ph if not ph.is_empty() and str(t.estado) == "desperto" else ""]
