class_name SocialWeb
extends RefCounted
## Vida social do universo (Parte 3): o que as pessoas sentem umas pelas outras, do que se lembram,
## o que ouvem dizer e o que querem fazer com isso. Tudo é dado no estado do universo
## (`state.data.social`) e anda dia a dia junto com o resto do universo (organizações, Estados,
## população), enquanto você anda pelo mundo ou quando passa o tempo pelo painel.
##
## Sentimentos de A por B (0–100, não simétricos): afeto, atração, confiança, ressentimento,
## admiração. Mudam pelo que acontece (salvar, trair, matar um parente, treinar junto, perder um
## duelo, conviver na mesma cidade) e pelo que se ouve dizer (rumores que andam de pessoa em pessoa
## e de região em região). Desejos sociais (aproximar-se, cortejar, casar, proteger quem ama,
## vingar-se, conspirar, trair por ambição, reconciliar) entram como opções com utilidade, iguais às
## outras escolhas da vida dos NPCs: romance, ciúme, traição e intriga nascem daí, não de roteiro.
## O narrador lê a rede e procura situações com potencial (triângulo, aprendiz que descobre o
## segredo do mestre, dois rivais na mesma cidade) no ritmo da regra calmo/normal/novela.
##
## Quem está de corpo inteiro perto de você (regiões carregadas, viajantes por perto, você mesmo)
## sente e ouve igual, mas nada físico acontece com ele aqui (duelos, mortes, viagens): isso fica
## para quando ele voltar a ser dado. A crônica é escrita por frases-modelo (content/procgen/
## drama.json) escolhidas pela semente do universo — o mesmo universo conta a mesma história.

const VERSION := 1
const DAY := 86400.0
const KEYS := ["afeto", "atracao", "confianca", "ressentimento", "admiracao", "medo"]
const AF := 0
const AT := 1
const CO := 2
const RE := 3
const AD := 4
const ME := 5
const DEFAULT := [0.0, 0.0, 30.0, 0.0, 0.0, 0.0]
const ADULTO := 18.0
const IDADE_LUTA := 16.0              # abaixo disto é criança: não luta nem é alvo (FG-03)
const MAX_DIAS_POR_PASSO := 7
const MEM_MAX := 50
const FEITOS_MAX := 60
const RUMORES_MAX := 80
const SEGREDOS_MAX := 60
const DATA_PATH := "res://content/procgen/drama.json"

static var _cfg_cache: Dictionary = {}

var s: UniverseSession
var d: Dictionary
var cfg: Dictionary
var rng := RandomNumberGenerator.new()
var seed_str := ""

# Por passo (transitório).
var _t := 0.0                         # relógio do universo no passo
var _dia := 1                         # dia do universo no passo
var _alive: Array = []
var _alive_set := {}
var _region_of := {}
var _by_region := {}
var _phys := {}
var _str := {}
var _held := {}                       # iid -> [uid] itens que carrega
var _live := {}
var _buf: Array = []                  # entradas da crônica deste avanço (ordenadas no fim)
var _out: Array = []                  # o que aconteceu (para a interface)
var _cause := ""                      # intervenção sua por trás do que está acontecendo (filtro)

var rise: SocialRise                  # surgimento de heróis e vilões (D)
var family: SocialFamily              # filhos e gerações (F)
var items: SocialItems                # artefatos: achar, disputar, mudar quem carrega, vir de longe (J)
var hand: CreatorHand                 # a sua mão invisível (J)
var talk: SocialTalk                  # conversa, recrutas, juramentos e promessas (Etapa 4)
var groups: SocialGroups              # grupos com agenda (Etapa 6)
var narrator: Narrator                # situações que viram fios e acontecimentos (Etapa 5)
var plans: SocialPlans                # planos de vilão, reação dos heróis, quem vem de longe (Etapa 5)
var monsters: SocialMonsters          # ninhos de monstros, bestiário, domar (Etapa 7)
var titans: SocialTitans              # titãs: dormem, despertam, andam, são enfrentados (Etapa 7)
var crafts: SocialCrafts              # ofícios, conserto de itens e ferrugem (Etapa 8)


func _init(session: UniverseSession) -> void:
	s = session
	if not s.state.data.has("social"):
		s.state.data.social = {}
	d = s.state.data.social
	for k in ["sent", "lacos", "familia", "memorias", "feitos", "juras", "idade", "conhecidos", "perseguicoes",
			"protecoes", "ultimos", "mestres", "tracos", "regras"]:
		if not d.has(k):
			d[k] = {}
	for k in ["rumores", "segredos", "intervencoes"]:
		if not d.has(k):
			d[k] = []
	if not d.has("versao"):
		d.versao = VERSION
	if not d.has("semente"):
		d.semente = absi(hash(s.universe_id)) % 1000003
	seed_str = str(d.semente)
	cfg = data()
	rise = SocialRise.new(self)
	family = SocialFamily.new(self)
	items = SocialItems.new(self)
	hand = CreatorHand.new(self)
	talk = SocialTalk.new(self)
	groups = SocialGroups.new(self)
	narrator = Narrator.new(self)
	plans = SocialPlans.new(self)
	monsters = SocialMonsters.new(self)
	titans = SocialTitans.new(self)
	crafts = SocialCrafts.new(self)


static func data() -> Dictionary:
	if _cfg_cache.is_empty():
		var f := FileAccess.open(DATA_PATH, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			if typeof(parsed) == TYPE_DICTIONARY:
				_cfg_cache = parsed
	return _cfg_cache


# ================================================================== regras do drama

## Regras do drama (no estado do universo, não na definição): frequencia (calmo|normal|novela),
## mortes (duelos podem matar), surgimento (gente comum pode ganhar poder sozinha).
const RULE_DEFAULTS := {"filhos": "normal", "frequencia": "normal", "mortes": true, "surgimento": "raro", "morte_encarnado": "definitiva", "romance": "livre", "vida_social_max": 200, "fios_por_regiao": 3, "ninhos": "nunca", "ferrugem": false}


func rule(key: String) -> Variant:
	if (d.regras as Dictionary).has(key):
		return d.regras[key]
	return _def_rules().get(key, RULE_DEFAULTS.get(key))


## As regras de drama da definição do universo, lidas uma vez por passo (resolver a definição a
## cada pergunta custava a maior parte do tempo do dia).
var _def_rules_cache: Dictionary = {}
var _def_rules_ok := false
var _place_cache: Dictionary = {}


func _def_rules() -> Dictionary:
	if not _def_rules_ok:
		_def_rules_cache = s.universe_def().get("regras", {}).get("drama", {})
		_def_rules_ok = true
	return _def_rules_cache


func set_rule(key: String, v: Variant) -> void:
	d.regras[key] = v


func factor() -> float:
	return float(cfg.get("frequencias", {}).get(str(rule("frequencia")), {}).get("fator", 1.0))


# ================================================================== sentimentos

func feel(a: String, b: String) -> Array:
	var row: Dictionary = d.sent.get(a, {})
	if not row.has(b):
		return DEFAULT.duplicate()
	var v: Array = (row[b] as Array).duplicate()
	while v.size() < KEYS.size():
		v.append(0.0)                    # universos de antes do medo (VS-01): começa em zero
	return v


func value(a: String, b: String, key: String) -> float:
	return float(feel(a, b)[KEYS.find(key)])


func _vec(a: String, b: String) -> Array:
	if not d.sent.has(a):
		d.sent[a] = {}
	var row: Dictionary = d.sent[a]
	if not row.has(b):
		row[b] = DEFAULT.duplicate()
		_species_first(a, b, row[b])
	while (row[b] as Array).size() < KEYS.size():
		(row[b] as Array).append(0.0)
	return row[b]


# ------------------------------------------------------------------ espécies (Etapa 7)

var _sp_cache: Dictionary = {}


## Está fora de casa porque um titã passou (TI-02)? Volta quando o perigo acaba.
func evacuated(iid: String) -> bool:
	for t in titans.awake():
		for rid in t.get("evacuados", {}):
			if iid in t.evacuados[rid].get("quem", []):
				return true
	return false


## Id da espécie de alguém (padrão: humano).
func species_id(iid: String) -> String:
	if not _sp_cache.has(iid):
		_sp_cache[iid] = Species.id_in(s.instances().get(iid, {}).get("def", {}))
	return _sp_cache[iid]


func species_of(iid: String) -> Dictionary:
	return Species.get_def(s.registry, species_id(iid))


## Relações entre espécies deste universo (ES-04): {"idA|idB": alianca | comercio | desconfianca | odio}.
func species_relations() -> Dictionary:
	var t: Variant = rule("relacoes_especies")
	return t if typeof(t) == TYPE_DICTIONARY else {}


func set_species_relation(a: String, b: String, kind: String) -> void:
	var t := species_relations().duplicate(true)
	if kind == "neutra" or kind.is_empty():
		t.erase(Species.pair_key(a, b))
	else:
		t[Species.pair_key(a, b)] = kind
	set_rule("relacoes_especies", t)


## A primeira impressão entre dois de espécies diferentes vem da relação entre os povos:
## é o ponto de partida do sentimento, que a convivência depois muda como qualquer outro.
func _species_first(a: String, b: String, v: Array) -> void:
	var t := species_relations()
	if t.is_empty():
		return
	var feel_d := Species.relation_feel(Species.relation(t, species_id(a), species_id(b)))
	for k in feel_d:
		var i := KEYS.find(str(k))
		if i >= 0:
			v[i] = clampf(float(v[i]) + float(feel_d[k]), 0.0, 100.0)


## Muda o que A sente por B (`delta` com nomes de sentimento). Retornos decrescentes perto dos
## extremos: o vigésimo encontro não pesa como o primeiro.
func change(a: String, b: String, delta: Dictionary) -> void:
	if a.is_empty() or b.is_empty() or a == b:
		return
	var v := _vec(a, b)
	for k in delta:
		var i := KEYS.find(str(k))
		if i < 0:
			continue
		var x := float(delta[k])
		var cur := float(v[i])
		if x > 0.0 and absf(x) < 6.0:
			x *= (1.0 - cur / 110.0)
		v[i] = clampf(cur + x, 0.0, 100.0)


## Quanto um tipo de acontecimento pesa NESTE universo (VS-02): 1 por padrão; a definição do
## universo (`regras.drama.eventos`) e o criador, no painel, mudam (`social.regras.eventos`).
func event_mult(kind: String) -> float:
	var mine: Dictionary = d.regras.get("eventos", {})
	if mine.has(kind):
		return float(mine[kind])
	return float(_def_rules().get("eventos", {}).get(kind, 1.0))


func set_event_mult(kind: String, x: float) -> void:
	if not d.regras.has("eventos"):
		d.regras.eventos = {}
	d.regras.eventos[kind] = clampf(x, 0.0, 4.0)


## Os acontecimentos que mexem com sentimentos, com rótulo e o peso neste universo (para a tela).
func event_rules() -> Array:
	var out := []
	var labels: Dictionary = cfg.get("eventos_rotulos", {})
	for k in cfg.get("eventos", {}):
		out.append({"id": str(k), "rotulo": str(labels.get(k, k)), "peso": event_mult(str(k)), "efeito": cfg.eventos[k]})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.rotulo) < str(b.rotulo))
	return out


func _apply_event(kind: String, author: String, target: String, mult0: float = 1.0) -> void:
	var mult := mult0 * event_mult(kind)
	if mult <= 0.0:
		return
	var ev: Dictionary = cfg.get("eventos", {}).get(kind, {})
	if ev.has("ambos"):
		change(author, target, _scaled(ev.ambos, mult))
		change(target, author, _scaled(ev.ambos, mult))
	if ev.has("autor_para_alvo"):
		change(author, target, _scaled(ev.autor_para_alvo, mult))
	if ev.has("alvo_para_autor"):
		change(target, author, _scaled(ev.alvo_para_autor, mult))


static func _scaled(dd: Dictionary, m: float) -> Dictionary:
	var o := {}
	for k in dd:
		o[k] = float(dd[k]) * m
	return o


## Compatibilidade de um par (0–1), fixa pela semente: alguns se dão bem de cara, outros não.
func compat(a: String, b: String) -> float:
	var key := (a + b) if a < b else (b + a)
	return float(absi(hash(seed_str + "|c|" + key)) % 10007) / 10006.0


## O quanto A pode se sentir atraído por B (0–1): a química do par (fixa pela semente) pesa metade;
## a outra metade vem da personalidade — quem admira força olha para quem é forte, quem é
## sociável e paciente combina com gente parecida, ambição demais dos dois lados afasta (VS-04).
func romance_compat(a: String, b: String) -> float:
	var ta := traits(a)
	var tb := traits(b)
	var like := 1.0 - (absf(float(ta.soc) - float(tb.soc)) + absf(float(ta.pac) - float(tb.pac))) * 0.5
	var pull := 0.0
	if bool(ta.forte) and strength(b) >= strength(a):
		pull += 0.15
	if float(ta.amb) >= 0.7 and float(tb.amb) >= 0.7:
		pull -= 0.15
	return clampf(0.5 * compat(a, b) + 0.5 * clampf(like + pull, 0.0, 1.0), 0.0, 1.0)


## Regra do universo para romance: "livre" (padrão), "raro" ou "nenhum" — multiplica a atração.
func romance_rate() -> float:
	return float(cfg.get("romance_regra", {}).get(str(rule("romance")), 1.0))


# ================================================================== quem é quem

func nome(iid: String) -> String:
	if iid == s.player_iid() and not iid.is_empty():
		return str(s.instances().get(iid, {}).get("def", {}).get("nome", "você"))
	return str(s.instances().get(iid, {}).get("def", {}).get("nome", "?"))


func age(iid: String) -> float:
	if not d.idade.has(iid):
		_meet(iid)
	return float(d.idade.get(iid, 25.0))


func adult(iid: String) -> bool:
	return age(iid) >= ADULTO


func fam(iid: String) -> Dictionary:
	if not d.familia.has(iid):
		d.familia[iid] = {"pais": [], "filhos": [], "irmaos": [], "conjuge": ""}
	return d.familia[iid]


func relatives(iid: String) -> Array:
	var f := fam(iid)
	var out: Array = []
	for k in ["pais", "filhos", "irmaos"]:
		for x in f.get(k, []):
			if not str(x) in out:
				out.append(str(x))
	if not str(f.get("conjuge", "")).is_empty():
		out.append(str(f.conjuge))
	return out


## Parentes de sangue: pais, avós, filhos, netos, irmãos, tios, sobrinhos e primos.
func blood(a: String, b: String) -> bool:
	if a == b:
		return false
	var ka := _kin_up(a)
	var kb := _kin_up(b)
	if ka.has(b) or kb.has(a):
		return true                      # pai, avô, irmão, tio — ou o inverso (filho, neto, sobrinho)
	for x in ka:
		if kb.has(x):
			return true                  # alguém em comum acima: irmãos, primos
	return false


