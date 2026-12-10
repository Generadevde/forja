class_name EventDirector
extends RefCounted
## Motor de acontecimentos (cap. 30). Um evento é DADO ("tipo": "evento"): participantes, local,
## gatilho, etapas com ramificações, objetivos, desfechos (fixos ou emergentes), reações da
## população, apresentação e consequências permanentes. Este diretor só interpreta.
##
## Integra-se aos outros motores pelos mesmos caminhos do jogo: surge entidades pelo SimWorld,
## altera propriedades por modificadores, aplica estados do universo, transforma pelo mesmo
## transform_entity dos poderes, causa dano pelo CombatResolver e grava no UniverseState.
## A apresentação só escuta bus.narrative (anúncio, fala, clima, fenômeno, câmera, música, tremor).
##
## Níveis de simulação: "detalhado" (roda no SimWorld) e "resumido" (resolve por força estimada,
## para o que acontece longe da cena ou em escala grande demais para simular corpo a corpo).

const SCALES := ["individual", "local", "urbano", "regional", "continental", "planetario", "interplanetario", "dimensional", "universal"]
const DETAILED_MAX_SCALE := "planetario"   # acima disso o padrão é o nível resumido
const CHECK_EVERY := 0.2
## Vocabulário do motor (o formulário de acontecimentos valida contra estas listas;
## tests/test_eventos.gd confere que cada ação e condição está implementada).
const ACTIONS := ["surgir", "anunciar", "fala", "clima", "fenomeno", "camera", "musica", "tremor", "dano_area", "modificar",
	"estado", "transformar", "curar", "variavel", "reacao", "relacao", "mudar_equipe", "etapa", "encerrar", "disparar_evento",
	"remover", "partir", "lei", "acionar_poder", "ajustar", "reviver", "quebrar_item",
	"evoluir", "maestria", "ganhar_poder", "perder_poder", "mudar_potencial", "desbloquear_aplicacao"]
const CONDITIONS := ["sempre", "nunca", "e", "ou", "nao", "tempo", "etapa_tempo", "etapa_ativa", "papel_derrotado",
	"papel_fracao_ativa", "propriedade", "chegou", "no_chao", "entidade_derrotada", "variavel", "evento_concluido", "objetivo",
	"item_estado", "item_propriedade", "perto", "papel_tem", "maestria"]
const TRIGGERS := ["manual", "tempo", "data", "chegada", "morte", "destruicao", "evento", "propriedade", "condicao"]
const BEHAVIORS := ["", "observar", "civil", "fugir", "abrigar", "pedir_ajuda", "intervir", "combater", "proteger", "explorar"]
const POSITIONS := ["aleatorio", "ponto", "anel", "perto", "ceu"]

var w: SimWorld
var state: UniverseState
var advance_clock := true            # falso quando o estado é o do universo vivo (o relógio dele anda por fora)
var library: Array[Dictionary] = []       # eventos com gatilho automático observados
var active: Array[Dictionary] = []        # instâncias em andamento
var finished: Array[Dictionary] = []      # resumos das instâncias encerradas nesta sessão
var defeated_defs: Dictionary = {}        # def_id/tag -> tempo (gatilhos de morte e destruição)
var arrived: Dictionary = {}              # def_id -> tempo (gatilhos de chegada)
var surprise := {"ativo": false, "intervalo": 90.0, "chance": 0.5, "t": 0.0}
var generator: Callable = Callable()      # gera um evento surpresa: func(seed) -> Dictionary
var auto_scheduled := true                # agendados por dia começam sozinhos (a arena só liga com surpresas permitidas)
var _check_t := 0.0
var _uid := 0


func _init(world: SimWorld, p_state: UniverseState = null) -> void:
	w = world
	state = p_state if p_state != null else UniverseState.new()
	w.bus.defeated.connect(_on_defeated)
	w.entity_added.connect(_on_added)


func _on_defeated(t: EntityState, _src: EntityState) -> void:
	defeated_defs[t.def_id] = w.clock.time
	for tag in t.tags:
		defeated_defs["tag:" + tag] = w.clock.time


func _on_added(e: EntityState) -> void:
	arrived[e.def_id] = w.clock.time


## Observa eventos da biblioteca com gatilho automático (manual fica só no botão/API).
func watch(def: Dictionary) -> void:
	if str(def.get("gatilho", {}).get("tipo", "manual")) != "manual":
		library.append(def)


# ------------------------------------------------------------------ ciclo

