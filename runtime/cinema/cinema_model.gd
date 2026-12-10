class_name CinemaModel
extends RefCounted
## FORJA Cinema (anexo V, §140–143) — os dados de uma produção, sem nada de cena 3D.
##
## Uma produção é uma definição da biblioteca (tipo "cinematica"): várias cenas, cada uma com
## cenário, atores (personagens da biblioteca, com a versão congelada no projeto), trilhas e
## clipes. Tudo é JSON; a reprodução (CinemaPlayback) e a tela (CinemaStudio) só leem isto.
##
## Trilhas (Etapa 1–2):
##   camera  — quadros-chave {t, pos, alvo | alvo_ator, altura_alvo, fov, interp}
##   corte   — clipes {inicio, duracao, camera: id da trilha de câmera}
##   ator    — clipes {inicio, duracao, ator, acao, ...parâmetros}  (comandos de alto nível)
##   dialogo — clipes {inicio, duracao, ator, texto, para}
##   texto   — clipes {inicio, duracao, texto, estilo: titulo|legenda|local|creditos}
##   luz     — quadros-chave {t, sol, cor_sol, ambiente, exposicao, interp}
##
## Contextos (§141): só "laboratorio" (cópias isoladas) roda nesta etapa; nada muda o universo.

const VERSAO := 1
const TRILHAS := ["camera", "corte", "ator", "dialogo", "texto", "luz"]
const TRILHA_ROTULO := {"camera": "Câmera", "corte": "Cortes", "ator": "Ator", "dialogo": "Diálogo", "texto": "Texto", "luz": "Luz"}
const TRILHA_CHAVES := ["camera", "luz"]          # trilhas de quadros-chave (o resto tem clipes)
const INTERP := ["constante", "linear", "suave", "entrada", "saida", "entrada_saida"]
const INTERP_ROTULO := {"constante": "constante", "linear": "linear", "suave": "suave", "entrada": "entrada suave", "saida": "saída suave", "entrada_saida": "entrada e saída suaves"}
const ESTILOS_TEXTO := ["titulo", "legenda", "local", "creditos"]
const CONTEXTOS := ["laboratorio", "reconstituicao", "alternativa", "canonico"]
const CONTEXTO_ROTULO := {"laboratorio": "Laboratório (isolado)", "reconstituicao": "Reconstituição", "alternativa": "Realidade alternativa", "canonico": "Acontecimento canônico"}
const BIOMAS := ["cidade", "ruinas", "bosque", "deserto", "geleira", "vulcanico"]
const BIOMA_ROTULO := {"cidade": "Metrópole", "ruinas": "Ruínas", "bosque": "Floresta", "deserto": "Deserto", "geleira": "Geleira", "vulcanico": "Região vulcânica"}

## Comandos de ator (§145). "logica": mexe na simulação; os outros só na apresentação.
const ACOES := {
	"posicionar": {"rotulo": "Posicionar", "params": ["pos", "frente_graus"], "logica": true},
	"caminhar_ate": {"rotulo": "Caminhar até", "params": ["destino", "alvo_ator", "parar_a"], "logica": true},
	"correr_ate": {"rotulo": "Correr até", "params": ["destino", "alvo_ator", "parar_a"], "logica": true},
	"virar_para": {"rotulo": "Virar para", "params": ["destino", "alvo_ator"], "logica": true},
	"saltar": {"rotulo": "Saltar", "params": [], "logica": true},
	"usar_poder": {"rotulo": "Usar poder", "params": ["aplicacao", "segurar", "alvo_ator", "destino"], "logica": true},
	"golpear": {"rotulo": "Golpear", "params": ["alvo_ator"], "logica": true},
	"aguardar": {"rotulo": "Aguardar", "params": [], "logica": true},
	"ia_combate": {"rotulo": "IA de combate (luta de verdade)", "params": [], "logica": true},
	"desaparecer": {"rotulo": "Desaparecer", "params": [], "logica": false},
	# Etapa 2 — direção de personagens (§145–149, §159): rosto, corpo e objetos.
	"expressao": {"rotulo": "Expressão", "params": ["emocao"], "logica": false},
	"pose": {"rotulo": "Pose / gesto", "params": ["pose"], "logica": false},
	"pegar_item": {"rotulo": "Pegar objeto (o mais perto)", "params": [], "logica": true},
	"soltar_item": {"rotulo": "Soltar objeto", "params": [], "logica": true},
	"entregar_item": {"rotulo": "Entregar objeto", "params": ["alvo_ator"], "logica": true},
	"voar_ate": {"rotulo": "Voar até", "params": ["destino", "alvo_ator", "altura"], "logica": true},
}

## Emoções do rosto (as mesmas expressões do corpo, Anexo IV §90).
const EMOCOES := ["neutra", "alegria", "raiva", "medo", "pavor", "determinacao", "dor", "surpresa", "confianca", "tristeza", "concentracao"]
const EMOCAO_ROTULO := {"neutra": "neutra", "alegria": "alegria", "raiva": "raiva", "medo": "medo", "pavor": "pavor", "determinacao": "determinação",
	"dor": "dor", "surpresa": "surpresa", "confianca": "confiança", "tristeza": "tristeza", "concentracao": "concentração"}
