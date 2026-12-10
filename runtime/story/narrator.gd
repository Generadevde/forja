class_name Narrator
extends RefCounted
## O narrador (Etapa 5, NR-01 a NR-04). Lê a rede de relações, sentimentos, rumores e poder e
## procura SITUAÇÕES com potencial, por padrões que são dados (`content/procgen/situacoes.json` e
## os seus, em `user://forja/situacoes.json`): triângulo amoroso, aprendiz perto do segredo do
## mestre, dois rivais na mesma cidade, ressentimento com uma chance de poder, um artefato perto
## de alguém ambicioso. Cada situação vira um fio (GP-08) e, quando amadurece, um ACONTECIMENTO
## feito com as ações que a simulação já tem (duelo, corte, ciúme, segredo revelado, despertar…).
## Fora da tela o acontecimento é resolvido nos dados; se as pessoas estão de corpo inteiro, ele
## fica pendente e o `UniverseWorld` o começa pelo EventDirector (`live_event_def`).
## Intensidade: a regra `frequencia` (calmo, normal, novela). Limite de situações abertas ao mesmo
## tempo por região: regra `fios_por_regiao`.

const DATA_PATH := "res://content/procgen/situacoes.json"
const ENCERRADAS_MAX := 40
static var user_path := "user://forja/situacoes.json"
static var _cfg_cache: Dictionary = {}

var sw: SocialWeb
var d: Dictionary                     # sw.d.narrador: {abertas: [], encerradas: [], desligados: {}, n}


func _init(p_sw: SocialWeb) -> void:
	sw = p_sw
	if not sw.d.has("narrador"):
		sw.d.narrador = {}
	d = sw.d.narrador
	for k in ["abertas", "encerradas"]:
		if not d.has(k):
			d[k] = []
	if not d.has("desligados"):
		d.desligados = {}


static func cfg() -> Dictionary:
	if _cfg_cache.is_empty():
		var f := FileAccess.open(DATA_PATH, FileAccess.READ)
		if f != null:
			var p: Variant = JSON.parse_string(f.get_as_text())
			if typeof(p) == TYPE_DICTIONARY:
				_cfg_cache = p
	return _cfg_cache


# ================================================================== padrões (NR-04)

## Os seus padrões (arquivo do usuário, vale para todos os universos).
static func user_patterns() -> Array:
	if not FileAccess.file_exists(user_path):
		return []
	var f := FileAccess.open(user_path, FileAccess.READ)
	if f == null:
		return []
	var p: Variant = JSON.parse_string(f.get_as_text())
	if typeof(p) != TYPE_DICTIONARY:
		return []
	var list: Variant = (p as Dictionary).get("padroes", [])
	if typeof(list) != TYPE_ARRAY:
		return []
	var out := []
	for x in list:
		# Arquivo mexido à mão: o que não está inteiro é ignorado (nunca derruba o narrador).
		if typeof(x) != TYPE_DICTIONARY or not validate(x).is_empty() or str((x as Dictionary).get("id", "")).is_empty():
			continue
		var q: Dictionary = (x as Dictionary).duplicate(true)
		var am: Variant = q.get("amadurece")
		if typeof(am) != TYPE_ARRAY or (am as Array).is_empty() or not (typeof(am[0]) in [TYPE_INT, TYPE_FLOAT]):
			q.amadurece = [10, 30]
		if typeof(q.get("titulo")) != TYPE_ARRAY or (q.titulo as Array).is_empty():
			q.titulo = ["%s: {a} e {b}" % str(q.nome)]
		if typeof(q.get("muda")) != TYPE_STRING:
			q.muda = ""
		q.origem = "seu"
		out.append(q)
	return out


