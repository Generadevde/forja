class_name SocialMonsters
extends RefCounted
## Monstros (Etapa 7, MO-01 a MO-04): espécies de nível fera vivem em ninhos por região. O ninho
## cresce (reprodução da espécie), passa fome, ataca a vila vizinha, migra quando lota e pode ser
## caçado por heróis, domado ou posto a serviço de um vilão. Tudo por regras e dados
## (content/procgen/especies.json → monstros); as frases são moldes escolhidos pela semente.
## Estado em `social.monstros` (ninhos, domados) e `social.bestiario`.

var sw: SocialWeb
var d: Dictionary
var rng := RandomNumberGenerator.new()   # sorteio próprio: não mexe na sequência do resto da vida social


func _init(p_sw: SocialWeb) -> void:
	sw = p_sw
	if not sw.d.has("monstros"):
		sw.d.monstros = {"seq": 0, "ninhos": {}, "domados": {}}
	if not sw.d.has("bestiario"):
		sw.d.bestiario = {}
	d = sw.d.monstros
	for k in ["ninhos", "domados"]:
		if not d.has(k):
			d[k] = {}


static func cfg() -> Dictionary:
	return Species.rules().get("monstros", {})


func _sp(nest: Dictionary) -> Dictionary:
	return Species.get_def(sw.s.registry, str(nest.get("especie", "")))


func _vars(nest: Dictionary, extra: Dictionary = {}) -> Dictionary:
	var sp := _sp(nest)
	var pl := Species.plural(sp)
	var nl := str(sp.get("ninho", {}).get("rotulo", "ninho"))
	# Artigos concordando com o nome do ninho ("a pedreira", "o covil") e da espécie ("as serpes").
	var nf := str(sp.get("ninho", {}).get("genero", "f" if nl.split(" ")[0].ends_with("a") else "m")) == "f"
	var pf := Species.um(sp) == "uma"
	var v := {"plural": pl, "plural_cap": pl.substr(0, 1).to_upper() + pl.substr(1), "especie": Species.nome(sp).to_lower(),
		"ninho": nl, "lugar": sw.place_name(str(nest.get("regiao", ""))), "n": int(nest.get("n", 0)),
		"um_ninho": ("uma " if nf else "um ") + nl, "Um_ninho": ("Uma " if nf else "Um ") + nl, "o_ninho": ("a " if nf else "o ") + nl, "O_ninho": ("A " if nf else "O ") + nl,
		"do_ninho": ("da " if nf else "do ") + nl, "no_ninho": ("na " if nf else "no ") + nl, "ao_ninho": ("à " if nf else "ao ") + nl, "os_plural": ("as " if pf else "os ") + pl}
	v.merge(extra, true)
	return v


func _line(key: String, vars: Dictionary, salt: String) -> String:
	var opts: Array = cfg().get("frases", {}).get(key, [])
	if opts.is_empty():
		return key
	return sw._fill(str(opts[absi(hash(sw.seed_str + "|mo|" + key + "|" + salt)) % opts.size()]), vars)


# ------------------------------------------------------------------ consulta

func nests() -> Array:
	var out := []
	var ids: Array = d.ninhos.keys()
	ids.sort()
	for id in ids:
		out.append(d.ninhos[id])
	return out


func in_region(rid: String) -> Array:
	return nests().filter(func(n: Dictionary) -> bool: return str(n.regiao) == rid)


func nest(id: String) -> Dictionary:
	return d.ninhos.get(id, {})


## Quantos bichos o lugar sustenta (bioma; metade fora do habitat da espécie).
func capacity(n: Dictionary) -> float:
	var bio := str(sw.s.region(str(n.regiao)).get("bioma", ""))
	var cap := float(cfg().get("capacidade_bioma", {}).get(bio, cfg().get("capacidade_padrao", 8)))
	var hab: Array = _sp(n).get("habitat", [])
	if not hab.is_empty() and not bio in hab:
		cap *= float(cfg().get("fora_do_habitat", 0.7))
	return maxf(2.0, cap)


