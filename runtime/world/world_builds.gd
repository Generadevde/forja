class_name WorldBuilds
extends RefCounted
## Construções do mundo feitas por peças (Etapa 9, CN-01 a CN-03): cada OBRA tem uma âncora no
## planeta (direção e altura) e peças no referencial tangente dela — parede, piso, telhado, porta,
## janela, escada, coluna, cerca, cubo, rampa — com posição, giro, escala, espelho, material e cor.
## Gravadas em `construcoes.json` na pasta do mundo (fora do mundo.json, que fica leve). As peças e
## as plantas prontas vêm de `content/procgen/construcao.json` e `plantas.json`; as plantas do
## jogador ficam em `user://forja/plantas.json`.
## Só dados e geometria (caixas para colisão e mira); quem desenha é a apresentação.

const ARQUIVO := "construcoes.json"
const PLANTAS_USUARIO := "user://forja/plantas.json"
const RAIO_OBRA := 40.0              # peça nova a até isto de uma obra entra nela

var path := ""
var spec: PlanetSpec
var obras: Array = []
var next_id := 1
var user_plants_path := PLANTAS_USUARIO
var rev := 0                         # sobe quando dano/conserto/desfazer mexem nas obras (o desenho refaz)
var regras: Dictionary = {}          # regras de construção deste mundo (CN-10); o que falta vem da tabela


static func cfg() -> Dictionary:
	return ProcLibrary.shared().section("construcao")


static func pieces_def() -> Dictionary:
	if _models.is_empty():
		return cfg().get("pecas", {})
	var all: Dictionary = (cfg().get("pecas", {}) as Dictionary).duplicate()
	all.merge(_models, true)
	return all


# ------------------------------------------------------------------ modelos importados (CN-08)

## Peças vindas de arquivos glTF/GLB do jogador: "modelo:<nome>" -> {rotulo, tamanho, modelo (caminho),
## desloca (põe o meio da base na origem), triangulos}. A colisão é uma caixa do tamanho do modelo.
static var _models := {}
static var _scenes := {}               # caminho -> Node3D modelo (a cena gerada, para duplicar)


static func models() -> Dictionary:
	return _models


## Lê a pasta de modelos (só .glb/.gltf): cada arquivo válido vira uma peça. Devolve
## {ok: [ids], recusados: [{arquivo, motivo}]}. Chamado ao entrar no Construir (e pelos testes).
static func import_models(folder: String = "") -> Dictionary:
	var mc: Dictionary = cfg().get("modelos", {})
	if folder.is_empty():
		folder = str(mc.get("pasta", "user://forja/modelos"))
	var out := {"ok": [], "recusados": []}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var dir := DirAccess.open(folder)
	if dir == null:
		return out
	var files := Array(dir.get_files())
	files.sort()
	var exts: Array = mc.get("extensoes", ["glb", "gltf"])
	for f in files:
		var ext := str(f).get_extension().to_lower()
		if not ext in exts:
			continue
		var path := folder.path_join(str(f))
		var r := load_model(path)
		if r.has("erro"):
			(out.recusados as Array).append({"arquivo": str(f), "motivo": str(r.erro)})
			continue
		var id := "modelo:" + str(f).get_basename().to_lower().replace(" ", "_")
		var sz: Vector3 = r.tamanho
		_models[id] = {"rotulo": str(f).get_basename(), "tamanho": [sz.x, sz.y, sz.z], "grade": [1, 1, 1], "modelo": path,
			"desloca": [r.desloca.x, r.desloca.y, r.desloca.z], "triangulos": int(r.triangulos), "prims": [], "material": ""}
		(out.ok as Array).append(id)
	return out


