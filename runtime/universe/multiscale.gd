class_name Multiscale
extends RefCounted
## Simulação em várias escalas (Anexo VI §201; UV 3). Cada instância do universo está em UM nível:
##   0 — física local (de corpo inteiro no SimWorld, perto de você);
##   1 — região próxima (até alguns km): só dados, mas vista de longe e com a viagem andando;
##   2 — distante: a vida avança em blocos de dias pela DistantSim, uma região por vez.
## Acima dos indivíduos: 3 — população agregada de cada lugar (comida, segurança, humor; a cada 6 h
## do universo) e 4 — indicadores do mundo (a cada dia). Nada roda a cada quadro sem precisar:
## intervalos configuráveis (regra "escalas") e processamento por relevância. Uma fonte de verdade:
## o registro da instância no universo; quem está num nível não é processado em outro.

const PADRAO := {"nivel1_m": 5000.0, "nivel2_checar_s": 4.0, "nivel3_h": 6.0, "nivel4_h": 24.0}
const HORA := 3600.0
const DIA := 86400.0

var session: UniverseSession
var cfg := PADRAO.duplicate()
var levels := {}                 # instância -> 0 | 1 | 2 (transitório: recalculado)
var stats := {"nivel0": 0, "nivel1": 0, "nivel2": 0, "regioes_simuladas": 0}
var _t2 := 0.0
var _rng := RandomNumberGenerator.new()


func _init(s: UniverseSession) -> void:
	session = s
	cfg.merge(s.universe_def().get("regras", {}).get("escalas", {}), true)
	_rng.seed = hash(s.universe_id)
	ensure_population(s)


## Em que nível cada instância está agora (relevância pela distância até quem joga).
func classify(focus_dir: PackedFloat64Array, bodies: Dictionary, live: Dictionary) -> Dictionary:
	levels.clear()
	var n := [0, 0, 0]
	var R := session.planet.planet.spec.radius() if session.planet != null else 1.0
	for iid in session.instances():
		var rec: Dictionary = session.instances()[iid]
		var lvl := 2
		if str(iid) == session.player_iid() or bodies.has(iid) or live.has(str(rec.get("regiao", ""))):
			lvl = 0                      # você mesmo já está de corpo inteiro (nada de marcador "de longe" em cima de você)
		elif str(rec.get("estado", "ativo")) == "morto":
			lvl = 2
		elif not focus_dir.is_empty():
			var d := session.planet_dir(str(iid))
			if not d.is_empty() and PlanetMath.angle(d, focus_dir) * R <= float(cfg.nivel1_m):
				lvl = 1
		levels[iid] = lvl
		n[lvl] += 1
	stats.nivel0 = n[0]
	stats.nivel1 = n[1]
	stats.nivel2 = n[2]
	return levels


func level_of(iid: String) -> int:
	return int(levels.get(iid, 2))


## Um passo enquanto se joga. Nível 2: no máximo uma região por verificação, só se já passou um
## dia inteiro para ela e se ninguém dela está de corpo inteiro. Níveis 3 e 4 seguem o relógio do
## universo. Devolve o que aconteceu (para a interface).
func tick(dt: float, focus_dir: PackedFloat64Array, bodies: Dictionary, live: Dictionary) -> Array:
	var out := []
	classify(focus_dir, bodies, live)
	_t2 += dt
	if _t2 >= float(cfg.nivel2_checar_s):
		_t2 = 0.0
		var rid := _pending_region(live)
		if not rid.is_empty():
			var sim := DistantSim.new(session, _rng.randi())
			sim.run_region(rid, session.now())
			stats.regioes_simuladas = int(stats.regioes_simuladas) + 1
			out.append({"tipo": "regiao_avancou", "regiao": rid})
	out.append_array(advance_aggregates(session, live))
	return out


## A região distante que mais tempo está sem viver (pelo menos um dia), fora das de corpo inteiro.
func _pending_region(live: Dictionary) -> String:
	var best := ""
	var oldest := INF
	for r in session.regions():
		var rid := str(r.id)
		if live.has(rid):
			continue
		for iid in session.instances_in(rid):
			if level_of(iid) == 0:
				continue
			var t := float(session.instances()[iid].get("sim_ate", session.now()))
			if session.now() - t >= DIA and t < oldest:
				oldest = t
				best = rid
	return best


# ------------------------------------------------------------------ nível 3: população agregada