## O que está errado num padrão ("" se está certo).
static func validate(p: Dictionary) -> String:
	if typeof(p.get("nome", "")) != TYPE_STRING or str(p.get("nome", "")).strip_edges().is_empty():
		return "o padrão precisa de um nome"
	if typeof(p.get("condicao", {})) != TYPE_DICTIONARY:
		return "condição desconhecida"
	var c: Dictionary = p.get("condicao", {}) if typeof(p.get("condicao", {})) == TYPE_DICTIONARY else {}
	if not (cfg().get("condicoes", {}) as Dictionary).has(str(c.get("tipo", ""))):
		return "condição desconhecida"
	if str(c.get("tipo", "")) == "sentimento" and not str(c.get("sentimento", "")) in SocialWeb.KEYS:
		return "escolha o sentimento"
	var evs: Variant = p.get("acontecimentos", [])
	if typeof(evs) != TYPE_ARRAY or (evs as Array).is_empty():
		return "escolha ao menos um acontecimento possível"
	for e in evs:
		if not (cfg().get("acontecimentos", {}) as Dictionary).has(str(e)):
			return "acontecimento desconhecido: %s" % str(e)
	return ""


## Grava um padrão seu (novo, ou substitui o de mesmo id). Devolve {ok, id, erro}.
static func save_user_pattern(p: Dictionary) -> Dictionary:
	var err := validate(p)
	if not err.is_empty():
		return {"ok": false, "erro": err}
	var list := user_patterns()
	var q := p.duplicate(true)
	q.nome = str(q.nome).strip_edges()
	if str(q.get("id", "")).is_empty():
		q.id = "meu_%d_%d" % [int(Time.get_unix_time_from_system()), list.size()]
	q.origem = "seu"
	if not q.has("amadurece"):
		q.amadurece = [10, 30]
	if typeof(q.get("titulo")) != TYPE_ARRAY or (q.titulo as Array).is_empty():
		q.titulo = ["%s: {a} e {b}" % q.nome]
	if str(q.get("muda", "")).is_empty():
		q.muda = "Quando amadurecer: " + ", ".join((q.acontecimentos as Array).map(func(e: Variant) -> String: return str(cfg().acontecimentos.get(str(e), e)).to_lower())) + "."
	var found := false
	for i in list.size():
		if str(list[i].id) == str(q.id):
			list[i] = q
			found = true
	if not found:
		list.append(q)
	DirAccess.make_dir_recursive_absolute(user_path.get_base_dir())
	var f := FileAccess.open(user_path, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "erro": "não deu para gravar"}
	f.store_string(JSON.stringify({"versao": 1, "padroes": list}, "\t"))
	f.close()
	return {"ok": true, "id": str(q.id)}


static func delete_user_pattern(id: String) -> bool:
	var list := user_patterns()
	var keep := list.filter(func(x: Dictionary) -> bool: return str(x.id) != id)
	if keep.size() == list.size():
		return false
	var f := FileAccess.open(user_path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify({"versao": 1, "padroes": keep}, "\t"))
	f.close()
	return true


## Todos os padrões (da FORJA e os seus), com `ligado` conforme este universo.
func patterns() -> Array:
	var out := []
	for p in cfg().get("padroes", []):
		var q: Dictionary = (p as Dictionary).duplicate(true)
		q.origem = "forja"
		out.append(q)
	for p in user_patterns():
		out.append((p as Dictionary).duplicate(true))
	for p in out:
		p.ligado = not (d.desligados as Dictionary).has(str(p.id))
	return out


func set_enabled(id: String, on: bool) -> void:
	if on:
		(d.desligados as Dictionary).erase(id)
	else:
		d.desligados[id] = true


func pattern(id: String) -> Dictionary:
	for p in patterns():
		if str(p.id) == id:
			return p
	return {}


func limit() -> int:
	var v: Variant = sw.rule("fios_por_regiao")
	return maxi(0, int(v)) if v != null else int(cfg().get("fios_por_regiao", 3))


func open_in(rid: String) -> int:
	return (d.abertas as Array).filter(func(x: Dictionary) -> bool: return str(x.regiao) == rid).size()


# ================================================================== procurar (NR-01)

func _same_place(a: String, b: String) -> String:
	var ra := str(sw._region_of.get(a, ""))
	return ra if not ra.is_empty() and ra == str(sw._region_of.get(b, "")) else ""