## Força de um bicho da espécie, na mesma régua de SocialWeb.strength.
func creature_strength(sp: Dictionary) -> float:
	var p: Dictionary = sp.get("propriedades", {})
	var f := float(p.get("forca", {}).get("base", 20.0))
	var hp := float(p.get("integridade_max", {}).get("base", 200.0))
	var r := float(p.get("resistencia", {}).get("base", 10.0))
	return f * sqrt(maxf(1.0, hp)) * (1.0 + r / 100.0) * (1.0 + 0.5 * float((sp.get("poderes", []) as Array).size()))


## Perigo da região, de 0 a 1 (MO-02): quantos bichos, quão perigosos e com quanta fome.
func danger(rid: String) -> float:
	var x := 0.0
	for n in in_region(rid):
		if _sp(n).is_empty():
			continue                    # espécie apagada da biblioteca: o ninho fica parado e não conta
		x += float(n.n) * float(_sp(n).get("perigo", 1.0)) * (0.6 + float(n.get("fome", 0.0))) / 18.0
	return clampf(x, 0.0, 1.0)


static func danger_label(x: float) -> String:
	if x <= 0.0:
		return "sem monstros"
	return "perigo baixo" if x < 0.25 else ("perigo médio" if x < 0.55 else ("perigo alto" if x < 0.85 else "perigo extremo"))


# ------------------------------------------------------------------ pôr e tirar

## Um ninho novo. origem: mao (você pôs) | migracao | natural.
func place(species_id: String, rid: String, count: int = 0, origem: String = "mao") -> Dictionary:
	var sp := Species.get_def(sw.s.registry, species_id)
	if sp.is_empty():
		return {"ok": false, "erro": "espécie inexistente"}
	if not Species.is_beast(sp):
		return {"ok": false, "erro": "%s não é fera: só feras fazem ninho (povos fundam cidades)" % Species.nome(sp)}
	if sw.s.region(rid).is_empty():
		return {"ok": false, "erro": "região inexistente"}
	d.seq = int(d.get("seq", 0)) + 1
	var id := "ninho_%d" % int(d.seq)
	var n := {"id": id, "especie": str(sp.id), "regiao": rid, "n": float(count if count > 0 else int(sp.get("ninho", {}).get("inicial", 5))),
		"fome": 0.2, "desde": sw._dia, "ultimo_ataque": sw._dia, "ultima_cria": sw._dia, "senhor": "", "origem": origem, "ataques": 0, "mortos": 0}
	d.ninhos[id] = n
	if origem != "migracao":
		sw.chron("ninho", _line("ninho_surge", _vars(n), id), [], rid, {"ninho": id, "especie": str(sp.id)})
	return {"ok": true, "id": id}


func remove(id: String) -> void:
	d.ninhos.erase(id)


# ------------------------------------------------------------------ bestiário (MO-03)

## Alguém viu a criatura: a página do bestiário abre (primeira vez) ou ganha mais um encontro.
## who: instância (você encarnado ou um NPC); "" = só conta.
func see(species_id: String, who: String, rid: String, how: String = "viu") -> bool:
	var b: Dictionary = sw.d.bestiario
	var first := not b.has(species_id)
	if first:
		b[species_id] = {"dia": sw._dia, "por": sw.nome(who) if not who.is_empty() else "", "por_inst": who, "onde": rid, "encontros": 0, "ataques": 0, "abatidos": 0, "sabe": []}
		if not who.is_empty():
			var sp := Species.get_def(sw.s.registry, species_id)
			sw.chron("bestiario", _line("bestiario", {"quem": sw.nome(who), "plural": Species.plural(sp), "lugar": sw.place_name(rid)}, species_id), [who], rid, {"especie": species_id})
	var e: Dictionary = b[species_id]
	e.encontros = int(e.get("encontros", 0)) + 1
	match how:
		"ataque": e.ataques = int(e.get("ataques", 0)) + 1
		"abateu": e.abatidos = int(e.get("abatidos", 0)) + 1
	# O que já se sabe cresce com os encontros: onde vive, como ataca, quão perigosa é.
	var know: Array = e.get("sabe", [])
	for step in [["habitat", 1], ["golpes", 2], ["ninho", 3], ["perigo", 4], ["fraqueza", 6]]:
		if int(e.encontros) >= int(step[1]) and not str(step[0]) in know:
			know.append(str(step[0]))
	e.sabe = know
	return first