func tick(dt: float) -> void:
	_check_t += dt
	if advance_clock:
		state.data.relogio = float(state.data.relogio) + dt
	for inst in active.duplicate():
		_tick_instance(inst, dt)
	if _check_t < CHECK_EVERY:
		return
	_check_t = 0.0
	for def in library.duplicate():
		if _trigger_ok(def):
			start(def)
			if bool(def.get("gatilho", {}).get("uma_vez", true)):
				library.erase(def)
	# Agendados por dia do universo (ex.: "volta em 30 dias") começam quando o dia chega.
	for s in (state.due(int(state.data.dia)) if auto_scheduled else []):
		var dd := w.registry.get_def(str(s.evento)) if w.registry != null else {}
		if not dd.is_empty():
			start(dd)
	for s in state.data.agendados.duplicate():
		if float(s.get("segundos", 0.0)) > 0.0:
			s.segundos = float(s.segundos) - CHECK_EVERY
			if float(s.segundos) <= 0.0 and int(s.get("dia", 0)) <= int(state.data.dia):
				state.data.agendados.erase(s)
				var d := w.registry.get_def(str(s.evento)) if w.registry != null else {}
				if not d.is_empty():
					start(d)
	if bool(surprise.ativo) and generator.is_valid():
		surprise.t = float(surprise.t) + CHECK_EVERY
		if float(surprise.t) >= float(surprise.intervalo):
			surprise.t = 0.0
			if w.rng.randf() < float(surprise.chance) and active.is_empty():
				var g: Dictionary = generator.call(w.rng.randi())
				if not g.is_empty():
					start(g)


func _trigger_ok(def: Dictionary) -> bool:
	var g: Dictionary = def.get("gatilho", {})
	if w.rng.randf() > float(g.get("chance", 1.0)):
		return false
	match str(g.get("tipo", "manual")):
		"tempo":
			return w.clock.time >= float(g.get("apos", 0.0))
		"data":
			return int(state.data.dia) >= int(g.get("dia", 0))
		"chegada":
			return arrived.has(str(g.get("entidade", "")))
		"morte":
			return defeated_defs.has(str(g.get("entidade", ""))) or defeated_defs.has("tag:" + str(g.get("tag", "-")))
		"destruicao":
			return defeated_defs.has("tag:" + str(g.get("tag", "-")))
		"evento":
			var want := str(g.get("desfecho", ""))
			var got := state.concluded(str(g.get("evento", "")))
			return not got.is_empty() and (want.is_empty() or want == got)
		"propriedade", "condicao":
			return eval(g.get("condicao", g), {})
	return false


# ------------------------------------------------------------------ instâncias

## Inicia um evento. bindings: papel -> Array[EntityState] já existentes (opcional).
func start(def: Dictionary, bindings: Dictionary = {}, opts: Dictionary = {}) -> Dictionary:
	_uid += 1
	var level := str(opts.get("nivel", def.get("nivel_simulacao", "")))
	if level.is_empty():
		level = "resumido" if SCALES.find(str(def.get("escala", "local"))) > SCALES.find(DETAILED_MAX_SCALE) else "detalhado"
	var inst := {"uid": _uid, "def": def, "id": str(def.get("id", "evento:%d" % _uid)), "nome": str(def.get("nome", "Acontecimento")),
		"t": 0.0, "papeis": {}, "etapas": {}, "vars": {}, "log": [], "nivel": level, "desfecho": "", "fim": false,
		"objetivos": {}, "mortes": [], "centro": _location_center(def)}
	for role in bindings:
		inst.papeis[role] = (bindings[role] as Array).duplicate()
	if level == "resumido":
		return resolve_abstract(inst)
	active.append(inst)
	_apply_relations(def)
	_bind_selectors(inst)
	for p in def.get("participantes", []):
		if str(p.get("surgir", "inicio")) == "inicio" and not bindings.has(str(p.get("papel", ""))) and (p.get("selecionar", {}) as Dictionary).is_empty():
			_spawn_role(inst, p)
	_say(inst, "evento_inicio", {"nome": inst.nome, "descricao": def.get("descricao", ""), "escala": def.get("escala", "local")})
	w.bus.record("evento", "FORJA", "Acontecimento: %s" % inst.nome, {"evento": inst.id})
	var first: Array = def.get("inicio", [])
	if first.is_empty() and not def.get("etapas", []).is_empty():
		first = [def.etapas[0].id]
	for sid in first:
		_enter_stage(inst, str(sid))
	return inst


func instance_of(event_id: String) -> Dictionary:
	for i in active:
		if i.id == event_id:
			return i
	return {}


func _tick_instance(inst: Dictionary, dt: float) -> void:
	if inst.fim:
		return
	inst.t = float(inst.t) + dt
	for sid in (inst.etapas as Dictionary).keys():
		inst.etapas[sid] = float(inst.etapas[sid]) + dt
	var def: Dictionary = inst.def
	_track_deaths(inst)
	# Saídas das etapas ativas (ramificações).
	for sid in (inst.etapas as Dictionary).keys():
		var st := _stage(def, sid)
		for exit in st.get("saidas", []):
			if eval(exit.get("quando", {"tipo": "sempre"}), inst):
				if exit.has("desfecho"):
					finish(inst, str(exit.desfecho))
					return
				inst.etapas.erase(sid)
				var to: Variant = exit.get("para", "")
				if typeof(to) == TYPE_ARRAY:
					for x in to:
						_enter_stage(inst, str(x))
				elif not str(to).is_empty():
					_enter_stage(inst, str(to))
				break
	# Objetivos (individuais e coletivos) são acompanhados para o resumo e para a HUD.
	for obj in def.get("objetivos", []):
		var oid := str(obj.get("id", obj.get("texto", "")))
		if not inst.objetivos.has(oid) and eval(obj.get("cumprido", {"tipo": "nunca"}), inst):
			inst.objetivos[oid] = inst.t
			_say(inst, "objetivo", {"texto": obj.get("texto", oid), "para": obj.get("para", "todos")})
			for role in inst.papeis:
				if str(obj.get("para", "todos")) in ["todos", str(role)]:
					for e in members(inst, str(role)):
						w.evolution.notify(e, "ao_concluir_objetivo", {"evento": str(inst.id), "objetivo": oid})
	# Desfechos emergentes: o primeiro cuja condição vale encerra o evento.
	for o in def.get("desfechos", []):
		if o.has("quando") and eval(o.quando, inst):
			finish(inst, str(o.get("id", "")))
			return
	var dur := float(def.get("duracao", -1.0))
	if dur > 0.0 and float(inst.t) >= dur:
		finish(inst, str(def.get("desfecho_tempo", def.get("desfecho_fixo", "tempo_esgotado"))))