func _ok(iid: String) -> bool:
	return sw._alive_set.has(iid) and sw.can_fight(iid)


## As situações que este padrão enxerga agora: [{a, b, c, item, regiao}].
func candidates(p: Dictionary) -> Array:
	var out := []
	var c: Dictionary = p.get("condicao", {})
	var sd := sw.d
	match str(c.get("tipo", "")):
		"triangulo":
			for key in sd.lacos:
				if not str(sd.lacos[key].get("tipo", "")) in ["namoro", "casal"]:
					continue
				var ab: PackedStringArray = str(key).split("|")
				for side in 2:
					var a := ab[side]
					var b := ab[1 - side]
					var rid := _same_place(a, b)
					if rid.is_empty() or not _ok(a) or not _ok(b):
						continue
					for cc in sw._by_region.get(rid, []):
						var x := str(cc)
						if x == a or x == b or not sw.adult(x) or not sw.romance_ok(x, b):
							continue
						if sw.value(x, b, "atracao") >= float(c.get("atracao", 65)) and sw.value(x, b, "afeto") >= float(c.get("afeto", 35)):
							out.append({"a": a, "b": b, "c": x, "item": "", "regiao": rid})
		"segredo_mestre":
			for ap in sd.mestres:
				var m := str(sd.mestres[ap])
				if not sw._alive_set.has(str(ap)) or not sw._alive_set.has(m):
					continue
				for sc in sw.secrets_of(m):
					if not (sc.conhecem as Dictionary).has(str(ap)):
						out.append({"a": str(ap), "b": m, "c": "", "item": "", "regiao": str(sw._region_of.get(str(ap), "")), "segredo": str(sc.id)})
						break
		"rivais":
			for key in sd.lacos:
				if str(sd.lacos[key].get("tipo", "")) != "rivais":
					continue
				var ab2: PackedStringArray = str(key).split("|")
				var rid2 := _same_place(ab2[0], ab2[1])
				if rid2.is_empty() or not _ok(ab2[0]) or not _ok(ab2[1]):
					continue
				var first := ab2[0] if sw.value(ab2[0], ab2[1], "ressentimento") >= sw.value(ab2[1], ab2[0], "ressentimento") else ab2[1]
				out.append({"a": first, "b": ab2[1] if first == ab2[0] else ab2[0], "c": "", "item": "", "regiao": rid2})
		"rancor_poder":
			for a in sd.sent:
				var aa := str(a)
				if not _ok(aa) or not sw.rise.commoner(aa):
					continue
				var best := ""
				var bv := float(c.get("ressentimento", 70))
				for b in sd.sent[a]:
					if sw._alive_set.has(str(b)) and sw.value(aa, str(b), "ressentimento") >= bv:
						bv = sw.value(aa, str(b), "ressentimento")
						best = str(b)
				if best.is_empty():
					continue
				var rid3 := str(sw._region_of.get(aa, ""))
				var chance := ""
				for uid in sw._held.get(aa, []):
					if SocialWeb.notable_item(sw.s.items().get(uid, {})):
						chance = str(uid)
				if chance.is_empty():
					chance = _loose_item(rid3)
				if chance.is_empty() and not (sd.heranca.has(aa) or bool(sw.traits(aa).forte)):
					continue
				out.append({"a": aa, "b": best, "c": "", "item": chance, "regiao": rid3})
		"artefato_ambicioso":
			for uid in sw.s.items():
				var it: Dictionary = sw.s.items()[uid]
				if not SocialWeb.notable_item(it):
					continue
				var h := str(it.get("portador_inst", ""))
				var rid4 := str(sw._region_of.get(h, "")) if not h.is_empty() else str(it.get("regiao", ""))
				if rid4.is_empty() or not str(it.get("dentro", "")).is_empty():
					continue
				for x in sw._by_region.get(rid4, []):
					var xx := str(x)
					if xx == h or not _ok(xx) or float(sw.traits(xx).amb) < float(c.get("ambicao", 0.6)):
						continue
					if not h.is_empty() and not sw.items.can_dispute(xx, h):
						continue                 # não se abre um fio que nunca pode acontecer
					out.append({"a": xx, "b": h, "c": "", "item": str(uid), "regiao": rid4})
					break
		"odio_especies":
			# Etapa 7 (ES-04): só existe onde as Regras do universo dizem que duas espécies se odeiam.
			var table: Dictionary = sw.species_relations()
			if not table.is_empty():
				for rid6 in sw._by_region:
					var here: Array = sw._by_region[rid6]
					for i6 in here.size():
						var a6 := str(here[i6])
						if not _ok(a6):
							continue
						for j6 in range(i6 + 1, here.size()):
							var b6 := str(here[j6])
							if not _ok(b6) or Species.relation(table, sw.species_id(a6), sw.species_id(b6)) != "odio":
								continue
							var first6 := a6 if sw.value(a6, b6, "ressentimento") >= sw.value(b6, a6, "ressentimento") else b6
							var other6 := b6 if first6 == a6 else a6
							if sw.value(first6, other6, "ressentimento") >= float(c.get("ressentimento", 20)):
								out.append({"a": first6, "b": other6, "c": "", "item": "", "regiao": str(rid6)})
		"sentimento":
			var key2 := str(c.get("sentimento", "ressentimento"))
			var minv := float(c.get("minimo", 60))
			for a in sd.sent:
				var a3 := str(a)
				if not _ok(a3):
					continue
				for b in sd.sent[a]:
					var b3 := str(b)
					if not _ok(b3) or sw.value(a3, b3, key2) < minv:
						continue
					var rid5 := _same_place(a3, b3)
					if bool(c.get("mesma_cidade", true)) and rid5.is_empty():
						continue
					out.append({"a": a3, "b": b3, "c": "", "item": "", "regiao": rid5 if not rid5.is_empty() else str(sw._region_of.get(a3, ""))})
	return out


