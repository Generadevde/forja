extends ForjaTest
## Remapeamento de teclas: padrão + trocas, conflitos detectados, aplicação no InputMap.

func test_trocas_conflitos_e_inputmap() -> void:
	var map := KeyBindings.merged(Forja.INPUTS, {"saltar": [KEY_J], "inexistente": [KEY_K], "correr": ["lixo"]})
	eq(map.saltar, [KEY_J], "troca aplicada")
	check(not map.has("inexistente"), "ação desconhecida ignorada")
	eq(map.correr, Forja.INPUTS.correr, "valor inválido volta ao padrão")
	check(KeyBindings.conflicts(KeyBindings.merged(Forja.INPUTS, {})).is_empty(), "padrão sem conflitos")
	var c := KeyBindings.conflicts(KeyBindings.merged(Forja.INPUTS, {"saltar": [KEY_W]}))
	check(c.has(KEY_W) and "mover_frente" in c[KEY_W] and "saltar" in c[KEY_W], "conflito detectado (%s)" % [c])
	KeyBindings.apply(map)
	var evs := InputMap.action_get_events("saltar").filter(func(e: InputEvent) -> bool: return e is InputEventKey)
	check(evs.size() == 1 and (evs[0] as InputEventKey).physical_keycode == KEY_J, "InputMap usa a tecla nova")
	KeyBindings.apply(KeyBindings.merged(Forja.INPUTS, {}))
	var evs2 := InputMap.action_get_events("saltar").filter(func(e: InputEvent) -> bool: return e is InputEventKey)
	check(evs2.size() == 1 and (evs2[0] as InputEventKey).physical_keycode == KEY_SPACE, "padrão restaurado")
	for a in Forja.INPUTS:
		check(KeyBindings.LABELS.has(a), "rótulo em português para %s" % a)