func _stage(def: Dictionary, sid: String) -> Dictionary:
	for s in def.get("etapas", []):
		if str(s.get("id", "")) == sid:
			return s
	return {}


func _enter_stage(inst: Dictionary, sid: String) -> void:
	var st := _stage(inst.def, sid)
	if st.is_empty():
		return
	inst.etapas[sid] = 0.0
	(inst.log as Array).append({"t": inst.t, "etapa": sid})
	_say(inst, "etapa", {"id": sid, "nome": st.get("nome", sid)})
	for a in st.get("acoes", []):
		act(inst, a)
	for par in st.get("paralelas", []):
		_enter_stage(inst, str(par))


# ------------------------------------------------------------------ papéis e participantes

func members(inst: Dictionary, role: String) -> Array:
	var out := []
	for e in inst.papeis.get(role, []):
		if e != null and is_instance_valid(e) and (e as EntityState) in w.entities:
			out.append(e)
	return out


func _bind_selectors(inst: Dictionary) -> void:
	for p in inst.def.get("participantes", []):
		var role := str(p.get("papel", ""))
		var sel: Dictionary = p.get("selecionar", {})
		if sel.is_empty() or inst.papeis.has(role):
			continue
		var list := []
		for e in w.entities:
			if sel.has("tag") and not str(sel.tag) in e.tags:
				continue
			if sel.has("equipe") and e.team != int(sel.equipe):
				continue
			if sel.has("entidade") and e.def_id != str(sel.entidade):
				continue
			list.append(e)
		inst.papeis[role] = list


func _spawn_role(inst: Dictionary, p: Dictionary) -> Array:
	var role := str(p.get("papel", ""))
	var spec: Variant = p.get("entidade", "")
	var d: Dictionary = spec if typeof(spec) == TYPE_DICTIONARY else (w.registry.get_def(str(spec)) if w.registry != null else {})
	if d.is_empty():
		w.bus.record("aviso", "FORJA", "evento %s: participante '%s' sem definição" % [inst.nome, role], {})
		return []
	if state.is_dead(str(d.get("id", ""))) and not bool(p.get("ignorar_morte", false)):
		w.bus.record("evento", "FORJA", "%s não pode participar: está morto ou desaparecido nesta cronologia" % d.get("nome", "?"), {})
		return []
	# Universo vivo: se a instância desse personagem já está aqui, é ELA que participa (com a sua história).
	if int(p.get("quantidade", 1)) <= 1:
		for e0 in w.entities:
			if e0.memory.has("inst_id") and e0.def_id == str(d.get("id", "")) and e0.state != "morto":
				e0.memory["evento"] = inst.id
				e0.memory["papel_evento"] = role
				if not inst.papeis.has(role):
					inst.papeis[role] = []
				if not e0 in inst.papeis[role]:
					(inst.papeis[role] as Array).append(e0)
				return [e0]
	var overlay := state.transformation_of(str(d.get("id", "")))
	if not overlay.is_empty():
		d = ContentRegistry.deep_merge(d, overlay)
	var n := maxi(1, int(p.get("quantidade", 1)))
	var out := []
	for i in n:
		var pos := _position(inst, p.get("posicao", {}), i, n)
		var e := w.spawn(d, pos, int(p.get("equipe", 1)), str(p.get("controle", "ia")))
		if e == null:
			continue
		for t in p.get("tags_extra", []):
			e.tags.append(str(t))
		if p.has("comportamento"):
			e.ai_state.comportamento = str(p.comportamento)
		# Figurantes (quantidade > 1 ou civis genéricos) não viram mortes/memórias individuais.
		if n > 1 or "civil" in e.tags or bool(p.get("anonimo", false)):
			e.memory["anonimo"] = true
		e.memory["evento"] = inst.id
		e.memory["papel_evento"] = role
		out.append(e)
		# Acompanhantes da definição (ex.: a armadura que permite o retorno de Vilg) vêm junto.
		for c in d.get("acompanhantes", []):
			var cd := w.registry.get_def(str(c.get("entidade", ""))) if w.registry != null else {}
			var off: Array = c.get("deslocamento", [2, 0, 0])
			if not cd.is_empty():
				w.spawn(cd, e.position + Vector3(float(off[0]), float(off[1]), float(off[2])), -1, "nenhum")
	if not inst.papeis.has(role):
		inst.papeis[role] = []
	(inst.papeis[role] as Array).append_array(out)
	return out


