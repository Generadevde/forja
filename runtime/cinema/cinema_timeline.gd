class_name CinemaTimeline
extends RefCounted
## Avaliação da timeline do Cinema (§143–144) num instante t, sem estado:
## trilhas DIRETAMENTE AVALIÁVEIS (câmera, cortes, luz, textos, falas) dão o mesmo resultado
## em qualquer ordem de busca. As trilhas de ator mexem na simulação e ficam com o
## CinemaDirector (que só as executa andando para a frente).


## Curva de interpolação (§148): u em 0..1 → 0..1.
static func curve(u: float, kind: String) -> float:
	var x := clampf(u, 0.0, 1.0)
	match kind:
		"constante": return 0.0
		"linear": return x
		"entrada": return x * x
		"saida": return 1.0 - (1.0 - x) * (1.0 - x)
		"entrada_saida": return x * x * x * (x * (x * 6.0 - 15.0) + 10.0)
		_: return x * x * (3.0 - 2.0 * x)      # suave


## Par de chaves ao redor de t e o fator já com a curva da chave de SAÍDA (a da esquerda).
static func bracket(keys: Array, t: float) -> Array:
	if keys.is_empty():
		return []
	if t <= float(keys[0].t):
		return [keys[0], keys[0], 0.0]
	for i in range(1, keys.size()):
		var b: Dictionary = keys[i]
		if t < float(b.t):
			var a: Dictionary = keys[i - 1]
			var span := maxf(float(b.t) - float(a.t), 0.0001)
			return [a, b, curve((t - float(a.t)) / span, str(a.get("interp", "suave")))]
	var last: Dictionary = keys[-1]
	return [last, last, 0.0]


static func v3(a: Variant, fallback: Vector3 = Vector3.ZERO) -> Vector3:
	if a is Array and (a as Array).size() >= 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return fallback


static func num(a: Dictionary, b: Dictionary, k: String, u: float, fallback: float) -> float:
	return lerpf(float(a.get(k, fallback)), float(b.get(k, a.get(k, fallback))), u)


## Câmera ativa em t: o clipe de corte que cobre t (trilha de cortes tocando) ou a primeira
## trilha de câmera que toca.
static func active_camera(sc: Dictionary, t: float) -> Dictionary:
	var tracks := CinemaModel.audible_tracks(sc)
	var cams := tracks.filter(func(tr: Dictionary) -> bool: return str(tr.tipo) == "camera" and not (tr.get("chaves", []) as Array).is_empty())
	if cams.is_empty():
		return {}
	for tr in tracks:
		if str(tr.tipo) != "corte":
			continue
		for c in tr.get("clipes", []):
			if t >= float(c.inicio) and t < CinemaModel.clip_end(c):
				for cam in cams:
					if str(cam.id) == str(c.get("camera", "")):
						return cam
	return cams[0]


## Pose da câmera {pos, alvo, fov, camera}. `actor_pos` dá a posição de um ator (id) agora.
static func camera_at(sc: Dictionary, t: float, actor_pos: Callable) -> Dictionary:
	var cam := active_camera(sc, t)
	if cam.is_empty():
		return {}
	var br := bracket(cam.chaves, t)
	var a: Dictionary = br[0]
	var b: Dictionary = br[1]
	var u: float = br[2]
	var pos := v3(a.get("pos")).lerp(v3(b.get("pos", a.get("pos"))), u)
	var ta := _target(a, actor_pos)
	var tb := _target(b, actor_pos)
	return {"pos": pos, "alvo": ta.lerp(tb, u), "fov": clampf(num(a, b, "fov", u, 50.0), 5.0, 140.0), "camera": str(cam.id)}


static func _target(k: Dictionary, actor_pos: Callable) -> Vector3:
	if not str(k.get("alvo_ator", "")).is_empty():
		var r: Variant = actor_pos.call(str(k.alvo_ator))
		if r is Dictionary and not (r as Dictionary).is_empty():
			var d: Dictionary = r
			return (d.pos as Vector3) + Vector3.UP * float(d.altura) * float(k.get("altura_alvo", 0.8))
	return v3(k.get("alvo"), Vector3(0, 1, 0))


