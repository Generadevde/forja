class_name SocialCrafts
extends RefCounted
## Ofícios e conserto fora da tela (Etapa 8, MT-06) e a ferrugem (MT-03).
##
## Quem é ferreiro, carpinteiro, costureiro ou pedreiro sai do próprio id da pessoa (uma em cada
## sete adultas tem ofício): não há sorteio nem nada gravado, e a mesma pessoa tem sempre o mesmo.
## FORJA não tem dinheiro: o custo do conserto é TEMPO (o item fica dias com quem conserta) e o
## reconhecimento de quem foi servido (a confiança no artesão sobe).

var sw: SocialWeb


func _init(p_sw: SocialWeb) -> void:
	sw = p_sw


static func cfg() -> Dictionary:
	return Materials.rules().get("conserto", {})


static func crafts() -> Dictionary:
	return Materials.rules().get("oficios", {})


## O ofício de alguém ("" = nenhum). Só adultos que podem agir; bicho e criança não têm.
func craft_of(iid: String) -> String:
	var rec: Dictionary = sw.s.instances().get(iid, {})
	if rec.is_empty() or bool(rec.get("bicho", false)) or str(rec.get("estado", "ativo")) == "morto":
		return ""
	if sw.age(iid) < 16.0:
		return ""
	var keys: Array = crafts().keys()
	keys.sort()
	if keys.is_empty():
		return ""
	var h := absi(hash("oficio|" + iid))
	if h % maxi(1, int(cfg().get("um_em", 7))) != 0:
		return ""
	return str(keys[(h / 7) % keys.size()])


## A oficina do ofício perto do lugar (cache por dia: o passo do dia olha muitos itens).
var _shops := {}
var _shops_day := -1


func _workshop(rid: String, oficio: String) -> String:
	if sw._dia != _shops_day:
		_shops.clear()
		_shops_day = sw._dia
	var k := rid + "|" + oficio
	if not _shops.has(k):
		_shops[k] = sw.s.workshop_near(rid, oficio) if sw.s.has_method("workshop_near") else ""
	return str(_shops[k])


func craft_label(iid: String) -> String:
	return str(crafts().get(craft_of(iid), {}).get("rotulo", ""))


## Quem tem o ofício no lugar (em ordem fixa).
func crafters(rid: String, oficio: String) -> Array:
	var out := []
	for x in sw._by_region.get(rid, []):
		if craft_of(str(x)) == oficio:
			out.append(str(x))
	out.sort()
	return out


## O que o conserto de um item gravado custaria: {oficio, horas, esforco}; vazio se está inteiro.
func cost(uid: String) -> Dictionary:
	var rec: Dictionary = sw.s.items().get(uid, {})
	if rec.is_empty():
		return {}
	return Materials.repair_cost(sw.s.registry, _def(rec), rec.get("props", {}))


func _def(rec: Dictionary) -> Dictionary:
	if rec.has("def") and typeof(rec.def) == TYPE_DICTIONARY and not (rec.def as Dictionary).is_empty():
		return rec.def
	var id := str(rec.get("def_id", ""))
	return sw.s.registry.get_def(id) if sw.s.registry.has(id) else {}


func _item_name(rec: Dictionary) -> String:
	return str(_def(rec).get("nome", "o item"))


