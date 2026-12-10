class_name Civilizations
extends RefCounted
## Estados do planeta (anexo II §52–55; Projeto Júpiter, etapa 5 — primeira parte). Cada Estado
## ocupa um nó grosso da quadtree do planeta (~100 km de lado): a base (nome, modelo de governo,
## ideologia, capital, líder, ministros, população estimada) é gerada pela seed e nunca gravada;
## o que muda (tesouro, economia, segurança, estabilidade, leis, líder, relações, guerras) só
## existe para os Estados "tocados" — onde há regiões do universo, onde você esteve e os vizinhos
## deles — e anda em passos de uma semana, iguais em um passo grande ou em vários.
##
## O governo tem objetivos e reage (§53): insegurança → toque de recolher ou lei marcial; fome →
## racionamento; destruição → fundo de reconstrução; incidentes com super-humanos → registro
## obrigatório ou liga oficial, conforme a ideologia; tesouro no vermelho → imposto. Sucessão pelas
## regras do modelo (eleição, herança, conselho, conquista…); crise longa derruba o regime.
## Os modelos, leis e cargos vêm de `content/procgen/governos.json` (dados, editáveis).

const DELTA_NIVEL := 5              # Estado = nó 5 níveis acima das células de lugar (32×32 células)
const AMOSTRA := 12                  # 12×12 células amostradas por Estado (a capital é a maior delas)
const SEMANA := 7.0 * 86400.0
const FORMAS := {"democracia": "Estado Livre de %s", "republica": "República de %s", "monarquia": "Reino de %s",
	"monarquia_constitucional": "Reino Constitucional de %s", "imperio": "Império de %s", "ditadura": "Estado de %s",
	"governo_militar": "Protetorado Militar de %s", "teocracia": "Teocracia de %s", "oligarquia": "Liga das Casas de %s",
	"federacao": "Federação de %s", "confederacao": "Confederação de %s", "conselho_anciaos": "Terras de %s",
	"governo_corporativo": "Corporação de %s", "sociedade_tribal": "Clãs de %s", "governo_ia": "Administração de %s",
	"entidade_sobrenatural": "Domínio de %s", "anarquia": "Comunas de %s"}
const POSTURAS := {"proteger": "protege os super-humanos", "registrar": "exige registro dos super-humanos", "recrutar": "recruta super-humanos", "temer": "teme os super-humanos"}

var terrain: PlanetTerrain
var places: PlanetPlaces
var lib: ProcLibrary
var _bases: Dictionary = {}


func _init(t: PlanetTerrain, p: PlanetPlaces, p_lib: ProcLibrary = null) -> void:
	terrain = t
	places = p
	lib = p_lib if p_lib != null else ProcLibrary.shared()


func level() -> int:
	return maxi(places.level - DELTA_NIVEL, 2)


func id_at(d: PackedFloat64Array) -> String:
	var nd := PlanetQuadtree.node_at(d, level())
	return "est_%d" % PlanetQuadtree.key(int(nd.face), int(nd.nivel), int(nd.x), int(nd.y))


func at(d: PackedFloat64Array) -> Dictionary:
	return base(id_at(d))


# ------------------------------------------------------------------ base (gerada)