## Estado agregado de cada região: começa do lugar (população, tipo) e fica no estado do universo.
static func ensure_population(s: UniverseSession) -> Dictionary:
	if not s.state.data.has("populacao"):
		s.state.data.populacao = {}
	var pop: Dictionary = s.state.data.populacao
	for r in s.regions():
		var rid := str(r.id)
		if pop.has(rid):
			continue
		var pl := s.region_planet(rid)
		if pl.is_empty():
			pl = s.region_place(rid)
		var n := int(pl.get("populacao", 0))
		if n <= 0:
			n = {"cidade": 4000, "ruinas": 60, "geleira": 120, "bosque": 300, "deserto": 200}.get(str(r.get("bioma", "")), 250)
		pop[rid] = {"populacao": n, "comida": 1.0, "seguranca": 1.0, "humor": 0.7, "desde": s.now(), "estado": "tranquila"}
	return pop


## Avança a população e os indicadores até agora (passos de `nivel3_h`, no máximo um ano por vez).
static func advance_aggregates(s: UniverseSession, live: Dictionary = {}) -> Array:
	var out := []
	var pop := ensure_population(s)
	var step := float(s.universe_def().get("regras", {}).get("escalas", {}).get("nivel3_h", PADRAO.nivel3_h)) * HORA
	for rid in pop:
		var p: Dictionary = pop[rid]
		var since := float(p.get("desde", s.now()))
		var steps := mini(int(floor((s.now() - since) / step)), int(365.0 * DIA / step))
		if steps <= 0:
			continue
		var before := str(p.get("estado", "tranquila"))
		for k in steps:
			_population_step(s, str(rid), p, step / DIA)
		p.desde = since + steps * step if s.now() - since < 365.0 * DIA else s.now()
		if str(p.estado) != before:
			var nome := str(s.region(str(rid)).get("nome", rid))
			s.state.add_chronicle({"dia": s.day(), "tipo": "populacao", "texto": "%s: %s → %s" % [nome, before, p.estado]})
			out.append({"tipo": "populacao", "regiao": rid, "antes": before, "agora": p.estado})
	out.append_array(advance_states(s))
	out.append_array(s.war_raids())                  # CN-09: exércitos atacam as muralhas do criador
	out.append_array(advance_orgs(s))
	out.append_array(s.social().advance(s.now(), live))
	var fios := s.threads()               # fios: o que ficou em aberto, o que se resolveu (GP-08) — uma vez por dia
	if int(fios.d.get("dia", -1)) != s.day():
		fios.d.dia = s.day()
		fios.refresh()
	var ind: Dictionary = s.state.data.get("indicadores", {})
	if s.now() - float(ind.get("em", -1e18)) >= DIA:
		s.state.data.indicadores = indicators(s)
	return out


## Os Estados tocados (onde há regiões do universo e onde você passou) andam até agora; o que
## acontece (leis, eleições, guerras, quedas de regime) vai para a crônica.
static func advance_states(s: UniverseSession) -> Array:
	var out := []
	if s.civs == null:
		return out
	var touched := {}
	for r in s.regions():
		var pl := s.region_planet(str(r.id))
		if not pl.is_empty():
			touched[s.civs.id_at(PlanetMath.of(pl.dir))] = true
	for pid in s.state.data.get("estados", {}):
		touched[pid] = true
	for pid in touched:
		for ev in s.civs.advance(s.state.data, str(pid), s.now()):
			s.state.add_chronicle({"dia": s.day(), "tipo": "estado", "subtipo": str(ev.get("tipo", "")), "estado": str(ev.get("estado", pid)), "texto": str(ev.texto)})
			out.append(ev)
	return out


## As organizações andam até agora (surgem, recrutam, racham, somem); o que acontece vai para a crônica.
static func advance_orgs(s: UniverseSession) -> Array:
	var out := s.organizations().advance(s.state.data, s.now(), s.org_people())
	for ev in out:
		s.state.add_chronicle({"dia": s.day(), "tipo": "organizacao", "texto": str(ev.texto)})
	return out


## O Estado do lugar da região (vazio se não há planeta ou ainda não foi tocado).
static func state_of_region(s: UniverseSession, rid: String) -> Dictionary:
	if s.civs == null:
		return {}
	var pl := s.region_planet(rid)
	if pl.is_empty():
		return {}
	return s.state.data.get("estados", {}).get(s.civs.id_at(PlanetMath.of(pl.dir)), {})


