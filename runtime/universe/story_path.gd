class_name StoryPath
extends RefCounted
## "Nova história" (pedido do criador, 10/12/2026): um caminho guiado pelas ferramentas que já
## existem, do Início até um capítulo jogado e filmado.
##   1. Ideia — uma frase vira título e resumo do capítulo;
##   2. Herói e vilão — da biblioteca (ou criados na Forja de Personagem);
##   3. Lugar — um lugar do universo que já existe (no planeta) ou um novo;
##   4. Acontecimento — um confronto da Forja de Eventos (mesmo formato), nesse lugar; ajustável
##      na Forja de Eventos no modo simples;
##   5. Viver — no Meu Universo, encarnando quem você quiser (herói, vilão) ou só assistindo;
##      o acontecimento começa e o Cinema grava;
##   6. Filmar — a gravação vira uma produção do Cinema com direção automática; o capítulo fica na
##      crônica do universo.
## O andamento fica no estado do universo (`historias`), então dá para sair para uma ferramenta,
## voltar, pular e voltar etapas. Nada aqui desenha.

const ETAPAS := ["ideia", "elenco", "lugar", "acontecimento", "viver", "filmar"]
const BIOMAS := [["cidade", "Cidade"], ["bosque", "Bosque"], ["ruinas", "Ruínas"], ["deserto", "Deserto"], ["geleira", "Geleira"], ["vulcanico", "Vulcânico"]]
const PAPEIS_JOGADOR := {"heroi": "o herói", "vilao": "o vilão", "criador": "ninguém (só assistir, sem corpo)"}
const TIPOS := {"duelo": "Duelo — o vilão chega e enfrenta o herói", "emboscada": "Emboscada — o vilão ataca por trás",
	"chegada": "Chegada — o vilão desce do céu sobre o lugar"}


static func all(s: UniverseSession) -> Array:
	if not s.state.data.has("historias"):
		s.state.data.historias = []
	return s.state.data.historias


static func find(s: UniverseSession, sid: String) -> Dictionary:
	for h in all(s):
		if str(h.id) == sid:
			return h
	return {}


## A frase vira título (a primeira parte, até ~60 letras, sem cortar palavra) e resumo (a frase).
static func idea_to_title(text: String) -> Dictionary:
	var t := text.strip_edges()
	if t.is_empty():
		return {"titulo": "", "resumo": ""}
	var resumo := t if t.ends_with(".") or t.ends_with("!") or t.ends_with("?") else t + "."
	resumo = resumo.substr(0, 1).to_upper() + resumo.substr(1)
	var head := t
	for sep in [". ", ": ", " — ", "; ", ", ", " e "]:
		var i := head.find(sep)
		if i >= 12:
			head = head.substr(0, i)
	head = head.trim_suffix(".").trim_suffix("!").trim_suffix("?").strip_edges()
	if head.length() > 60:
		var cut := head.substr(0, 60)
		var sp := cut.rfind(" ")
		head = (cut.substr(0, sp) if sp > 20 else cut) + "…"
	return {"titulo": head.substr(0, 1).to_upper() + head.substr(1), "resumo": resumo}


static func create(s: UniverseSession, ideia: String) -> Dictionary:
	var tr := idea_to_title(ideia)
	var h := {"id": "hist_%d_%d" % [s.day(), all(s).size() + 1], "ideia": ideia.strip_edges(), "titulo": tr.titulo, "resumo": tr.resumo,
		"heroi": "", "vilao": "", "evento": "", "regiao": "", "tipo": "duelo", "civis": true, "etapa": "elenco", "estado": "rascunho", "papel_jogador": "heroi",
		"criada_dia": s.day()}
	all(s).append(h)
	return h


