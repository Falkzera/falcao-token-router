# Notch — agent.md

## Propósito
A ilha: um painel preto em volta do notch da tela (ou uma pílula no topo, em tela
sem notch) que substitui o ícone da barra de menus. Fechada, mostra o anel, a % e a
conta ativa ao lado do notch; com o mouse em cima, abre o painel de uso.

## Arquivos
- `NotchController.swift` — `NotchGeometry` (tamanho do notch da tela), `NotchLayout`,
  o store `NotchModel` e o `NotchController`: o `NSPanel` sem borda acima da barra de
  menus, o posicionamento por tela e o hover (consulta 10x/s da posição do mouse).
- `NotchView.swift` — o desenho: asas fechadas ou painel aberto, com a altura medida
  do conteúdo.

## Padrões
- A ilha é sempre preta, então o conteúdo dela se desenha em `.dark`.
- O painel ignora o mouse enquanto fechada: clique ao lado do notch passa para o app
  de baixo.

## Decisões recentes
- 2026-12-18: a ilha substitui o `MenuBarExtra` de fábrica. O ícone da barra ficou
  como opção (`NotchPreferences.menuBarIcon`) e volta sozinho com a ilha desligada:
  o app nunca fica sem porta de entrada. O Windows não tem notch nem barra no topo;
  lá a bandeja continua sendo a porta e a ilha vira uma janela no topo da tela
  (ver `docs/ISLAND.md`).
