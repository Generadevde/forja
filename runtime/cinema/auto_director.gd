class_name AutoDirector
extends RefCounted
## Diretor cinematográfico automático (anexo V §152–154; Cinema, etapa 3). Lê a cena GRAVADA
## (poses amostradas e momentos: preparação de poder, primeiro contato, golpes, feixes, explosões,
## mudança de vantagem, derrota…) e escolhe planos: para cada trecho, câmeras candidatas recebem
## pontos por clareza para aquele momento, estilo, composição, continuidade (regra dos 180°),
## repetição e obstáculos no caminho; vence a melhor, e o plano dura o bastante para ser entendido.
## O resultado são trilhas de câmera e cortes comuns (editáveis) e o registro das decisões. Nada
## disso toca a simulação: a luta é a mesma em qualquer versão de direção.

const PLANOS := {"geral": "plano geral", "dois": "plano de dois", "lateral": "plano lateral", "medio": "plano médio",
	"close": "close", "impacto": "plano do impacto", "acompanhar": "acompanhando"}
const LONGE := {"geral": 24.0, "impacto": 20.0, "dois": 14.0, "lateral": 16.0, "medio": 9.0, "close": 5.5, "acompanhar": 10.0}
const PERTO := {"geral": 4.0, "impacto": 4.0, "dois": 2.5, "lateral": 2.5, "medio": 1.8, "close": 0.9, "acompanhar": 1.8}
const FOV := {"geral": 58.0, "dois": 50.0, "lateral": 50.0, "medio": 42.0, "close": 32.0, "impacto": 55.0, "acompanhar": 55.0}

## Estilos (§153), editáveis e misturáveis: duração mínima/máxima dos planos (s), pesos de cada
## plano, antecipação do corte antes de um momento (s), rigor do eixo (0 livre … 1 rígido),
## aproximação lenta durante o plano (0 … 0,2), ritmo crescente (trailer), peso mínimo de um momento
## para merecer corte (limiar: o anime corta a cada golpe; o épico só nos grandes momentos).
const ESTILOS := {
	"anime": {"rotulo": "Anime de ação", "limiar": 1.5, "min": 1.1, "max": 3.2, "antecipa": 0.35, "eixo": 0.6, "dolly": 0.12, "crescente": 0.0,
		"pesos": {"close": 1.4, "medio": 1.1, "dois": 0.8, "lateral": 1.0, "geral": 0.6, "impacto": 1.5, "acompanhar": 1.2}},
	"epico": {"rotulo": "Cinema épico", "limiar": 3.0, "min": 3.0, "max": 6.5, "antecipa": 0.6, "eixo": 1.0, "dolly": 0.08, "crescente": 0.0,
		"pesos": {"close": 0.5, "medio": 0.8, "dois": 1.0, "lateral": 1.1, "geral": 1.5, "impacto": 1.2, "acompanhar": 1.0}},
	"drama": {"rotulo": "Drama", "limiar": 2.5, "min": 2.5, "max": 5.0, "antecipa": 0.4, "eixo": 1.0, "dolly": 0.06, "crescente": 0.0,
		"pesos": {"close": 1.5, "medio": 1.3, "dois": 1.2, "lateral": 0.7, "geral": 0.5, "impacto": 0.7, "acompanhar": 0.6}},
	"documentario": {"rotulo": "Documentário", "limiar": 2.8, "min": 3.0, "max": 6.0, "antecipa": 0.5, "eixo": 1.0, "dolly": 0.0, "crescente": 0.0,
		"pesos": {"close": 0.4, "medio": 0.9, "dois": 1.1, "lateral": 1.3, "geral": 1.3, "impacto": 1.0, "acompanhar": 0.8}},
	"trailer": {"rotulo": "Trailer", "limiar": 1.5, "min": 0.8, "max": 3.4, "antecipa": 0.3, "eixo": 0.5, "dolly": 0.15, "crescente": 1.0,
		"pesos": {"close": 1.2, "medio": 1.0, "dois": 0.9, "lateral": 0.9, "geral": 1.0, "impacto": 1.5, "acompanhar": 1.1}},
	"tecnico": {"rotulo": "Combate técnico", "limiar": 2.5, "min": 2.5, "max": 6.0, "antecipa": 0.5, "eixo": 1.0, "dolly": 0.0, "crescente": 0.0,
		"pesos": {"close": 0.3, "medio": 0.7, "dois": 1.4, "lateral": 1.6, "geral": 1.1, "impacto": 0.9, "acompanhar": 0.6}},
}

## Que plano mostra melhor cada momento (§154).
const CLAREZA := {
	"abertura": {"geral": 2.0, "dois": 1.2, "lateral": 1.0},
	"primeiro_contato": {"dois": 1.6, "lateral": 1.3},
	"preparacao": {"close": 1.6, "medio": 1.3, "dois": 0.8},
	"feixe": {"lateral": 1.6, "geral": 1.2, "dois": 1.1},
	"confronto": {"lateral": 1.5, "geral": 1.4, "dois": 1.0},
	"lancamento": {"lateral": 1.4, "dois": 1.2, "acompanhar": 1.0},
	"explosao": {"impacto": 1.7, "geral": 1.3},
	"impacto_energia": {"impacto": 1.4, "dois": 1.1, "lateral": 1.0},
	"golpe": {"dois": 1.4, "medio": 1.1, "lateral": 1.1},
	"investida": {"acompanhar": 1.4, "geral": 1.1},
	"teleporte": {"geral": 1.4, "dois": 1.0},
	"transformacao": {"medio": 1.5, "close": 1.2},
	"vantagem": {"close": 1.5, "medio": 1.2},
	"derrota": {"medio": 1.6, "geral": 1.1, "close": 0.9},
	"retorno": {"medio": 1.5, "close": 1.1},
	"": {"dois": 1.2, "lateral": 1.0, "acompanhar": 1.0, "geral": 0.9, "medio": 0.8},
}


