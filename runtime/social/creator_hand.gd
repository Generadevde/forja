class_name CreatorHand
extends RefCounted
## Mão invisível (Parte 3, item J): o criador mexe no universo sem aparecer — deixa um artefato num
## lugar, espalha um rumor, revela um segredo a alguém, provoca um encontro, desperta o dom de uma
## pessoa comum. A crônica registra o que acontece depois, nunca a mão: cada intervenção fica só
## em `social.intervencoes` (o filtro "minhas intervenções" do painel), e as consequências levam
## `causa` = id da intervenção, sem nada no texto.

var sw: SocialWeb


func _init(p_sw: SocialWeb) -> void:
	sw = p_sw


func _log(tipo: String, texto: String, extra: Dictionary = {}) -> String:
	var id := "mao_%d_%d" % [sw.s.day(), (sw.d.intervencoes as Array).size() + 1]
	var e := {"id": id, "dia": sw.s.day(), "relogio": sw.s.now(), "tipo": tipo, "texto": texto}
	e.merge(extra, true)
	(sw.d.intervencoes as Array).append(e)
	return id


## As suas intervenções, mais novas primeiro, cada uma com o que veio depois (pela `causa`).
func history() -> Array:
	var out := []
	for e in sw.d.intervencoes:
		var x: Dictionary = (e as Dictionary).duplicate()
		x.consequencias = (sw.s.state.data.get("cronologia", []) as Array).filter(func(c: Dictionary) -> bool: return str(c.get("causa", "")) == str(e.id))
		out.append(x)
	out.reverse()
	return out


func place_item(def_id: String, rid: String) -> Dictionary:
	var d := sw.s.registry.get_def(def_id)
	if d.is_empty() or sw.s.region(rid).is_empty():
		return {"ok": false, "erro": "item ou lugar inexistente"}
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(hash("%s|%s|%d" % [def_id, rid, (sw.d.intervencoes as Array).size()]))
	var uid := sw.s.place_item(def_id, rid, Vector3(rng.randf_range(-14.0, 14.0), 0.0, rng.randf_range(-14.0, 14.0)))
	if uid.is_empty():
		return {"ok": false, "erro": "não deu para colocar"}
	var id := _log("artefato", "Você deixou %s em %s." % [str(d.get("nome", "?")), sw.place_name(rid)], {"item": uid, "regiao": rid})
	sw.d.itens[uid] = {"portador": "", "desde": sw.s.day(), "mao": id}
	return {"ok": true, "uid": uid, "id": id}


const RUMOR_TIPOS := {"traicao": "traiu a confiança de alguém", "heroismo": "fez algo heroico", "poder": "tem um poder escondido", "segredo": "esconde um segredo", "boato": ""}


## Coisas que aconteceram de verdade com `about` (da crônica), para espalhar como rumor verdadeiro.
func true_facts(about: String = "", limit: int = 10) -> Array:
	var out := []
	var cron: Array = sw.s.state.data.get("cronologia", [])
	for i in range(cron.size() - 1, -1, -1):
		var c: Dictionary = cron[i]
		var who: Array = c.get("envolvidos", [])
		if not bool(c.get("social", false)) or who.is_empty() or str(c.get("tipo", "")) in ["rumor", "crenca"]:
			continue
		if not about.is_empty() and not about in who:
			continue
		if not sw.s.instances().has(str(who[0])):
			continue
		out.append({"i": i, "texto": str(c.texto), "sobre": who.duplicate(), "regiao": str(c.get("regiao", "")), "tipo": str(c.get("tipo", "")), "dia": int(c.get("dia", 0))})
		if out.size() >= limit:
			break
	return out


