class_name RelationsView
extends RefCounted
## A aba "Relações" de uma pessoa (VS-14): o que ela sente, o que sabe (com data e fonte) e no que
## acredita. Com `truth` (olhar de criador) aparece também a verdade: o que sentem por ela, os
## segredos dela e, no que ela ouviu, o que é falso.

const NAMES := {"afeto": "afeto", "atracao": "atração", "confianca": "confiança", "ressentimento": "mágoa", "admiracao": "admiração", "medo": "medo"}


static func _lbl(box: Container, t: String, size: int = 13, c: Color = Style.TEXT) -> Label:
	var l := Style.label(t, size, c)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(l)
	return l


static func fill(box: Container, sw: SocialWeb, iid: String, truth: bool) -> void:
	var r := sw.relations_report(iid, truth)
	ForgeCommon.section(box, "O que %s sente" % r.nome)
	if (r.sente as Array).is_empty():
		_lbl(box, "Nada forte por ninguém, por enquanto.", 12, Style.TEXT_DIM)
	for t in r.sente:
		var parts := []
		for k in NAMES:
			if float(t.valores[k]) >= 5.0:
				parts.append("%s %d" % [NAMES[k], int(t.valores[k])])
		_lbl(box, "%s %s%s — %s" % [str(t.rotulo), str(t.nome), " (†)" if bool(t.morto) else "", ", ".join(parts)], 13,
			Style.WARN if str(t.rotulo) in ["odeia", "rival de", "guarda mágoa de", "teme", "desconfia de"] else Style.TEXT)
	if not (r.formais as Array).is_empty() or not (r.promessas as Array).is_empty():
		ForgeCommon.section(box, "Laços, juramentos e promessas")
		for f in r.formais:
			_lbl(box, str(f).substr(0, 1).to_upper() + str(f).substr(1), 13)
		for p in r.promessas:
			_lbl(box, str(p).substr(0, 1).to_upper() + str(p).substr(1), 13, Style.GOLD)
	ForgeCommon.section(box, "O que %s sabe (viu ou ouviu dizer)" % r.nome)
	if (r.sabe as Array).is_empty():
		_lbl(box, "Nada digno de nota.", 12, Style.TEXT_DIM)
	for m in r.sabe:
		_lbl(box, "dia %d — %s: %s (%s)" % [int(m.dia), str(m.quem), str(m.texto), str(m.fonte)], 12)
	ForgeCommon.section(box, "No que acredita (o que chegou aos ouvidos)")
	if (r.acredita as Array).is_empty():
		_lbl(box, "Nenhum rumor chegou até aqui.", 12, Style.TEXT_DIM)
	for b in r.acredita:
		if truth and bool(b.get("falso", false)):
			_lbl(box, "dia %d — acredita que %s. FALSO: a verdade é que %s." % [int(b.dia), str(b.acredita), str(b.verdade)], 12, Style.WARN)
		elif truth:
			_lbl(box, "dia %d — %s (é verdade)" % [int(b.dia), str(b.acredita)], 12)
		else:
			_lbl(box, "dia %d — %s" % [int(b.dia), str(b.acredita)], 12)
	if truth:
		ForgeCommon.section(box, "A verdade (só você, criador, vê)")
		if (r.sentem as Array).is_empty() and (r.segredos as Array).is_empty():
			_lbl(box, "Ninguém sente nada forte por %s, e não há segredos." % r.nome, 12, Style.TEXT_DIM)
		for o in r.sentem:
			_lbl(box, "%s %s %s" % [str(o.nome), str(o.rotulo), r.nome], 12)
		for sc in r.segredos:
			_lbl(box, "Segredo: %s %s" % [r.nome, str(sc)], 12, Style.GOLD)