## Mistura estilos com pesos ({"anime": 0.7, "epico": 0.3}).
static func mix(weights: Dictionary) -> Dictionary:
	var total := 0.0
	for k in weights:
		if ESTILOS.has(k):
			total += maxf(float(weights[k]), 0.0)
	if total <= 0.0:
		return ESTILOS.documentario.duplicate(true)
	var out := {"rotulo": "", "pesos": {}}
	var names := []
	for k in weights:
		if not ESTILOS.has(k) or float(weights[k]) <= 0.0:
			continue
		var w := float(weights[k]) / total
		var st: Dictionary = ESTILOS[k]
		names.append("%s %d%%" % [st.rotulo, roundi(w * 100.0)])
		for p in ["min", "max", "antecipa", "eixo", "dolly", "crescente", "limiar"]:
			out[p] = float(out.get(p, 0.0)) + float(st[p]) * w
		for pl in st.pesos:
			out.pesos[pl] = float(out.pesos.get(pl, 0.0)) + float(st.pesos[pl]) * w
	var single := ""
	for k in weights:
		if ESTILOS.has(k) and float(weights[k]) > 0.0:
			single = str(ESTILOS[k].rotulo)
	out.rotulo = " + ".join(names) if names.size() > 1 else single
	return out


# ------------------------------------------------------------------ momentos

## Momentos da cena gravada, em ordem: os sons (o que a simulação fez) mais os que se leem das
## poses — abertura, primeiro contato, preparação de poder, mudança de vantagem.
## Figurantes (torres invocadas, capangas, objetos, civis): aparecem, mas não roubam a cena dos
## protagonistas — seus momentos pesam menos e eles não viram assunto por estarem "ativos".
const FIGURANTES := ["estrutura", "invocacao", "lacaio", "objeto", "civil", "alvo"]


static func _secondary(pb: CinemaPlayback, aid: String) -> bool:
	var e: EntityState = pb.actors.get(aid)
	if e == null:
		return true
	for tg in FIGURANTES:
		if tg in e.tags:
			return true
	return false


static func moments(pb: CinemaPlayback) -> Array:
	var out: Array = [{"t": 0.0, "tipo": "abertura", "ator": "", "peso": 2.0}]
	for m in pb.moments:
		var mm: Dictionary = m.duplicate()
		if not str(mm.get("ator", "")).is_empty() and _secondary(pb, str(mm.ator)):
			mm.peso = float(mm.peso) * 0.5
		out.append(mm)
	var ids := pb.actors.keys().filter(func(a: String) -> bool: return pb.actors[a] != null)
	var mains := ids.filter(func(a: String) -> bool: return not _secondary(pb, a))
	if mains.size() >= 1:
		ids = mains
	var contact := false
	var charging := {}
	var leader := ""
	for smp in pb.samples:
		var a: Dictionary = smp.a
		for aid in ids:
			if not a.has(aid):
				continue
			var r: Array = a[aid]
			var ch := r.size() > 10 and float(r[10]) > 0.5
			if ch and not bool(charging.get(aid, false)):
				out.append({"t": float(smp.t), "tipo": "preparacao", "ator": aid, "peso": 3.0})
			charging[aid] = ch
		if not contact and ids.size() >= 2:
			for i in ids.size():
				for j in range(i + 1, ids.size()):
					if a.has(ids[i]) and a.has(ids[j]) and _flat(a[ids[i]]).distance_to(_flat(a[ids[j]])) < 3.5:
						contact = true
						out.append({"t": float(smp.t), "tipo": "primeiro_contato", "ator": ids[i], "peso": 3.0})
		if ids.size() >= 2:
			var best := ""
			var bi := -1.0
			for aid in ids:
				if a.has(aid) and (a[aid] as Array).size() > 11 and float(a[aid][11]) > bi:
					bi = float(a[aid][11])
					best = aid
			if not leader.is_empty() and best != leader:
				out.append({"t": float(smp.t), "tipo": "vantagem", "ator": best, "peso": 3.5})
			leader = best
	out.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x.t) < float(y.t))
	return out


static func _flat(r: Array) -> Vector3:
	return Vector3(float(r[0]), 0.0, float(r[2]))


# ------------------------------------------------------------------ direção