## Poses e gestos (corpo inteiro ou só braços). Só apresentação: não mexem na simulação.
const POSES := {"sentar": "Sentado", "ajoelhar": "Ajoelhado", "bracos_cruzados": "Braços cruzados", "apontar": "Apontando",
	"acenar": "Acenando", "punho_erguido": "Punho erguido", "maos_na_cabeca": "Mãos na cabeça", "heroica": "Pose heroica",
	"reverencia": "Reverência", "guarda": "Guarda (defesa)"}


# ------------------------------------------------------------------ criação

static func new_project(nome: String, universo: String = "base:universo.exemplos") -> Dictionary:
	var d := DefTypes.new_def("cinematica", nome)
	d.cinema_versao = VERSAO
	d.universo = universo
	d.genero = ""
	d.estilo_visual = ""
	d.contexto = "laboratorio"
	d.config = {"fps": 30, "resolucao": [1280, 720], "qualidade": "final", "formato": "avi"}
	d.elenco = {}            # def_id -> cópia congelada da definição (§182)
	d.cenas = []
	d.exportacoes = []
	return d


static func new_scene(nome: String, duracao: float = 10.0, bioma: String = "cidade") -> Dictionary:
	return {"id": _short_id(), "nome": nome, "duracao": maxf(duracao, 1.0),
		"cenario": {"tipo": "arena", "bioma": bioma, "seed": "cena-" + _short_id()},
		"atores": [], "trilhas": [], "marcadores": []}


static func _short_id() -> String:
	return ForjaUUID.v4().substr(0, 8)


static func add_scene(p: Dictionary, sc: Dictionary) -> Dictionary:
	(p.cenas as Array).append(sc)
	return sc


## Ator = personagem da biblioteca posto na cena. A definição usada fica congelada no projeto
## (mudar o personagem depois na biblioteca não muda um filme antigo sem você pedir).
static func add_actor(p: Dictionary, sc: Dictionary, def: Dictionary, pos: Vector3 = Vector3.ZERO, team: int = 0, frente_graus: float = 0.0) -> Dictionary:
	var did := str(def.get("id", ""))
	if not p.elenco.has(did):
		p.elenco[did] = def.duplicate(true)
	var n := 1
	for a in sc.atores:
		if str(a.def) == did:
			n += 1
	var a := {"id": _short_id(), "def": did, "nome": str(def.get("nome", "?")) + ("" if n == 1 else " %d" % n),
		"pos": [pos.x, pos.y, pos.z], "frente_graus": frente_graus, "equipe": team}
	(sc.atores as Array).append(a)
	return a


static func actor(sc: Dictionary, aid: String) -> Dictionary:
	for a in sc.get("atores", []):
		if str(a.id) == aid:
			return a
	return {}


static func remove_actor(sc: Dictionary, aid: String) -> void:
	sc.atores = (sc.atores as Array).filter(func(a: Dictionary) -> bool: return str(a.id) != aid)
	for tr in sc.trilhas:
		tr.clipes = (tr.get("clipes", []) as Array).filter(func(c: Dictionary) -> bool: return str(c.get("ator", "")) != aid)
		for k in tr.get("chaves", []):
			if str(k.get("alvo_ator", "")) == aid:
				k.erase("alvo_ator")


static func add_track(sc: Dictionary, tipo: String, nome: String = "") -> Dictionary:
	var tr := {"id": _short_id(), "tipo": tipo, "nome": nome if not nome.is_empty() else str(TRILHA_ROTULO.get(tipo, tipo)),
		"bloqueada": false, "silenciada": false, "isolada": false}
	if tipo in TRILHA_CHAVES:
		tr.chaves = []
	else:
		tr.clipes = []
	(sc.trilhas as Array).append(tr)
	return tr


static func track(sc: Dictionary, tid: String) -> Dictionary:
	for tr in sc.get("trilhas", []):
		if str(tr.id) == tid:
			return tr
	return {}


static func tracks_of(sc: Dictionary, tipo: String) -> Array:
	return (sc.get("trilhas", []) as Array).filter(func(tr: Dictionary) -> bool: return str(tr.tipo) == tipo)


static func add_clip(tr: Dictionary, clip: Dictionary) -> Dictionary:
	var c := clip.duplicate(true)
	if not c.has("id"):
		c.id = _short_id()
	c.inicio = maxf(float(c.get("inicio", 0.0)), 0.0)
	c.duracao = maxf(float(c.get("duracao", 1.0)), 0.05)
	(tr.clipes as Array).append(c)
	_sort_clips(tr)
	return c


static func add_key(tr: Dictionary, key: Dictionary) -> Dictionary:
	var k := key.duplicate(true)
	k.t = maxf(float(k.get("t", 0.0)), 0.0)
	if not k.has("interp"):
		k.interp = "suave"
	# Uma chave por instante: a nova substitui a do mesmo tempo.
	tr.chaves = (tr.chaves as Array).filter(func(o: Dictionary) -> bool: return absf(float(o.t) - float(k.t)) > 0.0005)
	(tr.chaves as Array).append(k)
	(tr.chaves as Array).sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.t) < float(b.t))
	return k


static func _sort_clips(tr: Dictionary) -> void:
	(tr.clipes as Array).sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.inicio) < float(b.inicio))


static func clip_end(c: Dictionary) -> float:
	return float(c.inicio) + float(c.duracao)


