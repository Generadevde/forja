class_name SocialRise
extends RefCounted
## Surgimento de heróis e vilões (Parte 3, item D): gente comum ganha poder sozinha — acidente,
## artefato que carrega há tempo, dom que desperta numa emoção extrema (ódio, luto), treino
## extremo, herança dos pais — pelo gerador de poderes. Herói ou vilão não é sorteio: sai da
## história da pessoa (vingança, ambição, algo sombrio crescendo → vilão; proteger quem ama,
## senso de dever → herói). Nasce com origem GERADO, numa ficha nova (a sua, se havia, não muda),
## e continua no universo com o mesmo corpo, a mesma casa (região) e objetivos novos. Você pode
## promover a autoral, apagar ou proibir o surgimento nas regras do drama.

const POR_DIA := {"acidente": 0.00016, "artefato": 0.03, "dom_odio": 0.0035, "dom_luto": 0.006, "treino": 0.0012, "pacto": 0.004}
const REVER_LADO_DIAS := 30           # de quanto em quanto tempo a vida de quem surgiu é pesada de novo
const MARGEM_VIRADA := 0.35           # quanto um lado tem de passar o outro para a pessoa mudar
const INTERVALO_REGIAO := 240         # dias entre dois surgimentos na mesma região (no "normal"; 600 no "raro")
const IDADE_MIN := 16.0

var sw: SocialWeb
var _gen: HeroSheetGenerator = null


func _init(p_sw: SocialWeb) -> void:
	sw = p_sw
	if not sw.d.has("surgidos"):
		sw.d.surgidos = {}
	if not sw.d.has("heranca"):
		sw.d.heranca = {}


func gen() -> HeroSheetGenerator:
	if _gen == null:
		_gen = HeroSheetGenerator.new(sw.s.registry)
	return _gen


## Sem poder (nem na ficha, nem ganho) e não é herói nem vilão: gente comum.
func commoner(iid: String) -> bool:
	var rec: Dictionary = sw.s.instances().get(iid, {})
	if rec.is_empty() or sw.d.surgidos.has(iid) or iid == sw.s.player_iid():
		return false
	var df: Dictionary = rec.get("def", {})
	var tags: Array = df.get("tags", [])
	if "heroi" in tags or "vilao" in tags or "objeto" in tags:
		return false
	return (df.get("poderes", []) as Array).is_empty() and (rec.get("evolucao", {}).get("poderes_ganhos", []) as Array).is_empty()


## Quanto o surgimento acontece neste universo (SH-04): nunca 0, raro 0,4, normal 1, comum 2,5.
## Universos antigos guardavam sim/não: sim vale "normal", não vale "nunca".
func rate_name() -> String:
	var v: Variant = sw.rule("surgimento")
	if typeof(v) == TYPE_BOOL:
		return "normal" if bool(v) else "nunca"
	var k := str(v)
	return k if (sw.cfg.get("surgimento_regra", {}) as Dictionary).has(k) else "raro"


func rate() -> float:
	return float(sw.cfg.get("surgimento_regra", {}).get(rate_name(), {}).get("fator", 1.0))


func step(n: int) -> void:
	var allowed := rate() > 0.0
	var f := sw.factor() * rate()
	_review_sides()
	for iid in sw._alive.duplicate():
		var k := str(iid)
		if not bool(sw._phys.get(k, false)) or not commoner(k):
			continue
		var age := sw.age(k)
		# Herança: o dom dos pais acorda na adolescência (mesmo com o surgimento proibido? não).
		if sw.d.heranca.has(k) and age >= 14.0:
			if allowed:
				awaken(k, {"origem": "heranca", "poder": str(sw.d.heranca[k])})
				sw.d.heranca.erase(k)        # com o surgimento em "nunca" o dom fica guardado: muda a regra, ele desperta
			continue
		if not allowed or age < IDADE_MIN:
			continue
		var rid := str(sw._region_of.get(k, ""))
		if not region_free(rid):
			continue
		var why := _trigger(k, n, f)
		if not why.is_empty():
			sw.d.ultimos["surge|" + rid] = sw._dia
			awaken(k, why)


## Passou tempo bastante desde o último surgimento neste lugar? (90 dias no normal; mais no raro)
func region_free(rid: String) -> bool:
	var r := rate()
	if r <= 0.0:
		return false
	return sw._dia - int(sw.d.ultimos.get("surge|" + rid, -9999)) >= int(float(INTERVALO_REGIAO) / minf(r, 2.5))


