class_name SocialTalk
extends RefCounted
## Conversa, recrutas e promessas (Etapa 4, VS-10 a VS-13). Você fala com qualquer pessoa por
## falas prontas (frases-modelo, sem IA de linguagem) e escolhe o que fazer: perguntar sobre
## alguém ou sobre um artefato, pedir ajuda, prometer, ameaçar, elogiar, cortejar, recrutar,
## contar um rumor ou segredo, dar um presente, trair. O resultado sai do que a pessoa sente por
## você e de como ela é, e o que você faz muda os sentimentos pelas MESMAS regras que valem entre
## os NPCs (`SocialWeb._apply_event`). Os NPCs usam as mesmas funções (recrutar, jurar, prometer).
##
## Dados em `state.data.social`: `seguidores` {líder: {seguidor: {desde, motivo, medo}}},
## `juramentos` {quem jurou: {a, dia}}, `promessas` [{id, de, para, tipo, alvo, item, dia, prazo,
## estado, texto}].

const DATA_PATH := "res://content/procgen/conversa.json"
static var _cfg_cache: Dictionary = {}

var sw: SocialWeb
var cfg: Dictionary


func _init(p_sw: SocialWeb) -> void:
	sw = p_sw
	for k in ["seguidores", "juramentos"]:
		if not sw.d.has(k):
			sw.d[k] = {}
	if not sw.d.has("promessas"):
		sw.d.promessas = []
	cfg = data()


static func data() -> Dictionary:
	if _cfg_cache.is_empty():
		var f := FileAccess.open(DATA_PATH, FileAccess.READ)
		if f != null:
			var p: Variant = JSON.parse_string(f.get_as_text())
			if typeof(p) == TYPE_DICTIONARY:
				_cfg_cache = p
	return _cfg_cache


func _pick(arr: Array, key: String) -> String:
	return str(arr[absi(hash(sw.seed_str + key)) % arr.size()]) if not arr.is_empty() else ""


func _line(group: String, opt: String, outcome: String, key: String, vars: Dictionary) -> String:
	var src: Variant = cfg.get(group, {}).get(opt, [])
	if typeof(src) == TYPE_DICTIONARY:
		src = (src as Dictionary).get(outcome, [])
	return sw._fill(_pick(src as Array, group + opt + outcome + key), vars)


func _rid(iid: String) -> String:
	return Ambitions.where_rid(sw.s, iid)


# ================================================================== seguidores e juramentos (VS-07, VS-12)

func followers(leader: String) -> Array:
	var out := []
	for f in sw.d.seguidores.get(leader, {}):
		if sw.s.instances().has(str(f)) and str(sw.s.instances()[f].get("estado", "ativo")) != "morto":
			out.append(str(f))
	out.sort()
	return out


func leader_of(iid: String) -> String:
	for l in sw.d.seguidores:
		if (sw.d.seguidores[l] as Dictionary).has(iid):
			return str(l)
	return ""


func oath_of(iid: String) -> String:
	return str(sw.d.juramentos.get(iid, {}).get("a", ""))


## `who` passa a seguir `leader` (por vontade, ou por medo): luta ao lado dele e vai aonde ele for,
## mas continua com a própria vida — pode abandonar ou trair. Com muita admiração, jura lealdade.
func recruit(leader: String, who: String, motivo: String = "", by_fear: bool = false) -> Dictionary:
	if leader == who or not sw.can_fight(who) or not sw.can_fight(leader) or not leader_of(who).is_empty() or leader_of(leader) == who:
		return {"ok": false}                 # criança não segue nem é seguida (FG-03)
	if not sw.d.seguidores.has(leader):
		sw.d.seguidores[leader] = {}
	sw.d.seguidores[leader][who] = {"desde": sw._dia, "motivo": motivo, "medo": by_fear}
	sw._apply_event("recrutar", leader, who)
	sw.remember(who, leader, "recrutou", "")
	var rid := _rid(who)
	sw.chron("recrutamento", sw.line("recrutamento", {"a": sw.nome(leader), "b": sw.nome(who), "lugar": sw.place_name(rid), "motivo": motivo}, leader + who + str(sw._dia)), [leader, who], rid)
	sw.deed(who, "seguiu", {"b": sw.nome(leader)})
	var oath := false
	if not by_fear and sw.value(who, leader, "admiracao") >= 65.0 and oath_of(who).is_empty():
		oath = true
		sw.d.juramentos[who] = {"a": leader, "dia": sw._dia}
		sw.chron("juramento", sw.line("juramento", {"a": sw.nome(leader), "b": sw.nome(who), "lugar": sw.place_name(rid)}, who + leader), [who, leader], rid)
		sw.deed(who, "jurou_lealdade", {"b": sw.nome(leader)})
	return {"ok": true, "juramento": oath}


## Fim do seguir: "dispensado" (o líder liberou), "abandono" (foi embora) ou "traicao".
func leave(leader: String, who: String, how: String, motivo: String = "") -> void:
	if not (sw.d.seguidores.get(leader, {}) as Dictionary).has(who):
		return
	var old_team: Variant = (sw.d.seguidores[leader][who] as Dictionary).get("equipe_antes")
	if old_team != null and sw.s.instances().has(who):
		sw.s.instances()[who].equipe = int(old_team)     # volta à equipe que tinha antes de seguir
	(sw.d.seguidores[leader] as Dictionary).erase(who)
	if (sw.d.seguidores[leader] as Dictionary).is_empty():
		sw.d.seguidores.erase(leader)
	var rid := _rid(who)
	var had_oath := oath_of(who) == leader
	if had_oath:
		sw.d.juramentos.erase(who)
	if how == "dispensado":
		return
	if how != "traicao":                 # a traição tem a sua própria linha na crônica
		sw.chron("abandono", sw.line("abandono", {"a": sw.nome(leader), "b": sw.nome(who), "motivo": motivo}, who + leader + str(sw._dia)), [who, leader], rid)
		sw._apply_event("abandonar", who, leader)
		sw.remember(leader, who, "abandonou", "")
	if had_oath:
		sw.chron("juramento_quebrado", sw.line("juramento_quebrado", {"a": sw.nome(leader), "b": sw.nome(who), "motivo": motivo}, who + leader + "j"), [who, leader], rid)
		sw.change(leader, who, {"ressentimento": 20.0, "confianca": -20.0})
		sw.deed(who, "quebrou_juramento", {"b": sw.nome(leader)})