func _loose_item(rid: String) -> String:
	if rid.is_empty():
		return ""
	for uid in sw.s.items():
		var it: Dictionary = sw.s.items()[uid]
		if SocialWeb.notable_item(it) and str(it.get("portador_inst", "")).is_empty() and str(it.get("regiao", "")) == rid and str(it.get("dentro", "")).is_empty():
			return str(uid)
	return ""


static func _key(pid: String, c: Dictionary) -> String:
	return "%s|%s|%s|%s|%s" % [pid, str(c.get("a", "")), str(c.get("b", "")), str(c.get("c", "")), str(c.get("item", ""))]


func _vars(c: Dictionary) -> Dictionary:
	return {"a": sw.nome(str(c.get("a", ""))) if not str(c.get("a", "")).is_empty() else "alguém",
		"b": sw.nome(str(c.get("b", ""))) if not str(c.get("b", "")).is_empty() else "alguém",
		"c": sw.nome(str(c.get("c", ""))) if not str(c.get("c", "")).is_empty() else "alguém",
		"item": sw.items.item_name(str(c.item)) if not str(c.get("item", "")).is_empty() else "um artefato",
		"lugar": sw.place_name(str(c.get("regiao", "")))}


## Abre uma situação (vira um fio). Devolve a situação, ou {} se não coube (limite da região,
## já aberta, ou esfriando depois de uma igual).
func open(p: Dictionary, c: Dictionary, force: bool = false) -> Dictionary:
	var key := _key(str(p.id), c)
	var rid := str(c.get("regiao", ""))
	if (d.abertas as Array).any(func(x: Dictionary) -> bool: return str(x.chave) == key):
		return {}
	if not force:
		if open_in(rid) >= limit():
			return {}
		if sw._dia - int(sw.d.ultimos.get("sit|" + key, -9999)) < int(cfg().get("esfria_dias", 120)):
			return {}
	var am: Array = p.get("amadurece", [10, 30])
	var lo := int(am[0])
	var hi := maxi(lo, int(am[1]) if am.size() > 1 else lo)
	var titles: Array = p.get("titulo", ["{a} e {b}"])
	d.n = int(d.get("n", 0)) + 1
	var sit := {"id": "sit_%d" % int(d.n), "chave": key, "padrao": str(p.id), "nome": str(p.get("nome", "")),
		"a": str(c.get("a", "")), "b": str(c.get("b", "")), "c": str(c.get("c", "")), "item": str(c.get("item", "")), "regiao": rid,
		"segredo": str(c.get("segredo", "")), "dia": sw._dia, "amadurece": sw._dia + lo + (absi(hash(sw.seed_str + key)) % (hi - lo + 1)),
		"titulo": sw._fill(str(titles[absi(hash(sw.seed_str + key + "t")) % titles.size()]), _vars(c)),
		"muda": sw._fill(str(p.get("muda", "")), _vars(c)), "estado": "aberta"}
	(d.abertas as Array).append(sit)
	sw.d.ultimos["sit|" + key] = sw._dia
	return sit