## O confronto como acontecimento da biblioteca (o mesmo formato da Forja de Eventos).
static func build_event(h: Dictionary, hero: Dictionary, villain: Dictionary, place_name: String) -> Dictionary:
	var hn := str(hero.get("nome", "o herói"))
	var vn := str(villain.get("nome", "o vilão"))
	var tipo := str(h.get("tipo", "duelo"))
	var d := DefTypes.new_def("evento", str(h.get("titulo", "Capítulo")))
	d.descricao = str(h.get("resumo", ""))
	d.tags = ["historia"]
	d.historia = str(h.id)
	d.escala = "local"
	d.nivel_simulacao = "detalhado"
	d.duracao = float(h.get("duracao", 300.0))
	d.desfecho_tempo = "impasse"
	d.local = {"nome": place_name, "centro": [0, 0, 0]}
	d.gatilho = {"tipo": "manual"}
	d.equipes = {"herois": 0, "vilao": 1, "civis": 3}
	d.relacoes = [["herois", "civis", "aliado"]]
	var vpos: Dictionary = {"tipo": "ponto", "valor": [0, 0, -14]}
	match tipo:
		"emboscada":
			vpos = {"tipo": "ponto", "valor": [3, 0, 9]}
		"chegada":
			vpos = {"tipo": "ceu", "centro": [0, 0, -10], "altura": 18}
	d.participantes = [
		{"papel": "herois", "entidade": str(hero.get("id", "")), "equipe": 0, "obrigatorio": true, "tags_extra": ["heroi"], "posicao": {"tipo": "ponto", "valor": [0, 0, 0]}},
		{"papel": "vilao", "entidade": str(villain.get("id", "")), "equipe": 1, "obrigatorio": true, "surgir": "depois", "comportamento": "combater", "posicao": vpos},
	]
	if bool(h.get("civis", true)):
		d.participantes.append({"papel": "civis", "entidade": "base:entidade.habitante", "equipe": 3, "quantidade": 6, "posicao": {"tipo": "anel", "raio": 16, "centro": [0, 0, 2]}})
	var arrive := [{"acao": "surgir", "papel": "vilao"}, {"acao": "anunciar", "texto": "%s chegou." % vn, "estilo": "legenda", "duracao": 3}]
	if tipo == "chegada":
		arrive.push_front({"acao": "fenomeno", "fenomeno": "rasgo_ceu", "ponto": [0, 20, -10], "raio": 7, "cor": "#b04dff"})
		arrive.append({"acao": "tremor", "intensidade": 0.6, "duracao": 1.5})
	if bool(h.get("civis", true)):
		arrive.append({"acao": "reacao", "tag": "civil", "comportamento": "fugir"})
	d.inicio = ["abertura"]
	d.etapas = [
		{"id": "abertura", "nome": "Abertura", "acoes": [{"acao": "anunciar", "texto": str(h.get("titulo", "")), "estilo": "titulo", "duracao": 4},
			{"acao": "anunciar", "texto": str(h.get("resumo", "")), "estilo": "legenda", "duracao": 5}],
			"saidas": [{"quando": {"tipo": "etapa_tempo", "etapa": "abertura", "apos": 6}, "para": "confronto"}]},
		{"id": "confronto", "nome": "Confronto", "acoes": arrive, "saidas": []},
	]
	d.objetivos = [{"id": "derrotar", "texto": "Derrotar %s" % vn, "para": "herois", "cumprido": {"tipo": "papel_derrotado", "papel": "vilao"}}]
	d.desfechos = [
		{"id": "vitoria", "nome": "%s venceu" % hn, "quando": {"tipo": "papel_derrotado", "papel": "vilao"}, "texto": "%s derrotou %s." % [hn, vn],
			"sentimentos": {"herois": "vitoria", "vilao": "rancor", "civis": "gratidao"}, "consequencias": [{"tipo": "relacao", "a": "vilao", "b": "herois", "valor": "rival"}],
			"resultado_jogador": "vitoria"},
		{"id": "derrota", "nome": "%s venceu" % vn, "quando": {"tipo": "papel_derrotado", "papel": "herois"}, "texto": "%s caiu diante de %s." % [hn, vn],
			"sentimentos": {"herois": "derrota", "vilao": "triunfo", "civis": "medo"}, "consequencias": [{"tipo": "relacao", "a": "vilao", "b": "herois", "valor": "rival"}],
			"resultado_jogador": "derrota"},
		{"id": "impasse", "nome": "Sem vencedor", "texto": "%s e %s se separaram sem vencedor." % [hn, vn], "sentimentos": {"*": "marcado"}, "resultado_jogador": "concluido"},
	]
	return d


## Grava o acontecimento na biblioteca (substitui o da história, se já havia).
static func save_event(reg: ContentRegistry, h: Dictionary, d: Dictionary) -> Dictionary:
	if not str(h.get("evento", "")).is_empty() and reg.has(str(h.evento)):
		d.id = str(h.evento)
		d.revision = int(reg.get_def(str(h.evento)).get("revision", 1)) + 1
	var r := reg.save_def(d)
	if bool(r.get("ok", false)):
		h.evento = str(d.id)
		h.etapa = "viver"
		h.evento_de = event_signature(h)   # com que elenco, lugar e jeito ele foi montado
	return r


