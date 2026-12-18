# Hero Damage Overlay

Mod para **Kingdom Rush 6: Genesis (PC)** — versão do jogo 3.00.018.

## O que ele faz

Mostra um painel durante as batalhas com o **dano causado por cada herói**, detalhado por habilidade:

- **Tempo real**: acompanha a partida atual enquanto ela acontece ("Live").
- **Histórico**: guarda as últimas partidas — a atual + as 2 anteriores. Use as **setas ← →** no topo do painel para navegar entre elas. Cada partida aparece identificada pela fase e pelo resultado (vitória, derrota ou interrompida).
- **Por habilidade**: separa o dano entre ataque básico, habilidades, ultimate, talentos e outros.
- **Colunas**: acertos, dano total e porcentagem sobre o dano geral.

## Como usar

O painel aparece automaticamente durante as batalhas. Ele pode ser **arrastado** pelo topo e **redimensionado** pelo canto inferior direito.

| Ação | Como fazer |
|---|---|
| Ocultar / mostrar o painel | Tecla **H** ou **botão direito do mouse** |
| Zerar a contagem da partida atual | Tecla **R** (só na aba "Live") |
| Ver partidas anteriores | Setas **← →** no topo do painel |

> **Observação:** o histórico existe apenas enquanto o jogo estiver aberto. Ao fechar o jogo, ele é zerado.

## 📥 Instalação

Este mod vem **embutido no Kingdom Loader** — instale o Kingdom Loader e ele já estará ativo, sem passos extras. Veja o guia em [`../README.md`](../README.md).

## 🗑️ Desinstalação

Basta desinstalar o Kingdom Loader (ou desligar o mod em `KingdomLoaderConfig.lua`). O mod não altera salvamentos, então não há nada mais a limpar.

## 🐛 Problemas?

- O painel mostra "Aguardando dano..."? É normal quando nenhum herói causou dano ainda.
- Algum dano apareceu em "Outros danos" ou atribuído ao herói errado? Alguns efeitos do jogo não informam a origem; nesses casos o mod faz a melhor estimativa possível. Abra uma Issue com a fase e os heróis usados para ajudar a corrigir.