## A força que os seguidores somam ao líder numa luta fora da tela (quem está no mesmo lugar).
func backing(leader: String, rid: String) -> float:
	var x := 0.0
	for f in followers(leader):
		if str(sw._region_of.get(f, "")) == rid and bool(sw._phys.get(f, false)) and sw.can_fight(f):
			x += sw.strength(f) * 0.6
	return x


# ================================================================== promessas (VS-13)

func promise_kinds() -> Dictionary:
	return cfg.get("promessas", {})


## A promessa aberta de `de` para `para` desse tipo (e alvo/item), ou {}.
func open_promise(de: String, para: String, tipo: String, alvo: String = "", item: String = "") -> Dictionary:
	for p in sw.d.promessas:
		if str(p.estado) == "aberta" and str(p.de) == de and str(p.para) == para and str(p.tipo) == tipo and str(p.get("alvo", "")) == alvo and str(p.get("item", "")) == item:
			return p
	return {}


const PROMESSAS_ABERTAS_MAX := 3


## `de` promete algo a `para`. tipos: proteger | trazer_item (item) | vingar (alvo) | voltar.
## Uma promessa aberta por tipo e pessoa; no máximo 3 abertas para a mesma pessoa.
## `quiet`: sem linha na crônica nem ganho de confiança (o gesto de proteger dos NPCs já tem a sua).
func promise(de: String, para: String, tipo: String, alvo: String = "", item: String = "", dias: int = -1, quiet: bool = false) -> Dictionary:
	var spec: Dictionary = promise_kinds().get(tipo, {})
	if spec.is_empty() or de == para:
		return {}
	if not open_promise(de, para, tipo, alvo, item).is_empty():
		return {}
	if (sw.d.promessas as Array).filter(func(q: Dictionary) -> bool: return str(q.estado) == "aberta" and str(q.de) == de and str(q.para) == para).size() >= PROMESSAS_ABERTAS_MAX:
		return {}
	if tipo == "trazer_item" and str(sw.s.items().get(item, {}).get("portador_inst", "")) == para:
		return {}                        # já é dela: não há o que trazer
	var n := dias if dias > 0 else int(spec.get("dias", 30))
	var x := sw.nome(alvo) if not alvo.is_empty() else (sw.items.item_name(item) if not item.is_empty() else "")
	var txt := sw._fill(str(spec.get("texto", tipo)), {"tu": sw.nome(para), "x": x, "dias": n})
	var p := {"id": "prom_%d_%d" % [sw._dia, int(sw.d.get("promessas_n", 0))], "de": de, "para": para, "tipo": tipo, "alvo": alvo, "item": item,
		"dia": sw._dia, "prazo": sw._dia + n, "estado": "aberta", "texto": txt, "perto": 0, "visto": sw._dia,
		"derrotas0": int(sw.d.ultimos.get("derrotas|" + alvo + "|" + de, 0)), "quieta": quiet}
	sw.d.promessas_n = int(sw.d.get("promessas_n", 0)) + 1
	(sw.d.promessas as Array).append(p)
	while (sw.d.promessas as Array).size() > 200:
		var drop := -1
		for i in (sw.d.promessas as Array).size():
			if str(sw.d.promessas[i].estado) != "aberta":
				drop = i
				break
		if drop < 0:
			break
		(sw.d.promessas as Array).remove_at(drop)
	sw.remember(para, de, "prometeu", alvo)
	if not quiet:
		sw._apply_event("prometer", de, para)
		var rid := _rid(para)
		sw.chron("promessa", sw.line("promessa", {"a": sw.nome(de), "b": sw.nome(para), "promessa": txt}, str(p.id)), [de, para], rid, {"promessa": str(p.id)})
	if tipo == "proteger":
		sw.d.protecoes[para] = {"por": de, "ate": int(p.prazo)}
	return p


func promises(iid: String, only_open: bool = true) -> Array:
	return (sw.d.promessas as Array).filter(func(p: Dictionary) -> bool:
		return (str(p.de) == iid or str(p.para) == iid) and (not only_open or str(p.estado) == "aberta"))


func _close(p: Dictionary, kept: bool, why: String = "") -> void:
	if str(p.estado) != "aberta":
		return
	p.estado = "cumprida" if kept else "quebrada"
	p.fim_dia = sw._dia
	var de := str(p.de)
	var para := str(p.para)
	var rid := _rid(para)
	if kept:
		# A mesma pessoa cumprindo promessa atrás de promessa: cada uma vale menos (60 dias).
		var recent := 0
		for q in sw.d.promessas:
			if q != p and str(q.de) == de and str(q.para) == para and str(q.estado) == "cumprida" and sw._dia - int(q.get("fim_dia", -999)) <= 60:
				recent += 1
		sw._apply_event("cumprir_promessa", de, para, 1.0 / float(1 + recent))
		sw.remember(para, de, "cumpriu", "")
		if not bool(p.get("quieta", false)):
			sw.chron("promessa_cumprida", sw.line("promessa_cumprida", {"a": sw.nome(de), "b": sw.nome(para), "promessa": str(p.texto)}, str(p.id)), [de, para], rid, {"promessa": str(p.id)})
		sw.deed(de, "cumpriu", {"b": sw.nome(para)})
	else:
		# Quebrar uma promessa conta como traição (VS-13).
		sw._apply_event("quebrar_promessa", de, para)
		sw.remember(para, de, "quebrou", "")
		sw.remember(para, de, "traiu", "")
		sw.chron("promessa_quebrada", sw.line("promessa_quebrada", {"a": sw.nome(de), "b": sw.nome(para), "promessa": str(p.texto)}, str(p.id)), [de, para], rid,
			{"promessa": str(p.id), "motivo": why})
		sw.deed(de, "traiu", {"b": sw.nome(para)})
		sw.deed(para, "traido", {"b": sw.nome(de)})
		sw.rumor("traicao", "%s não cumpriu o que prometeu a %s" % [sw.nome(de), sw.nome(para)], [de, para], rid)
		if leader_of(para) == de:
			leave(de, para, "abandono", " depois da promessa quebrada")
		sw._check_rivalry(para, de, " por uma promessa quebrada")


