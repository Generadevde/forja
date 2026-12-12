class_name SoundProfiles
extends RefCounted
## Perfis sonoros de referência (Anexo VIII §289, §294, §299): o que cada acontecimento da
## simulação soa no mundo — nível a 1 m (dB SPL), frequência dominante, duração, canal do mixer,
## prioridade e o preset de síntese. Um universo pode trocar ou acrescentar perfis pela regra
## "sons" ({natureza: {db, freq, dur, canal, prio, preset}}). Valores de referência, ajustáveis:
## a escuta humana ainda vai calibrar (resposta 7.1).

const CANAIS := ["mundo", "combate", "ambiente", "musica", "voz", "interface"]

## Efeito visual da simulação (bus.fx) → som. "escala" do efeito soma 10·log10(escala) dB.
const DE_FX := {
	"impacto": {"natureza": "impacto_energia", "db": 82.0, "freq": 380.0, "dur": 0.45, "canal": "combate", "prio": 3, "preset": "impacto"},
	"explosao": {"natureza": "explosao", "db": 112.0, "freq": 110.0, "dur": 1.8, "canal": "combate", "prio": 5, "preset": "explosao"},
	"choque": {"natureza": "choque", "db": 74.0, "freq": 1100.0, "dur": 0.2, "canal": "combate", "prio": 2, "preset": "choque"},
	"golpe": {"natureza": "golpe", "db": 76.0, "freq": 320.0, "dur": 0.25, "canal": "combate", "prio": 3, "preset": "golpe"},
	"golpe_vazio": {"natureza": "golpe_vazio", "db": 52.0, "freq": 1700.0, "dur": 0.25, "canal": "combate", "prio": 1, "preset": "sopro"},
	"lancar": {"natureza": "lancamento", "db": 66.0, "freq": 1300.0, "dur": 0.35, "canal": "combate", "prio": 2, "preset": "sopro"},
	"dash": {"natureza": "investida", "db": 62.0, "freq": 1500.0, "dur": 0.3, "canal": "combate", "prio": 2, "preset": "sopro"},
	"salto": {"natureza": "salto", "db": 50.0, "freq": 300.0, "dur": 0.15, "canal": "mundo", "prio": 1, "preset": "passo"},
	"salto_ar": {"natureza": "salto_ar", "db": 58.0, "freq": 900.0, "dur": 0.3, "canal": "combate", "prio": 1, "preset": "sopro"},
	"teleporte": {"natureza": "teleporte", "db": 70.0, "freq": 2400.0, "dur": 0.5, "canal": "combate", "prio": 3, "preset": "deslocamento"},
	"portal": {"natureza": "portal", "db": 60.0, "freq": 200.0, "dur": 1.0, "canal": "combate", "prio": 2, "preset": "deslocamento"},
	"portal_travessia": {"natureza": "portal", "db": 62.0, "freq": 500.0, "dur": 0.5, "canal": "combate", "prio": 2, "preset": "deslocamento"},
	"feixe_inicio": {"natureza": "feixe", "db": 88.0, "freq": 220.0, "dur": 0.6, "canal": "combate", "prio": 4, "preset": "energia"},
	"feixe_fim": {"natureza": "feixe_fim", "db": 66.0, "freq": 260.0, "dur": 0.3, "canal": "combate", "prio": 2, "preset": "energia"},
	"confronto_inicio": {"natureza": "confronto", "db": 100.0, "freq": 150.0, "dur": 1.2, "canal": "combate", "prio": 5, "preset": "energia"},
	"confronto_fim": {"natureza": "explosao", "db": 108.0, "freq": 90.0, "dur": 2.0, "canal": "combate", "prio": 5, "preset": "explosao"},
	"cura": {"natureza": "cura", "db": 54.0, "freq": 1400.0, "dur": 0.8, "canal": "combate", "prio": 2, "preset": "sino"},
	"retorno": {"natureza": "retorno", "db": 60.0, "freq": 700.0, "dur": 0.9, "canal": "combate", "prio": 3, "preset": "sino"},
	"invocar": {"natureza": "invocacao", "db": 66.0, "freq": 480.0, "dur": 0.7, "canal": "combate", "prio": 3, "preset": "deslocamento"},
	"transformar": {"natureza": "transformacao", "db": 74.0, "freq": 260.0, "dur": 0.9, "canal": "combate", "prio": 3, "preset": "energia"},
	"campo": {"natureza": "campo", "db": 62.0, "freq": 170.0, "dur": 1.2, "canal": "combate", "prio": 2, "preset": "energia"},
	"campo_fim": {"natureza": "campo_fim", "db": 52.0, "freq": 200.0, "dur": 0.4, "canal": "combate", "prio": 1, "preset": "sopro"},
	"dissipar": {"natureza": "dissipar", "db": 52.0, "freq": 2000.0, "dur": 0.4, "canal": "combate", "prio": 1, "preset": "sopro"},
	"revestir": {"natureza": "revestir", "db": 60.0, "freq": 650.0, "dur": 0.5, "canal": "combate", "prio": 2, "preset": "energia"},
	"moldar": {"natureza": "moldar", "db": 58.0, "freq": 600.0, "dur": 0.5, "canal": "combate", "prio": 1, "preset": "energia"},
	"recolher": {"natureza": "recolher", "db": 50.0, "freq": 900.0, "dur": 0.3, "canal": "combate", "prio": 1, "preset": "sopro"},
	"ancorar": {"natureza": "ancorar", "db": 58.0, "freq": 300.0, "dur": 0.3, "canal": "combate", "prio": 1, "preset": "golpe"},
	"agarrar": {"natureza": "agarrar", "db": 56.0, "freq": 400.0, "dur": 0.25, "canal": "combate", "prio": 1, "preset": "golpe"},
	"copiar": {"natureza": "copia", "db": 58.0, "freq": 1600.0, "dur": 0.6, "canal": "combate", "prio": 2, "preset": "deslocamento"},
}

