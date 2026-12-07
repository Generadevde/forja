class_name ItemInstance
extends RefCounted
## Um exemplar de item: id único, estado único, propriedades próprias (PropertySet),
## portador/dono e história. A definição (def) é compartilhada; o resto é deste exemplar.

const HISTORY_MAX := 60

var uid := ""
var def_id := ""
var def: Dictionary = {}
var props: PropertySet = null
var estado := "mundo"
var mao := ""                         # mao_d / mao_e quando estado == "mao"
var portador: EntityState = null      # quem carrega agora
var entidade: EntityState = null      # corpo físico quando estado == "mundo"
var dono_def := ""                    # proprietário (definição), diferente de quem carrega
var regioes: Array = []               # regiões do corpo ocupadas quando equipado
var dentro := ""                      # uid do recipiente quando estado == "recipiente"
var historia: Array = []
var created_at := 0.0


func nome() -> String:
	return str(def.get("nome", "item"))


func mass() -> float:
	return props.num("massa", 1.0) if props != null and props.has("massa") else float(def.get("massa", 1.0))


func log_event(t: float, what: String, who: String) -> void:
	historia.append({"t": snappedf(t, 0.01), "evento": what, "quem": who})
	while historia.size() > HISTORY_MAX:
		historia.pop_front()
