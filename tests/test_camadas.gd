extends ForjaTest
## Regra do pedido de direção (regra 8): a simulação nunca referencia presentation/ nem editors/.
## Varre runtime/ e core/ (menos core/forja.gd, a casca do aplicativo que troca de cena) atrás de
## caminhos res://presentation, res://editors, res://scenes e de nomes de classe declarados em
## presentation/ e editors/ — fora de comentários.

const SKIP := ["res://core/forja.gd"]


func _files(dir: String, out: Array) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	for sub in d.get_directories():
		if not sub.begins_with("."):
			_files(dir.path_join(sub), out)
	for f in d.get_files():
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))


func _ui_classes() -> Array:
	var names := []
	var files := []
	_files("res://presentation", files)
	_files("res://editors", files)
	var re := RegEx.new()
	re.compile("^class_name\\s+([A-Za-z0-9_]+)")
	for f in files:
		var txt := FileAccess.get_file_as_string(f)
		for line in txt.split("\n"):
			var m := re.search(line)
			if m != null:
				names.append(m.get_string(1))
	return names


static func _code_only(line: String) -> String:
	# Tira comentários (o que vem depois de #), sem se perder com # dentro de strings simples.
	var out := ""
	var in_str := false
	var quote := ""
	for i in line.length():
		var ch := line[i]
		if in_str:
			if ch == quote and (i == 0 or line[i - 1] != "\\"):
				in_str = false
			out += ch
			continue
		if ch == "\"" or ch == "'":
			in_str = true
			quote = ch
			out += ch
			continue
		if ch == "#":
			break
		out += ch
	return out


func test_simulacao_nao_referencia_apresentacao_nem_editores() -> void:
	var files := []
	_files("res://runtime", files)
	_files("res://core", files)
	var classes := _ui_classes()
	check(classes.size() > 20, "achou as classes de tela (%d)" % classes.size())
	var words := {}
	for c in classes:
		var re := RegEx.new()
		re.compile("\\b%s\\b" % c)
		words[c] = re
	var bad := []
	for f in files:
		if f in SKIP:
			continue
		var n := 0
		for line in FileAccess.get_file_as_string(f).split("\n"):
			n += 1
			var code := _code_only(line)
			if code.strip_edges().is_empty():
				continue
			for p in ["res://presentation", "res://editors", "res://scenes"]:
				if code.contains(p):
					bad.append("%s:%d (%s)" % [f, n, p])
			for c in words:
				if (words[c] as RegEx).search(code) != null:
					bad.append("%s:%d (%s)" % [f, n, c])
	eq(bad, [], "runtime/ e core/ sem referência a presentation/ nem editors/")
