class_name Ambitions
extends RefCounted
## Ambições de uma pessoa (GP-04): até 3 objetivos DELA, tirados do que ela vive agora — as juras
## e perseguições, quem ela protege, ama ou odeia, o mestre, o que cobiça, a viagem que faz — e
## dos objetivos da ficha (os mesmos que a vida dos NPCs usa). Nada é guardado: sai do estado do
## universo a cada pergunta, então muda quando a vida muda. São opcionais para quem encarna.

const DATA_PATH := "res://content/procgen/gameplay.json"
static var _cfg: Dictionary = {}


static func data() -> Dictionary:
	if _cfg.is_empty():
		var f := FileAccess.open(DATA_PATH, FileAccess.READ)
		if f != null:
			var p: Variant = JSON.parse_string(f.get_as_text())
			if typeof(p) == TYPE_DICTIONARY:
				_cfg = p
	return _cfg


static func _fill(tpl: String, vars: Dictionary) -> String:
	var t := tpl
	for k in vars:
		t = t.replace("{%s}" % k, str(vars[k]))
	return t


## [{tipo, texto, forca, alvo, item, lugar}] da mais forte para a mais fraca.
static func of(s: UniverseSession, iid: String, limit: int = -1) -> Array:
	var cfg: Dictionary = data().get("ambicoes", {})
	var txt: Dictionary = cfg.get("textos", {})
	var fo: Dictionary = cfg.get("forca", {})
	var rec: Dictionary = s.instances().get(iid, {})
	if rec.is_empty() or str(rec.get("estado", "ativo")) == "morto":
		return []
	var sw := s.social()
	var d := sw.d
	var day := s.day()
	var out := []
	var seen := {}
	var here := where_rid(s, iid)
	var here_name := str(s.region(here).get("nome", "aqui")) if not here.is_empty() else "aqui"
	var add := func(kind: String, vars: Dictionary, extra: Dictionary = {}, bonus: float = 0.0) -> void:
		var key := kind + "|" + str(extra.get("alvo", "")) + str(extra.get("item", ""))
		if seen.has(key) or not txt.has(kind):
			return
		seen[key] = true
		var e := {"tipo": kind, "texto": _fill(str(txt[kind]), vars), "forca": float(fo.get(kind, 40.0)) + bonus, "alvo": "", "item": "", "lugar": ""}
		e.merge(extra, true)
		out.append(e)
	var alive := func(x: String) -> bool:
		return s.instances().has(x) and str(s.instances()[x].get("estado", "ativo")) != "morto"
	# O grupo a que pertence muda o que a pessoa quer (GR-03).
	var grp := sw.groups.of(iid)
	if not grp.is_empty():
		add.call("grupo", {"grupo": str(grp.nome), "objetivo": str(grp.objetivo_texto)}, {"lugar": str(grp.territorio)}, 10.0 if str(grp.lider) == iid else 0.0)
	# Jura de vingança (e por quem).
	var jura: Dictionary = d.juras.get(iid, {})
	var jb := str(jura.get("alvo", ""))
	if not jb.is_empty() and alive.call(jb):
		var dead := ""
		for m in sw.memories(iid):
			if str(m[1]) == jb and str(m[2]) == "matou" and not str(m[3]).is_empty():
				dead = str(m[3])
		if not dead.is_empty():
			add.call("vingar_morte", {"b": sw.nome(jb), "c": sw.nome(dead)}, {"alvo": jb})
		else:
			add.call("vingar", {"b": sw.nome(jb)}, {"alvo": jb})
	# Perseguição em andamento (atrás de alguém ou de um item).
	var per: Dictionary = d.perseguicoes.get(iid, {})
	if not per.is_empty():
		var pl := str(s.region(str(per.get("para", ""))).get("nome", "longe"))
		if not str(per.get("item", "")).is_empty():
			add.call("buscar_item", {"item": sw.items.item_name(str(per.item))}, {"item": str(per.item), "lugar": str(per.get("para", ""))}, 15.0)
		elif alive.call(str(per.get("alvo", ""))) and str(per.get("alvo", "")) != jb:
			add.call("alcancar", {"b": sw.nome(str(per.alvo)), "lugar": pl}, {"alvo": str(per.alvo), "lugar": str(per.get("para", ""))})
	# Quem ela protege.
	for b in d.protecoes:
		var pr: Dictionary = d.protecoes[b]
		if str(pr.get("por", "")) == iid and int(pr.get("ate", 0)) >= day and alive.call(str(b)):
			add.call("proteger", {"b": sw.nome(str(b))}, {"alvo": str(b)})
	# Laços e sentimentos fortes.
	var row: Dictionary = d.sent.get(iid, {})
	for b in row:
		var bb := str(b)
		if not alive.call(bb):
			continue
		var v: Array = row[b]
		var bk := sw.bond(iid, bb)
		if bk == "namoro":
			add.call("casar", {"b": sw.nome(bb)}, {"alvo": bb}, float(v[SocialWeb.AF]) * 0.1)
		elif bk == "rivais":
			add.call("vencer_rival", {"b": sw.nome(bb)}, {"alvo": bb}, float(v[SocialWeb.RE]) * 0.1)
		elif bk.is_empty() and float(v[SocialWeb.AT]) >= 60.0 and sw.romance_ok(iid, bb) and sw.partner(iid).is_empty():
			add.call("conquistar", {"b": sw.nome(bb)}, {"alvo": bb}, float(v[SocialWeb.AT]) * 0.1)
		if float(v[SocialWeb.RE]) >= 70.0 and bb != jb and bk != "rivais":
			add.call("acertar_contas", {"b": sw.nome(bb)}, {"alvo": bb}, float(v[SocialWeb.RE]) * 0.1)
	# Mestre.
	var m := str(d.mestres.get(iid, ""))
	if not m.is_empty() and s.instances().has(m):
		if not alive.call(m):
			add.call("mestre_morto", {"b": sw.nome(m)}, {"alvo": m})
		elif where_rid(s, m) != here:
			add.call("mestre_longe", {"b": sw.nome(m)}, {"alvo": m, "lugar": where_rid(s, m)})
		else:
			add.call("aprender", {"b": sw.nome(m)}, {"alvo": m})
	# O que cobiça por perto (artefatos notáveis que não são dela).
	for uid in d.get("itens", {}):
		var it: Dictionary = s.items().get(uid, {})
		if it.is_empty() or str(it.get("portador_inst", "")) == iid:
			continue
		var h := str(it.get("portador_inst", ""))
		var irid := where_rid(s, h) if not h.is_empty() else str(it.get("regiao", ""))
		if irid != here or here.is_empty():
			continue
		var c := sw.items.covet(iid, str(uid))
		if c >= 0.75:
			add.call("buscar_item", {"item": sw.items.item_name(str(uid))}, {"item": str(uid), "alvo": h, "lugar": irid}, minf(c, 1.5) * 8.0)
	# Viagem com motivo.
	if rec.has("viagem") and per.is_empty():
		var to := str(rec.viagem.get("para", ""))
		add.call("viagem", {"lugar": str(s.region(to).get("nome", to))}, {"lugar": to})
	# Objetivos da ficha (os da vida dos NPCs); o que ela está fazendo agora pesa mais.
	var now_goal := str(rec.get("vida", {}).get("objetivo", ""))
	for g in rec.get("def", {}).get("vida", {}).get("objetivos", []):
		var kind := str(g.get("tipo", ""))
		var key := "proteger_lugar" if kind == "proteger" else kind
		var b := float(fo.get("objetivo_base", 30.0)) + float(fo.get("objetivo_prioridade", 30.0)) * float(g.get("prioridade", 0.5)) + (8.0 if kind == now_goal else 0.0)
		if txt.has(key):
			var e := {"tipo": key, "texto": _fill(str(txt[key]), {"lugar": here_name}), "forca": b, "alvo": "", "item": "", "lugar": here}
			if not seen.has(key):
				seen[key] = true
				out.append(e)
	# Família.
	var f := sw.fam(iid)
	if not (f.get("filhos", []) as Array).is_empty() or not str(f.get("conjuge", "")).is_empty():
		add.call("familia", {})
	out.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		return float(x.forca) > float(y.forca) if float(x.forca) != float(y.forca) else str(x.texto) < str(y.texto))
	var n := int(cfg.get("max", 3)) if limit < 0 else limit
	return out.slice(0, n)


static func texts(s: UniverseSession, iid: String) -> Array:
	return of(s, iid).map(func(a: Dictionary) -> String: return str(a.texto))


## A região onde a pessoa está (ou a mais perto, se ela está no mundo, viajando ou parada).
static func where_rid(s: UniverseSession, iid: String) -> String:
	var rec: Dictionary = s.instances().get(iid, {})
	if rec.is_empty():
		return ""
	var rid := str(rec.get("regiao", ""))
	if not rid.is_empty():
		return rid
	if str(rec.get("estado", "")) == "morto":
		return str(rec.get("regiao_morte", ""))
	return nearest_region(s, s.planet_dir(iid))


static func nearest_region(s: UniverseSession, dir: PackedFloat64Array, max_m: float = 1.0e12) -> String:
	if s.planet == null or dir.is_empty():
		return ""
	var R: float = s.planet.planet.spec.radius()
	var best := ""
	var bd := max_m
	for r in s.regions():
		var pl := s.region_planet(str(r.id))
		if pl.has("dir"):
			var dd: float = PlanetMath.angle(dir, PlanetMath.of(pl.dir)) * R
			if dd < bd:
				bd = dd
				best = str(r.id)
	return best