func _p(per_day: float, n: int, f: float) -> float:
	return 1.0 - pow(1.0 - clampf(per_day * f, 0.0, 0.5), float(n))


func _trigger(iid: String, n: int, f: float) -> Dictionary:
	var rng := sw.rng
	# Artefato com poder que carrega há pelo menos 20 dias.
	for uid in sw._held.get(iid, []):
		var it: Dictionary = sw.s.items().get(uid, {})
		if (it.get("def", {}).get("poderes", []) as Array).is_empty():
			continue
		var since := int(sw.d.get("itens", {}).get(uid, {}).get("desde", sw._dia))
		if sw._dia - since >= 20 and rng.randf() < _p(POR_DIA.artefato, n, f):
			return {"origem": "artefato", "item": str(uid)}
	# Dom que desperta numa emoção extrema.
	var hate := ""
	var hv := 0.0
	for b in sw.d.sent.get(iid, {}):
		var r := sw.value(iid, str(b), "ressentimento")
		if r > hv:
			hv = r
			hate = str(b)
	if hv >= 80.0 and rng.randf() < _p(POR_DIA.dom_odio, n, f):
		return {"origem": "dom", "emocao": "odio", "alvo": hate}
	var mem: Array = sw.memories(iid)
	for i in range(mem.size() - 1, maxi(-1, mem.size() - 8), -1):
		var x: Array = mem[i]
		# Luto de verdade: alguém SEU (parente ou muito querido) que morreu mesmo — não o que se ouviu num rumor torto.
		var lost := str(x[3])
		if SocialWeb.memory_fact(x) == "matou" and SocialWeb.memory_source(x) == "viu" and sw._dia - int(x[0]) <= 60 \
				and str(sw.s.instances().get(lost, {}).get("estado", "")) == "morto" and (lost in sw.relatives(iid) or sw.value(iid, lost, "afeto") >= 55.0) \
				and rng.randf() < _p(POR_DIA.dom_luto, n, f):
			return {"origem": "dom", "emocao": "luto", "alvo": str(x[1]), "perdido": lost}
	# Treino extremo: quem treina para ser o melhor, com disciplina.
	var df: Dictionary = sw.s.instances()[iid].get("def", {})
	var disc := float(df.get("vida", {}).get("personalidade", {}).get("disciplina", 0.4))
	if bool(sw.traits(iid).forte) and disc >= 0.6 and rng.randf() < _p(POR_DIA.treino * disc, n, f):
		return {"origem": "treino"}
	# Pacto: quem quer muito (ambição) e não tem como (perdeu, odeia, teme) aceita um preço.
	var t := sw.traits(iid)
	var lost := mem.any(func(x: Array) -> bool: return SocialWeb.memory_fact(x) in ["duelo_perdeu", "humilhou"] and sw._dia - int(x[0]) <= 120)
	if float(t.amb) >= 0.7 and (hv >= 55.0 or lost) and rng.randf() < _p(POR_DIA.pacto * float(t.amb), n, f):
		return {"origem": "pacto", "alvo": hate}
	if rng.randf() < _p(POR_DIA.acidente, n, f):
		return {"origem": "acidente"}
	return {}