func _people(sit: Dictionary) -> Array:
	var out := []
	for k in ["a", "b", "c"]:
		if not str(sit.get(k, "")).is_empty():
			out.append(str(sit[k]))
	return out


func _close(sit: Dictionary, outcome: String, how: String) -> void:
	sit.estado = how
	sit.desfecho = outcome
	sit.fim_dia = sw._dia
	(d.abertas as Array).erase(sit)
	(d.encerradas as Array).append(sit)
	while (d.encerradas as Array).size() > ENCERRADAS_MAX:
		(d.encerradas as Array).pop_front()


## A situação ainda existe? (as pessoas vivas, no mesmo lugar quando o padrão pede, o item lá)
## Conferência direta, sem varrer a cidade inteira de novo.
func still_valid(sit: Dictionary) -> bool:
	var p := pattern(str(sit.padrao))
	if p.is_empty():
		return false
	var a := str(sit.a)
	var b := str(sit.b)
	var c := str(sit.get("c", ""))
	var c0: Dictionary = p.get("condicao", {})
	match str(c0.get("tipo", "")):
		"triangulo":
			return _ok(a) and _ok(b) and sw._alive_set.has(c) and sw.bond(a, b) in ["namoro", "casal"] and not _same_place(a, b).is_empty() \
				and str(sw._region_of.get(c, "")) == str(sw._region_of.get(b, "")) and sw.value(c, b, "atracao") >= float(c0.get("atracao", 65)) - 15.0
		"segredo_mestre":
			if not (sw._alive_set.has(a) and sw._alive_set.has(b)) or str(sw.d.mestres.get(a, "")) != b:
				return false
			return sw.secrets_of(b).any(func(sc: Dictionary) -> bool: return not (sc.conhecem as Dictionary).has(a))
		"rivais":
			return _ok(a) and _ok(b) and sw.bond(a, b) == "rivais" and not _same_place(a, b).is_empty()
		"rancor_poder":
			return _ok(a) and sw._alive_set.has(b) and sw.rise.commoner(a) and sw.value(a, b, "ressentimento") >= float(c0.get("ressentimento", 70)) - 15.0
		"artefato_ambicioso":
			var it: Dictionary = sw.s.items().get(str(sit.get("item", "")), {})
			if it.is_empty() or not _ok(a):
				return false
			var h := str(it.get("portador_inst", ""))
			if h == a or h != b:
				return false
			var where := str(sw._region_of.get(h, "")) if not h.is_empty() else str(it.get("regiao", ""))
			return where == str(sw._region_of.get(a, ""))
		"odio_especies":
			return _ok(a) and _ok(b) and not _same_place(a, b).is_empty() and Species.relation(sw.species_relations(), sw.species_id(a), sw.species_id(b)) == "odio"
		"sentimento":
			if not (_ok(a) and _ok(b)) or sw.value(a, b, str(c0.get("sentimento", "ressentimento"))) < float(c0.get("minimo", 60)) - 15.0:
				return false
			return not bool(c0.get("mesma_cidade", true)) or not _same_place(a, b).is_empty()
	return false


# ================================================================== o passo do dia