## O Estado como nasce (determinístico). Vazio = só mar/gelo, ninguém governa.
func base(pid: String) -> Dictionary:
	if _bases.has(pid):
		return _bases[pid]
	var out := {}
	var nd := PlanetQuadtree.unkey(int(pid.substr(4)))
	var rng := ProcRng.new(terrain.seed_value).sub("estado:" + pid)
	var span := 1 << DELTA_NIVEL
	var sampled := []
	for a in AMOSTRA:
		for b in AMOSTRA:
			var ox := int((a + 0.5) * span / AMOSTRA)
			var oy := int((b + 0.5) * span / AMOSTRA)
			var cell := PlanetQuadtree.node(int(nd.face), int(nd.nivel) + DELTA_NIVEL, int(nd.x) * span + ox, int(nd.y) * span + oy)
			var pl := places.in_cell(cell)
			if not pl.is_empty():
				sampled.append(pl)
	if sampled.is_empty():
		_bases[pid] = out
		return out
	var cap: Dictionary = sampled[0]
	var pop := 0
	for pl in sampled:
		pop += int(pl.populacao)
		if int(pl.populacao) > int(cap.populacao):
			cap = pl
	pop = int(pop * float(span * span) / float(AMOSTRA * AMOSTRA))
	var models: Dictionary = lib.section("governos")
	var w := {}
	for k in models:
		var m: Dictionary = models[k]
		if pop < int(m.get("porte_min", 0)) or (m.has("porte_max") and pop > int(m.porte_max)):
			continue
		w[k] = float(m.get("peso", 1.0))
	var model := str(rng.weighted(w)) if not w.is_empty() else "republica"
	var md: Dictionary = models.get(model, {})
	var cult := str(cap.get("cultura", ""))
	var nm := lib.name_for(rng.sub("nome"), cult)
	var lib_ := float(md.get("liberdade", 0.5)) + rng.range_f(-0.1, 0.1)
	var aut := float(md.get("autoridade", 0.5)) + rng.range_f(-0.1, 0.1)
	var post_w := {"proteger": 0.5 + lib_, "registrar": 0.3 + aut * 0.8, "recrutar": 0.2 + float(md.get("militarismo", 0.4)), "temer": 0.3 + (1.0 - lib_) * 0.4}
	var cargos := {}
	var cr := rng.sub("cargos")
	for c in lib.data.get("cargos", []):
		cargos[str(c)] = lib.name_for(cr, cult) + " " + lib.name_for(cr, cult)
	out = {"id": pid, "nome": str(FORMAS.get(model, "Estado de %s")) % nm, "nome_curto": nm, "modelo": model, "rotulo_modelo": str(md.get("rotulo", model)),
		"cultura": cult, "capital": str(cap.id), "capital_nome": str(cap.nome), "populacao": pop, "lugares_amostrados": sampled.size(),
		"ideologia": {"liberdade": clampf(lib_, 0.0, 1.0), "autoridade": clampf(aut, 0.0, 1.0), "militarismo": clampf(float(md.get("militarismo", 0.4)) + rng.range_f(-0.1, 0.1), 0.0, 1.0),
			"abertura": rng.range_f(0.2, 0.9), "postura_super": str(rng.weighted(post_w))},
		"lider": {"nome": lib.name_for(rng.sub("lider"), cult) + " " + lib.name_for(rng.sub("lider2"), cult), "titulo": str(md.get("lider", "líder"))},
		"conselho": str(md.get("conselho", "conselho")), "cargos": cargos,
		"corrupcao": clampf(float(md.get("corrupcao", 0.3)) + rng.range_f(-0.08, 0.08), 0.0, 1.0), "capacidade": clampf(float(md.get("capacidade", 0.5)) + rng.range_f(-0.08, 0.08), 0.05, 1.0)}
	_bases[pid] = out
	return out


## Os 4 Estados vizinhos (nós ao lado no mesmo nível).
func neighbors(pid: String) -> Array:
	var nd := PlanetQuadtree.unkey(int(pid.substr(4)))
	var out := []
	for k in 4:
		var nb := PlanetQuadtree.neighbor(nd, k)
		out.append("est_%d" % PlanetQuadtree.key(int(nb.face), int(nb.nivel), int(nb.x), int(nb.y)))
	return out


# ------------------------------------------------------------------ estado (o que muda)