## Do que o acontecimento depende: se algo aqui mudar, ele precisa ser montado de novo.
static func event_signature(h: Dictionary) -> String:
	return "|".join([str(h.get("heroi", "")), str(h.get("vilao", "")), str(h.get("regiao", "")), str(h.get("tipo", "duelo")),
		str(bool(h.get("civis", true))), str(int(float(h.get("duracao", 300.0)))), str(h.get("titulo", ""))])


## O acontecimento ainda é o do elenco, do lugar e do jeito escolhidos agora?
static func event_stale(reg: ContentRegistry, h: Dictionary) -> bool:
	# História de antes da 0.9.9 (sem a marca): o acontecimento que ela já tem vale como está.
	if not h.has("evento_de") and not str(h.get("evento", "")).is_empty() and reg.has(str(h.evento)):
		h.evento_de = event_signature(h)
	return str(h.get("evento", "")).is_empty() or not reg.has(str(h.evento)) or str(h.get("evento_de", "")) != event_signature(h)


## O que impede o capítulo de ser vivido, em palavras (vazio = nada): elenco que falta, que foi
## apagado da biblioteca, que é a mesma pessoa, ou que está morto neste universo; lugar que sumiu.
static func cast_problems(s: UniverseSession, h: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	var reg := s.registry
	var names := {"heroi": "o herói", "vilao": "o vilão"}
	for k in names:
		var id := str(h.get(k, ""))
		if id.is_empty():
			out.append("Falta escolher %s (passo 2)." % names[k])
		elif not reg.has(id):
			out.append("O personagem escolhido para %s não está mais na biblioteca: escolha outro no passo 2." % names[k])
		else:
			var nm := str(reg.get_def(id).get("nome", "?"))
			var alive := false
			var dead := s.state.is_dead(id)
			var any := false
			for iid in s.instances():
				var rec: Dictionary = s.instances()[iid]
				if str(rec.get("def_id", "")) == id:
					any = true
					if str(rec.get("estado", "ativo")) != "morto":
						alive = true
			if (any and not alive) or dead:
				out.append("%s morreu neste universo: escolha outro personagem no passo 2 (os mortos não voltam para um capítulo)." % nm)
	if not str(h.get("heroi", "")).is_empty() and str(h.get("heroi", "")) == str(h.get("vilao", "")):
		out.append("Herói e vilão são o mesmo personagem: escolha dois diferentes no passo 2.")
	if s.regions().is_empty():
		out.append("Este universo não tem nenhum lugar: crie um no passo 3.")
	elif s.region(str(h.get("regiao", ""))).is_empty():
		out.append("Falta escolher o lugar (passo 3).")
	return out


## Garante o acontecimento do capítulo: monta (ou remonta, se elenco, lugar ou jeito mudaram).
## Devolve {ok, refeito, erro}.
static func ensure_event(s: UniverseSession, h: Dictionary) -> Dictionary:
	var reg := s.registry
	var probs := cast_problems(s, h)
	if not probs.is_empty():
		return {"ok": false, "erro": probs[0]}
	if not event_stale(reg, h):
		return {"ok": true, "refeito": false}
	var d := build_event(h, reg.get_def(str(h.heroi)), reg.get_def(str(h.vilao)), str(s.region(str(h.regiao)).get("nome", h.regiao)))
	# (A validação da Forja de Eventos é da camada de edição: os três jeitos de `build_event` são
	# conferidos por ela nos testes, e o assistente valida quando você monta no passo 4.)
	var keep := str(h.get("etapa", ""))
	h.erase("evento_ajustado")           # remontado: o ajuste feito à mão na Forja de Eventos não vale mais
	var r := save_event(reg, h, d)
	if not keep.is_empty():
		h.etapa = keep
	return {"ok": bool(r.get("ok", false)), "refeito": true, "erro": str(r.get("erro", ""))}


## Apaga um rascunho (a história sai do universo; o que foi criado por ela na biblioteca fica).
static func remove(s: UniverseSession, sid: String) -> bool:
	var list := all(s)
	for i in list.size():
		if str(list[i].id) == sid and not list[i].has("capitulo"):
			list.remove_at(i)
			return true
	return false


## A instância do herói no universo: a que já existe (de preferência a que você controla), ou uma
## nova na região do capítulo.
static func hero_instance(s: UniverseSession, hero_id: String, rid: String) -> String:
	if s.player_iid() != "" and str(s.instances()[s.player_iid()].get("def_id", "")) == hero_id:
		return s.player_iid()
	var any := false
	for iid in s.instances():
		var rec: Dictionary = s.instances()[iid]
		if str(rec.get("def_id", "")) == hero_id:
			any = true
			if str(rec.get("estado", "ativo")) != "morto":
				return str(iid)
	if any:
		return ""                        # só existe morto: não nasce outro igual por trás (cast_problems explica)
	return s.add_instance(hero_id, rid)


## Prepara o "Viver": o planeta existe, o herói é a instância que você controla e chega ao lugar
## do capítulo. Devolve a navegação para o mundo (ou {erro}).
static func prepare_play(s: UniverseSession, h: Dictionary, root: String = "user://forja/universos") -> Dictionary:
	var ev := ensure_event(s, h)          # elenco, lugar ou jeito mudaram: o acontecimento é remontado sozinho
	if not bool(ev.ok):
		return {"erro": str(ev.erro)}
	var ok := UniverseWorld.ensure_planet(s.universe_id, root)
	if not bool(ok.ok):
		return {"erro": str(ok.get("erro", "planeta"))}
	var s2 := s if s.planet != null else UniverseSession.open(s.registry, s.universe_id, root)
	var rid := str(h.get("regiao", ""))
	if s2.region(rid).is_empty():
		if s2.regions().is_empty():
			return {"erro": "este universo não tem nenhum lugar"}
		rid = str(s2.regions()[0].id)
		h.regiao = rid
	var hero_iid := hero_instance(s2, str(h.heroi), rid)
	if hero_iid.is_empty():
		return {"erro": "não consegui pôr o herói no universo"}
	h.heroi_inst = hero_iid
	# Você escolhe quem encarnar (herói, vilão) ou só assiste como criador; os dois moram no lugar do capítulo.
	var role := str(h.get("papel_jogador", "heroi"))
	var iid := hero_iid
	if role != "heroi" and not str(h.get("vilao", "")).is_empty():
		var vil_iid := ""
		for x in s2.instances():
			var vr: Dictionary = s2.instances()[x]
			if str(vr.get("def_id", "")) == str(h.vilao) and str(vr.get("estado", "ativo")) != "morto":
				vil_iid = str(x)
		if role == "vilao":
			if vil_iid.is_empty():
				vil_iid = s2.add_instance(str(h.vilao), rid, Vector3(0, 0, -14), 1)
			if vil_iid.is_empty():
				return {"erro": "não consegui pôr o vilão no universo"}
			h.vilao_inst = vil_iid
			iid = vil_iid
	if role == "criador":
		_bring(s2, hero_iid, rid)
		_bring_def(s2, str(h.get("vilao", "")), rid)
		if not s2.player_iid().is_empty():
			s2.state.data.ultimo_encarnado = s2.player_iid()
			s2.release_instance(s2.player_iid())
		s2.set_player("")
		iid = ""
	else:
		if not s2.player_iid().is_empty() and s2.player_iid() != iid:
			s2.state.data.ultimo_encarnado = s2.player_iid()
			s2.release_instance(s2.player_iid())
		if role == "vilao":
			_bring(s2, hero_iid, rid)       # o herói precisa estar no lugar para o confronto
		if role == "heroi":
			_bring_def(s2, str(h.get("vilao", "")), rid)   # se o vilão já mora neste universo, é ele quem vem
		s2.set_player(iid)
	var pl := s2.region_planet(rid)
	if pl.has("dir") and s2.planet != null:
		var spec := s2.planet.planet.spec
		var c := PlanetCoord.from_global(spec, PlanetMath.scale(PlanetMath.of(pl.dir), spec.radius()))
		(s2.planet.meta.posicoes as Dictionary)["inst:" + iid if not iid.is_empty() else "olhar"] = {"planeta": c.to_dict(), "salvo_em": DefTypes.now_iso(), "universo": s2.universe_id}
		s2.planet.save_meta()
		if iid.is_empty():
			s2.state.data.olhar = {"dir": pl.dir}
	if s2 != s:
		var hh := find(s2, str(h.id))
		if hh.is_empty():
			all(s2).append(h.duplicate(true))
		else:
			hh.merge(h, true)
	var err := s2.save()
	return {"nav": {"universo": s2.universe_id, "inst": iid, "criador": iid.is_empty(), "historia": str(h.id)}} if err == OK else {"erro": error_string(err)}


## Leva alguém ao lugar do capítulo (quando você não é essa pessoa): fica anotado na vida dela e na crônica.
static func _bring(s: UniverseSession, iid: String, rid: String) -> void:
	var rec: Dictionary = s.instances().get(iid, {})
	if rec.is_empty() or str(rec.get("regiao", "")) == rid or rec.has("viagem"):
		return
	rec.regiao = rid
	rec.erase("mundo")
	rec.erase("parado")
	var txt := "%s foi para %s (o capítulo acontece lá)." % [str(rec.get("def", {}).get("nome", "?")), str(s.region(rid).get("nome", rid))]
	s._life_note(rec, "mundo", txt)
	s.state.add_chronicle({"dia": s.day(), "tipo": "mundo", "texto": txt, "quem": iid})


static func _bring_def(s: UniverseSession, def_id: String, rid: String) -> void:
	for iid in s.instances():
		var rec: Dictionary = s.instances()[iid]
		if str(rec.get("def_id", "")) == def_id and str(rec.get("estado", "ativo")) != "morto" and str(iid) != s.player_iid():
			_bring(s, str(iid), rid)
			return


static func chapter_number(s: UniverseSession, h: Dictionary) -> int:
	if h.has("capitulo"):
		return int(h.capitulo)
	var n := 0
	for x in all(s):
		if x.has("capitulo"):
			n = maxi(n, int(x.capitulo))
	return n + 1


## O capítulo foi jogado: desfecho e gravação; vai para a crônica.
static func played(s: UniverseSession, h: Dictionary, desfecho: String, desfecho_texto: String, replay_id: String) -> void:
	var again := h.has("capitulo")
	var old_replay := str(h.get("replay", ""))
	h.capitulo = chapter_number(s, h)
	h.desfecho = desfecho
	h.desfecho_texto = desfecho_texto
	h.replay = replay_id
	h.estado = "jogado"
	h.etapa = "filmar"
	h.jogado_dia = s.day()
	h.erase("producao")                  # o filme antigo era de outra gravação (a produção continua na biblioteca)
	# A gravação do capítulo fica protegida: o limite de espaço dos replays não a apaga.
	if not replay_id.is_empty():
		ReplayStore.set_protected(replay_id, true)
	if not old_replay.is_empty() and old_replay != replay_id:
		ReplayStore.set_protected(old_replay, false)
	var txt := "Capítulo %d — %s. %s %s" % [int(h.capitulo), h.titulo, h.resumo, desfecho_texto]
	var entry := {}
	if again:
		for c in s.state.data.cronologia:
			if str(c.get("tipo", "")) == "capitulo" and str(c.get("historia", "")) == str(h.id):
				entry = c
	if entry.is_empty():
		s.state.add_chronicle({"dia": s.day(), "tipo": "capitulo", "historia": str(h.id), "texto": txt})
	else:
		entry.texto = txt + " (vivido de novo no dia %d)" % s.day()
	# NH-04: quem participou entra no universo — o vilão passa a morar no lugar do capítulo.
	var rid := str(h.get("regiao", ""))
	var vid := str(h.get("vilao", ""))
	if not vid.is_empty() and s.registry.has(vid) and not s.region(rid).is_empty():
		var has_one := false
		for iid in s.instances():
			if str(s.instances()[iid].get("def_id", "")) == vid:
				has_one = true
				h.vilao_inst = str(iid)
		if not has_one and not s.state.is_dead(vid):
			h.vilao_inst = s.add_instance(vid, rid, Vector3(6.0, 0.0, -10.0), 1, true)


## O capítulo foi filmado (produção do Cinema feita da gravação): fica na crônica.
static func filmed(s: UniverseSession, h: Dictionary, producao_id: String) -> void:
	h.producao = producao_id
	h.estado = "filmado"
	h.filmado_dia = s.day()
	for c in s.state.data.cronologia:
		if str(c.get("tipo", "")) == "capitulo_filmado" and str(c.get("historia", "")) == str(h.id):
			c.producao = producao_id      # filmado de novo: a mesma linha, com o filme de agora
			return
	s.state.add_chronicle({"dia": s.day(), "tipo": "capitulo_filmado", "historia": str(h.id), "producao": producao_id,
		"texto": "Capítulo %d — %s — foi filmado (Cinema)." % [chapter_number(s, h), str(h.titulo).trim_suffix("…")]})


## A produção do Cinema com a gravação do capítulo, dirigida automaticamente no estilo pedido.
static func make_film(reg: ContentRegistry, h: Dictionary, estilo: String = "anime") -> Dictionary:
	var player := ReplayStore.player(str(h.get("replay", ""))) if ReplayStore.has(str(h.get("replay", ""))) else null
	if player == null:
		return {"ok": false, "erro": "a gravação do capítulo não foi encontrada"}
	var p := CinemaModel.new_project("Capítulo %d — %s" % [int(h.get("capitulo", 0)), h.titulo])
	CinemaModel.replay_scene(p, str(h.replay), player, 0.0, -1.0, str(h.titulo))
	var r := AutoDirector.direct_scene(reg, p, 0, AutoDirector.ESTILOS.get(estilo, AutoDirector.ESTILOS.anime), 1)
	p.historia = str(h.id)
	# Filmar de novo a mesma gravação troca o filme que já existe (não deixa outro órfão na biblioteca).
	var prev := str(h.get("producao", ""))
	if not prev.is_empty() and reg.has(prev) and not reg.is_base(prev):
		p.id = prev
		p.revision = int(reg.get_def(prev).get("revision", 1)) + 1
	var sv := reg.save_def(p)
	if not bool(sv.get("ok", false)):
		return {"ok": false, "erro": str(sv.get("erro", "falha ao salvar a produção"))}
	return {"ok": true, "id": str(p.id), "planos": (r.get("planos", []) as Array).size(), "duracao": player.duration()}


# ================================================================== Etapa 3 do pedido de direção (NH-01 a NH-06)

static func _cfg() -> Dictionary:
	return Ambitions.data().get("historia", {})


static func _pick(arr: Array, key: String) -> Variant:
	return arr[absi(hash(key)) % arr.size()] if not arr.is_empty() else null


## Rascunhos: histórias começadas e ainda não filmadas (NH-05), da mais recente para a mais antiga.
static func drafts(s: UniverseSession) -> Array:
	var out := all(s).filter(func(x: Dictionary) -> bool: return str(x.get("estado", "")) != "filmado")
	out.reverse()
	return out


## Personagens da biblioteca que servem para um papel: os seus primeiro, depois os exemplos.
static func library_cast(reg: ContentRegistry, role: String) -> Array:
	var mine := []
	var base := []
	for d in reg.list("entidade"):
		var tags: Array = d.get("tags", [])
		if "objeto" in tags or "alvo" in tags or "artefato" in tags or "populacao" in tags or "crianca" in tags:
			continue
		if not reg.is_base(str(d.id)) and reg.origem_de(str(d.id)) != "autoral":
			continue                     # gente gerada pelo universo não é elenco sugerido: só os seus e os exemplos
		var villain := "vilao" in tags or "antagonista" in tags
		if (role == "vilao") != villain:
			continue
		if role == "heroi" and not "heroi" in tags:
			continue
		(base if reg.is_base(str(d.id)) else mine).append(str(d.id))
	mine.sort()
	base.sort()
	return mine + base


## Sugestão de elenco (NH-02): herói e vilão da biblioteca, diferentes, pela semente.
static func suggest_cast(reg: ContentRegistry, h: Dictionary, seed_value: int = 0) -> Dictionary:
	# A ideia sugerida já falava de alguém: a primeira sugestão de elenco é essa gente.
	var sg: Dictionary = h.get("sugerido", {})
	if seed_value == 0 and reg.has(str(sg.get("heroi", ""))) and reg.has(str(sg.get("vilao", ""))):
		return {"heroi": str(sg.heroi), "vilao": str(sg.vilao)}
	var hs := library_cast(reg, "heroi")
	var vs := library_cast(reg, "vilao")
	var key := "%s|%d" % [str(h.get("id", "")), seed_value]
	var hero := str(_pick(hs, "h" + key)) if not hs.is_empty() else ""
	var vil := str(_pick(vs, "v" + key)) if not vs.is_empty() else ""
	if vil == hero:
		vil = ""
	return {"heroi": hero, "vilao": vil}


## Sugestão de lugar (NH-02): onde o herói já mora neste universo; senão, o primeiro lugar.
static func suggest_place(s: UniverseSession, h: Dictionary) -> String:
	var sg: Dictionary = h.get("sugerido", {})
	if not s.region(str(sg.get("regiao", ""))).is_empty() and str(sg.get("heroi", "")) == str(h.get("heroi", "")):
		return str(sg.regiao)            # o lugar de que a ideia sugerida falava
	for iid in s.instances():
		var rec: Dictionary = s.instances()[iid]
		if str(rec.get("def_id", "")) == str(h.get("heroi", "")) and not str(rec.get("regiao", "")).is_empty():
			return str(rec.regiao)
	return str(s.regions()[0].id) if not s.regions().is_empty() else ""


## Sugestão de ideia (NH-02): uma frase-modelo com gente e lugar deste universo (ou da biblioteca).
static func suggest_idea(s: UniverseSession, seed_value: int = 0) -> String:
	return str(suggest_idea_parts(s, seed_value).texto)


## A ideia sugerida e de quem e de onde ela fala: {texto, heroi, vilao, regiao} — os passos
## seguintes sugerem a mesma gente e o mesmo lugar.
static func suggest_idea_parts(s: UniverseSession, seed_value: int = 0) -> Dictionary:
	var reg := s.registry
	var cast := suggest_cast(reg, {"id": "ideia"}, seed_value + 1)
	var hn := str(reg.get_def(str(cast.heroi)).get("nome", "o herói"))
	var vn := str(reg.get_def(str(cast.vilao)).get("nome", "o vilão"))
	var regs := s.regions()
	var rg: Dictionary = (_pick(regs, "l%d" % seed_value) as Dictionary) if not regs.is_empty() else {}
	var tpl := str(_pick(_cfg().get("ideias", ["{heroi} enfrenta {vilao} em {lugar}"]), "i%d" % seed_value))
	return {"texto": Ambitions._fill(tpl, {"heroi": hn, "vilao": vn, "lugar": str(rg.get("nome", "a cidade"))}),
		"heroi": str(cast.heroi), "vilao": str(cast.vilao), "regiao": str(rg.get("id", ""))}


## Sugestão do acontecimento (NH-02): como o vilão aparece, pela semente; gente por perto; 5 min.
static func suggest_event(h: Dictionary, seed_value: int = 0) -> void:
	h.tipo = str(_pick(TIPOS.keys(), "%s|t%d" % [str(h.get("id", "")), seed_value]))
	h.civis = true
	h.duracao = 300.0


## Os arquétipos de poder de onde um poder novo pode partir: [{id, rotulo}].
static func archetypes() -> Array:
	var out := []
	var arqs := ProcLibrary.shared().section("arquetipos")
	for k in arqs:
		out.append({"id": str(k), "rotulo": str(arqs[k].get("rotulo", k))})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.rotulo) < str(b.rotulo))
	return out