func step(n: int) -> void:
	_mature()
	if limit() <= 0:
		return
	var p := 1.0 - pow(1.0 - clampf(float(cfg().get("abrir_por_dia", 0.22)) * sw.factor(), 0.0, 0.95), float(n))
	if sw.rng.randf() >= p:
		return
	# O padrão de espécies só entra no sorteio onde há relação entre espécies (assim universos sem
	# isso seguem com a mesma sequência de sempre).
	var has_rel := not sw.species_relations().is_empty()
	var pats: Array = patterns().filter(func(x: Dictionary) -> bool:
		return bool(x.ligado) and (has_rel or str(x.get("condicao", {}).get("tipo", "")) != "odio_especies"))
	for i in pats.size():
		var j := sw.rng.randi() % pats.size()
		var tmp: Variant = pats[i]
		pats[i] = pats[j]
		pats[j] = tmp
	for pt in pats:
		var cands := candidates(pt)
		if cands.is_empty():
			continue
		var start := sw.rng.randi() % cands.size()
		for k in cands.size():
			if not open(pt, cands[(start + k) % cands.size()]).is_empty():
				return


func _mature() -> void:
	for sit in (d.abertas as Array).duplicate():
		if str(sit.estado) == "madura":
			# Esperando acontecer de corpo inteiro: se o lugar deixou de estar na tela (ou passaram
			# 3 dias), resolve nos dados.
			if not sw._live.has(str(sit.regiao)) or sw._dia - int(sit.get("madura_dia", sw._dia)) >= 3:
				sit.estado = "aberta"
				fire(sit, true)
			continue
		if not still_valid(sit):
			_close(sit, sw._fill(str(_pick(cfg().get("frases", {}).get("desfez", ["—"]), str(sit.id))), {}), "desfeita")
			continue
		if sw._dia >= int(sit.amadurece):
			fire(sit)


func _pick(arr: Array, key: String) -> String:
	return str(arr[absi(hash(sw.seed_str + key)) % arr.size()]) if not arr.is_empty() else ""


## Quem enfrenta quem quando a situação vira confronto.
func rivals_of(sit: Dictionary) -> Array:
	return [str(sit.c), str(sit.a)] if not str(sit.get("c", "")).is_empty() else [str(sit.a), str(sit.b)]


## A situação amadureceu: vira um acontecimento, o primeiro possível da lista do padrão (a ordem
## de tentativa sai da semente). `abstract`: resolve nos dados mesmo com o lugar na tela.
func fire(sit: Dictionary, abstract: bool = false) -> bool:
	var p := pattern(str(sit.padrao))
	var evs: Array = (p.get("acontecimentos", []) as Array).duplicate()
	if evs.is_empty():
		_close(sit, "", "desfeita")
		return false
	var start := absi(hash(sw.seed_str + str(sit.chave) + "ev")) % evs.size()
	var n0 := sw._buf.size()
	for i in evs.size():
		var ev := str(evs[(start + i) % evs.size()])
		var pair := rivals_of(sit)
		# Confronto com as duas pessoas de corpo inteiro: espera o EventDirector (o mundo começa o duelo).
		if ev in ["duelo", "emboscada"] and not abstract and sw._live.has(str(sit.regiao)) and _ok(pair[0]) and _ok(pair[1]):
			sit.estado = "madura"
			sit.madura_dia = sw._dia
			sit.acontecimento = ev
			return true
		if _do(sit, ev):
			for k in range(n0, sw._buf.size()):
				sw._buf[k].situacao = str(sit.id)
				sw._buf[k].padrao = str(sit.nome)
			var txt := str(sw._buf[sw._buf.size() - 1].texto) if sw._buf.size() > n0 else str(cfg().acontecimentos.get(ev, ev))
			sit.acontecimento = ev
			_close(sit, txt, "aconteceu")
			return true
	_close(sit, _pick(cfg().get("frases", {}).get("desfez", ["—"]), str(sit.id)), "desfeita")
	return false