## Garante o estado vivo do Estado (e dos vizinhos, para a diplomacia). `data` = estado do
## universo (UniverseState.data); `now` = relógio do universo.
func touch(data: Dictionary, pid: String, now: float) -> Dictionary:
	if not data.has("estados"):
		data.estados = {}
	var all: Dictionary = data.estados
	var b := base(pid)
	if b.is_empty():
		return {}
	if not all.has(pid):
		var md: Dictionary = lib.section("governos").get(str(b.modelo), {})
		var term := float(md.get("mandato_anos", 0)) * 365.0 * 86400.0
		all[pid] = {"desde": now, "semana": 0, "modelo": str(b.modelo), "lider": (b.lider as Dictionary).duplicate(), "mandato_ate": now + term if term > 0.0 else -1.0,
			"tesouro": 0.3, "economia": 1.0, "seguranca": 0.8, "infraestrutura": 0.9, "comida": 0.9, "estabilidade": 0.7, "popularidade": 0.55,
			"legitimidade": 0.7, "leis": [], "relacoes": {}, "guerras": {}, "incidentes": {"destruicao": 0.0, "violencia": 0.0, "super": 0.0}, "crise_semanas": 0}
	var st: Dictionary = all[pid]
	for nb in neighbors(pid):
		if base(nb).is_empty():
			continue
		if not (st.relacoes as Dictionary).has(nb):
			st.relacoes[nb] = _baseline(b, base(nb))
	return st


func _baseline(a: Dictionary, b: Dictionary) -> float:
	var ia: Dictionary = a.ideologia
	var ib: Dictionary = b.ideologia
	var sim := 1.0 - (absf(float(ia.liberdade) - float(ib.liberdade)) + absf(float(ia.autoridade) - float(ib.autoridade))) * 0.5
	return clampf(sim * 50.0 - 10.0 + (float(ia.abertura) + float(ib.abertura)) * 10.0 - (float(ia.militarismo) + float(ib.militarismo)) * 15.0, -100.0, 100.0)


## Um acontecimento no território: "destruicao" (prédios caídos), "violencia", "super" (feito de
## super-humano). Mexe na segurança e na infraestrutura agora; o governo reage no próximo passo.
func incident(data: Dictionary, pid: String, kind: String, magnitude: float, now: float) -> void:
	var st := touch(data, pid, now)
	if st.is_empty():
		return
	st.incidentes[kind] = float(st.incidentes.get(kind, 0.0)) + magnitude
	match kind:
		"destruicao":
			st.infraestrutura = clampf(float(st.infraestrutura) - magnitude * 0.01, 0.0, 1.0)
			st.seguranca = clampf(float(st.seguranca) - magnitude * 0.01, 0.0, 1.0)
		"violencia":
			st.seguranca = clampf(float(st.seguranca) - magnitude * 0.05, 0.0, 1.0)
		"super":
			st.seguranca = clampf(float(st.seguranca) - magnitude * 0.02, 0.0, 1.0)


## Anda o Estado até `now` em semanas inteiras (no máximo 10 anos por vez). Devolve os
## acontecimentos ({tipo, texto}) para a crônica.
func advance(data: Dictionary, pid: String, now: float) -> Array:
	var st := touch(data, pid, now)
	if st.is_empty():
		return []
	var out := []
	var weeks := mini(int(floor((now - float(st.desde)) / SEMANA)), 520)
	for k in weeks:
		_week(data, pid, st, out)
		st.desde = float(st.desde) + SEMANA
	return out


func _law(st: Dictionary, law: String, on: bool, b: Dictionary, why: String, out: Array) -> void:
	var leis: Array = st.leis
	var has := law in leis
	if on == has:
		return
	var rot := str(lib.section("leis_governo").get(law, {}).get("rotulo", law))
	if on:
		leis.append(law)
		out.append({"tipo": "lei", "estado": b.id, "texto": "%s: o governo decretou %s (%s)" % [b.nome, rot, why]})
	else:
		leis.erase(law)
		out.append({"tipo": "lei", "estado": b.id, "texto": "%s: %s revogado (%s)" % [b.nome, rot, why]})