## Herói ou vilão pela história da pessoa (e quanto cada lado pesou, para explicar).
func alignment(iid: String, why: Dictionary) -> Dictionary:
	var t := sw.traits(iid)
	var extra: Dictionary = sw.d.tracos.get(iid, {})
	var dark := float(t.amb) * 0.7 + float(extra.get("sombra", 0.0)) * 1.2
	var light := float(t.dev) + 0.15
	var dark_why := ""
	var light_why := ""
	var max_re := 0.0
	var max_re_who := ""
	var max_af := 0.0
	var max_af_who := ""
	for b in sw.d.sent.get(iid, {}):
		var bb := str(b)
		if not sw.s.instances().has(bb):
			continue
		if sw.value(iid, bb, "ressentimento") > max_re:
			max_re = sw.value(iid, bb, "ressentimento")
			max_re_who = bb
		if sw.value(iid, bb, "afeto") > max_af and str(sw.s.instances()[bb].get("estado", "")) != "morto":
			max_af = sw.value(iid, bb, "afeto")
			max_af_who = bb
	dark += max_re / 110.0
	light += max_af / 130.0
	if sw.d.juras.has(iid):
		dark += 0.45
		dark_why = "jurou vingança contra %s" % sw.nome(str(sw.d.juras[iid].alvo))
	elif max_re >= 60.0:
		dark_why = ("não perdoa %s" if sw._alive_set.has(max_re_who) else "nunca perdoou %s, nem depois de morto") % sw.nome(max_re_who)
	elif float(t.amb) >= 0.6:
		dark_why = "sempre quis mais do que tinha"
	# Gratidão: quem foi salvo ou protegido por alguém deve algo ao mundo.
	for m in sw.memories(iid):
		if SocialWeb.memory_fact(m) in ["salvou"] and str(m[3]) == iid:
			light += 0.3
			light_why = "nunca esqueceu que %s lhe salvou a vida" % sw.nome(str(m[1]))
			break
	for fdeed in sw.deeds(iid):
		if str(fdeed.get("tipo", "")) == "salvo" and light_why.is_empty():
			light += 0.3
			light_why = "deve a vida a alguém e quer retribuir"
			break
	if str(why.get("origem", "")) == "pacto":
		dark += 0.5
		dark_why = "aceitou um pacto, e o pacto cobra"
	if str(why.get("emocao", "")) == "odio":
		dark += 0.4
		dark_why = ("não perdoa %s" if sw._alive_set.has(str(why.get("alvo", ""))) else "nunca perdoou %s, nem depois de morto") % sw.nome(str(why.get("alvo", "")))
	if str(why.get("origem", "")) == "artefato":
		var idf: Dictionary = sw.s.items().get(str(why.get("item", "")), {}).get("def", {})
		if "amaldicoado" in idf.get("categorias", []) or "amaldicoado" in idf.get("tags", []):
			dark += 0.7
			dark_why = "%s puxa para o lado sombrio" % str(idf.get("nome", "o artefato"))
	for b in sw.d.protecoes:
		if str(sw.d.protecoes[b].get("por", "")) == iid:
			light += 0.35
			light_why = "protege %s" % sw.nome(str(b))
	if light_why.is_empty() and max_af >= 55.0 and not max_af_who.is_empty():
		light_why = "quer proteger %s" % sw.nome(max_af_who)
	if light_why.is_empty() and float(t.dev) >= 0.4:
		light_why = "sente que deve algo aos outros"
	if str(why.get("emocao", "")) == "luto":
		# Luto pode ir para os dois lados: quem ama muito protege os que ficaram; quem odeia, cobra.
		if max_re >= 70.0:
			dark += 0.3
		else:
			light += 0.3
	var villain := dark > light
	return {"vilao": villain, "motivo": dark_why if villain else light_why, "luz": light, "sombra": dark,
		"alvo_odio": max_re_who, "alvo_afeto": max_af_who}


func _origin_text(iid: String, why: Dictionary, pname: String) -> String:
	var lugar := sw.place_name(str(sw._region_of.get(iid, "")))
	match str(why.origem):
		"acidente":
			return "um acidente em %s despertou um poder: %s" % [lugar, pname]
		"artefato":
			return "depois de semanas carregando %s, o poder passou para o corpo: %s" % [str(sw.s.items().get(str(why.item), {}).get("def", {}).get("nome", "um artefato")), pname]
		"dom":
			if str(why.get("emocao", "")) == "luto":
				return "a dor de perder %s acordou um dom que dormia: %s" % [sw.nome(str(why.get("perdido", ""))), pname]
			return "o ódio por %s acordou um dom que dormia: %s" % [sw.nome(str(why.get("alvo", ""))), pname]
		"treino":
			return "anos de treino até o limite abriram uma porta: %s" % pname
		"heranca":
			return "o dom que veio dos pais despertou: %s" % pname
		"pacto":
			return "sem saída, aceitou um pacto com algo que não se mostra, e recebeu um poder: %s" % pname
		"mao":
			return "um dom despertou sem aviso: %s" % pname
	return pname