## Faz um acontecimento com as ações que a simulação já tem. Devolve se aconteceu.
func _do(sit: Dictionary, ev: String) -> bool:
	var a := str(sit.a)
	var b := str(sit.b)
	var c := str(sit.get("c", ""))
	var rid := str(sit.regiao)
	var pair := rivals_of(sit)
	var x := str(pair[0])
	var y := str(pair[1])
	var phys := func(i: String) -> bool: return bool(sw._phys.get(i, false))
	match ev:
		"ciume":
			if c.is_empty() or not sw._alive_set.has(c) or not sw._alive_set.has(a):
				return false
			sw._apply_event("ciume", c, a)
			sw.change(a, c, {"ressentimento": 15.0, "confianca": -10.0})
			sw.remember(c, a, "ciume", b)
			sw.remember(a, c, "ciume", b)
			sw.chron("ciume", sw.line("ciume", {"a": sw.nome(a), "b": sw.nome(b), "c": sw.nome(c), "lugar": sw.place_name(rid)}, c + a + b), [c, a, b], rid)
			sw._check_rivalry(c, a, " por causa de %s" % sw.nome(b))
			return true
		"corte":
			var who := c if not c.is_empty() else a
			if not sw.romance_ok(who, b) or sw.romance_rate() <= 0.0 or who == sw.s.player_iid() or b == sw.s.player_iid():
				return false
			var n1 := sw._buf.size()
			sw._court(who, b, rid)
			if sw._buf.size() == n1:
				sw.chron("recusa", sw.line("recusa", {"a": sw.nome(who), "b": sw.nome(b), "lugar": sw.place_name(rid)}, who + b + str(sw._dia)), [who, b], rid)
			return true
		"duelo", "emboscada":
			if not (_ok(x) and _ok(y)) or not (bool(phys.call(x)) and bool(phys.call(y))) or str(sw._region_of.get(x, "")) != str(sw._region_of.get(y, "")):
				return false
			var r := sw._confront(x, y, "duelo" if ev == "duelo" else "emboscada")
			return not str(r.get("vencedor", "")).is_empty()
		"reconciliar":
			if not (sw._alive_set.has(a) and sw._alive_set.has(b)) or sw.value(a, b, "afeto") < 20.0 or sw.d.juras.has(a):
				return false
			var n2 := sw._buf.size()
			sw.act(a, {"tipo": "reconciliar", "alvo": b})
			return sw._buf.size() > n2
		"revelar":
			for sc in sw.secrets_of(b):
				if not (sc.conhecem as Dictionary).has(a) and (str(sit.get("segredo", "")).is_empty() or str(sc.id) == str(sit.segredo)):
					sw.reveal(sc, a, "segredo_mestre" if str(sw.d.mestres.get(a, "")) == b else "segredo")
					return true
			return false
		"despertar":
			if not sw.rise.commoner(a) or not sw.rise.region_free(str(sw._region_of.get(a, ""))) or not bool(phys.call(a)):
				return false
			sw.d.ultimos["surge|" + str(sw._region_of.get(a, ""))] = sw._dia
			var why := {"origem": "dom", "emocao": "odio", "alvo": b}
			if not str(sit.get("item", "")).is_empty() and str(sw.s.items().get(str(sit.item), {}).get("portador_inst", "")) == a:
				why = {"origem": "artefato", "item": str(sit.item)}
			return bool(sw.rise.awaken(a, why).get("ok", false))
		"jura":
			if sw.d.juras.has(a) or not sw._alive_set.has(b) or a == sw.s.player_iid():
				return false
			sw._avenge(a, b)
			return sw.d.juras.has(a)
		"achar_item":
			var uid := str(sit.get("item", ""))
			var it: Dictionary = sw.s.items().get(uid, {})
			if it.is_empty() or not str(it.get("portador_inst", "")).is_empty() or str(it.get("regiao", "")) != str(sw._region_of.get(a, "")) or not bool(phys.call(a)):
				return false
			sw.items._give(a, uid)
			sw.items.found(a, uid)
			return true
		"tomar_item":
			var uid2 := str(sit.get("item", ""))
			var h := str(sw.s.items().get(uid2, {}).get("portador_inst", ""))
			if h.is_empty() or h == a or not (_ok(a) and _ok(h)) or not (bool(phys.call(a)) and bool(phys.call(h))) or str(sw._region_of.get(a, "")) != str(sw._region_of.get(h, "")):
				return false
			# Só a recusa (portador velho demais para ser desafiado) conta como "não aconteceu";
			# tentar e perder é um acontecimento como outro qualquer.
			if not sw.items.can_dispute(a, h):
				return false
			sw.items.dispute(a, h, uid2)
			return true
		"rumor":
			if not sw._alive_set.has(b):
				return false
			sw.rumor("segredo", "%s anda falando de %s" % [sw.nome(a), sw.nome(b)], [b, a], rid)
			sw.change(b, a, {"confianca": -6.0})
			return true
		"aproximar":
			if not (sw._alive_set.has(a) and sw._alive_set.has(b)):
				return false
			sw.act(a, {"tipo": "aproximar", "alvo": b})
			sw.chron("encontro", "%s e %s se aproximaram em %s." % [sw.nome(a), sw.nome(b), sw.place_name(rid)], [a, b], rid)
			return true
	return false