## O passo do dia: a ferrugem avança (se a regra do universo deixar) e quem tem item estragado o
## leva a quem conserta — ou conserta sozinho, se o ofício é o dele.
func step(days: int) -> void:
	var items: Dictionary = sw.s.items()
	if items.is_empty():
		return
	var uids: Array = items.keys()
	uids.sort()
	var rust := bool(sw.rule("ferrugem"))
	var rc: Dictionary = Materials.rules().get("ferrugem", {})
	for uid in uids:
		var rec: Dictionary = items[uid]
		var def := _def(rec)
		if def.is_empty() or not Materials.reacts(def):
			continue
		if not rec.has("props") or typeof(rec.props) != TYPE_DICTIONARY:
			continue
		var holder := str(rec.get("portador_inst", ""))
		var rid := str(rec.get("regiao", ""))
		if rust:
			var wet := str(sw.s.region(rid).get("bioma", "")) in (rc.get("biomas_umidos", []) as Array)
			if wet or holder.is_empty():
				# A escala da reação é em dias no chão; carregado e cuidado demora dez vezes mais.
				var eq_days := float(days) * (1.0 if holder.is_empty() else float(rc.get("dias_no_chao", 360)) / maxf(1.0, float(rc.get("dias_carregado", 3600))))
				Materials.react(sw.s.registry, def, rec.props, "agua_tempo", eq_days * (1.0 if wet else 0.4))
		if holder.is_empty() or not sw._alive_set.has(holder) or holder == sw.s.player_iid():
			continue                               # o seu item é você quem leva para consertar
		if not Materials.damaged(rec.props):
			rec.erase("conserto_em")
			continue
		var c := Materials.repair_cost(sw.s.registry, def, rec.props)
		var of := str(c.get("oficio", ""))
		if of.is_empty():
			continue                               # nada conserta gelo derretido
		var who := holder if craft_of(holder) == of else ""
		if who.is_empty():
			var list := crafters(str(sw._region_of.get(holder, rid)), of)
			who = str(list[0]) if not list.is_empty() else ""
		if who.is_empty():
			rec.erase("conserto_em")
			continue                               # ninguém no lugar sabe consertar: fica estragado
		if not rec.has("conserto_em"):
			var wait := maxi(int(cfg().get("dias_espera_npc", 2)), int(ceil(float(c.horas) / 8.0)))
			# CN-09: com a oficina do ofício perto (a ferraria do criador para o ferreiro), demora menos.
			var shop := _workshop(str(sw._region_of.get(who, rid)), of)
			if not shop.is_empty():
				wait = maxi(1, int(ceil(float(wait) / maxf(1.0, float(WorldBuilds.cfg().get("vida", {}).get("oficina_divide_espera", 2))))))
				rec.conserto_oficina = shop
			rec.conserto_em = sw._dia + wait
			rec.conserto_por = who
			continue
		if sw._dia < int(rec.conserto_em):
			continue
		who = str(rec.get("conserto_por", who))
		if not sw._alive_set.has(who):
			rec.erase("conserto_em")
			continue
		Materials.repair(rec.props)
		rec.erase("conserto_em")
		rec.erase("conserto_por")
		_done(holder, who, rec, of)
		rec.erase("conserto_oficina")


func _done(owner: String, crafter: String, rec: Dictionary, oficio: String) -> void:
	var fr: Dictionary = cfg().get("frases", {})
	var rid := str(sw._region_of.get(owner, str(rec.get("regiao", ""))))
	var vars := {"quem": sw.nome(owner), "artesao": sw.nome(crafter), "item": _item_name(rec), "oficio": str(crafts().get(oficio, {}).get("rotulo", oficio)), "lugar": sw.place_name(rid)}
	var key := "proprio" if owner == crafter else "consertou"
	var shop := str(rec.get("conserto_oficina", ""))
	if not shop.is_empty() and owner != crafter and fr.has("consertou_oficina"):
		key = "consertou_oficina"
		vars["oficina"] = str(WorldBuilds.cfg().get("funcoes", {}).get(WorldBuilds.cfg().get("vida", {}).get("oficinas", {}).get(oficio, ""), shop)).to_lower()
	var opts: Array = fr.get(key, ["{artesao} consertou {item}."])
	var txt := sw._fill(str(opts[absi(hash(str(rec.get("uid", "")) + str(sw._dia))) % opts.size()]), vars)
	sw.chron("conserto", txt, [owner, crafter] if owner != crafter else [owner], rid, {"item": str(rec.get("uid", "")), "oficio": oficio})
	if owner != crafter:
		sw.change(owner, crafter, {"confianca": 3.0, "admiracao": 1.0})


## Serviço pedido por você a alguém (conversa): devolve o que custaria ou por que não dá.
func can_serve(crafter: String, item_def: Dictionary, props: Variant) -> Dictionary:
	var c := Materials.repair_cost(sw.s.registry, item_def, props)
	if c.is_empty():
		return {"ok": false, "erro": "Isso não precisa de conserto."}
	var mine := craft_of(crafter)
	if mine.is_empty():
		return {"ok": false, "erro": "%s não tem ofício de consertar." % sw.nome(crafter)}
	if str(c.oficio).is_empty():
		return {"ok": false, "erro": "Isso não tem conserto."}
	if mine != str(c.oficio):
		return {"ok": false, "erro": "%s é %s; isso é serviço de %s." % [sw.nome(crafter), craft_label(crafter), str(c.oficio_rotulo)]}
	c.ok = true
	return c