## Desperta o poder: ficha nova (GERADO) com o poder gerado, objetivos de herói ou de vilão, mesmo
## corpo, mesmos números de agora; crônica com a origem explicada, feito e rumor.
func awaken(iid: String, why: Dictionary) -> Dictionary:
	var s := sw.s
	var rec: Dictionary = s.instances().get(iid, {})
	if rec.is_empty():
		return {"ok": false, "erro": "não existe"}
	if not commoner(iid) and str(why.get("origem", "")) != "heranca":
		return {"ok": false, "erro": "já tem poder"}
	if sw.age(iid) < (14.0 if str(why.get("origem", "")) == "heranca" else IDADE_MIN):
		return {"ok": false, "erro": "é criança: o poder só desperta a partir dos %d anos" % int(IDADE_MIN)}
	var al := alignment(iid, why)
	var own_cause := false
	if sw._cause.is_empty() and str(why.get("item", "")) != "":
		sw._cause = str(sw.d.get("itens", {}).get(str(why.item), {}).get("mao", ""))
		own_cause = true
	var villain := bool(al.vilao)
	var reg := s.registry
	var power_id := str(why.get("poder", ""))
	var power_name := ""
	var made_power := false
	if power_id.is_empty() or not reg.has(power_id):
		var prng := ProcRng.new(absi(hash(sw.seed_str + "|poder|" + iid)))
		var tema := ""
		if str(why.origem) == "artefato":
			var ipw: Array = s.items().get(str(why.item), {}).get("def", {}).get("poderes", [])
			if not ipw.is_empty():
				tema = str(reg.get_def(str(ipw[0].get("poder", ""))).get("tema", ""))
		if tema.is_empty():
			var temas: Array = gen().lib.section("temas").keys()
			temas.sort()
			tema = str(prng.sub("tema").pick(temas)) if not temas.is_empty() else ""
		var p := gen().powers.generate(prng, {"tema": tema, "escala": "super", "forca_rel": prng.range_f(0.25, 0.45)})
		p.id = ForjaUUID.v4()
		p.origem = "gerado"
		var ptags: Array = p.get("tags", []).duplicate()
		ptags.erase("exemplo")
		for tg in ["gerado", "surgido"]:
			if not tg in ptags:
				ptags.append(tg)
		p.tags = ptags
		var pr := reg.save_def(p)
		if not bool(pr.ok):
			return {"ok": false, "erro": "poder: %s" % pr.get("erro", "")}
		power_id = str(p.id)
		made_power = true
	power_name = str(reg.get_def(power_id).get("nome", "um poder"))
	var old_def: Dictionary = rec.get("def", {})
	var nd: Dictionary = old_def.duplicate(true)
	nd.id = ForjaUUID.v4()
	nd.revision = 1
	nd.origem = "gerado"
	nd.variante_de = str(rec.get("def_id", old_def.get("id", "")))
	var tags: Array = (nd.get("tags", []) as Array).duplicate()
	for tg in ["civil", "exemplo"]:
		tags.erase(tg)
	for tg in ["gerado", "surgido", "vilao" if villain else "heroi"]:
		if not tg in tags:
			tags.append(tg)
	nd.tags = tags
	nd.poderes = [power_id]
	var props: Dictionary = (nd.get("propriedades", {}) as Dictionary).duplicate(true)
	if not props.has("energia_max"):
		props.energia_max = {"base": 140.0}
		props.energia = {"base": 140.0}
	nd.propriedades = props
	var evo: Dictionary = (nd.get("evolucao", {}) as Dictionary).duplicate(true)
	if evo.is_empty():
		evo = {"modalidade": "organica", "propriedades": {"forca": {"curva": {"tipo": "retornos_decrescentes", "maximo": 40, "escala": 900}, "potencial": 60}}}
	var mae: Dictionary = evo.get("maestria", {})
	mae[power_id] = {"aspectos": {"custo": -0.4, "potencia": 1.0, "alcance": 0.5, "intensidade": 0.5}, "max": 100, "por_uso": 0.3,
		"descoberta": {"modo": "aprovacao", "minima": 25, "a_cada": 25}}
	evo.maestria = mae
	nd.evolucao = evo
	var goals: Array = [{"tipo": "dominar_poder", "poder": power_id, "maestria": 60, "prioridade": 0.8}]
	if villain:
		goals.append({"tipo": "ficar_mais_forte", "prioridade": 0.9})
		goals.append({"tipo": "encontrar_artefato", "prioridade": 0.5})
	else:
		goals.append({"tipo": "proteger", "prioridade": 0.9, "quem": str(s.instances().get(str(al.alvo_afeto), {}).get("def_id", ""))})
		goals.append({"tipo": "ficar_mais_forte", "prioridade": 0.6})
	var vida: Dictionary = (nd.get("vida", {}) as Dictionary).duplicate(true)
	vida.objetivos = goals
	nd.vida = vida
	nd.importante = true
	var origin_txt := _origin_text(iid, why, power_name)
	var ident: Dictionary = (nd.get("identidade", {}) as Dictionary).duplicate(true)
	ident.origem = {"acidente": "acidente", "artefato": "artefato", "dom": "dom que despertou", "treino": "treino", "heranca": "herança", "mao": "dom que despertou", "pacto": "pacto"}.get(str(why.origem), str(why.origem))
	ident.surgimento = _cap(origin_txt) + ". " + _destiny(iid, villain, str(al.motivo))
	nd.identidade = ident
	nd.surgido = {"dia": sw._dia, "origem": str(why.origem), "papel": "vilao" if villain else "heroi", "de": str(nd.variante_de), "regiao": str(sw._region_of.get(iid, rec.get("regiao", "")))}
	var er := reg.save_def(nd)
	if not bool(er.ok):
		if made_power:
			reg.delete_def(power_id, true)
		return {"ok": false, "erro": "ficha: %s" % er.get("erro", "")}
	var saved: Dictionary = er.def
	# Mesmos números de agora, mais o que o poder pede (energia): monta a ficha nova e copia.
	var w := SimWorld.new(reg, s.universe_id)
	var fresh := w.spawn(saved, Vector3.ZERO, int(rec.get("equipe", 0)), "ia")
	var fp: Dictionary = fresh.props.to_dict()
	w.dispose()
	var op: Dictionary = rec.get("props", {})
	for k in op.get("base", {}):
		fp.base[k] = op.base[k]
	for k in op.get("defs", {}):
		if not (fp.defs as Dictionary).has(k):
			fp.defs[k] = op.defs[k]
	fp.modificadores = (op.get("modificadores", []) as Array).duplicate(true)
	fp.seq = int(op.get("seq", 0))
	rec.props = fp
	rec.def_id = str(saved.id)
	rec.def = saved
	rec.def_rev = int(saved.get("revision", 1))
	rec.importante = true
	rec.origem = "gerado"
	rec.equipe = 2 if villain else int(rec.get("equipe", 0))
	var entry := {"dia": sw._dia, "papel": "vilao" if villain else "heroi", "origem": str(why.origem), "poder": power_id, "item": str(why.get("item", "")),
		"poder_gerado": made_power, "texto": str(ident.surgimento), "de": str(nd.variante_de), "regiao": str(nd.surgido.regiao)}
	sw.d.surgidos[iid] = entry
	var lugar := sw.place_name(str(nd.surgido.regiao))
	var who := [iid]
	if not str(al.alvo_odio).is_empty() and villain:
		who.append(str(al.alvo_odio))
	sw.chron("surgimento", "%s — %s. %s" % [sw.nome(iid), origin_txt, _destiny(iid, villain, str(al.motivo))], who, str(nd.surgido.regiao),
		{"papel": entry.papel, "origem_poder": str(why.origem), "poder": power_id})
	sw.deed(iid, "ganhou_poder", {"b": power_name, "origem": str(ident.origem)})
	sw.rumor("poder", "%s ganhou poder em %s" % [sw.nome(iid), lugar], [iid], str(nd.surgido.regiao))
	sw._str.erase(iid)
	_power_changes(iid, str(why.origem))
	if villain and not str(al.alvo_odio).is_empty() and not sw.d.juras.has(iid) and sw.can_fight(str(al.alvo_odio)) and sw.can_fight(iid) and sw.value(iid, str(al.alvo_odio), "ressentimento") >= 50.0:
		sw.d.juras[iid] = {"alvo": str(al.alvo_odio), "dia": sw._dia, "motivo": "", "origem": "", "ultima": sw._dia - 100}
	if own_cause:
		sw._cause = ""
	return {"ok": true, "vilao": villain, "poder": power_id, "def": str(saved.id), "texto": str(ident.surgimento)}


