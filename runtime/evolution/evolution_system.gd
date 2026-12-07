class_name EvolutionSystem
extends RefCounted
## Evolução individual (cap. 32, partes III): nada é imposto. Só evolui quem tem "evolucao" na
## definição, e só o que estiver configurado. Crescimento permanente = PROGRESSO acumulado →
## curva → modificador rastreável (fonte "evolucao:<chave>") no PropertySet; maestria de poder =
## multiplicadores dos parâmetros expostos dos grafos. Regras (gatilho → filtro → condição →
## resultados) reutilizam as ações e condições dos acontecimentos. Treino acelerado calcula
## sessões sem obrigar o jogador a repetir ações.
##
## "evolucao": {
##   "modalidade": "hibrida",                       (descritivo: fixa, tradicional, organica…)
##   "propriedades": {"forca": {"curva": {...}, "potencial": 400, "regressao_dia": 0.1, "fixa": false}},
##   "maestria": {"<id do poder>|todos": {"aspectos": {"custo": -0.4, "potencia": 0.5}, "max": 100, "por_uso": 0.5, "curva": {...}}},
##   "afinidades": {"<atividade>": 1.5},
##   "regras": [{"id", "nome", "gatilho", "filtro", "condicao", "resultados": [ações], "intervalo_min", "vezes",
##               "retorno_decrescente", "registrar", "propriedade": {"chave", "acima"} (ao_atingir_propriedade)}]
## }

const TRIGGERS := ["ao_treinar", "ao_usar_poder", "ao_vencer", "ao_perder", "ao_sobreviver", "ao_receber_dano",
	"ao_causar_dano", "ao_golpear", "ao_bloquear", "ao_descansar", "ao_meditar", "ao_estudar", "ao_envelhecer",
	"ao_consumir_item", "ao_adquirir_artefato", "ao_mudar_forma", "ao_atingir_propriedade",
	"ao_concluir_objetivo", "ao_participar_acontecimento"]
const MODALITIES := ["fixa", "tradicional", "organica", "condicional", "adaptativa", "narrativa", "ilimitada", "hibrida"]
## Aspecto de maestria → parâmetros expostos dos grafos que ele multiplica (seção 20).
const ASPECT_PARAMS := {
	"custo": ["custo"],
	"potencia": ["potencia", "dano_por_impacto", "dano_mult", "potencia_explosao", "empurrao", "empurrao_explosao"],
	"alcance": ["alcance", "raio", "distancia"],
	"velocidade": ["velocidade"],
	"duracao": ["duracao", "manter_por_s", "duracao_estado"],
	"quantidade": ["max_ativas"],
	"intensidade": [],
}
const HIST_MAX := 300
const DEFAULT_MASTERY_CURVE := {"tipo": "retornos_decrescentes", "maximo": 1.0, "escala": 35.0}

var w: SimWorld
var rng := RandomNumberGenerator.new()
var _event_seq := 0
var _tracked: Array[EntityState] = []


func _init(world: SimWorld) -> void:
	w = world
	rng.seed = 1337
	w.entity_added.connect(_on_added)
	w.entity_removed.connect(func(e: EntityState) -> void: _tracked.erase(e))
	w.bus.hit_resolved.connect(_on_hit)
	w.bus.defeated.connect(_on_defeated)
	w.bus.struck.connect(_on_struck)


func enabled() -> bool:
	return bool(w.rules.get("evolucao", {}).get("ativa", true))


## As regras de evolução são da identidade (definição original), não da forma atual.
static func spec_of(e: EntityState) -> Dictionary:
	var d: Dictionary = e.base_def if not e.base_def.is_empty() else e.def
	return d.get("evolucao", {})


# ------------------------------------------------------------------ ciclo de vida

func _on_added(e: EntityState) -> void:
	var spec := spec_of(e)
	if spec.is_empty() or e.memory.has("item_uid"):
		return
	if e.evo.is_empty():
		e.evo = {"progresso": {}, "maestria": {}, "regras": {}, "hist": [], "potencial": {}, "poderes_ganhos": [], "poderes_perdidos": [], "aplicacoes": {}, "dentro": {}, "pendentes": {}}
	if not e in _tracked:
		_tracked.append(e)
	_apply_all(e)