func bestiary() -> Array:
	var out := []
	var ids: Array = sw.d.bestiario.keys()
	ids.sort()
	for id in ids:
		var e: Dictionary = (sw.d.bestiario[id] as Dictionary).duplicate(true)
		var sp := Species.get_def(sw.s.registry, str(id))
		e.especie = str(id)
		e.nome = Species.nome(sp) if not sp.is_empty() else "criatura desconhecida"
		e.texto = bestiary_text(str(id))
		out.append(e)
	return out


## A página do bestiário: só o que já se descobriu.
func bestiary_text(species_id: String) -> String:
	var e: Dictionary = sw.d.bestiario.get(species_id, {})
	var sp := Species.get_def(sw.s.registry, species_id)
	if e.is_empty() or sp.is_empty():
		return ""
	var an := Species.anatomy(str(sp.get("anatomia", "")))
	var parts := PackedStringArray()
	parts.append("%s (%s). Visto pela primeira vez no dia %d%s." % [Species.nome(sp), str(an.get("rotulo", "?")).to_lower(), int(e.dia),
		" por %s" % str(e.por) if not str(e.get("por", "")).is_empty() else ""])
	var know: Array = e.get("sabe", [])
	if "habitat" in know:
		var hab: Array = sp.get("habitat", [])
		parts.append("Vive em: %s." % (", ".join(PackedStringArray(hab)) if not hab.is_empty() else "qualquer lugar"))
	if "golpes" in know:
		parts.append("Ataca com: %s." % ", ".join(PackedStringArray((an.get("golpes", []) as Array).map(func(g: Dictionary) -> String: return str(g.get("rotulo", g.get("id", "")))))))
	if "ninho" in know:
		parts.append("Faz %s; %s." % [str(sp.get("ninho", {}).get("rotulo", "ninho")), str(Species.rules().get("reproducoes", {}).get(str(sp.get("reproducao", {}).get("tipo", "")), "")).to_lower()])
	if "perigo" in know:
		parts.append("Perigo: %s." % ("baixo" if float(sp.get("perigo", 1.0)) < 0.9 else ("médio" if float(sp.get("perigo", 1.0)) < 1.5 else "alto")))
	if "fraqueza" in know:
		parts.append("Aguenta cerca de %d de dano; resistência %d." % [int(sp.get("propriedades", {}).get("integridade_max", {}).get("base", 200)), int(sp.get("propriedades", {}).get("resistencia", {}).get("base", 10))])
	var miss := 5 - know.size()
	if miss > 0:
		parts.append("(%d coisa(s) ainda por descobrir: mais encontros revelam.)" % miss)
	parts.append("Encontros: %d • ataques a povoados: %d • abatidos: %d." % [int(e.encontros), int(e.get("ataques", 0)), int(e.get("abatidos", 0))])
	return " ".join(parts)


# ------------------------------------------------------------------ o passo do dia

