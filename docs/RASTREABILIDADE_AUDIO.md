# Rastreabilidade — Anexo VIII (FORJA Audio, §287–350)

Fonte: `docs/especificacoes/ANEXO_VIII_FORJA_AUDIO_E_CONTROLE_DE_QUALIDADE.txt` (no repositório
público, os trechos sobre personagens autorais ficam só como nota; a cópia completa está fora do git).
Ordem das fases: §344 (A0–A9), encaixadas na fila do criador (resposta 10.1): áudio logo depois das
viagens, junto com o clima básico.

Estados: F feito, P parcial, A ausente, D depende de outra etapa. Nível de maturidade (diretriz de
qualidade): 0 inexistente, 1 protótipo, 2 funcional, 3 integrado, 4 refinado, 5 validado. Nenhum item
de áudio passa de 3 antes da **escuta humana** (resposta 7.1) e da medição na máquina-alvo.

## §287 — Auditoria (fase A0, feita na 0.7.2)

| O que se procurou | O que havia antes da 0.7.2 |
|---|---|
| AudioServer, buses | `default_bus_layout.tres` com Master, Combate, Interface, Ambiente, Musica, Voz; volumes de mestre/combate/interface aplicados em `Forja._apply_settings` |
| AudioStreamPlayer (2D/3D), AudioListener3D | nenhum uso: **o jogo não tocava som nenhum** |
| AudioStreamGenerator, WAV, Polyphonic, Interactive, Synchronized | nenhum uso |
| AudioEffect | nenhum |
| Assets sonoros | nenhum arquivo .wav/.ogg/.mp3 |
| EventBus (`core/event_bus.gd`) | sinais `fx` (golpe, impacto, explosão, feixes, portais…), `struck`, `defeated`, `narrative` ("musica" vira só um aviso na tela; "clima" muda só a cor do ambiente) |
| PowerVM, CombatResolver, BeamSystem | emitem `fx` (31 tipos), nada sonoro |
| Sistema de clima | só a ação "clima" dos acontecimentos (cor/neblina); o planeta tem clima macro (temperatura, umidade) sem tempo meteorológico |
| Diálogos, Cinema | falas em texto; Cinema sem trilha de áudio |
| Configurações | volume geral e do combate no menu |
| Testes | nenhum de áudio |

Conclusão: nada a reaproveitar além dos buses e das configurações; sem sistema concorrente.
Decisão: um único `SoundWorld` por simulação (fonte de verdade dos eventos sonoros) e um único
`AudioRuntime` que toca só o que sai dele.

## Matriz

