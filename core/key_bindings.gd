class_name KeyBindings
extends RefCounted
## Teclas configuráveis: padrão (Forja.INPUTS) + trocas do jogador (settings["teclas"]).
## Só teclado; botões do mouse continuam fixos (ver PROBLEMAS.md).

const LABELS := {
	"mover_frente": "Andar para frente", "mover_tras": "Andar para trás", "mover_esquerda": "Andar para a esquerda",
	"mover_direita": "Andar para a direita", "saltar": "Saltar", "correr": "Correr", "esquivar": "Esquivar",
	"menu_radial": "Roda de verbos", "travar_alvo": "Travar alvo", "trocar_personagem": "Trocar de personagem",
	"favorito_1": "Aplicação 1", "favorito_2": "Aplicação 2", "favorito_3": "Aplicação 3", "favorito_4": "Aplicação 4",
	"favorito_5": "Aplicação 5", "cancelar_poder": "Cancelar canal", "pausar": "Pausar", "ajuda": "Ajuda",
	"trace": "Trace do poder", "salvar_rapido": "Salvar instante", "carregar_rapido": "Carregar instante",
	"reiniciar": "Reiniciar", "modo_espectador": "Espectador", "proximo_poder": "Próximo poder", "evento_surpresa": "Acontecimento surpresa", "gravar_replay": "Gravar replay (liga/desliga)",
	"pegar": "Pegar item", "soltar": "Soltar item", "arremessar_item": "Arremessar item", "usar_item": "Usar/consumir item",
	"inventario": "Inventário", "cronica": "Crônica dos personagens", "mapa": "Mapa do mundo", "depuracao_mundo": "Painel de chunks (mundo)",
	"voar": "Voar (liga/desliga; saltar sobe, esquivar desce, correr = turbo)", "painel_universo": "Painel do universo (Meu Universo)", "modo_criador": "Modo criador (voar e mexer no terreno, no Meu Universo)", "descansar": "Descansar (dormir sob um teto, acampar fora: o tempo passa)", "encarnar": "Encarnar quem está perto (Meu Universo)", "conversar": "Conversar com quem está perto (Meu Universo)",
}


## Mapa final: ação -> [physical_keycode]. Ações desconhecidas nas trocas são ignoradas.
static func merged(defaults: Dictionary, overrides: Dictionary) -> Dictionary:
	var out := {}
	for a in defaults:
		var keys: Array = overrides.get(a, defaults[a])
		var clean: Array = []
		for k in keys:
			if typeof(k) in [TYPE_INT, TYPE_FLOAT] and int(k) > 0:
				clean.append(int(k))
		out[a] = clean if not clean.is_empty() else (defaults[a] as Array).duplicate()
	return out


## Teclas usadas por mais de uma ação: keycode -> [ações].
static func conflicts(map: Dictionary) -> Dictionary:
	var by_key := {}
	for a in map:
		for k in map[a]:
			if not by_key.has(int(k)):
				by_key[int(k)] = []
			(by_key[int(k)] as Array).append(a)
	var out := {}
	for k in by_key:
		if (by_key[k] as Array).size() > 1:
			out[k] = by_key[k]
	return out


## Aplica no InputMap (só eventos de teclado; mouse fica como está).
static func apply(map: Dictionary) -> void:
	for a in map:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
		for ev in InputMap.action_get_events(a):
			if ev is InputEventKey:
				InputMap.action_erase_event(a, ev)
		for k in map[a]:
			var ev := InputEventKey.new()
			ev.physical_keycode = int(k)
			InputMap.action_add_event(a, ev)


static func key_name(code: int) -> String:
	return OS.get_keycode_string(code) if code > 0 else "—"


static func describe(map: Dictionary, action: String) -> String:
	return " / ".join(PackedStringArray((map.get(action, []) as Array).map(func(k: Variant) -> String: return key_name(int(k)))))