func step(days: int) -> void:
	rng.seed = absi(hash("%s|mo|%d" % [sw.seed_str, sw._dia]))
	var c := cfg()
	var weekly := (sw._dia % 7) < days or days >= 7
	_repair_tamed()
	if weekly:
		_spawn_natural(days)
	for n in nests():
		if not d.ninhos.has(str(n.id)):
			continue
		var sp := _sp(n)
		if sp.is_empty():
			continue                    # a espécie saiu da biblioteca: o ninho fica parado até ela voltar
		var cap := capacity(n)
		# Reprodução (da espécie): cresce até o que o lugar sustenta.
		var rep: Dictionary = sp.get("reproducao", {})
		if str(rep.get("tipo", "ninhada")) != "nenhuma":
			var litter: Array = rep.get("filhotes", [2, 4])
			var per_day := (float(litter[0]) + float(litter[litter.size() - 1])) * 0.25 / maxf(20.0, float(rep.get("intervalo_dias", 160)))
			var before := int(n.n)
			n.n = float(n.n) + float(n.n) * per_day * float(days) * maxf(0.0, 1.0 - float(n.n) / (cap * 1.3))
			if int(n.n) >= before + 3 and sw._dia - int(n.get("aviso_cresce", -9999)) > 120:
				n.aviso_cresce = sw._dia
				sw.chron("monstros", _line("cresce", _vars(n), str(n.id) + str(sw._dia)), [], str(n.regiao), {"ninho": str(n.id)})
		# Fome: quanto mais cheio o lugar, mais depressa (herbívoro não ataca por fome).
		var load := float(n.n) / cap
		if str(sp.get("dieta", "carnivoro")) != "herbivoro":
			n.fome = clampf(float(n.fome) + float(c.get("fome_por_dia", 0.012)) * float(days) * (load - 0.35), 0.0, 1.2)
		# Migração: lotou, uma parte vai embora fazer ninho em outro lugar.
		if load > float(c.get("migrar_acima", 1.15)) and float(n.n) >= float(c.get("min_migrar", 3)) * 2.0:
			_migrate(n)
		# Ataque à vila (fome, lotação ou a mando de alguém).
		var people := _people(str(n.regiao))
		var lord := str(n.get("senhor", ""))
		if not lord.is_empty() and not sw._alive_set.has(lord):
			n.senhor = ""
			lord = ""
		var wait := int(c.get("espera_ataque_dias", 45)) / (2 if not lord.is_empty() else 1)
		if not people.is_empty() and sw._dia - int(n.ultimo_ataque) >= wait \
				and (float(n.fome) >= float(c.get("fome_ataque", 0.55)) or load >= float(c.get("lotado_ataque", 0.9)) or not lord.is_empty()):
			_raid(n, people)
		elif people.is_empty() and float(n.fome) >= 1.1:
			n.n = float(n.n) * pow(0.985, float(days))    # sem o que comer, definha
		if float(n.n) < 1.0:
			sw.chron("monstros", _line("definha", _vars(n), str(n.id)), [], str(n.regiao), {"ninho": str(n.id)})
			d.ninhos.erase(str(n.id))
			continue
		if weekly:
			_week(n, days)


## Bicho domado que perdeu a marca (universos gravados até a 0.9.16, P-337): a lista de domados a devolve.
func _repair_tamed() -> void:
	for k in d.get("domados", {}):
		var rec: Dictionary = sw.s.instances().get(str(k), {})
		if not rec.is_empty() and not bool(rec.get("bicho", false)):
			rec.bicho = true
			rec.dono = str(d.domados[k].get("dono", ""))


func spawn_rate_name() -> String:
	var r: Variant = sw.rule("ninhos")
	return str(r) if r != null and cfg().get("surgir", {}).get("regra", {}).has(str(r)) else "nunca"