## Confere as promessas abertas: cumpridas pelo que aconteceu, ou vencidas (quebradas).
##  - trazer: o artefato tem de ter passado pela mão de quem prometeu e estar com quem ouviu;
##  - derrubar: quem prometeu derrubou (ou matou) o alvo depois de prometer;
##  - voltar: uma conversa amistosa pelo menos 3 dias depois;
##  - proteger: no fim do prazo, quem prometeu esteve por perto em pelo menos metade dos dias.
func check_promises() -> void:
	for p in sw.d.promessas:
		if str(p.estado) != "aberta":
			continue
		var de := str(p.de)
		var para := str(p.para)
		var alive_to := sw._alive_set.has(para)
		var alive_from := sw._alive_set.has(de)
		var since := maxi(0, sw._dia - int(p.get("visto", p.dia)))
		p.visto = sw._dia
		match str(p.tipo):
			"trazer_item":
				var holder := str(sw.s.items().get(str(p.item), {}).get("portador_inst", ""))
				if holder == de:
					p.tive = true
				if holder == para and bool(p.get("tive", false)):
					_close(p, true)
					continue
			"vingar":
				if int(sw.d.ultimos.get("derrotas|" + str(p.alvo) + "|" + de, 0)) > int(p.get("derrotas0", 0)) or (not sw._alive_set.has(str(p.alvo)) and str(sw.s.instances().get(str(p.alvo), {}).get("morte", {}).get("por", "")) == de):
					_close(p, true)
					continue
			"voltar":
				# Voltar é voltar: vale a conversa amistosa de pelo menos 3 dias depois.
				if int(sw.d.ultimos.get("visita|" + de + "|" + para, -1)) >= int(p.dia) + 3:
					_close(p, true)
					continue
			"proteger":
				if not alive_to:
					_close(p, false, "quem seria protegido morreu")
					continue
				if alive_from and _rid(de) == _rid(para) and not _rid(de).is_empty():
					p.perto = int(p.get("perto", 0)) + since
				if sw._dia >= int(p.prazo):
					var need := (int(p.prazo) - int(p.dia)) / 2
					_close(p, int(p.get("perto", 0)) >= need, "não esteve por perto para proteger")
					continue
		if not alive_from or not alive_to:
			p.estado = "encerrada"       # um dos dois morreu: a promessa acaba sem culpa
			continue
		if sw._dia > int(p.prazo):
			_close(p, false, "o prazo passou")


# ================================================================== o passo do dia

func step(n: int) -> void:
	check_promises()
	var me := sw.s.player_iid()
	for l in sw.d.seguidores.keys():
		var leader := str(l)
		for f in (sw.d.seguidores[l] as Dictionary).keys():
			var who := str(f)
			if not sw._alive_set.has(who):
				(sw.d.seguidores[l] as Dictionary).erase(f)
				continue
			if not sw._alive_set.has(leader):
				(sw.d.seguidores[l] as Dictionary).erase(f)
				sw.d.juramentos.erase(who)
				continue
			var v := sw.feel(who, leader)
			var by_fear := bool(sw.d.seguidores[l][f].get("medo", false))
			var loyal := float(v[SocialWeb.AF]) + float(v[SocialWeb.CO]) + float(v[SocialWeb.AD])
			var t := sw.traits(who)
			# Quem segue por medo fica enquanto tiver medo (e vai embora quando passa); quem segue por
			# vontade vai embora quando a mágoa cresce ou a lealdade acaba — e o ambicioso trai antes.
			if bool(sw.d.seguidores[l][f].get("virou", false)) and sw._dia - int(sw.d.seguidores[l][f].get("desde", -999)) < 30 and float(v[SocialWeb.RE]) < 55.0:
				pass                     # acabou de chegar: dá um tempo antes de pesar a lealdade
			elif by_fear:
				if float(v[SocialWeb.ME]) < 30.0:
					leave(leader, who, "abandono", " — o medo passou")
			elif float(v[SocialWeb.RE]) >= 55.0 or loyal < 55.0:
				if float(t.amb) >= 0.65 and sw.rng.randf() < 0.5 and betray_leader(who, leader):
					pass
				else:
					leave(leader, who, "abandono", " — a confiança acabou")
			elif leader != me and bool(sw._phys.get(leader, false)) and bool(sw._phys.get(who, false)) and str(sw._region_of.get(who, "")) != str(sw._region_of.get(leader, "")) and not str(sw._region_of.get(leader, "")).is_empty():
				sw._relocate(who, str(sw._region_of[leader]), str(sw._region_of.get(who, "")))
		if sw.d.seguidores.has(l) and (sw.d.seguidores[l] as Dictionary).is_empty():
			sw.d.seguidores.erase(l)