## Dirige a cena já simulada até o fim. Devolve {planos: [{t0, t1, tipo, sujeito, chaves}], registro}.
static func direct(pb: CinemaPlayback, style: Dictionary, seed_value: int = 0) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 7919 + 13
	var dur := pb.duration()
	var ms := moments(pb)
	var shots := []
	var log := []
	var t := 0.0
	var side := 1.0
	var prev := []
	if pb.has_meta("ad_obst"):
		pb.remove_meta("ad_obst")
	while t < dur - 0.05:
		var u := t / maxf(dur, 0.01)
		var min_l := lerpf(float(style.max), float(style.min), u) if float(style.get("crescente", 0.0)) > 0.5 else float(style.min)
		var max_l := maxf(float(style.max) * (1.0 - 0.6 * u * float(style.get("crescente", 0.0))), min_l + 0.2)
		# Corta um pouco ANTES do próximo momento importante (o novo plano mostra o momento inteiro).
		var end := minf(t + max_l, dur)
		for m in ms:
			if float(m.t) > t + min_l + float(style.antecipa) and float(m.t) < end + float(style.antecipa) and float(m.peso) >= float(style.get("limiar", 2.5)):
				end = float(m.t) - float(style.antecipa)
				break
		if dur - end < min_l * 0.6:
			end = dur
		var pick := _pick(pb, style, ms, t, end, side, prev, rng)
		var best: Dictionary = pick.best
		if best.is_empty():
			break
		# Nenhuma câmera mantém o assunto à vista o trecho inteiro (a luta saiu do quadro, alguém
		# teleportou, passou atrás de uma rocha)? Corta onde ele se perde, se der um plano legível.
		var cut_at := -1.0
		if float(best.get("cobertura", 1.0)) < 0.85 and float(best.get("perde", INF)) - t >= min_l and float(best.perde) < end - 0.3:
			cut_at = float(best.perde)
		elif float(best.get("cobertura", 1.0)) < 0.6 and end - t > min_l + 0.3:
			# A ação é rápida demais para um plano longo (investidas, arremessos): plano mínimo do estilo.
			cut_at = t + min_l
		if cut_at > 0.0:
			end = cut_at
			pick = _pick(pb, style, ms, t, end, side, prev, rng)
			best = pick.best
			if best.is_empty():
				break
		var mom: Dictionary = pick.mom
		var subj: String = pick.subj
		var alts: Array = pick.alts
		# Regra dos 180°: o lado do eixo em que a câmera de fato está. Um plano geral restabelece o
		# eixo; qualquer outro que mude de lado "cruza o eixo" e isso fica registrado.
		best.cruza_eixo = str(best.tipo) != "geral" and float(best.lado_real) * side < 0.0 and not shots.is_empty()
		side = float(best.lado_real)
		# Aproximação lenta durante o plano (épico, drama, anime): segunda chave no fim do plano.
		var dolly := float(style.get("dolly", 0.0))
		var c2: Vector3 = (best.cam as Vector3).lerp(best.alvo as Vector3, dolly)
		if dolly > 0.0 and str(best.tipo) != "acompanhar" and not _inside(pb, c2) and not _blocked(pb, c2, best.alvo):
			var k1: Dictionary = (best.chaves[0] as Dictionary).duplicate()
			k1.t = end
			k1.pos = [c2.x, c2.y, c2.z]
			best.chaves.append(k1)
		shots.append(best)
		alts.sort_custom(func(x: Array, y: Array) -> bool: return float(x[1]) > float(y[1]))
		var who := _name(pb, subj)
		log.append({"t": t, "duracao": end - t, "plano": str(best.tipo), "assunto": who, "momento": str(mom.get("tipo", "")),
			"pontos": float(best.pontos), "motivo": _why(best, mom, who) + (" — cruza o eixo (do lado de cá a visão ficava tapada ou fora do quadro)" if best.cruza_eixo else ""),
			"cruza_eixo": best.cruza_eixo, "alternativas": alts.slice(1, 4)})
		prev.append(str(best.tipo))
		t = end
	return {"planos": shots, "registro": log, "estilo": str(style.get("rotulo", ""))}


## Todas as câmeras candidatas para [t0, t1), com pontos; a melhor e as alternativas.
static func _pick(pb: CinemaPlayback, style: Dictionary, ms: Array, t: float, end: float, side: float, prev: Array, rng: RandomNumberGenerator) -> Dictionary:
	var mom := _moment_in(ms, t, end)
	var subj := _subject(pb, mom, t, end)
	var other := _other(pb, subj, t)
	var best := {}
	var alts := []
	# Dos dois lados do eixo (o lado de lá paga a regra dos 180°, mas salva a luta que encostou na
	# borda) e em cinco ângulos.
	var tries := []
	for kind in PLANOS:
		for sd in [side, -side]:
			for var_ang in [0.0, 25.0, -25.0, 50.0, -50.0]:
				tries.append([kind, sd, var_ang])
	var by_kind := {}
	for tr in tries:
		var kind := str(tr[0])
		var cand := _candidate(pb, kind, subj, other, mom, t, end, float(tr[1]), float(tr[2]))
		if cand.is_empty():
			continue
		var sc := _score(pb, cand, style, mom, prev, side, rng)
		cand.pontos = sc
		by_kind[kind] = maxf(float(by_kind.get(kind, -INF)), sc)
		if best.is_empty() or sc > float(best.pontos):
			best = cand
	# Alternativas do registro: a melhor versão de cada tipo de plano.
	for k in by_kind:
		alts.append([k, by_kind[k]])
	return {"best": best, "alts": alts, "mom": mom, "subj": subj}


