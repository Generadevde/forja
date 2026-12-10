class_name Organizations
extends RefCounted
## Organizações (anexo III §69–72; documento de universos vivos §19). Surgem sozinhas quando há
## motivo — o governo cria a liga oficial que a lei pediu, a defesa civil depois da destruição;
## a insegurança e a corrupção fazem nascer o crime; a crise, os revolucionários; heróis que
## dividem um território ameaçado fundam uma liga; quem gosta de ensinar abre uma academia — e
## também existem as antigas (forças armadas, corporações, institutos, ordens). Cada uma tem
## fundadores, nome, símbolo, sede, liderança, hierarquia, membros (personagens do universo) ou
## efetivo (gente sem ficha), requisitos, filosofia e código, recursos, prestígio, território,
## histórico de missões, aliados e rivais.
##
## A semana de cada uma: recruta (o personagem pode recusar), perde quem discorda ou quer seguir
## sozinho, troca de líder (disputa pode rachar a organização em duas), ganha ou perde recursos,
## age no Estado (crime → violência; revolucionários → instabilidade; defesa civil → reconstrução;
## liga → segurança), cumpre missões contra o crime do território, e some quando fica sem gente,
## sem recursos ou falida. O prestígio vem das ações reais dos membros (`credit`, e os feitos
## no mundo carregado pelo `OrgPresence`).
##
## Tudo em `state.data.organizacoes` (só o que existe ou existiu), determinístico pela semente e
## pela semana. Os tipos, nomes, hierarquias e filosofias vêm de `content/procgen/organizacoes.json`.

const SEMANA := 7.0 * 86400.0
const HIST_MAX := 60
const MAX_MEMBROS := 12

var lib: ProcLibrary
var civs: Civilizations = null           # sem planeta, o território é a região ("reg:<id>")
var seed_value := 0
var territory_names: Dictionary = {}    # "reg:<id>" -> nome da região (sem planeta)


func _init(p_civs: Civilizations = null, p_seed: int = 0, p_lib: ProcLibrary = null) -> void:
	civs = p_civs
	seed_value = p_seed if p_seed != 0 else (p_civs.terrain.seed_value if p_civs != null else 1)
	lib = p_lib if p_lib != null else ProcLibrary.shared()


static func all(data: Dictionary) -> Dictionary:
	if not data.has("organizacoes"):
		data.organizacoes = {}
	return data.organizacoes


func types() -> Dictionary:
	return lib.section("organizacoes")


func type_of(org: Dictionary) -> Dictionary:
	return types().get(str(org.tipo), {})


# ------------------------------------------------------------------ consulta

static func active(org: Dictionary) -> bool:
	return bool(org.get("ativa", true))


## Organizações (ativas) de que alguém faz parte.
static func of_person(data: Dictionary, iid: String) -> Array:
	var out := []
	for oid in all(data):
		var org: Dictionary = all(data)[oid]
		if active(org) and (org.membros as Dictionary).has(iid):
			out.append(org)
	return out


static func in_territory(data: Dictionary, t: String) -> Array:
	var out := []
	for oid in all(data):
		var org: Dictionary = all(data)[oid]
		if active(org) and str(org.territorio) == t:
			out.append(org)
	return out


static func rank_name(org: Dictionary, cargo: int) -> String:
	var h: Array = org.get("hierarquia", ["membro"])
	return str(h[clampi(cargo, 0, h.size() - 1)])


static func member_count(org: Dictionary) -> int:
	var n := 0
	for iid in org.membros:
		if str(org.membros[iid].get("situacao", "ativo")) == "ativo":
			n += 1
	return n


## Nome do território para textos (Estado ou região).
func territory_name(t: String) -> String:
	if civs != null and t.begins_with("est_"):
		return str(civs.base(t).get("nome_curto", t))
	return str(territory_names.get(t, t.trim_prefix("reg:").capitalize()))


# ------------------------------------------------------------------ fundar, entrar, sair