## O recruta trai quem seguia: espalha um segredo dele ou rouba o artefato (o que os NPCs fazem
## entre si) ou, havendo um inimigo do líder, passa para o lado dele. Devolve false se não há
## como trair (aí ele só vai embora). Vale também quando o líder é você.
func betray_leader(who: String, leader: String) -> bool:
	var me := sw.s.player_iid()
	var gain := sw._gain(who, leader)
	if leader == me and gain.begins_with("item:"):
		gain = ""                        # o que você carrega está no seu corpo: não some fora da tela
	if not gain.is_empty() and (leader != me or gain.begins_with("segredo:")):
		sw._betray(who, leader)
		leave(leader, who, "traicao", " e o traiu")
		return true
	# Passar para o lado de um inimigo do líder (quem jurou vingança contra ele, ou um rival).
	var enemy := ""
	for a in sw.d.juras:
		if str(sw.d.juras[a].get("alvo", "")) == leader and sw._alive_set.has(str(a)) and str(a) != who and str(a) != me:
			enemy = str(a)
	if enemy.is_empty():
		for k in sw.d.lacos:
			var ab: PackedStringArray = str(k).split("|")
			if str(sw.d.lacos[k].get("tipo", "")) == "rivais" and leader in ab:
				var o := ab[1] if ab[0] == leader else ab[0]
				if sw._alive_set.has(o) and o != who:
					enemy = o
	if enemy == me:
		enemy = ""                       # ninguém passa a seguir você sem você chamar (é pela conversa)
	if enemy.is_empty():
		return false
	var rid := _rid(who)
	sw._apply_event("trair", who, leader)
	sw.remember(leader, who, "traiu", "")
	sw.chron("traicao", sw.line("traicao_lado", {"a": sw.nome(leader), "b": sw.nome(who), "c": sw.nome(enemy), "lugar": sw.place_name(rid)}, who + leader + enemy), [who, leader, enemy], rid)
	sw.deed(who, "traiu", {"b": sw.nome(leader)})
	sw.deed(leader, "traido", {"b": sw.nome(who)})
	sw.rumor("traicao", "%s traiu %s e passou para o lado de %s" % [sw.nome(who), sw.nome(leader), sw.nome(enemy)], [who, leader], rid)
	leave(leader, who, "traicao", " ao passar para o lado de %s" % sw.nome(enemy))   # juramento quebrado e equipe de origem
	if leader_of(enemy) != who and sw.can_fight(who):
		if not sw.d.seguidores.has(enemy):
			sw.d.seguidores[enemy] = {}
		sw.d.seguidores[enemy][who] = {"desde": sw._dia, "motivo": " contra %s" % sw.nome(leader), "medo": false, "virou": true}
		# Trocou de lado por conta própria: chega com disposição para ficar.
		sw.change(who, enemy, {"confianca": 25.0, "admiracao": 20.0, "afeto": 12.0})
		sw.change(enemy, who, {"confianca": 8.0})
	sw._check_rivalry(leader, who, " por traição")
	return true


# ================================================================== conversa (VS-10, VS-11)

## O que dá para dizer a `other` agora: [{id, rotulo, escolhas: [{id, rotulo}], motivo}]. Todas as
## escolhas aparecem sempre; a que não se aplica vem com `motivo` (a tela mostra desabilitada).
func options(me: String, other: String) -> Array:
	var out := []
	var labels: Dictionary = cfg.get("opcoes", {})
	var why: Dictionary = cfg.get("motivos", {})
	var s := sw.s
	var child := not sw.can_fight(other)       # criança: nada de ameaça, proteção, recruta ou romance
	var add := func(id: String, choices: Array, motivo: String = "") -> void:
		out.append({"id": id, "rotulo": str(labels.get(id, id)), "escolhas": choices, "motivo": motivo})
	var known: Array = []
	for b in sw.d.sent.get(other, {}):
		if s.instances().has(str(b)) and str(b) != me and str(b) != other:
			known.append({"id": str(b), "rotulo": sw.nome(str(b))})
	for b in sw.relatives(other):
		if s.instances().has(str(b)) and str(b) != me and not known.any(func(k: Dictionary) -> bool: return str(k.id) == str(b)):
			known.append({"id": str(b), "rotulo": sw.nome(str(b))})
	known.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.rotulo) < str(b.rotulo))
	add.call("perguntar_pessoa", known.slice(0, 12), "" if not known.is_empty() else "Esta pessoa ainda não conhece ninguém de quem falar.")
	var arts := []
	for uid in s.items():
		if SocialWeb.notable_item(s.items()[uid]) and str(s.items()[uid].get("portador_inst", "")) != me:
			arts.append({"id": str(uid), "rotulo": sw.items.item_name(str(uid))})
	add.call("perguntar_item", arts.slice(0, 8), "" if not arts.is_empty() else str(why.get("sem_artefato", "")))
	add.call("pedir_ajuda", [], str(why.get("crianca", "")) if child else "")
	var proms := []
	for k in promise_kinds():
		var spec: Dictionary = promise_kinds()[k]
		if str(k) == "trazer_item":
			for a in arts.slice(0, 5):
				if str(s.items()[str(a.id)].get("portador_inst", "")) != other and open_promise(me, other, "trazer_item", "", str(a.id)).is_empty():
					proms.append({"id": "trazer_item|" + str(a.id), "rotulo": "%s: %s" % [str(spec.rotulo), str(a.rotulo)]})
		elif str(k) == "vingar":
			for b in sw.d.sent.get(other, {}):
				if s.instances().has(str(b)) and str(b) != me and sw.value(other, str(b), "ressentimento") >= 35.0 and sw._alive_set.has(str(b)) and sw.can_fight(str(b)) and open_promise(me, other, "vingar", str(b)).is_empty():
					proms.append({"id": "vingar|" + str(b), "rotulo": "%s: %s" % [str(spec.rotulo), sw.nome(str(b))]})
		elif open_promise(me, other, str(k)).is_empty():
			proms.append({"id": str(k), "rotulo": str(spec.rotulo)})
	var open_n := promises(me).filter(func(q: Dictionary) -> bool: return str(q.de) == me and str(q.para) == other).size()
	if open_n >= PROMESSAS_ABERTAS_MAX:
		add.call("prometer", [], "Você já tem %d promessas em aberto com esta pessoa. Cumpra uma primeiro." % PROMESSAS_ABERTAS_MAX)
	else:
		add.call("prometer", proms, "" if not proms.is_empty() else "Você já prometeu o que dava para prometer a esta pessoa.")
	add.call("elogiar", [])
	add.call("ameacar", [], str(why.get("crianca", "")) if child else "")
	add.call("cortejar", [], "" if sw.romance_ok(me, other) and sw.romance_rate() > 0.0 else str(why.get("crianca" if child else "sem_romance", "")))
	if leader_of(other) == me:
		add.call("dispensar", [])
	else:
		add.call("recrutar", [], "" if sw.can_fight(other) else str(why.get("crianca", "")))
	var tell := []
	for r in sw.rumors_known(me).slice(0, 6):
		if not (r.conhecem as Dictionary).has(other):
			tell.append({"id": "rumor|" + str(r.id), "rotulo": str(sw.rumor_version(r, me).texto)})
	for sc in sw.d.segredos:
		if (sc.conhecem as Dictionary).has(me) and not (sc.conhecem as Dictionary).has(other) and not bool(sc.get("revelado", false)):
			tell.append({"id": "segredo|" + str(sc.id), "rotulo": "segredo: " + str(sc.texto)})
	add.call("contar", tell, "" if not tell.is_empty() else str(why.get("nada_contar", "")))
	var gifts := []
	for uid in s.items():
		if str(s.items()[uid].get("portador_inst", "")) == me:
			gifts.append({"id": str(uid), "rotulo": sw.items.item_name(str(uid))})
	add.call("presentear", gifts.slice(0, 8), "" if not gifts.is_empty() else str(why.get("sem_item", "")))
	# Grupos (GR-04): entrar no dela, fundar um com ela, chamar para o meu, ou trair o meu.
	var gch := []
	var g_me := sw.groups.of(me)
	var g_ot := sw.groups.of(other)
	if g_me.is_empty() and not g_ot.is_empty():
		gch.append({"id": "entrar|" + str(g_ot.id), "rotulo": "Pedir para entrar em %s" % str(g_ot.nome)})
	if g_me.is_empty() and g_ot.is_empty() and not child:
		for tp in SocialGroups.types():
			gch.append({"id": "fundar|" + str(tp), "rotulo": "Fundar com esta pessoa: %s" % str(SocialGroups.types()[tp].rotulo)})
	if not g_me.is_empty() and g_ot.is_empty() and str(g_me.lider) == me and not child:
		gch.append({"id": "chamar|" + str(g_me.id), "rotulo": "Chamar para %s" % str(g_me.nome)})
	if not g_me.is_empty() and str(g_ot.get("id", "")) != str(g_me.id) and (g_me.segredos as Array).any(func(sc: Dictionary) -> bool: return not bool(sc.vazou)):
		gch.append({"id": "trair|" + str(g_me.id), "rotulo": "Trair %s: contar o que o grupo esconde" % str(g_me.nome)})
	add.call("grupo", gch, "" if not gch.is_empty() else str(why.get("sem_grupo", "")))
	var mine := promises(me).filter(func(p: Dictionary) -> bool: return str(p.de) == me and str(p.para) == other)
	add.call("trair", mine.map(func(p: Dictionary) -> Dictionary: return {"id": str(p.id), "rotulo": "quebrar: " + str(p.texto)}), "" if not mine.is_empty() else str(why.get("sem_promessa", "")))
	return out