## Quem está acima ou ao lado na família: pais, avós, irmãos e irmãos dos pais.
func _kin_up(iid: String) -> Dictionary:
	if _fast and _kin_cache.has(iid):
		return _kin_cache[iid]
	var out := {}
	var f := fam(iid)
	for p in f.get("pais", []):
		out[str(p)] = true
		var fp := fam(str(p))
		for g in fp.get("pais", []):
			out[str(g)] = true
		for u in fp.get("irmaos", []):
			out[str(u)] = true
	for i in f.get("irmaos", []):
		out[str(i)] = true
	if _fast:
		_kin_cache[iid] = out
	return out


static func pair(a: String, b: String) -> String:
	return "%s|%s" % [a, b] if a < b else "%s|%s" % [b, a]


func bond(a: String, b: String) -> String:
	return str(d.lacos.get(pair(a, b), {}).get("tipo", ""))


func bond_since(a: String, b: String) -> int:
	return int(d.lacos.get(pair(a, b), {}).get("desde", _dia))


func partner(iid: String) -> String:
	var sp := str(fam(iid).get("conjuge", ""))
	if not sp.is_empty():
		return sp
	for k in d.lacos:
		var l: Dictionary = d.lacos[k]
		if str(l.get("tipo", "")) in ["namoro", "casal"]:
			var ab: PackedStringArray = str(k).split("|")
			if ab[0] == iid:
				return ab[1]
			if ab[1] == iid:
				return ab[0]
	return ""


func _set_bond(a: String, b: String, kind: String) -> void:
	if kind.is_empty():
		d.lacos.erase(pair(a, b))
	else:
		d.lacos[pair(a, b)] = {"tipo": kind, "desde": _dia}


var _fast := false                    # dentro de conviver/rumores: traços e parentesco não mudam, vale a memória curta
var _tr_cache: Dictionary = {}
var _kin_cache: Dictionary = {}


func traits(iid: String) -> Dictionary:
	if _fast:
		if not _tr_cache.has(iid):
			_fast = false
			_tr_cache[iid] = traits(iid)
			_fast = true
		return _tr_cache[iid]
	var rec: Dictionary = s.instances().get(iid, {})
	var df: Dictionary = rec.get("def", {})
	var vida: Dictionary = df.get("vida", {}).get("personalidade", {})
	var per: Dictionary = df.get("personalidade", {})
	var extra: Dictionary = d.tracos.get(iid, {})
	var goals := []
	for g in df.get("vida", {}).get("objetivos", []):
		goals.append(str(g.get("tipo", "")))
	return {
		"soc": clampf(1.0 - float(vida.get("independencia", 0.4)) * 0.6, 0.2, 1.0),
		"amb": clampf(float(vida.get("ambicao", 0.4)) + float(extra.get("ambicao", 0.0)), 0.0, 1.5),
		"agr": clampf(float(per.get("agressividade", 0.4)) + float(extra.get("sombra", 0.0)) * 0.3, 0.0, 1.5),
		"pac": clampf(float(per.get("paciencia", 0.5)) - float(extra.get("orgulho", 0.0)) * 0.3, 0.0, 1.0),
		"dev": clampf((0.4 if "proteger" in goals else 0.0) + float(extra.get("dever", 0.0)) + (0.3 if "heroi" in (df.get("tags", []) as Array) else 0.0), 0.0, 1.5),
		"medo": float(extra.get("medo", 0.0)),
		"forte": "ficar_mais_forte" in goals or "superar" in goals,
	}


## Força de luta pelo registro (para o que acontece longe da tela): força, técnica, vida,
## resistência, poderes (os da ficha, os ganhos e os dos itens que carrega).
func strength(iid: String) -> float:
	if _str.has(iid):
		return float(_str[iid])
	var rec: Dictionary = s.instances().get(iid, {})
	var ps := PropertySet.new()
	ps.from_dict(rec.get("props", {}))
	var f := ps.num("forca", 10.0) if ps.has("forca") else 10.0
	var t := ps.num("tecnica") if ps.has("tecnica") else 0.0
	var hp := ps.max_value("integridade") if ps.has("integridade") else (ps.num("integridade_max") if ps.has("integridade_max") else 150.0)
	var r := ps.num("resistencia") if ps.has("resistencia") else 5.0
	var pw := (rec.get("def", {}).get("poderes", []) as Array).size() + (rec.get("evolucao", {}).get("poderes_ganhos", []) as Array).size()
	for uid in _held.get(iid, []):
		var it: Dictionary = s.items().get(uid, {})
		var idf: Dictionary = it.get("def", {})
		var ips := PropertySet.new()
		ips.from_dict(it.get("props", {}))
		if ips.has("dano"):
			f += ips.num("dano")
		if not (idf.get("poderes", []) as Array).is_empty():
			pw += 1
	var out := f * (1.0 + clampf(t, 0.0, 100.0) / 200.0) * sqrt(maxf(1.0, hp)) * (1.0 + r / 100.0) * (1.0 + 0.5 * float(pw))
	_str[iid] = out
	return out


## Item que passou a ser carregado nos dados: arma na mão direita, o resto na bolsa.
static func carry_state(it: Dictionary) -> void:
	if "arma" in it.get("def", {}).get("categorias", []):
		it.estado = "mao"
		it.mao = "mao_d"
	else:
		it.estado = "inventario"
		it.mao = ""


static func notable_item(it: Dictionary) -> bool:
	var idf: Dictionary = it.get("def", {})
	return "artefato" in idf.get("categorias", []) or not (idf.get("poderes", []) as Array).is_empty()


# ================================================================== primeiro encontro

## Quem entra na rede pela primeira vez traz o que a ficha diz: idade, família, vínculos e mestre.
func _meet(iid: String) -> void:
	if d.conhecidos.has(iid):
		return
	d.conhecidos[iid] = _dia
	var rec: Dictionary = s.instances().get(iid, {})
	var df: Dictionary = rec.get("def", {})
	var ps := PropertySet.new()
	ps.from_dict(rec.get("props", {}))
	var idade := ps.num("idade") if ps.has("idade") else float(df.get("idade", 0.0))
	if idade <= 0.0:
		idade = 22.0 + float(absi(hash(seed_str + iid)) % 18)
	d.idade[iid] = idade
	fam(iid)
	var ini: Dictionary = cfg.get("vinculos_iniciais", {})
	for v in df.get("identidade", {}).get("vinculos", []):
		if typeof(v) != TYPE_DICTIONARY:
			continue
		var other := s.instance_of_def(str(v.get("com", "")))
		if other.is_empty() or other == iid:
			continue
		var kind := str(v.get("tipo", ""))
		match kind:
			"pai", "mae":
				_add_unique(fam(iid).filhos, other)
				_add_unique(fam(other).pais, iid)
			"filho":
				_add_unique(fam(iid).pais, other)
				_add_unique(fam(other).filhos, iid)
			"irmao":
				_add_unique(fam(iid).irmaos, other)
				_add_unique(fam(other).irmaos, iid)
			"rival", "nemesis":
				_set_bond(iid, other, "rivais")
		if ini.has(kind):
			change(iid, other, ini[kind])
	# Mestre (de ficha ou da vida): admiração e confiança de quem aprende.
	var m_def := str(rec.get("vida", {}).get("mestre", df.get("vida", {}).get("mestre", "")))
	var m := s.instance_of_def(m_def) if not m_def.is_empty() else ""
	if not m.is_empty() and m != iid:
		d.mestres[iid] = m
		change(iid, m, ini.get("mestre", {}))
		change(m, iid, ini.get("aprendiz", {}))
	# Relações de acontecimentos (por definição: aliados, inimigos).
	for k in s.state.data.get("relacoes", {}):
		var parts: PackedStringArray = str(k).split("|")
		if parts.size() != 2 or not str(df.get("id", "")) in parts:
			continue
		var other_def := parts[1] if parts[0] == str(df.get("id", "")) else parts[0]
		var o2 := s.instance_of_def(other_def)
		if o2.is_empty():
			continue
		var rk := str(s.state.data.relacoes[k])
		if rk in ["inimigos", "inimigo", "rivais"]:
			change(iid, o2, {"ressentimento": 50.0})
		elif rk in ["aliados", "aliado", "amigos"]:
			change(iid, o2, {"afeto": 40.0, "confianca": 60.0})


static func _add_unique(arr: Array, v: String) -> void:
	if not v in arr:
		arr.append(v)


# ================================================================== memória, feitos, crônica

## Memória social (VS-03): [dia, quem fez, o quê, a quem, fonte] — fonte "viu" (estava lá, ou foi
## com ela) ou "ouviu" (contaram). Entradas antigas, sem fonte, contam como "viu".
func remember(iid: String, who: String, did: String, target: String, fonte: String = "viu") -> void:
	if iid.is_empty():
		return
	if not d.memorias.has(iid):
		d.memorias[iid] = []
	var m: Array = d.memorias[iid]
	m.append([_dia, who, did, target, fonte])
	while m.size() > MEM_MAX:
		m.pop_front()


## Quem fez o quê a quem, do ponto de vista de `iid` (as memórias dele).
func memories(iid: String) -> Array:
	return d.memorias.get(iid, [])


static func memory_source(m: Array) -> String:
	if m.size() >= 5:
		return str(m[4])
	return "ouviu" if str(m[2]).begins_with("ouviu:") else "viu"


static func memory_fact(m: Array) -> String:
	return str(m[2]).trim_prefix("ouviu:")


func deed(iid: String, kind: String, vars: Dictionary = {}) -> void:
	if iid.is_empty() or not s.instances().has(iid):
		return
	var tpl := str(cfg.get("feitos", {}).get(kind, kind))
	var txt := _fill(tpl, vars)
	if not d.feitos.has(iid):
		d.feitos[iid] = []
	var f: Array = d.feitos[iid]
	f.append({"dia": _dia, "relogio": _t, "tipo": kind, "texto": txt})
	# Cheia a biografia, sai o feito comum mais antigo; os marcantes (herdou, fundou, cresceu…) ficam.
	var keep: Array = cfg.get("feitos_marcantes", [])
	while f.size() > FEITOS_MAX:
		var drop := 0
		for i in f.size():
			if not str(f[i].tipo) in keep:
				drop = i
				break
		f.remove_at(drop)


## Biografia viva: o que a pessoa fez e viveu de verdade (amou, perdeu, venceu, traiu, ganhou poder).
func deeds(iid: String) -> Array:
	return d.feitos.get(iid, [])


func _fill(tpl: String, vars: Dictionary) -> String:
	var out := tpl
	for k in vars:
		out = out.replace("{%s}" % k, str(vars[k]))
	return out


## Frase-modelo escolhida pela semente do universo e pela chave do acontecimento.
func line(kind: String, vars: Dictionary, key: String = "") -> String:
	var opts: Array = cfg.get("frases", {}).get(kind, [])
	if opts.is_empty():
		return _fill(kind, vars)
	var i := absi(hash(seed_str + "|" + kind + "|" + key)) % opts.size()
	var txt := _fill(str(opts[i]), vars)
	return txt.strip_edges().replace("  ", " ").replace(" ,", ",").replace(" .", ".")


func pick_text(group: String, sub: String, key: String, vars: Dictionary = {}) -> String:
	var opts: Array = cfg.get(group, {}).get(sub, [])
	if opts.is_empty():
		return sub
	return _fill(str(opts[absi(hash(seed_str + "|" + group + sub + "|" + key)) % opts.size()]), vars)


func place_name(rid: String) -> String:
	if rid.is_empty():
		return "algum lugar"
	if not _place_cache.has(rid):
		_place_cache[rid] = str(s.region(rid).get("nome", rid))
	return str(_place_cache[rid])


## Entrada da crônica do universo (escrita no fim do avanço, na ordem dos dias).
func chron(kind: String, text: String, who: Array, rid: String = "", extra: Dictionary = {}) -> Dictionary:
	var e := {"dia": _dia, "relogio": _t, "tipo": kind, "texto": text, "envolvidos": who, "regiao": rid,
		"peso": int(cfg.get("peso", {}).get(kind, 3)), "social": true}
	e.merge(extra, true)
	if not _cause.is_empty() and not e.has("causa"):
		e.causa = _cause
	_buf.append(e)
	_out.append({"tipo": "social", "subtipo": kind, "texto": text, "envolvidos": who, "regiao": rid})
	return e


# ================================================================== rumores e segredos

const RUMOR_FATO := {"morte": "matou", "traicao": "traiu", "duelo": "venceu", "vinganca": "jurou", "heroismo": "salvou",
	"romance": "namora", "segredo": "segredo", "artefato": "achou", "poder": "poder"}


## Um rumor nasce de um fato: o que aconteceu (`versoes[0]` é a verdade), sobre quem, onde. Ao
## passar de boca em boca e de região em região ele pode ganhar versões distorcidas (VS-08); cada
## pessoa guarda a versão que ouviu (`versao_de`) e age por ela (VS-09).
func rumor(kind: String, text: String, about: Array, rid: String, item: String = "") -> Dictionary:
	var r := {"id": "rum_%d_%d" % [_dia, d.rumores.size() + rng.randi() % 100000], "tipo": kind, "texto": text, "sobre": about,
		"item": item, "dia": _dia, "origem": rid, "conhecem": {}, "regioes": {},
		"versoes": [{"texto": text, "sobre": about.duplicate(), "fato": str(RUMOR_FATO.get(kind, kind))}], "versao_de": {}, "versao_regiao": {}}
	if not rid.is_empty():
		r.regioes[rid] = true
	for w in about:
		r.conhecem[str(w)] = true
	(d.rumores as Array).append(r)
	while (d.rumores as Array).size() > RUMORES_MAX:
		(d.rumores as Array).pop_front()
	return r


static func _versions(r: Dictionary) -> Array:
	if not r.has("versoes"):
		r.versoes = [{"texto": str(r.get("texto", "")), "sobre": (r.get("sobre", []) as Array).duplicate(), "fato": str(RUMOR_FATO.get(str(r.get("tipo", "")), str(r.get("tipo", ""))))}]
		r.versao_de = {}
		r.versao_regiao = {}
	return r.versoes


## A versão do rumor que `iid` conhece ({texto, sobre, fato}); quem não ouviu, ou viveu o fato, tem a verdade.
func rumor_version(r: Dictionary, iid: String) -> Dictionary:
	var vs := _versions(r)
	return vs[clampi(int(r.versao_de.get(iid, 0)), 0, vs.size() - 1)]


## A versão é falsa? (fala de outra pessoa, ou de outro fato, que a verdade)
static func rumor_false(r: Dictionary, ver: int) -> bool:
	if bool(r.get("inventado", false)):
		return true                      # plantado por você como mentira: falso em qualquer versão
	var vs := _versions(r)
	if ver <= 0 or ver >= vs.size():
		return false
	return str(vs[ver].fato) != str(vs[0].fato) or JSON.stringify(vs[ver].sobre) != JSON.stringify(vs[0].sobre)


## O que `iid` ouviu dizer (os rumores que conhece, mais novos primeiro).
func rumors_known(iid: String) -> Array:
	var out := []
	for r in d.rumores:
		if (r.conhecem as Dictionary).has(iid):
			out.append(r)
	out.reverse()
	return out