## Funda uma organização. opts: tipo, nome?, territorio, fundadores [iid], lider?, sede {regiao?, lugar?,
## nome?}, motivo, antiga, filosofia?, reserva?, beneficios?, efetivo?, nomes {iid: nome} (para o texto).
func found(data: Dictionary, opts: Dictionary, now: float, rng: ProcRng, out: Array) -> Dictionary:
	var tipo := str(opts.get("tipo", "personalizada"))
	var td: Dictionary = types().get(tipo, types().get("personalizada", {}))
	data.org_seq = int(data.get("org_seq", 0)) + 1
	var oid := "org_%d" % int(data.org_seq)
	var t := str(opts.get("territorio", ""))
	var place := territory_name(t)
	var nome := str(opts.get("nome", ""))
	if nome.is_empty():
		var tpl: Array = td.get("nomes", ["%s"])
		var taken := {}
		for o in all(data).values():
			if str(o.territorio) == t:
				taken[str(o.nome)] = true
		var order := rng.shuffle(tpl.duplicate())
		for tp in order:
			nome = str(tp) % place
			if not taken.has(nome):
				break
		var n := 2
		var root := nome
		while taken.has(nome):
			nome = "%s %s" % [root, ["", "", "II", "III", "IV", "V", "VI", "VII"][mini(n, 7)] if n <= 7 else str(n)]
			n += 1
	var phil := str(opts.get("filosofia", rng.pick(td.get("filosofias", ["independencia"]))))
	var pd: Dictionary = lib.section("filosofias_org").get(phil, {})
	var sym: Dictionary = lib.section("simbolos_org")
	var founders: Array = opts.get("fundadores", [])
	var lider := str(opts.get("lider", founders[0] if not founders.is_empty() else ""))
	var ef: Array = td.get("efetivo", [0, 0])
	var org := {
		"id": oid, "tipo": tipo, "rotulo": str(td.get("rotulo", tipo)), "categoria": str(td.get("categoria", "outra")), "nome": nome,
		"territorio": t, "vinculo": t if str(td.get("vinculo", "")) == "estado" else "", "fundada": now, "antiga": bool(opts.get("antiga", false)),
		"fundadores": founders.duplicate(), "lider": lider, "membros": {}, "hierarquia": (td.get("hierarquia", ["líder", "membro"]) as Array).duplicate(),
		"filosofia": phil, "filosofia_rotulo": str(pd.get("rotulo", phil)), "codigo": (pd.get("codigo", []) as Array).duplicate(),
		"requisitos": (td.get("aceita", {}) as Dictionary).duplicate(true),
		"simbolo": {"forma": str(rng.pick(sym.get("formas", ["estrela"]))), "cor": str(rng.pick(sym.get("cores", ["#c8102e"]))), "fundo": str(rng.pick(sym.get("cores", ["#202428"])))},
		"recursos": float(td.get("recursos", 0.2)), "prestigio": float(td.get("prestigio", 0.4)),
		"efetivo": int(opts.get("efetivo", rng.range_i(int(ef[0]), int(ef[1])) if int(ef[1]) > 0 else 0)),
		"sede": (opts.get("sede", {}) as Dictionary).duplicate(), "relacoes": {}, "historico": [], "missoes": 0, "recusas": {},
		"reserva": (opts.get("reserva", {}) as Dictionary).duplicate(true), "beneficios": (opts.get("beneficios", []) as Array).duplicate(true),
		"ativa": true, "vazia_semanas": 0, "memoria": {},
	}
	if (org.reserva as Dictionary).has("max") and not (org.reserva as Dictionary).has("atual"):
		org.reserva.atual = float(org.reserva.get("inicial", org.reserva.max))
	for i in founders.size():
		var iid := str(founders[i])
		org.membros[iid] = {"cargo": 0 if iid == lider else mini(1, org.hierarquia.size() - 1), "desde": now, "situacao": "ativo"}
	if civs != null and t.begins_with("est_"):
		var st: Dictionary = data.get("estados", {}).get(t, {})
		org.memoria.modelo = str(st.get("modelo", civs.base(t).get("modelo", "")))
	all(data)[oid] = org
	_hist(org, now, "fundada" + (" — " + str(opts.motivo) if opts.has("motivo") else ""))
	if not bool(org.antiga):
		var who := ""
		var names: Dictionary = opts.get("nomes", {})
		if not founders.is_empty():
			who = " por " + ", ".join(founders.map(func(f: Variant) -> String: return str(names.get(str(f), f))))
		out.append({"tipo": "organizacao", "org": oid, "territorio": t, "texto": "%s: fundada %s (%s)%s%s" % [place, nome, org.rotulo, who,
			"" if not opts.has("motivo") else " — " + str(opts.motivo)]})
	return org


func join(data: Dictionary, oid: String, iid: String, now: float, cargo: int = -1) -> bool:
	var org: Dictionary = all(data).get(oid, {})
	if org.is_empty() or not active(org) or (org.membros as Dictionary).has(iid):
		return false
	var c := cargo
	if c < 0:
		c = clampi(int(type_of(org).get("cargo_entrada", org.hierarquia.size() - 1)), 0, org.hierarquia.size() - 1)
	org.membros[iid] = {"cargo": c, "desde": now, "situacao": "ativo"}
	return true


