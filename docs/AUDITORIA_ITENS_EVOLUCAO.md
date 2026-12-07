# Auditoria antes de itens, inventário e evolução (07/12/2026)

Pedido: `docs/especificacoes/itens_inventario_evolucao.md`. Objetivo da auditoria: saber o que já existe, o que pode ser reaproveitado e o que falta, para não duplicar motores.

## Já existe e funciona (com testes)
- **Propriedades** (`runtime/properties/property_set.gd`): tipos, base, mín/máx, `max_de`, teto "sem_teto" finito, regen, modificadores (somar/multiplicar/sobrescrever/mínimo/máximo) com fonte, duração e empilhamento, vínculos entre propriedades com proteção contra ciclo, snapshot. → base das propriedades de itens e da evolução (modificadores permanentes com fonte rastreável impedem acúmulo duplicado ao equipar/desequipar).
- **Objetos físicos**: entidades com `preset_propriedades: "objeto"` (rocha, caixote, armadura do Vilg, artefatos gerados), tag `solto`, colisão, telecinese (`agarrar`/`arremessar`), arremesso com dano por massa × velocidade, destruição pela política de derrota. → corpo físico de itens no mundo.
- **Retorno condicionado a objeto** (Vilg): política de derrota `retorno` com condição `proximidade_tag`, testada. → Caso A já tem metade: falta a armadura virar item equipável/transportável.
- **Poderes** (`runtime/powers/*`): grafos compilados para IR, VM com orçamento, eventos `pressionar/segurar/soltar/acertar/cancelar/intervalo/receber_dano/derrotado`, 72 tipos de nó, passivos, cópia sem recursão, troca de poder, transformação. → poderes de itens e gatilhos novos entram como eventos do mesmo motor.
- **Combate** (`runtime/combat/*`): resolvedor único (dano com penetração, cura, empurrão, derrota), estados do universo (modificadores, dano por segundo, impedimentos, pilhas, cancelamento). → armas/escudos passam informação ao mesmo resolvedor.
- **Eventos e persistência do universo** (`runtime/events/*`): gatilhos, condições E/OU/NÃO, ações, desfechos, cronologia, memórias, mortes, transformações permanentes, relações, variáveis, leis, agendados, níveis detalhado/resumido. → histórico individual e consequências de itens/evolução.
- **IA** (`runtime/ai/combat_ai.gd`): mesmas intenções do jogador, dicas de papel por verbo, comportamentos (civil, protetor, oportunista), relações, revide. → base para objetivos e rotinas (Etapa E).
- **Snapshot** (F5/F9): entidades (propriedades, poderes, estados, forma) e massas. Não cobre efeitos e eventos (PROBLEMAS P-029). → itens entram no snapshot desde a Etapa A.

## Não existe ainda
Definição `item` e instâncias com id único; estados de posse (mundo/mão/equipado/inventário/recipiente/…); inventários configuráveis; equipamentos por socket; ações contextuais (pegar, soltar, entregar, guardar…); oficina 3D de objetos; gatilhos de item (equipar, consumir, trocar de dono…); regras de evolução, curvas, maestria, treinamento; objetivos e rotinas de NPC; simulação distante por níveis de detalhe; passagem de tempo do universo além de "passar dias"; instâncias vivas de personagens separadas da definição; histórico individual comparável.

## Riscos identificados
- Snapshot incompleto (P-029) precisa ser resolvido antes de "universo principal persistente" (Etapa F).
- Desempenho da IA (P-010) precisa de ticks escalonados antes de 100–500 entidades.
- Vazamentos ao sair (P-012) precisam de `dispose` completo quando itens forem muitos.
