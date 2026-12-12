class_name PieceMeshes
extends RefCounted
## As peças das composições ambientais (pedras, troncos, ruínas, tendas, ossadas, cristais…):
## malhas low poly montadas em código com caixas e troncos de cone, coloridas por vértice (o
## mesmo material do terreno). `append` soma uma peça, já no lugar, a uma malha em construção —
## um ponto de interesse inteiro vira UMA malha.
## Primitivas: ["b", x, y, z, largura, altura, fundo, cor, giro_y°, tombo_z°] (caixa centrada)
##             ["c", x, y, z, raio_base, raio_topo, altura, lados, cor] (tronco de cone a partir da base)

const MADEIRA := "6b4a2e"
const MADEIRA_CLARA := "8a6a44"
const PEDRA := "77736c"
const PEDRA_ESCURA := "5d5a55"
const PEDRA_CLARA := "9a958b"
const FOLHA := "4a7a34"
const FOLHA_ESCURA := "2f5a2e"
const PANO := "c9b68a"
const OSSO := "e6dfcc"
const CRISTAL := "7fd6e8"
const PALHA := "d9c06a"
const TELHA := "8a4a36"
const MINERIO := "c98a3a"
const BRILHO := "c070ff"
const FERRO := "6a6f78"

const PECAS := {
	"rocha": [["c", 0, -0.3, 0, 1.0, 0.72, 0.75, 6, PEDRA], ["c", 0.08, 0.45, 0.05, 0.72, 0.0, 0.42, 6, PEDRA_CLARA]],
	"rocha_alta": [["c", 0, -0.4, 0, 0.9, 0.6, 2.6, 5, PEDRA_ESCURA], ["c", 0.05, 2.2, 0, 0.6, 0.15, 0.9, 5, PEDRA]],
	"laje": [["b", 0, 0.15, 0, 2.6, 0.3, 1.8, PEDRA_CLARA], ["b", 0, -0.1, 0, 3.0, 0.3, 2.2, PEDRA]],
	"pedra_marco": [["b", 0, 0.55, 0, 0.45, 1.3, 0.3, PEDRA_CLARA], ["b", 0, 0.0, 0, 0.7, 0.2, 0.55, PEDRA]],
	"monolito": [["b", 0, 9.0, 0, 5.0, 19.0, 3.2, "2a2830", 12], ["b", 0, 0.2, 0, 7.0, 0.8, 5.0, PEDRA_ESCURA, 12]],
	"minerio": [["c", 0, -0.2, 0, 0.5, 0.3, 0.6, 5, PEDRA_ESCURA], ["c", 0.1, 0.3, 0, 0.3, 0.05, 0.35, 4, MINERIO], ["c", -0.2, 0.2, 0.15, 0.2, 0.0, 0.3, 4, MINERIO]],
	"tronco": [["b", 0, 0.3, 0, 3.6, 0.6, 0.6, MADEIRA], ["b", 1.2, 0.65, 0.2, 0.8, 0.2, 0.2, MADEIRA_CLARA, 30]],
	"toco": [["c", 0, -0.1, 0, 0.42, 0.36, 0.6, 7, MADEIRA], ["c", 0, 0.5, 0, 0.36, 0.34, 0.03, 7, MADEIRA_CLARA]],
	"arbusto": [["c", 0, -0.1, 0, 0.9, 0.6, 0.8, 6, FOLHA_ESCURA], ["c", 0.1, 0.6, 0, 0.6, 0.0, 0.6, 6, FOLHA]],
	"arbusto_fruta": [["c", 0, -0.1, 0, 0.9, 0.6, 0.8, 6, FOLHA_ESCURA], ["c", 0.1, 0.6, 0, 0.6, 0.0, 0.6, 6, FOLHA], ["b", 0.5, 0.5, 0.2, 0.16, 0.16, 0.16, "c0392b"], ["b", -0.4, 0.6, -0.3, 0.16, 0.16, 0.16, "c0392b"], ["b", 0.1, 0.9, 0.4, 0.16, 0.16, 0.16, "d35400"]],
	"capim": [["c", 0, -0.05, 0, 0.14, 0.0, 0.8, 3, "6a9a3a"], ["c", 0.16, -0.05, 0.1, 0.11, 0.0, 0.62, 3, "7aaa44"], ["c", -0.13, -0.05, -0.09, 0.11, 0.0, 0.7, 3, "5a8a34"], ["c", 0.02, -0.05, -0.17, 0.1, 0.0, 0.55, 3, "86b04c"]],
	"flor": [["b", 0, 0.18, 0, 0.04, 0.36, 0.04, FOLHA], ["c", 0, 0.34, 0, 0.0, 0.16, 0.08, 5, "e8c24a"]],
	"arvore_grande": [["c", 0, -0.4, 0, 1.0, 0.6, 7.0, 7, MADEIRA], ["c", 0, 5.0, 0, 3.6, 5.0, 3.0, 7, FOLHA_ESCURA], ["c", 0, 8.0, 0, 5.0, 1.2, 4.0, 7, FOLHA]],
	"arvore_morta": [["c", 0, -0.3, 0, 0.45, 0.2, 5.0, 6, "4a4038"], ["b", 0.8, 3.4, 0, 1.8, 0.16, 0.16, "4a4038", 0, 35], ["b", -0.7, 2.6, 0.2, 1.5, 0.14, 0.14, "4a4038", 40, -40]],
	"arvore_fruta": [["c", 0, -0.2, 0, 0.25, 0.18, 1.8, 6, MADEIRA], ["c", 0, 1.4, 0, 1.3, 1.7, 1.0, 6, FOLHA], ["c", 0, 2.4, 0, 1.7, 0.3, 1.3, 6, "5a8a3a"], ["b", 0.9, 2.0, 0.3, 0.2, 0.2, 0.2, "c0392b"], ["b", -0.6, 2.3, -0.7, 0.2, 0.2, 0.2, "c0392b"]],
	"arvore_colossal": [["c", 0, -2.0, 0, 9.0, 5.0, 60.0, 9, MADEIRA], ["c", 0, 0.0, 0, 14.0, 6.0, 8.0, 9, "5a3f28"], ["c", 0, 46.0, 0, 30.0, 44.0, 16.0, 9, FOLHA_ESCURA], ["c", 0, 62.0, 0, 44.0, 20.0, 22.0, 9, FOLHA], ["c", 0, 84.0, 0, 20.0, 0.0, 14.0, 9, "5a8a3a"]],
	"muro": [["b", 0, 0.8, 0, 4.0, 1.9, 0.6, PEDRA], ["b", -1.3, 2.0, 0, 1.2, 0.7, 0.6, PEDRA_CLARA], ["b", 1.6, 0.2, 0.7, 0.8, 0.5, 0.6, PEDRA_ESCURA, 25]],
	"coluna": [["c", 0, -0.2, 0, 0.5, 0.5, 0.5, 8, PEDRA_CLARA], ["c", 0, 0.3, 0, 0.36, 0.33, 3.4, 8, PEDRA_CLARA], ["b", 0, 3.8, 0, 0.9, 0.3, 0.9, PEDRA]],
	"arco": [["b", -1.6, 2.0, 0, 0.8, 4.4, 0.8, PEDRA], ["b", 1.6, 2.0, 0, 0.8, 4.4, 0.8, PEDRA], ["b", 0, 4.5, 0, 4.4, 0.8, 0.9, PEDRA_CLARA]],
	"estatua": [["b", 0, 0.4, 0, 1.2, 0.9, 1.2, PEDRA], ["b", 0, 1.7, 0, 0.7, 1.7, 0.45, PEDRA_CLARA], ["b", 0, 2.8, 0, 0.42, 0.45, 0.4, PEDRA_CLARA], ["b", 0.55, 2.0, 0, 0.22, 1.1, 0.22, PEDRA_CLARA, 0, -20]],
	"lapide": [["b", 0, 0.45, 0, 0.6, 1.0, 0.16, PEDRA_CLARA], ["b", 0, 0.02, 0.5, 0.7, 0.08, 1.0, "5a4a3a"]],
	"casa_ruina": [["b", -2.6, 1.3, 0, 0.4, 2.9, 5.0, PEDRA_CLARA], ["b", 0, 0.9, -2.5, 5.2, 2.1, 0.4, PEDRA_CLARA], ["b", 2.6, 0.6, 0.8, 0.4, 1.5, 3.4, PEDRA], ["b", 1.0, 0.4, 2.5, 3.0, 1.1, 0.4, PEDRA], ["b", 0.6, 0.15, 0.2, 2.4, 0.3, 0.3, MADEIRA, 35], ["c", -1.2, -0.2, 1.0, 0.9, 0.5, 0.6, 5, PEDRA_ESCURA]],
	"torre_ruina": [["c", 0, -0.4, 0, 3.4, 3.0, 7.0, 8, PEDRA], ["c", 0, 6.6, 0, 3.0, 2.9, 2.6, 5, PEDRA_CLARA], ["b", 2.6, 0.4, 2.0, 1.6, 1.0, 1.4, PEDRA_ESCURA, 20]],
	"torre": [["c", 0, -0.4, 0, 2.6, 2.2, 9.0, 8, PEDRA], ["c", 0, 8.6, 0, 2.9, 2.9, 1.2, 8, PEDRA_CLARA], ["c", 0, 9.8, 0, 3.2, 0.0, 2.6, 8, TELHA], ["b", 0, 1.0, 2.3, 1.0, 2.0, 0.2, MADEIRA]],
	"cabana": [["b", 0, 1.2, 0, 4.2, 2.4, 3.6, MADEIRA_CLARA], ["c", 0, 2.4, 0, 3.6, 0.0, 1.9, 4, MADEIRA], ["b", 0, 0.9, 1.85, 0.9, 1.8, 0.12, MADEIRA]],
	"celeiro": [["b", 0, 2.0, 0, 7.0, 4.0, 5.0, "8a3a2e"], ["c", 0, 4.0, 0, 5.6, 0.0, 2.6, 4, "5a3a2e"], ["b", 0, 1.4, 2.55, 2.2, 2.8, 0.12, MADEIRA_CLARA]],
	"moinho": [["c", 0, -0.4, 0, 2.4, 1.6, 8.0, 8, PEDRA_CLARA], ["c", 0, 7.6, 0, 2.0, 0.0, 2.2, 8, TELHA], ["b", 0, 6.2, 1.9, 9.0, 0.5, 0.12, MADEIRA_CLARA, 0, 45], ["b", 0, 6.2, 1.9, 9.0, 0.5, 0.12, MADEIRA_CLARA, 0, -45]],
	"poco": [["c", 0, -0.2, 0, 1.0, 1.0, 1.0, 8, PEDRA], ["b", -0.8, 1.5, 0, 0.14, 1.6, 0.14, MADEIRA], ["b", 0.8, 1.5, 0, 0.14, 1.6, 0.14, MADEIRA], ["b", 0, 2.3, 0, 2.2, 0.16, 0.9, TELHA]],
	"tenda": [["c", 0, 0.0, 0, 1.9, 0.0, 2.0, 4, PANO], ["b", 0, 0.5, 1.2, 0.7, 1.0, 0.05, "8a7a5a"]],
	"fogueira": [["c", 0, -0.05, 0, 0.7, 0.6, 0.18, 7, PEDRA_ESCURA], ["b", 0, 0.16, 0, 0.9, 0.12, 0.12, "2a2420", 30], ["b", 0, 0.2, 0, 0.9, 0.12, 0.12, "2a2420", -40]],
	"caixote": [["b", 0, 0.35, 0, 0.8, 0.7, 0.8, MADEIRA_CLARA], ["b", 0, 0.72, 0, 0.86, 0.06, 0.86, MADEIRA]],
	"cerca": [["b", -1.1, 0.5, 0, 0.12, 1.0, 0.12, MADEIRA], ["b", 1.1, 0.5, 0, 0.12, 1.0, 0.12, MADEIRA], ["b", 0, 0.75, 0, 2.4, 0.1, 0.06, MADEIRA_CLARA], ["b", 0, 0.4, 0, 2.4, 0.1, 0.06, MADEIRA_CLARA]],
	"poste": [["b", 0, 1.4, 0, 0.16, 2.8, 0.16, MADEIRA], ["b", 0.35, 2.5, 0, 0.7, 0.1, 0.1, MADEIRA], ["b", 0.65, 2.25, 0, 0.22, 0.3, 0.22, "e8c24a"]],
	"espantalho": [["b", 0, 1.0, 0, 0.1, 2.0, 0.1, MADEIRA], ["b", 0, 1.5, 0, 1.6, 0.1, 0.1, MADEIRA], ["b", 0, 1.35, 0, 0.6, 0.7, 0.2, "7a5a3a"], ["b", 0, 1.95, 0, 0.34, 0.34, 0.34, PALHA], ["c", 0, 2.1, 0, 0.42, 0.0, 0.3, 6, "5a4a2e"]],
	"plantacao": [["b", 0, 0.12, -1.6, 8.0, 0.24, 0.5, "6a8a3a"], ["b", 0, 0.12, -0.55, 8.0, 0.24, 0.5, PALHA], ["b", 0, 0.12, 0.55, 8.0, 0.24, 0.5, "6a8a3a"], ["b", 0, 0.12, 1.6, 8.0, 0.24, 0.5, PALHA], ["b", 0, 0.0, 0, 8.4, 0.06, 4.2, "5a4632"]],
	"osso": [["b", 0, 0.08, 0, 1.0, 0.14, 0.14, OSSO], ["b", 0.5, 0.08, 0, 0.22, 0.2, 0.26, OSSO], ["b", -0.5, 0.08, 0, 0.22, 0.2, 0.26, OSSO]],
	"costela": [["b", 0, 0.12, 0, 0.3, 0.24, 2.4, OSSO], ["b", 0.5, 0.7, 0, 0.14, 1.5, 0.14, OSSO, 0, -24], ["b", -0.5, 0.7, 0, 0.14, 1.5, 0.14, OSSO, 0, 24], ["b", 0.5, 0.7, 0.8, 0.14, 1.4, 0.14, OSSO, 0, -24], ["b", -0.5, 0.7, 0.8, 0.14, 1.4, 0.14, OSSO, 0, 24], ["b", 0.5, 0.65, -0.8, 0.14, 1.3, 0.14, OSSO, 0, -24], ["b", -0.5, 0.65, -0.8, 0.14, 1.3, 0.14, OSSO, 0, 24]],
	"cranio": [["b", 0, 0.5, 0, 1.0, 0.9, 1.3, OSSO], ["b", 0, 0.25, 0.9, 0.7, 0.4, 0.7, OSSO], ["b", 0.26, 0.6, 0.66, 0.2, 0.2, 0.06, "2a2420"], ["b", -0.26, 0.6, 0.66, 0.2, 0.2, 0.06, "2a2420"]],
	"cristal": [["c", 0, -0.2, 0, 0.3, 0.42, 1.0, 5, CRISTAL], ["c", 0, 0.8, 0, 0.42, 0.0, 0.9, 5, "b0ecf6"], ["c", 0.4, -0.2, 0.1, 0.18, 0.0, 0.9, 4, CRISTAL]],
	"fenda": [["b", 0, 0.03, 0, 5.0, 0.06, 0.5, BRILHO, 12], ["b", 1.2, 0.04, 0.5, 2.4, 0.06, 0.3, "e0b0ff", -25], ["b", -1.4, 0.04, -0.4, 2.0, 0.06, 0.26, "e0b0ff", 40]],
	"estandarte": [["b", 0, 1.6, 0, 0.1, 3.2, 0.1, MADEIRA, 0, 8], ["b", 0.42, 2.6, 0, 0.8, 1.0, 0.04, "8a2a2a", 0, 8]],
	"arma_fincada": [["b", 0, 0.5, 0, 0.08, 1.0, 0.03, FERRO, 0, 12], ["b", 0.1, 1.0, 0, 0.36, 0.06, 0.06, FERRO, 0, 12], ["b", 0.14, 1.15, 0, 0.06, 0.3, 0.06, MADEIRA, 0, 12]],
}