func leave(data: Dictionary, oid: String, iid: String, why: String, now: float, out: Array, nome: String = "") -> void:
	var org: Dictionary = all(data).get(oid, {})
	if org.is_empty() or not (org.membros as Dictionary).has(iid):
		return
	org.membros.erase(iid)
	var who := nome if not nome.is_empty() else iid
	_hist(org, now, "%s saiu (%s)" % [who, why])
	out.append({"tipo": "organizacao", "org": oid, "territorio": str(org.territorio), "texto": "%s deixou %s (%s)" % [who, org.nome, why]})


func dissolve(org: Dictionary, why: String, now: float, out: Array) -> void:
	if not active(org):
		return
	org.ativa = false
	org.dissolvida = now
	org.membros = {}
	_hist(org, now, "dissolvida — " + why)
	out.append({"tipo": "organizacao", "org": str(org.id), "territorio": str(org.territorio), "texto": "%s deixou de existir (%s)" % [org.nome, why]})


static func _hist(org: Dictionary, now: float, txt: String) -> void:
	var h: Array = org.historico
	h.append({"t": now, "texto": txt})
	if h.size() > HIST_MAX:
		h.pop_front()


## Feito de um membro (no mundo, numa viagem, na crônica): o prestígio segue as ações reais.
## kind: "vitoria" (venceu uma ameaça), "protecao" (salvou alguém), "destruicao" (destruiu a cidade),
## "inocente" (feriu/matou inocente), "derrota".
func credit(data: Dictionary, iid: String, kind: String, magnitude: float, now: float, nome: String = "") -> void:
	for org in of_person(data, iid):
		credit_org(org, kind, magnitude, now, nome if not nome.is_empty() else iid)


static func credit_org(org: Dictionary, kind: String, magnitude: float, now: float, who: String) -> void:
	var cat := str(org.categoria)
	var d := 0.0
	match kind:
		"vitoria":
			d = 0.02 * magnitude
		"protecao":
			d = 0.03 * magnitude if cat in ["herois", "protecao", "militar"] else 0.0
		"destruicao":
			d = -0.04 * magnitude if cat in ["herois", "protecao", "militar"] else 0.01 * magnitude
		"inocente":
			d = -0.08 * magnitude if cat != "crime" else 0.01 * magnitude
		"derrota":
			d = -0.015 * magnitude
	if d == 0.0:
		return
	org.prestigio = clampf(float(org.prestigio) + d, 0.0, 1.0)
	_hist(org, now, "%s: %s (prestígio %+.2f)" % [who, {"vitoria": "venceu uma ameaça", "protecao": "protegeu quem precisava", "destruicao": "destruição na cidade",
		"inocente": "feriu um inocente", "derrota": "foi derrotado(a)"}.get(kind, kind), d])


# ------------------------------------------------------------------ o tempo passa

## Anda até `now` em semanas inteiras (no máximo 10 anos). `people`: [{iid, nome, tags, poder,
## territorio, pers, objetivos, vivo}] — os personagens do universo agora. Devolve os acontecimentos.
func advance(data: Dictionary, now: float, people: Array) -> Array:
	var out := []
	if not data.has("org_desde"):
		data.org_desde = now
	if not data.has("org_semana"):
		data.org_semana = 0
	var weeks := mini(int(floor((now - float(data.org_desde)) / SEMANA)), 520)
	for t in data.get("estados", {}):
		_ensure_old(data, str(t), float(data.org_desde))
	var by_iid := {}
	var by_t := {}
	for p in people:
		by_iid[str(p.iid)] = p
		if bool(p.get("vivo", true)):
			if not by_t.has(str(p.territorio)):
				by_t[str(p.territorio)] = []
			by_t[str(p.territorio)].append(p)
	for k in weeks:
		var wk := int(data.org_semana)
		data.org_semana = wk + 1
		var tnow := float(data.org_desde) + SEMANA
		var terr := {}
		for t in by_t:
			terr[t] = true
		for t in data.get("estados", {}):
			terr[t] = true
		var tl := terr.keys()
		tl.sort()
		for t in tl:
			_ensure_old(data, str(t), tnow)
			_emerge(data, str(t), by_t.get(t, []), wk, tnow, out)
		var ids := all(data).keys()
		ids.sort_custom(func(a: String, b: String) -> bool: return int(a.substr(4)) < int(b.substr(4)))
		for oid in ids:
			var org: Dictionary = all(data)[oid]
			if active(org):
				_week(data, org, by_iid, by_t.get(str(org.territorio), []), wk, tnow, out)
		data.org_desde = tnow
	return out