## Onde um clipe/chave está: [trilha, índice] (vazio se não achou).
static func find_item(sc: Dictionary, item_id: String) -> Array:
	for tr in sc.get("trilhas", []):
		var arr: Array = tr.get("clipes", [])
		for i in arr.size():
			if str(arr[i].get("id", "")) == item_id:
				return [tr, i]
	return []


# ------------------------------------------------------------------ edição de clipes (§143)

## Move/redimensiona respeitando trava, limites da cena e (se pedido) encaixe em marcadores,
## outros clipes e segundos inteiros.
static func move_clip(sc: Dictionary, tr: Dictionary, c: Dictionary, inicio: float, snap: bool = false) -> void:
	if bool(tr.get("bloqueada", false)):
		return
	var t := clampf(inicio, 0.0, maxf(float(sc.duracao) - float(c.duracao), 0.0))
	if snap:
		t = snap_time(sc, t, str(c.get("id", "")))
	c.inicio = t
	_sort_clips(tr)


static func resize_clip(sc: Dictionary, tr: Dictionary, c: Dictionary, duracao: float, snap: bool = false) -> void:
	if bool(tr.get("bloqueada", false)):
		return
	var end := clampf(float(c.inicio) + maxf(duracao, 0.05), float(c.inicio) + 0.05, float(sc.duracao))
	if snap:
		end = maxf(snap_time(sc, end, str(c.get("id", ""))), float(c.inicio) + 0.05)
	c.duracao = end - float(c.inicio)


## Divide no tempo t: o clipe original fica com o começo, a cópia com o resto.
static func split_clip(tr: Dictionary, c: Dictionary, t: float) -> Dictionary:
	if bool(tr.get("bloqueada", false)) or t <= float(c.inicio) + 0.05 or t >= clip_end(c) - 0.05:
		return {}
	var b := c.duplicate(true)
	b.id = _short_id()
	b.inicio = t
	b.duracao = clip_end(c) - t
	c.duracao = t - float(c.inicio)
	(tr.clipes as Array).append(b)
	_sort_clips(tr)
	return b


static func duplicate_clip(sc: Dictionary, tr: Dictionary, c: Dictionary) -> Dictionary:
	if bool(tr.get("bloqueada", false)):
		return {}
	var b := c.duplicate(true)
	b.id = _short_id()
	b.inicio = minf(clip_end(c), maxf(float(sc.duracao) - float(c.duracao), 0.0))
	(tr.clipes as Array).append(b)
	_sort_clips(tr)
	return b


static func remove_clip(tr: Dictionary, c: Dictionary) -> bool:
	if bool(tr.get("bloqueada", false)):
		return false
	var n := (tr.clipes as Array).size()
	tr.clipes = (tr.clipes as Array).filter(func(o: Dictionary) -> bool: return str(o.get("id", "")) != str(c.get("id", "")))
	return (tr.clipes as Array).size() < n


static func snap_time(sc: Dictionary, t: float, ignore_id: String = "") -> float:
	var best := snappedf(t, 0.5)
	var bd := absf(best - t)
	var cands := [0.0, float(sc.duracao)]
	for m in sc.get("marcadores", []):
		cands.append(float(m.t))
	for tr in sc.get("trilhas", []):
		for c in tr.get("clipes", []):
			if str(c.get("id", "")) == ignore_id:
				continue
			cands.append(float(c.inicio))
			cands.append(clip_end(c))
	for x in cands:
		var d := absf(float(x) - t)
		if d < 0.25 and d < bd:
			best = float(x)
			bd = d
	return best


static func add_marker(sc: Dictionary, t: float, nome: String) -> Dictionary:
	var m := {"t": clampf(t, 0.0, float(sc.duracao)), "nome": nome}
	(sc.marcadores as Array).append(m)
	(sc.marcadores as Array).sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.t) < float(b.t))
	return m


## Trilhas que tocam: isolar uma (ou mais) deixa só as isoladas; silenciar tira a trilha.
static func audible_tracks(sc: Dictionary) -> Array:
	var all: Array = sc.get("trilhas", [])
	var solo := all.filter(func(tr: Dictionary) -> bool: return bool(tr.get("isolada", false)))
	var src := solo if not solo.is_empty() else all
	return src.filter(func(tr: Dictionary) -> bool: return not bool(tr.get("silenciada", false)))


# ------------------------------------------------------------------ enquadramentos (§151)

## Enquadramentos que leem o tamanho real do ator (altura e raio), sem presumir cabeça humana:
## o "rosto" é o alto do corpo (88% da altura). Gigantes ganham distância proporcional.
const ENQUADRAMENTOS := {
	"geral": "Plano geral", "estabelecimento": "Plano de estabelecimento", "americano": "Plano americano",
	"medio": "Plano médio", "primeiro": "Primeiro plano", "close": "Close", "contra_plongee": "Contra-plongée",
	"plongee": "Plongée", "aereo": "Visão aérea", "dois": "Plano de dois personagens",
}