func _location_center(def: Dictionary) -> Vector3:
	var loc: Dictionary = def.get("local", {})
	if loc.has("centro"):
		return _v3(loc.centro)
	return Vector3.ZERO


func _position(inst: Dictionary, spec: Dictionary, i: int, n: int) -> Vector3:
	var c: Vector3 = inst.centro
	match str(spec.get("tipo", "aleatorio")):
		"ponto":
			return _v3(spec.get("valor", [0, 0, 0]))
		"anel":
			var r := float(spec.get("raio", 10.0))
			var a := TAU * float(i) / float(maxi(1, n)) + float(spec.get("angulo", 0.0))
			c = _v3(spec.get("centro", [c.x, c.y, c.z]))
			return c + Vector3(cos(a) * r, 0.0, sin(a) * r)
		"perto":
			var ref := members(inst, str(spec.get("papel", "")))
			if not ref.is_empty():
				c = (ref[0] as EntityState).position
			var r2 := float(spec.get("raio", 3.0))
			var a2 := w.rng.randf() * TAU
			return c + Vector3(cos(a2) * r2, 0.0, sin(a2) * r2)
		"ceu":
			var base := _v3(spec.get("centro", [c.x, c.y, c.z]))
			return base + Vector3(0.0, float(spec.get("altura", 25.0)), 0.0)
	var rr := float(spec.get("raio", 14.0)) * sqrt(w.rng.randf())
	var aa := w.rng.randf() * TAU
	return c + Vector3(cos(aa) * rr, 0.0, sin(aa) * rr)


func _apply_relations(def: Dictionary) -> void:
	var teams: Dictionary = def.get("equipes", {})
	for r in def.get("relacoes", []):
		if typeof(r) != TYPE_ARRAY or (r as Array).size() < 3:
			continue
		var a: Variant = teams.get(str(r[0]), r[0])
		var b: Variant = teams.get(str(r[1]), r[1])
		w.set_relation(int(a), int(b), str(r[2]))


func _track_deaths(inst: Dictionary) -> void:
	for role in inst.papeis:
		for e in inst.papeis[role]:
			if e == null or not is_instance_valid(e):
				continue
			var es := e as EntityState
			if es.state == "morto" and not es.memory.has("morte_registrada"):
				es.memory["morte_registrada"] = true
				(inst.mortes as Array).append({"def": es.def_id, "nome": es.nome, "papel": role, "t": inst.t, "anonimo": es.memory.has("anonimo")})


# ------------------------------------------------------------------ condições

