class_name ActionForms
extends RefCounted
## Formulários de ações e condições SEM JSON (cap. 31 e cap. 32, seção 06). Cada tipo tem uma
## lista de campos; o formulário edita o MESMO dicionário que o EventDirector interpreta.
## Tipos sem formulário ainda caem num campo de dados crus (só nos modos avançado/especialista).
## Usado pela Oficina de Objetos; a Forja de Eventos pode trocar os campos JSON por estes.

## campo: [nome, tipo, padrão, rótulo]. tipos: texto, numero, papel, estado, poder, verbo,
## evento, chave, op, lista_estados, bool, cor, alvo_ajuste, estilo
const ACTION_FIELDS := {
	"anunciar": [["texto", "texto", "Algo aconteceu.", "Texto"], ["estilo", "estilo", "legenda", "Estilo"], ["duracao", "numero", 3.0, "Duração (s)"]],
	"fala": [["quem", "papel", "portador", "Quem fala"], ["texto", "texto", "…", "Fala"]],
	"curar": [["papel", "papel", "portador", "Quem"], ["fracao", "numero", 0.3, "Fração da integridade"]],
	"dano_area": [["papel", "papel", "portador", "Centro em"], ["raio", "numero", 4.0, "Raio (m)"], ["dano", "numero", 60.0, "Dano"],
		["empurrao", "numero", 10.0, "Empurrão"], ["poupar_papel", "papel", "portador", "Poupar"], ["tipo_dano", "texto", "energia", "Tipo de dano"], ["cor", "cor", "#ffd27a", "Cor"]],
	"modificar": [["papel", "papel", "portador", "Quem"], ["chave", "chave", "velocidade", "Propriedade"], ["op", "op", "multiplicar", "Como"],
		["valor", "numero", 1.5, "Valor"], ["duracao", "numero", 10.0, "Duração (s, -1 = sempre)"]],
	"estado": [["papel", "papel", "alvo", "Quem"], ["estado", "estado", "queimando", "Estado"], ["duracao", "numero", 4.0, "Duração (s)"], ["intensidade", "numero", 1.0, "Intensidade"]],
	"ajustar": [["alvo", "alvo_ajuste", "item", "De quem"], ["chave", "chave", "energia", "Propriedade"], ["somar", "numero", 10.0, "Somar"],
		["usar_quantidade", "bool", false, "× valor do momento"]],
	"acionar_poder": [["papel", "papel", "portador", "Quem aciona"], ["verbo", "verbo", "", "Verbo (vazio = o ativo)"]],
	"reviver": [["papel", "papel", "portador", "Quem"], ["fracao", "numero", 0.5, "Fração da integridade"]],
	"quebrar_item": [["motivo", "texto", "usado", "Motivo"]],
	"tremor": [["papel", "papel", "portador", "Onde"], ["intensidade", "numero", 0.4, "Intensidade"], ["duracao", "numero", 0.5, "Duração (s)"]],
	"transformar": [["papel", "papel", "portador", "Quem"], ["forma", "texto", "fera", "Forma"], ["duracao", "numero", 10.0, "Duração (s)"]],
	"variavel": [["nome", "texto", "contador", "Variável"], ["somar", "numero", 1.0, "Somar"]],
	"disparar_evento": [["evento", "evento", "", "Acontecimento"], ["atraso", "numero", 0.0, "Atraso (s)"]],
	"remover": [["papel", "papel", "alvo", "Quem sai de cena"]],
	"evoluir": [["papel", "papel", "eu", "Quem"], ["chave", "chave", "forca", "Propriedade"], ["quantidade", "numero", 1.0, "Progresso"]],
	"maestria": [["papel", "papel", "eu", "Quem"], ["quantidade", "numero", 2.0, "Maestria"]],
	"ganhar_poder": [["papel", "papel", "eu", "Quem"], ["poder", "poder", "base:poder.regeneracao", "Poder"]],
	"perder_poder": [["papel", "papel", "eu", "Quem"], ["poder", "poder", "base:poder.regeneracao", "Poder"]],
	"mudar_potencial": [["papel", "papel", "eu", "Quem"], ["chave", "chave", "forca", "Propriedade"], ["somar", "numero", 50.0, "Somar ao potencial"]],
}

const CONDITION_FIELDS := {
	"sempre": [],
	"item_estado": [["estados", "lista_estados", ["mao", "equipado"], "Onde o item está"]],
	"item_propriedade": [["chave", "chave", "energia", "Propriedade do item"], ["acima", "numero", 10.0, "Acima de"]],
	"propriedade": [["papel", "papel", "portador", "De quem"], ["chave", "chave", "integridade", "Propriedade"], ["fracao_abaixo", "numero", 0.3, "Fração abaixo de"]],
	"perto": [["papel", "papel", "portador", "Perto de quem (vazio = do item)"], ["tag", "texto", "vilao", "Etiqueta"], ["raio", "numero", 5.0, "Raio (m)"]],
	"papel_tem": [["papel", "papel", "portador", "Quem"], ["tag", "texto", "heroi", "Etiqueta"]],
	"variavel": [["nome", "texto", "contador", "Variável"], ["acima", "numero", 0.0, "Acima de"]],
	"maestria": [["papel", "papel", "eu", "De quem"], ["poder", "poder", "", "Poder (vazio = qualquer)"], ["acima", "numero", 50.0, "Acima de"]],
	"e": [], "ou": [], "nao": [],
}

