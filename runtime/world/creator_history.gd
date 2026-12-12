class_name CreatorHistory
extends RefCounted
## Desfazer e refazer do modo criador (FM-02). Cada ação guarda o que precisa para voltar e para
## repetir; uma pincelada inteira (do apertar ao soltar) é UMA ação. Vale enquanto o mundo está
## aberto (o que foi feito fica gravado; a pilha não).
## Ação: {rotulo, desfazer: Callable, refazer: Callable}.

const MAX := 60

var _undo: Array = []
var _redo: Array = []


func push(rotulo: String, desfazer: Callable, refazer: Callable) -> void:
	_undo.append({"rotulo": rotulo, "desfazer": desfazer, "refazer": refazer})
	if _undo.size() > MAX:
		_undo.pop_front()
	_redo.clear()


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


## Desfaz a última ação; devolve o rótulo dela ("" se não havia).
func undo() -> String:
	if _undo.is_empty():
		return ""
	var a: Dictionary = _undo.pop_back()
	(a.desfazer as Callable).call()
	_redo.append(a)
	return str(a.rotulo)


func redo() -> String:
	if _redo.is_empty():
		return ""
	var a: Dictionary = _redo.pop_back()
	(a.refazer as Callable).call()
	_undo.append(a)
	return str(a.rotulo)


func labels() -> Array:
	return _undo.map(func(a: Dictionary) -> String: return str(a.rotulo))


## Uma pincelada de terreno: junta as passadas (o "antes" de cada chunk é o da primeira passada
## que o tocou) e, ao fechar, vira uma ação.
static func merge_before(acc: Dictionary, step_before: Dictionary) -> void:
	for k in step_before:
		if not acc.has(k):
			acc[k] = step_before[k]