## Som do material que reage (Etapa 8, MT-05): cada família soa do seu jeito. O efeito "material"
## da simulação traz a família; "conserto" é o som de quem arruma.
const MATERIAL := {
	"metal": {"natureza": "material_metal", "db": 80.0, "freq": 1900.0, "dur": 0.5, "canal": "combate", "prio": 3, "preset": "sino"},
	"madeira": {"natureza": "material_madeira", "db": 72.0, "freq": 420.0, "dur": 0.3, "canal": "combate", "prio": 2, "preset": "golpe"},
	"pedra": {"natureza": "material_pedra", "db": 78.0, "freq": 160.0, "dur": 0.5, "canal": "combate", "prio": 3, "preset": "queda"},
	"vidro": {"natureza": "material_vidro", "db": 76.0, "freq": 3200.0, "dur": 0.4, "canal": "combate", "prio": 3, "preset": "choque"},
	"tecido": {"natureza": "material_pano", "db": 50.0, "freq": 1200.0, "dur": 0.3, "canal": "combate", "prio": 1, "preset": "sopro"},
	"osso": {"natureza": "material_osso", "db": 66.0, "freq": 700.0, "dur": 0.25, "canal": "combate", "prio": 2, "preset": "golpe"},
	"gelo": {"natureza": "material_gelo", "db": 64.0, "freq": 2600.0, "dur": 0.4, "canal": "combate", "prio": 2, "preset": "choque"},
	"conserto": {"natureza": "conserto", "db": 62.0, "freq": 1500.0, "dur": 0.4, "canal": "mundo", "prio": 1, "preset": "sino"},
}

## Sons do corpo (não vêm de efeito visual).
const CORPO := {
	"passo": {"db": 46.0, "freq": 500.0, "dur": 0.08, "canal": "mundo", "prio": 0, "preset": "passo"},
	"queda": {"db": 70.0, "freq": 120.0, "dur": 0.35, "canal": "mundo", "prio": 2, "preset": "queda"},
	"derrota": {"db": 72.0, "freq": 110.0, "dur": 0.5, "canal": "combate", "prio": 3, "preset": "queda"},
	"trovao": {"db": 128.0, "freq": 70.0, "dur": 3.5, "canal": "ambiente", "prio": 4, "preset": "trovao"},
}

## Rótulo das legendas de som (acessibilidade, §326).
const ROTULO := {
	"impacto_energia": "impacto de energia", "explosao": "explosão", "choque": "estalo", "golpe": "golpe",
	"golpe_vazio": "golpe no ar", "lancamento": "disparo", "investida": "investida", "salto_ar": "impulso no ar",
	"teleporte": "teleporte", "portal": "portal", "feixe": "feixe de energia", "feixe_fim": "feixe se apaga",
	"confronto": "confronto de energia", "cura": "cura", "retorno": "alguém se levanta", "invocacao": "invocação",
	"transformacao": "transformação", "campo": "campo de força", "passo": "passos", "queda": "queda", "derrota": "alguém cai",
	"trovao": "trovão",
	"material_metal": "metal cedendo", "material_madeira": "madeira rachando", "material_pedra": "pedra trincando", "material_vidro": "vidro estilhaçando",
	"material_pano": "pano rasgando", "material_osso": "osso estalando", "material_gelo": "gelo trincando", "conserto": "conserto",
}


## Perfil efetivo (o universo pode sobrescrever pela regra "sons").
static func profile(natureza: String, base: Dictionary, rules: Dictionary) -> Dictionary:
	var p := base.duplicate()
	var over: Dictionary = rules.get("sons", {}).get(natureza, {})
	p.merge(over, true)
	return p


## Nível (dB a 1 m) de um passo: mais pesado e mais rápido, mais alto; neve e grama abafam.
static func footstep_db(mass_kg: float, speed: float, material: String) -> float:
	var db := 46.0 + 10.0 * log(maxf(mass_kg, 1.0) / 70.0) / log(10.0) + clampf((speed - 2.0) * 1.6, -6.0, 12.0)
	match material:
		"grama", "neve", "areia":
			db -= 4.0
		"pedra":
			db += 3.0
		"agua":
			db += 2.0
	return db


## Comprimento da passada (m) pela altura e pela velocidade.
static func stride(height: float, speed: float) -> float:
	return clampf(height * 0.42 + speed * 0.09, 0.45, 3.5)