static var _cache := {}


## Uma peça sozinha como malha (para instanciar em massa: arbustos e capim do chão).
static func mesh_of(peca: String, tint: Variant = null) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	append(st, peca, Vector3.ZERO, 0.0, 1.0, tint)
	st.generate_normals()
	return st.commit()


static func has(peca: String) -> bool:
	return PECAS.has(peca)


## Soma a peça à malha em construção, girada, escalada e posta em `origin`. `tint` (ou null) puxa
## a cor para a do mundo (um mundo de chão roxo tem pedra arroxeada).
static func append(st: SurfaceTool, peca: String, origin: Vector3, rot: float, s: float, tint: Variant = null) -> void:
	var xf := Transform3D(Basis(Vector3.UP, rot).scaled(Vector3.ONE * s), origin)
	for pr in PECAS.get(peca, PECAS.rocha):
		if str(pr[0]) == "b":
			var col := _col(str(pr[7]), tint)
			var local := Transform3D(Basis.from_euler(Vector3(0.0, deg_to_rad(float(pr[8]) if pr.size() > 8 else 0.0), deg_to_rad(float(pr[9]) if pr.size() > 9 else 0.0))), Vector3(pr[1], pr[2], pr[3]))
			_box(st, xf * local, Vector3(pr[4], pr[5], pr[6]) * 0.5, col)
		else:
			_cone(st, xf, Vector3(pr[1], pr[2], pr[3]), float(pr[4]), float(pr[5]), float(pr[6]), int(pr[7]), _col(str(pr[8]), tint))