## Reaplica crescimento e maestria a partir do estado (depois de criar, carregar ou transformar).
func _apply_all(e: EntityState) -> void:
	for key in e.evo.get("progresso", {}):
		_apply_growth(e, str(key))
	for p in e.powers:
		_apply_mastery(e, p)


func to_dict(e: EntityState) -> Dictionary:
	return e.evo.duplicate(true)


## Carregar instante: estado salvo, poderes ganhos/perdidos, modificadores refeitos SEM duplicar.
func restore(e: EntityState, d: Dictionary) -> void:
	if d.is_empty():
		return
	e.evo = d.duplicate(true)
	for pid in e.evo.get("poderes_perdidos", []):
		_remove_power(e, str(pid), false)
	for pid in e.evo.get("poderes_ganhos", []):
		_add_power(e, str(pid), false)
	for pid in e.evo.get("aplicacoes", {}):
		for app in e.evo.aplicacoes[pid]:
			var p := _power(e, str(pid))
			if p != null and not _has_app(p, str(app.get("id", ""))):
				p.apps.append(app)
	if not e in _tracked:
		_tracked.append(e)
	_apply_all(e)


# ------------------------------------------------------------------ crescimento

func _prop_spec(e: EntityState, key: String) -> Dictionary:
	return spec_of(e).get("propriedades", {}).get(key, {})


func can_grow(e: EntityState, key: String) -> bool:
	var spec := spec_of(e)
	if spec.is_empty() or str(spec.get("modalidade", "hibrida")) == "fixa":
		return false
	var ps := _prop_spec(e, key)
	return not bool(ps.get("fixa", false))


## Base sem a evolução (o "valor inicial").
func initial(e: EntityState, key: String) -> float:
	return float(e.props.get_def(key).get("base", 0.0)) if e.props.has(key) else 0.0


func potential(e: EntityState, key: String) -> float:
	if e.evo.get("potencial", {}).has(key):
		return float(e.evo.potencial[key])
	var ps := _prop_spec(e, key)
	return float(ps.get("potencial", EvolutionCurves.SAFE_MAX))


func gain_of(e: EntityState, key: String) -> float:
	var p := float(e.evo.get("progresso", {}).get(key, 0.0))
	var curve: Dictionary = _prop_spec(e, key).get("curva", {"tipo": "linear", "taxa": 1.0})
	var g := EvolutionCurves.eval(curve, p)
	var cap := potential(e, key) - initial(e, key)
	return minf(g, maxf(0.0, cap))


func _apply_growth(e: EntityState, key: String) -> void:
	if not e.props.has(key):
		e.props.define(key, {"tipo": "float", "base": 0.0, "min": 0.0, "rotulo": key.capitalize()})
	e.props.remove_modifiers_from("evolucao:" + key)
	var g := gain_of(e, key)
	if absf(g) > 0.000001:
		e.props.add_modifier({"chave": key, "op": "somar", "valor": g, "fonte": "evolucao:" + key})


## Soma progresso (ou tira, na regressão). Devolve o ganho real no valor da propriedade.
func grow(e: EntityState, key: String, amount: float, reason: String, record: bool = true) -> float:
	if not enabled() or not can_grow(e, key) or amount == 0.0:
		return 0.0
	if e.evo.is_empty():
		_on_added(e)
	var before := e.props.num(key) if e.props.has(key) else 0.0
	var prog: Dictionary = e.evo.progresso
	prog[key] = clampf(float(prog.get(key, 0.0)) + amount, 0.0, EvolutionCurves.SAFE_MAX)
	_apply_growth(e, key)
	var after := e.props.num(key)
	if record and absf(after - before) > 0.0001:
		_hist(e, {"tipo": "propriedade", "chave": key, "de": snappedf(before, 0.01), "para": snappedf(after, 0.01), "motivo": reason})
	return after - before


func set_potential(e: EntityState, key: String, value: float, reason: String) -> void:
	e.evo.potencial[key] = value
	_apply_growth(e, key)
	_hist(e, {"tipo": "potencial", "chave": key, "para": value, "motivo": reason})


# ------------------------------------------------------------------ maestria

func _mastery_spec(e: EntityState, p: PowerInstance) -> Dictionary:
	var m: Dictionary = spec_of(e).get("maestria", {})
	return m.get(str(p.def.get("id", "")), m.get("todos", {}))


func mastery(e: EntityState, power_id: String) -> float:
	return float(e.evo.get("maestria", {}).get(power_id, 0.0))


