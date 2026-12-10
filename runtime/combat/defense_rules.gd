class_name DefenseRules
extends RefCounted
## Resistências, imunidades e absolutos POR DOMÍNIO (Anexo VII, §231).
##
## Uma defesa diz exatamente a que se aplica (domínio) e o que faz (efeito):
##   {"dominio": {"tipo_dano": "fogo"} | {"natureza": "mental"} | {"elemento": "gelo"} |
##               {"etiqueta": "veneno"} | {"poder": "<id>"} | {"todos": true},
##    "efeito": "imune" | "resistir" | "vulneravel" | "absorver" | "converter" | "inverter" |
##              "refletir" | "desviar" | "atravessar" (intangível: nada acontece e o projétil segue),
##    "fator": 0.5, "para": "impacto" (converter), "recurso": "energia" (absorver),
##    "absoluto": false, "condicao": {"estado": "molhado"} | {"sem_estado": …} |
##                {"propriedade": "foco", "min": 20} | {"chance": 0.4} (sorteio do mundo, repetível),
##    "nome": "pele de brasa"}
## Imune a fogo NÃO é imune ao impacto de uma explosão de fogo: o dano composto chega em partes
## (`componentes_dano`), e cada parte só encontra as defesas do domínio dela.
##
## Absolutos: ataque absoluto ignora defesas comuns; defesa absoluta ignora ataques comuns.
## Absoluto contra absoluto segue a regra do universo `conflito_absolutos`
## ("defesa" | "ataque" | "autoridade" | "indeterminado", padrão indeterminado) — nunca a ordem
## de criação nem o acaso. Indeterminado = nada acontece e o criador recebe um diagnóstico.

const EFEITOS := ["imune", "resistir", "vulneravel", "absorver", "converter", "inverter", "refletir", "desviar", "atravessar"]


## Defesas ativas da entidade: as da definição + as temporárias (op.defesa).
static func of(e: EntityState) -> Array:
	var out: Array = (e.def.get("defesas", []) as Array).duplicate()
	for d in e.memory.get("defesas_temp", []):
		out.append(d)
	return out


static func matches(dom: Dictionary, info: Dictionary) -> bool:
	if bool(dom.get("todos", false)):
		return true
	if dom.has("tipo_dano") and str(dom.tipo_dano) == str(info.get("tipo_dano", "")):
		return true
	if dom.has("natureza") and str(dom.natureza) == str(info.get("natureza", "")):
		return true
	if dom.has("elemento") and str(dom.elemento) != "" and str(dom.elemento) == str(info.get("elemento", "")):
		return true
	if dom.has("etiqueta") and str(dom.etiqueta) in info.get("etiquetas", []):
		return true
	if dom.has("poder") and str(dom.poder) == str(info.get("poder", "")):
		return true
	return false


static func condition_ok(e: EntityState, cond: Dictionary, rng: RandomNumberGenerator = null) -> bool:
	if cond.is_empty():
		return true
	if cond.has("chance"):
		var roll := rng.randf() if rng != null else 0.0
		if roll >= clampf(float(cond.chance), 0.0, 1.0):
			return false
	if cond.has("estado") and not e.statuses.has(str(cond.estado)):
		return false
	if cond.has("sem_estado") and e.statuses.has(str(cond.sem_estado)):
		return false
	if cond.has("propriedade"):
		var k := str(cond.propriedade)
		if not e.props.has(k):
			return false
		var v := e.props.num(k)
		if cond.has("min") and v < float(cond.min):
			return false
		if cond.has("max") and v > float(cond.max):
			return false
	return true


## Defesas que valem contra este ataque (domínio, condição e absolutos já resolvidos).
## Devolve {"defesas": [...], "indeterminado": bool, "motivo": String}.
static func applicable(e: EntityState, info: Dictionary, src: EntityState, rules: Dictionary, rng: RandomNumberGenerator = null) -> Dictionary:
	var out := []
	var indet := false
	var why := ""
	var atk_abs := bool(info.get("absoluto", false))
	for d in of(e):
		var dd: Dictionary = d
		if not matches(dd.get("dominio", {}), info) or not condition_ok(e, dd.get("condicao", {}), rng):
			continue
		var def_abs := bool(dd.get("absoluto", false))
		if atk_abs and not def_abs:
			why = "ataque absoluto ignora %s" % dd.get("nome", dd.get("efeito", "defesa"))
			continue
		if atk_abs and def_abs:
			match str(rules.get("conflito_absolutos", "indeterminado")):
				"defesa":
					out.append(dd)
					why = "absoluto contra absoluto: a regra do universo dá a vez à defesa"
				"ataque":
					why = "absoluto contra absoluto: a regra do universo dá a vez ao ataque"
				"autoridade":
					var aa := src.props.num("autoridade") if src != null and src.props.has("autoridade") else 0.0
					var ad := e.props.num("autoridade") if e.props.has("autoridade") else 0.0
					if ad > aa:
						out.append(dd)
						why = "absoluto contra absoluto: maior autoridade da defesa (%.0f × %.0f)" % [ad, aa]
					elif aa > ad:
						why = "absoluto contra absoluto: maior autoridade do ataque (%.0f × %.0f)" % [aa, ad]
					else:
						indet = true
						why = "absoluto contra absoluto com a mesma autoridade (%.0f): indeterminado" % aa
				_:
					indet = true
					why = "absoluto contra absoluto sem regra de precedência no universo: indeterminado"
			continue
		out.append(dd)
	return {"defesas": out, "indeterminado": indet, "motivo": why}