static func _col(hex: String, tint: Variant) -> Color:
	var c := Color(hex)
	if tint is Color and hex in [PEDRA, PEDRA_ESCURA, PEDRA_CLARA]:
		c = c.lerp(tint, 0.35)
	return c


static func _box(st: SurfaceTool, xf: Transform3D, h: Vector3, col: Color) -> void:
	var c := [Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z),
		Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z)]
	var faces := [[0, 3, 2, 1, 0.86], [4, 5, 6, 7, 0.94], [0, 4, 7, 3, 0.9], [1, 2, 6, 5, 0.9], [3, 7, 6, 2, 1.0], [0, 1, 5, 4, 0.7]]
	for f in faces:
		var cc := Color(col.r * float(f[4]), col.g * float(f[4]), col.b * float(f[4]))
		for idx in [0, 1, 2, 0, 2, 3]:
			st.set_color(cc)
			st.add_vertex(xf * (c[int(f[idx])] as Vector3))


static func _cone(st: SurfaceTool, xf: Transform3D, base: Vector3, r0: float, r1: float, h: float, seg: int, col: Color) -> void:
	for k in seg:
		var a0 := TAU * k / seg
		var a1 := TAU * (k + 1) / seg
		var b0 := base + Vector3(cos(a0) * r0, 0, sin(a0) * r0)
		var b1 := base + Vector3(cos(a1) * r0, 0, sin(a1) * r0)
		var t0 := base + Vector3(cos(a0) * r1, h, sin(a0) * r1)
		var t1 := base + Vector3(cos(a1) * r1, h, sin(a1) * r1)
		var shade := 0.82 + 0.18 * (0.5 + 0.5 * cos(a0 - 0.8))
		var cc := Color(col.r * shade, col.g * shade, col.b * shade)
		for p in [b0, t0, b1, b1, t0, t1]:
			st.set_color(cc)
			st.add_vertex(xf * p)
		if r1 > 0.01:
			for p2 in [base + Vector3(0, h, 0), t1, t0]:
				st.set_color(col)
				st.add_vertex(xf * p2)