## Carrega um glTF/GLB (com cache): {cena, tamanho, desloca, triangulos} ou {erro}.
static func load_model(path: String) -> Dictionary:
	var mc: Dictionary = cfg().get("modelos", {})
	if not str(path.get_extension().to_lower()) in (mc.get("extensoes", ["glb", "gltf"]) as Array):
		return {"erro": "só arquivos .glb ou .gltf"}
	var fa := FileAccess.open(path, FileAccess.READ)
	if fa == null:
		return {"erro": "não deu para abrir"}
	var mb := float(fa.get_length()) / 1048576.0
	fa.close()
	if mb > float(mc.get("max_mb", 40)):
		return {"erro": "arquivo grande demais (%.0f MB)" % mb}
	if _scenes.has(path):
		return _scenes[path]
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(path, state) != OK:
		return {"erro": "o arquivo não é um glTF válido"}
	var root := doc.generate_scene(state)
	if root == null or not root is Node3D:
		return {"erro": "o arquivo não tem cena 3D"}
	var aabb := AABB()
	var first := true
	var tris := 0
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := (mi as MeshInstance3D).mesh
		if m == null:
			continue
		var xf := Transform3D.IDENTITY
		var n: Node = mi
		while n != null and n != root:
			if n is Node3D:
				xf = (n as Node3D).transform * xf
			n = n.get_parent()
		var box := xf * m.get_aabb()
		aabb = box if first else aabb.merge(box)
		first = false
		if m is ArrayMesh:
			for si in m.get_surface_count():
				var il := (m as ArrayMesh).surface_get_array_index_len(si)
				tris += (il if il > 0 else (m as ArrayMesh).surface_get_array_len(si)) / 3
	if first:
		root.free()
		return {"erro": "o arquivo não tem malha"}
	if tris > int(mc.get("max_triangulos", 300000)):
		root.free()
		return {"erro": "triângulos demais (%d)" % tris}
	var res := {"cena": root, "tamanho": aabb.size.max(Vector3.ONE * 0.05),
		"desloca": Vector3(-(aabb.position.x + aabb.size.x * 0.5), -aabb.position.y, -(aabb.position.z + aabb.size.z * 0.5)), "triangulos": tris}
	_scenes[path] = res
	return res


## Uma cópia desenhável do modelo da peça (com o meio da base na origem da peça), ou null.
static func model_instance(tipo: String) -> Node3D:
	var md: Dictionary = _models.get(tipo, {})
	if md.is_empty():
		return null
	var r := load_model(str(md.modelo))
	if r.has("erro"):
		return null
	var holder := Node3D.new()
	var inst := (r.cena as Node3D).duplicate() as Node3D
	inst.transform = Transform3D(Basis.IDENTITY, _v3(md.get("desloca", [0, 0, 0])))
	holder.add_child(inst)
	return holder


## Os móveis (CN-05): cama, mesa, banco, bigorna, baú, altar, lareira, barril, estante.
static func furniture_ids() -> Array:
	return cfg().get("moveis", [])


static func is_furniture(tipo: String) -> bool:
	return bool(pieces_def().get(tipo, {}).get("movel", false))


static func open(world_dir: String, p_spec: PlanetSpec) -> WorldBuilds:
	var b := WorldBuilds.new()
	b.spec = p_spec
	b.path = world_dir.path_join(ARQUIVO) if not world_dir.is_empty() else ""
	if not b.path.is_empty():
		var r := AtomicFile.read_json(b.path)
		if r.ok and r.data is Dictionary:
			b.obras = ((r.data as Dictionary).get("obras", []) as Array).filter(func(o: Variant) -> bool: return o is Dictionary and o.get("dir") is Array)
			b.next_id = int((r.data as Dictionary).get("proxima", b.obras.size() + 1))
	return b


func save() -> Error:
	if path.is_empty():
		return OK
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	return AtomicFile.write_json(path, {"forja_construcoes": 1, "proxima": next_id, "obras": obras})


func is_empty() -> bool:
	return obras.is_empty()


func snapshot() -> Array:
	return obras.duplicate(true)


func restore(list: Array) -> void:
	obras = list.duplicate(true)
	rev += 1


func get_obra(id: String) -> Dictionary:
	for o in obras:
		if str(o.id) == id:
			return o
	return {}


## A obra mais perto de `d` (até `raio` metros da âncora), ou vazio.
func obra_near(d: PackedFloat64Array, raio: float = -1.0) -> Dictionary:
	var best := {}
	var bd := raio if raio >= 0.0 else rule("raio_obra_m")
	for o in obras:
		var dist := spec.radius() * PlanetMath.angle(d, PlanetMath.of(o.dir))
		if dist < bd:
			bd = dist
			best = o
	return best


func new_obra(d: PackedFloat64Array, altura: float, nome: String = "") -> Dictionary:
	var o := {"id": "obra_%d" % next_id, "nome": nome if not nome.is_empty() else "Obra %d" % next_id, "dir": PlanetMath.to_array(d), "altura": altura,
		"modo": "fisica", "funcao": "", "pecas": []}
	next_id += 1
	obras.append(o)
	return o