## Aplica as defesas a uma quantidade de dano. Devolve {quantidade, tipo, absorvido, cura,
## refletido, motivos[]}. Ordem: converter → imune → inverter → absorver → resistir/vulnerável.
static func apply_to_damage(e: EntityState, amount: float, info: Dictionary, src: EntityState, rules: Dictionary, rng: RandomNumberGenerator = null) -> Dictionary:
	var res := {"quantidade": amount, "tipo": str(info.get("tipo_dano", "")), "absorvido": 0.0, "cura": 0.0, "refletido": 0.0, "motivos": [], "indeterminado": false}
	var ap := applicable(e, info, src, rules, rng)
	if bool(ap.indeterminado):
		res.quantidade = 0.0
		res.indeterminado = true
		(res.motivos as Array).append(ap.motivo)
		return res
	if not str(ap.motivo).is_empty():
		(res.motivos as Array).append(ap.motivo)
	var list: Array = ap.defesas
	for d in list:
		if str(d.get("efeito", "")) == "converter" and not str(d.get("para", "")).is_empty():
			res.tipo = str(d.para)
			(res.motivos as Array).append("%s converte %s em %s" % [d.get("nome", "defesa"), info.get("tipo_dano", "?"), d.para])
			# Depois de converter, valem as defesas do NOVO domínio.
			var info2 := info.duplicate()
			info2.tipo_dano = res.tipo
			for d2 in applicable(e, info2, src, rules, rng).defesas:
				if str(d2.get("efeito", "")) != "converter":
					list.append(d2)
			break
	for d in list:
		var ef := str(d.get("efeito", ""))
		var nm := str(d.get("nome", ef))
		var f := float(d.get("fator", 1.0))
		match ef:
			"imune", "atravessar":
				(res.motivos as Array).append("%s: %s" % [nm, "imune" if ef == "imune" else "o golpe atravessa"])
				res.quantidade = 0.0
				return res
			"inverter":
				res.cura = float(res.quantidade) * f
				res.quantidade = 0.0
				(res.motivos as Array).append("%s: o dano vira cura" % nm)
				return res
			"absorver":
				var take := float(res.quantidade) * clampf(f, 0.0, 1.0)
				res.absorvido = float(res.absorvido) + take
				res.quantidade = float(res.quantidade) - take
				res.recurso = str(d.get("recurso", "energia"))
				(res.motivos as Array).append("%s: absorve %.0f" % [nm, take])
			"refletir":
				var back := float(res.quantidade) * clampf(f, 0.0, 1.0)
				res.refletido = float(res.refletido) + back
				res.quantidade = float(res.quantidade) - back
				(res.motivos as Array).append("%s: devolve %.0f" % [nm, back])
			"resistir":
				res.quantidade = float(res.quantidade) * (1.0 - clampf(f, 0.0, 1.0))
				(res.motivos as Array).append("%s: resiste %.0f%%" % [nm, clampf(f, 0.0, 1.0) * 100.0])
			"vulneravel":
				res.quantidade = float(res.quantidade) * (1.0 + maxf(f, 0.0))
				(res.motivos as Array).append("%s: vulnerável (+%.0f%%)" % [nm, maxf(f, 0.0) * 100.0])
	return res


## Defesa contra uma manifestação que chega (projétil): imune, absorver, refletir ou desviar.
static func against_mass(e: EntityState, m: EnergyMass, rules: Dictionary, rng: RandomNumberGenerator = null) -> Dictionary:
	var info := PowerInteraction.traits(m)
	info.tipo_dano = str(m.power.def.get("tipo_dano", "energia")) if m.power != null else "energia"
	var ap := applicable(e, info, m.owner, rules, rng)
	if bool(ap.indeterminado):
		return {"acao": "indeterminado", "motivo": ap.motivo}
	for d in ap.defesas:
		var ef := str(d.get("efeito", ""))
		if ef in ["imune", "absorver", "refletir", "desviar", "atravessar"]:
			return {"acao": ef, "defesa": d, "motivo": "%s (%s)" % [d.get("nome", ef), ef]}
	return {}


## Uma entidade está protegida de um efeito que não é dano (controle mental, selar, roubar…)?
## Vale imune/atravessar no domínio do efeito, com condição e absolutos.
static func shields_from(e: EntityState, info: Dictionary, src: EntityState, rules: Dictionary, rng: RandomNumberGenerator = null) -> Dictionary:
	var ap := applicable(e, info, src, rules, rng)
	if bool(ap.indeterminado):
		return {"protegido": true, "motivo": ap.motivo}
	for d in ap.defesas:
		if str(d.get("efeito", "")) in ["imune", "atravessar"]:
			return {"protegido": true, "motivo": "%s (%s)" % [d.get("nome", "defesa"), d.get("efeito", "")]}
	return {"protegido": false, "motivo": ap.motivo}