## O poder muda quem o recebe (SH-03): conforme a personalidade e a origem, cresce a ambição, o
## medo, o orgulho ou o senso de dever; o pacto (como o artefato amaldiçoado) puxa para a sombra.
## Fica nos traços da pessoa (pesa em `alignment`, nos desejos e nas viradas) e na crônica.
func _power_changes(iid: String, origin: String) -> void:
	var t := sw.traits(iid)
	var caut := float(sw.s.instances()[iid].get("def", {}).get("personalidade", {}).get("cautela", 0.5))
	var dim := "orgulho"
	if origin == "pacto":
		dim = "sombra"
	elif float(t.dev) >= 0.4:
		dim = "dever"
	elif float(t.amb) >= 0.5:
		dim = "ambicao"
	elif caut >= 0.65 or origin == "acidente":
		dim = "medo"
	if not sw.d.tracos.has(iid):
		sw.d.tracos[iid] = {}
	var tr: Dictionary = sw.d.tracos[iid]
	tr[dim] = minf(1.0, float(tr.get(dim, 0.0)) + (0.45 if origin == "pacto" else 0.3))
	var rid := str(sw._region_of.get(iid, ""))
	sw.chron("mudanca", sw.line("mudanca_poder_" + dim, {"a": sw.nome(iid)}, iid + dim + "poder"), [iid], rid, {"traco": dim, "fonte": "poder", "origem_poder": origin})
	sw.deed(iid, "pactuou" if origin == "pacto" else "mudou_" + dim, {"b": "ganhou poder"})


