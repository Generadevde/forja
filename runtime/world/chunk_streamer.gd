class_name ChunkStreamer
extends RefCounted
## Decide quais chunks existem em cada camada, em torno de um centro (Era dos Universos Vivos, §04).
## Só lógica (testável sem tela): a apresentação pede o plano, constrói dentro do orçamento e
## informa o que terminou. Camadas (anéis, distância de Chebyshev em chunks):
##   0 FÍSICO        — colisão e malha detalhada (núcleo 3×3 por padrão)
##   1 VISUAL        — malha detalhada sem colisão (5×5)
##   2 INTERMEDIÁRIO — malha simplificada (9×9)
## Fora disso o chunk só existe como dado (conhecido/armazenado) e simulação lógica.
## Histerese: um chunk só cai de camada (ou é descarregado) quando passa do limite + `histerese`,
## para não carregar e descarregar em vaivém na borda.

const ANEIS := ["fisico", "visual", "intermediario"]
const RES := [32, 32, 8]      # células por lado em cada camada (32 = a grade física de 8 m)

var raio_fisico := 1
var raio_visual := 2
var raio_intermediario := 4
var histerese := 1
var chunks_por_eixo := 512
var loaded := {}              # chave -> {"c": Vector2i, "anel": int} (o que a apresentação tem montado)
var center := Vector2i(999999, 999999)
var stats := {"carregados": 0, "descarregados": 0, "trocas_lod": 0, "fila": 0}


func desired_ring(d: int) -> int:
	if d <= raio_fisico:
		return 0
	if d <= raio_visual:
		return 1
	if d <= raio_intermediario:
		return 2
	return -1


## Plano para o centro e a velocidade (m/s) atuais. Não muda nada: quem aplica é `mark_loaded`.
##   carregar: [{c, chave, anel, res, prioridade}] em ordem de prioridade (perto e à frente primeiro)
##   descarregar: [chave]   mudar: [{c, chave, anel, res}] (troca de camada/LOD)
func plan(c: Vector2i, vel: Vector2 = Vector2.ZERO) -> Dictionary:
	center = c
	var dir := vel.normalized() if vel.length() > 0.5 else Vector2.ZERO
	var load := []
	var change := []
	var unload := []
	var R := raio_intermediario
	var half := chunks_por_eixo / 2
	for dz in range(-R, R + 1):
		for dx in range(-R, R + 1):
			var cc := Vector2i(c.x + dx, c.y + dz)
			if cc.x < -half or cc.x >= half or cc.y < -half or cc.y >= half:
				continue
			var d := maxi(absi(dx), absi(dz))
			var want := desired_ring(d)
			var k := WorldCoords.key(cc)
			if not loaded.has(k):
				var ahead := Vector2(dx, dz).normalized().dot(dir) if d > 0 else 1.0
				load.append({"c": cc, "chave": k, "anel": want, "res": RES[want], "prioridade": float(d) - ahead * 0.75})
			else:
				var cur := int(loaded[k].anel)
				# Subir de camada (chegou perto) é imediato; descer espera a histerese.
				if want < cur or (want > cur and d > _limit(cur) + histerese):
					change.append({"c": cc, "chave": k, "anel": want, "res": RES[want], "prioridade": float(d)})
	for k in loaded:
		var lc: Vector2i = loaded[k].c
		var d := maxi(absi(lc.x - c.x), absi(lc.y - c.y))
		if d > R + histerese:
			unload.append(k)
	load.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.prioridade) < float(b.prioridade))
	change.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.prioridade) < float(b.prioridade))
	stats.fila = load.size() + change.size()
	return {"carregar": load, "mudar": change, "descarregar": unload}


func _limit(ring: int) -> int:
	return [raio_fisico, raio_visual, raio_intermediario][clampi(ring, 0, 2)]


func mark_loaded(k: String, c: Vector2i, ring: int) -> void:
	if loaded.has(k) and int(loaded[k].anel) != ring:
		stats.trocas_lod += 1
	elif not loaded.has(k):
		stats.carregados += 1
	loaded[k] = {"c": c, "anel": ring}


func mark_unloaded(k: String) -> void:
	if loaded.erase(k):
		stats.descarregados += 1


func count_ring(ring: int) -> int:
	var n := 0
	for k in loaded:
		if int(loaded[k].anel) == ring:
			n += 1
	return n


## Aplica um plano inteiro de uma vez (testes e prévias sem orçamento).
func apply_all(p: Dictionary) -> void:
	for k in p.descarregar:
		mark_unloaded(k)
	for it in p.carregar + p.mudar:
		mark_loaded(it.chave, it.c, it.anel)