func add_mastery(e: EntityState, p: PowerInstance, amount: float, reason: String) -> float:
	if not enabled() or p == null or not p.item_uid.is_empty():
		return 0.0
	var ms := _mastery_spec(e, p)
	if ms.is_empty():
		return 0.0
	var pid := str(p.def.get("id", ""))
	var mx := float(ms.get("max", 100.0))
	var cur := mastery(e, pid)
	# Mais perto do máximo, mais devagar (retorno decrescente natural da maestria).
	var real := clampf(cur + amount * maxf(0.05, 1.0 - cur / mx), 0.0, mx) - cur
	if absf(real) < 0.00001:
		return 0.0
	e.evo.maestria[pid] = cur + real
	_apply_mastery(e, p)
	_maybe_discover(e, p, ms, cur, cur + real)
	var whole_before := floori(cur)
	if floori(cur + real) != whole_before:
		_hist(e, {"tipo": "maestria", "chave": pid, "de": whole_before, "para": floori(cur + real), "motivo": reason})
	return real


## Descoberta de técnicas (seção 21): a cada "a_cada" pontos de maestria (a partir de "minima"),
## uma aplicação nova feita só do que o poder já tem. Automática ou para aprovação do criador.
func _maybe_discover(e: EntityState, p: PowerInstance, ms: Dictionary, before: float, after: float) -> void:
	var dc: Dictionary = ms.get("descoberta", {})
	var mn := float(dc.get("minima", 20.0))
	if dc.is_empty() or after < mn:
		return
	var step := maxf(1.0, float(dc.get("a_cada", 20.0)))
	var k_before := -1 if before < mn else floori((before - mn) / step)
	if floori((after - mn) / step) <= k_before:
		return
	var pid := str(p.def.get("id", ""))
	var pend: Dictionary = e.evo.get("pendentes", {})
	var app := TechniqueDiscovery.propose(p, rng, pend.get(pid, []))
	if app.is_empty():
		return
	if str(dc.get("modo", "aprovacao")) == "automatica":
		unlock_app(e, p, app, "descoberta pelo treino")
	else:
		var lst: Array = pend.get(pid, [])
		lst.append(app)
		pend[pid] = lst
		e.evo.pendentes = pend
		_hist(e, {"tipo": "proposta", "chave": str(app.id), "para": str(app.get("nome", "")), "motivo": "aguardando aprovação"})


## Libera uma aplicação no poder e guarda no estado (sobrevive a salvar e carregar).
func unlock_app(e: EntityState, p: PowerInstance, app: Dictionary, why: String) -> bool:
	if not TechniqueDiscovery.valid(p, app).is_empty() or _has_app(p, str(app.get("id", ""))):
		return false
	p.apps.append(app)
	var pid := str(p.def.get("id", ""))
	var lst: Array = e.evo.get("aplicacoes", {}).get(pid, [])
	lst.append(app)
	e.evo.aplicacoes[pid] = lst
	_hist(e, {"tipo": "aplicacao", "chave": str(app.get("id", "")), "para": str(app.get("nome", "")), "motivo": why})
	w.entity_changed.emit(e)
	return true


func _apply_mastery(e: EntityState, p: PowerInstance) -> void:
	if not p.item_uid.is_empty():
		return
	var ms := _mastery_spec(e, p)
	if ms.is_empty():
		p.mastery_mult = {}
		return
	var pid := str(p.def.get("id", ""))
	var mx := maxf(0.0001, float(ms.get("max", 100.0)))
	var curve: Dictionary = ms.get("curva", DEFAULT_MASTERY_CURVE)
	var top := EvolutionCurves.eval(curve, mx)
	var frac := clampf(EvolutionCurves.eval(curve, mastery(e, pid)) / maxf(0.0001, top), 0.0, 1.0)
	var mult := {}
	for aspect in ms.get("aspectos", {}):
		mult[str(aspect)] = maxf(0.05, 1.0 + float(ms.aspectos[aspect]) * frac)
	p.mastery_mult = mult


## Chamado pelo PowerInstance a cada uso de verbo (jogador e IA, mesma regra).
func power_used(e: EntityState, p: PowerInstance, verb: String) -> void:
	if e == null or e.evo.is_empty() or not enabled():
		return
	var ms := _mastery_spec(e, p)
	if not ms.is_empty():
		add_mastery(e, p, float(ms.get("por_uso", 0.5)), "uso: " + verb)
	notify(e, "ao_usar_poder", {"poder": str(p.def.get("id", "")), "verbo": verb})