func _state(data: Dictionary, t: String) -> Dictionary:
	return data.get("estados", {}).get(t, {}) if t.begins_with("est_") else {}


func _base(t: String) -> Dictionary:
	return civs.base(t) if civs != null and t.begins_with("est_") else {}


func _count(data: Dictionary, t: String, tipo: String) -> int:
	var n := 0
	for org in in_territory(data, t):
		if str(org.tipo) == tipo:
			n += 1
	return n


func _cat_of_person(data: Dictionary, iid: String, cat: String) -> bool:
	for org in of_person(data, iid):
		if str(org.categoria) == cat:
			return true
	return false


## As antigas do Estado (forças armadas ou milícia, corporações, instituto, ordem, sociedade
## secreta): existem desde antes do universo; não entram na crônica.
func _ensure_old(data: Dictionary, t: String, now: float) -> void:
	var b := _base(t)
	if b.is_empty():
		return
	if not data.has("org_terr"):
		data.org_terr = {}
	if bool(data.org_terr.get(t, false)):
		return
	data.org_terr[t] = true
	var rng := ProcRng.new(seed_value).sub("org_antigas:" + t)
	var sede := {"lugar": str(b.capital), "nome": str(b.capital_nome)}
	var pop := float(b.populacao)
	var mil := float(b.ideologia.militarismo)
	var army := "milicia" if str(b.modelo) in ["anarquia", "sociedade_tribal"] else "exercito"
	var per_k := float(types().get(army, {}).get("efetivo_por_mil", 3.0))
	var o := found(data, {"tipo": army, "territorio": t, "antiga": true, "sede": sede, "efetivo": int(pop / 1000.0 * per_k * (0.5 + mil))}, now, rng.sub("forcas"), [])
	o.memoria.efetivo_alvo = int(o.efetivo)
	var ncorp := clampi(int(log(maxf(pop, 10.0)) / log(10.0)) - 3, 0, 4)
	for k in ncorp:
		found(data, {"tipo": "corporacao", "territorio": t, "antiga": true, "sede": sede}, now, rng.sub("corp%d" % k), [])
	if float(b.capacidade) > 0.55:
		found(data, {"tipo": "instituto", "territorio": t, "antiga": true, "sede": sede}, now, rng.sub("inst"), [])
	if str(b.modelo) in ["teocracia", "entidade_sobrenatural"] or rng.chance(0.3):
		found(data, {"tipo": "ordem_religiosa", "territorio": t, "antiga": true, "sede": sede}, now, rng.sub("fe"), [])
	if float(b.corrupcao) > 0.45 and rng.chance(0.5):
		found(data, {"tipo": "sociedade_secreta", "territorio": t, "antiga": true, "sede": sede}, now, rng.sub("segredo"), [])