## Um poder novo, SEU (AUTORAL), a partir de um arquétipo (o mesmo molde que a Forja de Poderes
## edita depois). Não mexe em nenhum poder que já existe.
static func archetype_power(reg: ContentRegistry, arq_id: String, seed_value: int, nome: String = "") -> Dictionary:
	var pg := PowerGenerator.new()
	pg.registry = reg
	var p := pg.generate_archetype(ProcRng.new(seed_value), arq_id, {"escala": "super"})
	if p.is_empty():
		return {"ok": false, "erro": "arquétipo desconhecido"}
	p.id = ForjaUUID.v4()
	p.origem = "autoral"
	p.erase("gerado_por")
	var tags: Array = (p.get("tags", []) as Array).duplicate()
	for t in ["gerado", "exemplo"]:
		tags.erase(t)
	p.tags = tags
	if not nome.strip_edges().is_empty():
		p.nome = nome.strip_edges()
	var r := reg.save_def(p)
	return {"ok": bool(r.get("ok", false)), "id": str(p.id), "nome": str(p.nome), "erro": str(r.get("erro", ""))}


## Ficha simples (NH-02, NH-04): um personagem novo, SEU, para o papel — nome, corpo e números
## saem do gerador de fichas; o poder parte do arquétipo escolhido. Tudo nasce AUTORAL.
## Devolve {ok, id, poder}.
static func quick_character(s: UniverseSession, role: String, nome: String, arq_id: String, seed_value: int) -> Dictionary:
	var reg := s.registry
	var gen := HeroSheetGenerator.new(reg)
	var sheets := gen.generate(seed_value, {"tipo": "antagonistas" if role == "vilao" else "herois", "quantidade": 1, "universo": s.universe_id})
	if sheets.is_empty():
		return {"ok": false, "erro": "o gerador não devolveu ficha"}
	var sh: Dictionary = sheets[0]
	var nm := nome.strip_edges()
	if nm.is_empty():
		nm = str(_pick(_cfg().get("nomes_vilao" if role == "vilao" else "nomes_heroi", ["Sem nome"]), "n%d" % seed_value))
	gen.set_text(sh, "nome", nm, sheets)
	gen.fix(sh, sheets)
	var did := ForjaUUID.v4()
	var d := gen.to_def(sh, {0: did}, sheets)
	d.id = did
	d.origem = "autoral"
	d.canon = "canon"
	var tags: Array = (d.get("tags", []) as Array).duplicate()
	for t in ["gerado", "exemplo", "heroi", "vilao", "antagonista"]:
		tags.erase(t)
	tags.append("vilao" if role == "vilao" else "heroi")
	d.tags = tags
	d.erase("itens_iniciais")              # ficha simples: sem itens gerados (dá para pôr depois na Forja de Personagem)
	var pw := archetype_power(reg, arq_id, seed_value + 17)
	if not bool(pw.ok):
		return {"ok": false, "erro": "poder: %s" % str(pw.erro)}
	d.poderes = [str(pw.id)]
	var r := reg.save_def(d)
	if not bool(r.get("ok", false)):
		reg.delete_def(str(pw.id), true)
		return {"ok": false, "erro": str(r.get("erro", "não salvou"))}
	return {"ok": true, "id": did, "poder": str(pw.id), "nome": nm}