## Um passo da população de um lugar (dias = fração do dia do passo).
static func _population_step(s: UniverseSession, rid: String, p: Dictionary, days: float) -> void:
	var sieged := under_blockade(s, rid)
	# Comida: produz e consome; sitiada, só o que planta dentro (metade) e nada chega de fora.
	# A economia do Estado pesa (guerra, infraestrutura destruída, racionamento).
	var est := state_of_region(s, rid)
	var prod := (1.0 if not sieged else 0.45) * (clampf(0.55 + 0.45 * float(est.get("economia", 1.0)), 0.5, 1.15) if not est.is_empty() else 1.0)
	var consume := 1.0
	p.comida = clampf(float(p.comida) + (prod - consume) * 0.12 * days + (0.04 * days if not sieged else 0.0), 0.0, 1.0)
	# Segurança volta devagar (uma semana para sair do susto); cerco mantém baixa.
	var target_safe := 0.35 if sieged else 1.0
	p.seguranca = clampf(float(p.seguranca) + (target_safe - float(p.seguranca)) * minf(0.15 * days, 1.0), 0.0, 1.0)
	var mood_target := 0.15 + 0.45 * float(p.comida) + 0.4 * float(p.seguranca)
	p.humor = clampf(float(p.humor) + (mood_target - float(p.humor)) * minf(0.3 * days, 1.0), 0.0, 1.0)
	# População muda devagar: fome e medo fazem gente partir; fartura atrai (até ~1% ao mês).
	var growth := (float(p.comida) - 0.5) * 0.0004 + (float(p.seguranca) - 0.6) * 0.0003
	p.populacao = maxi(0, int(round(float(p.populacao) * (1.0 + growth * days))))
	p.sitiada = sieged
	p.estado = describe(p)


static func describe(p: Dictionary) -> String:
	if int(p.get("populacao", 0)) <= 0:
		return "abandonada"
	if bool(p.get("sitiada", false)):
		return "sitiada" if float(p.comida) > 0.25 else "sitiada e com fome"
	if float(p.comida) < 0.3:
		return "com fome"
	if float(p.seguranca) < 0.45:
		return "assustada"
	if float(p.humor) > 0.75:
		return "próspera"
	return "tranquila"


## Uma área bloqueada cobre o lugar da região?
static func under_blockade(s: UniverseSession, rid: String) -> bool:
	if s.planet == null:
		return false
	var pl := s.region_planet(rid)
	if pl.is_empty():
		return false
	var d := PlanetMath.of(pl.dir)
	var R := s.planet.planet.spec.radius()
	for bl in s.blockades():
		if PlanetMath.angle(d, PlanetMath.of(bl.centro)) * R < float(bl.raio_m) + float(pl.get("raio", 100.0)):
			return true
	return false


## Violência perto de um lugar (explosões, quedas em luta) assusta a população.
static func note_violence(s: UniverseSession, rid: String, amount: float) -> void:
	var pop := ensure_population(s)
	if not pop.has(rid):
		return
	var p: Dictionary = pop[rid]
	p.seguranca = clampf(float(p.seguranca) - amount, 0.0, 1.0)
	var before := str(p.get("estado", ""))
	p.estado = describe(p)
	if before != str(p.estado):
		s.state.add_chronicle({"dia": s.day(), "tipo": "populacao", "texto": "%s: %s → %s" % [s.region(rid).get("nome", rid), before, p.estado]})


# ------------------------------------------------------------------ nível 4: o mundo

static func indicators(s: UniverseSession) -> Dictionary:
	var pop := ensure_population(s)
	var total := 0
	var mood := 0.0
	var crisis := 0
	for rid in pop:
		total += int(pop[rid].populacao)
		mood += float(pop[rid].humor) * int(pop[rid].populacao)
		if str(pop[rid].estado) in ["com fome", "assustada", "sitiada", "sitiada e com fome", "abandonada"]:
			crisis += 1
	var stuck := 0
	for iid in s.instances():
		if s.instances()[iid].has("parado"):
			stuck += 1
	return {"em": s.now(), "dia": s.day(), "personagens": s.instances().size(), "viajando": s.travelers().size(), "parados": stuck,
		"bloqueios": s.blockades().size() if s.planet != null else 0, "populacao": total,
		"humor_medio": mood / maxf(float(total), 1.0), "regioes_em_crise": crisis}