static func frame_key(preset: String, a_pos: Vector3, a_height: float, a_facing_deg: float, t: float, b_pos: Vector3 = Vector3.INF, b_height: float = 1.8) -> Dictionary:
	var h := maxf(a_height, 0.3)
	var fwd := Vector3(-sin(deg_to_rad(a_facing_deg)), 0.0, -cos(deg_to_rad(a_facing_deg)))
	var side := fwd.cross(Vector3.UP).normalized()
	# A câmera fica na frente do ator, um pouco de lado (três quartos), olhando para ele.
	var dir := (fwd * 0.92 + side * 0.38).normalized()
	var look_h := 0.88
	var dist := 2.2
	var up := 0.0
	var fov := 50.0
	match preset:
		"geral":
			dist = 7.0; look_h = 0.5; up = 0.35; fov = 55.0
		"estabelecimento":
			dist = 22.0; look_h = 0.5; up = 5.0; fov = 60.0
		"americano":
			dist = 2.6; look_h = 0.72; up = 0.05; fov = 45.0
		"medio":
			dist = 1.8; look_h = 0.78; up = 0.0; fov = 45.0
		"primeiro":
			dist = 1.0; look_h = 0.86; up = 0.0; fov = 40.0
		"close":
			dist = 0.62; look_h = 0.9; up = 0.0; fov = 35.0
		"contra_plongee":
			dist = 2.4; look_h = 0.8; up = -0.75; fov = 50.0
		"plongee":
			dist = 2.4; look_h = 0.6; up = 1.2; fov = 50.0
		"aereo":
			dist = 3.0; look_h = 0.0; up = 6.0; fov = 55.0
	var target := a_pos + Vector3.UP * h * look_h
	if preset == "dois" and b_pos != Vector3.INF:
		var mid := (a_pos + b_pos) * 0.5
		var sep := Vector2(b_pos.x - a_pos.x, b_pos.z - a_pos.z)
		var perp := Vector3(-sep.y, 0.0, sep.x).normalized()
		if perp.dot(fwd) < 0.0:
			perp = -perp
		var span := maxf(sep.length(), 1.0) + maxf(h, b_height)
		target = mid + Vector3.UP * maxf(h, b_height) * 0.7
		var cam := target + perp * span * 1.15 + Vector3.UP * 0.2
		return {"t": t, "pos": [cam.x, cam.y, cam.z], "alvo": [target.x, target.y, target.z], "fov": 50.0, "interp": "suave", "enquadramento": preset}
	var pos := target + dir * dist * h + Vector3.UP * up * h
	return {"t": t, "pos": [pos.x, pos.y, pos.z], "alvo": [target.x, target.y, target.z], "fov": fov, "interp": "suave", "enquadramento": preset}


# ------------------------------------------------------------------ validação (§188)

## Problemas em português, com o lugar de cada um. Vazio = pode reproduzir e exportar.
static func validate(p: Dictionary, registry: ContentRegistry = null) -> PackedStringArray:
	var e := PackedStringArray()
	if str(p.get("tipo", "")) != "cinematica":
		e.append("não é uma produção do Cinema")
		return e
	if int(p.get("cinema_versao", 0)) > VERSAO:
		e.append("feita numa versão mais nova do Cinema")
	if not str(p.get("contexto", "laboratorio")) in CONTEXTOS:
		e.append("contexto desconhecido: %s" % p.get("contexto", ""))
	var cfg: Dictionary = p.get("config", {})
	var fps := int(cfg.get("fps", 30))
	if fps < 1 or fps > 120:
		e.append("quadros por segundo fora do intervalo (1–120): %d" % fps)
	var res: Array = cfg.get("resolucao", [1280, 720])
	if res.size() != 2 or int(res[0]) < 64 or int(res[1]) < 64 or int(res[0]) > 7680 or int(res[1]) > 4320:
		e.append("resolução inválida: %s" % str(res))
	if (p.get("cenas", []) as Array).is_empty():
		e.append("a produção não tem nenhuma cena")
	var ids := {}
	for sc in p.get("cenas", []):
		var where := "cena \"%s\"" % sc.get("nome", "?")
		if ids.has(str(sc.get("id", ""))):
			e.append("%s: id repetido" % where)
		ids[str(sc.get("id", ""))] = true
		var dur := float(sc.get("duracao", 0.0))
		if dur <= 0.0 or dur > 3600.0:
			e.append("%s: duração inválida (%.1f s)" % [where, dur])
		var cen: Dictionary = sc.get("cenario", {})
		var is_rep := str((sc.get("fonte", {}) as Dictionary).get("tipo", "")) == "replay"
		if str(cen.get("tipo", "arena")) == "arena" and not str(cen.get("bioma", "cidade")) in BIOMAS:
			e.append("%s: cenário desconhecido (%s)" % [where, cen.get("bioma", "")])
		if is_rep and not ReplayStore.has(str(sc.fonte.get("replay", ""))):
			e.append("%s: a gravação (replay) não foi encontrada" % where)
		var actor_ids := {}
		for a in sc.get("atores", []):
			actor_ids[str(a.id)] = true
			if is_rep:
				continue                   # a definição vem da cópia guardada na gravação
			var did := str(a.get("def", ""))
			if not p.get("elenco", {}).has(did) and (registry == null or not registry.has(did)):
				e.append("%s: o personagem %s não existe mais (nem a cópia congelada)" % [where, a.get("nome", did)])
		var cams := {}
		for tr in sc.get("trilhas", []):
			if str(tr.tipo) == "camera":
				cams[str(tr.id)] = true
		for tr in sc.get("trilhas", []):
			var tt := str(tr.get("tipo", ""))
			if not tt in TRILHAS:
				e.append("%s: trilha de tipo desconhecido (%s)" % [where, tt])
				continue
			for k in tr.get("chaves", []):
				if float(k.get("t", -1.0)) < 0.0 or float(k.t) > dur + 0.001:
					e.append("%s, %s: quadro-chave fora da cena (%.2f s)" % [where, tr.nome, float(k.get("t", -1.0))])
				if not str(k.get("interp", "suave")) in INTERP:
					e.append("%s, %s: interpolação desconhecida (%s)" % [where, tr.nome, k.interp])
				if k.has("alvo_ator") and not actor_ids.has(str(k.alvo_ator)):
					e.append("%s, %s: a câmera mira um ator que não está na cena" % [where, tr.nome])
			for c in tr.get("clipes", []):
				var cw := "%s, %s, clipe em %.1f s" % [where, tr.nome, float(c.get("inicio", 0.0))]
				if float(c.get("inicio", -1.0)) < 0.0 or float(c.get("duracao", 0.0)) <= 0.0:
					e.append("%s: tempo inválido" % cw)
				elif clip_end(c) > dur + 0.001:
					e.append("%s: passa do fim da cena" % cw)
				if tt in ["ator", "dialogo"] and not actor_ids.has(str(c.get("ator", ""))):
					e.append("%s: ator ausente da cena" % cw)
				if tt == "ator":
					var ac := str(c.get("acao", ""))
					if not ACOES.has(ac):
						e.append("%s: ação desconhecida (%s)" % [cw, ac])
					elif is_rep and not ac in ["expressao", "pose"]:
						e.append("%s: numa cena de replay o que aconteceu já está gravado — só expressão e pose valem aqui" % cw)
					if c.has("alvo_ator") and not str(c.alvo_ator).is_empty() and not actor_ids.has(str(c.alvo_ator)):
						e.append("%s: alvo ausente da cena" % cw)
					if ac in ["caminhar_ate", "correr_ate", "voar_ate"] and not c.has("destino") and str(c.get("alvo_ator", "")).is_empty():
						e.append("%s: para onde? (destino ou alvo)" % cw)
					if ac == "expressao" and not str(c.get("emocao", "")) in EMOCOES:
						e.append("%s: emoção desconhecida (%s)" % [cw, c.get("emocao", "")])
					if ac == "pose" and not POSES.has(str(c.get("pose", ""))):
						e.append("%s: pose desconhecida (%s)" % [cw, c.get("pose", "")])
					if ac == "entregar_item" and str(c.get("alvo_ator", "")).is_empty():
						e.append("%s: entregar para quem?" % cw)
				if tt == "dialogo":
					if not str(c.get("emocao", "")).is_empty() and not str(c.emocao) in EMOCOES:
						e.append("%s: emoção desconhecida na fala (%s)" % [cw, c.emocao])
					if not str(c.get("gesto", "")).is_empty() and not POSES.has(str(c.gesto)):
						e.append("%s: gesto desconhecido na fala (%s)" % [cw, c.gesto])
				if tt == "corte" and not cams.has(str(c.get("camera", ""))):
					e.append("%s: corte para uma câmera que não existe" % cw)
				if tt == "texto" and not str(c.get("estilo", "legenda")) in ESTILOS_TEXTO:
					e.append("%s: estilo de texto desconhecido" % cw)
	return e