## Surgimento (§69–70): cada território olha a semana e decide se nasce alguma organização.
func _emerge(data: Dictionary, t: String, people: Array, wk: int, now: float, out: Array) -> void:
	var rng := ProcRng.new(seed_value).sub("org_surge:%s:%d" % [t, wk])
	var st := _state(data, t)
	var b := _base(t)
	var sede := {"lugar": str(b.get("capital", "")), "nome": str(b.get("capital_nome", ""))} if not b.is_empty() else {}
	if not st.is_empty():
		var leis: Array = st.get("leis", [])
		if "liga_oficial" in leis and _count(data, t, "liga_governamental") == 0:
			found(data, {"tipo": "liga_governamental", "territorio": t, "sede": sede, "motivo": "o governo criou a liga oficial"}, now, rng.sub("liga"), out)
		if "reconstrucao" in leis and _count(data, t, "protecao_civil") == 0:
			found(data, {"tipo": "protecao_civil", "territorio": t, "sede": sede, "motivo": "depois da destruição"}, now, rng.sub("civil"), out)
		if float(st.get("seguranca", 1.0)) < 0.5 and float(b.get("corrupcao", 0.0)) > 0.25 and _count(data, t, "crime") < 2 and rng.chance(0.04):
			found(data, {"tipo": "crime", "territorio": t, "sede": sede, "motivo": "insegurança e corrupção"}, now, rng.sub("crime"), out)
		if float(st.get("estabilidade", 1.0)) < 0.3 and float(st.get("popularidade", 1.0)) < 0.4 and _count(data, t, "revolucionarios") == 0 and rng.chance(0.1):
			found(data, {"tipo": "revolucionarios", "territorio": t, "sede": sede, "motivo": "o povo contra o regime"}, now, rng.sub("rev"), out)
		if float(st.get("economia", 1.0)) > 1.15 and _count(data, t, "corporacao") < 6 and rng.chance(0.015):
			found(data, {"tipo": "corporacao", "territorio": t, "sede": sede, "motivo": "economia em alta"}, now, rng.sub("corp"), out)
	# Heróis num território ameaçado fundam uma liga (§70).
	# (quem é independente demais prefere agir sozinho, anônimo — não funda nada)
	var heroes := people.filter(func(p: Dictionary) -> bool: return ("heroi" in p.tags or "proteger" in p.get("objetivos", [])) and not "vilao" in p.tags \
		and not _cat_of_person(data, str(p.iid), "herois") and float(p.get("pers", {}).get("independencia", 0.4)) <= 0.85)
	var villains := people.filter(func(p: Dictionary) -> bool: return "vilao" in p.tags)
	var threat := not villains.is_empty() or _count(data, t, "crime") > 0
	if not heroes.is_empty():
		# alguém hostil por perto (outra equipe que não é de heróis) também é ameaça
		var hteam := int(heroes[0].get("equipe", 0))
		threat = threat or people.any(func(p: Dictionary) -> bool: return int(p.get("equipe", 0)) != hteam and not "heroi" in p.tags)
	if not st.is_empty():
		var inc: Dictionary = st.get("incidentes", {})
		threat = threat or float(inc.get("super", 0.0)) + float(inc.get("violencia", 0.0)) > 0.3
	if heroes.size() >= 2 and threat and rng.chance(0.3):
		heroes.sort_custom(func(a: Dictionary, c: Dictionary) -> bool: return float(a.poder) > float(c.poder))
		var founders := heroes.slice(0, 4)
		var lead: Dictionary = founders[0]
		for f in founders:
			if float(f.poder) * (0.6 + float(f.get("pers", {}).get("ambicao", 0.5))) > float(lead.poder) * (0.6 + float(lead.get("pers", {}).get("ambicao", 0.5))):
				lead = f
		var names := {}
		for f in founders:
			names[str(f.iid)] = str(f.nome)
		found(data, {"tipo": "liga_herois", "territorio": t, "fundadores": founders.map(func(f: Dictionary) -> String: return str(f.iid)), "lider": str(lead.iid),
			"sede": _person_sede(founders[0], sede), "motivo": "ameaça no território", "nomes": names}, now, rng.sub("herois"), out)
	# Vilões se juntam no crime.
	var free_v := villains.filter(func(p: Dictionary) -> bool: return not _cat_of_person(data, str(p.iid), "crime"))
	if free_v.size() >= 2 and rng.chance(0.2):
		free_v.sort_custom(func(a: Dictionary, c: Dictionary) -> bool: return float(a.poder) > float(c.poder))
		var vf := free_v.slice(0, 3)
		var vn := {}
		for f in vf:
			vn[str(f.iid)] = str(f.nome)
		found(data, {"tipo": "crime", "territorio": t, "fundadores": vf.map(func(f: Dictionary) -> String: return str(f.iid)), "lider": str(vf[0].iid),
			"sede": _person_sede(vf[0], sede), "motivo": "vilões juntaram forças", "nomes": vn}, now, rng.sub("vil"), out)
	# Quem gosta de ensinar abre uma academia quando há gente com poderes por perto.
	var gifted := people.filter(func(p: Dictionary) -> bool: return float(p.get("poderes", 0)) > 0)
	if gifted.size() >= 3 and _count(data, t, "academia_poderes") == 0:
		for p in gifted:
			if float(p.get("pers", {}).get("disposicao_ensinar", 0.0)) >= 0.6 and not _cat_of_person(data, str(p.iid), "conhecimento") and rng.chance(0.06):
				found(data, {"tipo": "academia_poderes", "territorio": t, "fundadores": [str(p.iid)], "lider": str(p.iid), "sede": _person_sede(p, sede),
					"motivo": "%s quer ensinar" % p.nome, "nomes": {str(p.iid): str(p.nome)}}, now, rng.sub("acad"), out)
				break


static func _person_sede(p: Dictionary, fallback: Dictionary) -> Dictionary:
	if str(p.get("regiao", "")) != "":
		return {"regiao": str(p.regiao), "nome": str(p.get("regiao_nome", p.regiao))}
	return fallback