## Uma versão distorcida do rumor (VS-08), a partir da versão `base`: exagero (o duelo vira morte,
## o namoro vira traição) ou troca de autor (a culpa cai em outra pessoa do lugar). Devolve o
## índice da versão nova, ou `base` se não há como distorcer.
func _distort(r: Dictionary, base: int, rid: String) -> int:
	var vs := _versions(r)
	if vs.size() >= 4:
		return base
	var cur: Dictionary = vs[base]
	var about: Array = cur.sobre
	if about.is_empty():
		return base
	var dc: Dictionary = cfg.get("distorcao", {})
	var ex := str(dc.get("exagero", {}).get(str(r.tipo), ""))
	var frases: Dictionary = dc.get("frases", {})
	var nv := {}
	if not ex.is_empty() and str(RUMOR_FATO.get(ex, ex)) != str(cur.fato) and frases.has(ex) and (about.size() >= 2 or ex == "heroismo") and rng.randf() < 0.6:
		var txt := _fill(str(frases[ex]), {"a": nome(str(about[0])), "b": nome(str(about[1])) if about.size() > 1 else ""})
		nv = {"texto": txt, "sobre": about.duplicate(), "fato": str(RUMOR_FATO.get(ex, ex)), "como": "exagero"}
	else:
		# Troca de autor: a história passa a ser sobre outra pessoa da região de onde ela saiu.
		var pool: Array = []
		for x in _by_region.get(str(r.get("origem", rid)), []):
			if not str(x) in about and can_fight(str(x)):
				pool.append(str(x))
		if pool.is_empty():
			return base
		pool.sort()
		var other := str(pool[rng.randi() % pool.size()])
		var na := about.duplicate()
		na[0] = other
		nv = {"texto": str(cur.texto).replace(nome(str(about[0])), nome(other)), "sobre": na, "fato": str(cur.fato), "como": "troca"}
	if str(nv.texto) == str(cur.texto):
		return base
	vs.append(nv)
	return vs.size() - 1


## `iid` ouve o rumor na versão `ver`. Sente e age por ESSA versão (VS-09): o que pensa de quem
## ela aponta muda; se a versão diz que alguém matou um parente ou alguém que ela ama, a mágoa é
## quase a de ter visto — mesmo que seja mentira. A memória guarda a fonte: "ouviu".
func hear(iid: String, r: Dictionary, ver: int = 0) -> void:
	if (r.conhecem as Dictionary).has(iid):
		return
	var vs := _versions(r)
	ver = clampi(ver, 0, vs.size() - 1)
	r.conhecem[iid] = _dia
	if ver > 0:
		r.versao_de[iid] = ver
	var spec: Dictionary = cfg.get("rumores", {}).get(str(r.tipo), {})
	var about: Array = vs[ver].sobre
	var fato := str(vs[ver].fato)
	if about.is_empty():
		return
	var who := str(about[0])
	var target := str(about[1]) if about.size() > 1 else ""
	if fato.is_empty() or str(r.tipo) == "obito":
		return                           # notícia de uma morte sem culpado: ninguém passa a temer ou odiar o morto
	if who != iid and not iid in about:
		if spec.has("sobre_primeiro"):
			var delta: Dictionary = spec.sobre_primeiro
			var negative := false
			for k in delta:
				if (str(k) in ["ressentimento", "medo"] and float(delta[k]) > 0.0) or (not str(k) in ["ressentimento", "medo"] and float(delta[k]) < 0.0):
					negative = true
			# Família e quem ama não acreditam fácil no pior.
			if not (negative and (who in relatives(iid) or value(iid, who, "afeto") >= 60.0)):
				change(iid, who, delta)
		# Acreditar que mataram (ou traíram) alguém seu pesa quase como ter visto.
		if not target.is_empty() and target != iid and (target in relatives(iid) or value(iid, target, "afeto") >= 55.0):
			# Quem vê a pessoa viva na própria cidade não acredita que a mataram.
			var seen_alive := _alive_set.has(target) and str(_region_of.get(target, "")) == str(_region_of.get(iid, "")) and not str(_region_of.get(iid, "")).is_empty()
			if fato == "matou" and not who in relatives(iid) and not seen_alive:
				_apply_event("matar_parente", who, iid, 0.6)
				if rumor_false(r, ver) and not d.ultimos.has("crenca|" + str(r.id)):
					d.ultimos["crenca|" + str(r.id)] = _dia     # uma linha por rumor falso, não por pessoa que acreditou
					chron("crenca", line("crenca", {"a": nome(iid), "b": nome(who), "fato": "matou %s" % nome(target)}, iid + str(r.id)), [iid, who], str(_region_of.get(iid, "")), {"falso": true, "rumor": str(r.id)})
			elif fato == "traiu":
				_apply_event("trair", who, iid, 0.4)
	remember(iid, who, fato, target, "ouviu")


func _spread_rumors(n: int) -> void:
	var f := factor()
	var dc: Dictionary = cfg.get("distorcao", {})
	for r in d.rumores:
		var spec: Dictionary = cfg.get("rumores", {}).get(str(r.tipo), {})
		if _dia - int(r.dia) > int(spec.get("dias", 120)):
			continue
		_versions(r)
		var peso := float(spec.get("peso", 1.0))
		for who in r.conhecem:
			var rid := str(_region_of.get(who, ""))
			if not rid.is_empty():
				r.regioes[rid] = true
		for rid in (r.regioes as Dictionary).keys():
			var people: Array = _by_region.get(rid, [])
			var knowers: Array = []
			for p in people:
				if (r.conhecem as Dictionary).has(p):
					knowers.append(p)
			var k := knowers.size()
			if k >= people.size():
				continue                     # todo mundo aqui já sabe
			var base := clampf(0.05 * peso * (0.7 + 0.3 * f), 0.0, 0.5)
			var p_hear := 1.0 - pow(1.0 - base, float(maxi(1, k) * n))
			for p in people:
				if (r.conhecem as Dictionary).has(p):
					continue
				if rng.randf() < p_hear:
					# Ouve de alguém do lugar, na versão que essa pessoa conhece — e às vezes já torta.
					var ver := int(r.versao_regiao.get(rid, 0))
					if not knowers.is_empty():
						ver = int(r.versao_de.get(str(knowers[rng.randi() % knowers.size()]), ver))
					if rng.randf() < float(dc.get("chance_pessoa", 0.06)):
						ver = _distort(r, ver, str(rid))
					hear(str(p), r, ver)
		# Boato viaja com mercadores e viajantes para outra região, e pode chegar distorcido (VS-08).
		if s.regions().size() > 1 and rng.randf() < 1.0 - pow(1.0 - 0.035 * peso, float(n)):
			var others: Array = []
			for reg in s.regions():
				if not (r.regioes as Dictionary).has(str(reg.id)):
					others.append(str(reg.id))
			var from_list: Array = (r.regioes as Dictionary).keys()
			if not others.is_empty() and not from_list.is_empty():
				var to := str(others[rng.randi() % others.size()])
				var from := str(from_list[rng.randi() % from_list.size()])
				var ver2 := int(r.versao_regiao.get(from, 0))
				if rng.randf() < float(dc.get("chance_regiao", 0.35)):
					ver2 = _distort(r, ver2, from)
				r.regioes[to] = true
				r.versao_regiao[to] = ver2
				var there: Array = _by_region.get(to, [])
				if not there.is_empty():
					hear(str(there[rng.randi() % there.size()]), r, ver2)
				var vtxt := str(_versions(r)[ver2].texto)
				var torto := rumor_false(r, ver2)
				if torto or str(r.tipo) in ["morte", "poder", "artefato"] or rng.randf() < 0.12:
					chron("rumor", line("rumor_torto" if torto else "rumor_chegou", {"lugar": place_name(to), "texto": vtxt}, str(r.id) + to),
					(r.versoes[ver2].sobre as Array).duplicate(), to, {"rumor": str(r.id), "de": from, "distorcido": torto, "peso": 5 if torto else 4, "causa": str(r.get("mao", ""))} if r.has("mao") else {"rumor": str(r.id), "de": from, "distorcido": torto, "peso": 5 if torto else 4})


## No que `iid` acredita por ter ouvido dizer, e o que é verdade (VS-14, para o criador):
## [{acredita, verdade, falso, dia}].
func beliefs(iid: String) -> Array:
	var out := []
	for r in d.rumores:
		if not (r.conhecem as Dictionary).has(iid) or iid in r.get("sobre", []):
			continue
		_versions(r)
		var ver := int(r.versao_de.get(iid, 0))
		out.append({"acredita": str(r.versoes[clampi(ver, 0, r.versoes.size() - 1)].texto), "verdade": str(r.versoes[0].texto),
			"falso": rumor_false(r, ver), "dia": int(r.conhecem[iid]) if typeof(r.conhecem[iid]) != TYPE_BOOL else int(r.dia), "tipo": str(r.tipo)})
	out.reverse()
	return out


func secret(kind: String, about: Array, target: String, text: String, extra: Dictionary = {}) -> Dictionary:
	var sc := {"id": "seg_%d_%d" % [_dia, rng.randi() % 100000], "tipo": kind, "sobre": about, "alvo": target, "texto": text,
		"conhecem": {}, "dia": _dia, "revelado": false}
	sc.merge(extra, true)
	for w in about:
		sc.conhecem[str(w)] = true
	(d.segredos as Array).append(sc)
	while (d.segredos as Array).size() > SEGREDOS_MAX:
		(d.segredos as Array).pop_front()
	return sc


func secrets_of(iid: String) -> Array:
	return (d.segredos as Array).filter(func(x: Dictionary) -> bool: return iid in x.get("sobre", []) and not bool(x.get("revelado", false)))


## Alguém descobre um segredo: confiança cai, ressentimento sobe (e vira rumor se for grave).
func reveal(sc: Dictionary, to: String, kind: String = "segredo", spread: bool = true) -> void:
	if (sc.conhecem as Dictionary).has(to):
		return
	sc.conhecem[to] = _dia
	var about: Array = sc.get("sobre", [])
	if about.is_empty():
		return
	var who := str(about[0])
	var txt := line(kind, {"a": nome(to), "b": nome(who), "segredo": str(sc.texto)}, str(sc.id) + to)
	for x in about:
		_apply_event("segredo_revelado", to, str(x), 1.0 if to == str(sc.get("alvo", "")) or kind == "segredo_mestre" else 0.6)
		remember(to, str(x), "segredo", str(sc.get("alvo", "")))
	var affair := str(sc.tipo) == "traicao_amorosa" and to == str(sc.get("alvo", ""))
	if not affair:
		deed(to, "descobriu", {"b": nome(who)})
		chron("segredo", txt, [to, who], str(_region_of.get(to, "")), {"segredo": str(sc.id)})
	if spread and not affair:
		var r := rumor("segredo", txt, [who, to], str(_region_of.get(to, "")))
		r.conhecem[to] = true
	if str(sc.tipo) == "traicao_amorosa" and to == str(sc.get("alvo", "")):
		sc.revelado = true
		_betrayal_found(sc)
	elif str(sc.tipo) == "conspiracao" and to == str(sc.get("alvo", "")):
		sc.revelado = true


# ================================================================== a passagem do tempo

## Anda a vida social até `now` (dias inteiros desde a última vez). `live` = regiões de corpo
## inteiro agora. Devolve o que aconteceu (para avisos).
func advance(now_t: float, live: Dictionary = {}) -> Array:
	_out = []
	if not d.has("desde"):
		d.desde = now_t
		return _out
	var days := int(floor((now_t - float(d.desde)) / DAY))
	if days <= 0:
		return _out
	_live = live
	_buf = []
	rng.seed = absi(hash("%s|%d" % [seed_str, int(float(d.desde) / DAY)]))
	var t0 := float(d.desde)
	var done := 0
	var step := 1 if days <= 400 else MAX_DIAS_POR_PASSO
	while done < days:
		var n := mini(step, days - done)
		_t = t0 + float(done) * DAY
		_dia = s.day() - (floori(now_t / DAY) - floori(_t / DAY))
		_step(n)
		done += n
	d.desde = t0 + float(days) * DAY
	_flush()
	return _out


## Entradas novas da crônica, na ordem dos dias (empate: a ordem em que aconteceram).
func _flush() -> void:
	if _buf.is_empty():
		return
	var chron_list: Array = s.state.data.cronologia
	var idx := []
	for i in _buf.size():
		idx.append([int(_buf[i].dia), i])
	idx.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0] or (x[0] == y[0] and x[1] < y[1]))
	for p in idx:
		chron_list.append(_buf[int(p[1])])
	_buf = []


func _refresh() -> void:
	_def_rules_ok = false
	_place_cache = {}
	_alive = []
	_alive_set = {}
	_region_of = {}
	_by_region = {}
	_phys = {}
	_str = {}
	_held = {}
	var me := s.player_iid()
	for uid in s.items():
		var holder := str(s.items()[uid].get("portador_inst", ""))
		if not holder.is_empty():
			if not _held.has(holder):
				_held[holder] = []
			(_held[holder] as Array).append(str(uid))
	for iid in s.instances():
		var rec: Dictionary = s.instances()[iid]
		if str(rec.get("estado", "ativo")) == "morto" or bool(rec.get("bicho", false)):
			continue                     # bichos (monstro domado, titã) não têm vida social de gente
		var k := str(iid)
		_alive.append(k)
		_alive_set[k] = true
		_meet(k)
		var rid := str(rec.get("regiao", ""))
		_region_of[k] = rid
		if not rid.is_empty():
			if not _by_region.has(rid):
				_by_region[rid] = []
			(_by_region[rid] as Array).append(k)
		_phys[k] = k != me and not rid.is_empty() and not _live.has(rid) and not rec.has("viagem")
	_mark_full()


func _step(n: int) -> void:
	_refresh()
	for iid in _alive:
		d.idade[iid] = float(d.idade.get(iid, 25.0)) + float(n) / 365.0
	_fast = true
	_tr_cache = {}
	_kin_cache = {}
	_live_together(n)
	_spread_rumors(n)
	_fast = false
	items.step(n)
	_pursuits()
	_due_echoes()
	talk.step(n)
	var order := _alive.duplicate()
	order.sort()
	for iid in order:
		if _alive_set.has(iid) and iid != s.player_iid() and _full.has(iid):
			_desires(str(iid), n)
	_due_conspiracies()
	narrator.step(n)
	plans.step(n)
	groups.step(n)
	monsters.step(n)
	titans.step(n)
	crafts.step(n)
	rise.step(n)
	family.step(n)
	if (_dia % 7) < n or n >= 7:
		_decay(7)


# ------------------------------------------------------------------ conviver

var _full: Dictionary = {}            # quem tem vida social completa (limite por região)


## Limite de gente com vida social completa por região (regra do universo; padrão 200). Passou
## disso, ficam os seus personagens, os notáveis e quem já tem laços; o resto vive como multidão
## (ainda pode ser procurado pelos outros, mas não toma iniciativa).
func _mark_full() -> void:
	_full = {}
	var cap := maxi(2, int(rule("vida_social_max")))
	for iid in _alive:
		if str(_region_of.get(iid, "")).is_empty():
			_full[iid] = true
	for rid in _by_region:
		var people: Array = _by_region[rid]
		if people.size() <= cap:
			for p in people:
				_full[p] = true
			continue
		var rows := []
		for p in people:
			var rec: Dictionary = s.instances()[p]
			var w := (1000 if s.instance_origin(str(p)) == "autoral" else 0) + (500 if bool(rec.get("importante", false)) else 0) \
				+ (200 if d.juras.has(p) or not talk.leader_of(str(p)).is_empty() or d.seguidores.has(p) else 0) + mini(150, (d.sent.get(p, {}) as Dictionary).size() * 3)
			rows.append([w, str(p)])
		rows.sort_custom(func(x: Array, y: Array) -> bool: return int(x[0]) > int(y[0]) if int(x[0]) != int(y[0]) else str(x[1]) < str(y[1]))
		for i in cap:
			_full[rows[i][1]] = true