# ------------------------------------------------------------------ elenco congelado (§182)

## Atores cuja definição na biblioteca mudou depois de congelada: [{def, nome, congelada, atual}].
static func outdated_cast(p: Dictionary, registry: ContentRegistry) -> Array:
	var out := []
	for did in p.get("elenco", {}):
		if not registry.has(str(did)):
			continue
		var cur := registry.get_def(str(did))
		var frozen: Dictionary = p.elenco[did]
		if int(cur.get("revision", 1)) != int(frozen.get("revision", 1)) or JSON.stringify(cur) != JSON.stringify(frozen):
			out.append({"def": did, "nome": cur.get("nome", did), "congelada": int(frozen.get("revision", 1)), "atual": int(cur.get("revision", 1))})
	return out


## Atualiza (só quando pedido) a cópia congelada com a versão atual da biblioteca.
static func refresh_cast(p: Dictionary, registry: ContentRegistry, did: String) -> bool:
	if not registry.has(did):
		return false
	p.elenco[did] = registry.get_def(did).duplicate(true)
	return true


static func cast_def(p: Dictionary, registry: ContentRegistry, did: String) -> Dictionary:
	if p.get("elenco", {}).has(did):
		return p.elenco[did]
	return registry.get_def(did) if registry != null else {}


# ------------------------------------------------------------------ assistentes (§139, §185)

## Primeira versão utilizável, editável em tudo. Nada de fala inventada: o texto das falas fica
## marcado para você escrever (§162 — não inventar diálogo canônico).
const ASSISTENTES := {
	"apresentacao": "Apresentação de personagem",
	"conversa": "Conversa entre dois personagens",
	"narrativa": "Cena narrativa (chegada, medo, ajuda)",
	"poder": "Demonstração de poder",
	"batalha": "Batalha (IA de verdade)",
	"vazia": "Cena vazia",
}