func eval(c: Variant, inst: Dictionary) -> bool:
	if typeof(c) != TYPE_DICTIONARY:
		return bool(c)
	var d: Dictionary = c
	match str(d.get("tipo", "sempre")):
		"sempre":
			return true
		"nunca":
			return false
		"e":
			for x in d.get("condicoes", []):
				if not eval(x, inst):
					return false
			return true
		"ou":
			for x in d.get("condicoes", []):
				if eval(x, inst):
					return true
			return false
		"nao":
			return not eval(d.get("condicao", {}), inst)
		"tempo":
			return float(inst.get("t", w.clock.time)) >= float(d.get("apos", 0.0))
		"etapa_tempo":
			return float(inst.get("etapas", {}).get(str(d.get("etapa", "")), -1.0)) >= float(d.get("apos", 0.0))
		"etapa_ativa":
			return inst.get("etapas", {}).has(str(d.get("etapa", "")))
		"papel_derrotado":
			var m := members(inst, str(d.get("papel", "")))
			var all_req := bool(d.get("todos", true))
			if m.is_empty():
				return bool(d.get("vazio_conta", true)) and inst.get("papeis", {}).has(str(d.get("papel", "")))
			var down := 0
			for e in m:
				if not (e as EntityState).is_active():
					down += 1
			return down == m.size() if all_req else down > 0
		"papel_fracao_ativa":
			var m2 := members(inst, str(d.get("papel", "")))
			var total := maxi(1, (inst.get("papeis", {}).get(str(d.get("papel", "")), []) as Array).size())
			var act_n := 0
			for e in m2:
				if (e as EntityState).is_active():
					act_n += 1
			var f := float(act_n) / float(total)
			if d.has("abaixo"):
				return f < float(d.abaixo)
			return f >= float(d.get("acima", 0.0))
		"propriedade":
			for e in members(inst, str(d.get("papel", ""))):
				var es := e as EntityState
				var k := str(d.get("chave", "integridade"))
				if not es.props.has(k):
					continue
				var v := es.props.num(k)
				if d.has("fracao_abaixo") and v / maxf(1.0, es.props.max_value(k)) < float(d.fracao_abaixo):
					return true
				if d.has("abaixo") and v < float(d.abaixo):
					return true
				if d.has("acima") and v > float(d.acima):
					return true
			return false
		"chegou":
			var target := _v3(d.get("ponto", [0, 0, 0]))
			var ref := members(inst, str(d.get("perto_de", "")))
			if not ref.is_empty():
				target = (ref[0] as EntityState).position
			for e in members(inst, str(d.get("papel", ""))):
				if (e as EntityState).position.distance_to(target) <= float(d.get("raio", 4.0)):
					return true
			return false
		"no_chao":
			for e in members(inst, str(d.get("papel", ""))):
				if (e as EntityState).on_ground:
					return true
			return false
		"entidade_derrotada":
			return defeated_defs.has(str(d.get("entidade", ""))) or defeated_defs.has("tag:" + str(d.get("tag", "-")))
		"variavel":
			var vv: Variant = inst.get("vars", {}).get(str(d.get("nome", "")), state.variable(str(d.get("nome", "")), 0.0))
			if d.has("igual"):
				return vv == d.igual
			if d.has("acima"):
				return float(vv) > float(d.acima)
			if d.has("abaixo"):
				return float(vv) < float(d.abaixo)
			return bool(vv)
		"evento_concluido":
			var got := state.concluded(str(d.get("evento", "")))
			return not got.is_empty() and (not d.has("desfecho") or str(d.desfecho) == got)
		"objetivo":
			return inst.get("objetivos", {}).has(str(d.get("id", "")))
		"item_estado":
			var it: ItemInstance = inst.get("item")
			if it == null:
				return false
			var ok_states: Array = d.get("estados", [d.get("estado", "")])
			return it.estado in ok_states
		"item_propriedade":
			var it2: ItemInstance = inst.get("item")
			var k2 := str(d.get("chave", "integridade"))
			if it2 == null or it2.props == null or not it2.props.has(k2):
				return false
			return _compare(it2.props.num(k2), it2.props.max_value(k2), d)
		"perto":
			# Alguém (com etiqueta ou definição) a menos de "raio" de um papel — ou do item.
			var origin: Variant = null
			var ref2 := members(inst, str(d.get("papel", "")))
			if not ref2.is_empty():
				origin = (ref2[0] as EntityState).position
			elif inst.get("item") != null:
				origin = w.items.world_position(inst.item)
			if origin == null:
				return false
			var r2 := float(d.get("raio", 4.0))
			for e in w.entities:
				if e.state == "morto" or e.memory.has("item_uid") or ref2.has(e):
					continue
				if (d.has("tag") and str(d.tag) in e.tags) or (d.has("entidade") and e.def_id == str(d.entidade)):
					if e.position.distance_to(origin as Vector3) <= r2:
						return true
			return d.has("tag") and w.items != null and w.items.tag_near(str(d.tag), origin as Vector3, r2)
		"maestria":
			for e in members(inst, str(d.get("papel", ""))):
				var es5 := e as EntityState
				var best := 0.0
				for pid in es5.evo.get("maestria", {}):
					if not d.has("poder") or str(pid) == str(d.poder):
						best = maxf(best, float(es5.evo.maestria[pid]))
				if _compare(best, 100.0, d):
					return true
			return false
		"papel_tem":
			for e in members(inst, str(d.get("papel", ""))):
				var es4 := e as EntityState
				if (d.has("tag") and str(d.tag) in es4.tags) or (d.has("entidade") and es4.def_id == str(d.entidade)):
					return true
			return false
	return false


func _compare(v: float, vmax: float, d: Dictionary) -> bool:
	if d.has("fracao_abaixo") and v / maxf(0.0001, vmax) < float(d.fracao_abaixo):
		return true
	if d.has("fracao_acima") and v / maxf(0.0001, vmax) > float(d.fracao_acima):
		return true
	if d.has("abaixo") and v < float(d.abaixo):
		return true
	if d.has("acima") and v > float(d.acima):
		return true
	return false


# ------------------------------------------------------------------ ações

