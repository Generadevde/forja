class_name EvolutionModel
extends RefCounted
## Oficina de Evolução (cap. 32, seção 24) — o modelo. Edita o campo "evolucao" da definição do
## personagem (o mesmo que o EvolutionSystem lê): modalidade, propriedades com curva e potencial,
## maestria por poder, regras. A bancada simula uma rotina em um mundo descartável — nada do
## universo muda. Testável sem interface; a tela só desenha.

const UNDO_MAX := 60
const CURVE_PARAMS := {
	"linear": [["taxa", 1.0]],
	"exponencial": [["a", 1.0], ["b", 0.01]],
	"logaritmica": [["taxa", 10.0], ["escala", 10.0]],
	"estagios": [],
	"retornos_decrescentes": [["maximo", 100.0], ["escala", 200.0]],
	"marco_acelerado": [["taxa", 1.0], ["marco", 50.0], ["taxa_depois", 3.0]],
	"estabilizacao": [["maximo", 100.0], ["meio", 100.0], ["escala", 30.0]],
	"decadencia": [["maximo", 50.0], ["pico", 200.0]],
	"pontos": [],
}
const HORIZONS := {"30 dias": 30, "1 ano": 365, "10 anos": 3650, "100 anos": 36500}

var def: Dictionary = {}
var _undo: Array[String] = []
var _redo: Array[String] = []


static func from_def(d: Dictionary) -> EvolutionModel:
	var m := EvolutionModel.new()
	m.def = d.duplicate(true)
	if not m.def.has("evolucao"):
		m.def.evolucao = {"modalidade": "fixa"}
	for k in ["propriedades", "maestria"]:
		if not m.def.evolucao.has(k):
			m.def.evolucao[k] = {}
	if not m.def.evolucao.has("regras"):
		m.def.evolucao.regras = []
	return m


func evo() -> Dictionary:
	return def.evolucao


func to_def() -> Dictionary:
	var d := def.duplicate(true)
	# Campos vazios não poluem a definição.
	for k in ["propriedades", "maestria", "afinidades"]:
		if d.evolucao.has(k) and (d.evolucao[k] as Dictionary).is_empty():
			d.evolucao.erase(k)
	if d.evolucao.has("regras") and (d.evolucao.regras as Array).is_empty():
		d.evolucao.erase("regras")
	return d


func checkpoint() -> void:
	_undo.append(JSON.stringify(def))
	if _undo.size() > UNDO_MAX:
		_undo.pop_front()
	_redo.clear()


func undo() -> bool:
	if _undo.is_empty():
		return false
	_redo.append(JSON.stringify(def))
	def = JSON.parse_string(_undo.pop_back())
	return true


func redo() -> bool:
	if _redo.is_empty():
		return false
	_undo.append(JSON.stringify(def))
	def = JSON.parse_string(_redo.pop_back())
	return true


# ------------------------------------------------------------------ propriedades

func set_mode(m: String) -> void:
	checkpoint()
	evo().modalidade = m if m in EvolutionSystem.MODALITIES else "hibrida"


## Liga a evolução de uma propriedade (com curva padrão) ou deixa fixa.
func set_evolving(key: String, on: bool) -> void:
	checkpoint()
	if on:
		var cur: Dictionary = evo().propriedades.get(key, {})
		cur.erase("fixa")
		if not cur.has("curva"):
			cur.curva = {"tipo": "retornos_decrescentes", "maximo": 100.0, "escala": 200.0}
		evo().propriedades[key] = cur
		if str(evo().get("modalidade", "fixa")) == "fixa":
			evo().modalidade = "hibrida"
	else:
		evo().propriedades[key] = {"fixa": true}


func is_evolving(key: String) -> bool:
	var p: Dictionary = evo().propriedades.get(key, {})
	return evo().propriedades.has(key) and not bool(p.get("fixa", false))


func set_curve_type(key: String, tipo: String) -> void:
	checkpoint()
	var c := {"tipo": tipo}
	for pr in CURVE_PARAMS.get(tipo, []):
		c[pr[0]] = pr[1]
	if tipo == "estagios":
		c.estagios = [{"em": 50, "valor": 10}, {"em": 200, "valor": 40}]
	if tipo == "pontos":
		c.pontos = [[0, 0], [100, 30], [400, 60]]
	evo().propriedades[key].curva = c


func set_curve_param(key: String, name: String, value: float) -> void:
	checkpoint()
	evo().propriedades[key].curva[name] = value