## A semana de uma organização.
func _week(data: Dictionary, org: Dictionary, by_iid: Dictionary, people_t: Array, wk: int, now: float, out: Array) -> void:
	var rng := ProcRng.new(seed_value).sub("org:%s:%d" % [org.id, wk])
	var t := str(org.territorio)
	var st := _state(data, t)
	var td := type_of(org)
	var cat := str(org.categoria)
	var people_kind := str(td.get("membros", "personagens")) == "personagens"
	# Quem sumiu do universo sai; quem passou a contrariar os requisitos ou quer seguir sozinho sai.
	var req: Dictionary = org.get("requisitos", {})
	for iid in (org.membros as Dictionary).keys():
		var p: Dictionary = by_iid.get(iid, {})
		if p.is_empty() or not bool(p.get("vivo", true)):
			org.membros.erase(iid)
			_hist(org, now, "%s não está mais entre nós" % str(p.get("nome", iid)))
			continue
		for tg in req.get("sem_tags", []):
			if str(tg) in p.tags:
				leave(data, str(org.id), str(iid), "não cabe mais no código da organização", now, out, str(p.nome))
				break
		if not (org.membros as Dictionary).has(iid):
			continue
		var indep := float(p.get("pers", {}).get("independencia", 0.4))
		if str(iid) != str(org.lider) and (indep > 0.8 and rng.chance(0.02) or float(org.prestigio) < 0.15 and rng.chance(0.06)):
			leave(data, str(org.id), str(iid), "seguiu sozinho(a)" if indep > 0.8 else "a organização perdeu o prestígio", now, out, str(p.nome))
	# Liderança: sem líder, o mais forte e ambicioso assume; disputa apertada racha.
	if people_kind and not (org.membros as Dictionary).has(str(org.lider)) and member_count(org) > 0:
		_succession(data, org, by_iid, rng, now, out)
	# Promoção por tempo de casa.
	for iid in org.membros:
		var m: Dictionary = org.membros[iid]
		if int(m.cargo) > 1 and now - float(m.desde) > 26.0 * SEMANA and rng.chance(0.02):
			m.cargo = int(m.cargo) - 1
			_hist(org, now, "%s virou %s" % [str(by_iid.get(iid, {}).get("nome", iid)), rank_name(org, int(m.cargo))])
	# Recrutamento (o personagem pode recusar).
	if people_kind and member_count(org) < MAX_MEMBROS and rng.chance(0.35):
		_recruit(data, org, people_t, rng, now, wk, out)
	# Recursos e efeitos no Estado.
	var renda := float(td.get("renda", 0.0))
	match cat:
		"economica":
			renda += (float(st.get("economia", 1.0)) - 1.0) * 0.03
		"crime":
			renda += 0.005 * (1.0 - float(st.get("seguranca", 0.8))) - (0.02 if "lei_marcial" in st.get("leis", []) else 0.0)
		"herois", "protecao", "militar":
			if str(org.vinculo) != "" and not st.is_empty():
				renda += 0.01 if float(st.get("tesouro", 0.0)) > 0.0 else -0.01
	org.recursos = clampf(float(org.recursos) + renda, -1.0, 5.0)
	if not st.is_empty() and civs != null:
		var strength := clampf(float(org.recursos) + 0.15 * member_count(org) + float(org.efetivo) / 2000.0, 0.0, 3.0)
		match str(org.tipo):
			"crime":
				civs.incident(data, t, "violencia", 0.12 * strength, now)
			"revolucionarios":
				st.estabilidade = clampf(float(st.estabilidade) - 0.006 * strength, 0.0, 1.0)
				if str(st.get("modelo", "")) != str(org.memoria.get("modelo", st.get("modelo", ""))):
					dissolve(org, "o regime caiu — o movimento chegou ao poder", now, out)
					return
			"protecao_civil":
				st.infraestrutura = clampf(float(st.infraestrutura) + 0.002, 0.0, 1.0)
			"liga_herois", "liga_governamental":
				st.seguranca = clampf(float(st.seguranca) + 0.003 * mini(member_count(org), 6), 0.0, 1.0)
			"exercito", "milicia":
				var target := int(org.memoria.get("efetivo_alvo", org.efetivo))
				if not (st.get("guerras", {}) as Dictionary).is_empty():
					org.efetivo = int(float(org.efetivo) * 0.99)
				else:
					org.efetivo = mini(target, int(ceil(float(org.efetivo) * 1.005)))
	# Missões contra o crime do território (§70: histórico de missões).
	if cat == "herois" and member_count(org) > 0:
		for foe in in_territory(data, t):
			if str(foe.categoria) == "crime" and rng.chance(0.25):
				_mission(org, foe, by_iid, rng, now, out)
				break
	# Relações: ligas disputam os mesmos heróis; crime é inimigo de quem protege; Estado alinha os seus.
	for other in in_territory(data, t):
		if other == org:
			continue
		var r := float(org.relacoes.get(str(other.id), 0.0))
		var oc := str(other.categoria)
		if cat == "herois" and oc == "crime" or cat == "crime" and oc in ["herois", "militar"]:
			r = -80.0
		elif cat == "herois" and oc == "herois":
			r = clampf(r - 1.0, -60.0, 60.0) if str(org.vinculo) == "" or str(other.vinculo) == "" else clampf(r + 1.0, -60.0, 60.0)
		elif str(org.vinculo) != "" and str(org.vinculo) == str(other.vinculo):
			r = clampf(r + 2.0, -100.0, 60.0)
		elif str(org.tipo) == "revolucionarios" and str(other.vinculo) != "":
			r = -60.0
		org.relacoes[str(other.id)] = r
	# Prestígio volta devagar ao normal do tipo.
	org.prestigio = lerpf(float(org.prestigio), float(td.get("prestigio", 0.4)), 0.01)
	# Fim.
	if people_kind and member_count(org) == 0 and not bool(org.antiga) and str(td.get("vinculo", "")) == "" and str(org.tipo) != "revolucionarios":
		org.vazia_semanas = int(org.vazia_semanas) + 1
		if int(org.vazia_semanas) >= 8:
			dissolve(org, "ficou sem ninguém", now, out)
			return
	else:
		org.vazia_semanas = 0
	if float(org.recursos) <= 0.0 and cat == "crime":
		dissolve(org, "desmantelada", now, out)
	elif cat == "economica" and float(st.get("economia", 1.0)) < 0.7 and rng.chance(0.04):
		dissolve(org, "faliu", now, out)


