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


const RUMOR_TIPOS := {"traicao": "traiu alguém que confiava nele", "heroismo": "fez algo heroico", "poder": "tem um poder escondido", "segredo": "esconde um segredo", "boato": ""}


## Um rumor sobre alguém (ou um texto seu), plantado em duas ou três pessoas do lugar.
func spread_rumor(about: String, kind: String, rid: String = "", text: String = "") -> Dictionary:
	if not sw.s.instances().has(about):
		return {"ok": false, "erro": "pessoa inexistente"}
	sw.begin_now()
	var where := rid if not rid.is_empty() else str(sw._region_of.get(about, ""))
	var txt := text.strip_edges()
	if txt.is_empty():
		txt = "dizem que %s %s" % [sw.nome(about), str(RUMOR_TIPOS.get(kind, "anda estranho"))]
	var id := _log("rumor", "Você espalhou em %s: \"%s\"." % [sw.place_name(where), txt], {"sobre": about, "regiao": where})
	var r := sw.rumor(kind if RUMOR_TIPOS.has(kind) else "boato", txt, [about], where)
	r.mao = id
	(r.conhecem as Dictionary).erase(about)     # quem é o assunto não ficou sabendo por você
	var people: Array = (sw._by_region.get(where, []) as Array).filter(func(x: Variant) -> bool: return str(x) != about)
	for i in mini(3, people.size()):
		sw.hear(str(people[sw.rng.randi() % people.size()]), r)
	sw.end_now()
	return {"ok": true, "id": id}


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
	var id := _log("dom", "Você despertou o dom de %s." % sw.nome(iid), {"quem": iid})
	sw._cause = id
	var r := sw.rise.awaken(iid, {"origem": "mao"})
	sw._cause = ""
	sw.end_now()
	if not bool(r.ok):
		(sw.d.intervencoes as Array).pop_back()
	r.id = id
	return r