func full_social(iid: String) -> bool:
	return _full.has(iid)


func _live_together(n: int) -> void:
	for rid in _by_region:
		var people: Array = _by_region[rid]
		if people.size() < 2:
			continue
		for a in people:
			if str(a) == s.player_iid() or not _full.has(a):
				continue
			var ta := traits(str(a))
			var meets := 2 if n == 1 else 3
			for m in meets:
				var b := _pick_company(str(a), people)
				if b.is_empty():
					continue
				_meet_once(str(a), b, ta, float(n) / float(meets) * 2.0 if n > 1 else 1.0)


## Com quem passar o tempo: um punhado ao acaso, e entre eles quem já importa (afeto, atração,
## mágoa, família) — aproximar-se de quem se gosta é isto.
func _pick_company(a: String, people: Array) -> String:
	var best := ""
	var bw := -1.0
	for i in mini(5, people.size()):
		var b := str(people[rng.randi() % people.size()])
		if b == a or b == s.player_iid():
			continue
		var v := feel(a, b)
		var w := 1.0 + float(v[AF]) / 25.0 + float(v[AT]) / 18.0 + float(v[RE]) / 45.0
		if b in relatives(a):
			w += 2.5
		if bond(a, b) in ["namoro", "casal"]:
			w += 3.0
		w *= rng.randf_range(0.5, 1.5)
		if w > bw:
			bw = w
			best = b
	return best


func _meet_once(a: String, b: String, ta: Dictionary, m0: float) -> void:
	# O ritmo do drama também acelera (ou freia) o quanto cada encontro mexe com as pessoas.
	var m := m0 * pow(factor(), 0.6)
	var c := compat(a, b)
	var v := _vec(a, b)
	var live_w := event_mult("conviver")       # "morar na mesma cidade" (VS-02), ajustável por universo
	var dv := {"afeto": 0.8 * (0.35 + c) * float(ta.soc) * rng.randf_range(0.5, 1.5) * m * live_w, "confianca": 0.35 * m * live_w}
	var rc := romance_compat(a, b)
	if romance_ok(a, b) and rc > 0.5 and romance_rate() > 0.0:
		dv.atracao = 1.7 * (rc - 0.5) / 0.5 * rng.randf_range(0.4, 1.6) * m * romance_rate()
	# Quem é muito mais forte e esquentado mete medo em quem convive com ele.
	if strength(b) > strength(a) * 1.8 and float(traits(b).agr) >= 0.6 and rng.randf() < 0.2 * m:
		dv.medo = 1.5
	# Atrito: quem não combina e é esquentado acumula mágoa.
	if c < 0.3 and rng.randf() < 0.22 * m:
		dv.ressentimento = 4.0 * (0.5 + float(ta.agr)) * (0.3 - c) / 0.3 + 1.0
		dv.afeto = -1.5
	# Inveja: quem é ambicioso não suporta ver alguém parecido mais admirado ou mais forte.
	if float(ta.amb) >= 0.6 and c < 0.5 and rng.randf() < 0.15 * m and (strength(b) > strength(a) * 1.1 or not partner(b).is_empty()):
		dv.ressentimento = float(dv.get("ressentimento", 0.0)) + 2.0 * float(ta.amb)
	# Quem treina para ser o melhor mede forças com quem treina perto.
	var tb := traits(b)
	if bool(ta.forte) and bool(tb.forte):
		var sa := strength(a)
		var sb := strength(b)
		var close := absf(sa - sb) / maxf(1.0, maxf(sa, sb)) < 0.35
		dv.admiracao = 0.6 * m if sb >= sa * 0.9 else 0.1
		if close and rng.randf() < 0.3 * m:
			dv.ressentimento = float(dv.get("ressentimento", 0.0)) + 1.2 * (0.6 + float(ta.agr))
		if rng.randf() < 0.15 * m:
			_apply_event("treinar_junto", a, b, 0.5)
	elif strength(b) > strength(a) * 1.4:
		dv.admiracao = 0.4 * m
	change(a, b, dv)
	_check_rivalry(a, b, "")
	if float(v[AT]) >= 40.0 and value(b, a, "atracao") >= 40.0 and rng.randf() < 0.1:
		remember(a, b, "flerte", "")


## Pode entrar numa luta fora da tela (duelo, vingança, emboscada, disputa).
func can_fight(iid: String) -> bool:
	return age(iid) >= IDADE_LUTA


## Romance travado para esta pessoa (você decide, por personagem): ninguém a corteja nem ela corteja.
func romance_locked(iid: String) -> bool:
	return bool(s.instances().get(iid, {}).get("sem_romance", false))


func set_romance_locked(iid: String, on: bool) -> void:
	if not s.instances().has(iid):
		return
	if on:
		s.instances()[iid].sem_romance = true
	else:
		(s.instances()[iid] as Dictionary).erase("sem_romance")


func romance_ok(a: String, b: String) -> bool:
	if a == b or not adult(a) or not adult(b) or blood(a, b) or romance_locked(a) or romance_locked(b):
		return false
	return absf(age(a) - age(b)) <= 18.0


func _decay(n: int) -> void:
	for a in d.sent:
		var row: Dictionary = d.sent[a]
		var sworn := str(d.juras.get(a, {}).get("alvo", ""))
		var pac := float(traits(str(a)).pac) if _alive_set.has(a) else 0.5
		for b in row.keys():
			var v: Array = row[b]
			while v.size() < KEYS.size():
				v.append(0.0)
			var fg: Dictionary = cfg.get("esquecer", {})
			v[AT] = maxf(0.0, float(v[AT]) - float(fg.get("atracao", 0.03)) * n)
			v[AF] = maxf(0.0, float(v[AF]) - float(fg.get("afeto", 0.012)) * n)
			v[ME] = maxf(0.0, float(v[ME]) - float(fg.get("medo", 0.04)) * n)
			# O tempo apaga devagar — menos o ressentimento grave (VS-02) e o de quem jurou.
			if str(b) != sworn and float(v[RE]) < float(fg.get("ressentimento_grave", 70)):
				v[RE] = maxf(0.0, float(v[RE]) - float(fg.get("ressentimento", 0.05)) * (0.4 + pac) * n)
			if float(v[AF]) < 0.5 and float(v[AT]) < 0.5 and float(v[RE]) < 0.5 and float(v[AD]) < 0.5 and float(v[ME]) < 0.5 and absf(float(v[CO]) - 30.0) < 1.0:
				row.erase(b)


func _check_rivalry(a: String, b: String, motivo: String) -> void:
	if bond(a, b) in ["rivais", "namoro", "casal"] or not _alive_set.has(a) or not _alive_set.has(b) or not can_fight(a) or not can_fight(b):
		return
	if value(a, b, "ressentimento") >= 42.0 and value(b, a, "ressentimento") >= 30.0:
		_set_bond(a, b, "rivais")
		var why := motivo
		if why.is_empty():
			why = _rivalry_reason(a, b)
		chron("rivalidade", line("rivalidade", {"a": nome(a), "b": nome(b), "motivo": why, "lugar": place_name(str(_region_of.get(a, "")))}, a + b), [a, b], str(_region_of.get(a, "")))
		deed(a, "rival", {"b": nome(b)})
		deed(b, "rival", {"b": nome(a)})
		remember(a, b, "rival", "")
		remember(b, a, "rival", "")


func _rivalry_reason(a: String, b: String) -> String:
	var mem: Array = memories(a)
	for i in range(mem.size() - 1, -1, -1):
		var x: Array = mem[i]
		if str(x[1]) == b or str(x[3]) == b:
			match str(x[2]):
				"duelo_perdeu": return " depois de perder um duelo para %s" % nome(b)
				"ciume": return " por ciúme"
				"traiu": return " depois de uma traição"
	if bool(traits(a).forte) and bool(traits(b).forte):
		return " — os dois querem ser o melhor de %s" % place_name(str(_region_of.get(a, "")))
	return " (nunca se deram bem)"


# ------------------------------------------------------------------ desejos

## Uma vez por dia, com uma chance que depende do ritmo do drama, cada um age por um desejo social:
## o de maior utilidade entre os que cabem (iguais às outras escolhas da vida: por utilidade).
func _desires(a: String, n: int) -> void:
	var p := 1.0 - pow(1.0 - clampf(0.06 * factor(), 0.0, 0.9), float(n))
	if rng.randf() >= p:
		return
	var best := _best_desire(a)
	if best.is_empty() or float(best.u) < 0.35:
		return
	act(a, best)


## Desejos possíveis agora, com utilidade (o painel e os testes também leem isto).
func desires(a: String) -> Array:
	var out := []
	var ta := traits(a)
	var me := s.player_iid()
	var row: Dictionary = d.sent.get(a, {})
	var mine := partner(a)
	var sworn := str(d.juras.get(a, {}).get("alvo", ""))
	for bb in row:
		var b := str(bb)
		if not _alive_set.has(b) or b == a:
			continue
		var v: Array = row[b]
		if b != me:
			if romance_ok(a, b) and romance_rate() > 0.0 and float(v[AT]) >= 50.0 and float(v[AF]) >= 25.0 and b != mine:
				var u := float(v[AT]) / 100.0 + 0.15
				if not mine.is_empty():
					u = 0.6 if float(v[AT]) >= 82.0 and value(a, mine, "afeto") < 35.0 else 0.0
				if not partner(b).is_empty():
					u -= 0.25
				out.append({"tipo": "cortejar", "alvo": b, "u": u})
			if bond(a, b) == "namoro" and romance_ok(a, b) and romance_rate() > 0.0 and _dia - bond_since(a, b) >= 45 and float(v[AF]) >= 60.0 and value(b, a, "afeto") >= 55.0:
				out.append({"tipo": "casar", "alvo": b, "u": 0.95})
			if bond(a, b) in ["namoro", "casal"] and (float(v[AF]) < 18.0 or float(v[RE]) >= 55.0):
				out.append({"tipo": "terminar", "alvo": b, "u": 0.7})
			# Namoro (ainda não é casamento) acaba mais fácil: quando esfria, quando há mágoa, ou quando os dois não combinam.
			elif bond(a, b) == "namoro" and _dia - bond_since(a, b) >= 30 and (float(v[AF]) < 32.0 or float(v[RE]) >= 30.0 or (compat(a, b) < 0.45 and float(v[AF]) < 80.0)):
				out.append({"tipo": "terminar", "alvo": b, "u": 0.6})
			if float(v[RE]) >= 50.0 and float(ta.amb) >= 0.55:
				out.append({"tipo": "conspirar", "alvo": b, "u": 0.3 * float(ta.amb) + float(v[RE]) / 220.0})
			if value(b, a, "confianca") >= 55.0 and float(ta.amb) >= 0.6 and _gain(a, b) != "":
				out.append({"tipo": "trair", "alvo": b, "u": 0.75 * float(ta.amb) - float(v[AF]) / 160.0 - 0.3 * float(ta.dev)})
			if float(v[RE]) >= 35.0 and float(v[RE]) < 72.0 and float(v[AF]) >= 35.0 and float(ta.pac) >= 0.5 and b != sworn and _dia - int(d.ultimos.get("paz|" + pair(a, b), -999)) >= 150:
				out.append({"tipo": "reconciliar", "alvo": b, "u": 0.45 * float(ta.pac) + float(v[AF]) / 220.0 - float(v[RE]) / 200.0})
			if float(v[AF]) >= 60.0 and _threatened(b) and int(d.protecoes.get(b, {}).get("ate", -1)) < _dia:
				out.append({"tipo": "proteger", "alvo": b, "u": float(v[AF]) / 100.0 * (0.55 + float(ta.dev))})
			# Aproximar-se de quem já se gosta um pouco; recrutar quem confia e admira (VS-05).
			if float(v[AF]) >= 25.0 and float(v[AF]) < 60.0 and float(ta.soc) >= 0.6 and float(v[RE]) < 20.0:
				out.append({"tipo": "aproximar", "alvo": b, "u": 0.3 + float(ta.soc) * 0.15})
			if float(ta.amb) >= 0.6 and (d.juras.has(a) or bool(ta.forte)) and value(b, a, "confianca") >= 55.0 and value(b, a, "admiracao") >= 40.0 \
					and can_fight(b) and talk.leader_of(b).is_empty() and talk.leader_of(a) != b and talk.followers(a).size() < 3:
				out.append({"tipo": "recrutar", "alvo": b, "u": 0.4 + 0.2 * float(ta.amb)})
		if (float(v[RE]) >= 70.0 and not gave_up(a, b)) or b == sworn:
			out.append({"tipo": "vingar", "alvo": b, "u": float(v[RE]) / 100.0 + 0.3 * float(ta.agr) + (0.3 if b == sworn else 0.0) - 0.3 * float(ta.medo) - (float(v[ME]) / 250.0 if v.size() > ME else 0.0)})
	return out


func _best_desire(a: String) -> Dictionary:
	var best := {}
	for o in desires(a):
		var u := float(o.u) * rng.randf_range(0.85, 1.15)
		if best.is_empty() or u > float(best.u):
			best = o.duplicate()
			best.u = u
	return best


func _threatened(b: String) -> bool:
	for a in d.juras:
		if str(d.juras[a].get("alvo", "")) == b and _alive_set.has(str(a)):
			return true
	return false


## O que A ganharia traindo B (vazio = nada).
func _gain(a: String, b: String) -> String:
	for uid in _held.get(b, []):
		if notable_item(s.items().get(uid, {})) and str(_region_of.get(a, "")) == str(_region_of.get(b, "")):
			return "item:" + str(uid)
	for sc in secrets_of(b):
		if (sc.conhecem as Dictionary).has(a):
			return "segredo:" + str(sc.id)
	return ""