func act(inst: Dictionary, a: Dictionary) -> void:
	match str(a.get("acao", "")):
		"surgir":
			for p in inst.def.get("participantes", []):
				if str(p.get("papel", "")) == str(a.get("papel", "")):
					_spawn_role(inst, p)
		"anunciar":
			_say(inst, "anuncio", {"texto": a.get("texto", ""), "estilo": a.get("estilo", "legenda"), "duracao": a.get("duracao", 4.0)})
		"fala":
			var who := members(inst, str(a.get("quem", "")))
			var name := (who[0] as EntityState).nome if not who.is_empty() else str(a.get("quem", "?"))
			_say(inst, "fala", {"quem": name, "uid": (who[0] as EntityState).uid if not who.is_empty() else 0, "texto": a.get("texto", "")})
		"clima", "fenomeno", "camera", "musica", "tremor":
			if str(a.acao) == "clima":
				w.impose_weather(str(a.get("clima", "limpo")), float(a.get("duracao", 600.0)))
			var dd: Dictionary = a.duplicate(true)
			dd.centro = _target_point(inst, a)
			_say(inst, str(a.acao), dd)
		"dano_area":
			var c := _target_point(inst, a)
			var r := float(a.get("raio", 6.0))
			# Varre a lista inteira (não o índice espacial): quem acabou de surgir também é atingido.
			for es in w.entities.duplicate():
				if es.state == "morto" or es.center().distance_to(c) > r + es.radius:
					continue
				if a.has("poupar_papel") and members(inst, str(a.poupar_papel)).has(es):
					continue
				var fall := clampf(1.0 - es.center().distance_to(c) / r, 0.2, 1.0)
				w.combat.damage(es, float(a.get("dano", 80.0)) * fall, null, str(a.get("tipo_dano", "explosao")), "evento")
				w.combat.push(es, (es.center() - c).normalized() * float(a.get("empurrao", 12.0)) * fall)
			w.bus.fx.emit("explosao", c, r, Color.html(str(a.get("cor", "#ffd27a"))), {"chao": true, "evento": true})
		"modificar":
			for e in members(inst, str(a.get("papel", ""))):
				(e as EntityState).props.add_modifier({"chave": str(a.get("chave", "")), "op": str(a.get("op", "multiplicar")),
					"valor": float(a.get("valor", 1.0)), "fonte": "evento:%s" % inst.id, "duracao": float(a.get("duracao", -1.0))})
		"estado":
			for e in members(inst, str(a.get("papel", ""))):
				w.status.apply(e, str(a.get("estado", "")), float(a.get("duracao", 4.0)), float(a.get("intensidade", 1.0)), null)
		"transformar":
			for e in members(inst, str(a.get("papel", ""))):
				var es2 := e as EntityState
				var overlay: Dictionary = a.get("sobrepor", {})
				if overlay.is_empty() and es2.power() != null:
					overlay = es2.power().def.get("formas_corpo", {}).get(str(a.get("forma", "")), {})
				w.transform_entity(es2, str(a.get("forma", "evento")), overlay, float(a.get("duracao", -1.0)))
		"curar":
			for e in members(inst, str(a.get("papel", ""))):
				var es3 := e as EntityState
				w.combat.heal(es3, es3.props.max_value("integridade") * float(a.get("fracao", 0.3)), null, "evento")
		"variavel":
			var n := str(a.get("nome", ""))
			if a.has("somar"):
				inst.vars[n] = float(inst.vars.get(n, 0.0)) + float(a.somar)
			else:
				inst.vars[n] = a.get("valor", true)
		"reacao":
			var beh := str(a.get("comportamento", ""))
			for e in w.entities:
				if (a.has("tag") and str(a.tag) in e.tags) or (a.has("papel") and members(inst, str(a.papel)).has(e)):
					e.ai_state.comportamento = beh
					e.ai_state.erase("plano")
			_say(inst, "reacao", {"grupo": a.get("tag", a.get("papel", "")), "comportamento": beh})
		"relacao":
			var teams: Dictionary = inst.def.get("equipes", {})
			w.set_relation(int(teams.get(str(a.get("a", "")), a.get("a", 0))), int(teams.get(str(a.get("b", "")), a.get("b", 0))), str(a.get("tipo", "hostil")))
		"mudar_equipe":
			for e in members(inst, str(a.get("papel", ""))):
				(e as EntityState).team = int(a.get("equipe", 0))
		"etapa":
			_enter_stage(inst, str(a.get("ir", "")))
		"encerrar":
			finish(inst, str(a.get("desfecho", "")))
		"disparar_evento":
			var d := w.registry.get_def(str(a.get("evento", ""))) if w.registry != null else {}
			if not d.is_empty():
				state.schedule(str(d.id), 0, maxf(0.01, float(a.get("atraso", 0.0))), inst.id)
		"remover", "partir":
			for e in members(inst, str(a.get("papel", ""))):
				w.bus.fx.emit("portal", (e as EntityState).center(), 2.5, Color(0.8, 0.6, 1.0), {"partida": true})
				w.remove_entity(e)
		"acionar_poder":
			# Aciona um verbo: do poder do item (padrão) ou de um poder que o papel tenha.
			for e in members(inst, str(a.get("papel", "portador"))):
				var es5 := e as EntityState
				var pw: PowerInstance = null
				if a.has("poder"):
					for p in es5.powers:
						if str(p.def.get("id", "")) == str(a.poder):
							pw = p
				elif inst.get("item") != null:
					pw = w.items.power_of(inst.item, int(a.get("indice", 0)))
					if pw != null and pw.owner != es5:
						pw = null
				if pw == null:
					continue
				pw.press_verb(str(a.get("verbo", "")))
				pw.release()
		"ajustar":
			# Muda a base de uma propriedade: do item ("alvo": "item") ou dos membros de um papel.
			var sets: Array = []
			if str(a.get("alvo", "")) == "item" and inst.get("item") != null:
				sets.append((inst.item as ItemInstance).props)
			else:
				for e in members(inst, str(a.get("papel", a.get("alvo", "")))):
					sets.append((e as EntityState).props)
			var key := str(a.get("chave", ""))
			for ps in sets:
				var pset := ps as PropertySet
				if pset == null or not pset.has(key):
					continue
				if a.has("valor"):
					pset.set_base(key, float(a.valor))
				elif a.has("fracao"):
					pset.set_base(key, pset.max_value(key) * float(a.fracao))
				else:
					var amt := float(a.get("somar", 0.0))
					if bool(a.get("usar_quantidade", false)):
						amt *= float(inst.get("quantidade", 0.0))
					pset.add_base(key, amt)
		"reviver":
			for e in inst.papeis.get(str(a.get("papel", "")), []):
				var es6 := e as EntityState
				if es6 == null or not es6 in w.entities or es6.state == "ativo":
					continue
				es6.state = "ativo"
				var ik := w.combat.integrity_key()
				es6.props.set_base(ik, es6.props.max_value(ik) * float(a.get("fracao", 0.5)))
				w.bus.revived.emit(es6)
				w.bus.record("retorno", es6.nome, "%s foi trazido de volta" % es6.nome, {})
				w.bus.fx.emit("retorno", es6.center(), 1.8, Color(1, 0.85, 0.5), {"dono": es6.uid})
		"evoluir", "maestria", "ganhar_poder", "perder_poder", "mudar_potencial", "desbloquear_aplicacao":
			# Evolução narrativa: acontecimentos, gatilhos de item e regras de evolução usam as mesmas ações.
			w.evolution.act(inst, a, members(inst, str(a.get("papel", "eu"))))
		"quebrar_item":
			if inst.get("item") != null:
				w.items.break_item(inst.item, str(a.get("motivo", "gatilho")))
		"lei":
			w.rules = ContentRegistry.deep_merge(w.rules, a.get("regras", {}))
			_say(inst, "lei", {"texto": a.get("texto", "A realidade mudou."), "regras": a.get("regras", {})})