func set_prop_field(key: String, name: String, value: Variant) -> void:
	checkpoint()
	if value == null:
		(evo().propriedades[key] as Dictionary).erase(name)
	else:
		evo().propriedades[key][name] = value


## Valor previsto da propriedade ao longo do progresso (gráfico da curva).
func curve_preview(key: String, initial: float, pmax: float = -1.0, n: int = 48) -> PackedVector2Array:
	var ps: Dictionary = evo().propriedades.get(key, {})
	var c: Dictionary = ps.get("curva", {"tipo": "linear", "taxa": 1.0})
	var cap := float(ps.get("potencial", EvolutionCurves.SAFE_MAX)) - initial
	if pmax <= 0.0:
		pmax = maxf(10.0, float(c.get("escala", 100.0)) * 4.0)
		if str(c.get("tipo", "")) == "pontos" and not (c.get("pontos", []) as Array).is_empty():
			pmax = float(c.pontos[-1][0]) * 1.2
		if str(c.get("tipo", "")) == "estagios" and not (c.get("estagios", []) as Array).is_empty():
			pmax = float(c.estagios[-1].em) * 1.5
		if c.has("marco"):
			pmax = float(c.marco) * 3.0
		if c.has("pico"):
			pmax = float(c.pico) * 4.0
	var out := PackedVector2Array()
	for p in EvolutionCurves.sample(c, pmax, n):
		out.append(Vector2(p.x, initial + minf(p.y, maxf(0.0, cap))))
	return out


# ------------------------------------------------------------------ maestria

func set_mastery(pid: String, on: bool) -> void:
	checkpoint()
	if on:
		evo().maestria[pid] = evo().maestria.get(pid, {"aspectos": {"custo": -0.3, "potencia": 0.3}, "max": 100, "por_uso": 0.2})
	else:
		evo().maestria.erase(pid)


func set_aspect(pid: String, aspect: String, value: float) -> void:
	checkpoint()
	var asp: Dictionary = evo().maestria[pid].get("aspectos", {})
	if is_zero_approx(value):
		asp.erase(aspect)
	else:
		asp[aspect] = value
	evo().maestria[pid].aspectos = asp


# ------------------------------------------------------------------ regras

func rules() -> Array:
	return evo().regras


func add_rule(trigger: String) -> int:
	checkpoint()
	var n := rules().size() + 1
	var r := {"id": "regra_%d" % n, "nome": "Regra %d" % n, "gatilho": trigger if trigger in EvolutionSystem.TRIGGERS else "ao_treinar",
		"resultados": [{"acao": "evoluir", "papel": "eu", "chave": "forca", "quantidade": 1.0}], "registrar": true}
	if trigger == "ao_atingir_propriedade":
		r.propriedade = {"chave": "forca", "acima": 100}
	var ids := rules().map(func(x: Dictionary) -> String: return str(x.get("id", "")))
	while r.id in ids:
		n += 1
		r.id = "regra_%d" % n
	rules().append(r)
	if str(evo().get("modalidade", "fixa")) == "fixa":
		evo().modalidade = "hibrida"
	return rules().size() - 1


## Regra no modo simples (exemplo da seção 24): gatilho, tipo de dano, resultado, limite, intervalo.
func simple_rule(trigger: String, damage_type: String, key: String, amount: float, percent: bool, limit: float, interval: float, diminishing: bool) -> int:
	var i := add_rule(trigger)
	var r: Dictionary = rules()[i]
	if not damage_type.is_empty():
		r.filtro = {"tipo_dano": damage_type}
	var res := {"acao": "evoluir", "papel": "eu", "chave": key, "quantidade": amount}
	if percent:
		res.modo = "percentual"
	if limit > 0.0:
		res.limite = limit
	r.resultados = [res]
	if interval > 0.0:
		r.intervalo_min = interval
	r.retorno_decrescente = diminishing
	return i


func remove_rule(i: int) -> void:
	if i < 0 or i >= rules().size():
		return
	checkpoint()
	rules().remove_at(i)


# ------------------------------------------------------------------ validação