## TROCAR o poder de um personagem por um novo, de arquétipo (o personagem fica só com ele). Se o
## personagem é da FORJA (exemplo) ou gerado, nasce uma cópia SUA, "<nome> (meu)", com o poder —
## o original não muda. Devolve {ok, id, poder, copia, substituiu}.
static func give_power(reg: ContentRegistry, entity_id: String, arq_id: String, seed_value: int) -> Dictionary:
	var raw := reg.get_raw(entity_id)
	if raw.is_empty():
		return {"ok": false, "erro": "personagem inexistente"}
	var pw := archetype_power(reg, arq_id, seed_value)
	if not bool(pw.ok):
		return pw
	var d := raw.duplicate(true)
	if reg.is_base(entity_id) or reg.origem_de(entity_id) != "autoral":
		d.id = ForjaUUID.v4()
		d.variante_de = entity_id
		d.revision = 1
		d.origem = "autoral"
		d.nome = "%s (meu)" % str(raw.get("nome", "?"))
		var tags: Array = (d.get("tags", []) as Array).duplicate()
		for t in ["gerado", "exemplo"]:
			tags.erase(t)
		d.tags = tags
	d.poderes = [str(pw.id)]
	var r := reg.save_def(d)
	if not bool(r.get("ok", false)):
		reg.delete_def(str(pw.id), true)
		return {"ok": false, "erro": str(r.get("erro", "não salvou"))}
	return {"ok": true, "id": str(d.id), "poder": str(pw.id), "copia": str(d.id) != entity_id, "substituiu": (raw.get("poderes", []) as Array).size()}