## Um rumor sobre alguém, plantado em duas ou três pessoas do lugar (MI-01). FALSO: inventado por
## você (um dos tipos prontos, ou um texto seu). VERDADEIRO: passe `fato` (um item de `true_facts`)
## — algo que aconteceu de verdade e que nem todo mundo sabe. Depois disso ele corre, distorce e
## pesa como qualquer rumor (MI-02); o criador vê na ficha de cada um se o que ouviu é verdade.
func spread_rumor(about: String, kind: String, rid: String = "", text: String = "", fato: Dictionary = {}) -> Dictionary:
	var is_true := not fato.is_empty()
	if is_true:
		about = str((fato.get("sobre", [about]) as Array)[0])
	if not sw.s.instances().has(about):
		return {"ok": false, "erro": "pessoa inexistente"}
	sw.begin_now()
	var where := rid if not rid.is_empty() else str(sw._region_of.get(about, ""))
	if where.is_empty():
		where = str(fato.get("regiao", ""))
	var txt := text.strip_edges()
	if is_true:
		txt = str(fato.get("texto", "")).trim_suffix(".")
	elif txt.is_empty():
		txt = "dizem que %s %s" % [sw.nome(about), str(RUMOR_TIPOS.get(kind, "anda estranho"))]
	var id := _log("rumor", "Você espalhou em %s (%s): \"%s\"." % [sw.place_name(where), "verdade" if is_true else "mentira sua", txt], {"sobre": about, "regiao": where, "verdadeiro": is_true})
	var tipo := kind if RUMOR_TIPOS.has(kind) else "boato"
	if is_true:
		tipo = str({"surgimento": "poder", "dominio": "poder", "traicao": "traicao", "duelo": "duelo", "vinganca": "vinganca", "romance": "romance", "casamento": "romance"}.get(str(fato.get("tipo", "")), "boato"))
	var r := sw.rumor(tipo, txt, (fato.get("sobre", [about]) as Array).duplicate() if is_true else [about], where)
	r.mao = id
	if not is_true:
		r.inventado = true
	(r.conhecem as Dictionary).erase(about)     # quem é o assunto não ficou sabendo por você
	var people: Array = (sw._by_region.get(where, []) as Array).filter(func(x: Variant) -> bool: return str(x) != about)
	for i in mini(3, people.size()):
		sw.hear(str(people[sw.rng.randi() % people.size()]), r)
	sw.end_now()
	return {"ok": true, "id": id, "rumor": str(r.id), "verdadeiro": is_true}


func reveal_secret(secret_id: String, to: String) -> Dictionary:
	sw.begin_now()
	for sc in sw.d.segredos:
		if str(sc.id) == secret_id:
			if (sc.conhecem as Dictionary).has(to):
				sw.end_now()
				return {"ok": false, "erro": "%s já sabe" % sw.nome(to)}
			var id := _log("segredo", "Você fez %s descobrir que %s %s." % [sw.nome(to), sw.nome(str(sc.sobre[0])), str(sc.texto)], {"segredo": secret_id, "para": to})
			sw._cause = id
			sw.reveal(sc, to, "segredo")
			sw._cause = ""
			sw.end_now()
			return {"ok": true, "id": id}
	sw.end_now()
	return {"ok": false, "erro": "segredo inexistente"}


## Põe duas pessoas no mesmo caminho: quem está longe vai até a outra, e passam um tempo juntas.
func provoke_meeting(a: String, b: String) -> Dictionary:
	if a == b or not sw.s.instances().has(a) or not sw.s.instances().has(b):
		return {"ok": false, "erro": "escolha duas pessoas"}
	sw.begin_now()
	var ra := str(sw._region_of.get(a, ""))
	var rb := str(sw._region_of.get(b, ""))
	if ra.is_empty() or not sw._alive_set.has(a) or not sw._alive_set.has(b):
		sw.end_now()
		return {"ok": false, "erro": "alguém está viajando ou não está vivo"}
	if rb != ra:
		if not bool(sw._phys.get(b, false)):
			sw.end_now()
			return {"ok": false, "erro": "%s está perto de você agora (de corpo inteiro)" % sw.nome(b)}
		sw._relocate(b, ra, rb)
	var id := _log("encontro", "Você fez %s e %s se encontrarem em %s." % [sw.nome(a), sw.nome(b), sw.place_name(ra)], {"a": a, "b": b})
	sw._cause = id
	for i in 6:
		sw._meet_once(a, b, sw.traits(a), 1.5)
		sw._meet_once(b, a, sw.traits(b), 1.5)
	var how := sw.ties(a, 12).filter(func(t: Dictionary) -> bool: return str(t.com) == b)
	var after := (" — %s %s" % [str(how[0].rotulo), sw.nome(b)]) if not how.is_empty() else ""
	sw.chron("encontro", sw.line("encontro", {"a": sw.nome(a), "b": sw.nome(b), "lugar": sw.place_name(ra)}, a + b + str(sw._dia)) + after, [a, b], ra)
	sw.remember(a, b, "encontro", "")
	sw.remember(b, a, "encontro", "")
	sw._cause = ""
	sw.end_now()
	return {"ok": true, "id": id}


