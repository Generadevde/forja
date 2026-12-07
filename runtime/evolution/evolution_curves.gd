class_name EvolutionCurves
extends RefCounted
## Curvas de crescimento (cap. 32, seção 18). Recebem o PROGRESSO acumulado (treino, uso,
## acontecimentos) e devolvem o GANHO sobre o valor inicial. Tudo finito: nada de infinito
## nem NaN entra em cálculo físico, mesmo com "sem teto" (seção 16, ilimitada).

const TYPES := ["linear", "exponencial", "logaritmica", "estagios", "retornos_decrescentes",
	"marco_acelerado", "estabilizacao", "decadencia", "pontos"]
const SAFE_MAX := 1.0e9


## curva: {"tipo": ..., parâmetros}. p: progresso (>= 0).
static func eval(c: Dictionary, p: float) -> float:
	p = maxf(0.0, p)
	var g := 0.0
	match str(c.get("tipo", "linear")):
		"linear":
			g = float(c.get("taxa", 1.0)) * p
		"exponencial":
			# a·(e^(b·p) − 1), com o expoente limitado: cresce rápido mas nunca estoura.
			g = float(c.get("a", 1.0)) * (exp(minf(float(c.get("b", 0.01)) * p, 40.0)) - 1.0)
		"logaritmica":
			g = float(c.get("taxa", 10.0)) * log(1.0 + p / maxf(0.0001, float(c.get("escala", 10.0))))
		"estagios":
			for st in c.get("estagios", []):
				if p >= float(st.get("em", 0.0)):
					g = float(st.get("valor", 0.0))
		"retornos_decrescentes":
			g = float(c.get("maximo", 100.0)) * (1.0 - exp(-p / maxf(0.0001, float(c.get("escala", 50.0)))))
		"marco_acelerado":
			var m := float(c.get("marco", 50.0))
			var k1 := float(c.get("taxa", 1.0))
			var k2 := float(c.get("taxa_depois", 3.0))
			g = k1 * p if p <= m else k1 * m + k2 * (p - m)
		"estabilizacao":
			# Logística deslocada para começar em 0.
			var mx := float(c.get("maximo", 100.0))
			var mid := float(c.get("meio", 50.0))
			var s := maxf(0.0001, float(c.get("escala", 10.0)))
			g = mx / (1.0 + exp(-(p - mid) / s)) - mx / (1.0 + exp(mid / s))
		"decadencia":
			# Sobe até o pico e depois cai (velhice, poder que se esgota).
			var pico := maxf(0.0001, float(c.get("pico", 50.0)))
			g = float(c.get("maximo", 100.0)) * (p / pico) * exp(1.0 - p / pico)
		"pontos":
			var pts: Array = c.get("pontos", [])
			if pts.is_empty():
				return 0.0
			if p <= float(pts[0][0]):
				g = float(pts[0][1])
			else:
				g = float(pts[-1][1])
				for i in pts.size() - 1:
					var a: Array = pts[i]
					var b: Array = pts[i + 1]
					if p >= float(a[0]) and p <= float(b[0]):
						var t := (p - float(a[0])) / maxf(0.0001, float(b[0]) - float(a[0]))
						g = lerpf(float(a[1]), float(b[1]), t)
						break
		_:
			g = p
	if is_nan(g) or is_inf(g):
		return SAFE_MAX if g > 0.0 or is_nan(g) else -SAFE_MAX
	return clampf(g, -SAFE_MAX, SAFE_MAX)


## Prévia: n pontos de (progresso, ganho) de 0 até pmax.
static func sample(c: Dictionary, pmax: float, n: int = 40) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n + 1:
		var p := pmax * float(i) / float(n)
		out.append(Vector2(p, eval(c, p)))
	return out


## Erros de configuração em português (para a oficina).
static func validate(c: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	var t := str(c.get("tipo", "linear"))
	if not t in TYPES:
		out.append("Curva '%s' desconhecida" % t)
	if t == "pontos":
		var pts: Array = c.get("pontos", [])
		if pts.size() < 2:
			out.append("Curva por pontos precisa de pelo menos dois pontos")
		for i in range(1, pts.size()):
			if float(pts[i][0]) < float(pts[i - 1][0]):
				out.append("Pontos da curva precisam estar em ordem de progresso")
				break
	if t == "estagios" and (c.get("estagios", []) as Array).is_empty():
		out.append("Curva por estágios sem nenhum estágio")
	return out