## Luz {sol, cor_sol, ambiente, exposicao} ou vazio (sem trilha de luz = a do cenário).
static func light_at(sc: Dictionary, t: float) -> Dictionary:
	for tr in CinemaModel.audible_tracks(sc):
		if str(tr.tipo) != "luz" or (tr.get("chaves", []) as Array).is_empty():
			continue
		var br := bracket(tr.chaves, t)
		var a: Dictionary = br[0]
		var b: Dictionary = br[1]
		var u: float = br[2]
		var ca := Color.html(str(a.get("cor_sol", "#fff1dc")))
		var cb := Color.html(str(b.get("cor_sol", a.get("cor_sol", "#fff1dc"))))
		return {"sol": num(a, b, "sol", u, 1.0), "cor_sol": ca.lerp(cb, u), "ambiente": num(a, b, "ambiente", u, 0.55), "exposicao": num(a, b, "exposicao", u, 1.0)}
	return {}


## Textos e falas visíveis em t: [{texto, estilo, alpha, quem?}]. Fade de 0,35 s nas pontas.
## `placeholders`: mostra "(escreva a fala)" nas falas provisórias vazias (só na prévia).
static func texts_at(sc: Dictionary, t: float, placeholders: bool = true) -> Array:
	var out := []
	for tr in CinemaModel.audible_tracks(sc):
		var tt := str(tr.tipo)
		if tt != "texto" and tt != "dialogo":
			continue
		for c in tr.get("clipes", []):
			if t < float(c.inicio) or t >= CinemaModel.clip_end(c):
				continue
			var fade := minf(0.35, float(c.duracao) * 0.25)
			var alpha := minf(1.0, minf((t - float(c.inicio)) / maxf(fade, 0.001), (CinemaModel.clip_end(c) - t) / maxf(fade, 0.001)))
			if tt == "texto":
				out.append({"texto": str(c.get("texto", "")), "estilo": str(c.get("estilo", "legenda")), "alpha": alpha})
			else:
				var a := CinemaModel.actor(sc, str(c.get("ator", "")))
				var txt := str(c.get("texto", ""))
				if txt.is_empty():
					if not placeholders or not bool(c.get("provisorio", false)):
						continue            # fala vazia não vai para o vídeo
					txt = "(escreva a fala)"
				out.append({"texto": txt, "estilo": "fala", "quem": str(a.get("nome", "?")), "alpha": alpha, "ator": str(c.get("ator", ""))})
	return out


## Quem fala em t (para o ator olhar o destinatário e para o diretor saber quem destacar).
static func speaking_at(sc: Dictionary, t: float) -> Array:
	var out := []
	for tr in CinemaModel.audible_tracks(sc):
		if str(tr.tipo) != "dialogo":
			continue
		for c in tr.get("clipes", []):
			if t >= float(c.inicio) and t < CinemaModel.clip_end(c):
				out.append(c)
	return out


## Legendas da cena no formato SRT (§174), a partir dos textos de legenda e das falas.
static func to_srt(sc: Dictionary, offset: float = 0.0, start_index: int = 1) -> String:
	var items := []
	for tr in CinemaModel.audible_tracks(sc):
		var tt := str(tr.tipo)
		for c in tr.get("clipes", []):
			if tt == "dialogo":
				var a := CinemaModel.actor(sc, str(c.get("ator", "")))
				if not str(c.get("texto", "")).is_empty():
					items.append([float(c.inicio), CinemaModel.clip_end(c), "%s: %s" % [a.get("nome", "?"), c.texto]])
			elif tt == "texto" and str(c.get("estilo", "")) in ["legenda", "local"] and not str(c.get("texto", "")).is_empty():
				items.append([float(c.inicio), CinemaModel.clip_end(c), str(c.texto)])
	items.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var lines := PackedStringArray()
	var n := start_index
	for it in items:
		lines.append(str(n))
		lines.append("%s --> %s" % [_srt_time(float(it[0]) + offset), _srt_time(float(it[1]) + offset)])
		lines.append(str(it[2]))
		lines.append("")
		n += 1
	return "\n".join(lines)


static func _srt_time(t: float) -> String:
	var ms := roundi(maxf(t, 0.0) * 1000.0)
	return "%02d:%02d:%02d,%03d" % [ms / 3600000, (ms / 60000) % 60, (ms / 1000) % 60, ms % 1000]