# ================================================================== de corpo inteiro (EventDirector)

## As situações maduras esperando acontecer de corpo inteiro.
func pending_live() -> Array:
	return (d.abertas as Array).filter(func(x: Dictionary) -> bool: return str(x.estado) == "madura")


## O acontecimento para o EventDirector: um confronto entre os dois, com as duas equipes hostis só
## entre si. Os papéis "x" e "y" são ligados aos corpos por quem chama (`world.events.start(def, binds)`).
func live_event_def(sit: Dictionary, team_x: int, team_y: int) -> Dictionary:
	var pair := rivals_of(sit)
	var v := {"a": sw.nome(str(pair[0])), "b": sw.nome(str(pair[1]))}
	var fr: Dictionary = cfg().get("frases", {})
	return {"id": "narrador:" + str(sit.id), "tipo": "evento", "nome": str(sit.titulo), "descricao": str(sit.muda), "tags": ["narrador"],
		"escala": "individual", "nivel_simulacao": "detalhado", "duracao": 90.0, "desfecho_tempo": "impasse",
		"local": {"nome": sw.place_name(str(sit.regiao)), "centro": [0, 0, 0]}, "gatilho": {"tipo": "manual"},
		"equipes": {"x": team_x, "y": team_y}, "relacoes": [["x", "y", "hostil"]],
		"participantes": [{"papel": "x", "equipe": team_x, "comportamento": "combater"}, {"papel": "y", "equipe": team_y, "comportamento": "combater"}],
		"inicio": ["confronto"],
		"etapas": [{"id": "confronto", "nome": "Confronto", "acoes": [{"acao": "anunciar", "texto": sw._fill(_pick(fr.get("desafio", ["{a} desafia {b}!"]), str(sit.id)), v), "estilo": "legenda", "duracao": 4}], "saidas": []}],
		"objetivos": [],
		"desfechos": [
			{"id": "x_vence", "nome": "%s venceu" % v.a, "quando": {"tipo": "papel_derrotado", "papel": "y"}, "texto": sw._fill(str(fr.get("x_vence", "")), v)},
			{"id": "y_vence", "nome": "%s venceu" % v.b, "quando": {"tipo": "papel_derrotado", "papel": "x"}, "texto": sw._fill(str(fr.get("y_vence", "")), v)},
			{"id": "impasse", "nome": "Sem vencedor", "texto": sw._fill(str(fr.get("impasse", "")), v)}]}


## O confronto de corpo inteiro terminou (ou não pôde começar): fecha a situação com o desfecho.
func live_done(sit_id: String, text: String) -> void:
	for sit in (d.abertas as Array).duplicate():
		if str(sit.id) == sit_id:
			_close(sit, text, "aconteceu")


# ================================================================== para os fios e o painel

func open_list() -> Array:
	return (d.abertas as Array).duplicate()


func closed_list(limit_n: int = 12) -> Array:
	var c: Array = (d.encerradas as Array).duplicate()
	c.reverse()
	return c.slice(0, limit_n)