func _week(data: Dictionary, pid: String, st: Dictionary, out: Array) -> void:
	var b := base(pid)
	var ide: Dictionary = b.ideologia
	var rng := ProcRng.new(terrain.seed_value).sub("semana:%s:%d" % [pid, int(st.semana)])
	st.semana = int(st.semana) + 1
	var laws: Dictionary = lib.section("leis_governo")
	var eff := {"seguranca": 0.0, "humor": 0.0, "economia": 0.0, "custo": 0.0, "comida": 0.0, "receita": 0.0, "infraestrutura": 0.0}
	for l in st.leis:
		var ld: Dictionary = laws.get(str(l), {})
		for k in eff:
			eff[k] = float(eff[k]) + float(ld.get(k, 0.0))
	var at_war := not (st.guerras as Dictionary).is_empty()
	# Economia, receita e despesa (frações do produto; o tesouro em "anos de receita").
	var target_eco := 1.0 + 0.15 * float(ide.abertura) + 0.1 * float(b.capacidade) - 0.2 * float(b.corrupcao) - (0.25 if at_war else 0.0) \
		- 0.25 * (1.0 - float(st.infraestrutura)) - 0.2 * maxf(0.6 - float(st.seguranca), 0.0) + float(eff.economia)
	st.economia = clampf(lerpf(float(st.economia), target_eco, 0.08) + rng.range_f(-0.01, 0.01), 0.2, 1.8)
	var income := float(st.economia) * (0.16 + 0.1 * float(ide.autoridade)) * (1.0 - float(b.corrupcao) * 0.4) * (1.0 + float(eff.receita))
	var spend := 0.14 + (0.08 if at_war else 0.0) + float(eff.custo) + 0.04 * float(ide.militarismo)
	st.tesouro = clampf(float(st.tesouro) + (income - spend) / 52.0, -3.0, 6.0)
	# Segurança e infraestrutura voltam devagar; leis ajudam; incidentes da semana pesam.
	var inc: Dictionary = st.incidentes
	st.seguranca = clampf(lerpf(float(st.seguranca), 0.8 + float(eff.seguranca), 0.12) - (0.03 if at_war else 0.0), 0.0, 1.0)
	st.infraestrutura = clampf(float(st.infraestrutura) + 0.004 + float(eff.infraestrutura) * 0.05 * (1.0 if float(st.tesouro) > -1.0 else 0.3), 0.0, 1.0)
	st.comida = clampf(lerpf(float(st.comida), 0.55 + 0.35 * float(st.economia) * 0.8 + float(eff.comida) - (0.15 if at_war else 0.0), 0.15), 0.0, 1.0)
	var pop_target := 0.5 + 0.3 * (float(st.economia) - 1.0) + 0.3 * (float(st.seguranca) - 0.6) + 0.15 * (float(st.comida) - 0.6) + float(eff.humor) - 0.1 * float(b.corrupcao)
	st.popularidade = clampf(lerpf(float(st.popularidade), pop_target, 0.1), 0.0, 1.0)
	st.estabilidade = clampf(lerpf(float(st.estabilidade), 0.2 + 0.3 * float(st.popularidade) + 0.2 * float(st.seguranca) + 0.15 * float(st.legitimidade)
		+ (0.1 if float(st.tesouro) > 0.0 else -0.1) - (0.15 if at_war else 0.0) + 0.1 * float(ide.autoridade), 0.1), 0.0, 1.0)
	# Inteligência do governo (§53): objetivos e reações.
	var can_force := float(ide.autoridade) >= 0.65
	_law(st, "lei_marcial", float(st.seguranca) < 0.3 and can_force, b, "segurança em colapso", out)
	_law(st, "toque_recolher", float(st.seguranca) < 0.5 and not ("lei_marcial" in st.leis) or (float(st.seguranca) < 0.62 and "toque_recolher" in st.leis), b, "insegurança" if float(st.seguranca) < 0.5 else "a cidade se acalmou", out)
	if float(st.seguranca) > 0.7 and "lei_marcial" in st.leis:
		_law(st, "lei_marcial", false, b, "ordem restabelecida", out)
	_law(st, "racionamento", float(st.comida) < 0.35 or ("racionamento" in st.leis and float(st.comida) < 0.5), b, "falta comida" if float(st.comida) < 0.35 else "a comida voltou", out)
	var destroyed := float(inc.get("destruicao", 0.0))
	_law(st, "reconstrucao", destroyed >= 2.0 or ("reconstrucao" in st.leis and float(st.infraestrutura) < 0.97), b, "prédios destruídos" if destroyed >= 2.0 else "reconstrução concluída", out)
	if float(inc.get("super", 0.0)) >= 2.0 or destroyed >= 4.0:
		match str(ide.postura_super):
			"registrar", "temer":
				_law(st, "registro_super", true, b, "incidentes com super-humanos", out)
			"proteger", "recrutar":
				_law(st, "liga_oficial", true, b, "incidentes com super-humanos", out)
	_law(st, "imposto_guerra", at_war and float(st.tesouro) < 0.0 or ("imposto_guerra" in st.leis and at_war), b, "guerra" if at_war else "fim da guerra", out)
	_law(st, "abertura_comercial", float(ide.abertura) > 0.7 and float(st.economia) < 0.85 and not at_war, b, "economia fraca", out)
	st.incidentes = {"destruicao": maxf(destroyed * 0.5 - 0.5, 0.0), "violencia": maxf(float(inc.get("violencia", 0.0)) * 0.5 - 0.2, 0.0), "super": maxf(float(inc.get("super", 0.0)) * 0.6 - 0.3, 0.0)}
	_succession(data, pid, st, b, rng, out)
	_diplomacy(data, pid, st, b, rng, out)