## Ninhos que aparecem sozinhos (regra "ninhos" do universo): uma fera cujo habitat é o bioma do
## lugar, onde ainda não há ninho. Nada aparece com a regra em "nunca" (o padrão dos universos antigos).
func _spawn_natural(days: int) -> void:
	var sc: Dictionary = cfg().get("surgir", {})
	var per_year := float(sc.get("regra", {}).get(spawn_rate_name(), 0.0))
	if sw.s.planet != null:
		per_year *= sw.s.planet.profile().density("criaturas")
	if per_year <= 0.0:
		return
	var regs: Array = sw.s.regions()
	if nests().size() >= int(ceil(float(regs.size()) * float(sc.get("max_universo_por_regiao", 0.6)))):
		return
	if rng.randf() >= per_year * float(maxi(7, days)) / 360.0:
		return
	var free: Array = regs.filter(func(r: Dictionary) -> bool: return in_region(str(r.id)).size() < int(sc.get("max_por_regiao", 1)))
	if free.is_empty():
		return
	var reg: Dictionary = free[rng.randi() % free.size()]
	var bio := str(reg.get("bioma", ""))
	var fit: Array = Species.all(sw.s.registry).filter(func(sp: Dictionary) -> bool:
		return Species.is_beast(sp) and str(sp.get("nivel", "")) != "tita" and bio in (sp.get("habitat", []) as Array))
	if fit.is_empty():
		return
	fit.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
	var sp: Dictionary = fit[rng.randi() % fit.size()]
	var r := place(str(sp.id), str(reg.id), 0, "migracao")
	if bool(r.get("ok", false)):
		var n := nest(str(r.id))
		n.origem = "natural"
		sw.chron("ninho", _line("ninho_natural", _vars(n), str(r.id)), [], str(reg.id), {"ninho": str(r.id), "especie": str(sp.id)})


## Gente do lugar (que está em casa, fora da cena de corpo inteiro).
func _people(rid: String) -> Array:
	var out := []
	for x in sw._by_region.get(rid, []):
		if bool(sw._phys.get(str(x), false)):
			out.append(str(x))
	out.sort()
	return out


func _migrate(n: Dictionary) -> void:
	var sp := _sp(n)
	var hab: Array = sp.get("habitat", [])
	var best := ""
	var best_score := -1.0e9
	for r in sw.s.regions():
		var rid := str(r.get("id", ""))
		if rid == str(n.regiao):
			continue
		var score := 0.0
		if hab.is_empty() or str(r.get("bioma", "")) in hab:
			score += 2.0
		for o in in_region(rid):
			score -= 1.0 + (3.0 if str(o.especie) == str(n.especie) else 0.0)
		score += float(absi(hash(sw.seed_str + rid + str(n.id))) % 100) / 200.0
		if score > best_score:
			best_score = score
			best = rid
	if best.is_empty():
		n.n = capacity(n)                # não há para onde ir: o excesso morre
		return
	var part := floorf(float(n.n) * float(cfg().get("migrar_parte", 0.4)))
	if part < float(cfg().get("min_migrar", 3)):
		return
	n.n = float(n.n) - part
	var r2 := place(str(n.especie), best, int(part), "migracao")
	if bool(r2.ok):
		sw.chron("monstros", _line("migra", _vars(n, {"destino": sw.place_name(best)}), str(n.id) + best), [], str(n.regiao), {"ninho": str(r2.id), "destino": best})