const ROLES_ITEM := ["portador", "alvo", "dono", "corpo"]
const STYLES := ["legenda", "titulo", "alerta"]
const OPS := ["multiplicar", "somar"]
const ITEM_STATES := ["mundo", "mao", "inventario", "equipado", "recipiente"]


static func new_action(kind: String) -> Dictionary:
	var a := {"acao": kind}
	for f in ACTION_FIELDS.get(kind, []):
		a[f[0]] = f[2] if typeof(f[2]) != TYPE_ARRAY else (f[2] as Array).duplicate()
	return a


static func new_condition(kind: String) -> Dictionary:
	var c := {"tipo": kind}
	for f in CONDITION_FIELDS.get(kind, []):
		c[f[0]] = f[2] if typeof(f[2]) != TYPE_ARRAY else (f[2] as Array).duplicate()
	if kind in ["e", "ou"]:
		c.condicoes = [{"tipo": "sempre"}]
	if kind == "nao":
		c.condicao = {"tipo": "sempre"}
	return c


## Uma ação editável: tipo + campos. on_change é chamado depois de cada mudança (já aplicada em "a").
## before é chamado ANTES de cada mudança (checkpoint de desfazer).
static func action_editor(a: Dictionary, roles: Array, before: Callable, on_change: Callable, on_remove: Callable, ctx: Dictionary = {}) -> VBoxContainer:
	var box := VBoxContainer.new()
	var top := HBoxContainer.new()
	var kinds := ActionForms.ACTION_FIELDS.keys()
	var cur := str(a.get("acao", ""))
	if not cur in kinds:
		kinds.append(cur)
	var ob := OptionButton.new()
	for k in kinds:
		ob.add_item(str(k))
		if k == cur:
			ob.select(ob.item_count - 1)
	ob.tooltip_text = _help_text("acoes", cur)
	ob.item_selected.connect(func(i: int) -> void:
		before.call()
		var fresh := new_action(str(kinds[i]))
		a.clear()
		a.merge(fresh)
		on_change.call())
	top.add_child(Style.label("Ação", 13, Style.TEXT_DIM))
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(ob)
	top.add_child(Style.button("✕", on_remove, 28))
	box.add_child(top)
	var fields: Array = ACTION_FIELDS.get(cur, [])
	if fields.is_empty() and not ACTION_FIELDS.has(cur):
		box.add_child(_raw(a, before, on_change, ctx))
	for f in fields:
		box.add_child(_field(a, f, roles, before, on_change, ctx))
	return box


## Condição com E/OU/NÃO aninhados.
static func condition_editor(c: Dictionary, roles: Array, before: Callable, on_change: Callable, ctx: Dictionary = {}, depth: int = 0) -> VBoxContainer:
	var box := VBoxContainer.new()
	var top := HBoxContainer.new()
	if depth > 0:
		var pad := Control.new()
		pad.custom_minimum_size.x = 18 * depth
		top.add_child(pad)
	var kinds := CONDITION_FIELDS.keys()
	var cur := str(c.get("tipo", "sempre"))
	if not cur in kinds:
		kinds.append(cur)
	var ob := OptionButton.new()
	for k in kinds:
		ob.add_item({"e": "E (todas)", "ou": "OU (alguma)", "nao": "NÃO"}.get(k, str(k)))
		if k == cur:
			ob.select(ob.item_count - 1)
	ob.tooltip_text = _help_text("condicoes", cur)
	ob.item_selected.connect(func(i: int) -> void:
		before.call()
		var fresh := new_condition(str(kinds[i]))
		c.clear()
		c.merge(fresh)
		on_change.call())
	top.add_child(Style.label("Condição" if depth == 0 else "•", 13, Style.TEXT_DIM))
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(ob)
	box.add_child(top)
	if cur in ["e", "ou"]:
		var subs: Array = c.get("condicoes", [])
		for i in subs.size():
			var sub: Dictionary = subs[i]
			box.add_child(condition_editor(sub, roles, before, on_change, ctx, depth + 1))
		var h := HBoxContainer.new()
		h.add_child(Style.button("+ condição", func() -> void:
			before.call()
			subs.append({"tipo": "sempre"})
			c.condicoes = subs
			on_change.call(), 28))
		if subs.size() > 1:
			h.add_child(Style.button("− última", func() -> void:
				before.call()
				subs.pop_back()
				on_change.call(), 28))
		box.add_child(h)
	elif cur == "nao":
		if typeof(c.get("condicao")) != TYPE_DICTIONARY:
			c.condicao = {"tipo": "sempre"}
		box.add_child(condition_editor(c.condicao, roles, before, on_change, ctx, depth + 1))
	elif not CONDITION_FIELDS.has(cur):
		box.add_child(_raw(c, before, on_change, ctx))
	else:
		for f in CONDITION_FIELDS[cur]:
			box.add_child(_field(c, f, roles, before, on_change, ctx))
	return box