func _succession(data: Dictionary, pid: String, st: Dictionary, b: Dictionary, rng: ProcRng, out: Array) -> void:
	var md: Dictionary = lib.section("governos").get(str(st.modelo), {})
	var now := float(st.desde) + SEMANA
	var cult := str(b.cultura)
	# Crise longa derruba o regime (golpe ou revolução): o modelo pode mudar.
	if float(st.estabilidade) < 0.18:
		st.crise_semanas = int(st.crise_semanas) + 1
	else:
		st.crise_semanas = 0
	if int(st.crise_semanas) >= 10:
		var before := str(st.modelo)
		var nxt := "governo_militar" if float(b.ideologia.militarismo) > 0.5 else ("democracia" if float(b.ideologia.liberdade) > 0.5 else "ditadura")
		if nxt == before:
			nxt = "republica" if before != "republica" else "conselho_anciaos"
		var nmd: Dictionary = lib.section("governos").get(nxt, {})
		st.modelo = nxt
		st.lider = {"nome": lib.name_for(rng.sub("novo"), cult) + " " + lib.name_for(rng.sub("novo2"), cult), "titulo": str(nmd.get("lider", "líder"))}
		st.legitimidade = 0.35
		st.estabilidade = 0.45
		st.crise_semanas = 0
		st.mandato_ate = now + float(nmd.get("mandato_anos", 0)) * 365.0 * 86400.0 if int(nmd.get("mandato_anos", 0)) > 0 else -1.0
		out.append({"tipo": "regime", "estado": b.id, "texto": "%s: crise derrubou o regime (%s → %s); %s %s assume" % [b.nome, before, str(nmd.get("rotulo", nxt)), st.lider.titulo, st.lider.nome]})
		return
	match str(md.get("sucessao", "")):
		"eleicao", "conselho":
			if float(st.mandato_ate) > 0.0 and now >= float(st.mandato_ate):
				var keep := float(st.popularidade) >= 0.5 and rng.chance(0.7)
				if not keep:
					st.lider = {"nome": lib.name_for(rng.sub("eleito"), cult) + " " + lib.name_for(rng.sub("eleito2"), cult), "titulo": str(md.get("lider", "líder"))}
				st.mandato_ate = now + maxf(float(md.get("mandato_anos", 4)), 1.0) * 365.0 * 86400.0
				st.legitimidade = clampf(float(st.legitimidade) + 0.1, 0.0, 1.0)
				out.append({"tipo": "eleicao", "estado": b.id, "texto": "%s: %s — %s %s %s" % [b.nome, "eleição" if str(md.sucessao) == "eleicao" else "o %s escolheu" % b.conselho,
					st.lider.titulo, st.lider.nome, "reeleito(a)" if keep else "assume"]})
		"hereditaria", "nomeacao", "ritual", "algoritmo", "conquista":
			if rng.chance(1.0 / (52.0 * 25.0)):
				var heir := lib.name_for(rng.sub("herdeiro"), cult) + " " + str(st.lider.nome).get_slice(" ", 1)
				st.lider = {"nome": heir, "titulo": str(md.get("lider", "líder"))}
				out.append({"tipo": "sucessao", "estado": b.id, "texto": "%s: novo(a) %s, %s" % [b.nome, st.lider.titulo, heir]})