func remove_obra(id: String) -> bool:
	var n := obras.size()
	obras = obras.filter(func(o: Dictionary) -> bool: return str(o.id) != id)
	return obras.size() != n


## Referencial da obra: tangente na âncora, origem na altura da âncora.
func frame_of(o: Dictionary) -> LocalFrame:
	return LocalFrame.at_global(spec, PlanetMath.of(o.dir), float(o.get("altura", 0.0)))


static func make_piece(tipo: String, pos: Vector3, giro: float = 0.0, escala: Vector3 = Vector3.ONE, espelho: bool = false, material: String = "", cor: String = "") -> Dictionary:
	var p := {"tipo": tipo, "pos": [pos.x, pos.y, pos.z], "giro": giro, "escala": [escala.x, escala.y, escala.z]}
	if espelho:
		p["espelho"] = true
	if not material.is_empty():
		p["material"] = material
	if not cor.is_empty():
		p["cor"] = cor
	return p


func add_piece(o: Dictionary, p: Dictionary) -> int:
	if not pieces_def().has(str(p.get("tipo", ""))):
		return -1
	(o.pecas as Array).append(p)
	return (o.pecas as Array).size() - 1


func remove_piece(o: Dictionary, i: int) -> bool:
	if i < 0 or i >= (o.pecas as Array).size():
		return false
	(o.pecas as Array).remove_at(i)
	if (o.pecas as Array).is_empty():
		remove_obra(str(o.id))
	return true


## O centro de uma peça no referencial da obra e o tamanho dela (maior medida já com escala).
static func piece_center(p: Dictionary) -> Vector3:
	var sz: Array = pieces_def().get(str(p.get("tipo", "")), {}).get("tamanho", [1, 1, 1])
	return piece_transform(p) * Vector3(0.0, float(sz[1]) * 0.5, 0.0)


static func piece_size(p: Dictionary) -> float:
	var sz: Array = pieces_def().get(str(p.get("tipo", "")), {}).get("tamanho", [1, 1, 1])
	var sc := _v3(p.get("escala", [1, 1, 1])).abs()
	return maxf(float(sz[0]) * sc.x, maxf(float(sz[1]) * sc.y, float(sz[2]) * sc.z))


# ------------------------------------------------------------------ móveis e função (CN-05)

## A função que os móveis dão à obra (a primeira regra de `inferir_funcao` que bate); "" se nenhuma.
static func infer_function(o: Dictionary) -> String:
	var count := {}
	for p in o.get("pecas", []):
		if not bool(p.get("ruina", false)):
			count[str(p.get("tipo", ""))] = int(count.get(str(p.get("tipo", "")), 0)) + 1
	for rule in cfg().get("inferir_funcao", []):
		var ok := true
		for t in (rule.get("precisa", {}) as Dictionary):
			if int(count.get(t, 0)) < int(rule.precisa[t]):
				ok = false
				break
		if ok:
			return str(rule.get("funcao", ""))
	return ""


## Função valendo: a escolhida pelo jogador (U) ou, sem escolha, a que os móveis dão.
static func function_of(o: Dictionary) -> String:
	var f := str(o.get("funcao", ""))
	return f if not f.is_empty() else infer_function(o)


# ------------------------------------------------------------------ dano e ruínas (CN-04)

## Fração das peças da obra que viraram ruína (0..1).
static func ruin_fraction(o: Dictionary) -> float:
	var pcs: Array = o.get("pecas", [])
	if pcs.is_empty():
		return 0.0
	var n := 0
	for p in pcs:
		if bool(p.get("ruina", false)):
			n += 1
	return float(n) / float(pcs.size())