## Navegação para testar o personagem (e o poder dele) no Laboratório e voltar ao mesmo ponto
## do caminho (NH-03). `back` é a navegação de volta para a Nova história.
static func lab_nav(h: Dictionary, role: String, back_scene: String, back_nav: Dictionary) -> Dictionary:
	var who := str(h.get(role, ""))
	var other := str(h.get("vilao" if role == "heroi" else "heroi", ""))
	var foes := ["base:entidade.boneco"]
	if not other.is_empty() and other != who:
		foes.append(other)
	return {"modo": "laboratorio", "jogador": who, "oponentes": foes, "voltar": {"cena": back_scene, "nav": back_nav, "rotulo": "história"}}


## Um lugar novo para a história (NH, passo 3): entra no universo e ganha ponto no planeta.
static func new_place(s: UniverseSession, nome: String, bioma: String) -> Dictionary:
	var b := bioma if BIOMAS.any(func(x: Array) -> bool: return str(x[0]) == bioma) else "cidade"
	return s.add_region(nome, b, "Lugar criado para uma história.")


## Capítulos do universo (NH-06): cada um com o que guarda — a gravação (replay) e o filme.
## [{id, capitulo, titulo, resumo, dia, desfecho, replay, tem_replay, producao, tem_filme, video}]
static func chapters(s: UniverseSession) -> Array:
	var out := []
	for h in all(s):
		if not h.has("capitulo"):
			continue
		var rid := str(h.get("replay", ""))
		var pid := str(h.get("producao", ""))
		out.append({"id": str(h.id), "capitulo": int(h.capitulo), "titulo": str(h.get("titulo", "")), "resumo": str(h.get("resumo", "")),
			"dia": int(h.get("jogado_dia", 0)), "desfecho": str(h.get("desfecho_texto", h.get("desfecho", ""))),
			"replay": rid, "tem_replay": not rid.is_empty() and ReplayStore.has(rid),
			"producao": pid, "tem_filme": not pid.is_empty() and s.registry.has(pid), "video": str(h.get("video", ""))})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.capitulo) < int(b.capitulo))
	return out