## Age por um desejo (também chamado pelo narrador e pelas suas conversas).
func act(a: String, o: Dictionary) -> void:
	var b := str(o.get("alvo", ""))
	var rid := str(_region_of.get(a, ""))
	var lugar := place_name(rid)
	match str(o.tipo):
		"cortejar":
			_court(a, b, rid)
		"casar":
			if not romance_ok(a, b) or romance_rate() <= 0.0:
				return
			_set_bond(a, b, "casal")
			fam(a).conjuge = b
			fam(b).conjuge = a
			_apply_event("casamento", a, b)
			chron("casamento", line("casamento", {"a": nome(a), "b": nome(b), "lugar": lugar}, a + b), [a, b], rid)
			deed(a, "casou", {"b": nome(b)})
			deed(b, "casou", {"b": nome(a)})
			rumor("romance", "%s e %s se casaram" % [nome(a), nome(b)], [a, b], rid)
		"terminar":
			_set_bond(a, b, "")
			if str(fam(a).conjuge) == b:
				fam(a).conjuge = ""
				fam(b).conjuge = ""
			change(b, a, {"afeto": -15.0, "ressentimento": 18.0})
			chron("termino", line("termino", {"a": nome(a), "b": nome(b), "lugar": lugar}, a + b + str(_dia)), [a, b], rid)
			remember(b, a, "terminou", "")
		"vingar":
			_avenge(a, b)
		"conspirar":
			_conspire(a, b)
		"trair":
			_betray(a, b)
		"reconciliar":
			d.ultimos["paz|" + pair(a, b)] = _dia
			var ok := rng.randf() < 0.1 + 0.45 * float(traits(b).pac) + value(b, a, "afeto") / 220.0 - value(b, a, "ressentimento") / 160.0
			remember(a, b, "pediu_paz", "")
			if ok:
				_apply_event("reconciliar", a, b)
				if bond(a, b) == "rivais":
					_set_bond(a, b, "")
				if str(d.juras.get(a, {}).get("alvo", "")) == b:
					d.juras.erase(a)
				if str(d.juras.get(b, {}).get("alvo", "")) == a:
					d.juras.erase(b)
				chron("reconciliacao", line("reconciliacao", {"a": nome(a), "b": nome(b), "lugar": lugar}, a + b + str(_dia)), [a, b], rid)
				deed(a, "reconciliou", {"b": nome(b)})
				deed(b, "reconciliou", {"b": nome(a)})
		"aproximar":
			change(a, b, {"afeto": 2.5, "confianca": 1.0})
			change(b, a, {"afeto": 1.5, "confianca": 1.0})
			d.ultimos["aproximou|" + a] = _dia
			# Às vezes leva um presente (o mesmo acontecimento "dar um presente" da conversa).
			if rng.randf() < 0.3 and _dia - int(d.ultimos.get("presente|" + a + "|" + b, -999)) >= 30:
				d.ultimos["presente|" + a + "|" + b] = _dia
				_apply_event("presente", a, b)
				remember(b, a, "presenteou", "")
				if rng.randf() < 0.12:           # só de vez em quando vira notícia
					chron("presente", line("presente", {"a": nome(a), "b": nome(b), "lugar": lugar}, a + b + str(_dia)), [a, b], rid)
		"recrutar":
			var sworn_to := str(d.juras.get(a, {}).get("alvo", ""))
			talk.recruit(a, b, (" contra %s" % nome(sworn_to)) if not sworn_to.is_empty() else "")
		"proteger":
			# Proteger é prometer (VS-13): fica registrado, e largar o protegido conta como promessa quebrada.
			if talk.open_promise(a, b, "proteger").is_empty():
				talk.promise(a, b, "proteger", "", "", 90, true)
			d.protecoes[b] = {"por": a, "ate": _dia + 90}
			_apply_event("proteger", a, b)
			var enemy := ""
			for x in d.juras:
				if str(d.juras[x].get("alvo", "")) == b:
					enemy = str(x)
			if not d.ultimos.has("prot|" + a + "|" + b):
				d.ultimos["prot|" + a + "|" + b] = _dia
				chron("protecao", line("protecao", {"a": nome(a), "b": nome(b), "motivo": (" — %s jurou se vingar de %s" % [nome(enemy), nome(b)]) if not enemy.is_empty() else ""}, a + b), [a, b], rid)


func _court(a: String, b: String, rid: String) -> void:
	if not romance_ok(a, b) or romance_rate() <= 0.0:
		return
	var lugar := place_name(rid)
	var other := partner(b)
	var mine := partner(a)
	var chance := clampf((value(b, a, "atracao") + value(b, a, "afeto")) / 130.0 + compat(a, b) * 0.25 - (0.35 if not other.is_empty() else 0.0) - value(b, a, "ressentimento") / 120.0, 0.03, 0.95)
	remember(a, b, "cortejou", "")
	remember(b, a, "foi_cortejado", "")
	if rng.randf() < chance:
		if other.is_empty() and mine.is_empty():
			_set_bond(a, b, "namoro")
			_apply_event("namoro", a, b)
			chron("romance", line("romance", {"a": nome(a), "b": nome(b), "lugar": lugar}, a + b), [a, b], rid)
			deed(a, "amou", {"b": nome(b)})
			deed(b, "amou", {"b": nome(a)})
			rumor("romance", "%s e %s estão namorando" % [nome(a), nome(b)], [a, b], rid)
		else:
			# Às escondidas: quem tem par trai; vira segredo (e um dia alguém descobre).
			var cheater := b if not other.is_empty() else a
			var lover := a if cheater == b else b
			var betrayed := other if cheater == b else mine
			_apply_event("namoro", a, b, 0.6)
			remember(cheater, lover, "caso", betrayed)
			for old in d.segredos:
				if str(old.tipo) == "traicao_amorosa" and not bool(old.revelado) and str(old.get("traidor", "")) == cheater and str(old.get("amante", "")) == lover:
					return
			secret("traicao_amorosa", [cheater, lover], betrayed,
				_fill(str(cfg.get("segredos", {}).get("traicao_amorosa", "")), {"c": nome(lover)}), {"traidor": cheater, "amante": lover})
	else:
		_apply_event("recusa", a, b)
		deed(a, "recusado", {"b": nome(b)})
		if rng.randf() < 0.35:
			chron("recusa", line("recusa", {"a": nome(a), "b": nome(b), "lugar": lugar}, a + b + str(_dia)), [a, b], rid)
		# Quem foi recusado e é orgulhoso guarda mágoa de quem ficou com o par.
		if not other.is_empty() and other != a:
			change(a, other, {"ressentimento": 12.0})
			_check_rivalry(a, other, " por causa de %s" % nome(b))


func _betrayal_found(sc: Dictionary) -> void:
	var cheater := str(sc.get("traidor", ""))
	var lover := str(sc.get("amante", ""))
	var betrayed := str(sc.get("alvo", ""))
	if cheater.is_empty() or betrayed.is_empty():
		return
	_apply_event("trair", cheater, betrayed)
	change(betrayed, lover, {"ressentimento": 40.0})
	var rid := str(_region_of.get(betrayed, ""))
	chron("traicao", line("traicao_amorosa", {"a": nome(cheater), "b": nome(betrayed), "c": nome(lover), "lugar": place_name(rid)}, str(sc.id)), [cheater, betrayed, lover], rid)
	deed(cheater, "traiu", {"b": nome(betrayed)})
	deed(betrayed, "traido", {"b": nome(cheater)})
	if bond(cheater, betrayed) in ["namoro", "casal"] and rng.randf() < 0.7:
		_set_bond(cheater, betrayed, "")
		if str(fam(cheater).conjuge) == betrayed:
			fam(cheater).conjuge = ""
			fam(betrayed).conjuge = ""
	rumor("traicao", "%s traiu %s com %s" % [nome(cheater), nome(betrayed), nome(lover)], [cheater, betrayed], rid)
	_check_rivalry(betrayed, lover, " por causa de %s" % nome(cheater))


# ------------------------------------------------------------------ vingança, duelos e mortes

## Desiste de uma vingança: a jura acaba, a mágoa esfria até deixar de ser grave, e por 3 anos a
## pessoa não jura de novo contra o mesmo alvo (senão as vinganças de um lugar nunca acabam).
func give_up(a: String, b: String) -> void:
	d.juras.erase(a)
	remember(a, b, "desistiu", "")
	d.ultimos["desistiu|" + a + "|" + b] = _dia
	var re := value(a, b, "ressentimento")
	if re > 60.0:
		_vec(a, b)[RE] = 60.0


func gave_up(a: String, b: String) -> bool:
	return _dia - int(d.ultimos.get("desistiu|" + a + "|" + b, -99999)) < 1095


func _avenge(a: String, b: String) -> void:
	if not can_fight(a) or not can_fight(b):
		return
	if gave_up(a, b) and str(d.juras.get(a, {}).get("alvo", "")) != b:
		return
	var jura: Dictionary = d.juras.get(a, {})
	if str(jura.get("alvo", "")) != b:
		# Ninguém vive de jurar: entre uma jura e outra passam anos — a não ser que tenham matado alguém seu.
		var killed_mine := memories(a).any(func(m: Array) -> bool: return str(m[1]) == b and memory_fact(m) == "matou")
		if not killed_mine and _dia - int(d.ultimos.get("jurou|" + a, -99999)) < int(cfg.get("vinganca", {}).get("entre_juras_dias", 730)):
			return
		d.ultimos["jurou|" + a] = _dia
		var why := _grudge_reason(a, b)
		d.juras[a] = {"alvo": b, "dia": _dia, "motivo": why, "origem": "rivalidade" if bond(a, b) == "rivais" else "", "ultima": _dia - 100}
		chron("jura", line("jura", {"a": nome(a), "b": nome(b), "motivo": why}, a + b + str(_dia)), [a, b], str(_region_of.get(a, "")))
		deed(a, "jurou", {"b": nome(b)})
		remember(a, b, "jurou", "")
		rumor("vinganca", "%s jurou vingança contra %s" % [nome(a), nome(b)], [a, b], str(_region_of.get(a, "")))
		return
	if _dia - int(jura.get("ultima", -999)) < int(cfg.get("vinganca", {}).get("entre_tentativas_dias", 120)):
		return
	if int(jura.get("tentativas", 0)) >= 3:
		give_up(a, b)                    # três tentativas: desiste (a mágoa fica, mas deixa de ser jura)
		return
	var ra := str(_region_of.get(a, ""))
	var rb := str(_region_of.get(b, ""))
	if ra == rb and bool(_phys.get(a, false)) and bool(_phys.get(b, false)):
		jura.ultima = _dia
		jura.tentativas = int(jura.get("tentativas", 0)) + 1
		_confront(a, b, "vinganca", str(jura.get("origem", "")), str(jura.get("motivo", "")))
	elif bool(_phys.get(a, false)) and not rb.is_empty() and not d.perseguicoes.has(a):
		_pursue(a, b, rb, "vinganca", str(jura.get("motivo", "")))


func _grudge_reason(a: String, b: String) -> String:
	var mem: Array = memories(a)
	for i in range(mem.size() - 1, -1, -1):
		var x: Array = mem[i]
		if str(x[1]) == b:
			match str(x[2]):
				"matou": return " pela morte de %s" % nome(str(x[3]))
				"traiu": return " pela traição"
				"duelo_perdeu", "humilhou": return " depois de ser humilhado em duelo"
				"segredo": return " pelo que descobriu"
				"terminou": return " pelo fim do namoro"
		if str(x[2]) == "caso" and str(x[3]) == a:
			return " pela traição"
	if bond(a, b) == "rivais":
		return " depois de tanta rivalidade"
	return ""


## Ir atrás de alguém em outra região (a viagem anda nos dias do drama; chega e enfrenta).
func _pursue(a: String, b: String, rid: String, kind: String, motivo: String, item: String = "") -> void:
	var from := str(_region_of.get(a, ""))
	var days := _travel_days(from, rid)
	d.perseguicoes[a] = {"alvo": b, "item": item, "para": rid, "de": from, "chega": _dia + days, "tipo": kind, "motivo": motivo}
	var vars := {"a": nome(a), "b": nome(b) if not b.is_empty() else str(s.items().get(item, {}).get("def", {}).get("nome", "?")),
		"de": place_name(from), "lugar": place_name(rid), "motivo": motivo}
	chron("perseguicao", line("perseguicao", vars, a + rid + str(_dia)), [a, b] if not b.is_empty() else [a], from)


func _travel_days(a: String, b: String) -> int:
	if s.planet != null:
		var pa := s.region_planet(a)
		var pb := s.region_planet(b)
		if pa.has("dir") and pb.has("dir"):
			var km := PlanetMath.angle(PlanetMath.of(pa.dir), PlanetMath.of(pb.dir)) * s.planet.planet.spec.radius() / 1000.0
			return clampi(int(ceil(km / 40.0)), 1, 60)
	return 2


func _pursuits() -> void:
	for a in d.perseguicoes.keys():
		var p: Dictionary = d.perseguicoes[a]
		if not _alive_set.has(str(a)):
			d.perseguicoes.erase(a)
			continue
		if _dia < int(p.chega) or not bool(_phys.get(str(a), false)):
			continue
		d.perseguicoes.erase(a)
		var to := str(p.para)
		if s.region(to).is_empty():
			continue
		_relocate(str(a), to, str(p.de))
		if str(p.tipo) == "item":
			items.arrived(str(a), p)
			continue
		if str(p.tipo) == "poder":
			plans.arrived(str(a), p)
			continue
		var b := str(p.get("alvo", ""))
		if str(p.tipo) == "vinganca" and _alive_set.has(b) and str(_region_of.get(b, "")) == to and bool(_phys.get(b, false)):
			var jura: Dictionary = d.juras.get(a, {})
			jura.ultima = _dia
			jura.tentativas = int(jura.get("tentativas", 0)) + 1
			_confront(str(a), b, "vinganca", str(jura.get("origem", "")), str(p.get("motivo", "")))


## Muda alguém de região nos dados (fora da tela): chega ao centro do lugar.
func _relocate(iid: String, rid: String, from: String) -> void:
	var rec: Dictionary = s.instances().get(iid, {})
	if rec.is_empty():
		return
	rec.regiao = rid
	rec.pos = [rng.randf_range(-8.0, 8.0), 0.0, rng.randf_range(-8.0, 8.0)]
	rec.erase("mundo")
	for uid in _held.get(iid, []):
		s.items()[uid].regiao = rid
	if _by_region.has(from):
		(_by_region[from] as Array).erase(iid)
	if not _by_region.has(rid):
		_by_region[rid] = []
	(_by_region[rid] as Array).append(iid)
	_region_of[iid] = rid
	monsters.follow_owner(iid, rid)             # o bicho domado vai junto com o dono (também o de NPC)