static func _moment_in(ms: Array, t0: float, t1: float) -> Dictionary:
	var best := {}
	for m in ms:
		if float(m.t) >= t0 - 0.05 and float(m.t) < t1 and (best.is_empty() or float(m.peso) > float(best.peso)):
			best = m
	return best


## O assunto: quem faz o momento; sem momento, quem está mais ativo (rápido, carregando).
static func _subject(pb: CinemaPlayback, mom: Dictionary, t0: float, t1: float) -> String:
	var aid := str(mom.get("ator", ""))
	if not aid.is_empty() and pb.actors.get(aid) != null:
		return aid
	var pose := pb.pose_at((t0 + t1) * 0.5)
	var best := ""
	var bv := -1.0
	for a in pose:
		var r: Array = pose[a]
		var act := Vector2(float(r[5]), float(r[7])).length() + (5.0 if r.size() > 10 and float(r[10]) > 0.5 else 0.0)
		if _secondary(pb, str(a)):
			act *= 0.05                  # uma torre atirando não vira assunto…
		elif r.size() <= 9 or float(r[9]) < 0.5:
			act += 0.6                   # …um protagonista parado, sim
		else:
			act = -1.0                   # quem ainda não entrou em cena (oculto) não
		if act > bv:
			bv = act
			best = a
	return best if not best.is_empty() else str(pb.actors.keys()[0]) if not pb.actors.is_empty() else ""


static func _other(pb: CinemaPlayback, subj: String, t: float) -> String:
	var pose := pb.pose_at(t)
	if not pose.has(subj):
		return ""
	var sp := _flat(pose[subj])
	var best := ""
	var bd := INF
	for a in pose:
		if a == subj:
			continue
		var d := _flat(pose[a]).distance_to(sp)
		if d < bd:
			bd = d
			best = a
	return best


static func _info(pb: CinemaPlayback, aid: String, t: float) -> Dictionary:
	var pose := pb.pose_at(t)
	if not pose.has(aid):
		return {}
	var r: Array = pose[aid]
	var e: EntityState = pb.actors.get(aid)
	var f := Vector3(float(r[3]), 0.0, float(r[4]))
	return {"pos": Vector3(float(r[0]), float(r[1]), float(r[2])), "frente": f.normalized() if f.length() > 0.01 else Vector3(0, 0, -1),
		"altura": e.height if e != null else 1.8}


## Uma câmera candidata para o trecho [t0, t1): chaves (posição, alvo, campo de visão).
static func _candidate(pb: CinemaPlayback, kind: String, subj: String, other: String, mom: Dictionary, t0: float, t1: float, side: float, ang: float) -> Dictionary:
	var S := _info(pb, subj, t0)
	if S.is_empty():
		return {}
	var h := maxf(float(S.altura), 0.6)
	var sp: Vector3 = S.pos
	var O := _info(pb, other, t0) if not other.is_empty() else {}
	var op: Vector3 = O.pos if not O.is_empty() else sp + (S.frente as Vector3) * 5.0
	var axis := Vector3(op.x - sp.x, 0.0, op.z - sp.z)
	var sep := axis.length()
	axis = axis.normalized() if sep > 0.05 else (S.frente as Vector3)
	var perp := axis.cross(Vector3.UP).normalized() * side
	var mid := (sp + op) * 0.5
	var cam := Vector3.ZERO
	var tgt := Vector3.ZERO
	var key_target := {}
	match kind:
		"geral":
			if O.is_empty() and other.is_empty():
				mid = sp
			cam = mid + perp * maxf(sep * 1.6, 9.0 * h / 1.8 * 1.4) + Vector3.UP * h * 1.6
			tgt = mid + Vector3.UP * h * 0.6
		"dois":
			if other.is_empty():
				return {}
			cam = mid + perp * maxf(sep * 1.15, 4.5 * h / 1.8 * 1.3) + Vector3.UP * h * 0.75
			tgt = mid + Vector3.UP * h * 0.65
		"lateral":
			cam = mid + perp * maxf(sep * 1.4, 6.5) + Vector3.UP * h * 0.5
			tgt = mid + Vector3.UP * h * 0.55
			# Câmera parada que gira para acompanhar (panorâmica): a luta anda e continua no quadro.
			key_target = {"alvo_ator": subj, "altura_alvo": 0.55}
		"medio":
			cam = sp + (S.frente as Vector3) * 3.0 * h / 1.8 * 1.3 + perp * 0.8 + Vector3.UP * h * 0.75
			key_target = {"alvo_ator": subj, "altura_alvo": 0.72}
			tgt = sp + Vector3.UP * h * 0.72
		"close":
			cam = sp + (S.frente as Vector3) * 1.3 * h / 1.8 + perp * 0.35 + Vector3.UP * h * 0.9
			key_target = {"alvo_ator": subj, "altura_alvo": 0.88}
			tgt = sp + Vector3.UP * h * 0.88
		"impacto":
			if not mom.has("pos"):
				return {}
			var fp: Vector3 = mom.pos
			cam = fp + perp * 9.0 - axis * 3.0 + Vector3.UP * 4.0
			tgt = fp + Vector3.UP
		"acompanhar":
			return _tracking(pb, subj, other, t0, t1, side, h)
	if ang != 0.0:
		cam = tgt + (cam - tgt).rotated(Vector3.UP, deg_to_rad(ang))
	cam = _keep_in(pb, cam, tgt)
	var k0 := {"t": t0, "pos": [cam.x, cam.y, cam.z], "fov": FOV[kind], "interp": "suave"}
	if key_target.is_empty():
		k0.alvo = [tgt.x, tgt.y, tgt.z]
	else:
		k0.merge(key_target)
	# De que lado do eixo entre os dois a câmera ficou (+1 = o lado `side` do plano anterior).
	var real := signf((cam - sp).dot(axis.cross(Vector3.UP))) if sep > 0.05 else side
	return {"tipo": kind, "sujeito": subj, "outro": other, "t0": t0, "t1": t1, "chaves": [k0], "cam": cam, "alvo": tgt, "lado": real if kind == "geral" else side,
		"lado_real": real}