static func _help_text(group: String, k: String) -> String:
	var d: Dictionary = HelpIndex.data().get(group, {}).get(k, {})
	return str(d.get("texto", k)) if typeof(d) == TYPE_DICTIONARY else k


static func _field(d: Dictionary, f: Array, roles: Array, before: Callable, on_change: Callable, ctx: Dictionary) -> Control:
	var key := str(f[0])
	var kind := str(f[1])
	var h := HBoxContainer.new()
	var l := Style.label(str(f[3]), 13, Style.TEXT_DIM)
	l.custom_minimum_size.x = 150
	l.clip_text = true
	h.add_child(l)
	var ctl: Control
	match kind:
		"numero":
			var sb := SpinBox.new()
			sb.min_value = -100000
			sb.max_value = 100000
			sb.step = 0.01
			sb.value = float(d.get(key, f[2]))
			sb.value_changed.connect(func(x: float) -> void:
				before.call()
				d[key] = x
				on_change.call())
			ctl = sb
		"bool":
			var cb := CheckBox.new()
			cb.button_pressed = bool(d.get(key, f[2]))
			cb.toggled.connect(func(x: bool) -> void:
				before.call()
				d[key] = x
				on_change.call())
			ctl = cb
		"papel", "estado", "op", "estilo", "alvo_ajuste", "poder", "evento", "chave", "verbo":
			var opts: Array = []
			match kind:
				"papel": opts = roles.duplicate()
				"estado": opts = ctx.get("estados", ["queimando", "resfriado", "congelado", "lento", "atordoado", "silenciado"])
				"op": opts = OPS
				"estilo": opts = STYLES
				"alvo_ajuste": opts = ["item"] + roles
				"poder": opts = ctx.get("poderes", [])
				"evento": opts = ctx.get("eventos", [])
				"chave": opts = ctx.get("chaves", ["integridade", "energia", "velocidade", "forca", "resistencia"])
				"verbo": opts = [""] + ctx.get("verbos", [])
			var curv := str(d.get(key, f[2]))
			if not curv in opts:
				opts = opts + [curv]
			var ob := OptionButton.new()
			for o in opts:
				ob.add_item(str(o) if not str(o).is_empty() else "(o ativo)")
				if str(o) == curv:
					ob.select(ob.item_count - 1)
			ob.item_selected.connect(func(i: int) -> void:
				before.call()
				d[key] = str(opts[i])
				if key == "alvo" and str(opts[i]) != "item":
					d.papel = str(opts[i])
				on_change.call())
			ctl = ob
		"lista_estados":
			var hb := HBoxContainer.new()
			var cur_list: Array = d.get(key, [])
			for s in ITEM_STATES:
				var c := CheckBox.new()
				c.text = s
				c.button_pressed = s in cur_list
				c.toggled.connect(func(on: bool) -> void:
					before.call()
					var l2: Array = d.get(key, [])
					if on and not s in l2:
						l2.append(s)
					elif not on:
						l2.erase(s)
					d[key] = l2
					on_change.call())
				hb.add_child(c)
			ctl = hb
		"cor":
			var cp := ColorPickerButton.new()
			cp.color = Color.html(str(d.get(key, f[2])))
			cp.custom_minimum_size = Vector2(48, 26)
			cp.color_changed.connect(func(c2: Color) -> void:
				before.call()
				d[key] = "#" + c2.to_html(false)
				on_change.call())
			ctl = cp
		_:
			var le := LineEdit.new()
			le.text = str(d.get(key, f[2]))
			le.text_submitted.connect(func(t: String) -> void:
				before.call()
				d[key] = t
				on_change.call())
			le.focus_exited.connect(func() -> void:
				if str(d.get(key, "")) != le.text:
					before.call()
					d[key] = le.text
					on_change.call())
			ctl = le
	ctl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(ctl)
	return h


## Dados crus de um tipo ainda sem formulário (só aparece fora do modo simples).
static func _raw(d: Dictionary, before: Callable, on_change: Callable, ctx: Dictionary) -> Control:
	if str(ctx.get("modo", "avancado")) == "simples":
		return Style.label("Este tipo ainda não tem formulário; troque para o modo avançado para editar os dados.", 12, Style.WARN)
	var te := TextEdit.new()
	te.custom_minimum_size.y = 70
	te.text = JSON.stringify(d, "\t")
	te.focus_exited.connect(func() -> void:
		var parsed: Variant = JSON.parse_string(te.text)
		if typeof(parsed) == TYPE_DICTIONARY:
			before.call()
			d.clear()
			d.merge(parsed)
			on_change.call())
	return te
