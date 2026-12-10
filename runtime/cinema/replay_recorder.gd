class_name ReplayRecorder
extends RefCounted
## Gravação estruturada de um acontecimento (anexo V §165–167; Cinema, etapa 4). Não grava
## comandos para "rodar de novo com a mesma semente" (a física e a IA podem mudar entre versões,
## §166): grava ESTADOS — amostras de corpo (posição, frente, velocidade, chão, estado, voo,
## golpe, dor, investida, integridade), massas de energia, feixes e campos — mais os
## acontecimentos (efeitos, sons, derrotas, formas), o cenário, a cópia das definições usadas e
## instantâneos completos do mundo de tempos em tempos. Só o que mudou entra em cada amostra
## (incremental); a cada segundo, uma amostra completa (chave).
##
## Dois jeitos de usar:
## - gravação contínua (o jogador liga e desliga);
## - buffer circular (§167): guarda só os últimos `anel_s` segundos e, quando acontece algo
##   importante, preserva o antes e o depois e entrega um trecho (`moment_captured`).

signal moment_captured(data: Dictionary)

const FORMATO := "forja_replay"
const VERSAO_FORMATO := 1

## Qualidade (§166): amostras por segundo e intervalo dos instantâneos completos (0 = só o inicial).
const QUALIDADES := {
	"economica": {"rotulo": "Econômica", "hz": 10.0, "checkpoint_s": 0.0},
	"equilibrada": {"rotulo": "Equilibrada", "hz": 20.0, "checkpoint_s": 30.0},
	"detalhada": {"rotulo": "Detalhada", "hz": 30.0, "checkpoint_s": 10.0},
	"cinematografica": {"rotulo": "Cinematográfica", "hz": 60.0, "checkpoint_s": 5.0},
}

## Corpo: índices discretos (não se interpolam) — chão, oculto, segurando, estado, voo, combo, canal.
const E_DISCRETOS := [8, 9, 10, 12, 13, 15, 18]
const ESTADO_COD := {"ativo": 0, "incapacitado": 1, "morto": 2}
const MASSA_ESTADOS := ["na_mao", "projetil", "ancorada", "orbitando", "dissipando"]

## O que conta como momento importante no buffer circular.
const GATILHOS_PADRAO := {"derrota": true, "explosao_min": 3.0, "transformacao": true, "confronto": true, "antes_s": 6.0, "depois_s": 4.0}

var world: SimWorld
var quality := "equilibrada"
var hz := 20.0
var checkpoint_s := 30.0
var t := 0.0                         # tempo gravado (s de simulação desde o começo)
var recording := false
var max_s := 600.0                   # gravação contínua para sozinha aqui (limite de espaço)
var anel_s := 0.0                    # > 0: buffer circular
var gatilhos: Dictionary = {}

var header: Dictionary = {}
var defs: Dictionary = {}            # chave -> definição usada (cópia)
var entities: Dictionary = {}        # "uid" -> {def, def_id, nome, equipe, altura, nasce, sai}
var masses: Dictionary = {}          # "uid" -> {forma, visual, cor, dono, nasce, sai}
var beams: Dictionary = {}           # "uid" -> {cor, dono, nasce, sai}
var frames: Array = []               # {t, k?: true, e: {"uid": [...]}, m: {"uid": [...]}, b: [...], f: [...]}
var events: Array = []               # {t, k: fx|som|derrota|retorno|forma|estados|entrou|saiu, ...}
var checkpoints: Array = []          # {t, snap}

var _acc := 0.0
var _last_e: Dictionary = {}
var _last_m: Dictionary = {}
var _last_key := -INF
var _last_cp := -INF
var _forms: Dictionary = {}          # uid -> forma (para notar transformações)
var _statuses: Dictionary = {}       # uid -> "a,b,c"
var _capture: Dictionary = {}        # buffer circular: {de, ate, motivo}