## Câmera que segue o assunto por trás e de lado, mirando quem está à frente. A direção "de trás"
## é suavizada (o assunto vira o rosto a todo instante numa luta); um salto grande do assunto entre
## duas chaves (teleporte, investida) vira um corte seco em vez de a câmera varrer o cenário.
static func _tracking(pb: CinemaPlayback, subj: String, other: String, t0: float, t1: float, side: float, h: float) -> Dictionary:
	var keys := []
	var t := t0
	var first := Vector3.ZERO
	var fs := Vector3.ZERO
	var last_p := Vector3.INF
	while t <= t1 + 0.001:
		var S := _info(pb, subj, t)
		if S.is_empty():
			break
		var sp: Vector3 = S.pos
		var jumped := last_p != Vector3.INF and sp.distance_to(last_p) > 4.0
		fs = S.frente if fs == Vector3.ZERO or jumped else (fs * 0.65 + (S.frente as Vector3) * 0.35)
		fs = fs.normalized() if fs.length() > 0.01 else Vector3(0, 0, -1)
		var perp := fs.cross(Vector3.UP).normalized() * side
		var cam: Vector3 = sp - fs * 3.0 * h / 1.8 * 1.3 + perp * 0.9 + Vector3.UP * h * 0.9
		var aim := sp + Vector3.UP * h * 0.7
		cam = _keep_in(pb, cam, aim)
		# Encostado numa parede: a câmera chega mais perto em vez de entrar nela.
		var pull := 0
		while (_inside(pb, cam) or _blocked(pb, cam, aim)) and pull < 5:
			cam = aim + (cam - aim) * 0.72
			pull += 1
		if keys.is_empty():
			first = cam
		if jumped:
			keys[-1].interp = "constante"
		var k := {"t": t, "pos": [cam.x, cam.y, cam.z], "fov": FOV.acompanhar, "interp": "linear", "alvo_ator": other if not other.is_empty() else subj, "altura_alvo": 0.6}
		keys.append(k)
		last_p = sp
		t += 0.3
	if keys.is_empty():
		return {}
	var S0 := _info(pb, subj, t0)
	return {"tipo": "acompanhar", "sujeito": subj, "outro": other, "t0": t0, "t1": t1, "chaves": keys, "cam": first,
		"alvo": (S0.pos as Vector3) + Vector3.UP * h * 0.7, "lado": side, "lado_real": side}


static func _score(pb: CinemaPlayback, c: Dictionary, style: Dictionary, mom: Dictionary, prev: Array, side: float, rng: RandomNumberGenerator) -> float:
	var kind := str(c.tipo)
	var clar: Dictionary = CLAREZA.get(str(mom.get("tipo", "")), CLAREZA[""])
	var sc := float(style.pesos.get(kind, 0.8)) * float(clar.get(kind, 0.6))
	var cam: Vector3 = c.cam
	var tgt: Vector3 = c.alvo
	# Obstáculos: entre a câmera e o assunto, ou a câmera dentro de algo / fora da arena.
	if _blocked(pb, cam, tgt) or _inside(pb, cam):
		sc -= 5.0
	# O plano inteiro, não só o começo: o assunto (e, nos planos de dois, o outro) continua no quadro,
	# perto o bastante e sem nada na frente enquanto o plano dura?
	var cov := _coverage(pb, c)
	c.cobertura = cov.assunto
	c.perde = cov.perde
	sc -= 4.0 * (1.0 - float(cov.assunto)) + 1.5 * (1.0 - float(cov.outro)) + 5.0 * float(cov.camera_dentro)
	if Vector2(cam.x, cam.z).length() > pb.world.arena_radius + 14.0:
		sc -= 2.0
	# Composição: num plano de dois, os dois cabem no quadro.
	if kind in ["dois", "lateral"] and not str(c.get("outro", "")).is_empty():
		var O := _info(pb, str(c.outro), float(c.t0))
		var S := _info(pb, str(c.sujeito), float(c.t0))
		if not O.is_empty() and not S.is_empty():
			var fwd := (tgt - cam).normalized()
			var half := deg_to_rad(float(FOV[kind]) * 0.5) * 1.5
			for p in [S.pos, O.pos]:
				if fwd.angle_to(((p as Vector3) + Vector3.UP - cam).normalized()) > half:
					sc -= 1.5
			if _blocked(pb, cam, (O.pos as Vector3) + Vector3.UP):
				sc -= 2.0
	# Continuidade: não pular o eixo (regra dos 180°) sem um plano geral para restabelecer.
	if kind != "geral" and float(c.get("lado_real", side)) * side < 0.0:
		sc -= 1.2 * float(style.eixo)
	# Repetição.
	if not prev.is_empty() and prev[-1] == kind:
		sc -= 0.5
	if prev.size() >= 2 and prev[-1] == kind and prev[-2] == kind:
		sc -= 0.9
	return sc + rng.randf_range(0.0, 0.25)