| § | Requisito | O que existe | Estado | Nível | Teste |
|---|---|---|---|---|---|
| 287 | Auditoria | tabela acima | F | 3 | — |
| 288 | Arquitetura (6 responsabilidades) | Audio World = `SoundWorld` + `SoundProfiles`; Audio Mixer = buses + `AudioRuntime` + `VoicePool`; Sound Forge = `AudioSynth` (presets); Music/Voice/Director ainda não | P | 2 | test_audio_fundacao |
| 289 | Eventos sonoros universais | evento com id, causa, autor, equipe, posição local, posição planetária, instante, natureza, nível dB a 1 m, frequência, duração, canal, prioridade, preset, alcance, meio; existe sem tocar; diegético × interface pelo canal | P (falta dimensão, direcionalidade, replay) | 3 | test_eventos_sonoros_da_simulacao |
| 290–293 | Sound Forge, grafos de síntese, procedural, camadas | 15 presets sintetizados (receitas fixas, variação por semente, determinísticos); sem editor nem grafo | P | 2 | test_sintese_deterministica |
| 294–295 | Identidade sonora dos poderes, magnitude | cada efeito de poder tem perfil; escala do efeito soma 10·log10 dB | P | 2 | test_eventos_sonoros_da_simulacao |
| 296 | Propagação | esfera (−6 dB/dobro) + absorção do ar por frequência; alcance pelo limiar | P (sem obstáculos) | 3 | test_nivel_cai_com_a_distancia |
| 297 | Áudio espacial 3D | vozes 3D na posição do evento, panorâmica, volume pelo nível no ouvido (câmera), vozes acompanham a troca de origem | P (sem HRTF, sem Doppler) | 2 | captura + test_vozes |
| 298 | Oclusão, reverberação | — | A | 0 | — |
| 299 | Materiais sonoros | material do chão pelo bioma (grama, terra, areia, neve, pedra, água) para passos e quedas | P (só chão) | 3 | test_passos_pelo_material_e_queda |
| 300 | Personagens | passos pela massa, velocidade e passada; quedas pela velocidade; derrota | P | 3 | idem |
| 301 | Criaturas | pássaros no fundo de ambiente (dia calmo, grama por perto) | P | 1 | — |
| 302 | Sonorização climática | vento (forte voando rápido ou alto), chuva em laço sem emenda, trovões como eventos do mundo (os NPCs ouvem, não atraem), mascaramento dos sons baixos pela chuva e vento | P | 3 | test_clima_basico |
| 303–304 | Civilizações, cotidiano | — (depende das cidades) | D | 0 | — |
| 305–317 | Music Forge, instrumentos, piano roll, teoria, composição, adaptativa, Director, temas | — | A | 0 | — |
| 318–320 | Voice Forge, diálogos, narração | texto continua sendo o caminho obrigatório (resposta 7.3); voz do sistema opcional e desligada | A | 0 | — |
| 321 | Audição dos NPCs | NPC ouve pelo nível no ouvido (limiar, propriedade `audicao`); som de inimigo ou alto demais → vai ver; quem tem vida própria sai da rotina; registrado na crônica do combate | P (sem identificar a fonte pelo timbre) | 3 | test_npc_ouve_e_vai_ver |
| 322 | Som como poder | — | A | 0 | — |
| 323 | Integração temporal/dimensional | — | A | 0 | — |
| 324 | Mixer | canais Mundo, Combate, Ambiente, Música, Voz, Interface (+ Mestre), volumes nas configurações com uma tabela só | P (sem efeitos por canal) | 3 | — |
| 325 | Ducking | — | A | 0 | — |
| 326 | Acessibilidade | legendas de som (o quê e de onde), áudio mono | P | 3 | captura `legendas` |
| 327–328 | Importação, exportação | prévia WAV dos presets (`tools/audio_amostras.gd`); nada é baixado (resposta 7.2) | P | 1 | — |
| 329–330 | Cinema | — | D | 0 | — |
| 331 | Persistência | configurações de áudio salvas; eventos sonoros não são estado (somem) | P | 2 | — |
| 332 | Streaming planetário | vozes e memória do que se ouviu acompanham a troca de origem; posição planetária no evento | P | 2 | — |
| 333 | Virtualização e prioridade | 24 vozes, prioridade + nível no ouvido, som inaudível vira virtual (existe para os NPCs, não toca) | P | 3 | test_vozes_prioridade_e_virtualizacao |
| 334 | Desempenho | síntese em thread no começo da partida; não medido na máquina-alvo | P | 1 | — |
| 335–336 | Laboratório e interface de áudio | — | A | 0 | — |
| 337–338 | Presets e trilhas de referência | 15 presets sonoros; sem trilhas | P | 1 | — |
| 339–340 | Demonstrações de personagens autorais | isoladas, sem mudar fichas (resposta 4.x); ainda não | A | 0 | — |
| 341 | Teste integrado (batalha ao rancho) | — | A | 0 | — |
| 342–343 | Testes automatizados e de carga | 6 testes de fundação; carga ainda não | P | 2 | test_audio_fundacao |
| 344–350 | Ordem, execução, revisões, proibições | A0–A2 em andamento na ordem; nada baixado, nada publicado, sem voz clonada | P | — | — |