## Herói ou vilão não é para sempre (SH-02): de tempos em tempos a vida de quem surgiu é pesada de
## novo, e quem passou com folga para o outro lado MUDA — com o motivo na crônica.
func _review_sides() -> void:
	for iid in sw.d.surgidos.keys():
		var k := str(iid)
		var e: Dictionary = sw.d.surgidos[iid]
		if not sw._alive_set.has(k) or sw._dia - int(e.get("revisto", e.get("dia", 0))) < REVER_LADO_DIAS:
			continue
		e.revisto = sw._dia
		var al := alignment(k, {"origem": str(e.get("origem", "")), "item": str(e.get("item", ""))})
		var was_villain := str(e.get("papel", "")) == "vilao"
		var gap := float(al.sombra) - float(al.luz)
		if was_villain and gap <= -MARGEM_VIRADA:
			turn(k, false, str(al.motivo))
		elif not was_villain and gap >= MARGEM_VIRADA:
			turn(k, true, str(al.motivo))


## Muda o lado de quem surgiu: etiquetas, objetivos e equipe da ficha, crônica, feito e rumor.
func turn(iid: String, to_villain: bool, why: String) -> bool:
	var rec: Dictionary = sw.s.instances().get(iid, {})
	if rec.is_empty() or not sw.d.surgidos.has(iid):
		return false
	var e: Dictionary = sw.d.surgidos[iid]
	if (str(e.get("papel", "")) == "vilao") == to_villain:
		return false
	e.papel = "vilao" if to_villain else "heroi"
	e.virou_dia = sw._dia
	e.viradas = int(e.get("viradas", 0)) + 1
	# A instância guarda a SUA cópia da ficha: mexer nela não toca a definição da biblioteca (nem na memória).
	var df: Dictionary = (rec.get("def", {}) as Dictionary).duplicate(true)
	var tags: Array = (df.get("tags", []) as Array).duplicate()
	tags.erase("heroi")
	tags.erase("vilao")
	tags.append(str(e.papel))
	df.tags = tags
	var su: Dictionary = (df.get("surgido", {}) as Dictionary).duplicate(true)
	su.papel = str(e.papel)
	df.surgido = su
	rec.def = df
	if sw.s.registry.has(str(rec.get("def_id", ""))) and sw.s.registry.origem_de(str(rec.def_id)) != "autoral":
		var raw := sw.s.registry.get_raw(str(rec.def_id))
		raw.tags = tags
		raw.surgido = su
		var r := sw.s.registry.save_def(raw)
		if bool(r.get("ok", false)):
			rec.def = (r.def as Dictionary).duplicate(true)
			rec.def_rev = int(r.def.get("revision", 1))
	rec.equipe = 2 if to_villain else 0
	var rid := str(sw._region_of.get(iid, rec.get("regiao", "")))
	var motivo := why if not why.is_empty() else ("o poder falou mais alto" if to_villain else "encontrou a quem proteger")
	sw.chron("virada", sw.line("virada_vilao" if to_villain else "virada_heroi", {"a": sw.nome(iid), "lugar": sw.place_name(rid), "motivo": motivo}, iid + str(sw._dia)), [iid], rid,
		{"papel": str(e.papel)})
	sw.deed(iid, "virou_vilao" if to_villain else "virou_heroi")
	sw.rumor("poder", "%s mudou de lado" % sw.nome(iid), [iid], rid)
	if not to_villain:
		sw.plans.drop(iid, "mudou de lado")
	return true