## Quanto do plano o assunto fica visível: amostras a cada 0,5 s (posição da câmera interpolada nas
## chaves; mira fixa ou presa ao ator). Também: quando ele se perde pela primeira vez e que fração
## das chaves põe a câmera dentro de algo.
static func _coverage(pb: CinemaPlayback, c: Dictionary) -> Dictionary:
	var kind := str(c.tipo)
	var keys: Array = c.chaves
	var t0 := float(c.t0)
	var t1 := float(c.t1)
	var n := clampi(int(ceilf((t1 - t0) / 0.5)), 1, 24)
	var want_other := kind in ["geral", "dois", "lateral"] and not str(c.get("outro", "")).is_empty()
	var half := deg_to_rad(float(FOV.get(kind, 50.0)) * 0.5) * 1.45
	# Longe demais o assunto vira um pontinho: limite por tipo de plano (a mira presa ao ator não
	# salva um plano médio de quem correu 15 m para longe).
	var far := float(LONGE.get(kind, 20.0))
	var vs := 0
	var vo := 0
	var inside_s := 0
	var lost := INF
	for i in n + 1:
		var t := lerpf(t0, t1, float(i) / n)
		var cam := _cam_at(keys, t)
		var bodies := _bodies(pb, t)
		if _inside(pb, cam) or _in_body(bodies, cam, ""):
			inside_s += 1
		var aim := _aim_at(pb, keys, t)
		var fwd := (aim - cam).normalized()
		var S := _info(pb, str(c.sujeito), t)
		var ok := not S.is_empty() and _sees(pb, cam, fwd, half, far, (S.pos as Vector3) + Vector3.UP * float(S.altura) * 0.6) \
			and not _body_blocks(bodies, cam, (S.pos as Vector3) + Vector3.UP * float(S.altura) * 0.6, str(c.sujeito)) \
			and not _too_near(bodies, cam, str(c.sujeito), float(PERTO.get(kind, 2.0)))
		if ok:
			vs += 1
		elif lost == INF and i > 0:
			lost = t
		if want_other:
			var O := _info(pb, str(c.outro), t)
			if not O.is_empty() and _sees(pb, cam, fwd, half, far, (O.pos as Vector3) + Vector3.UP * float(O.altura) * 0.6):
				vo += 1
	var inside := 0
	for k in keys:
		if _inside(pb, Vector3(float(k.pos[0]), float(k.pos[1]), float(k.pos[2]))):
			inside += 1
	return {"assunto": float(vs) / (n + 1), "outro": float(vo) / (n + 1) if want_other else 1.0, "perde": lost,
		"camera_dentro": maxf(float(inside) / maxf(keys.size(), 1), float(inside_s) / (n + 1))}


## Os corpos em t como cápsulas verticais [id, base, altura]: um ator na frente tapa o outro, e a
## câmera não pode ficar dentro de ninguém (o plano médio de quem luta colado no adversário).
static func _bodies(pb: CinemaPlayback, t: float) -> Array:
	var out := []
	var pose := pb.pose_at(t)
	for aid in pose:
		var r: Array = pose[aid]
		var e: EntityState = pb.actors.get(aid)
		out.append([str(aid), Vector3(float(r[0]), float(r[1]), float(r[2])), e.height if e != null else 1.8])
	return out


const CORPO_RAIO := 0.42


## Alguém colado na lente enche o quadro: o assunto mais perto que o mínimo do plano, ou qualquer
## outro a menos de 1,4 m.
static func _too_near(bodies: Array, cam: Vector3, subj: String, min_subj: float) -> bool:
	for b in bodies:
		var base: Vector3 = b[1]
		if cam.y > base.y + float(b[2]) + 0.4:
			continue
		var d := Vector2(cam.x - base.x, cam.z - base.z).length()
		if d < (min_subj if str(b[0]) == subj else 1.4):
			return true
	return false


static func _in_body(bodies: Array, p: Vector3, except: String) -> bool:
	for b in bodies:
		if str(b[0]) == except:
			continue
		var base: Vector3 = b[1]
		if p.y > base.y - 0.2 and p.y < base.y + float(b[2]) + 0.2 and Vector2(p.x - base.x, p.z - base.z).length() < CORPO_RAIO + 0.45:
			return true
	return false


static func _body_blocks(bodies: Array, a: Vector3, b: Vector3, target: String) -> bool:
	for bd in bodies:
		if str(bd[0]) == target:
			continue
		var base: Vector3 = bd[1]
		var top := base + Vector3.UP * float(bd[2])
		var cp := Geometry3D.get_closest_points_between_segments(a, b, base, top)
		if (cp[0] as Vector3).distance_to(cp[1]) < CORPO_RAIO:
			return true
	return false


