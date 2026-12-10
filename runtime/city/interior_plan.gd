class_name InteriorPlan
extends RefCounted
## Interior de um edifício da cidade (anexo II §48; resposta 8.5), gerado só quando alguém entra.
## Coordenadas do prédio: x ao longo da frente (−w/2 … w/2), z da frente (−d/2, onde fica a porta da
## rua) para os fundos (+d/2), y = altura do piso a partir do térreo. Por pavimento: paredes (segmentos
## 2D já com os vãos de porta), cômodos com uso, laje com o vão da escada. Escada num núcleo nos
## fundos (prédios) ou junto à parede (casas). Determinístico pelo id do prédio.

const PORTA := 1.2                    # meia largura do vão de porta
const PE_DIREITO_MIN := 2.6
const NUCLEO_W := 3.2                 # largura do núcleo da escada (dois lances de 1,4 m e o vão)
const PATAMAR := 1.2                  # patamares da escada (frente e fundos)

const USOS := {
	"torre_escritorios": ["escritório", "sala de reunião", "copa", "arquivo"], "residencial_alto": ["sala", "quarto", "cozinha", "banheiro"],
	"residencial_medio": ["sala", "quarto", "cozinha", "banheiro"], "comercio": ["loja", "estoque"], "sobrado": ["sala", "quarto", "cozinha"],
	"casa": ["sala", "quarto", "cozinha", "banheiro"], "casa_grande": ["sala", "quarto", "suíte", "cozinha", "escritório"], "casa_simples": ["sala", "quarto", "cozinha"],
	"fabrica": ["galpão", "oficina", "depósito"], "armazem": ["depósito"], "templo": ["nave", "sacristia"], "hospital": ["enfermaria", "consultório", "sala de cirurgia", "recepção"],
	"escola": ["sala de aula", "biblioteca", "secretaria"], "universidade": ["sala de aula", "laboratório", "biblioteca"], "estacao": ["saguão", "bilheteria"],
	"sede_governo": ["gabinete", "plenário", "secretaria"], "delegacia": ["recepção", "sala de investigação", "cela"], "bombeiros": ["garagem", "alojamento"],
	"mercado": ["salão de feira", "depósito"], "estadio": [], "monumento": [],
}


## Prédio por dentro, ou vazio se não dá para entrar (estádio aberto, monumento, entulho).
static func make(b: Dictionary, seed_value: int) -> Dictionary:
	if str(b.tipo) in ["estadio", "monumento"]:
		return {}
	var w := float(b.tam[0])
	var d := float(b.tam[2])
	var floors := maxi(int(b.andares), 1)
	var fh := maxf(float(b.andar_m), PE_DIREITO_MIN + 0.3)
	var rng := ProcRng.new(seed_value).sub("interior:" + str(b.id))
	var usos: Array = USOS.get(str(b.tipo), ["sala"])
	var house := str(b.tipo) in ["casa", "casa_grande", "casa_simples", "sobrado"] or w < 10.0 or d < 10.0
	var open_hall := str(b.tipo) in ["fabrica", "armazem", "mercado", "templo", "estacao"]
	# Escada em dois lances (vai e volta) num núcleo: patamar na frente e nos fundos e um lance de
	# 0,7 × pé-direito (dá ~35°). Prédio: núcleo nos fundos, atrás do corredor; casa (ou prédio raso
	# demais para isso): faixa junto à parede esquerda, com um hall na frente.
	var cd := PATAMAR * 2.0 + 0.7 * fh
	var cz1 := minf(1.0, d * 0.5 - 0.2 - cd) if floors > 1 else 1.0
	if not house and not open_hall and cz1 - 2.0 < -d * 0.5 + 2.5:
		house = true
	var core := Rect2()
	if floors > 1:
		core = Rect2(-NUCLEO_W * 0.5, d * 0.5 - cd - 0.2, NUCLEO_W, cd) if not house else Rect2(-w * 0.5 + 0.25, -d * 0.5 + 1.4, NUCLEO_W, minf(d - 1.65, cd))
	var pisos := []
	for f in floors:
		var walls := []
		var rooms := []
		if open_hall or (f == 0 and str(b.tipo) in ["comercio", "estacao"]):
			rooms.append({"rect": [-w * 0.5, -d * 0.5, w, d], "tipo": str(usos[0]) if not usos.is_empty() else "salão"})
		elif house:
			_house_floor(w, d, core, usos, rng, walls, rooms)
		else:
			_corridor_floor(w, d, cz1, core, usos, rng, walls, rooms)
		if floors > 1:
			# Paredes do núcleo da escada, com a entrada virada para a frente.
			_wall_with_door(walls, Vector2(core.position.x, core.position.y), Vector2(core.end.x, core.position.y), Vector2(core.get_center().x, core.position.y))
			walls.append([Vector2(core.position.x, core.position.y), Vector2(core.position.x, core.end.y)])
			walls.append([Vector2(core.end.x, core.position.y), Vector2(core.end.x, core.end.y)])
		pisos.append({"andar": f, "y": f * fh, "paredes": walls, "comodos": rooms})
	return {"id": str(b.id), "andares": floors, "andar_m": fh, "w": w, "d": d, "nucleo": [core.position.x, core.position.y, core.size.x, core.size.y],
		"porta": [0.0, -d * 0.5], "pisos": pisos, "casa": house}