# ------------------------------------------------------------------ regras e gatilhos

func notify(e: EntityState, trigger: String, info: Dictionary = {}) -> void:
	if e == null or e.evo.is_empty() or not enabled():
		return
	_event_seq += 1
	var ev_id: int = info.get("evento_id", _event_seq)
	var rules: Array = spec_of(e).get("regras", [])
	for i in rules.size():
		var r: Dictionary = rules[i]
		if str(r.get("gatilho", "")) != trigger:
			continue
		_try_rule(e, r, i, info, ev_id)


func _try_rule(e: EntityState, r: Dictionary, i: int, info: Dictionary, ev_id: int) -> bool:
	var rid := str(r.get("id", str(i)))
	var st: Dictionary = e.evo.regras.get(rid, {"usos": 0, "ultimo": -1.0e9, "eventos": []})
	if (st.eventos as Array).has(ev_id):
		return false                     # o mesmo impacto não conta duas vezes
	if r.has("vezes") and int(r.vezes) > 0 and int(st.usos) >= int(r.vezes):
		return false
	if w.clock.time - float(st.ultimo) < float(r.get("intervalo_min", 0.0)):
		return false
	if not _filter_ok(r.get("filtro", {}), info):
		return false
	var inst := _inst(e, info)
	if r.has("condicao") and not w.events.eval(r.condicao, inst):
		return false
	st.usos = int(st.usos) + 1
	st.ultimo = w.clock.time
	(st.eventos as Array).append(ev_id)
	while (st.eventos as Array).size() > 16:
		(st.eventos as Array).pop_front()
	e.evo.regras[rid] = st
	inst.regra = r
	inst.regra_usos = int(st.usos)
	for a in r.get("resultados", []):
		w.events.act(inst, a)
	if bool(r.get("registrar", false)):
		_hist(e, {"tipo": "regra", "chave": rid, "nome": str(r.get("nome", rid)), "motivo": str(r.get("gatilho", ""))})
	return true


func _filter_ok(f: Dictionary, info: Dictionary) -> bool:
	for k in f:
		var want: Variant = f[k]
		match k:
			"minimo":
				if float(info.get("quantidade", 0.0)) < float(want):
					return false
			"tipo_dano", "poder", "verbo", "atividade", "forma", "categoria", "evento", "desfecho":
				var have := str(info.get(k, ""))
				if typeof(want) == TYPE_ARRAY:
					if not have in want:
						return false
				elif have != str(want):
					return false
			"alvo_tag", "fonte_tag":
				var ent: EntityState = info.get("alvo" if k == "alvo_tag" else "fonte")
				if ent == null or not str(want) in ent.tags:
					return false
	return true


func _inst(e: EntityState, info: Dictionary) -> Dictionary:
	var papeis := {"eu": [e]}
	if info.get("fonte") is EntityState:
		papeis.fonte = [info.fonte]
	if info.get("alvo") is EntityState:
		papeis.alvo = [info.alvo]
	return {"id": "evolucao:%d" % e.uid, "nome": e.nome, "papeis": papeis, "def": {}, "vars": {}, "centro": e.center(),
		"t": w.clock.time, "quantidade": float(info.get("quantidade", 0.0)), "evolucao": true, "tipo_dano": str(info.get("tipo_dano", ""))}


## Retorno decrescente de uma regra: cada uso rende menos (quantidade / (1 + usos × fator)).
func rule_factor(inst: Dictionary) -> float:
	var r: Dictionary = inst.get("regra", {})
	if not bool(r.get("retorno_decrescente", false)):
		return 1.0
	return 1.0 / (1.0 + maxf(0.0, float(inst.get("regra_usos", 1)) - 1.0) * float(r.get("fator_decrescente", 0.15)))


func _on_hit(t: EntityState, amount: float, src: EntityState, tipo: String, cause: String, survived: bool) -> void:
	if amount <= 0.0:
		return
	_event_seq += 1
	var id := _event_seq
	if not t.evo.is_empty():
		notify(t, "ao_receber_dano", {"quantidade": amount, "fonte": src, "tipo_dano": tipo, "causa": cause, "evento_id": id})
		if survived and t.is_active():
			notify(t, "ao_sobreviver", {"quantidade": amount, "fonte": src, "tipo_dano": tipo, "causa": cause, "evento_id": id})
	if src != null and src != t and not src.evo.is_empty():
		notify(src, "ao_causar_dano", {"quantidade": amount, "alvo": t, "tipo_dano": tipo, "causa": cause, "evento_id": id})