func _target_point(inst: Dictionary, a: Dictionary) -> Vector3:
	if a.has("ponto"):
		return _v3(a.ponto)
	if a.has("papel"):
		var m := members(inst, str(a.papel))
		if not m.is_empty():
			return (m[0] as EntityState).center()
	return inst.get("centro", Vector3.ZERO)


func _say(inst: Dictionary, kind: String, data: Dictionary) -> void:
	var d := data.duplicate()
	d.evento = inst.get("id", "")
	d.evento_nome = inst.get("nome", "")
	w.bus.narrative.emit(kind, d)
	if kind in ["anuncio", "fala"]:
		var who := str(d.get("quem", "FORJA"))
		w.bus.record("evento_" + kind, who, str(d.get("texto", "")), {"evento": d.evento})


# ------------------------------------------------------------------ desfecho e consequências

func finish(inst: Dictionary, outcome_id: String) -> void:
	if inst.fim:
		return
	inst.fim = true
	inst.desfecho = outcome_id
	_track_deaths(inst)
	var def: Dictionary = inst.def
	var outcome: Dictionary = {}
	for o in def.get("desfechos", []):
		if str(o.get("id", "")) == outcome_id:
			outcome = o
	for a in outcome.get("acoes", []):
		act(inst, a)
	var summary := _summary(inst, outcome)
	_persist(inst, outcome, summary)
	_say(inst, "evento_fim", {"desfecho": outcome_id, "texto": outcome.get("texto", outcome_id), "resumo": summary})
	w.bus.record("evento", "FORJA", "%s terminou: %s" % [inst.nome, outcome.get("nome", outcome_id)], {"evento": inst.id, "desfecho": outcome_id})
	active.erase(inst)
	finished.append(summary)
	for role in inst.papeis:
		for e in members(inst, str(role)):
			w.evolution.notify(e, "ao_participar_acontecimento", {"evento": str(inst.id), "desfecho": outcome_id})


func _summary(inst: Dictionary, outcome: Dictionary) -> Dictionary:
	var parts := []
	for role in inst.papeis:
		for e in inst.papeis[role]:
			if e == null or not is_instance_valid(e):
				continue
			var es := e as EntityState
			parts.append({"def": es.def_id, "nome": es.nome, "papel": role, "estado": es.state if es in w.entities else "partiu", "anonimo": es.memory.has("anonimo"),
				"integridade": snappedf(es.props.num("integridade"), 0.1) if es.props.has("integridade") else 0.0})
	var counts := {}
	for p in parts:
		var c: Dictionary = counts.get(p.papel, {"total": 0, "vivos": 0})
		c.total = int(c.total) + 1
		if p.estado != "morto":
			c.vivos = int(c.vivos) + 1
		counts[p.papel] = c
	return {"evento": inst.id, "nome": inst.nome, "desfecho": inst.desfecho, "papeis": counts, "desfecho_nome": outcome.get("nome", inst.desfecho),
		"texto": outcome.get("texto", ""), "duracao": snappedf(float(inst.t), 0.01), "nivel": inst.nivel, "participantes": parts,
		"mortes": inst.mortes, "objetivos": (inst.objetivos as Dictionary).keys(), "etapas": inst.log}