## Impacto no mundo (explosão etc.) em `g` (posição global), raio `radius` e energia `energy`:
## peças de obras físicas e habitáveis ao alcance acumulam dano (energia × queda / (dureza do
## material × energia_por_dureza)); a que chega a 1 vira ruína. `hardness(material) -> float`
## dá a dureza (0–100) — sem ela, a padrão. Decorativa não quebra.
## Devolve {obras: [ids mudados], quebradas, danificadas, arruinadas: [ids que passaram da metade]}.
func damage_at(g: PackedFloat64Array, radius: float, energy: float, hardness: Callable = Callable()) -> Dictionary:
	var out := {"obras": [], "quebradas": 0, "danificadas": 0, "arruinadas": []}
	if radius <= 0.0 or energy <= 0.0:
		return out
	var dn: Dictionary = cfg().get("dano", {})
	var per := float(regras.get("energia_por_dureza", dn.get("energia_por_dureza", 4.0)))
	var dflt := float(dn.get("dureza_padrao", 50.0))
	var limit := float(dn.get("obra_em_ruinas", 0.5))
	var gd := PlanetMath.normalized(g)
	var R := spec.radius()
	for o in obras:
		if str(o.get("modo", "fisica")) == "decorativa":
			continue
		if R * PlanetMath.angle(PlanetMath.of(o.dir), gd) > radius + RAIO_OBRA + 20.0:
			continue
		var lp := frame_of(o).to_local(g)
		var before := ruin_fraction(o)
		var touched := false
		for p in o.pecas:
			if bool(p.get("ruina", false)):
				continue
			var d := maxf(0.0, piece_center(p).distance_to(lp) - piece_size(p) * 0.5)
			if d > radius:
				continue
			var fall := clampf(1.0 - d / radius * 0.6, 0.35, 1.0)
			var mat := str(p.get("material", pieces_def().get(str(p.tipo), {}).get("material", "")))
			var hd := dflt
			if hardness.is_valid() and not mat.is_empty():
				hd = maxf(float(hardness.call(mat)), 1.0)
			p["dano"] = minf(1.0, float(p.get("dano", 0.0)) + energy * fall / (hd * per))
			touched = true
			if float(p.dano) >= 1.0:
				p["ruina"] = true
				out.quebradas += 1
			else:
				out.danificadas += 1
		if touched:
			rev += 1
			(out.obras as Array).append(str(o.id))
			if before < limit and ruin_fraction(o) >= limit:
				(out.arruinadas as Array).append(str(o.id))
	return out


## Conserta a obra: tira as ruínas e o dano. Devolve quantas peças mudaram.
static func repair(o: Dictionary) -> int:
	var n := 0
	for p in o.get("pecas", []):
		if bool(p.get("ruina", false)) or p.has("dano"):
			n += 1
			p.erase("ruina")
			p.erase("dano")
	return n


# ------------------------------------------------------------------ seleção e cópia (CN-02)

## Peças escolhidas [{obra, i}] viram uma "prancheta": peças com posição relativa ao centro
## delas, no referencial da primeira obra (obras perto têm eixos quase iguais).
func copy_pieces(sel: Array) -> Array:
	if sel.is_empty():
		return []
	var first := get_obra(str(sel[0].obra))
	if first.is_empty():
		return []
	var cf := frame_of(first)
	var items := []
	var centre := Vector3.ZERO
	for s in sel:
		var o := get_obra(str(s.obra))
		if o.is_empty() or int(s.i) < 0 or int(s.i) >= (o.pecas as Array).size():
			continue
		var p: Dictionary = (o.pecas[int(s.i)] as Dictionary).duplicate(true)
		var lp: Vector3 = _v3(p.pos) if str(o.id) == str(first.id) else cf.to_local(frame_of(o).to_global(_v3(p.pos)))
		p.pos = [lp.x, lp.y, lp.z]
		items.append(p)
		centre += lp
	if items.is_empty():
		return []
	centre /= float(items.size())
	var base_y := INF
	for p in items:
		base_y = minf(base_y, float(p.pos[1]))
	for p in items:
		p.pos = [float(p.pos[0]) - centre.x, float(p.pos[1]) - base_y, float(p.pos[2]) - centre.z]
		p.erase("ruina")
		p.erase("dano")
	return items


## Tira várias peças de uma vez (índices de trás para a frente em cada obra). Devolve quantas.
func remove_pieces(sel: Array) -> int:
	var by := {}
	for s in sel:
		if not by.has(str(s.obra)):
			by[str(s.obra)] = []
		(by[str(s.obra)] as Array).append(int(s.i))
	var n := 0
	for id in by:
		var o := get_obra(id)
		if o.is_empty():
			continue
		var idx: Array = by[id]
		idx.sort()
		idx.reverse()
		var last := -1
		for i in idx:
			if i == last:
				continue
			last = i
			if i >= 0 and i < (o.pecas as Array).size():
				(o.pecas as Array).remove_at(i)
				n += 1
		if (o.pecas as Array).is_empty():
			remove_obra(id)
	return n