static func template_scene(kind: String, p: Dictionary, defs: Array, bioma: String = "cidade") -> Dictionary:
	var a_def: Dictionary = defs[0] if defs.size() > 0 else {}
	var b_def: Dictionary = defs[1] if defs.size() > 1 else {}
	var nome_a := str(a_def.get("nome", "?"))
	var sc: Dictionary
	match kind:
		"apresentacao":
			sc = new_scene("Apresentação — %s" % nome_a, 8.0, bioma)
			var a := add_actor(p, sc, a_def, Vector3.ZERO, 0, 0.0)
			var h := _height(a_def)
			var cam := add_track(sc, "camera", "Câmera orbital")
			# Órbita de 3/4 de volta em volta do ator, chegando num plano médio de frente.
			for i in 5:
				var ang := deg_to_rad(-120.0 + 30.0 * i)
				var dist := lerpf(5.5, 2.4, i / 4.0) * h / 1.8
				var pos := Vector3(sin(ang) * dist, h * lerpf(0.4, 0.55, i / 4.0), -cos(ang) * dist)
				add_key(cam, {"t": 8.0 * i / 4.0, "pos": [pos.x, pos.y, pos.z], "alvo_ator": a.id, "altura_alvo": 0.75, "fov": 48.0, "interp": "suave" if i > 0 else "entrada"})
			var tx := add_track(sc, "texto")
			add_clip(tx, {"inicio": 4.5, "duracao": 3.5, "texto": nome_a, "estilo": "titulo"})
			if not (a_def.get("poderes", []) as Array).is_empty():
				var at := add_track(sc, "ator", "Ações de %s" % nome_a)
				add_clip(at, {"inicio": 5.0, "duracao": 2.5, "ator": a.id, "acao": "usar_poder", "aplicacao": 0, "segurar": 1.2})
			var lz := add_track(sc, "luz")
			add_key(lz, {"t": 0.0, "sol": 0.7, "ambiente": 0.4, "exposicao": 0.9, "interp": "suave"})
			add_key(lz, {"t": 5.0, "sol": 1.25, "ambiente": 0.55, "exposicao": 1.05, "interp": "suave"})
		"conversa":
			sc = new_scene("Conversa", 12.0, bioma)
			var a := add_actor(p, sc, a_def, Vector3(-1.4, 0, 0), 0, -90.0)
			var b := add_actor(p, sc, b_def if not b_def.is_empty() else a_def, Vector3(1.4, 0, 0), 0, 90.0)
			var ha := _height(a_def)
			var hb := _height(b_def if not b_def.is_empty() else a_def)
			var c1 := add_track(sc, "camera", "Dois")
			add_key(c1, frame_key("dois", Vector3(-1.4, 0, 0), ha, -90.0, 0.0, Vector3(1.4, 0, 0), hb))
			var c2 := add_track(sc, "camera", "Sobre %s" % a.nome)
			add_key(c2, _over_shoulder(Vector3(-1.4, 0, 0), Vector3(1.4, 0, 0), ha, hb, 0.0))
			var c3 := add_track(sc, "camera", "Sobre %s" % b.nome)
			add_key(c3, _over_shoulder(Vector3(1.4, 0, 0), Vector3(-1.4, 0, 0), hb, ha, 0.0))
			var cut := add_track(sc, "corte")
			add_clip(cut, {"inicio": 0.0, "duracao": 3.0, "camera": c1.id})
			add_clip(cut, {"inicio": 3.0, "duracao": 3.0, "camera": c3.id})
			add_clip(cut, {"inicio": 6.0, "duracao": 3.0, "camera": c2.id})
			add_clip(cut, {"inicio": 9.0, "duracao": 3.0, "camera": c1.id})
			var dl := add_track(sc, "dialogo")
			add_clip(dl, {"inicio": 3.2, "duracao": 2.6, "ator": a.id, "para": b.id, "texto": "", "provisorio": true})
			add_clip(dl, {"inicio": 6.2, "duracao": 2.6, "ator": b.id, "para": a.id, "texto": "", "provisorio": true})
		"narrativa":
			# Contada pelo corpo e pelo rosto (as falas ficam para você escrever): alguém com medo,
			# outro chega, acena, aponta o caminho; o medo vira alívio.
			sc = new_scene("Cena narrativa", 16.0, bioma)
			var b_use := b_def if not b_def.is_empty() else a_def
			var hero := add_actor(p, sc, a_def, Vector3(0, 0, 9), 0, 0.0)
			var other := add_actor(p, sc, b_use, Vector3(0, 0, 0), 0, 180.0)
			var ha := _height(a_def)
			var hb := _height(b_use)
			var c1 := add_track(sc, "camera", "Geral")
			add_key(c1, frame_key("geral", Vector3(0, 0, 4.5), maxf(ha, hb), 90.0, 0.0))
			var c2 := add_track(sc, "camera", "Rosto de %s" % other.nome)
			add_key(c2, frame_key("close", Vector3.ZERO, hb, 180.0, 0.0))
			var c3 := add_track(sc, "camera", "Dois")
			add_key(c3, frame_key("dois", Vector3(0, 0, 1.6), ha, 90.0, 0.0, Vector3.ZERO, hb))
			var cut := add_track(sc, "corte")
			add_clip(cut, {"inicio": 0.0, "duracao": 3.0, "camera": c2.id})
			add_clip(cut, {"inicio": 3.0, "duracao": 5.0, "camera": c1.id})
			add_clip(cut, {"inicio": 8.0, "duracao": 8.0, "camera": c3.id})
			var tb := add_track(sc, "ator", "Ações de %s" % other.nome)
			add_clip(tb, {"inicio": 0.0, "duracao": 7.5, "ator": other.id, "acao": "pose", "pose": "maos_na_cabeca"})
			add_clip(tb, {"inicio": 0.0, "duracao": 8.5, "ator": other.id, "acao": "expressao", "emocao": "medo"})
			add_clip(tb, {"inicio": 8.5, "duracao": 7.5, "ator": other.id, "acao": "expressao", "emocao": "alegria"})
			var ta := add_track(sc, "ator", "Ações de %s" % hero.nome)
			add_clip(ta, {"inicio": 2.5, "duracao": 5.0, "ator": hero.id, "acao": "caminhar_ate", "alvo_ator": other.id, "parar_a": 1.6})
			add_clip(ta, {"inicio": 2.5, "duracao": 5.0, "ator": hero.id, "acao": "expressao", "emocao": "determinacao"})
			add_clip(ta, {"inicio": 7.6, "duracao": 1.6, "ator": hero.id, "acao": "pose", "pose": "acenar"})
			add_clip(ta, {"inicio": 9.4, "duracao": 3.0, "ator": hero.id, "acao": "expressao", "emocao": "confianca"})
			add_clip(ta, {"inicio": 12.6, "duracao": 2.4, "ator": hero.id, "acao": "pose", "pose": "apontar"})
			var dl := add_track(sc, "dialogo")
			add_clip(dl, {"inicio": 9.4, "duracao": 2.8, "ator": hero.id, "para": other.id, "texto": "", "provisorio": true, "emocao": "confianca", "gesto": "bracos_cruzados"})
			add_clip(dl, {"inicio": 12.4, "duracao": 2.8, "ator": other.id, "para": hero.id, "texto": "", "provisorio": true, "emocao": "alegria"})
		"poder":
			sc = new_scene("Poder — %s" % nome_a, 9.0, bioma)
			var a := add_actor(p, sc, a_def, Vector3.ZERO, 0, 0.0)
			var h := _height(a_def)
			var cam := add_track(sc, "camera", "Câmera")
			add_key(cam, frame_key("medio", Vector3.ZERO, h, 0.0, 0.0))
			var k2 := frame_key("geral", Vector3.ZERO, h, 0.0, 3.0)
			k2.interp = "entrada_saida"
			add_key(cam, k2)
			var k3 := frame_key("geral", Vector3(0, 0, -6), h, 0.0, 5.5)
			k3.interp = "entrada_saida"
			add_key(cam, k3)
			var k4 := frame_key("geral", Vector3.ZERO, h, 0.0, 7.2)
			k4.interp = "entrada_saida"
			k4.erase("alvo")
			k4.alvo_ator = a.id          # segue o ator (o poder pode tê-lo levado para longe)
			k4.altura_alvo = 0.6
			add_key(cam, k4)
			var at := add_track(sc, "ator", "Ações de %s" % nome_a)
			add_clip(at, {"inicio": 0.0, "duracao": 1.0, "ator": a.id, "acao": "pose", "pose": "heroica"})
			add_clip(at, {"inicio": 0.0, "duracao": 9.0, "ator": a.id, "acao": "expressao", "emocao": "determinacao"})
			add_clip(at, {"inicio": 1.0, "duracao": 2.2, "ator": a.id, "acao": "usar_poder", "aplicacao": 0, "segurar": 1.6, "destino": [0.0, 1.2, -12.0]})
			add_clip(at, {"inicio": 4.0, "duracao": 2.0, "ator": a.id, "acao": "usar_poder", "aplicacao": 1, "segurar": 0.6, "destino": [0.0, 1.2, -12.0]})
			add_clip(at, {"inicio": 6.6, "duracao": 2.4, "ator": a.id, "acao": "pose", "pose": "punho_erguido"})
			var tx := add_track(sc, "texto")
			add_clip(tx, {"inicio": 0.3, "duracao": 2.5, "texto": nome_a, "estilo": "local"})
		"batalha":
			sc = new_scene("Batalha", 20.0, bioma)
			var a := add_actor(p, sc, a_def, Vector3(0, 0, 6), 0, 0.0)
			var b := add_actor(p, sc, b_def if not b_def.is_empty() else a_def, Vector3(0, 0, -6), 1, 180.0)
			var cam := add_track(sc, "camera", "Câmera")
			add_key(cam, frame_key("dois", Vector3(0, 0, 6), _height(a_def), 0.0, 0.0, Vector3(0, 0, -6), _height(b_def)))
			add_key(cam, {"t": 20.0, "pos": [14.0, 6.0, 0.0], "alvo_ator": a.id, "altura_alvo": 0.6, "fov": 55.0, "interp": "linear"})
			var ta := add_track(sc, "ator", "Ações de %s" % a.nome)
			add_clip(ta, {"inicio": 2.0, "duracao": 18.0, "ator": a.id, "acao": "ia_combate"})
			var tb := add_track(sc, "ator", "Ações de %s" % b.nome)
			add_clip(tb, {"inicio": 2.0, "duracao": 18.0, "ator": b.id, "acao": "ia_combate"})
			var tx := add_track(sc, "texto")
			add_clip(tx, {"inicio": 0.2, "duracao": 1.8, "texto": "%s × %s" % [a.nome, b.nome], "estilo": "titulo"})
		_:
			sc = new_scene("Cena", 10.0, bioma)
			for i in defs.size():
				add_actor(p, sc, defs[i], Vector3(i * 2.0 - (defs.size() - 1), 0, 0), 0, 0.0)
			var cam := add_track(sc, "camera", "Câmera")
			add_key(cam, {"t": 0.0, "pos": [0.0, 2.2, 7.0], "alvo": [0.0, 1.1, 0.0], "fov": 50.0, "interp": "suave"})
	add_scene(p, sc)
	return sc