func _persist(inst: Dictionary, outcome: Dictionary, summary: Dictionary) -> void:
	var def: Dictionary = inst.def
	state.data.concluidos[inst.id] = inst.desfecho
	state.add_chronicle({"evento": inst.id, "nome": inst.nome, "desfecho": inst.desfecho, "texto": outcome.get("texto", ""),
		"escala": def.get("escala", "local"), "local": def.get("local", {}).get("nome", ""), "nivel": inst.nivel,
		"mortes": (inst.mortes as Array).map(func(m: Dictionary) -> String: return str(m.nome)), "papeis": summary.get("papeis", {}),
		"participantes": (summary.participantes as Array).map(func(p: Dictionary) -> String: return "%s (%s)" % [p.nome, p.papel])})
	# Mortes de personagens da biblioteca são permanentes nesta cronologia (gerados descartáveis não contam).
	for m in inst.mortes:
		if not str(m.def).begins_with("gen:") and not str(m.def).is_empty() and not bool(m.get("anonimo", false)):
			state.mark_dead(str(m.def), {"evento": inst.id, "dia": state.data.dia})
	# Memória dos sobreviventes: o que viveram, de que lado, como terminou.
	var feelings: Dictionary = outcome.get("sentimentos", {})
	for p in summary.participantes:
		if p.estado == "morto" or str(p.def).is_empty() or bool(p.get("anonimo", false)):
			continue
		state.add_memory(str(p.def), {"evento": inst.id, "nome": inst.nome, "papel": p.papel, "desfecho": inst.desfecho,
			"sentimento": str(feelings.get(p.papel, feelings.get("*", "marcado"))), "dia": state.data.dia,
			"texto": "Esteve em %s como %s. %s" % [inst.nome, p.papel, outcome.get("texto", "")]})
	for c in outcome.get("consequencias", []) + def.get("consequencias", []):
		_consequence(inst, c)
	state.save()


func _consequence(inst: Dictionary, c: Dictionary) -> void:
	match str(c.get("tipo", "")):
		"destruir_local":
			state.damage_place(str(c.get("local", inst.def.get("local", {}).get("nome", "?"))), float(c.get("fracao", 0.5)), inst.nome)
			if c.has("reconstrucao_por_dia"):
				state.data.locais[str(c.get("local", inst.def.get("local", {}).get("nome", "?")))].reconstrucao_por_dia = float(c.reconstrucao_por_dia)
		"variavel":
			if c.has("somar"):
				state.add_variable(str(c.nome), float(c.somar))
			else:
				state.set_variable(str(c.nome), c.get("valor", true))
		"relacao":
			for a in _defs_of(inst, str(c.get("a", ""))):
				for b in _defs_of(inst, str(c.get("b", ""))):
					state.set_relation(a, b, str(c.get("valor", "rival")))
		"transformacao":
			for d in _defs_of(inst, str(c.get("papel", ""))):
				state.set_transformation(d, c.get("sobrepor", {}))
		"desaparecimento":
			for d in _defs_of(inst, str(c.get("papel", ""))):
				state.mark_missing(d, {"evento": inst.id, "dia": state.data.dia})
		"lei":
			state.data.leis[str(c.get("local", "universo"))] = c.get("regras", {})
		"evento_seguinte":
			state.schedule(str(c.get("evento", "")), int(c.get("apos_dias", 0)), float(c.get("apos_segundos", 0.0)), inst.id)
		"avancar_dias":
			state.advance_days(int(c.get("dias", 1)))


func _defs_of(inst: Dictionary, role: String) -> Array:
	var out := []
	for e in inst.papeis.get(role, []):
		if e != null and is_instance_valid(e) and not (e as EntityState).def_id.is_empty() and not (e as EntityState).def_id in out:
			out.append((e as EntityState).def_id)
	return out


# ------------------------------------------------------------------ nível resumido

## Resolve sem simular corpo a corpo: força estimada de cada lado + sorte (seed do mundo).
## Serve para o que acontece longe da cena ou em escalas grandes demais (planetária para cima).
func resolve_abstract(inst: Dictionary) -> Dictionary:
	var def: Dictionary = inst.def
	var cfg: Dictionary = def.get("resolucao_resumida", {})
	var sides: Dictionary = {}
	var gen := EncounterGenerator.new(w.registry) if w.registry != null else null
	for p in def.get("participantes", []):
		var side := str(p.get("lado", "a" if int(p.get("equipe", 1)) == 0 else "b"))
		var spec: Variant = p.get("entidade", "")
		var d: Dictionary = spec if typeof(spec) == TYPE_DICTIONARY else (w.registry.get_def(str(spec)) if w.registry != null else {})
		var t := gen.threat(d) if gen != null and not d.is_empty() else 100.0
		sides[side] = float(sides.get(side, 0.0)) + t * maxi(1, int(p.get("quantidade", 1)))
	var a := float(sides.get("a", 1.0))
	var b := float(sides.get("b", 1.0))
	var p_a := a / maxf(0.001, a + b)
	var roll := w.rng.randf()
	var outcome := str(cfg.get("vitoria_a", "vitoria_a")) if roll < p_a else str(cfg.get("vitoria_b", "vitoria_b"))
	inst.nivel = "resumido"
	inst.t = float(def.get("duracao", 60.0))
	inst.vars.forca = {"a": snappedf(a, 0.1), "b": snappedf(b, 0.1), "chance_a": snappedf(p_a, 0.001), "sorteio": snappedf(roll, 0.001)}
	(inst.log as Array).append({"t": 0.0, "etapa": "resumo", "forca": inst.vars.forca})
	inst.fim = false
	finish(inst, outcome)
	return inst


static func _v3(a: Variant) -> Vector3:
	if typeof(a) == TYPE_VECTOR3:
		return a
	if typeof(a) == TYPE_ARRAY and (a as Array).size() >= 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.ZERO