## Começa a gravar o mundo. opts: qualidade, titulo, origem, arena (o cenário, para o Cinema
## remontar), motivo, max_s, anel_s, gatilhos.
func start(w: SimWorld, opts: Dictionary = {}) -> void:
	world = w
	quality = str(opts.get("qualidade", "equilibrada"))
	if not QUALIDADES.has(quality):
		quality = "equilibrada"
	hz = float(QUALIDADES[quality].hz)
	checkpoint_s = float(QUALIDADES[quality].checkpoint_s)
	max_s = float(opts.get("max_s", 600.0))
	anel_s = float(opts.get("anel_s", 0.0))
	gatilhos = GATILHOS_PADRAO.duplicate()
	gatilhos.merge(opts.get("gatilhos", {}), true)
	t = 0.0
	_acc = 0.0
	frames.clear()
	events.clear()
	checkpoints.clear()
	defs.clear()
	entities.clear()
	masses.clear()
	beams.clear()
	_last_e.clear()
	_last_m.clear()
	_last_key = -INF
	_last_cp = -INF
	_capture = {}
	header = {
		"formato": FORMATO, "versao_formato": VERSAO_FORMATO, "versao_forja": _forja_version(),
		"criado": Time.get_datetime_string_from_system(false, true), "titulo": str(opts.get("titulo", "Replay")),
		"origem": str(opts.get("origem", "arena")), "motivo": str(opts.get("motivo", "manual")),
		"qualidade": quality, "hz": hz, "universo": str(w.universe.get("id", "")),
		"arena": (opts.get("arena", {}) as Dictionary).duplicate(true), "relogio_inicio": w.clock.time,
	}
	for e in w.entities:
		_meet(e)
	for m in w.masses:
		_on_mass_added(m)
	w.bus.fx.connect(_on_fx)
	w.sound.emitted.connect(_on_sound)
	w.bus.defeated.connect(_on_defeated)
	w.bus.revived.connect(_on_revived)
	w.entity_added.connect(_on_entity_added)
	w.entity_removed.connect(_on_entity_removed)
	w.mass_added.connect(_on_mass_added)
	w.mass_removed.connect(_on_mass_removed)
	recording = true
	_checkpoint()
	_frame(true)


## Para de gravar e devolve a gravação (vazia se nada foi gravado).
func stop() -> Dictionary:
	if not recording:
		return {}
	recording = false
	_disconnect()
	return build(0.0, t)


func _disconnect() -> void:
	if world == null:
		return
	for pair in [[world.bus.fx, _on_fx], [world.sound.emitted, _on_sound], [world.bus.defeated, _on_defeated],
			[world.bus.revived, _on_revived], [world.entity_added, _on_entity_added], [world.entity_removed, _on_entity_removed],
			[world.mass_added, _on_mass_added], [world.mass_removed, _on_mass_removed]]:
		var sig: Signal = pair[0]
		if sig.is_connected(pair[1]):
			sig.disconnect(pair[1])


## Chamado depois de cada passo do mundo com o dt da simulação.
func tick(dt: float) -> void:
	if not recording:
		return
	t += dt
	_acc += dt
	var step := 1.0 / hz
	if _acc >= step - 0.000001:
		_acc = maxf(_acc - step, 0.0)
		if _acc >= step:
			_acc = 0.0                   # passo grande: uma amostra só, sem rajada para alcançar
		_frame(t - _last_key >= 1.0 - 0.000001)
	_scan_changes()
	if checkpoint_s > 0.0 and t - _last_cp >= checkpoint_s:
		_checkpoint()
	if anel_s > 0.0:
		_ring_maintenance()
	elif t >= max_s:
		recording = false        # quem gravava chama stop() e salva
		_disconnect()


func duration() -> float:
	return t


# ------------------------------------------------------------------ amostras