## Cena de REPLAY (§165–167, Etapa 4): o acontecimento gravado, sem simular nada. Elenco = quem
## aparece na gravação (cada ator fica ligado ao uid gravado; a definição vem da cópia guardada no
## replay); câmera inicial aberta, seguindo o primeiro participante. Ações de ator não se aplicam
## (o que aconteceu já está gravado); expressões, poses, falas, textos, luz e câmeras sim.
static func replay_scene(p: Dictionary, rid: String, rp: ReplayPlayer, inicio: float = 0.0, fim: float = -1.0, nome: String = "") -> Dictionary:
	var dur := rp.duration()
	var t1 := dur if fim < 0.0 else clampf(fim, minf(inicio + 0.5, dur), dur)
	var t0 := clampf(inicio, 0.0, maxf(t1 - 0.5, 0.0))
	var sc := new_scene(nome if not nome.is_empty() else str(rp.header.get("titulo", "Replay")), maxf(t1 - t0, 1.0))
	sc.cenario = {"tipo": "replay"}
	sc.fonte = {"tipo": "replay", "replay": rid, "inicio": t0, "fim": t1, "titulo": str(rp.header.get("titulo", "")),
		"gravado_em": str(rp.header.get("criado", "")), "versao_forja": str(rp.header.get("versao_forja", ""))}
	var first := {}
	for ruid in rp.entity_ids():
		var info := rp.entity(ruid)
		if "objeto" in (info.get("tags", []) as Array):
			continue
		var row := rp.pose(ruid, t0)
		if row.is_empty():
			row = rp.first_pose(ruid)
		if row.is_empty():
			continue
		var f := Vector2(float(row[3]), float(row[4]))
		var a := {"id": _short_id(), "def": str(info.get("def_id", "")), "nome": str(info.get("nome", "?")), "pos": [float(row[0]), float(row[1]), float(row[2])],
			"frente_graus": rad_to_deg(atan2(-f.x, -f.y)) if f.length() > 0.01 else 0.0, "equipe": int(info.get("equipe", 0)), "replay_uid": ruid,
			"altura": float(info.get("altura", 1.8))}
		(sc.atores as Array).append(a)
		if first.is_empty():
			first = a
	var cam := add_track(sc, "camera", "Câmera")
	if not first.is_empty():
		var k := frame_key("geral", CinemaTimeline.v3(first.pos), float(first.altura), float(first.frente_graus), 0.0)
		k.erase("alvo")
		k.alvo_ator = str(first.id)
		k.altura_alvo = 0.6
		add_key(cam, k)
	add_track(sc, "texto", "Texto")
	add_scene(p, sc)
	return sc