## O ataque: a força do bando contra quem defende o lugar. Crianças se escondem; quem você
## encarna e os seus personagens (AUTORAIS) não morrem por trás.
func _raid(n: Dictionary, people: Array) -> void:
	var c := cfg()
	var sp := _sp(n)
	var rid := str(n.regiao)
	var lord := str(n.get("senhor", ""))
	var pack := minf(float(n.n), 8.0)
	var atk := pack * creature_strength(sp) * float(sp.get("perigo", 1.0))
	var defenders := people.filter(func(x: String) -> bool: return sw.can_fight(x) and sw.age(x) < 70.0 and x != lord)
	defenders.sort_custom(func(a: String, b: String) -> bool:
		return sw.strength(a) > sw.strength(b) if sw.strength(a) != sw.strength(b) else a < b)
	if defenders.size() > 6:
		defenders.resize(6)
	var def := 0.0
	for x in defenders:
		def += sw.strength(str(x))
	var r := atk * rng.randf_range(0.7, 1.3) / maxf(1.0, atk * 1.0 + def)
	var losses: Array = c.get("perdas_ataque", [0.15, 0.4])
	var dead_m := clampi(int(round(pack * lerpf(float(losses[1]), float(losses[0]), r))), 0 if r > 0.75 else 1, int(n.n))
	n.n = float(n.n) - float(dead_m)
	n.mortos = int(n.get("mortos", 0)) + dead_m
	n.ultimo_ataque = sw._dia
	n.ataques = int(n.get("ataques", 0)) + 1
	n.fome = clampf(float(n.fome) - (0.5 if r > 0.4 else 0.2), 0.0, 1.2)
	var hurt := defenders.slice(0, clampi(int(round(r * 4.0)), 0, defenders.size()))
	var killed := []
	if bool(sw.rule("mortes")) and r > 0.5:
		var cand := people.filter(func(x: String) -> bool:
			return sw.can_fight(x) and x != lord and sw.s.instance_origin(x) != "autoral" and x != sw.s.player_iid())
		cand.sort_custom(func(a: String, b: String) -> bool:
			return sw.strength(a) < sw.strength(b) if sw.strength(a) != sw.strength(b) else a < b)
		var k := clampi(int(round((r - 0.5) * 4.0)), 0, int(c.get("max_vitimas", 2)))
		for i in mini(k, cand.size()):
			if rng.randf() < 0.7:
				killed.append(str(cand[i]))
	var res := ""
	var names := PackedStringArray()
	for v in killed:
		names.append(sw.nome(str(v)))
	var baixas := "" if dead_m <= 0 else " (%s)" % ("1 bicho a menos" if dead_m == 1 else "%d bichos a menos" % dead_m)
	if not killed.is_empty():
		res = _line("res_morte", {"vitimas": " e ".join(names), "nao_resistiu": "não resistiu" if killed.size() == 1 else "não resistiram", "baixas": baixas}, str(n.id) + "m")
	elif not hurt.is_empty():
		res = _line("res_ferido", {"feridos_txt": "1 morador ficou ferido" if hurt.size() == 1 else "%d moradores ficaram feridos" % hurt.size(), "baixas": baixas}, str(n.id) + "f")
	else:
		res = _line("res_repelido", {"baixas": baixas}, str(n.id) + "r")
	var key := "ataque_mando" if not lord.is_empty() else "ataque"
	var who: Array = hurt.duplicate()
	if not lord.is_empty():
		who.append(lord)
	var e := sw.chron("ataque_monstros", _line(key, _vars(n, {"resultado": res, "senhor": sw.nome(lord)}), str(n.id) + str(sw._dia)), who, rid,
		{"ninho": str(n.id), "especie": str(n.especie), "feridos": hurt.size(), "mortes": killed.size(), "destaque": not killed.is_empty()})
	var prev := sw._cause
	sw._cause = str(e.get("texto", ""))
	for v in killed:
		sw.kill(str(v), "", ", num ataque de %s" % Species.plural(sp), rid)
	sw._cause = prev
	# Quem defendeu viu a criatura de perto (bestiário) e guarda o feito e o medo.
	for x in defenders:
		if sw._alive_set.has(str(x)):
			see(str(n.especie), str(x), rid, "ataque" if str(x) == str(defenders[0]) else "viu")
			sw.deed(str(x), "defendeu_ataque", {"b": Species.plural(sp), "lugar": sw.place_name(rid)})
	if not lord.is_empty():
		for x in people:
			if sw._alive_set.has(str(x)) and str(x) != lord:
				sw.change(str(x), lord, {"medo": 6.0, "ressentimento": 5.0})
	if float(n.n) < 1.0:
		var top := str(defenders[0]) if not defenders.is_empty() else ""
		sw.chron("monstros", _line("limpo", _vars(n, {"heroi": sw.nome(top) if not top.is_empty() else "o povo do lugar"}), str(n.id) + "fim"), [top] if not top.is_empty() else [], rid, {"ninho": str(n.id)})
		d.ninhos.erase(str(n.id))