func _on_defeated(t: EntityState, src: EntityState) -> void:
	if not t.evo.is_empty():
		notify(t, "ao_perder", {"fonte": src})
	if src != null and src != t and not src.evo.is_empty():
		notify(src, "ao_vencer", {"alvo": t})


func _on_struck(a: EntityState, t: EntityState, force: float) -> void:
	if not a.evo.is_empty():
		notify(a, "ao_golpear", {"alvo": t, "quantidade": force})


## ao_atingir_propriedade: dispara na borda (quando passa a valer).
func tick(_dt: float) -> void:
	if not enabled():
		return
	for e in _tracked:
		for i in spec_of(e).get("regras", []).size():
			var r: Dictionary = spec_of(e).regras[i]
			if str(r.get("gatilho", "")) != "ao_atingir_propriedade":
				continue
			var pc: Dictionary = r.get("propriedade", {})
			var key := str(pc.get("chave", ""))
			if not e.props.has(key):
				continue
			var v := e.props.num(key)
			var now := (not pc.has("acima") or v > float(pc.acima)) and (not pc.has("abaixo") or v < float(pc.abaixo))
			var rid := str(r.get("id", str(i)))
			var was := bool(e.evo.get("dentro", {}).get(rid, false))
			e.evo.dentro[rid] = now
			if now and not was:
				_event_seq += 1
				_try_rule(e, r, i, {"quantidade": v}, _event_seq)


# ------------------------------------------------------------------ treino (seção 19)

func activities() -> Dictionary:
	return w.universe.get("atividades_treino", {})


## Multiplicador do lugar: entidade ou item com "treino": {"atividade", "mult", "raio"} perto.
func place_mult(e: EntityState, activity: String) -> float:
	var best := 1.0
	for o in w.entities:
		var tr: Dictionary = o.def.get("treino", {})
		if tr.is_empty() or str(tr.get("atividade", "")) != activity:
			continue
		if o.position.distance_to(e.position) <= float(tr.get("raio", 4.0)):
			best = maxf(best, float(tr.get("mult", 1.5)))
	return best