## Agrupa: as peças escolhidas saem das obras delas e formam uma obra nova (ancorada no centro).
func group_pieces(sel: Array, nome: String = "") -> Dictionary:
	var items := copy_pieces(sel)
	if items.is_empty():
		return {}
	var first := get_obra(str(sel[0].obra))
	var cf := frame_of(first)
	# centro (no chão da obra de origem) = onde fica a âncora nova
	var centre := Vector3.ZERO
	var base_y := INF
	for s in sel:
		var o := get_obra(str(s.obra))
		if o.is_empty() or int(s.i) >= (o.pecas as Array).size():
			continue
		var lp: Vector3 = _v3(o.pecas[int(s.i)].pos) if str(o.id) == str(first.id) else cf.to_local(frame_of(o).to_global(_v3(o.pecas[int(s.i)].pos)))
		centre += lp
		base_y = minf(base_y, lp.y)
	centre /= float(items.size())
	var g := cf.to_global(Vector3(centre.x, base_y, centre.z))
	var modo := str(first.get("modo", "fisica"))
	remove_pieces(sel)
	var no := new_obra(PlanetMath.normalized(g), PlanetMath.length(g) - spec.radius(), nome)
	no.modo = modo
	for p in items:
		add_piece(no, p)
	return no


## Alinha as peças escolhidas pela primeira: mesma base (altura) e mesmo giro; x e z na grade de
## `grid` m (0 = não encaixa). Devolve quantas mudaram.
func align_pieces(sel: Array, grid: float = 1.0) -> int:
	if sel.size() < 2:
		return 0
	var o0 := get_obra(str(sel[0].obra))
	if o0.is_empty():
		return 0
	var ref: Dictionary = o0.pecas[int(sel[0].i)]
	var ry := float(ref.pos[1])
	var rg := float(ref.get("giro", 0.0))
	var n := 0
	for k in range(1, sel.size()):
		var o := get_obra(str(sel[k].obra))
		if o.is_empty() or int(sel[k].i) >= (o.pecas as Array).size():
			continue
		var p: Dictionary = o.pecas[int(sel[k].i)]
		var v := _v3(p.pos)
		if str(o.id) == str(o0.id):
			v.y = ry
		if grid > 0.0:
			v.x = snappedf(v.x, grid)
			v.z = snappedf(v.z, grid)
		p.pos = [v.x, v.y, v.z]
		p.giro = rg
		n += 1
	return n


## Troca material e/ou cor das peças escolhidas ("" no material = o da peça; cor "" = sem tinta).
func restyle_pieces(sel: Array, material: Variant = null, cor: Variant = null) -> int:
	var n := 0
	for s in sel:
		var o := get_obra(str(s.obra))
		if o.is_empty() or int(s.i) >= (o.pecas as Array).size():
			continue
		var p: Dictionary = o.pecas[int(s.i)]
		if material != null:
			if str(material).is_empty():
				p.erase("material")
			else:
				p["material"] = str(material)
		if cor != null:
			if str(cor).is_empty():
				p.erase("cor")
			else:
				p["cor"] = str(cor)
		n += 1
	return n


# ------------------------------------------------------------------ regras e JSON (CN-10)

## Uma regra de construção deste mundo (a do mundo, ou o padrão da tabela).
func rule(k: String) -> float:
	var r: Array = cfg().get("regras", {}).get(k, [0.0, 0.0, 0.0, ""])
	return float(regras.get(k, r[0]))


## Confere regras novas: {ok, erros, regras (só as conhecidas, dentro dos limites)}.
static func check_rules(d: Variant) -> Dictionary:
	var out := {"ok": true, "erros": [], "regras": {}}
	if not d is Dictionary:
		return {"ok": false, "erros": ["As regras precisam ser um objeto JSON { }."], "regras": {}}
	var tab: Dictionary = cfg().get("regras", {})
	for k in d:
		if k == "descricao":
			continue
		if not tab.has(k):
			out.ok = false
			(out.erros as Array).append("Regra desconhecida: %s (conhecidas: %s)." % [k, ", ".join(tab.keys().filter(func(x: String) -> bool: return x != "descricao"))])
			continue
		var v: Variant = d[k]
		if not (v is float or v is int):
			out.ok = false
			(out.erros as Array).append("%s precisa ser um número." % k)
			continue
		var lim: Array = tab[k]
		if float(v) < float(lim[1]) or float(v) > float(lim[2]):
			out.ok = false
			(out.erros as Array).append("%s: %s fora de %s a %s." % [k, str(v), str(lim[1]), str(lim[2])])
			continue
		out.regras[k] = float(v)
	return out