func _succession(data: Dictionary, org: Dictionary, by_iid: Dictionary, rng: ProcRng, now: float, out: Array) -> void:
	var cands := []
	for iid in org.membros:
		var p: Dictionary = by_iid.get(iid, {})
		if not p.is_empty():
			cands.append(p)
	if cands.is_empty():
		return
	var score := func(p: Dictionary) -> float: return float(p.poder) * (0.6 + float(p.get("pers", {}).get("ambicao", 0.5)))
	cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return score.call(a) > score.call(b))
	var first: Dictionary = cands[0]
	org.lider = str(first.iid)
	org.membros[org.lider].cargo = 0
	_hist(org, now, "%s assumiu a liderança" % first.nome)
	out.append({"tipo": "organizacao", "org": str(org.id), "territorio": str(org.territorio), "texto": "%s assumiu a liderança de %s" % [first.nome, org.nome]})
	# Racha: um segundo ambicioso, quase tão forte, não aceita e leva parte do grupo.
	if cands.size() >= 3:
		var second: Dictionary = cands[1]
		if float(second.get("pers", {}).get("ambicao", 0.5)) > 0.7 and score.call(second) > score.call(first) * 0.85 and rng.chance(0.5):
			var followers := [str(second.iid)]
			for k in range(2, cands.size()):
				if k % 2 == 0:
					followers.append(str(cands[k].iid))
			var names := {}
			for f in followers:
				org.membros.erase(f)
				names[f] = str(by_iid.get(f, {}).get("nome", f))
			var nova := found(data, {"tipo": str(org.tipo), "territorio": str(org.territorio), "fundadores": followers, "lider": str(second.iid),
				"nome": "%s Livre" % str(org.nome), "sede": (org.sede as Dictionary).duplicate(), "motivo": "racha de %s" % org.nome, "nomes": names}, now, rng.sub("racha"), out)
			nova.relacoes[str(org.id)] = -40.0
			org.relacoes[str(nova.id)] = -40.0
			_hist(org, now, "rachou: %s saiu com %d e fundou %s" % [second.nome, followers.size() - 1, nova.nome])