## Uma vez por semana: heróis caçam o ninho que já atacou; vilões dobram o bando; gente paciente doma.
func _week(n: Dictionary, days: int) -> void:
	var c := cfg()
	var rid := str(n.regiao)
	var sp := _sp(n)
	var weeks := maxi(1, days / 7)
	var cs := creature_strength(sp) * float(sp.get("perigo", 1.0))
	for x in _people(rid):
		if not d.ninhos.has(str(n.id)):
			return
		if not sw.can_fight(x) or x == sw.s.player_iid() or not sw._full.has(x):
			continue
		var tr := sw.traits(x)
		var st := sw.strength(x)
		if sw.plans.is_villain(x):
			# MO-04: o vilão forte o bastante põe o bando a seu serviço.
			if str(n.get("senhor", "")).is_empty() and st >= cs * 2.0 and rng.randf() < 1.0 - pow(0.88, float(weeks)):
				n.senhor = x
				sw.chron("monstros", _line("senhor", _vars(n, {"senhor": sw.nome(x)}), str(n.id) + x), [x], rid, {"ninho": str(n.id), "destaque": true})
				sw.deed(x, "dobrou_monstros", {"b": Species.plural(sp)})
			continue
		var hero := sw.plans.is_hero(x) or float(tr.dev) >= 0.6
		if hero and int(n.get("ataques", 0)) > 0 and st >= cs * 1.2 and rng.randf() < 1.0 - pow(1.0 - float(c.get("cacada_chance_semana", 0.06)), float(weeks)):
			var kills := clampi(int(floor(st / maxf(1.0, cs) * rng.randf_range(0.6, 1.2))), 1, mini(3, int(n.n)))   # uma caçada não extingue um bando grande
			n.n = float(n.n) - float(kills)
			n.mortos = int(n.get("mortos", 0)) + kills
			see(str(n.especie), x, rid, "abateu")
			sw.deed(x, "cacou_monstros", {"b": Species.plural(sp), "lugar": sw.place_name(rid)})
			if float(n.n) < 1.0:
				sw.chron("monstros", _line("limpo", _vars(n, {"heroi": sw.nome(x)}), str(n.id) + "fim"), [x], rid, {"ninho": str(n.id), "destaque": true})
				d.ninhos.erase(str(n.id))
				return
			sw.chron("monstros", _line("cacada", _vars(n, {"heroi": sw.nome(x), "n": kills}), str(n.id) + x + str(sw._dia)), [x], rid, {"ninho": str(n.id)})
		elif float(tr.pac) >= 0.75 and float(tr.agr) < 0.4 and companions_of(x).is_empty() and rng.randf() < 1.0 - pow(0.985, float(weeks)):
			tame(x, str(n.id))


# ------------------------------------------------------------------ domar (MO-04)

func companions_of(iid: String) -> Array:
	var out := []
	for k in d.domados:
		if str(d.domados[k].get("dono", "")) == iid and sw.s.instances().has(str(k)) and str(sw.s.instances()[k].get("estado", "ativo")) != "morto":
			out.append(str(k))
	out.sort()
	return out


func tame_chance(iid: String, nest_id: String) -> float:
	var n := nest(nest_id)
	if n.is_empty():
		return 0.0
	var tr := sw.traits(iid)
	var ease := float(tr.pac) * 0.6 + (1.0 - float(tr.agr)) * 0.2 + clampf(sw.strength(iid) / maxf(1.0, creature_strength(_sp(n)) * 2.0), 0.0, 1.0) * 0.3
	return clampf(ease - 0.2 * (float(_sp(n).get("perigo", 1.0)) - 1.0) - float(n.get("fome", 0.0)) * 0.2, 0.05, 0.95)