## Como `other` cumprimenta `me` (pela relação): uma linha para abrir a conversa.
func greeting(me: String, other: String) -> String:
	var v := sw.feel(other, me)
	if float(v[SocialWeb.ME]) >= 50.0:
		return "%s evita o seu olhar." % sw.nome(other)
	if float(v[SocialWeb.RE]) >= 50.0:
		return "%s fecha a cara ao ver você." % sw.nome(other)
	if sw.bond(me, other) in ["namoro", "casal"] or float(v[SocialWeb.AF]) >= 60.0:
		return "%s abre um sorriso ao ver você." % sw.nome(other)
	if float(v[SocialWeb.AF]) >= 25.0 or float(v[SocialWeb.CO]) >= 45.0:
		return "%s cumprimenta você." % sw.nome(other)
	return "%s olha para você, esperando." % sw.nome(other)


## Você diz algo a `other`. `arg` é a escolha (id de pessoa, de item, de promessa…). Chamar entre
## `SocialWeb.begin_now()` e `end_now()`. Devolve {ok, fala, resposta, efeito, resultado}.
func say(me: String, other: String, opt: String, arg: String = "") -> Dictionary:
	var s := sw.s
	if not s.instances().has(me) or not s.instances().has(other) or str(s.instances()[other].get("estado", "ativo")) == "morto":
		return {"ok": false, "resposta": "Não há com quem falar."}
	var rid := _rid(other)
	sw._region_of[me] = rid
	var key := me + other + opt + arg + str(sw._dia)
	var v := sw.feel(other, me)                  # o que ELA sente por você
	var af := float(v[SocialWeb.AF])
	var co := float(v[SocialWeb.CO])
	var re := float(v[SocialWeb.RE])
	var ad := float(v[SocialWeb.AD])
	var fear := float(v[SocialWeb.ME])
	var t := sw.traits(other)
	var vars := {"eu": sw.nome(me), "tu": sw.nome(other), "x": ""}
	var out := {"ok": true, "opcao": opt, "resultado": "", "efeito": ""}
	if me == other:
		return {"ok": false, "resposta": "Não dá para conversar consigo."}
	if not sw.can_fight(other) and opt in ["ameacar", "pedir_ajuda", "recrutar", "cortejar"]:
		return {"ok": false, "resposta": "Com criança, não."}
	if opt == "recrutar" and leader_of(me) == other:
		return {"ok": false, "resposta": "Você já segue essa pessoa."}
	var talked_before: bool = sw.d.ultimos.has("conversa|" + me + "|" + other)
	sw.d.ultimos["conversa|" + me + "|" + other] = sw._dia
	# "Voltar" só vale com conversa amistosa: ameaça e traição não são visita.
	if not opt in ["ameacar", "trair", "dispensar"]:
		sw.d.ultimos["visita|" + me + "|" + other] = sw._dia
	# Uma vez por dia por pessoa: insistir não rende (nem enche a crônica).
	if opt in ["cortejar", "ameacar"]:
		var dk := opt + "|" + me + "|" + other
		if int(sw.d.ultimos.get(dk, -9)) == sw._dia:
			out.resultado = "cansou"
			out.efeito = "Hoje isso já foi dito. Amanhã é outro dia."
			out.fala = _line("falas", opt, "", key, vars)
			out.resposta = _line("respostas", opt, "cansou", key, vars).strip_edges()
			return out
		sw.d.ultimos[dk] = sw._dia
	if not talked_before:
		sw.change(other, me, {"confianca": 2.0})
	match opt:
		"perguntar_pessoa":
			vars.x = sw.nome(arg)
			if re >= 45.0 or (co < 18.0 and af < 15.0 and fear < 40.0):
				out.resultado = "fecha"
			else:
				var tie := ""
				for ti in sw.ties(other, 12):
					if str(ti.com) == arg:
						tie = str(ti.rotulo)
				if sw.value(other, arg, "medo") >= 45.0:
					tie = "teme"
				var mem := ""
				var ms: Array = sw.memories(other)
				for i in range(ms.size() - 1, -1, -1):
					if str(ms[i][1]) == arg:
						var fato := SocialWeb.memory_fact(ms[i])
						var ftxt := sw._fill(str(cfg.get("fatos", {}).get(fato, "")), {"quem": sw.nome(arg), "alvo": sw.nome(str(ms[i][3])) if not str(ms[i][3]).is_empty() and s.instances().has(str(ms[i][3])) else "alguém"})
						if not ftxt.is_empty():
							mem = "%s (%s, dia %d)" % [ftxt, str(cfg.get("fonte", {}).get(SocialWeb.memory_source(ms[i]), "")), int(ms[i][0])]
							break
				if tie.is_empty() and mem.is_empty():
					out.resultado = "nada"
				else:
					out.resultado = "fala"
					vars.sente = sw._fill(str(cfg.get("sente", {}).get(tie, cfg.get("sente", {}).get("", ""))), {"x": sw.nome(arg)})
					vars.sabe = (mem.substr(0, 1).to_upper() + mem.substr(1) + ".") if not mem.is_empty() else ""
					# Você fica sabendo do que ela ouviu dizer sobre essa pessoa — na versão dela.
					var learned := 0
					for r in sw.rumors_known(other):
						var ver: Dictionary = sw.rumor_version(r, other)
						if arg in ver.sobre and not (r.conhecem as Dictionary).has(me) and learned < 2:
							sw.hear(me, r, int(r.versao_de.get(other, 0)))
							learned += 1
							vars.sabe = str(vars.sabe) + " Dizem que %s." % str(ver.texto)
					out.efeito = "Você ficou sabendo de %d coisa(s) que se conta por aí." % learned if learned > 0 else ""
		"perguntar_item":
			vars.x = sw.items.item_name(arg)
			var it: Dictionary = s.items().get(arg, {})
			if re >= 45.0 or (co < 18.0 and af < 15.0 and fear < 40.0):
				out.resultado = "fecha"
			else:
				var holder := str(it.get("portador_inst", ""))
				var irid := _rid(holder) if not holder.is_empty() else str(it.get("regiao", ""))
				var knows := irid == rid or holder == other
				for r in sw.rumors_known(other):
					if str(r.get("item", "")) == arg:
						knows = true
				if not knows:
					out.resultado = "nada"
				else:
					out.resultado = "sabe"
					if holder == other:
						vars.sabe = "%s está comigo." % vars.x
					elif not holder.is_empty():
						vars.sabe = "%s está com %s, em %s." % [vars.x, sw.nome(holder), sw.place_name(irid)]
					else:
						vars.sabe = "%s está sem dono, em %s." % [vars.x, sw.place_name(irid)]
					out.efeito = "Agora você sabe onde procurar."
		"pedir_ajuda":
			if fear >= 55.0 and re < 70.0:
				out.resultado = "medo"
			elif af + co >= 85.0 and re < 30.0:
				out.resultado = "sim"
			else:
				out.resultado = "nao"
				sw.change(other, me, {"afeto": -1.0})
			if str(out.resultado) != "nao":
				sw.d.protecoes[me] = {"por": other, "ate": sw._dia + 60}
				sw.remember(other, me, "pediu_ajuda", "")
				out.efeito = "%s vai proteger você pelos próximos 60 dias." % sw.nome(other)
		"prometer":
			var parts := arg.split("|")
			var kind := str(parts[0])
			var tgt := str(parts[1]) if parts.size() > 1 else ""
			vars.x = str(promise_kinds().get(kind, {}).get("rotulo", "isso")).to_lower()
			var p_alvo := tgt if kind == "vingar" else ""
			var p_item := tgt if kind == "trazer_item" else ""
			if promise_kinds().has(kind) and not open_promise(me, other, kind, p_alvo, p_item).is_empty():
				out.resultado = "ja"
				out.efeito = "Essa promessa já está em aberto."
				out.fala = _line("falas", opt, "", key, vars)
				out.resposta = _line("respostas", opt, "ja", key, vars).strip_edges()
				return out
			if promises(me).filter(func(q: Dictionary) -> bool: return str(q.de) == me and str(q.para) == other).size() >= PROMESSAS_ABERTAS_MAX:
				out.resultado = "demais"
				out.efeito = "Você já tem %d promessas em aberto com esta pessoa." % PROMESSAS_ABERTAS_MAX
				out.fala = _line("falas", opt, "", key, vars)
				out.resposta = _line("respostas", opt, "demais", key, vars).strip_edges()
				return out
			var p := promise(me, other, kind, p_alvo, p_item)
			if p.is_empty():
				return {"ok": false, "resposta": "Essa promessa não dá para fazer."}
			vars.x = str(p.texto)
			var broke := sw.memories(other).any(func(m: Array) -> bool: return str(m[1]) == me and SocialWeb.memory_fact(m) == "quebrou")
			out.resultado = "duvida" if broke or co < 20.0 else "sim"
			out.efeito = "Promessa registrada: %s (até o dia %d). Quebrar conta como traição." % [str(p.texto), int(p.prazo)]
			out.promessa = str(p.id)
		"ameacar":
			var strong := sw.strength(me) >= sw.strength(other) * 0.8 or not followers(me).is_empty()
			sw._apply_event("ameacar", me, other, 1.0 if strong else 0.5)
			sw.remember(other, me, "ameacou", "")
			var brave := float(t.agr) >= 0.7 and not strong
			out.resultado = "desafia" if brave or (not strong and fear < 30.0) else "cede"
			if str(out.resultado) == "desafia":
				sw.change(other, me, {"ressentimento": 12.0, "medo": -8.0})
				sw._check_rivalry(other, me, " depois de uma ameaça")
				out.efeito = "%s não se intimidou — e guardou a afronta." % sw.nome(other)
			else:
				out.efeito = "%s agora tem medo de você (e menos confiança)." % sw.nome(other)
			sw.chron("ameaca", sw.line("ameaca", {"a": sw.nome(me), "b": sw.nome(other), "lugar": sw.place_name(rid)}, key), [me, other], rid)
		"elogiar":
			var today := int(sw.d.ultimos.get("elogio|" + me + "|" + other, -9)) == sw._dia
			sw.d.ultimos["elogio|" + me + "|" + other] = sw._dia
			if today:
				out.resultado = "cansou"
			elif re >= 50.0:
				out.resultado = "nao"
			else:
				out.resultado = "sim"
				sw._apply_event("elogiar", me, other)
				out.efeito = "%s gostou de ouvir." % sw.nome(other)
		"cortejar":
			if not sw.romance_ok(me, other) or sw.romance_rate() <= 0.0:
				out.resultado = "nao_pode"
			else:
				var before := sw.bond(me, other)
				var secrets0 := (sw.d.segredos as Array).size()
				if float(v[SocialWeb.AT]) < 15.0 and af < 20.0:
					# Mal conhece você: não há o que aceitar (aproxime-se primeiro).
					sw.remember(other, me, "foi_cortejado", "")
					sw.change(other, me, {"confianca": -2.0})
					out.resultado = "nao"
					out.efeito = "%s mal conhece você. Sem afeto nem atração, é não — conviva primeiro." % sw.nome(other)
					out.fala = _line("falas", opt, "", key, vars)
					out.resposta = _line("respostas", opt, "nao", key, vars).strip_edges()
					return out
				sw._court(me, other, rid)
				if sw.bond(me, other) == "namoro" and before != "namoro":
					out.resultado = "sim"
					out.efeito = "Vocês estão namorando."
				elif (sw.d.segredos as Array).size() > secrets0:
					out.resultado = "segredo"
					out.efeito = "Um caso às escondidas: é um segredo que alguém pode descobrir."
				else:
					out.resultado = "nao"
					sw.change(other, me, {"afeto": -2.0})
					out.efeito = "%s recusou — e insistir esfria as coisas." % sw.nome(other)
		"recrutar":
			var lead := leader_of(other)
			if not lead.is_empty():
				out.resultado = "ja"
			else:
				var willing := co >= 45.0 and (af >= 40.0 or ad >= 45.0) and re < 30.0 and (float(t.amb) < 0.8 or ad >= 60.0)
				var coerced := not willing and fear >= 60.0
				if willing or coerced:
					var r := recruit(me, other, "", coerced)
					out.resultado = "medo" if coerced else ("jura" if bool(r.get("juramento", false)) else "sim")
					out.efeito = "%s agora segue você e luta ao seu lado%s. Continua com vida própria: pode ir embora ou trair." % [sw.nome(other), " — por medo" if coerced else (", e jurou lealdade" if bool(r.get("juramento", false)) else "")]
				else:
					out.resultado = "nao"
					if re >= 30.0:
						out.efeito = "Tem mágoa de você (%d): primeiro é preciso fazer as pazes." % int(re)
					elif co < 45.0:
						out.efeito = "Falta confiança (%d de 45). Promessa cumprida e presente ajudam." % int(co)
					elif af < 40.0 and ad < 45.0:
						out.efeito = "Falta afeto (%d de 40) ou admiração (%d de 45)." % [int(af), int(ad)]
					else:
						out.efeito = "Ambição demais para seguir quem não admira muito (admiração %d de 60)." % int(ad)
		"dispensar":
			leave(me, other, "dispensado")
			out.resultado = "magoa" if af >= 50.0 else "sim"
			if str(out.resultado) == "magoa":
				sw.change(other, me, {"afeto": -6.0})
			out.efeito = "%s deixou de seguir você." % sw.nome(other)
		"contar":
			var kind2 := arg.get_slice("|", 0)
			var id2 := arg.get_slice("|", 1)
			if kind2 == "rumor":
				for r in sw.d.rumores:
					if str(r.id) == id2:
						vars.x = str(sw.rumor_version(r, me).texto)
						if (r.conhecem as Dictionary).has(other):
							out.resultado = "ja_sabia"
						else:
							out.resultado = "acredita" if co >= 25.0 else "duvida"
							if co >= 25.0:
								sw.hear(other, r, int(r.get("versao_de", {}).get(me, 0)))
								out.efeito = "%s acreditou — e vai agir pelo que ouviu." % sw.nome(other)
			else:
				for sc in sw.d.segredos:
					if str(sc.id) == id2:
						vars.x = str(sc.texto)
						out.resultado = "acredita"
						sw.reveal(sc, other)
						sw._apply_event("contar_segredo", me, other)
						out.efeito = "Agora o segredo é de vocês dois."
			if str(out.resultado).is_empty():
				return {"ok": false, "resposta": "Isso você não sabe."}
		"presentear":
			var it2: Dictionary = s.items().get(arg, {})
			if it2.is_empty() or str(it2.get("portador_inst", "")) != me:
				return {"ok": false, "resposta": "Você não tem isso."}
			vars.x = sw.items.item_name(arg)
			if re >= 75.0:
				out.resultado = "nao"
			else:
				out.resultado = "sim"
				for q in sw.d.promessas:
					if str(q.estado) == "aberta" and str(q.de) == me and str(q.get("item", "")) == arg:
						q.tive = true
				it2.portador_inst = other
				it2.regiao = str(s.instances()[other].get("regiao", ""))
				it2.erase("dentro")
				SocialWeb.carry_state(it2)
				if sw.d.get("itens", {}).has(arg):
					sw.d.itens[arg].portador = other
					sw.d.itens[arg].desde = sw._dia
				sw._apply_event("presente", me, other, 2.0 if SocialWeb.notable_item(it2) else 1.0)
				sw.remember(other, me, "presenteou", "")
				out.item = arg
				out.efeito = "%s ficou com %s." % [sw.nome(other), vars.x]
				check_promises()
		"grupo":
			var act := arg.get_slice("|", 0)
			var gid := arg.get_slice("|", 1)
			var grp := sw.groups
			match act:
				"entrar":
					var g := grp.get_group(gid)
					if g.is_empty() or not (g.membros as Dictionary).has(other) or not grp.of(me).is_empty():
						return {"ok": false, "resposta": "Não há esse grupo para entrar."}
					vars.x = "entrar para %s" % str(g.nome)
					var lead := str(g.lider)
					var trust := co if lead == other else maxf(co, sw.value(lead, me, "confianca"))
					if trust >= 40.0 and re < 30.0 and grp.fits(me, str(g.tipo), lead) and grp.join(gid, me):
						out.resultado = "sim"
						out.efeito = "Você agora é de %s (%s). Objetivo do grupo: %s." % [str(g.nome), str(g.rotulo), str(g.objetivo_texto)]
					else:
						out.resultado = "nao"
						out.efeito = "Falta confiança (%d de 40)." % int(trust) if trust < 40.0 else ("Há mágoa no caminho." if re >= 30.0 else "Você não é o tipo de gente que %s aceita (ou o grupo está cheio)." % str(g.nome))
				"fundar":
					if not SocialGroups.types().has(gid) or not grp.of(me).is_empty() or not grp.of(other).is_empty():
						return {"ok": false, "resposta": "Não dá para fundar isso agora."}
					vars.x = "fundar %s" % str(SocialGroups.types()[gid].rotulo)
					if co >= 45.0 and af >= 30.0 and re < 30.0 and grp.fits(other, gid, me):
						var ng := grp.found(gid, me, rid, {"membros": [other], "origem": "voce"})
						if ng.is_empty():
							return {"ok": false, "resposta": "Não deu para fundar."}
						out.resultado = "sim"
						out.grupo = str(ng.id)
						out.efeito = "Vocês fundaram %s (%s). Você lidera. Objetivo: %s." % [str(ng.nome), str(ng.rotulo), str(ng.objetivo_texto)]
					else:
						out.resultado = "nao"
						out.efeito = "Falta confiança (%d de 45) ou afeto (%d de 30)." % [int(co), int(af)] if co < 45.0 or af < 30.0 else "Esta pessoa não serve para esse tipo de grupo."
				"chamar":
					var g2 := grp.get_group(gid)
					if g2.is_empty() or str(g2.lider) != me or not grp.of(other).is_empty():
						return {"ok": false, "resposta": "Não dá para chamar."}
					vars.x = "você em %s" % str(g2.nome)
					if co >= 40.0 and re < 30.0 and grp.fits(other, str(g2.tipo), me) and grp.join(gid, other):
						out.resultado = "sim"
						out.efeito = "%s entrou para %s." % [sw.nome(other), str(g2.nome)]
					else:
						out.resultado = "nao"
						out.efeito = "Falta confiança (%d de 40)." % int(co) if co < 40.0 else "Não é o tipo de gente que o grupo aceita (ou o grupo está cheio)."
				"trair":
					var g3 := grp.get_group(gid)
					if g3.is_empty() or not (g3.membros as Dictionary).has(me):
						return {"ok": false, "resposta": "Você não é desse grupo."}
					vars.x = "o que %s esconde" % str(g3.nome)
					var sc := grp.leak(g3, me, other)
					if sc.is_empty():
						return {"ok": false, "resposta": "Não há mais segredo para contar."}
					sw.chron("traicao", grp._line("traiu", {"a": sw.nome(me), "g": str(g3.nome), "b": sw.nome(other)}, gid + me + other), [me, other, str(g3.lider)], rid, {"grupo": gid})
					grp.leave(gid, me, "traiu")
					sw.deed(me, "traiu", {"b": str(g3.nome)})
					var og := grp.of(other)
					if not og.is_empty() and grp.are_rivals(str(og.id), gid):
						sw.change(other, me, {"confianca": 15.0, "admiracao": 8.0})
					out.resultado = "trai"
					out.efeito = "O segredo de %s vazou (virou rumor e fio). Você está fora do grupo e os membros não vão perdoar." % str(g3.nome)
				_:
					return {"ok": false, "resposta": "?"}
		"trair":
			for p2 in sw.d.promessas:
				if str(p2.id) == arg and str(p2.de) == me and str(p2.estado) == "aberta":
					_close(p2, false, "você desfez a promessa")
					out.resultado = "medo" if fear >= 50.0 else "raiva"
					out.efeito = "Promessa quebrada: conta como traição. %s não vai esquecer." % sw.nome(other)
			if str(out.resultado).is_empty():
				return {"ok": false, "resposta": "Não há promessa para quebrar."}
		_:
			return {"ok": false, "resposta": "?"}
	out.fala = _line("falas", opt, "", key, vars)
	out.resposta = _line("respostas", opt, str(out.resultado), key, vars).strip_edges()
	return out