## Enfrentamento fora da tela: força de cada lado com uma margem de acaso; quem protege entra.
## kind: "vinganca" | "duelo". Pode matar só na vingança e se as regras deixarem.
func _confront(a: String, b: String, kind: String, origem: String = "", motivo: String = "") -> Dictionary:
	if not can_fight(a) or not can_fight(b):
		return {"vencedor": "", "perdedor": "", "morte": false, "salvo_por": ""}
	var rid := str(_region_of.get(a, ""))
	var lugar := place_name(rid)
	var guard := ""
	var pr: Dictionary = d.protecoes.get(b, {})
	if kind == "vinganca" and not pr.is_empty() and int(pr.get("ate", 0)) >= _dia:
		var g := str(pr.get("por", ""))
		if g != a and _alive_set.has(g) and str(_region_of.get(g, "")) == rid and bool(_phys.get(g, false)) and can_fight(g):
			guard = g
	# Quem tem gente ao lado luta com ela (VS-12): os seguidores que estão no lugar somam força.
	var sa := (strength(a) + talk.backing(a, rid)) * rng.randf_range(0.7, 1.3)
	var sb := (strength(b) + talk.backing(b, rid) + (strength(guard) * 0.8 if not guard.is_empty() else 0.0)) * rng.randf_range(0.7, 1.3)
	var a_wins := sa > sb
	var res := {"vencedor": a if a_wins else b, "perdedor": b if a_wins else a, "morte": false, "salvo_por": ""}
	var resultado := ""
	if a_wins:
		var hate := value(a, b, "ressentimento")
		var vc: Dictionary = cfg.get("vinganca", {})
		var p_kill := (float(vc.get("matar_base", 0.1)) + float(vc.get("matar_agressivo", 0.15)) * float(traits(a).agr)) if kind == "vinganca" and bool(rule("mortes")) and hate >= 85.0 else 0.0
		if not guard.is_empty():
			p_kill *= 0.3
		if rng.randf() < p_kill:
			res.morte = true
			resultado = pick_text("resultados", "matou", a + b, {"b": nome(b)})
		else:
			resultado = pick_text("resultados", "venceu", a + b + str(_dia))
			_apply_event("humilhar" if kind == "vinganca" else "perder_duelo", b, a)
			if kind == "vinganca":
				change(b, a, {"medo": 15.0})     # quem apanhou de uma vingança pensa duas vezes antes de revidar
			remember(b, a, "humilhou" if kind == "vinganca" else "duelo_perdeu", "")
		if kind == "vinganca":
			change(a, b, {"ressentimento": -45.0})
			d.juras.erase(a)
			deed(a, "vingou", {"b": nome(b)})
		else:
			deed(a, "venceu", {"b": nome(b)})
		if not res.morte:
			deed(b, "perdeu_duelo", {"b": nome(a)})
	else:
		if not guard.is_empty():
			res.salvo_por = guard
			resultado = pick_text("resultados", "salvo", a + b + guard, {"b": nome(b), "c": nome(guard)})
			_apply_event("salvar", guard, b)
			change(a, guard, {"ressentimento": 25.0})
			deed(guard, "salvou", {"b": nome(b)})
			deed(b, "salvo", {"b": nome(guard)})
			rumor("heroismo", "%s salvou %s de %s" % [nome(guard), nome(b), nome(a)], [guard, b], rid)
		else:
			resultado = pick_text("resultados", "perdeu", a + b + str(_dia))
		_apply_event("perder_duelo", a, b)
		remember(a, b, "duelo_perdeu", "")
		deed(a, "perdeu_duelo", {"b": nome(b)})
		deed(b, "venceu", {"b": nome(a)})
	var key := a + b + str(_dia)
	if kind == "vinganca":
		var kind_line := "vinganca_rivalidade" if origem == "rivalidade" else "vinganca"
		chron("vinganca", line(kind_line, {"a": nome(a), "b": nome(b), "lugar": lugar, "resultado": resultado, "motivo": motivo}, key),
			[a, b] if guard.is_empty() else [a, b, guard], rid, {"origem": origem, "resultado": "morte" if res.morte else ("venceu" if a_wins else ("salvo" if not guard.is_empty() and not str(res.salvo_por).is_empty() else "perdeu")),
				"peso": 9 if not str(res.salvo_por).is_empty() else 8})
		rumor("vinganca", "%s foi atrás de %s para se vingar" % [nome(a), nome(b)], [a, b], rid)
	else:
		chron("duelo", line("duelo", {"a": nome(a), "b": nome(b), "lugar": lugar, "v": nome(str(res.vencedor)), "p": nome(str(res.perdedor))}, key), [a, b], rid)
		rumor("duelo", "%s venceu %s num duelo" % [nome(str(res.vencedor)), nome(str(res.perdedor))], [str(res.vencedor), str(res.perdedor)], rid)
		# Rival que perde de novo e já não aguenta: a rivalidade vira vingança.
		var l := str(res.perdedor)
		var wnr := str(res.vencedor)
		d.ultimos["derrotas|" + l + "|" + wnr] = int(d.ultimos.get("derrotas|" + l + "|" + wnr, 0)) + 1
		var losses := int(d.ultimos["derrotas|" + l + "|" + wnr])
		if bond(l, wnr) == "rivais" and not d.juras.has(l) and ((losses >= 2 and value(l, wnr, "ressentimento") >= 55.0) or value(l, wnr, "ressentimento") >= 70.0):
			_avenge(l, wnr)
	d.ultimos[pair(a, b) + "|luta"] = _dia
	if res.morte:
		kill(b, a, motivo)
	return res


## Morte: o corpo sai do lugar (fica a lembrança de onde foi), a família e quem amava juram
## vingança, os laços se desfazem e o que carregava fica com o herdeiro.
func kill(v: String, k: String, motivo: String = "", where: String = "", legacy: bool = true) -> void:
	var rec: Dictionary = s.instances().get(v, {})
	if rec.is_empty() or str(rec.get("estado", "")) == "morto":
		return
	var rid := where
	if rid.is_empty():
		rid = str(rec.get("regiao", ""))
	if rid.is_empty():
		rid = str(_region_of.get(v, ""))
	rec.estado = "morto"
	rec.morte = {"dia": _dia, "por": k, "regiao": rid, "motivo": motivo}
	rec.regiao_morte = rid
	rec.regiao = ""
	_alive_set.erase(v)
	_alive.erase(v)
	if _by_region.has(rid):
		(_by_region[rid] as Array).erase(v)
	if s.instances().has(k):
		chron("morte", line("morte", {"v": nome(v), "k": nome(k), "lugar": place_name(rid), "motivo": motivo}, v + k), [v, k], rid)
		deed(v, "morreu", {"b": nome(k)})
		deed(k, "matou", {"b": nome(v)})
		rumor("morte", "%s matou %s" % [nome(k), nome(v)], [k, v], rid)
	else:
		# Sem alguém do universo por trás (queda, bicho, gente de fora): morreu, e pronto.
		if motivo == "velhice":
			chron("morte", line("morte_velhice", {"v": nome(v), "lugar": place_name(rid), "idade": int(age(v))}, v + str(_dia)), [v], rid, {"velhice": true})
			deed(v, "morreu_velhice")
		else:
			chron("morte", line("morte_so", {"v": nome(v), "lugar": place_name(rid), "motivo": motivo}, v + str(_dia)), [v], rid)
			deed(v, "morreu", {"b": "ninguém que se saiba"})
		rumor("obito", "%s morreu em %s" % [nome(v), place_name(rid)], [v], rid)     # ninguém matou: não é rumor de assassinato
	# Jura contra quem morreu não tem mais alvo: acaba (a não ser a de quem o matou, que se cumpriu).
	for ja in d.juras.keys():
		if str(d.juras[ja].get("alvo", "")) == v:
			d.juras.erase(ja)
	for hk in d.get("herdado", {}):
		((d.herdado[hk] as Dictionary).get("rancores", []) as Array).erase(v)
	var mourners := relatives(v)
	for x in d.sent:
		if _alive_set.has(str(x)) and value(str(x), v, "afeto") >= 55.0 and not str(x) in mourners:
			mourners.append(str(x))
	# Os mais próximos sentem o golpe inteiro; os outros, metade (senão cada morte vira dez juras).
	mourners.sort_custom(func(x: Variant, y: Variant) -> bool:
		var cx := (1000.0 if str(x) in relatives(v) else 0.0) + value(str(x), v, "afeto")
		var cy := (1000.0 if str(y) in relatives(v) else 0.0) + value(str(y), v, "afeto")
		return cx > cy if cx != cy else str(x) < str(y))
	var full := int(cfg.get("vinganca", {}).get("luto_pleno", 2))
	var mi := 0
	for x in mourners:
		var w := str(x)
		if w == k or not _alive_set.has(w):
			continue
		mi += 1
		if s.instances().has(k):
			_apply_event("matar_parente", k, w, 1.0 if mi <= full else 0.5)
			remember(w, k, "matou", v)
			# Filho menor de quem foi morto: o rancor fica guardado para quando crescer (FG-02).
			if not can_fight(w) and w in fam(v).get("filhos", []):
				if not d.has("herdado"):
					d.herdado = {}
				if not d.herdado.has(w):
					d.herdado[w] = {"pais": (fam(w).get("pais", []) as Array).duplicate(), "rancores": []}
				if not k in d.herdado[w].get("rancores", []):
					(d.herdado[w].rancores as Array).append(k)
				change(w, k, {"ressentimento": 40.0})
		deed(w, "perdeu", {"b": nome(v)})
	for key in d.lacos.keys():
		if v in str(key).split("|"):
			d.lacos.erase(key)
	var sp := str(fam(v).get("conjuge", ""))
	if not sp.is_empty():
		fam(sp).conjuge = ""
	d.juras.erase(v)
	d.perseguicoes.erase(v)
	d.protecoes.erase(v)
	if legacy:
		_legacy(v, rid)
	_succession(v, rid)


## Repercussão do que aconteceu de corpo inteiro (GP-10): fica marcada para os dias seguintes.
func _echo(kind: String, a: String, b: String, rid: String, delay: int) -> void:
	if not d.has("repercussoes"):
		d.repercussoes = []
	d.repercussoes.append({"dia": _dia + delay, "tipo": kind, "a": a, "b": b, "regiao": rid})


func _due_echoes() -> void:
	var list: Array = d.get("repercussoes", [])
	if list.is_empty():
		return
	var keep := []
	for e in list:
		if int(e.get("dia", 0)) > _dia:
			keep.append(e)
			continue
		var a := str(e.get("a", ""))
		var b := str(e.get("b", ""))
		var rid := str(e.get("regiao", ""))
		if not _alive_set.has(a) or not _alive_set.has(b):
			continue
		match str(e.get("tipo", "")):
			"fala":
				chron("repercussao", line("repercussao", {"a": nome(a), "b": nome(b), "lugar": place_name(rid)}, a + b + str(_dia)), [a, b], rid)
				var n := 0
				for x in _by_region.get(rid, []):
					if str(x) == a or str(x) == b or n >= 12:
						continue
					n += 1
					if str(x) in relatives(b):
						change(str(x), a, {"ressentimento": 18.0})
					else:
						change(str(x), a, {"admiracao": 8.0})
				rumor("duelo", "%s derrubou %s" % [nome(a), nome(b)], [a, b], rid)
			"troco":
				# Quem caiu responde conforme é: o orgulhoso ou ressentido jura; o resto recua.
				var t := traits(b)
				if can_fight(b) and not d.juras.has(b) and (float(t.agr) >= 0.55 or float(t.pac) <= 0.35 or value(b, a, "ressentimento") >= 60.0):
					_avenge(b, a)
				else:
					chron("recuo", line("recuo", {"a": nome(a), "b": nome(b)}, b + a + str(_dia)), [b, a], str(_region_of.get(b, rid)))
					change(b, a, {"ressentimento": -15.0})
	d.repercussoes = keep


## Ponte do mundo de corpo inteiro (GP-10): alguém do universo derrubou outro DE VERDADE, perto de
## você (ou foi você). Vale como o que acontece longe: cumpre ou frustra uma jura, conta como
## duelo entre rivais, mexe nos sentimentos e vai para a crônica. `w` pode ser "" (ninguém do
## universo). Uma vez por dia por par (quem cai e levanta de novo não enche a crônica).
func live_defeat(w: String, l: String, died: bool, rid: String, legacy: bool = true) -> Dictionary:
	var res := {"tipo": "", "morte": died}
	if not s.instances().has(l) or str(s.instances()[l].get("estado", "")) == "morto":
		return res
	if not can_fight(l):
		return res                       # criança não luta: nada disso vira duelo nem morte
	var has_w := s.instances().has(w) and w != l and can_fight(w)
	_region_of[l] = rid
	if has_w:
		_region_of[w] = rid
		var lugar := place_name(rid)
		var key := w + l + str(_dia)
		var ck := pair(w, l) + "|luta_viva"
		var again := int(d.ultimos.get(ck, -999)) == _dia
		var jw: Dictionary = d.juras.get(w, {})
		var jl: Dictionary = d.juras.get(l, {})
		if str(jw.get("alvo", "")) == l:
			res.tipo = "vinganca"
			var resultado := pick_text("resultados", "matou", w + l, {"b": nome(l)}) if died else pick_text("resultados", "venceu", key)
			chron("vinganca", line("vinganca_rivalidade" if str(jw.get("origem", "")) == "rivalidade" else "vinganca",
				{"a": nome(w), "b": nome(l), "lugar": lugar, "resultado": resultado, "motivo": str(jw.get("motivo", ""))}, key), [w, l], rid,
				{"origem": str(jw.get("origem", "")), "resultado": "morte" if died else "venceu", "peso": 8, "ao_vivo": true})
			change(w, l, {"ressentimento": -45.0})
			d.juras.erase(w)
			deed(w, "vingou", {"b": nome(l)})
			if not died:
				_apply_event("humilhar", l, w)
				remember(l, w, "humilhou", "")
				# O que você faz repercute: a cidade comenta, e quem caiu responde nos dias seguintes.
				_echo("fala", w, l, rid, 1)
				_echo("troco", w, l, rid, 3 + absi(hash(seed_str + w + l)) % 4)
		elif str(jl.get("alvo", "")) == w and not again:
			res.tipo = "vinganca_frustrada"
			jl.ultima = _dia
			jl.tentativas = int(jl.get("tentativas", 0)) + 1
			chron("vinganca", line("vinganca", {"a": nome(l), "b": nome(w), "lugar": lugar, "resultado": pick_text("resultados", "perdeu", key),
				"motivo": str(jl.get("motivo", ""))}, key), [l, w], rid, {"resultado": "perdeu", "peso": 8, "ao_vivo": true})
			if int(jl.tentativas) >= 3 and not died:
				give_up(l, w)
		elif not again or died:
			res.tipo = "duelo"
			chron("duelo", line("duelo_vivo", {"v": nome(w), "p": nome(l), "lugar": lugar}, key), [w, l], rid, {"ao_vivo": true})
			rumor("duelo", "%s derrubou %s" % [nome(w), nome(l)], [w, l], rid)
		if not again:
			deed(w, "venceu", {"b": nome(l)})
			if not died:
				if res.tipo != "vinganca":
					_apply_event("perder_duelo", l, w)
					remember(l, w, "duelo_perdeu", "")
				deed(l, "perdeu_duelo", {"b": nome(w)})
				d.ultimos["derrotas|" + l + "|" + w] = int(d.ultimos.get("derrotas|" + l + "|" + w, 0)) + 1
				if bond(l, w) == "rivais" and not d.juras.has(l) and (int(d.ultimos["derrotas|" + l + "|" + w]) >= 2 and value(l, w, "ressentimento") >= 55.0 or value(l, w, "ressentimento") >= 70.0):
					_avenge(l, w)
		d.ultimos[ck] = _dia
		d.ultimos[pair(w, l) + "|luta"] = _dia
	if died:
		kill(l, w if has_w else "", "", rid, legacy)
	return res


func heir_of(v: String) -> String:
	var f := fam(v)
	var cands: Array = []
	if not str(f.get("conjuge", "")).is_empty():
		cands.append(str(f.conjuge))
	for k in ["filhos", "irmaos", "pais"]:
		for x in f.get(k, []):
			if adult(str(x)):
				cands.append(str(x))
	for ap in d.mestres:
		if str(d.mestres[ap]) == v:
			cands.append(str(ap))
	for c in cands:
		if _alive_set.has(str(c)):
			return str(c)
	var best := ""
	var bv := 40.0
	for b in d.sent.get(v, {}):
		if _alive_set.has(str(b)) and value(v, str(b), "afeto") > bv:
			bv = value(v, str(b), "afeto")
			best = str(b)
	return best