static func _height(d: Dictionary) -> float:
	var c: Dictionary = d.get("corpo", {})
	return clampf(float(c.get("altura", 1.8)), 0.4, 12.0)     # a mesma regra do SimWorld.spawn


static func _over_shoulder(from: Vector3, to: Vector3, h_from: float, h_to: float, t: float) -> Dictionary:
	var d := (to - from)
	d.y = 0.0
	d = d.normalized()
	var side := d.cross(Vector3.UP).normalized()
	var cam := from - d * 1.1 + side * 0.55 + Vector3.UP * h_from * 0.92
	var tgt := to + Vector3.UP * h_to * 0.82
	return {"t": t, "pos": [cam.x, cam.y, cam.z], "alvo": [tgt.x, tgt.y, tgt.z], "fov": 42.0, "interp": "constante", "enquadramento": "ombro"}


## Rosto e pose de cada ator no instante t (só apresentação; avaliável em qualquer t, sem simular):
## clipes de "expressao"/"pose" da trilha de ator e, durante a fala, a emoção e o gesto do diálogo.
static func visual_at(sc: Dictionary, t: float) -> Dictionary:
	var out := {}
	var start := {}
	for tr in audible_tracks(sc):
		var kind := str(tr.tipo)
		if kind != "ator" and kind != "dialogo":
			continue
		for c in tr.get("clipes", []):
			if t < float(c.inicio) or t >= clip_end(c):
				continue
			var aid := str(c.get("ator", ""))
			if aid.is_empty():
				continue
			if not out.has(aid):
				out[aid] = {}
				start[aid] = {}
			var acao := str(c.get("acao", "")) if kind == "ator" else "fala"
			var pairs := []
			if acao == "expressao":
				pairs.append(["emocao", str(c.get("emocao", "neutra")), 2])
			elif acao == "pose":
				pairs.append(["pose", str(c.get("pose", "")), 2])
			elif acao == "fala":
				if not str(c.get("emocao", "")).is_empty():
					pairs.append(["emocao", str(c.emocao), 1])
				if not str(c.get("gesto", "")).is_empty():
					pairs.append(["pose", str(c.gesto), 1])
			for pr in pairs:
				# Clipe explícito (2) vence a fala (1); entre iguais, o que começou por último.
				var key: String = pr[0]
				var rank := float(pr[2]) * 1.0e6 + float(c.inicio)
				if not start[aid].has(key) or rank >= float(start[aid][key]):
					start[aid][key] = rank
					out[aid][key] = pr[1]
	return out

