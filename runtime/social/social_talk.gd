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
	if leader == who or not sw.can_fight(who) or not leader_of(who).is_empty():
		return {"ok": false}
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
	(sw.d.seguidores[leader] as Dictionary).erase(who)
	if (sw.d.seguidores[leader] as Dictionary).is_empty():
		sw.d.seguidores.erase(leader)
	var rid := _rid(who)
	var had_oath := oath_of(who) == leader
	if had_oath:
		sw.d.juramentos.erase(who)
	if how == "dispensado":
		return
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


## `de` promete algo a `para`. tipos: proteger | trazer_item (item) | vingar (alvo) | voltar.
func promise(de: String, para: String, tipo: String, alvo: String = "", item: String = "", dias: int = -1) -> Dictionary:
	var spec: Dictionary = promise_kinds().get(tipo, {})
	if spec.is_empty() or de == para:
		return {}
	var n := dias if dias > 0 else int(spec.get("dias", 30))
	var x := sw.nome(alvo) if not alvo.is_empty() else (sw.items.item_name(item) if not item.is_empty() else "")
	var txt := sw._fill(str(spec.get("texto", tipo)), {"tu": sw.nome(para), "x": x, "dias": n})
	var p := {"id": "prom_%d_%d" % [sw._dia, (sw.d.promessas as Array).size()], "de": de, "para": para, "tipo": tipo, "alvo": alvo, "item": item,
		"dia": sw._dia, "prazo": sw._dia + n, "estado": "aberta", "texto": txt,
		"derrotas0": int(sw.d.ultimos.get("derrotas|" + alvo + "|" + de, 0))}
	(sw.d.promessas as Array).append(p)
	sw._apply_event("prometer", de, para)
	sw.remember(para, de, "prometeu", alvo)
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
		sw._apply_event("cumprir_promessa", de, para)
		sw.remember(para, de, "cumpriu", "")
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
func check_promises() -> void:
	for p in sw.d.promessas:
		if str(p.estado) != "aberta":
			continue
		var de := str(p.de)
		var para := str(p.para)
		var alive_to := sw._alive_set.has(para)
		var alive_from := sw._alive_set.has(de)
		match str(p.tipo):
			"trazer_item":
				if str(sw.s.items().get(str(p.item), {}).get("portador_inst", "")) == para:
					_close(p, true)
					continue
			"vingar":
				if int(sw.d.ultimos.get("derrotas|" + str(p.alvo) + "|" + de, 0)) > int(p.get("derrotas0", 0)) or (not sw._alive_set.has(str(p.alvo)) and str(sw.s.instances().get(str(p.alvo), {}).get("morte", {}).get("por", "")) == de):
					_close(p, true)
					continue
			"voltar":
				# Voltar é voltar: vale a conversa de pelo menos 3 dias depois.
				if int(sw.d.ultimos.get("conversa|" + de + "|" + para, -1)) >= int(p.dia) + 3:
					_close(p, true)
					continue
			"proteger":
				if not alive_to:
					_close(p, false, "quem seria protegido morreu")
					continue
				if sw._dia >= int(p.prazo):
					_close(p, true)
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
			# Quem segue por medo vai embora quando o medo passa; quem segue por vontade, quando a mágoa cresce.
			if by_fear and float(v[SocialWeb.ME]) < 30.0:
				leave(leader, who, "abandono", " — o medo passou")
			elif float(v[SocialWeb.RE]) >= 55.0 or loyal < 55.0:
				# Ambicioso que perde a confiança trai antes de ir embora, se tiver o que ganhar.
				if float(t.amb) >= 0.65 and sw._gain(who, leader) != "" and leader != me and sw.rng.randf() < 0.5:
					sw._betray(who, leader)
					leave(leader, who, "traicao", " e o traiu")
				else:
					leave(leader, who, "abandono", " — já não confiava nele")
			elif leader != me and bool(sw._phys.get(leader, false)) and bool(sw._phys.get(who, false)) and str(sw._region_of.get(who, "")) != str(sw._region_of.get(leader, "")) and not str(sw._region_of.get(leader, "")).is_empty():
				sw._relocate(who, str(sw._region_of[leader]), str(sw._region_of.get(who, "")))
		if sw.d.seguidores.has(l) and (sw.d.seguidores[l] as Dictionary).is_empty():
			sw.d.seguidores.erase(l)