func _legacy(v: String, rid: String) -> void:
	var items: Array = _held.get(v, [])
	if items.is_empty():
		return
	var h := heir_of(v)
	var names := []
	for uid in items:
		var it: Dictionary = s.items().get(uid, {})
		if it.is_empty():
			continue
		names.append(str(it.get("def", {}).get("nome", "?")))
		if h.is_empty():
			it.erase("portador_inst")
			it.regiao = rid
			it.pos = [rng.randf_range(-3.0, 3.0), 0.0, rng.randf_range(-3.0, 3.0)]
			it.estado = "mundo"
			it.mao = ""
		else:
			it.portador_inst = h
			it.regiao = str(_region_of.get(h, ""))
			it.erase("dentro")
			SocialWeb.carry_state(it)
			if not _held.has(h):
				_held[h] = []
			(_held[h] as Array).append(uid)
		if d.get("itens", {}).has(uid):
			d.itens[uid].portador = str(it.get("portador_inst", ""))
			d.itens[uid].desde = _dia
	_held.erase(v)
	if h.is_empty() or names.is_empty():
		return
	var txt := ", ".join(names)
	chron("heranca", line("heranca", {"h": nome(h), "v": nome(v), "itens": txt}, v + h), [h, v], str(_region_of.get(h, "")), {"itens": items.duplicate(), "herdeiro": h, "de": v})
	deed(h, "herdou", {"b": nome(v), "itens": txt})
	# Herança disputada (FG-04): outro parente adulto, ambicioso e no mesmo lugar não aceita.
	for uid in items:
		if not notable_item(s.items().get(uid, {})):
			continue
		var f := fam(v)
		for c in (f.get("filhos", []) as Array) + (f.get("irmaos", []) as Array):
			var cc := str(c)
			if cc == h or not _alive_set.has(cc) or not can_fight(cc) or not can_fight(h) or cc == s.player_iid() or float(traits(cc).amb) < 0.6:
				continue
			if str(_region_of.get(cc, "")) != str(_region_of.get(h, "")) or not (bool(_phys.get(cc, false)) and bool(_phys.get(h, false))):
				continue
			chron("heranca", line("heranca_disputa", {"c": nome(cc), "h": nome(h), "v": nome(v), "item": self.items.item_name(str(uid))}, cc + h + str(uid)), [cc, h, v], str(_region_of.get(h, "")), {"disputa": true, "item": str(uid)})
			deed(cc, "disputou_heranca", {"b": nome(v)})
			change(cc, h, {"ressentimento": 25.0, "confianca": -15.0})
			self.items.dispute(cc, h, str(uid))
			break
		break


## O que não é coisa também passa adiante (FG-04): quem seguia o morto segue o herdeiro (se confia
## nele), e os títulos e lideranças (de grupo, de lugar) vão para quem herda ou para a sucessão.
func _succession(v: String, rid: String) -> void:
	var h := heir_of(v)
	var fol: Dictionary = d.get("seguidores", {}).get(v, {})
	if not fol.is_empty():
		var moved := []
		for f in fol.keys():
			var ff := str(f)
			d.juramentos.erase(ff)
			if not h.is_empty() and ff != h and _alive_set.has(ff) and value(ff, h, "confianca") >= 35.0 and talk.leader_of(h) != ff:
				if not d.seguidores.has(h):
					d.seguidores[h] = {}
				d.seguidores[h][ff] = {"desde": _dia, "motivo": " por herança de %s" % nome(v), "medo": false, "virou": true}
				moved.append(ff)
		d.seguidores.erase(v)
		if not moved.is_empty():
			chron("sucessao", line("seguidores_herdados", {"v": nome(v), "h": nome(h)}, v + h + "seg"), [h, v] + moved, rid, {"seguidores": moved})
	# O comando de um grupo é do grupo: ele escolhe o novo líder (o herdeiro, se for membro) e o título
	# vai com o cargo. Só os outros títulos (de família) passam por herança.
	groups.on_death(v, h, rid)
	for t in (d.get("titulos", {}).get(v, []) as Array).duplicate():
		if h.is_empty() or str(t) in titles(h):
			continue
		if not d.titulos.has(h):
			d.titulos[h] = []
		(d.titulos[h] as Array).append(str(t))
		chron("sucessao", line("sucessao", {"v": nome(v), "h": nome(h), "titulo": str(t)}, v + h + str(t)), [h, v], rid, {"titulo": str(t)})
		deed(h, "sucedeu", {"b": nome(v), "titulo": str(t)})
	d.get("titulos", {}).erase(v)


## Títulos de alguém (líder de grupo, chefe de família nobre…): texto livre, passam por herança.
func titles(iid: String) -> Array:
	return (d.get("titulos", {}).get(iid, []) as Array).duplicate()


func add_title(iid: String, t: String) -> void:
	if not d.has("titulos"):
		d.titulos = {}
	if not d.titulos.has(iid):
		d.titulos[iid] = []
	if not t in d.titulos[iid]:
		(d.titulos[iid] as Array).append(t)


func remove_title(iid: String, t: String) -> void:
	if d.get("titulos", {}).has(iid):
		(d.titulos[iid] as Array).erase(t)


# ================================================================== árvore e biografia (FG-05, BV-01 a BV-03)

func _person_row(iid: String) -> Dictionary:
	var rec: Dictionary = s.instances().get(iid, {})
	var dead := str(rec.get("estado", "")) == "morto"
	return {"iid": iid, "nome": nome(iid), "vivo": not dead, "idade": int(age(iid)) if not dead else -1, "existe": not rec.is_empty()}


## A árvore genealógica de alguém: avós, pais, irmãos, cônjuge, filhos e netos (quem existe no universo).
func family_tree(iid: String) -> Dictionary:
	var f := fam(iid)
	var out := {"avos": [], "pais": [], "irmaos": [], "conjuge": [], "filhos": [], "netos": []}
	var ok := func(x: Variant) -> bool: return s.instances().has(str(x))
	for p in f.get("pais", []):
		if bool(ok.call(p)):
			out.pais.append(_person_row(str(p)))
		for g in fam(str(p)).get("pais", []):
			if bool(ok.call(g)) and not (out.avos as Array).any(func(r: Dictionary) -> bool: return str(r.iid) == str(g)):
				out.avos.append(_person_row(str(g)))
	for i in f.get("irmaos", []):
		if bool(ok.call(i)):
			out.irmaos.append(_person_row(str(i)))
	if bool(ok.call(f.get("conjuge", ""))):
		out.conjuge.append(_person_row(str(f.conjuge)))
	for c in f.get("filhos", []):
		if bool(ok.call(c)):
			out.filhos.append(_person_row(str(c)))
		for gc in fam(str(c)).get("filhos", []):
			if bool(ok.call(gc)):
				out.netos.append(_person_row(str(gc)))
	out.herdado = (d.get("herdado", {}).get(iid, {}) as Dictionary).duplicate(true)
	return out


## A biografia viva: o que a pessoa viveu DE VERDADE neste universo, em ordem, cada feito com o
## índice da entrada da crônica (para o "ver na crônica"). O "passado proposto" do gerador vem
## separado. Para personagem AUTORAL isto é "vida neste universo": a definição não muda.
func biography(iid: String) -> Dictionary:
	var rec: Dictionary = s.instances().get(iid, {})
	var df: Dictionary = rec.get("def", {})
	var ident: Dictionary = df.get("identidade", {})
	var cron: Array = s.state.data.get("cronologia", [])
	var by_clock := {}
	for i in cron.size():
		var c: Dictionary = cron[i]
		if iid in c.get("envolvidos", []):
			var k := "%.3f" % float(c.get("relogio", -1.0))
			if not by_clock.has(k):
				by_clock[k] = []
			(by_clock[k] as Array).append(i)
	var lived := []
	for f in deeds(iid):
		var row: Dictionary = (f as Dictionary).duplicate()
		var hits: Array = by_clock.get("%.3f" % float(f.get("relogio", -2.0)), [])
		# Entre as entradas daquele instante com a pessoa, a que fala do mesmo assunto: mesmo tipo de
		# acontecimento, ou que cita o outro nome do feito. Sem nenhuma que combine, não há link.
		var want: Array = cfg.get("feito_cronica", {}).get(str(f.get("tipo", "")), [])
		var pick := -1
		for hi in hits:
			if str(cron[int(hi)].get("tipo", "")) in want:
				pick = int(hi)
				break
		if pick < 0 and hits.size() == 1 and want.is_empty():
			pick = int(hits[0])
		row.cronica = pick
		lived.append(row)
	var autoral := s.instance_origin(iid) == "autoral"
	var proposed := ""
	if bool(ident.get("passado_proposto", false)) or str(ident.get("biografia", "")).begins_with("Passado proposto"):
		proposed = str(ident.get("biografia", ""))
	return {"nome": nome(iid), "vivido": lived, "passado_proposto": proposed, "experiencias_propostas": (ident.get("experiencias", []) as Array).duplicate(true),
		"autoral": autoral, "rotulo": "Vida neste universo (a ficha que você escreveu não muda)" if autoral else "O que viveu",
		"origem_poder": str(ident.get("surgimento", "")), "titulos": titles(iid)}


# ------------------------------------------------------------------ intriga

func _conspire(a: String, b: String) -> void:
	if not can_fight(a) or not can_fight(b):
		return
	for sc in d.segredos:
		if str(sc.tipo) == "conspiracao" and a in sc.sobre and str(sc.alvo) == b and not bool(sc.revelado):
			return
	var ally := ""
	var best := 0.0
	for c in _alive:
		var cc := str(c)
		if cc == a or cc == b or cc == s.player_iid() or cc in relatives(b) or bond(cc, b) in ["namoro", "casal"] or not can_fight(cc):
			continue
		var sc2 := value(cc, b, "ressentimento") + value(cc, a, "afeto") * 0.5 + value(cc, a, "confianca") * 0.3
		if value(cc, b, "ressentimento") >= 35.0 and value(cc, a, "afeto") >= 20.0 and sc2 > best:
			best = sc2
			ally = cc
	if ally.is_empty():
		return
	secret("conspiracao", [a, ally], b, _fill(str(cfg.get("segredos", {}).get("conspiracao", "")), {"c": nome(ally), "b": nome(b)}),
		{"acao_em": _dia + 10 + rng.randi() % 30})
	change(a, ally, {"confianca": 12.0, "afeto": 5.0})
	change(ally, a, {"confianca": 12.0, "afeto": 5.0})
	remember(a, ally, "conspira", b)
	remember(ally, a, "conspira", b)


func _due_conspiracies() -> void:
	for sc in d.segredos:
		if str(sc.tipo) != "conspiracao" or bool(sc.get("feita", false)) or _dia < int(sc.get("acao_em", 1 << 30)):
			continue
		var a := str(sc.sobre[0])
		var c := str(sc.sobre[1]) if (sc.sobre as Array).size() > 1 else ""
		var b := str(sc.alvo)
		if not (_alive_set.has(a) and _alive_set.has(b)):
			sc.feita = true
			continue
		var rb := str(_region_of.get(b, ""))
		if not bool(_phys.get(b, false)) or not bool(_phys.get(a, false)) or str(_region_of.get(a, "")) != rb:
			if bool(_phys.get(a, false)) and not rb.is_empty() and not d.perseguicoes.has(a) and str(_region_of.get(a, "")) != rb:
				_relocate(a, rb, str(_region_of.get(a, "")))
				if not c.is_empty() and bool(_phys.get(c, false)):
					_relocate(c, rb, str(_region_of.get(c, "")))
			sc.acao_em = _dia + 5
			continue
		sc.feita = true
		sc.revelado = true
		_ambush(a, c if _alive_set.has(c) and str(_region_of.get(c, "")) == rb else "", b, sc)


func _ambush(a: String, c: String, b: String, sc: Dictionary) -> void:
	var rid := str(_region_of.get(b, ""))
	var guard := str(d.protecoes.get(b, {}).get("por", ""))
	if guard.is_empty() or not _alive_set.has(guard) or str(_region_of.get(guard, "")) != rid or not can_fight(guard):
		guard = ""
	var sa := (strength(a) + (strength(c) if not c.is_empty() else 0.0)) * rng.randf_range(0.7, 1.3)
	var sb := (strength(b) + (strength(guard) * 0.8 if not guard.is_empty() else 0.0)) * rng.randf_range(0.7, 1.3) * 1.15
	var resultado := ""
	var who := [a, b] if c.is_empty() else [a, c, b]
	if sa > sb:
		resultado = "%s levou a pior" % nome(b)
		_apply_event("trair", a, b, 0.8)
		if not c.is_empty():
			_apply_event("trair", c, b, 0.8)
		remember(b, a, "traiu", "")
		deed(b, "traido", {"b": nome(a)})
		deed(a, "traiu", {"b": nome(b)})
		for g in _held.get(b, []).duplicate():
			if notable_item(s.items().get(g, {})):
				_take_item(a, b, str(g))
				resultado += " e perdeu %s" % str(s.items()[g].get("def", {}).get("nome", "?"))
				break
	else:
		resultado = "%s resistiu%s" % [nome(b), (" com a ajuda de %s" % nome(guard)) if not guard.is_empty() else ""]
		change(b, a, {"ressentimento": 35.0, "confianca": -40.0})
		if not guard.is_empty():
			_apply_event("salvar", guard, b)
			deed(guard, "salvou", {"b": nome(b)})
			deed(b, "salvo", {"b": nome(guard)})
	chron("emboscada", line("emboscada", {"a": nome(a), "b": nome(b), "c": nome(c) if not c.is_empty() else "alguém", "lugar": place_name(rid), "resultado": resultado}, str(sc.id)), who, rid)
	rumor("traicao", "%s armou contra %s" % [nome(a), nome(b)], [a, b], rid)


func _betray(a: String, b: String) -> void:
	if not can_fight(a):
		return                           # criança não trai nem rouba (FG-03)
	var g := _gain(a, b)
	if g.is_empty():
		return
	if g.begins_with("item:") and not items.can_dispute(a, b):
		return                           # o artefato do velho fica com ele até a herança (DECISIONS 304)
	var acao := ""
	if g.begins_with("item:"):
		var uid := g.substr(5)
		acao = "roubou %s" % str(s.items().get(uid, {}).get("def", {}).get("nome", "?"))
		_take_item(a, b, uid)
	elif g.begins_with("segredo:"):
		var sid := g.substr(8)
		for sc in d.segredos:
			if str(sc.id) == sid:
				acao = "espalhou o segredo de %s" % nome(b)
				sc.revelado = true
				rumor("segredo", "%s: %s" % [nome(b), str(sc.texto)], [b, a], str(_region_of.get(a, "")))
	if acao.is_empty():
		return
	_apply_event("trair", a, b)
	remember(b, a, "traiu", "")
	var rid := str(_region_of.get(a, ""))
	chron("traicao", line("traicao", {"a": nome(a), "b": nome(b), "acao": acao, "lugar": place_name(rid)}, a + b + str(_dia)), [a, b], rid)
	deed(a, "traiu", {"b": nome(b)})
	deed(b, "traido", {"b": nome(a)})
	rumor("traicao", "%s traiu %s" % [nome(a), nome(b)], [a, b], rid)