## Alguém tenta domar um bicho do ninho. Deu certo: o bicho vira uma instância do universo, ligada
## a quem domou (o mesmo vínculo de invocador das invocações: segue e luta ao lado). Errou: sai ferido.
func tame(iid: String, nest_id: String) -> Dictionary:
	var n := nest(nest_id)
	if n.is_empty() or not sw.s.instances().has(iid):
		return {"ok": false, "erro": "não há o que domar"}
	if not sw.can_fight(iid):
		return {"ok": false, "erro": "criança não chega perto de monstro"}
	var rid := str(n.regiao)
	if str(sw.s.instances()[iid].get("regiao", "")) != rid:
		return {"ok": false, "erro": "%s não está em %s" % [sw.nome(iid), sw.place_name(rid)]}
	var sp := _sp(n)
	var fem := str(sw.s.instances()[iid].get("def", {}).get("identidade", {}).get("genero", "")) == "f"
	see(str(n.especie), iid, rid)
	var roll := float(absi(hash("%s|domar|%s|%s|%d" % [sw.seed_str, iid, nest_id, sw._dia])) % 1000) / 1000.0
	if roll >= tame_chance(iid, nest_id):
		sw.chron("monstros", _line("domar_falhou", {"quem": sw.nome(iid), "um": Species.um(sp), "especie": Species.nome(sp).to_lower(), "o": "a" if fem else "o"}, iid + nest_id + str(sw._dia)), [iid], rid, {"ninho": nest_id})
		return {"ok": false, "erro": "%s tentou e saiu ferid%s: tente de novo outro dia" % [sw.nome(iid), "a" if fem else "o"], "tentou": true}
	var cname := "%s de %s" % [Species.nome(sp), sw.nome(iid).split(" ")[0]]
	var def := Species.creature_def(sp, absi(hash(sw.seed_str + iid + nest_id)), {"nome": cname, "tags": ["domado"]})
	def.id = ForjaUUID.v4()
	def.descricao = "%s domado por %s perto de %s." % [Species.nome(sp), sw.nome(iid), sw.place_name(rid)]
	var team := int(sw.s.instances()[iid].get("equipe", 0))
	var cid := sw.s.add_instance(def, rid, Vector3(2.0, 0.0, 2.0), team, true)
	if cid.is_empty():
		return {"ok": false, "erro": "não foi possível"}
	var rec: Dictionary = sw.s.instances()[cid]
	rec.bicho = true
	rec.dono = iid
	rec.importante = false
	d.domados[cid] = {"dono": iid, "especie": str(n.especie), "dia": sw._dia}
	n.n = float(n.n) - 1.0
	sw.chron("domou", _line("domou", {"quem": sw.nome(iid), "um": Species.um(sp), "especie": Species.nome(sp).to_lower(), "lugar": sw.place_name(rid), "ele": "ele" if not fem else "ela", "o": "a" if fem else "o"}, iid + cid), [iid], rid, {"bicho": cid, "especie": str(n.especie)})
	sw.deed(iid, "domou", {"b": Species.um(sp) + " " + Species.nome(sp).to_lower()})
	if float(n.n) < 1.0:
		d.ninhos.erase(nest_id)
	return {"ok": true, "bicho": cid}


## O bicho domado anda com o dono: muda de região junto (chamado quando alguém chega a um lugar).
func follow_owner(owner: String, rid: String) -> void:
	for c in companions_of(owner):
		var rec: Dictionary = sw.s.instances()[c]
		if not rec.has("viagem"):
			rec.regiao = rid
			rec.erase("mundo")


# ------------------------------------------------------------------ de corpo inteiro

## Um bicho do ninho caiu na cena (você ou alguém ao vivo o abateu).
func live_kill(nest_id: String, by: String) -> void:
	var n := nest(nest_id)
	if n.is_empty():
		return
	n.n = float(n.n) - 1.0
	n.mortos = int(n.get("mortos", 0)) + 1
	if not by.is_empty():
		see(str(n.especie), by, str(n.regiao), "abateu")
		sw.deed(by, "cacou_monstros", {"b": Species.plural(_sp(n)), "lugar": sw.place_name(str(n.regiao))})
	if float(n.n) < 1.0:
		sw.chron("monstros", _line("limpo", _vars(n, {"heroi": sw.nome(by) if not by.is_empty() else "alguém"}), nest_id + "fim"), [by] if not by.is_empty() else [], str(n.regiao), {"ninho": nest_id, "destaque": true})
		d.ninhos.erase(nest_id)