func _recruit(data: Dictionary, org: Dictionary, people_t: Array, rng: ProcRng, now: float, wk: int, out: Array) -> void:
	var req: Dictionary = org.get("requisitos", {})
	var cat := str(org.categoria)
	var best: Dictionary = {}
	for p in people_t:
		var iid := str(p.iid)
		if (org.membros as Dictionary).has(iid) or _cat_of_person(data, iid, cat) or wk - int(org.recusas.get(iid, -999)) < 26:
			continue
		var bad := false
		for tg in req.get("sem_tags", []):
			if str(tg) in p.tags:
				bad = true
		var want_tags: Array = req.get("tags", [])
		var want_goals: Array = req.get("objetivos", [])
		if not want_tags.is_empty() or not want_goals.is_empty():
			var ok := false
			for tg in want_tags:
				ok = ok or str(tg) in p.tags
			for g in want_goals:
				ok = ok or str(g) in p.get("objetivos", [])
			bad = bad or not ok
		if float(p.poder) < float(req.get("poder_min", 0.0)):
			bad = true
		if bad:
			continue
		if best.is_empty() or float(p.poder) > float(best.poder):
			best = p
	if best.is_empty():
		return
	var pers: Dictionary = best.get("pers", {})
	var fit := 0.15 if not (req.get("objetivos", []) as Array).filter(func(g: Variant) -> bool: return str(g) in best.get("objetivos", [])).is_empty() else 0.0
	var p_yes := clampf(0.55 + (float(org.prestigio) - 0.5) * 0.6 - float(pers.get("independencia", 0.4)) * 0.5 + fit, 0.05, 0.95)
	if rng.chance(p_yes):
		join(data, str(org.id), str(best.iid), now)
		_hist(org, now, "%s entrou" % best.nome)
		out.append({"tipo": "organizacao", "org": str(org.id), "territorio": str(org.territorio), "texto": "%s entrou para %s" % [best.nome, org.nome]})
	else:
		org.recusas[str(best.iid)] = wk
		_hist(org, now, "%s recusou o convite" % best.nome)
		out.append({"tipo": "organizacao", "org": str(org.id), "territorio": str(org.territorio), "texto": "%s recusou o convite de %s" % [best.nome, org.nome]})


func _mission(org: Dictionary, foe: Dictionary, by_iid: Dictionary, rng: ProcRng, now: float, out: Array) -> void:
	var h := float(org.prestigio) * 10.0
	for iid in org.membros:
		h += float(by_iid.get(iid, {}).get("poder", 0.0))
	var c := maxf(float(foe.recursos), 0.0) * 60.0 + float(foe.efetivo) * 0.05
	for iid in foe.membros:
		c += float(by_iid.get(iid, {}).get("poder", 0.0))
	var win := rng.chance(h / maxf(h + c, 0.001))
	org.missoes = int(org.missoes) + 1
	if win:
		foe.recursos = float(foe.recursos) - 0.15
		org.prestigio = clampf(float(org.prestigio) + 0.04, 0.0, 1.0)
		_hist(org, now, "missão contra %s: sucesso" % foe.nome)
		_hist(foe, now, "golpe de %s" % org.nome)
		if int(org.missoes) == 1:
			out.append({"tipo": "organizacao", "org": str(org.id), "territorio": str(org.territorio), "texto": "%s: primeira missão — golpe contra %s" % [org.nome, foe.nome]})
		if float(foe.recursos) <= 0.0:
			dissolve(foe, "desmantelada por %s" % org.nome, now, out)
	else:
		org.prestigio = clampf(float(org.prestigio) - 0.03, 0.0, 1.0)
		foe.prestigio = clampf(float(foe.prestigio) + 0.02, 0.0, 1.0)
		_hist(org, now, "missão contra %s: fracasso" % foe.nome)


# ------------------------------------------------------------------ texto

func describe(org: Dictionary, names: Dictionary = {}) -> String:
	var lines := ["%s — %s (%s)" % [org.nome, org.rotulo, territory_name(str(org.territorio))]]
	if not active(org):
		lines.append("dissolvida")
		return "\n".join(lines)
	var lid := str(org.lider)
	if not lid.is_empty() and (org.membros as Dictionary).has(lid):
		lines.append("%s: %s" % [rank_name(org, 0), names.get(lid, lid)])
	var n := member_count(org)
	if n > 0:
		lines.append("%d membro(s)" % n + (": " + ", ".join((org.membros as Dictionary).keys().map(func(k: String) -> String: return "%s (%s)" % [names.get(k, k), rank_name(org, int(org.membros[k].cargo))])) if not names.is_empty() else ""))
	if int(org.efetivo) > 0:
		lines.append("efetivo: %d" % int(org.efetivo))
	lines.append("filosofia: %s • prestígio %d%% • recursos %+.2f" % [org.filosofia_rotulo, int(float(org.prestigio) * 100), float(org.recursos)])
	if int(org.missoes) > 0:
		lines.append("missões: %d" % int(org.missoes))
	var allies := []
	var rivals := []
	for o in org.relacoes:
		if float(org.relacoes[o]) >= 30.0:
			allies.append(o)
		elif float(org.relacoes[o]) <= -30.0:
			rivals.append(o)
	if not allies.is_empty():
		lines.append("aliados: %d • " % allies.size() + "rivais: %d" % rivals.size())
	elif not rivals.is_empty():
		lines.append("rivais: %d" % rivals.size())
	return "\n".join(lines)