## Desperta o dom de uma pessoa comum (vira herói ou vilão pela história dela).
func awaken(iid: String) -> Dictionary:
	sw.begin_now()
	if not sw.rise.commoner(iid):
		sw.end_now()
		return {"ok": false, "erro": "só gente comum (sem poder)"}
	if sw.age(iid) < SocialRise.IDADE_MIN:
		sw.end_now()
		return {"ok": false, "erro": "é criança: o dom só desperta a partir dos %d anos" % int(SocialRise.IDADE_MIN)}
	var id := _log("dom", "Você despertou o dom de %s." % sw.nome(iid), {"quem": iid})
	sw._cause = id
	var r := sw.rise.awaken(iid, {"origem": "mao"})
	sw._cause = ""
	sw.end_now()
	if not bool(r.ok):
		(sw.d.intervencoes as Array).pop_back()
	r.id = id
	return r


# ------------------------------------------------------------------ espécies, monstros e titãs (Etapa 7)

## Põe um ninho de monstros perto de um lugar (MO-01).
func place_nest(species_id: String, rid: String, count: int = 0) -> Dictionary:
	sw.begin_now()
	var r := sw.monsters.place(species_id, rid, count, "mao")
	if bool(r.ok):
		var sp := Species.get_def(sw.s.registry, species_id)
		r.mao = _log("ninho", "Você pôs um %s de %s perto de %s." % [str(sp.get("ninho", {}).get("rotulo", "ninho")), Species.plural(sp), sw.place_name(rid)], {"ninho": str(r.id), "regiao": rid})
	sw.end_now()
	return r


## Funda um povoado de uma espécie civilizada: um lugar novo (ou um que já existe) com gente dela (ES-05).
func found_town(species_id: String, nome: String, bioma: String, n: int, seed_value: int = 0) -> Dictionary:
	var sp := Species.get_def(sw.s.registry, species_id)
	if sp.is_empty() or not Species.civilized(sp):
		return {"ok": false, "erro": "escolha uma espécie civilizada"}
	var r := sw.s.add_region(nome, bioma, "Povoado de %s." % Species.plural(sp))
	if not bool(r.ok):
		return r
	var rid := str(r.id)
	sw.s.set_region_species(rid, species_id)
	var pr := SocialWeb.populate(sw.s, rid, clampi(n, 2, 40), seed_value if seed_value != 0 else absi(hash(sw.seed_str + rid)), true, species_id)
	if not bool(pr.ok):
		return pr
	sw.begin_now()
	sw.chron("lugar", "%s: os %s fundaram um povoado (%d moradores)." % [nome, Species.plural(sp), (pr.instancias as Array).size()], [], rid, {"especie": species_id, "destaque": true})
	_log("povoado", "Você fundou %s, povoado de %s." % [nome, Species.plural(sp)], {"regiao": rid, "especie": species_id})
	sw.end_now()
	return {"ok": true, "regiao": rid, "instancias": pr.instancias}


## Um titã adormecido sob um lugar (TI-01). opts: nome, altura.
func bury_titan(rid: String, opts: Dictionary = {}) -> Dictionary:
	sw.begin_now()
	var r := sw.titans.create(rid, opts)
	if bool(r.ok):
		var t: Dictionary = sw.titans.get_titan(str(r.id))
		_log("tita", "Você pôs %s, %s, para dormir sob %s." % [str(t.nome), str(t.epiteto), sw.place_name(rid)], {"tita": str(r.id)})
	sw.end_now()
	return r


## Desperta um titã (TI-04). Sem id: o primeiro adormecido; se não há nenhum, cria um sob o lugar dado.
func awaken_titan(id: String = "", rid: String = "") -> Dictionary:
	sw.begin_now()
	var tid := id
	if tid.is_empty():
		for t in sw.titans.all():
			if str(t.estado) == "dormindo":
				tid = str(t.id)
				break
	if tid.is_empty():
		var where := rid if not rid.is_empty() else str(sw.s.regions()[0].get("id", ""))
		var cr := sw.titans.create(where)
		if not bool(cr.ok):
			sw.end_now()
			return cr
		tid = str(cr.id)
	var t2: Dictionary = sw.titans.get_titan(tid)
	var lid := _log("tita", "Você despertou %s." % str(t2.get("nome", "o titã")), {"tita": tid})
	sw._cause = lid
	var r := sw.titans.awaken(tid, "mao")
	sw._cause = ""
	sw.end_now()
	if not bool(r.ok):
		(sw.d.intervencoes as Array).pop_back()
	return r


## Quem você escolher tenta domar um bicho do ninho (MO-04).
func tame(iid: String, nest_id: String) -> Dictionary:
	sw.begin_now()
	var r := sw.monsters.tame(iid, nest_id)
	sw.end_now()
	return r
