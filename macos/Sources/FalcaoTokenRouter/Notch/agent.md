# Notch — agent.md

## Propósito
A ilha: um painel preto em volta do notch da tela (ou uma pílula no topo, em tela
sem notch) que substitui o ícone da barra de menus. Fechada, mostra o anel, a % e a
conta ativa ao lado do notch; com o mouse em cima, abre o painel de uso.

## Arquivos
- `NotchController.swift` — `NotchGeometry` (tamanho do notch da tela), `NotchLayout`,
  o store `NotchModel` e o `NotchController`: o `NSPanel` sem borda acima da barra de
  menus, o posicionamento por tela e o hover (consulta 10x/s da posição do mouse).
- `NotchView.swift` — o desenho: as asas ao lado do notch (filhote + uso à esquerda;
  sessão esperando, reunião ou música à direita), a faixa de aviso embaixo (música
  nova, e-mail novo) e a ilha aberta, com a altura medida do conteúdo.
- `IslandTabs.swift` — `IslandRail` (as abas: círculos pretos soltos, por fora da
  ilha, à esquerda) e as abas Sessões, Música, Agenda e E-mail.
- `IslandState.swift` — o store da ilha: sessões (do `SessionRegistry`, a cada 2s),
  música, agenda, e-mail, o humor do filhote, os eventos e os avisos no iPhone.
- `IslandSources.swift` — as fontes fora do Falcão: `MusicReader` (MediaRemote via
  `/usr/bin/perl` + `np.dylib`), `Agenda` (EventKit), `MailReader` (o índice SQLite
  do Mail) e `PhoneAlerts` (lembrete com alarme no iCloud).
- `SystemReader.swift` — contadores do Mac para a aba Sistema: CPU e rede (`SystemSample`, a conta fica em `SystemStats` no core), memória como o Monitor de Atividade, disco e bateria.
- `FalconChick.swift` — o mascote, desenhado em vetor, e `IslandEvent`.
- `IslandUsageLabel.swift` — o anel e a % ao lado do notch (sem o nome da conta, que fica no painel e no tooltip). A cor fica só no anel.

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
- 2026-12-18: sessões vêm do registro que o próprio Claude Code escreve, não de
  hooks. O registro já diz `busy`/`idle`/`waiting` em tempo real, e o painel já o lia
  para o selo de sessões; hooks exigiriam mexer no `settings.json` do usuário.
- 2026-12-18: e-mail do Gmail no app Mail mora na pasta "Todos os e-mails"; a caixa
  de entrada é uma etiqueta (`labels`). Filtrar só por pasta INBOX não acha nada.
- 2026-12-18: as abas flutuam POR FORA da ilha e o filhote fica na faixa do notch ao
  abrir (pedido do usuário, no estilo de outros apps de notch). A área de hover inclui
  a coluna de abas, senão ir até elas fecharia a ilha.
- 2026-12-18: nenhuma rede. A capa vem só do player; players de navegador não mandam
  capa, e aí aparece uma nota no lugar.
- 2026-12-18: as asas têm teto (`NotchLayout.maxWing`) e não mostram o nome da conta: a ilha fica ACIMA dos itens da barra de menus, e o nome inteiro escondia ícones e menus numa barra cheia (revisão do PR #50). Fechada, só o notch em si abre a ilha: parar o mouse num item coberto pela asa não pode abrir o painel.
- 2026-12-18: a área de hover da ilha aberta inclui a coluna de abas na altura DELA (`NotchLayout.railHeight`). Com uma aba curta, a coluna passava da base da ilha e os últimos botões fechavam a ilha antes do clique.
- 2026-12-18: o `np.dylib` vai em `Contents/Frameworks`, que o `codesign --deep` assina; em `Resources` ficaria sem assinatura e a notarização recusaria.
- 2026-12-18: desligar a ilha para os timers do `IslandState` (`stop()`), inclusive o `perl` da música; religar não empilha timers.
- 2026-12-18: cada asa tem a largura do que mostra (`NotchLayout.wing(content:)`), e a asa sem nada some: a direita só existe com sessão esperando, reunião ou música. Com larguras diferentes, o desenho fechado se desloca (`shapeOffset`) para o recorte da faixa cair sobre o notch de verdade; aberto ou com a faixa de aviso, volta a ficar centrado.
- 2026-12-30: a lista de avisos do Lembretes é reconhecida pelo identificador guardado (`phoneAlertsListID`), nunca pelo nome. `PhoneAlerts.cleanup` apaga da lista o que tem mais de 6 h, e a busca por nome adotaria uma lista "Falcão" que a pessoa já tivesse, com os lembretes dela dentro (revisão do PR #50).
