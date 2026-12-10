class_name UniverseRules
extends RefCounted
## As leis gerais editáveis de um universo (caminho na definição, rótulo e limites). Usadas pelo
## editor de Regras do universo e pela Ajuda — ficam aqui para a Ajuda (core/) não depender do editor.

const LEIS := [
	{"caminho": "gravidade", "rotulo": "Gravidade", "min": 0.0, "max": 200.0},
	{"caminho": "dano.k_resistencia", "rotulo": "Peso da resistência (maior = resistência vale menos)", "min": 1.0, "max": 10000.0},
	{"caminho": "impulso_max", "rotulo": "Empurrão máximo", "min": 0.0, "max": 1000.0},
	{"caminho": "impulso_golpe", "rotulo": "Empurrão dos golpes", "min": 0.0, "max": 20.0},
	{"caminho": "hitstop_mult", "rotulo": "Congelamento no impacto (×)", "min": 0.0, "max": 10.0},
	{"caminho": "derrota.limite", "rotulo": "Integridade de derrota", "min": -1.0e6, "max": 1.0e6},
]