# ================================================================== conversa (VS-10, VS-11)

## O que dá para dizer a `other` agora: [{id, rotulo, escolhas: [{id, rotulo}], motivo (se não dá)}].
func options(me: String, other: String) -> Array:
	var out := []
	var labels: Dictionary = cfg.get("opcoes", {})
	var s := sw.s
	var known: Array = []
	for b in sw.d.sent.get(other, {}):
		if s.instances().has(str(b)) and str(b) != me:
			known.append({"id": str(b), "rotulo": sw.nome(str(b))})
	for b in sw.relatives(other):
		if s.instances().has(str(b)) and str(b) != me and not known.any(func(k: Dictionary) -> bool: return str(k.id) == str(b)):
			known.append({"id": str(b), "rotulo": sw.nome(str(b))})
	known.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.rotulo) < str(b.rotulo))
	out.append({"id": "perguntar_pessoa", "rotulo": str(labels.get("perguntar_pessoa", "")), "escolhas": known.slice(0, 12)})
	var arts := []
	for uid in s.items():
		if SocialWeb.notable_item(s.items()[uid]) and str(s.items()[uid].get("portador_inst", "")) != me:
			arts.append({"id": str(uid), "rotulo": sw.items.item_name(str(uid))})
	if not arts.is_empty():
		out.append({"id": "perguntar_item", "rotulo": str(labels.get("perguntar_item", "")), "escolhas": arts.slice(0, 8)})
	out.append({"id": "pedir_ajuda", "rotulo": str(labels.get("pedir_ajuda", "")), "escolhas": []})
	var proms := []
	for k in promise_kinds():
		var spec: Dictionary = promise_kinds()[k]
		if str(k) == "trazer_item":
			for a in arts.slice(0, 5):
				proms.append({"id": "trazer_item|" + str(a.id), "rotulo": "%s: %s" % [str(spec.rotulo), str(a.rotulo)]})
		elif str(k) == "vingar":
			for b in sw.d.sent.get(other, {}):
				if s.instances().has(str(b)) and str(b) != me and sw.value(other, str(b), "ressentimento") >= 35.0 and sw._alive_set.has(str(b)):
					proms.append({"id": "vingar|" + str(b), "rotulo": "%s: %s" % [str(spec.rotulo), sw.nome(str(b))]})
		else:
			proms.append({"id": str(k), "rotulo": str(spec.rotulo)})
	out.append({"id": "prometer", "rotulo": str(labels.get("prometer", "")), "escolhas": proms})
	out.append({"id": "elogiar", "rotulo": str(labels.get("elogiar", "")), "escolhas": []})
	out.append({"id": "ameacar", "rotulo": str(labels.get("ameacar", "")), "escolhas": []})
	if sw.romance_ok(me, other):
		out.append({"id": "cortejar", "rotulo": str(labels.get("cortejar", "")), "escolhas": []})
	if leader_of(other) == me:
		out.append({"id": "dispensar", "rotulo": str(labels.get("dispensar", "")), "escolhas": []})
	elif sw.can_fight(other):
		out.append({"id": "recrutar", "rotulo": str(labels.get("recrutar", "")), "escolhas": []})
	var tell := []
	for r in sw.rumors_known(me).slice(0, 6):
		if not (r.conhecem as Dictionary).has(other):
			tell.append({"id": "rumor|" + str(r.id), "rotulo": str(sw.rumor_version(r, me).texto)})
	for sc in sw.d.segredos:
		if (sc.conhecem as Dictionary).has(me) and not (sc.conhecem as Dictionary).has(other) and not bool(sc.get("revelado", false)):
			tell.append({"id": "segredo|" + str(sc.id), "rotulo": "segredo: " + str(sc.texto)})
	if not tell.is_empty():
		out.append({"id": "contar", "rotulo": str(labels.get("contar", "")), "escolhas": tell})
	var gifts := []
	for uid in s.items():
		if str(s.items()[uid].get("portador_inst", "")) == me:
			gifts.append({"id": str(uid), "rotulo": sw.items.item_name(str(uid))})
	if not gifts.is_empty():
		out.append({"id": "presentear", "rotulo": str(labels.get("presentear", "")), "escolhas": gifts.slice(0, 8)})
	var mine := promises(me).filter(func(p: Dictionary) -> bool: return str(p.de) == me and str(p.para) == other)
	if not mine.is_empty():
		out.append({"id": "trair", "rotulo": str(labels.get("trair", "")), "escolhas": mine.map(func(p: Dictionary) -> Dictionary: return {"id": str(p.id), "rotulo": "quebrar: " + str(p.texto)})})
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
	var talked_before: bool = sw.d.ultimos.has("conversa|" + me + "|" + other)
	sw.d.ultimos["conversa|" + me + "|" + other] = sw._dia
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
						var ftxt := sw._fill(str(cfg.get("fatos", {}).get(fato, "")), {"alvo": sw.nome(str(ms[i][3])) if not str(ms[i][3]).is_empty() else "alguém"})
						if not ftxt.is_empty():
							mem = "%s %s (%s, dia %d)" % [sw.nome(arg), ftxt, str(cfg.get("fonte", {}).get(SocialWeb.memory_source(ms[i]), "")), int(ms[i][0])]
							break
				if tie.is_empty() and mem.is_empty():
					out.resultado = "nada"
				else:
					out.resultado = "fala"
					vars.sente = "%s %s" % [str(cfg.get("sente", {}).get(tie, tie)), sw.nome(arg)] if not tie.is_empty() else str(cfg.get("sente", {}).get("", ""))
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
					vars.sabe = ("%s está com %s, em %s." % [vars.x, sw.nome(holder), sw.place_name(irid)]) if not holder.is_empty() else "%s está largado em %s." % [vars.x, sw.place_name(irid)]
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
			var p := promise(me, other, kind, tgt if kind == "vingar" else "", tgt if kind == "trazer_item" else "")
			if p.is_empty():
				return {"ok": false, "resposta": "Essa promessa não existe."}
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
				sw._court(me, other, rid)
				if sw.bond(me, other) == "namoro" and before != "namoro":
					out.resultado = "sim"
					out.efeito = "Vocês estão namorando."
				elif (sw.d.segredos as Array).size() > secrets0:
					out.resultado = "segredo"
					out.efeito = "Um caso às escondidas: é um segredo que alguém pode descobrir."
				else:
					out.resultado = "nao"
					out.efeito = "%s recusou." % sw.nome(other)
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
					out.efeito = "%s agora segue você e luta ao seu lado%s. Continua com a vida dela: pode ir embora ou trair." % [sw.nome(other), " — por medo" if coerced else (", e jurou lealdade" if bool(r.get("juramento", false)) else "")]
				else:
					out.resultado = "nao"
					if re >= 30.0:
						out.efeito = "Tem mágoa de você (%d): primeiro é preciso fazer as pazes." % int(re)
					elif co < 45.0:
						out.efeito = "Falta confiança (%d de 45). Promessa cumprida e presente ajudam." % int(co)
					elif af < 40.0 and ad < 45.0:
						out.efeito = "Falta afeto (%d de 40) ou admiração (%d de 45)." % [int(af), int(ad)]
					else:
						out.efeito = "É ambiciosa demais para seguir quem não admira muito (admiração %d de 60)." % int(ad)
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
						out.efeito = "O segredo agora é dela também."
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
