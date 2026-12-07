# FORJA — Simulador de Universos

Sandbox 3D pessoal e offline para materializar heróis, poderes, mundos e histórias — e para simplesmente apertar **Jogar** e encontrar algo novo, gerado por seed.

## Baixar e atualizar
- Primeira vez: `git clone https://github.com/Generadevde/forja` (ou "Download ZIP" no GitHub) e abra a pasta no Godot 4.7.2.
- Depois: no menu, botão **⟳ Atualizar** → "Procurar atualização" → "Baixar e instalar" → "Reiniciar agora". Feche o editor do Godot antes, se estiver aberto. Dá para desfazer a última atualização na mesma tela.

## Abrir
1. Godot **4.7.2** (Linux). Abra a pasta pelo Project Manager (`Importar` → `project.godot`) ou rode `godot --path .`
2. Primeira vez: o editor importa os ícones; não há assets binários.
3. Tela inicial: **Início**, **Jogar**, **Criar**, **Testes**, **Biblioteca**.

Para começar em menos de um minuto: *Início → Batalha épica agora* ou *Acesso Rápido → Arena de Testes*.

Novidades da 0.2.3: botão **⟳ Atualizar** direto do GitHub.

Novidades da 0.2.2: **Criar → Regras do universo** (leis, propriedades padrão, estados) e **Criar → Forja de Eventos** (formulário com validação e teste na hora).

Novidades da 0.2.1: **Criar → Editor de grafo avançado** (nós, portas, erros no nó, bancada com trace passo a passo) e **Configurações → Teclas**.

Novidades da 0.2: **Jogar → Acontecimentos** (viva ou assista "A Chegada do Devorador", ou peça *Surpreenda-me*), dez arquétipos jogáveis no Laboratório (Gravitar, Brasa-Geada, Rajada, Mente de Ferro, Chamador, Muda, Espelho, Limiar, Raiz Viva, Ampulheta) e batalhas com emboscada, torneio e chefe em fases.

## Controles (arena)
| Ação | Tecla |
|---|---|
| Andar / correr / saltar (de novo no ar) / esquivar | WASD / Shift / Espaço / Ctrl ou C |
| Golpe — ou lançar a massa da mão | Botão esquerdo |
| Verbo ativo (pressionar, segurar, soltar) | Botão direito |
| Intensidade | Roda do mouse |
| Roda de verbos (câmera lenta opcional) | Q segurado |
| Aplicações favoritas | 1–5 |
| Travar alvo / cancelar canal | R / X |
| Trocar de personagem / espectador | Tab / F2 |
| Ajuda / trace do poder | F1 / F3 |
| Salvar instante / carregar / reiniciar | F5 / F9 / F8 |
| Próximo poder (cópias, vários poderes) | G |
| Acontecimento surpresa aqui e agora | F6 |

Exemplo com a Energia Vermelha: segure o botão direito para condensar, clique o esquerdo para lançar; segure Q e escolha **Revestir**, segure o direito e seus golpes ficam vermelhos e muito mais fortes; tecla 4 levanta uma muralha; tecla 5 detona tudo que estiver no campo.

## Onde fica o seu conteúdo
`~/.local/share/godot/app_userdata/FORJA/forja/` — biblioteca, lixeira, pacotes, sessões, benchmarks. Nada é enviado para a internet.

## Documentos
- `docs/FORJA_documento_mestre_v1.4.md` — visão completa (v1.0 intacta + capítulos 28–32: procedural, visual, Forja de Eventos, usabilidade, itens/inventário/evolução); especificações originais em `docs/especificacoes/`
- `docs/LACUNAS.md` — o que cada um dos dez arquétipos ainda não faz
- `PROBLEMAS.md` — registro numerado de todos os erros, limites e riscos (abertos e resolvidos)
- `docs/REVISAO_TECNICA.md` — revisão independente antes do código
- `ARCHITECTURE.md`, `DECISIONS.md`, `PROJECT_STATE.md`, `TESTS.md`
- `docs/referencias/` — as 11 imagens de referência visual

## Ferramentas
- `tools/testar.sh <godot>` — suíte de testes headless
- `tools/benchmark.sh <godot>` — compara Mobile / Forward+ / Compatibility no seu hardware
- `tools/capture.gd` — capturas de tela automáticas
