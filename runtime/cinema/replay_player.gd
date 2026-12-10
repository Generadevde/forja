class_name ReplayPlayer
extends RefCounted
## Leitura de uma gravação (§165–166): pose de cada corpo em qualquer instante (interpolada entre
## as amostras; valores discretos — chão, estado, voo… — vêm da amostra anterior), massas,
## feixes, campos e acontecimentos. Nada é simulado: o que se vê é o que foi gravado.
## `compat()` aponta diferenças de versão e de definição (o replay toca com a cópia gravada).

var data: Dictionary
var header: Dictionary
var _tracks: Dictionary = {}      # uid -> {ts: Array (tempos), vs: Array (linhas)}
var _mtracks: Dictionary = {}     # uid de massa -> idem
var _frame_ts: Array = []


func _init(d: Dictionary) -> void:
	data = d
	header = d.get("cabecalho", {})
	var frames: Array = d.get("quadros", [])
	for f in frames:
		var ft := float(f.t)
		_frame_ts.append(ft)
		for k in f.get("e", {}):
			_push(_tracks, int(k), ft, f.e[k])
		for k in f.get("m", {}):
			_push(_mtracks, int(k), ft, f.m[k])


static func _push(into: Dictionary, uid: int, t: float, row: Array) -> void:
	if not into.has(uid):
		into[uid] = {"ts": [], "vs": []}
	var tr: Dictionary = into[uid]
	(tr.ts as Array).append(t)
	(tr.vs as Array).append(row)


func ok() -> bool:
	return str(header.get("formato", "")) == ReplayRecorder.FORMATO and int(header.get("versao_formato", 0)) <= ReplayRecorder.VERSAO_FORMATO


func duration() -> float:
	return float(header.get("duracao", 0.0))


func arena() -> Dictionary:
	return header.get("arena", {})


func entity_ids() -> Array:
	var out := []
	for k in data.get("entidades", {}):
		out.append(int(k))
	out.sort()
	return out


func entity(uid: int) -> Dictionary:
	return data.get("entidades", {}).get(str(uid), {})


## A definição com que o corpo foi gravado (cópia guardada no replay).
func def_of(uid: int) -> Dictionary:
	var e := entity(uid)
	return data.get("defs", {}).get(str(e.get("def", "")), {})


## Pose do corpo em `t` (linha do ReplayRecorder) ou vazio se ele não existe nesse instante.
func pose(uid: int, t: float) -> Array:
	var e := entity(uid)
	if e.is_empty() or t < float(e.get("nasce", 0.0)) - 0.0001:
		return []
	if float(e.get("sai", -1.0)) >= 0.0 and t > float(e.sai) + 0.0001:
		return []
	return _interp(_tracks.get(uid, {}), t, ReplayRecorder.E_DISCRETOS)


static func _interp(tr: Dictionary, t: float, discrete: Array) -> Array:
	if tr.is_empty():
		return []
	var ts: Array = tr.ts
	var vs: Array = tr.vs
	if t <= float(ts[0]):
		return (vs[0] as Array).duplicate()
	if t >= float(ts[-1]):
		return (vs[-1] as Array).duplicate()
	var lo := clampi(ts.bsearch(t, false) - 1, 0, ts.size() - 1)   # última amostra ≤ t
	var hi := mini(lo + 1, ts.size() - 1)
	var a: Array = vs[lo]
	var b: Array = vs[hi]
	var span := float(ts[hi]) - float(ts[lo])
	var u := clampf((t - float(ts[lo])) / span, 0.0, 1.0) if span > 0.0 else 0.0
	var out := []
	for i in a.size():
		if i in discrete:
			out.append(a[i])
		else:
			out.append(lerpf(float(a[i]), float(b[i]) if i < b.size() else float(a[i]), u))
	return out


## Massas vivas em `t`: uid -> {linha, forma, visual, cor, dono}.
func masses_at(t: float) -> Dictionary:
	var out := {}
	for k in data.get("massas", {}):
		var meta: Dictionary = data.massas[k]
		if t < float(meta.get("nasce", 0.0)) - 0.0001:
			continue
		if float(meta.get("sai", -1.0)) >= 0.0 and t > float(meta.sai) + 0.0001:
			continue
		var row := _interp(_mtracks.get(int(k), {}), t, [10])
		if row.is_empty():
			continue
		out[int(k)] = {"linha": row, "forma": str(meta.get("forma", "esfera")), "visual": str(meta.get("visual", "esfera")),
			"cor": str(meta.get("cor", "ff3344")), "dono": int(meta.get("dono", 0))}
	return out


func _frame_at(t: float) -> Dictionary:
	if _frame_ts.is_empty():
		return {}
	var i := _frame_ts.bsearch(t + 0.00001, true) - 1
	var frames: Array = data.get("quadros", [])
	return frames[clampi(i, 0, frames.size() - 1)]


## Feixes vivos na amostra de `t` (sem interpolação): [{u, p, w, h, cor, dono}].
func beams_at(t: float) -> Array:
	var f := _frame_at(t)
	var out := []
	for b in f.get("b", []):
		var meta: Dictionary = data.get("feixes", {}).get(str(b.u), {})
		var r: Dictionary = b.duplicate()
		r.cor = str(meta.get("cor", "ff3344"))
		r.dono = int(meta.get("dono", 0))
		out.append(r)
	return out


func fields_at(t: float) -> Array:
	return _frame_at(t).get("f", [])


## Acontecimentos em (t0, t1].
func events_between(t0: float, t1: float) -> Array:
	var out := []
	for e in data.get("eventos", []):
		var et := float(e.t)
		if et > t0 + 0.000001 and et <= t1 + 0.000001:
			out.append(e)
	return out


## Diferenças entre a gravação e o que existe agora (o replay continua tocando com a cópia
## gravada das definições). Lista de textos; vazia = nada a avisar.
func compat(registry: ContentRegistry, current_version: String = "") -> PackedStringArray:
	var out := PackedStringArray()
	if not ok():
		out.append("formato de gravação desconhecido ou mais novo que esta FORJA")
		return out
	var v := str(header.get("versao_forja", "?"))
	if not current_version.is_empty() and v != current_version:
		out.append("gravado na versão %s (agora %s): o que se vê é o que foi gravado, mesmo que as regras tenham mudado" % [v, current_version])
	var seen := {}
	for k in data.get("entidades", {}):
		var e: Dictionary = data.entidades[k]
		var did := str(e.get("def_id", ""))
		if did.is_empty() or seen.has(did):
			continue
		seen[did] = true
		if registry == null:
			continue
		if not registry.has(did):
			# Personagem gerado na hora (confronto procedural) nunca esteve na biblioteca: nada a avisar.
			if bool(e.get("biblioteca", true)):
				out.append("%s: a definição não existe mais na biblioteca — usando a cópia gravada" % e.get("nome", did))
		elif int(registry.get_def(did).get("revision", 1)) != int(e.get("revisao", 1)):
			out.append("%s mudou desde a gravação — usando a cópia gravada" % e.get("nome", did))
	if arena().is_empty():
		out.append("sem cenário gravado: o Cinema mostra um chão plano")
	return out


## Primeiro instante em que o corpo aparece (para posicionar o elenco).
func first_pose(uid: int) -> Array:
	var tr: Dictionary = _tracks.get(uid, {})
	return (tr.vs[0] as Array).duplicate() if not tr.is_empty() else []