## Confere uma obra vinda do modo especialista (JSON): tipos de peça, números, modo, função, limites.
## `orig` é a obra de agora: id, direção e altura não mudam por aqui. Devolve {ok, erros, obra}.
static func check_obra(d: Variant, orig: Dictionary) -> Dictionary:
	var errs := []
	if not d is Dictionary:
		return {"ok": false, "erros": ["A obra precisa ser um objeto JSON { }."], "obra": {}}
	var o: Dictionary = (d as Dictionary).duplicate(true)
	if o.has("id") and str(o.id) != str(orig.get("id")):
		errs.append("\"id\" não muda pelo JSON.")
	for k in ["id", "dir", "altura"]:
		o[k] = orig.get(k)                  # a âncora não muda por aqui (mova a obra com Ctrl+X)
	if not str(o.get("nome", "")).length() <= 60:
		errs.append("Nome com mais de 60 letras.")
	var modos: Array = (cfg().get("modos", {}) as Dictionary).keys()
	if not str(o.get("modo", "fisica")) in modos:
		errs.append("modo precisa ser um destes: %s." % ", ".join(modos))
	var funcs: Array = (cfg().get("funcoes", {}) as Dictionary).keys()
	if not str(o.get("funcao", "")).is_empty() and not str(o.funcao) in funcs:
		errs.append("funcao precisa ser vazia ou uma destas: %s." % ", ".join(funcs))
	var pcs: Variant = o.get("pecas")
	if not pcs is Array:
		errs.append("\"pecas\" precisa ser uma lista.")
	else:
		if (pcs as Array).size() > 2000:
			errs.append("Peças demais (%d; até 2000 por obra)." % (pcs as Array).size())
		var defs := pieces_def()
		for i in (pcs as Array).size():
			var p: Variant = pcs[i]
			if not p is Dictionary:
				errs.append("Peça %d não é um objeto." % (i + 1))
				continue
			if not defs.has(str(p.get("tipo", ""))):
				errs.append("Peça %d: tipo \"%s\" não existe." % [i + 1, str(p.get("tipo", ""))])
			for k2 in ["pos", "escala"]:
				var a: Variant = p.get(k2, [0, 0, 0] if k2 == "pos" else [1, 1, 1])
				if not (a is Array and (a as Array).size() == 3 and (a as Array).all(func(x: Variant) -> bool: return x is float or x is int)):
					errs.append("Peça %d: %s precisa ser [x, y, z] com números." % [i + 1, k2])
				elif k2 == "escala" and (a as Array).any(func(x: Variant) -> bool: return absf(float(x)) < 0.05 or absf(float(x)) > 20.0):
					errs.append("Peça %d: escala entre 0,05 e 20." % (i + 1))
				elif k2 == "pos" and (a as Array).any(func(x: Variant) -> bool: return absf(float(x)) > 500.0):
					errs.append("Peça %d: posição até 500 m da âncora." % (i + 1))
			if p.has("giro") and not (p.giro is float or p.giro is int):
				errs.append("Peça %d: giro precisa ser um número (graus)." % (i + 1))
			if p.has("cor") and not str(p.cor).is_empty() and not str(p.cor).is_valid_html_color():
				errs.append("Peça %d: cor \"%s\" não é uma cor." % [i + 1, str(p.cor)])
	if errs.size() > 12:
		errs = errs.slice(0, 12) + ["…e mais %d." % (errs.size() - 12)]
	return {"ok": errs.is_empty(), "erros": errs, "obra": o}


# ------------------------------------------------------------------ plantas (CN-03)

## Plantas da FORJA e as suas: {id: {nome, modo, funcao, pecas}}.
func blueprints() -> Dictionary:
	var out: Dictionary = (ProcLibrary.shared().section("plantas").get("lista", {}) as Dictionary).duplicate(true)
	var r := AtomicFile.read_plain_json(user_plants_path)
	if r.ok and r.data is Dictionary:
		for k in (r.data as Dictionary).get("lista", {}):
			out[k] = r.data.lista[k]
	return out