static func _sees(pb: CinemaPlayback, cam: Vector3, fwd: Vector3, half: float, far: float, p: Vector3) -> bool:
	var d := p - cam
	if d.length() > far or d.length() < 0.3:
		return false
	if fwd.angle_to(d.normalized()) > half:
		return false
	return not _blocked(pb, cam, p)


static func _cam_at(keys: Array, t: float) -> Vector3:
	var a: Dictionary = keys[0]
	var b: Dictionary = keys[0]
	for k in keys:
		if float(k.t) <= t:
			a = k
			b = k
		else:
			b = k
			break
	var pa := Vector3(float(a.pos[0]), float(a.pos[1]), float(a.pos[2]))
	var pb_ := Vector3(float(b.pos[0]), float(b.pos[1]), float(b.pos[2]))
	var span := float(b.t) - float(a.t)
	if span <= 0.001 or str(a.get("interp", "")) == "constante":
		return pa
	return pa.lerp(pb_, CinemaTimeline.curve((t - float(a.t)) / span, str(a.get("interp", "suave"))))


static func _aim_at(pb: CinemaPlayback, keys: Array, t: float) -> Vector3:
	var k: Dictionary = keys[0]
	for kk in keys:
		if float(kk.t) <= t:
			k = kk
	if k.has("alvo_ator"):
		var I := _info(pb, str(k.alvo_ator), t)
		if not I.is_empty():
			return (I.pos as Vector3) + Vector3.UP * float(I.altura) * float(k.get("altura_alvo", 0.6))
	var a: Array = k.get("alvo", [0, 1, 0])
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


## Luta encostada na borda: a câmera chega mais perto do assunto em vez de ficar atrás das rochas
## ou dentro do barranco que cerca a arena; se nem assim couber, encosta no limite.
static func _keep_in(pb: CinemaPlayback, cam: Vector3, tgt: Vector3) -> Vector3:
	var lim := pb.world.arena_radius - 1.5
	var tries := 0
	while Vector2(cam.x, cam.z).length() > lim and tries < 8:
		cam = tgt + (cam - tgt) * 0.85
		tries += 1
	var r := Vector2(cam.x, cam.z).length()
	if r > lim:
		cam.x *= lim / r
		cam.z *= lim / r
	return cam


## Altura do chão como o palco o desenha: plano na arena, subindo em barranco depois da borda
## (ArenaBuilder._ground começa a subir 1 m além do raio, 0,35 m por metro, mais até 0,4 m).
static func _ground_vis(pb: CinemaPlayback, x: float, z: float) -> float:
	var g := pb.world.ground_at(x, z)
	var R := float(pb.arena.get("raio", 1.0e9))
	var r := Vector2(x, z).length()
	if r > R + 1.0:
		g = maxf(g, (r - (R + 1.0)) * 0.35 + 0.4)
	return g


## Volumes que a câmera não atravessa além das colisões da arena: a borda de rochas e a decoração
## maior (rochas, arvoretas), como elipsoides [centro, raio horizontal, raio vertical] — os mesmos
## tamanhos que o palco desenha.
static func _soft_obstacles(pb: CinemaPlayback) -> Array:
	if pb.has_meta("ad_obst"):
		return pb.get_meta("ad_obst")
	var out := []
	for d in pb.arena.get("borda", []):
		var s := float(d.get("escala", 1.0))
		out.append([Vector3(float(d.pos[0]), 0.0, float(d.pos[2])), s + 0.3, s * 0.75 + 0.3])
	for d in pb.arena.get("decoracao", []):
		var s := float(d.get("escala", 1.0))
		match str(d.get("tipo", "")):
			"rocha":
				out.append([Vector3(float(d.pos[0]), 0.0, float(d.pos[2])), 0.4 * s + 0.15, 0.24 * s + 0.15])
			"arvore_pequena":
				out.append([Vector3(float(d.pos[0]), 0.8 * s, float(d.pos[2])), 0.8 * s + 0.2, 1.04 * s + 0.2])
	pb.set_meta("ad_obst", out)
	return out


## Algum obstáculo corta o segmento de `a` a `b`? Caixas e elipsoides de forma exata; cilindros e o
## chão por amostras. O último 0,3 m perto de `b` (o assunto) não conta.
static func _blocked(pb: CinemaPlayback, a: Vector3, b: Vector3) -> bool:
	var L := a.distance_to(b)
	if L < 0.4:
		return false
	var e := a.lerp(b, (L - 0.3) / L)
	var w := pb.world
	for st in w.statics:
		match str(st.get("tipo", "")):
			"caixa":
				var bb: AABB = st.aabb
				if bb.grow(0.15).intersects_segment(a, e) != null:
					return true
			"cilindro":
				var base: Vector3 = st.base
				var r := float(st.raio) + 0.15
				if Geometry2D.segment_intersects_circle(Vector2(a.x, a.z), Vector2(e.x, e.z), Vector2(base.x, base.z), r) < 0.0 \
						and Vector2(a.x - base.x, a.z - base.z).length() > r:
					continue
				var n := clampi(int(L / 0.4), 2, 120)
				for k in range(0, n + 1):
					var p := a.lerp(e, float(k) / n)
					if p.y >= base.y - 0.1 and p.y <= base.y + float(st.altura) + 0.1 and Vector2(p.x - base.x, p.z - base.z).length() < r:
						return true
	for o in _soft_obstacles(pb):
		# O volume desenhado é menor que o de segurança da câmera; e uma rocha em que o próprio
		# assunto encosta não "tapa" o assunto.
		var rh := float(o[1]) - 0.3
		var rv := float(o[2]) - 0.3
		var db: Vector3 = b - (o[0] as Vector3)
		if (db.x * db.x + db.z * db.z) / ((rh + 0.6) * (rh + 0.6)) + db.y * db.y / ((rv + 0.6) * (rv + 0.6)) < 1.0:
			continue
		if _segment_hits_ellipsoid(a, e, o[0], rh * 0.92, rv * 0.92):
			return true
	var m := clampi(int(L / 1.0), 1, 80)
	for k in range(1, m + 1):
		var p := a.lerp(e, float(k) / m)
		if p.y < _ground_vis(pb, p.x, p.z) + 0.2:
			return true
	return false


