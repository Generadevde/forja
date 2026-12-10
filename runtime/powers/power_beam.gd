class_name PowerBeam
extends RefCounted
## Um feixe contínuo (Anexo VII, §230): existe enquanto o poder o sustenta (op.feixe renova o
## tempo de vida a cada passo do "segurar") e gasta energia por SEGUNDO da reserva do poder.
## Lógica pura: a apresentação só lê `path`, `clash` e `color`.

var uid: int = 0
var owner: EntityState = null
var power: PowerInstance = null
var verb: String = ""
var socket: String = "mao_d"
var origin: Vector3 = Vector3.ZERO
var dir: Vector3 = Vector3.FORWARD
var follow_aim: bool = true
var reach: float = 30.0
var width: float = 0.35
var flux: float = 40.0            # energia por segundo pedida
var paid: float = 0.0             # energia por segundo realmente paga neste passo
var damage_mult: float = 1.0      # dano por unidade de energia que chega
var push: float = 0.0             # empurrão por unidade de energia por segundo
var damage_type: String = ""
var ttl: float = 0.15
var alive: bool = true
var end_reason: String = ""
var pause: float = 0.0            # interrompido (ruptura): não emite nem paga
var end: Vector3 = Vector3.ZERO   # ponta (cortada pelo que bloqueia)
var raw: Dictionary = {}          # traçado livre deste passo {pos, tipo, entidade, massa}
var path: Array[Vector3] = []     # polilinha desenhada: origem, [ponto de desvio], ponta
var hit_uid: int = 0
var hit_kind: String = ""
var clash: BeamClash = null       # confronto em que está (frente a frente)
var joined: BeamClash = null      # ajudando um aliado num confronto
var cut_at: Variant = null        # Vector3 quando um poder anula/absorve o feixe ali
var redirect: Dictionary = {}     # {"ponto", "dir"}: desvio ou reflexão por regra
var reflected_to: EntityState = null
var color: Color = Color(1, 0.15, 0.2)
var dealt: float = 0.0            # dano total causado (depurador, testes)
var age: float = 0.0


func name_str() -> String:
	return "%s de %s" % [power.def.get("nome", "feixe") if power != null else "feixe", owner.nome if owner != null else "?"]


func traits() -> Dictionary:
	var d: Dictionary = power.def if power != null else {}
	return PowerInteraction.traits_of(d, paid, "feixe")