func _diplomacy(data: Dictionary, pid: String, st: Dictionary, b: Dictionary, rng: ProcRng, out: Array) -> void:
	var all: Dictionary = data.estados
	for nb in (st.relacoes as Dictionary).keys():
		var other := base(str(nb))
		if other.is_empty():
			continue
		var r := float(st.relacoes[nb])
		var target := _baseline(b, other)
		if (st.guerras as Dictionary).has(nb):
			target -= 40.0
		r = lerpf(r, target, 0.04) + rng.range_f(-1.5, 1.5)
		st.relacoes[nb] = clampf(r, -100.0, 100.0)
		if all.has(nb) and ((all[nb].relacoes as Dictionary).has(pid)):
			all[nb].relacoes[pid] = st.relacoes[nb]          # relação é do par
		var war: Dictionary = st.guerras
		if not war.has(nb) and r < -60.0 and float(b.ideologia.militarismo) > 0.6 and float(st.estabilidade) > 0.4 and rng.chance(0.1):
			war[nb] = {"desde": float(st.desde), "cansaco": 0.0}
			if all.has(nb):
				(all[nb].guerras as Dictionary)[pid] = {"desde": float(st.desde), "cansaco": 0.0}
			out.append({"tipo": "guerra", "estado": b.id, "texto": "%s declarou guerra a %s" % [b.nome, other.nome]})
		elif war.has(nb):
			war[nb].cansaco = float(war[nb].cansaco) + 0.02 + (1.0 - float(st.estabilidade)) * 0.03
			if float(war[nb].cansaco) >= 1.0 and rng.chance(0.25):
				war.erase(nb)
				if all.has(nb):
					(all[nb].guerras as Dictionary).erase(pid)
				st.relacoes[nb] = maxf(float(st.relacoes[nb]), -30.0)
				out.append({"tipo": "paz", "estado": b.id, "texto": "%s e %s assinaram a paz" % [b.nome, other.nome]})


## Texto curto para a interface: quem governa aqui e como está.
func describe(data: Dictionary, pid: String) -> String:
	var b := base(pid)
	if b.is_empty():
		return "terra sem governo"
	var st: Dictionary = data.get("estados", {}).get(pid, {})
	var model := str(st.get("modelo", b.modelo))
	var lid: Dictionary = st.get("lider", b.lider)
	var leis := []
	for l in st.get("leis", []):
		leis.append(str(lib.section("leis_governo").get(str(l), {}).get("rotulo", l)))
	var txt := "%s (%s) — %s %s; capital %s" % [b.nome, str(lib.section("governos").get(model, {}).get("rotulo", model)), lid.titulo, lid.nome, b.capital_nome]
	if not st.is_empty():
		txt += "\nestabilidade %d%% • economia %d%% • segurança %d%% • tesouro %+.2f" % [int(float(st.estabilidade) * 100), int(float(st.economia) * 100), int(float(st.seguranca) * 100), float(st.tesouro)]
		if not leis.is_empty():
			txt += "\nleis: " + ", ".join(leis)
		if not (st.guerras as Dictionary).is_empty():
			txt += "\nem guerra com: " + ", ".join((st.guerras as Dictionary).keys().map(func(k: String) -> String: return str(base(k).get("nome", k))))
	txt += "\n%s" % POSTURAS.get(str(b.ideologia.postura_super), "")
	return txt