static func _segment_hits_ellipsoid(a: Vector3, b: Vector3, c: Vector3, rh: float, rv: float) -> bool:
	var s := Vector3(1.0 / rh, 1.0 / rv, 1.0 / rh)
	var p := (a - c) * s
	var d := (b - a) * s
	var dd := d.dot(d)
	if dd < 1e-9:
		return p.length_squared() < 1.0
	var u := clampf(-p.dot(d) / dd, 0.0, 1.0)
	return (p + d * u).length_squared() < 1.0


static func _inside(pb: CinemaPlayback, p: Vector3) -> bool:
	var w := pb.world
	for st in w.statics:
		match str(st.get("tipo", "")):
			"caixa":
				var bb: AABB = st.aabb
				if bb.grow(0.15).has_point(p):
					return true
			"cilindro":
				var base: Vector3 = st.base
				if p.y >= base.y - 0.1 and p.y <= base.y + float(st.altura) + 0.1 and Vector2(p.x - base.x, p.z - base.z).length() < float(st.raio) + 0.15:
					return true
	for o in _soft_obstacles(pb):
		var d: Vector3 = p - (o[0] as Vector3)
		if (d.x * d.x + d.z * d.z) / (float(o[1]) * float(o[1])) + d.y * d.y / (float(o[2]) * float(o[2])) < 1.0:
			return true
	return p.y < _ground_vis(pb, p.x, p.z) + 0.2


static func _name(pb: CinemaPlayback, aid: String) -> String:
	for a in pb.scene.get("atores", []):
		if str(a.id) == aid:
			return str(a.get("nome", aid))
	return aid


static func _why(c: Dictionary, mom: Dictionary, who: String) -> String:
	var m := str(mom.get("tipo", ""))
	var what: String = {"abertura": "abrir a cena mostrando onde todos estão", "primeiro_contato": "o primeiro contato", "preparacao": "%s preparando o poder" % who,
		"feixe": "o feixe de %s" % who, "confronto": "o confronto de energia", "lancamento": "o disparo de %s" % who, "explosao": "a explosão",
		"impacto_energia": "o impacto", "golpe": "o golpe de %s" % who, "investida": "a investida de %s" % who, "teleporte": "o teleporte de %s" % who,
		"transformacao": "a transformação de %s" % who, "vantagem": "%s passa à frente" % who, "derrota": "%s cai" % who, "retorno": "%s se levanta" % who}.get(m, "acompanhar %s" % who)
	return "%s para %s" % [str(PLANOS.get(str(c.tipo), c.tipo)).capitalize(), what]


# ------------------------------------------------------------------ aplicar na cena

## Troca a direção automática anterior pela nova: trilhas de câmera e uma trilha de cortes
## (marcadas "auto", editáveis como qualquer outra) e o registro das decisões na cena.
static func apply(sc: Dictionary, result: Dictionary) -> Dictionary:
	sc.trilhas = (sc.get("trilhas", []) as Array).filter(func(tr: Dictionary) -> bool: return not bool(tr.get("auto", false)))
	var cut := CinemaModel.add_track(sc, "corte", "Cortes automáticos — %s" % result.get("estilo", ""))
	cut.auto = true
	# A trilha de cortes automática vem primeiro: vence cortes manuais antigos (que continuam lá).
	sc.trilhas.erase(cut)
	sc.trilhas.insert(0, cut)
	var i := 0
	for shot in result.planos:
		i += 1
		var cam := CinemaModel.add_track(sc, "camera", "Auto %d: %s" % [i, PLANOS.get(str(shot.tipo), shot.tipo)])
		cam.auto = true
		for k in shot.chaves:
			CinemaModel.add_key(cam, k)
		CinemaModel.add_clip(cut, {"inicio": float(shot.t0), "duracao": maxf(float(shot.t1) - float(shot.t0), 0.05), "camera": cam.id})
	sc.direcao_auto = {"estilo": result.get("estilo", ""), "registro": result.registro, "planos": (result.planos as Array).size()}
	return cut


## Tudo de uma vez: simula a cena até o fim (gravando), dirige e aplica.
static func direct_scene(reg: ContentRegistry, project: Dictionary, scene_index: int, style: Dictionary, seed_value: int = 0) -> Dictionary:
	var pb := CinemaPlayback.new(reg, project, scene_index)
	pb.reset()
	pb.simulate_to(pb.duration())
	var res := direct(pb, style, seed_value)
	apply(pb.scene, res)
	pb.dispose()
	return res