func _frame(key: bool) -> void:
	var fr := {"t": snappedf(t, 0.0001), "e": {}, "m": {}}
	if key:
		fr.k = true
		_last_key = t
	for e in world.entities:
		var k := str(e.uid)
		if not entities.has(k):
			_meet(e)
		var arr := _entity_row(e)
		if key or not _same(arr, _last_e.get(k, [])):
			fr.e[k] = arr
			_last_e[k] = arr
	for m in world.masses:
		if m.removed:
			continue
		var mk := str(m.uid)
		if not masses.has(mk):
			_on_mass_added(m)
		var row := _mass_row(m)
		if key or not _same(row, _last_m.get(mk, [])):
			fr.m[mk] = row
			_last_m[mk] = row
	var bl := []
	for b in world.beams.list:
		if not b.alive or b.path.size() < 2:
			continue
		var bk := str(b.uid)
		if not beams.has(bk):
			beams[bk] = {"cor": b.color.to_html(), "dono": b.owner.uid if b.owner != null else 0, "nasce": t, "sai": -1.0}
		var flat := []
		for p in b.path:
			flat.append_array([snappedf(p.x, 0.001), snappedf(p.y, 0.001), snappedf(p.z, 0.001)])
		bl.append({"u": b.uid, "p": flat, "w": snappedf(b.width, 0.001), "h": b.hit_kind})
	if not bl.is_empty():
		fr.b = bl
	var fl := []
	for f in world.effects.fields:
		var c: Vector3 = f.centro
		var dono: EntityState = f.get("dono")
		var cor: Color = f.get("cor", Color(0.6, 0.4, 1.0))
		fl.append({"u": int(f.uid), "c": [snappedf(c.x, 0.001), snappedf(c.y, 0.001), snappedf(c.z, 0.001)], "r": snappedf(float(f.raio), 0.001),
			"modo": str(f.modo), "estado": str(f.get("estado", "")), "cor": cor.to_html(), "dono": dono.uid if dono != null else 0})
	if not fl.is_empty():
		fr.f = fl
	frames.append(fr)


func _entity_row(e: EntityState) -> Array:
	var pw := e.power()
	var holding := pw != null and pw.held_mass != null and not pw.held_mass.removed
	var channel := pw != null and not pw.channel.is_empty()
	var integ := 1.0
	if e.props.has("integridade"):
		integ = e.props.num("integridade") / maxf(e.props.max_value("integridade"), 1.0)
	return [snappedf(e.position.x, 0.001), snappedf(e.position.y, 0.001), snappedf(e.position.z, 0.001),
		snappedf(e.facing.x, 0.001), snappedf(e.facing.z, 0.001),
		snappedf(e.velocity.x, 0.01), snappedf(e.velocity.y, 0.01), snappedf(e.velocity.z, 0.01),
		1 if e.on_ground else 0, 1 if bool(e.memory.get("cinema_oculto", false)) else 0, 1 if holding else 0,
		snappedf(integ, 0.001), int(ESTADO_COD.get(e.state, 0)), 1 if e.flying else 0,
		snappedf(e.strike_timer, 0.01), e.strike_combo, snappedf(e.hurt_timer, 0.01), snappedf(e.dash_timer, 0.01),
		1 if channel else 0]


func _mass_row(m: EnergyMass) -> Array:
	return [snappedf(m.position.x, 0.001), snappedf(m.position.y, 0.001), snappedf(m.position.z, 0.001),
		snappedf(m.velocity.x, 0.01), snappedf(m.velocity.y, 0.01), snappedf(m.velocity.z, 0.01),
		snappedf(m.orient.x, 0.01), snappedf(m.orient.y, 0.01), snappedf(m.orient.z, 0.01),
		snappedf(m.radius(), 0.001), maxi(MASSA_ESTADOS.find(m.state), 0)]


