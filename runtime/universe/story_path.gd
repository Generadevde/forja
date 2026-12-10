class_name StoryPath
extends RefCounted
## "Nova história" (pedido do criador, 10/12/2026): um caminho guiado pelas ferramentas que já
## existem, do Início até um capítulo jogado e filmado.
##   1. Ideia — uma frase vira título e resumo do capítulo;
##   2. Herói e vilão — da biblioteca (ou criados na Forja de Personagem);
##   3. Acontecimento — um confronto da Forja de Eventos (mesmo formato), num lugar do planeta
##      (uma região do universo); ajustável na Forja de Eventos no modo simples;
##   4. Viver — no Meu Universo, como a instância do herói, chegando ao lugar; o acontecimento
##      começa e o Cinema grava;
##   5. Filmar — a gravação vira uma produção do Cinema com direção automática; o capítulo fica na
##      crônica do universo.
## O andamento fica no estado do universo (`historias`), então dá para sair para uma ferramenta,
## voltar, pular e voltar etapas. Nada aqui desenha.

const ETAPAS := ["ideia", "elenco", "acontecimento", "viver", "filmar"]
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
		"heroi": "", "vilao": "", "evento": "", "regiao": "", "tipo": "duelo", "civis": true, "etapa": "elenco", "estado": "rascunho",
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
	return r


## A instância do herói no universo: a que já existe (de preferência a que você controla), ou uma
## nova na região do capítulo.
static func hero_instance(s: UniverseSession, hero_id: String, rid: String) -> String:
	if s.player_iid() != "" and str(s.instances()[s.player_iid()].get("def_id", "")) == hero_id:
		return s.player_iid()
	for iid in s.instances():
		var rec: Dictionary = s.instances()[iid]
		if str(rec.get("def_id", "")) == hero_id and str(rec.get("estado", "ativo")) != "morto":
			return str(iid)
	return s.add_instance(hero_id, rid)


## Prepara o "Viver": o planeta existe, o herói é a instância que você controla e chega ao lugar
## do capítulo. Devolve a navegação para o mundo (ou {erro}).
static func prepare_play(s: UniverseSession, h: Dictionary, root: String = "user://forja/universos") -> Dictionary:
	if str(h.get("heroi", "")).is_empty() or str(h.get("evento", "")).is_empty():
		return {"erro": "falta o herói ou o acontecimento"}
	var ok := UniverseWorld.ensure_planet(s.universe_id, root)
	if not bool(ok.ok):
		return {"erro": str(ok.get("erro", "planeta"))}
	var s2 := s if s.planet != null else UniverseSession.open(s.registry, s.universe_id, root)
	var rid := str(h.get("regiao", ""))
	if s2.region(rid).is_empty():
		rid = str(s2.regions()[0].id)
		h.regiao = rid
	var iid := hero_instance(s2, str(h.heroi), rid)
	if iid.is_empty():
		return {"erro": "não consegui pôr o herói no universo"}
	h.heroi_inst = iid
	s2.set_player(iid)
	var pl := s2.region_planet(rid)
	if pl.has("dir") and s2.planet != null:
		var spec := s2.planet.planet.spec
		var c := PlanetCoord.from_global(spec, PlanetMath.scale(PlanetMath.of(pl.dir), spec.radius()))
		(s2.planet.meta.posicoes as Dictionary)["inst:" + iid] = {"planeta": c.to_dict(), "salvo_em": DefTypes.now_iso(), "universo": s2.universe_id}
		s2.planet.save_meta()
	if s2 != s:
		var hh := find(s2, str(h.id))
		if hh.is_empty():
			all(s2).append(h.duplicate(true))
		else:
			hh.merge(h, true)
	var err := s2.save()
	return {"nav": {"universo": s2.universe_id, "inst": iid, "historia": str(h.id)}} if err == OK else {"erro": error_string(err)}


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
	h.capitulo = chapter_number(s, h)
	h.desfecho = desfecho
	h.desfecho_texto = desfecho_texto
	h.replay = replay_id
	h.estado = "jogado"
	h.etapa = "filmar"
	h.jogado_dia = s.day()
	s.state.add_chronicle({"dia": s.day(), "tipo": "capitulo", "historia": str(h.id), "texto": "Capítulo %d — %s. %s %s" % [int(h.capitulo), h.titulo, h.resumo, desfecho_texto]})


## O capítulo foi filmado (produção do Cinema feita da gravação): fica na crônica.
static func filmed(s: UniverseSession, h: Dictionary, producao_id: String) -> void:
	h.producao = producao_id
	h.estado = "filmado"
	h.filmado_dia = s.day()
	s.state.add_chronicle({"dia": s.day(), "tipo": "capitulo_filmado", "historia": str(h.id), "producao": producao_id,
		"texto": "Capítulo %d — %s — foi filmado (Cinema)." % [chapter_number(s, h), str(h.titulo).trim_suffix("…")]})


## A produção do Cinema com a gravação do capítulo, dirigida automaticamente no estilo pedido.
static func make_film(reg: ContentRegistry, h: Dictionary, estilo: String = "anime") -> Dictionary:
	var player := ReplayStore.player(str(h.get("replay", "")))
	if player == null:
		return {"ok": false, "erro": "a gravação do capítulo não foi encontrada"}
	var p := CinemaModel.new_project("Capítulo %d — %s" % [int(h.get("capitulo", 0)), h.titulo])
	CinemaModel.replay_scene(p, str(h.replay), player, 0.0, -1.0, str(h.titulo))
	var r := AutoDirector.direct_scene(reg, p, 0, AutoDirector.ESTILOS.get(estilo, AutoDirector.ESTILOS.anime), 1)
	p.historia = str(h.id)
	var sv := reg.save_def(p)
	if not bool(sv.get("ok", false)):
		return {"ok": false, "erro": str(sv.get("erro", "falha ao salvar a produção"))}
	return {"ok": true, "id": str(p.id), "planos": (r.get("planos", []) as Array).size(), "duracao": player.duration()}