func validate(reg: ContentRegistry) -> PackedStringArray:
	var out := PackedStringArray()
	var e: Dictionary = evo()
	if not str(e.get("modalidade", "fixa")) in EvolutionSystem.MODALITIES:
		out.append("Modalidade '%s' desconhecida" % e.get("modalidade", ""))
	for key in e.get("propriedades", {}):
		var ps: Dictionary = e.propriedades[key]
		if ps.has("curva"):
			for msg in EvolutionCurves.validate(ps.curva):
				out.append("%s: %s" % [key, msg])
		if ps.has("potencial") and float(ps.potencial) < 0.0:
			out.append("%s: potencial negativo" % key)
		if float(ps.get("regressao_dia", 0.0)) < 0.0:
			out.append("%s: regressão precisa ser zero ou positiva" % key)
	for pid in e.get("maestria", {}):
		if pid != "todos" and reg != null and not reg.has(str(pid)):
			out.append("Maestria: poder '%s' não existe" % pid)
		for aspect in e.maestria[pid].get("aspectos", {}):
			if not EvolutionSystem.ASPECT_PARAMS.has(aspect):
				out.append("Maestria: aspecto '%s' desconhecido" % aspect)
	var ids := {}
	for i in e.get("regras", []).size():
		var r: Dictionary = e.regras[i]
		var where := "Regra %d (%s)" % [i + 1, r.get("nome", "")]
		if ids.has(str(r.get("id", ""))):
			out.append("%s: id repetido" % where)
		ids[str(r.get("id", ""))] = true
		if not str(r.get("gatilho", "")) in EvolutionSystem.TRIGGERS:
			out.append("%s: gatilho '%s' desconhecido" % [where, r.get("gatilho", "")])
		if (r.get("resultados", []) as Array).is_empty():
			out.append("%s não faz nada: adicione um resultado" % where)
		for a in r.get("resultados", []):
			if not str(a.get("acao", "")) in EventDirector.ACTIONS:
				out.append("%s: resultado '%s' desconhecido" % [where, a.get("acao", "")])
			if str(a.get("acao", "")) in ["ganhar_poder", "perder_poder"] and reg != null and not reg.has(str(a.get("poder", ""))):
				out.append("%s: poder '%s' não existe" % [where, a.get("poder", "")])
		if str(r.get("gatilho", "")) == "ao_atingir_propriedade" and str(r.get("propriedade", {}).get("chave", "")).is_empty():
			out.append("%s: diga qual propriedade observar" % where)
	for g in def.get("vida", {}).get("objetivos", []):
		if not str(g.get("tipo", "")) in NpcLife.GOALS:
			out.append("Objetivo '%s' desconhecido" % g.get("tipo", ""))
		if str(g.get("tipo", "")) == "dominar_poder" and reg != null and not reg.has(str(g.get("poder", ""))):
			out.append("Objetivo dominar poder: '%s' não existe" % g.get("poder", ""))
	return out


# ------------------------------------------------------------------ bancada

## Simula uma rotina num mundo descartável e devolve a série de cada propriedade evolutiva e da
## maestria ao longo dos dias: {"dias": [...], "series": {chave: [...]}, "maestria": {...}, "hist": [...]}.
func simulate(reg: ContentRegistry, days: int, routine: Array, seed_value: int = 1337, samples: int = 24) -> Dictionary:
	var w := SimWorld.new(reg)
	w.evolution.rng.seed = seed_value
	var e := w.spawn(to_def(), Vector3.ZERO, 0, "nenhum")
	var keys := []
	for k in evo().get("propriedades", {}):
		if is_evolving(str(k)):
			keys.append(str(k))
	var out := {"dias": [], "series": {}, "maestria": {}, "hist": []}
	for k in keys:
		out.series[k] = []
	var step := maxi(1, int(ceil(float(days) / float(samples))))
	var day := 0
	_sample(w, e, out, keys, 0)
	while day < days:
		var n := mini(step, days - day)
		w.evolution.advance_days(e, n, routine, maxi(1, days / 2000))
		day += n
		_sample(w, e, out, keys, day)
	out.hist = w.evolution.history(e).slice(maxi(0, w.evolution.history(e).size() - 20))
	w.dispose()
	return out


func _sample(w: SimWorld, e: EntityState, out: Dictionary, keys: Array, day: int) -> void:
	out.dias.append(day)
	for k in keys:
		out.series[k].append(e.props.num(k) if e.props.has(k) else 0.0)
	for p in e.powers:
		var pid := str(p.def.get("id", ""))
		if not out.maestria.has(pid):
			out.maestria[pid] = []
		out.maestria[pid].append(w.evolution.mastery(e, pid))