static func _same(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		if absf(float(a[i]) - float(b[i])) > 0.0015:
			return false
	return true


func _checkpoint() -> void:
	_last_cp = t
	checkpoints.append({"t": snappedf(t, 0.0001), "snap": world.to_snapshot()})


# ------------------------------------------------------------------ quem e o quê

func _meet(e: EntityState) -> void:
	var k := str(e.uid)
	if entities.has(k):
		return
	var src: Dictionary = e.base_def if not e.base_def.is_empty() else e.def
	var dk := str(e.def_id) if not str(e.def_id).is_empty() else "emb:%d" % e.uid
	if not defs.has(dk):
		defs[dk] = src.duplicate(true)
	entities[k] = {"def": dk, "def_id": str(e.def_id), "revisao": int(src.get("revision", 1)), "biblioteca": world.registry.has(str(e.def_id)),
		"nome": e.nome, "equipe": e.team,
		"altura": e.height, "nasce": t, "sai": -1.0, "controle": e.controller, "tags": Array(e.tags)}
	_forms[e.uid] = e.form
	_statuses[e.uid] = ",".join(e.statuses.keys())


func _on_entity_added(e: EntityState) -> void:
	_meet(e)
	events.append({"t": t, "k": "entrou", "u": e.uid})


func _on_entity_removed(e: EntityState) -> void:
	var k := str(e.uid)
	if entities.has(k):
		entities[k].sai = t
	events.append({"t": t, "k": "saiu", "u": e.uid})


func _on_mass_added(m: EnergyMass) -> void:
	var k := str(m.uid)
	if masses.has(k):
		return
	masses[k] = {"forma": m.shape, "visual": str(m.shape_attr("visual", m.shape)), "cor": m.color.to_html(),
		"dono": m.owner.uid if m.owner != null else 0, "nasce": t, "sai": -1.0}


func _on_mass_removed(m: EnergyMass, reason: String) -> void:
	var k := str(m.uid)
	if masses.has(k):
		masses[k].sai = t
		masses[k].motivo = reason
	_last_m.erase(k)


func _on_fx(kind: String, pos: Vector3, scale: float, color: Color, extra: Dictionary) -> void:
	var ex := {}
	for key in extra:
		var v: Variant = extra[key]
		if typeof(v) in [TYPE_INT, TYPE_FLOAT, TYPE_STRING, TYPE_BOOL]:
			ex[key] = v
	events.append({"t": t, "k": "fx", "tipo": kind, "pos": [snappedf(pos.x, 0.001), snappedf(pos.y, 0.001), snappedf(pos.z, 0.001)],
		"esc": snappedf(scale, 0.001), "cor": color.to_html(), "x": ex})
	if anel_s > 0.0:
		if kind == "explosao" and scale >= float(gatilhos.get("explosao_min", 3.0)):
			mark("grande impacto")
		elif kind == "transformar" and bool(gatilhos.get("transformacao", true)):
			mark("transformação")
		elif kind == "confronto_inicio" and bool(gatilhos.get("confronto", true)):
			mark("confronto de poderes")


func _on_sound(ev: Dictionary) -> void:
	var p: Vector3 = ev.pos
	events.append({"t": t, "k": "som", "natureza": str(ev.natureza), "pos": [snappedf(p.x, 0.001), snappedf(p.y, 0.001), snappedf(p.z, 0.001)],
		"db": snappedf(float(ev.db), 0.1), "autor": int(ev.get("autor", 0))})


func _on_defeated(target: EntityState, src: EntityState) -> void:
	events.append({"t": t, "k": "derrota", "u": target.uid, "por": src.uid if src != null else 0,
		"pos": [snappedf(target.position.x, 0.001), snappedf(target.position.y, 0.001), snappedf(target.position.z, 0.001)]})
	if anel_s > 0.0 and bool(gatilhos.get("derrota", true)) and not "lacaio" in target.tags and not "objeto" in target.tags:
		mark("derrota de %s" % target.nome)


func _on_revived(target: EntityState) -> void:
	events.append({"t": t, "k": "retorno", "u": target.uid})


## Formas e estados mudam sem sinal próprio: confere a cada passo (barato: chaves curtas).
func _scan_changes() -> void:
	for e in world.entities:
		if _forms.get(e.uid, e.form) != e.form:
			events.append({"t": t, "k": "forma", "u": e.uid, "forma": e.form})
		_forms[e.uid] = e.form
		var st := ",".join(e.statuses.keys())
		if str(_statuses.get(e.uid, st)) != st:
			events.append({"t": t, "k": "estados", "u": e.uid, "estados": st})
		_statuses[e.uid] = st


# ------------------------------------------------------------------ buffer circular (§167)

## Algo importante agora: preserva `antes_s` de contexto e grava até `depois_s` adiante.
func mark(motivo: String) -> void:
	var pre := float(gatilhos.get("antes_s", 6.0))
	var post := float(gatilhos.get("depois_s", 4.0))
	if _capture.is_empty():
		_capture = {"de": maxf(t - pre, frames[0].t if not frames.is_empty() else 0.0), "ate": t + post, "motivo": motivo}
	else:
		_capture.ate = maxf(float(_capture.ate), t + post)
		if not motivo in str(_capture.motivo):
			_capture.motivo = "%s; %s" % [_capture.motivo, motivo]


func _ring_maintenance() -> void:
	if not _capture.is_empty() and t >= float(_capture.ate):
		var clip := build(float(_capture.de), float(_capture.ate))
		clip.cabecalho.motivo = str(_capture.motivo)
		_capture = {}
		moment_captured.emit(clip)
	# Descarta o que passou do buffer, sempre a partir de uma amostra-chave (quem lê precisa dela).
	var keep_from := t - anel_s
	if not _capture.is_empty():
		keep_from = minf(keep_from, float(_capture.de))
	var cut := -1
	for i in frames.size():
		if float(frames[i].t) > keep_from:
			break
		if frames[i].has("k"):
			cut = i
	if cut > 0:
		frames = frames.slice(cut)
	var first_t := float(frames[0].t) if not frames.is_empty() else t
	while not events.is_empty() and float(events[0].t) < first_t:
		events.pop_front()
	while checkpoints.size() > 1 and float(checkpoints[1].t) <= first_t:
		checkpoints.pop_front()


# ------------------------------------------------------------------ montar a gravação

## A gravação de [t0, t1] (o tempo passa a começar em zero). Começa numa amostra-chave.
func build(t0: float, t1: float) -> Dictionary:
	var start_i := 0
	for i in frames.size():
		if float(frames[i].t) > t0 + 0.0001:
			break
		if frames[i].has("k"):
			start_i = i
	var base := float(frames[start_i].t) if not frames.is_empty() else 0.0
	var fr := []
	for i in range(start_i, frames.size()):
		var f: Dictionary = frames[i]
		if float(f.t) > t1 + 0.0001:
			break
		var c := f.duplicate(true)
		c.t = snappedf(float(f.t) - base, 0.0001)
		fr.append(c)
	var ev := []
	for e in events:
		if float(e.t) >= base - 0.0001 and float(e.t) <= t1 + 0.0001:
			var c2: Dictionary = e.duplicate(true)
			c2.t = snappedf(float(e.t) - base, 0.0001)
			ev.append(c2)
	var cps := []
	for cp in checkpoints:
		if float(cp.t) <= t1 + 0.0001:
			if float(cp.t) < base - 0.0001:
				cps = [{"t": 0.0, "snap": cp.snap, "anterior": true}]   # o mais recente antes do começo
			else:
				cps.append({"t": snappedf(float(cp.t) - base, 0.0001), "snap": cp.snap})
	var ents := {}
	for k in entities:
		var r: Dictionary = entities[k].duplicate(true)
		if float(r.sai) >= 0.0 and float(r.sai) < base:
			continue
		if float(r.nasce) > t1:
			continue
		r.nasce = maxf(float(r.nasce) - base, 0.0)
		r.sai = float(r.sai) - base if float(r.sai) >= 0.0 else -1.0
		ents[k] = r
	var ms := {}
	for k in masses:
		var r2: Dictionary = masses[k].duplicate(true)
		if (float(r2.sai) >= 0.0 and float(r2.sai) < base) or float(r2.nasce) > t1:
			continue
		r2.nasce = float(r2.nasce) - base
		r2.sai = float(r2.sai) - base if float(r2.sai) >= 0.0 else -1.0
		ms[k] = r2
	var bs := {}
	for k in beams:
		bs[k] = beams[k].duplicate(true)
	var used := {}
	for k in ents:
		used[str(ents[k].def)] = true
	var dd := {}
	for k in used:
		dd[k] = defs[k]
	var h := header.duplicate(true)
	h.duracao = snappedf(minf(t1, t) - base, 0.0001)
	h.recorte = [snappedf(base, 0.0001), snappedf(minf(t1, t), 0.0001)]
	return {"cabecalho": h, "defs": dd, "entidades": ents, "massas": ms, "feixes": bs, "quadros": fr, "eventos": ev, "checkpoints": cps}


## A versão da FORJA sem carregar o autoload (as ferramentas de linha de comando rodam antes dele);
## `config/version` do projeto anda junto com Forja.VERSION (procedimento de versão).
static func _forja_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "?"))