func _take_item(a: String, b: String, uid: String) -> void:
	var it: Dictionary = s.items().get(uid, {})
	if it.is_empty():
		return
	it.portador_inst = a
	it.regiao = str(_region_of.get(a, ""))
	it.erase("dentro")
	SocialWeb.carry_state(it)
	(_held.get(b, []) as Array).erase(uid)
	if not _held.has(a):
		_held[a] = []
	(_held[a] as Array).append(uid)
	_str.erase(a)
	_str.erase(b)
	if d.get("itens", {}).has(uid):
		d.itens[uid].portador = a
		d.itens[uid].desde = _dia


# ------------------------------------------------------------------ narrador

## O narrador procura situações com potencial na rede e as transforma em acontecimentos, no ritmo
## da regra (calmo/normal/novela). Um por vez; cada situação tem um tempo antes de se repetir.
func _narrator(n: int) -> void:
	_due_conspiracies()
	# Quem foi enganado (ou o alvo de uma conspiração) descobre, com o tempo.
	if rng.randf() < 1.0 - pow(1.0 - clampf(0.05 * factor(), 0.0, 0.9), float(n)):
		_situation("segredo")
	narrator.step(n)
	plans.step(n)
	groups.step(n)


func _situation(kind: String) -> bool:
	match kind:
		"segredo":
			# Quem foi enganado (ou o alvo de uma conspiração) descobre, com o tempo.
			for sc in d.segredos:
				if bool(sc.get("revelado", false)) or _dia - int(sc.get("dia", 0)) < 20:
					continue
				var target := str(sc.get("alvo", ""))
				if target.is_empty() or not _alive_set.has(target) or (sc.conhecem as Dictionary).has(target):
					continue
				if rng.randf() < 0.5:
					reveal(sc, target, "segredo")
					return true
	return false


# ================================================================== agora (fora do avanço)

## Para mexer na rede no instante atual (suas intervenções, conversas): prepara o passo de agora.
func begin_now() -> void:
	_t = s.now()
	_dia = s.day()
	monsters.rng.seed = absi(hash("%s|mo|agora|%d|%d" % [seed_str, _dia, (d.intervencoes as Array).size()]))
	titans.rng.seed = absi(hash("%s|ti|agora|%d|%d" % [seed_str, _dia, (d.intervencoes as Array).size()]))
	_buf = []
	_out = []
	_refresh()


func end_now() -> void:
	_flush()


## Tira alguém da rede inteira (quando a pessoa deixa de existir no universo).
func forget_person(iid: String) -> void:
	d.get("titulos", {}).erase(iid)
	d.get("herdado", {}).erase(iid)
	for l in d.get("seguidores", {}).keys():
		(d.seguidores[l] as Dictionary).erase(iid)
	d.get("seguidores", {}).erase(iid)
	d.get("planos", {}).erase(iid)
	for rid in d.get("dominios", {}).keys():
		if str(d.dominios[rid]) == iid:
			d.dominios.erase(rid)
	if d.has("narrador"):
		d.narrador.abertas = (d.narrador.get("abertas", []) as Array).filter(func(x: Dictionary) -> bool: return not iid in [str(x.get("a", "")), str(x.get("b", "")), str(x.get("c", ""))])
	d.get("juramentos", {}).erase(iid)
	for j in d.get("juramentos", {}).keys():
		if str(d.juramentos[j].get("a", "")) == iid:
			d.juramentos.erase(j)
	if d.has("promessas"):
		d.promessas = (d.promessas as Array).filter(func(p: Dictionary) -> bool: return str(p.de) != iid and str(p.para) != iid and str(p.get("alvo", "")) != iid)
	for x in d.get("memorias", {}):
		d.memorias[x] = (d.memorias[x] as Array).filter(func(m: Array) -> bool: return str(m[1]) != iid and (m.size() < 4 or str(m[3]) != iid))
	d.sent.erase(iid)
	for a in d.sent:
		(d.sent[a] as Dictionary).erase(iid)
	for k in d.lacos.keys():
		if iid in str(k).split("|"):
			d.lacos.erase(k)
	for x in d.familia:
		var f: Dictionary = d.familia[x]
		for key in ["pais", "filhos", "irmaos"]:
			(f.get(key, []) as Array).erase(iid)
		if str(f.get("conjuge", "")) == iid:
			f.conjuge = ""
	for key in ["familia", "memorias", "feitos", "juras", "idade", "conhecidos", "perseguicoes", "protecoes", "mestres", "tracos", "heranca"]:
		if d.has(key):
			(d[key] as Dictionary).erase(iid)
	for a in d.juras.keys():
		if str(d.juras[a].get("alvo", "")) == iid:
			d.juras.erase(a)
	for a in d.mestres.keys():
		if str(d.mestres[a]) == iid:
			d.mestres.erase(a)


# ================================================================== para a interface

## Os laços mais fortes de `iid` em palavras ("ama Fulana", "rival de Beltrano", "odeia ...").
func ties(iid: String, limit: int = 6) -> Array:
	var out := []
	var row: Dictionary = d.sent.get(iid, {})
	for b in row:
		var bb := str(b)
		if not s.instances().has(bb):
			continue
		var v: Array = row[b]
		var label := ""
		var score := 0.0
		var bk := bond(iid, bb)
		if bk == "casal":
			label = "casado com"
			score = 200.0
		elif bk == "namoro":
			label = "namora"
			score = 190.0
		elif bk == "rivais":
			label = "rival de"
			score = 150.0 + float(v[RE])
		elif float(v[RE]) >= 70.0:
			label = "odeia"
			score = 140.0 + float(v[RE])
		elif v.size() > ME and float(v[ME]) >= 45.0:
			label = "teme"
			score = 135.0 + float(v[ME])
		elif float(v[AF]) >= 65.0 and float(v[AT]) >= 55.0:
			label = "ama"
			score = 130.0 + float(v[AF])
		elif float(v[AT]) >= 60.0:
			label = "atraído por"
			score = 100.0 + float(v[AT])
		elif bb in relatives(iid):
			continue
		elif float(v[AF]) >= 55.0 and float(v[CO]) >= 50.0:
			label = "gosta muito de"
			score = 80.0 + float(v[AF])
		elif float(v[RE]) >= 35.0:
			label = "guarda mágoa de"
			score = 60.0 + float(v[RE])
		elif float(v[AD]) >= 55.0:
			label = "admira"
			score = 50.0 + float(v[AD])
		elif float(v[CO]) <= 8.0:
			label = "desconfia de"
			score = 40.0
		if label.is_empty():
			continue
		out.append({"com": bb, "nome": nome(bb), "rotulo": label, "score": score, "valores": v.duplicate(),
			"morto": str(s.instances()[bb].get("estado", "")) == "morto"})
	out.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x.score) > float(y.score))
	return out.slice(0, limit)


## A aba "Relações" de uma pessoa (VS-14): o que ela sente, o que ela sabe (com data e fonte) e no
## que acredita. Com `truth` (você como criador), também a verdade: o que os outros sentem por ela,
## os segredos dela e, em cada coisa que ela ouviu, se é falsa e qual é o fato.
func relations_report(iid: String, truth: bool = false) -> Dictionary:
	var out := {"nome": nome(iid), "sente": [], "formais": [], "sabe": [], "acredita": [], "sentem": [], "segredos": [], "promessas": []}
	for t in ties(iid, 14):
		var v: Array = _vec_of(t.valores)
		out.sente.append({"com": str(t.com), "nome": str(t.nome), "rotulo": str(t.rotulo), "morto": bool(t.morto),
			"valores": {"afeto": v[AF], "atracao": v[AT], "confianca": v[CO], "ressentimento": v[RE], "admiracao": v[AD], "medo": v[ME]}})
	for k in d.lacos:
		var ab: PackedStringArray = str(k).split("|")
		if iid in ab:
			var o := ab[1] if ab[0] == iid else ab[0]
			var l: Dictionary = d.lacos[k]
			out.formais.append("%s %s desde o dia %d" % [str({"casal": "casamento com", "namoro": "namoro com", "rivais": "rivalidade com"}.get(str(l.get("tipo", "")), str(l.get("tipo", "")))), nome(o), int(l.get("desde", 0))])
	var jura := str(d.juras.get(iid, {}).get("alvo", ""))
	if not jura.is_empty():
		out.formais.append("jura de vingança contra %s" % nome(jura))
	if not talk.oath_of(iid).is_empty():
		out.formais.append("juramento de lealdade a %s (dia %d)" % [nome(talk.oath_of(iid)), int(d.juramentos[iid].get("dia", 0))])
	var lead := talk.leader_of(iid)
	if not lead.is_empty():
		out.formais.append("segue %s%s" % [nome(lead), " — por medo" if bool(d.seguidores[lead][iid].get("medo", false)) else ""])
	var fs := talk.followers(iid)
	if not fs.is_empty():
		out.formais.append("seguido por: " + ", ".join(fs.map(func(f: String) -> String: return nome(f))))
	for p in talk.promises(iid, false):
		var mine := str(p.de) == iid
		out.promessas.append("%s %s: %s — %s" % ["prometeu a" if mine else "ouviu a promessa de", nome(str(p.para if mine else p.de)), str(p.texto),
			str({"aberta": "até o dia %d" % int(p.prazo), "cumprida": "cumprida", "quebrada": "quebrada", "encerrada": "encerrada"}.get(str(p.estado), str(p.estado)))])
	var facts: Dictionary = SocialTalk.data().get("fatos", {})
	var srcs: Dictionary = SocialTalk.data().get("fonte", {})
	var ms: Array = memories(iid)
	for i in range(ms.size() - 1, maxi(-1, ms.size() - 25), -1):
		if (out.sabe as Array).size() >= 12:
			break
		var m: Array = ms[i]
		var fact := memory_fact(m)
		var txt := _fill(str(facts.get(fact, "{quem}: " + fact)), {"quem": nome(str(m[1])), "alvo": nome(str(m[3])) if not str(m[3]).is_empty() and s.instances().has(str(m[3])) else "alguém"})
		txt = txt.substr(0, 1).to_upper() + txt.substr(1)
		if (out.sabe as Array).any(func(x: Dictionary) -> bool: return str(x.texto) == txt):
			continue                     # a mesma coisa, ouvida de novo: fica a mais recente
		out.sabe.append({"dia": int(m[0]), "quem": nome(str(m[1])), "texto": txt, "fonte": str(srcs.get(memory_source(m), memory_source(m)))})
	for b in beliefs(iid).slice(0, 10):
		var row := {"dia": int(b.dia), "acredita": str(b.acredita)}
		if truth:
			row.falso = bool(b.falso)
			row.verdade = str(b.verdade)
		out.acredita.append(row)
	if truth:
		for o in d.sent:
			var oo := str(o)
			if oo == iid or not s.instances().has(oo) or not (d.sent[o] as Dictionary).has(iid):
				continue
			for t in ties(oo, 30):
				if str(t.com) == iid:
					out.sentem.append({"de": oo, "nome": nome(oo), "rotulo": str(t.rotulo)})
		for sc in secrets_of(iid):
			out.segredos.append("%s (sabem: %d)" % [str(sc.texto), (sc.conhecem as Dictionary).size()])
	return out


func _vec_of(v: Variant) -> Array:
	var a: Array = (v as Array).duplicate()
	while a.size() < DEFAULT.size():
		a.append(DEFAULT[a.size()])
	return a


func ties_text(iid: String, limit: int = 5) -> String:
	var parts := []
	for t in ties(iid, limit):
		parts.append("%s %s%s" % [t.rotulo, t.nome, " (†)" if bool(t.morto) else ""])
	var j := str(d.juras.get(iid, {}).get("alvo", ""))
	if not j.is_empty() and s.instances().has(j):
		parts.append("jurou vingança contra %s" % nome(j))
	var f := fam(iid)
	var kin := []
	for k in [["pais", "pais"], ["filhos", "filhos"], ["irmaos", "irmãos"]]:
		var names := (f.get(k[0], []) as Array).filter(func(x: Variant) -> bool: return s.instances().has(str(x))).map(func(x: Variant) -> String: return nome(str(x)))
		if not names.is_empty():
			kin.append("%s: %s" % [k[1], ", ".join(names)])
	if not kin.is_empty():
		parts.append("família — " + "; ".join(kin))
	return "; ".join(parts)


## Quantos de cada tipo de história a crônica tem (para resumos e testes).
func counts() -> Dictionary:
	var c := {}
	for e in s.state.data.get("cronologia", []):
		if bool(e.get("social", false)):
			c[str(e.tipo)] = int(c.get(str(e.tipo), 0)) + 1
	return c


# ================================================================== povoar

## Gente comum numa região (famílias e vizinhos), pelo gerador de fichas: nascem como POPULAÇÃO,
## separadas do seu cânone, e entram no universo sem controle. Devolve as instâncias.
## especie: "" = a do lugar (região de um povo) ou humanos; um id = todos dessa espécie (Etapa 7, ES-02/ES-05).
static func populate(sess: UniverseSession, rid: String, n: int, seed_value: int, count: bool = true, especie: String = "") -> Dictionary:
	if sess.region(rid).is_empty():
		return {"ok": false, "erro": "região inexistente"}
	var g := HeroSheetGenerator.new(sess.registry)
	var lugar := str(sess.region(rid).get("nome", rid))
	var esp := especie if not especie.is_empty() else str(sess.region(rid).get("especie", ""))
	if not esp.is_empty():
		var spd := Species.get_def(sess.registry, esp)
		if spd.is_empty():
			return {"ok": false, "erro": "espécie inexistente"}
		if not Species.civilized(spd):
			return {"ok": false, "erro": "%s não forma povoado: é %s (use um ninho)" % [Species.nome(spd), Species.level(spd)]}
	var iids := []
	var fams := clampi(n / 6, 0, 4)
	var batches := []
	for k in fams:
		batches.append(g.generate(seed_value + 31 * k, {"tipo": "familia", "quantidade": 4, "universo": sess.universe_id, "lugar": lugar, "especie": esp if not esp.is_empty() else "humano"}))
	var rest := n - fams * 4
	if rest > 0:
		var po := {"tipo": "populacao", "quantidade": rest, "universo": sess.universe_id, "lugar": lugar}
		if not esp.is_empty():
			po.especie = esp
		batches.append(g.generate(seed_value + 977, po))
	for sheets in batches:
		for sh in sheets:
			g.fix(sh, sheets)
		var idx := range((sheets as Array).size())
		var r := g.approve(sheets, idx, sess, rid, false)
		if not bool(r.ok):
			return {"ok": false, "erro": str(r.get("erro", "")), "instancias": iids}
		iids.append_array(r.instancias)
	if count:
		# Quanta gente o lugar tem "de casa": serve de piso para chegar gente nova quando esvazia.
		var sd: Dictionary = sess.social().d
		if not sd.has("povoado"):
			sd.povoado = {}
		sd.povoado[rid] = int(sd.povoado.get(rid, 0)) + iids.size()
	return {"ok": true, "instancias": iids}