static func _cap(t: String) -> String:
	return t.substr(0, 1).to_upper() + t.substr(1) if not t.is_empty() else t


func _destiny(iid: String, villain: bool, why: String) -> String:
	var fem := str(sw.s.instances().get(iid, {}).get("def", {}).get("identidade", {}).get("genero", "")) == "f"
	var opts := (["Virou %s%%s." % ("vilã" if fem else "vilão"), "Escolheu o lado sombrio%s.", "Daqui em diante, é um perigo%s."] if villain
		else ["Virou %s%%s." % ("heroína" if fem else "herói"), "Escolheu proteger%s.", "Daqui em diante, é uma esperança%s."])
	var i := absi(hash(sw.seed_str + "|destino|" + iid)) % opts.size()
	return str(opts[i]) % ((" — " + why) if not why.is_empty() else "")


# ------------------------------------------------------------------ o criador decide

## Quem surgiu e ainda é GERADO (para o painel).
func list() -> Array:
	var out := []
	for iid in sw.d.surgidos:
		var rec: Dictionary = sw.s.instances().get(iid, {})
		if rec.is_empty():
			continue
		var e: Dictionary = (sw.d.surgidos[iid] as Dictionary).duplicate()
		e.iid = str(iid)
		e.nome = sw.nome(str(iid))
		e.autoral = sw.s.registry.origem_de(str(rec.get("def_id", ""))) == "autoral"
		e.morto = str(rec.get("estado", "")) == "morto"
		out.append(e)
	return out


## Promover a autoral: a ficha passa a ser sua (cânone).
func promote(iid: String) -> Dictionary:
	var rec: Dictionary = sw.s.instances().get(iid, {})
	var did := str(rec.get("def_id", ""))
	if rec.is_empty() or not sw.d.surgidos.has(iid) or not sw.s.registry.has(did):
		return {"ok": false, "erro": "não é um surgido"}
	var raw := sw.s.registry.get_raw(did)
	raw.origem = "autoral"
	var r := sw.s.registry.save_def(raw)
	if bool(r.ok):
		rec.origem = "autoral"
		rec.def = r.def
		rec.def_rev = int(r.def.get("revision", 1))
		var pid := str(sw.d.surgidos[iid].get("poder", ""))
		if bool(sw.d.surgidos[iid].get("poder_gerado", false)) and sw.s.registry.has(pid):
			var praw := sw.s.registry.get_raw(pid)
			praw.origem = "autoral"
			sw.s.registry.save_def(praw)
	return {"ok": bool(r.ok), "erro": str(r.get("erro", ""))}


## Apagar quem surgiu: a pessoa sai do universo, e a ficha e o poder gerados saem da biblioteca
## (só os GERADOS; a ficha de antes, se era sua, fica). Peça confirmação na interface.
func erase(iid: String) -> Dictionary:
	var rec: Dictionary = sw.s.instances().get(iid, {})
	if rec.is_empty() or not sw.d.surgidos.has(iid):
		return {"ok": false, "erro": "não é um surgido"}
	var did := str(rec.get("def_id", ""))
	if sw.s.registry.origem_de(did) == "autoral":
		return {"ok": false, "erro": "já foi promovido a autoral — apague pela biblioteca, se quiser"}
	var e: Dictionary = sw.d.surgidos[iid]
	var rid := str(rec.get("regiao", ""))
	for uid in sw.s.items():
		var it: Dictionary = sw.s.items()[uid]
		if str(it.get("portador_inst", "")) == iid:
			it.erase("portador_inst")
			it.regiao = rid
			it.pos = [0.0, 0.0, 0.0]
			it.estado = "mundo"
			it.mao = ""
	sw.forget_person(iid)
	sw.s.instances().erase(iid)
	if sw.s.registry.has(did):
		sw.s.registry.delete_def(did, true)
	if bool(e.get("poder_gerado", false)) and sw.s.registry.has(str(e.get("poder", ""))):
		sw.s.registry.delete_def(str(e.poder), true)
	sw.d.surgidos.erase(iid)
	return {"ok": true}