## Sessão de treino acelerada: horas simuladas de uma vez (não precisa repetir a ação na mão).
## Devolve {ok, motivo, ganhos: {chave: delta}, maestria: {poder: delta}, fadiga, ferido}.
## quiet: sessões curtas e contínuas (vida própria) não poluem histórico nem registro; quem chama resume.
## days > 1: a mesma sessão repetida em vários dias de uma vez (simulações longas); a fadiga
## é a de um dia só (o descanso do dia a recupera).
func train(e: EntityState, activity_id: String, hours: float, intensity: float = 1.0, quiet: bool = false, days: float = 1.0) -> Dictionary:
	var act: Dictionary = activities().get(activity_id, {})
	var out := {"ok": false, "motivo": "", "ganhos": {}, "maestria": {}, "fadiga": 0.0, "ferido": false, "atividade": activity_id}
	if act.is_empty():
		out.motivo = "atividade '%s' não existe neste universo" % activity_id
		return out
	if not enabled():
		out.motivo = "a evolução está desligada neste universo"
		return out
	if not e.is_active():
		out.motivo = "%s não pode treinar agora" % e.nome
		return out
	if e.evo.is_empty() and not spec_of(e).is_empty():
		_on_added(e)
	hours = clampf(hours, 0.0, 24.0)
	intensity = clampf(intensity, 0.1, 3.0)
	if not e.props.has("fadiga"):
		e.props.define("fadiga", {"tipo": "float", "base": 0.0, "min": 0.0, "max": 100.0, "rotulo": "Fadiga"})
	var fatigue := e.props.num("fadiga")
	var eff := clampf(1.0 - fatigue / 120.0, 0.1, 1.0)
	var aff := float(spec_of(e).get("afinidades", {}).get(activity_id, 1.0))
	var place := place_mult(e, activity_id)
	var diff := maxf(0.1, float(act.get("dificuldade", 1.0)))
	var k := hours * intensity * eff * aff * place / diff * maxf(1.0, days)
	out.ok = true
	if e.evo.is_empty():
		out.motivo = "%s não evolui por treino (sem regras de evolução)" % e.nome
	for key in act.get("alvos", {}):
		if not e.evo.is_empty() and can_grow(e, str(key)):
			var d := grow(e, str(key), float(act.alvos[key]) * k, "treino: " + str(act.get("nome", activity_id)), false)
			if absf(d) > 0.0:
				out.ganhos[key] = d
	if float(act.get("maestria", 0.0)) > 0.0 and not e.evo.is_empty():
		for p in e.powers:
			var d2 := add_mastery(e, p, float(act.maestria) * k, "treino: " + str(act.get("nome", activity_id)))
			if d2 > 0.0:
				out.maestria[str(p.def.get("id", ""))] = d2
	var df := float(act.get("fadiga_por_hora", 10.0)) * hours * intensity
	e.props.set_base("fadiga", clampf(fatigue + df, 0.0, 100.0))
	out.fadiga = e.props.num("fadiga")
	var risk := minf(0.95, float(act.get("risco", 0.0)) * hours * intensity * maxf(1.0, days))
	if risk > 0.0 and rng.randf() < risk:
		out.ferido = true
		w.combat.damage(e, e.props.max_value(w.combat.integrity_key()) * 0.15, null, "treino", "treino:" + activity_id)
	if not e.evo.is_empty() and not quiet:
		var summary := []
		for key in out.ganhos:
			if absf(float(out.ganhos[key])) >= 0.05:
				summary.append("%s %+.1f" % [key, float(out.ganhos[key])])
		for pid in out.maestria:
			if float(out.maestria[pid]) >= 0.05:
				summary.append("maestria %+.1f" % float(out.maestria[pid]))
		_hist(e, {"tipo": "treino", "chave": activity_id, "horas": hours, "resumo": ", ".join(summary)})
	if not e.evo.is_empty():
		notify(e, "ao_treinar", {"atividade": activity_id, "quantidade": hours})
		var extra := str(act.get("gatilho", ""))
		if not extra.is_empty() and extra != "ao_treinar":
			notify(e, extra, {"atividade": activity_id, "quantidade": hours})
	if not quiet:
		w.bus.record("treino", e.nome, "%s treinou %s por %.1f h" % [e.nome, act.get("nome", activity_id), hours], {})
	return out


## Passagem de dias (base da simulação distante): regressão do que não foi usado + rotina.
## rotina: [{"atividade", "horas", "intensidade"}] por dia.
## chunk > 1: agrupa dias iguais (prévia de séculos sem calcular dia a dia).
func advance_days(e: EntityState, days: int, routine: Array = [], chunk: int = 1) -> void:
	var left := days
	while left > 0:
		var n := mini(maxi(1, chunk), left)
		left -= n
		_advance_block(e, n, routine)


func _advance_block(e: EntityState, n: int, routine: Array) -> void:
	for step in routine:
		train(e, str(step.get("atividade", "")), float(step.get("horas", 1.0)), float(step.get("intensidade", 1.0)), n > 1, float(n))
	if e.evo.is_empty():
		return
	var trained := {}
	for step in routine:
		for key in activities().get(str(step.get("atividade", "")), {}).get("alvos", {}):
			trained[key] = true
	for key in spec_of(e).get("propriedades", {}):
		var reg := float(_prop_spec(e, str(key)).get("regressao_dia", 0.0))
		if reg > 0.0 and not trained.has(key):
			grow(e, str(key), -reg * n, "sem treino", false)
	if e.props.has("idade"):
		var before_age := floori(e.props.num("idade"))
		e.props.add_base("idade", float(n) / 365.0)
		if floori(e.props.num("idade")) > before_age:
			notify(e, "ao_envelhecer", {"quantidade": e.props.num("idade")})


# ------------------------------------------------------------------ poderes ganhos, perdidos, aplicações

func _power(e: EntityState, pid: String) -> PowerInstance:
	for p in e.powers:
		if str(p.def.get("id", "")) == pid and p.item_uid.is_empty():
			return p
	return null


func _has_app(p: PowerInstance, app_id: String) -> bool:
	for a in p.apps:
		if str(a.get("id", "")) == app_id:
			return true
	return false