## Põe uma planta inteira numa obra nova, girada `giro` graus. Devolve a obra.
func place_blueprint(planta: Dictionary, d: PackedFloat64Array, altura: float, giro: float = 0.0) -> Dictionary:
	var o := new_obra(d, altura, str(planta.get("nome", "")))
	o.modo = str(planta.get("modo", "fisica"))
	o.funcao = str(planta.get("funcao", ""))
	var basis := Basis(Vector3.UP, deg_to_rad(giro))
	for pc in planta.get("pecas", []):
		var p: Dictionary = (pc as Dictionary).duplicate(true)
		var v := basis * _v3(p.get("pos", [0, 0, 0]))
		p.pos = [v.x, v.y, v.z]
		p.giro = float(p.get("giro", 0.0)) + giro
		add_piece(o, p)
	return o


## Guarda uma obra como planta sua (aparece em `blueprints`). Devolve o id da planta.
func save_blueprint(o: Dictionary, nome: String) -> String:
	var r := AtomicFile.read_plain_json(user_plants_path)
	var data: Dictionary = r.data if r.ok and r.data is Dictionary else {}
	if typeof(data.get("lista")) != TYPE_DICTIONARY:
		data["lista"] = {}
	var id := "minha_" + nome.to_lower().replace(" ", "_").validate_filename()
	data.lista[id] = {"nome": nome, "modo": str(o.get("modo", "fisica")), "funcao": str(o.get("funcao", "")), "pecas": (o.pecas as Array).duplicate(true)}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(user_plants_path.get_base_dir()))
	AtomicFile.write_plain_json(user_plants_path, data)
	return id


# ------------------------------------------------------------------ geometria

static func _v3(a: Variant) -> Vector3:
	if a is Array and (a as Array).size() >= 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.ZERO


## Transformação da peça no referencial da obra (posição, giro, escala, espelho).
static func piece_transform(p: Dictionary) -> Transform3D:
	var sc := _v3(p.get("escala", [1, 1, 1]))
	if bool(p.get("espelho", false)):
		sc.x = -sc.x
	var pos := _v3(p.get("pos", [0, 0, 0]))
	var basis := Basis(Vector3.UP, deg_to_rad(float(p.get("giro", 0.0))))
	if bool(p.get("ruina", false)):
		# Ruína: achatada, um pouco tombada, e o que estava no alto caiu no chão da obra.
		var dn: Dictionary = cfg().get("dano", {})
		sc.y *= float(dn.get("ruina_altura", 0.3))
		var hh := absi(hash(str(p.get("pos", []))))
		basis = basis * Basis(Vector3.RIGHT, deg_to_rad(float(hh % 13) - 6.0)) * Basis(Vector3.FORWARD, deg_to_rad(float((hh / 13) % 13) - 6.0))
		if pos.y > 0.5:
			pos.y = 0.0
	# Escala no eixo da própria peça (girada e depois esticada no comprimento dela).
	return Transform3D(basis * Basis.from_scale(sc), pos)


## Caixas de uma peça no referencial da obra: [[Transform3D, meia-medida Vector3]].
static func piece_boxes(p: Dictionary) -> Array:
	var def: Dictionary = pieces_def().get(str(p.get("tipo", "")), {})
	var xf := piece_transform(p)
	var out := []
	if def.has("modelo"):
		var sz := _v3(def.get("tamanho", [1, 1, 1]))
		return [[xf * Transform3D(Basis.IDENTITY, Vector3(0.0, sz.y * 0.5, 0.0)), sz * 0.5]]
	var skip: Array = def.get("sem_colisao", [])
	var prims: Array = def.get("prims", [])
	for k in prims.size():
		if k in skip or float(k) in skip:
			continue
		var pr: Array = prims[k]
		var kind := str(pr[0])
		var local: Transform3D
		var half: Vector3
		if kind == "b":
			local = Transform3D(Basis.from_euler(Vector3(0.0, deg_to_rad(float(pr[8])), deg_to_rad(float(pr[9])))), Vector3(pr[1], pr[2], pr[3]))
			half = Vector3(pr[4], pr[5], pr[6]) * 0.5
		elif kind == "bx":
			local = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(float(pr[8]))), Vector3(pr[1], pr[2], pr[3]))
			half = Vector3(pr[4], pr[5], pr[6]) * 0.5
		else:                                   # "c": a caixa em volta do tronco
			var rr := maxf(float(pr[4]), float(pr[5]))
			local = Transform3D(Basis.IDENTITY, Vector3(pr[1], float(pr[2]) + float(pr[6]) * 0.5, pr[3]))
			half = Vector3(rr, float(pr[6]) * 0.5, rr)
		out.append([xf * local, half])
	return out


