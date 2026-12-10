class_name BeamClash
extends RefCounted
## Região de confronto entre dois feixes frente a frente (Anexo VII, §230). O ponto de encontro
## anda para o lado mais fraco conforme a diferença de pressão; a energia presa ali (carga) e a
## instabilidade crescem com o tempo. Termina por superioridade, exaustão, perda de concentração,
## falha de estabilidade, interrupção externa, desvio ou por uma regra (anular, absorver…).

var a: PowerBeam
var b: PowerBeam
var point: Vector3 = Vector3.ZERO
var carga: float = 0.0
var instab: float = 0.0
var age: float = 0.0
var mode: String = "empurrar"     # empurrar | regra
var rule: Dictionary = {}          # {regra, lado, fonte} quando decidido por regra
var bonus_a: float = 0.0           # pressão de aliados que se juntaram neste passo
var bonus_b: float = 0.0
var pa: float = 0.0
var pb: float = 0.0
var events: Array[String] = []     # reforços, interferências (motivos curtos)


func other(x: PowerBeam) -> PowerBeam:
	return b if x == a else a