## Corredor no meio (ao longo de x) ligando a porta da rua (por uma espinha de entrada) e a escada
## (núcleo nos fundos, com um hall na frente dele) aos cômodos dos dois lados, cada um com porta.
static func _corridor_floor(w: float, d: float, cz1: float, core: Rect2, usos: Array, rng: ProcRng, walls: Array, rooms: Array) -> void:
	var cz0 := cz1 - 2.0
	var spine := Vector2(-1.0, 1.0)            # espinha de entrada (x) da porta da rua até o corredor
	for side in [-1, 1]:
		var z_in: float = cz0 if side == -1 else cz1           # parede do corredor
		var z_out: float = -d * 0.5 if side == -1 else d * 0.5  # fachada
		var excl := spine if side == -1 else (Vector2(core.position.x, core.end.x) if core.size.x > 0.0 else Vector2(1.0e9, 1.0e9))
		var span := rng.range_f(5.0, 8.5)
		var n := maxi(1, int(round(w / span)))
		var step := w / n
		var cuts := {}
		for k in n:
			var xa := -w * 0.5 + k * step
			var xb := xa + step
			# o trecho do vão (espinha ou núcleo) fica livre; sobra até duas partes
			var parts := [Vector2(xa, xb)]
			if xa < excl.y and xb > excl.x:
				parts = [Vector2(xa, excl.x), Vector2(excl.y, xb)]
			for part in parts:
				var pa: float = part.x
				var pb: float = part.y
				if pb - pa < 2.0:
					continue
				var r := Rect2(pa, minf(z_in, z_out), pb - pa, absf(z_out - z_in))
				rooms.append({"rect": [r.position.x, r.position.y, r.size.x, r.size.y], "tipo": str(usos[rng.range_i(0, usos.size() - 1)]) if not usos.is_empty() else "sala"})
				_wall_with_door(walls, Vector2(pa, z_in), Vector2(pb, z_in), Vector2((pa + pb) * 0.5, z_in))
				for xe in [pa, pb]:
					if absf(absf(xe) - w * 0.5) > 0.05:
						cuts[snappedf(xe, 0.01)] = true
		for xe in cuts:
			walls.append([Vector2(float(xe), z_in), Vector2(float(xe), z_out)])


static func _house_floor(w: float, d: float, core: Rect2, usos: Array, rng: ProcRng, walls: Array, rooms: Array) -> void:
	# Cômodos à direita da faixa da escada (quando há): a frente abre para a rua e para o hall da
	# escada; 2×2 com portas entre eles, ou frente e fundos se a faixa que sobra for estreita.
	var x0 := core.end.x if core.size.x > 0.0 else -w * 0.5
	var rw := w * 0.5 - x0
	var mz := rng.range_f(-d * 0.1, d * 0.1)
	if rw >= 7.0:
		var mx := (x0 + w * 0.5) * 0.5 + rng.range_f(-rw * 0.12, rw * 0.12)
		if absf(mx) < PORTA + 0.4:          # a divisória não cai no vão da porta da rua
			var alt := [PORTA + 0.4, -(PORTA + 0.4)] if mx >= 0.0 else [-(PORTA + 0.4), PORTA + 0.4]
			for a in alt:
				if float(a) > x0 + 2.5 and float(a) < w * 0.5 - 2.5:
					mx = float(a)
					break
		var rects := [Rect2(x0, -d * 0.5, mx - x0, mz + d * 0.5), Rect2(mx, -d * 0.5, w * 0.5 - mx, mz + d * 0.5),
			Rect2(x0, mz, mx - x0, d * 0.5 - mz), Rect2(mx, mz, w * 0.5 - mx, d * 0.5 - mz)]
		for i in rects.size():
			var r: Rect2 = rects[i]
			rooms.append({"rect": [r.position.x, r.position.y, r.size.x, r.size.y], "tipo": str(usos[i % usos.size()]) if not usos.is_empty() else "sala"})
		_wall_with_door(walls, Vector2(mx, -d * 0.5), Vector2(mx, d * 0.5), Vector2(mx, (mz - d * 0.5) * 0.5))
		_wall_with_door(walls, Vector2(x0, mz), Vector2(mx, mz), Vector2((mx + x0) * 0.5, mz))
		_wall_with_door(walls, Vector2(mx, mz), Vector2(w * 0.5, mz), Vector2((mx + w * 0.5) * 0.5, mz))
	else:
		var rects2 := [Rect2(x0, -d * 0.5, rw, mz + d * 0.5), Rect2(x0, mz, rw, d * 0.5 - mz)]
		for i in rects2.size():
			var r2: Rect2 = rects2[i]
			rooms.append({"rect": [r2.position.x, r2.position.y, r2.size.x, r2.size.y], "tipo": str(usos[i % usos.size()]) if not usos.is_empty() else "sala"})
		_wall_with_door(walls, Vector2(x0, mz), Vector2(w * 0.5, mz), Vector2((x0 + w * 0.5) * 0.5, mz))


## Parede de a até b com um vão de porta centrado em `door` (pontos na própria parede).
static func _wall_with_door(walls: Array, a: Vector2, b: Vector2, door: Vector2) -> void:
	var L := a.distance_to(b)
	if L < PORTA * 2.0 + 0.4:
		return                              # parede curta demais: fica toda aberta
	var dir := (b - a) / L
	var t := clampf((door - a).dot(dir), PORTA + 0.2, L - PORTA - 0.2)
	walls.append([a, a + dir * (t - PORTA)])
	walls.append([a + dir * (t + PORTA), b])


## Pavimento em que está um ponto (y desde o térreo).
static func floor_at(ip: Dictionary, y: float) -> int:
	return clampi(int(floor(y / float(ip.andar_m))), 0, int(ip.andares) - 1)