## Qual peça da obra um raio (no referencial da obra) acerta primeiro: {indice, dist} ou vazio.
static func pick(o: Dictionary, origin: Vector3, dir: Vector3, max_dist: float = 200.0) -> Dictionary:
	var best := {}
	var bd := max_dist
	var pcs: Array = o.get("pecas", [])
	for i in pcs.size():
		for bx in piece_boxes(pcs[i]):
			var t := _ray_box(origin, dir, bx[0], bx[1])
			if t >= 0.0 and t < bd:
				bd = t
				best = {"indice": i, "dist": t}
	return best


## Raio contra caixa orientada: distância ou -1.
static func _ray_box(o: Vector3, d: Vector3, xf: Transform3D, half: Vector3) -> float:
	var inv := xf.affine_inverse()
	var lo := inv * o
	var ld := inv.basis * d
	var tmin := -INF
	var tmax := INF
	for a in 3:
		if absf(ld[a]) < 1e-9:
			if lo[a] < -half[a] or lo[a] > half[a]:
				return -1.0
			continue
		var t1 := (-half[a] - lo[a]) / ld[a]
		var t2 := (half[a] - lo[a]) / ld[a]
		tmin = maxf(tmin, minf(t1, t2))
		tmax = minf(tmax, maxf(t1, t2))
	if tmax < maxf(tmin, 0.0):
		return -1.0
	# O parâmetro t é o mesmo nos dois referenciais (a transformação é afim).
	var t := tmin if tmin >= 0.0 else tmax
	return t if t >= 0.0 else -1.0


## Posições para repetir uma peça em linha de `a` até `b` (passo = largura da peça × escala).
static func line_positions(tipo: String, a: Vector3, b: Vector3, giro: float, escala: Vector3) -> Array:
	var def: Dictionary = pieces_def().get(tipo, {})
	var w := float(def.get("tamanho", [1, 1, 1])[0]) * absf(escala.x)
	var dv := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var n := maxi(1, int(round(dv.length() / maxf(w, 0.1))) + 1)
	var out := []
	for i in n:
		out.append(a + dv.normalized() * w * float(i) if dv.length() > 0.01 else a)
	return out.slice(0, 200)


## Giro (graus) que deita a peça ao longo da linha de `a` até `b` (o comprimento dela, eixo x,
## segue o arrasto): parede e cerca arrastadas ficam emendadas, não atravessadas.
static func line_giro(a: Vector3, b: Vector3, fallback: float = 0.0) -> float:
	var dv := Vector3(b.x - a.x, 0.0, b.z - a.z)
	if dv.length() < 0.5:
		return fallback
	return rad_to_deg(atan2(-dv.z, dv.x))


## Posições para preencher o retângulo de `a` a `b` com a peça (passo = largura × fundo).
static func fill_positions(tipo: String, a: Vector3, b: Vector3, escala: Vector3) -> Array:
	var def: Dictionary = pieces_def().get(tipo, {})
	var sz: Array = def.get("tamanho", [1, 1, 1])
	var w := maxf(float(sz[0]) * absf(escala.x), 0.1)
	var dz := maxf(float(sz[2]) * absf(escala.z), 0.1)
	var nx := int(floor(absf(b.x - a.x) / w)) + 1
	var nz := int(floor(absf(b.z - a.z) / dz)) + 1
	var sx := signf(b.x - a.x) if absf(b.x - a.x) > 0.01 else 1.0
	var sz2 := signf(b.z - a.z) if absf(b.z - a.z) > 0.01 else 1.0
	var out := []
	for iz in mini(nz, 40):
		for ix in mini(nx, 40):
			out.append(Vector3(a.x + sx * w * ix, a.y, a.z + sz2 * dz * iz))
	return out
