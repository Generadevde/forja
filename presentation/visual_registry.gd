class_name VisualRegistry
extends RefCounted
## Ponto único de troca da APARÊNCIA. A simulação não conhece nada daqui.
##
## Hoje: corpo procedural por peças (ActorVisual) e efeitos procedurais (VfxRuntime).
## Depois (Fase 3+), sem tocar na simulação nem nos dados de jogo:
##   - corpo GLB com Skeleton3D humanoide compartilhado + AnimationTree/blend spaces
##     (registre um construtor para "modelo_tipo": "glb" no corpo da entidade);
##   - receitas de VFX feitas no editor de efeitos, escolhidas pela chave "visual" da forma;
##   - shaders próprios, iluminação por cena, pós-processamento por perfil de qualidade.
## Contrato de um visual de ator: Node3D com build(e, corpo), que lê EntityState a cada frame
## e expõe get_socket(nome) -> Node3D para anexar auras, armas e efeitos.

static var _actor_builders: Dictionary = {}


static func register_actor(kind: String, builder: Callable) -> void:
	_actor_builders[kind] = builder


static func create_actor(e: EntityState, corpo: Dictionary) -> Node3D:
	var kind := str(corpo.get("modelo_tipo", "procedural"))
	if _actor_builders.has(kind):
		var n: Variant = _actor_builders[kind].call(e, corpo)
		if n is Node3D:
			return n
	var v := ActorVisual.new()
	v.build(e, corpo)
	return v