func _add_power(e: EntityState, pid: String, record: bool = true) -> bool:
	if _power(e, pid) != null:
		return false
	var pd := w.registry.get_def(pid) if w.registry != null else {}
	if pd.is_empty():
		return false
	for k in pd.get("propriedades_concedidas", {}):
		if not e.props.has(k):
			e.props.define(k, pd.propriedades_concedidas[k])
	var pi := PowerInstance.build(pd, w.registry, e)
	pi.world = w
	e.powers.append(pi)
	_apply_mastery(e, pi)
	if record:
		if not pid in e.evo.poderes_ganhos:
			e.evo.poderes_ganhos.append(pid)
		e.evo.poderes_perdidos.erase(pid)
		_hist(e, {"tipo": "poder", "chave": pid, "para": "ganhou", "motivo": "evolução"})
	w.entity_changed.emit(e)
	return true


func _remove_power(e: EntityState, pid: String, record: bool = true) -> bool:
	var p := _power(e, pid)
	if p == null:
		return false
	p.cancel_channel()
	e.powers.erase(p)
	e.active_power = clampi(e.active_power, 0, maxi(0, e.powers.size() - 1))
	if record:
		e.evo.poderes_ganhos.erase(pid)
		if not pid in e.evo.poderes_perdidos:
			e.evo.poderes_perdidos.append(pid)
		_hist(e, {"tipo": "poder", "chave": pid, "para": "perdeu", "motivo": "evolução"})
	w.entity_changed.emit(e)
	return true


## Ações de resultado (chamadas pelo EventDirector.act): evoluir, maestria, ganhar/perder poder,
## mudar potencial, desbloquear aplicação.
func act(inst: Dictionary, a: Dictionary, targets: Array) -> void:
	for t in targets:
		var e := t as EntityState
		if e == null:
			continue
		if e.evo.is_empty():
			if spec_of(e).is_empty():
				continue
			_on_added(e)
		var why := "regra: " + str(inst.get("regra", {}).get("nome", inst.get("nome", "")))
		match str(a.get("acao", "")):
			"evoluir":
				# "{tipo_dano}" na chave: uma regra só adapta a cada tipo de dano (resistencia_{tipo_dano}).
				var key := str(a.get("chave", "")).replace("{tipo_dano}", str(inst.get("tipo_dano", "")))
				if key.ends_with("_"):
					continue
				var amount := float(a.get("quantidade", 1.0))
				if str(a.get("modo", "")) == "percentual":
					amount = maxf(0.001, absf(initial(e, key))) * amount / 100.0
				if bool(a.get("usar_quantidade", false)):
					amount *= float(inst.get("quantidade", 0.0))
				amount *= rule_factor(inst)
				if a.has("limite") and e.props.has(key):
					amount = minf(amount, maxf(0.0, float(a.limite) - e.props.num(key)))
				grow(e, key, amount, why)
			"maestria":
				for p in e.powers:
					if not a.has("poder") or str(p.def.get("id", "")) == str(a.poder):
						add_mastery(e, p, float(a.get("quantidade", 1.0)) * rule_factor(inst), why)
			"ganhar_poder":
				_add_power(e, str(a.get("poder", "")))
			"perder_poder":
				_remove_power(e, str(a.get("poder", "")))
			"mudar_potencial":
				var k2 := str(a.get("chave", ""))
				var v := float(a.get("valor", potential(e, k2)))
				if a.has("somar"):
					v = potential(e, k2) + float(a.somar)
				set_potential(e, k2, v, why)
			"desbloquear_aplicacao":
				var p2 := _power(e, str(a.get("poder", "")))
				if p2 == null:
					continue
				var app_id := str(a.get("aplicacao", ""))
				for app in p2.def.get("aplicacoes_bloqueadas", []):
					if str(app.get("id", "")) == app_id and not _has_app(p2, app_id):
						p2.apps.append(app)
						var lst: Array = e.evo.aplicacoes.get(str(p2.def.id), [])
						lst.append(app)
						e.evo.aplicacoes[str(p2.def.id)] = lst
						_hist(e, {"tipo": "aplicacao", "chave": app_id, "para": str(app.get("nome", app_id)), "motivo": why})


func _hist(e: EntityState, entry: Dictionary) -> void:
	entry.t = snappedf(w.clock.time, 0.01)
	(e.evo.hist as Array).append(entry)
	while (e.evo.hist as Array).size() > HIST_MAX:
		(e.evo.hist as Array).pop_front()


func history(e: EntityState) -> Array:
	return e.evo.get("hist", [])
