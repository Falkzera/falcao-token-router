# usage — uso (≙ macos/Sources/CCUsageCore/Usage)

## Arquivos
- `claude_binary.rs` — o resolvedor ÚNICO do `claude`: `ROUTER_CLAUDE_BIN` →
  `%USERPROFILE%\.local\bin\claude.exe` → `PATH` (`claude.exe`, `claude.cmd`) → `%APPDATA%\npm`.
  Shim do npm LIDO (vira `node` + `cli.js` ou o `.exe` do pacote — nunca `cmd.exe`); cópia do
  Claude Desktop e aliases do WindowsApps excluídos. `ClaudeCommand::command()` dá o `Command`.
- `usage_percent.rs` — `UsagePercent::value/text`: fração 0–1 → inteiro, **num lugar só**
  (arredonda meio para longe do zero, igual ao `.rounded()` do Swift). Evita o painel
  truncar enquanto a status line arredonda.
- `claude_usage_probe.rs` — ≙ `ClaudeUsageProbe`: `ModelWindow`, `Reading`, `ProbeError`,
  `ProbeTarget`. `parse` (linhas `Current …`, `·`=U+00B7, CRLF normalizado; `session` → 5h,
  `all models` → 7d, outro escopo → por modelo, a 1ª ocorrência vence), `reset_date` (zona IANA
  via `chrono-tz` tirada ANTES de am/pm, senão fuso local; `MMM d, h:mma`/`MMM d, ha` do Windows
  e `MMM d 'at' …` do macOS; ano = candidato mais perto de `now`), `interpret` (código ≠ 0 ou saída SEM linha `Current` = `NotSignedIn`; linha
  `Current` ilegível = `Unrecognized`), o executor (`--print --no-session-persistence
  --strict-mcp-config /usage`, cwd `probe-scratch`, ambiente direto sem `CLAUDE_CODE*`,
  `CLAUDE_CONFIG_DIR` só no dedicado, stdin nulo, stderr descartado, `CREATE_NO_WINDOW`, prazo
  45 s → `TerminateProcess`, stdout lido aos pedaços) e `measure_into` (grava a amostra `probe`
  e o ponto do histórico — `engine::usage_history` — sob a trava do motor; o 3º parâmetro é a
  base do router, de onde saem a trava e o `history\`).

## Decisões
- 22/09/2026 (spike): deslogado no Windows sai com código **0** e só o resumo do `--print` —
  "sem login" é a ausência de linhas `Current`, não o código de saída.
- 22/09/2026: telemetria LIGADA de propósito na sonda (a linha por modelo está atrás de uma
  feature flag que `DISABLE_TELEMETRY` fecha) — igual ao macOS.
- O plano é casado por palavra inteira: um aviso que fale de "projects" não vira "pro" (no macOS
  a busca é por substring; na pasta limpa da sonda o aviso não aparece, mas não custa).
- 21/10/2026: a sonda deixou de ser "nunca laço" no Windows — o app a roda de 5 em 5 horas por
  conta (para o histórico, pedido do usuário), com uma chave nos Ajustes. Nunca no laço de 3
  minutos. Toda medição, de onde vier, deixa um ponto no histórico.
- 25/10/2026: código de saída diferente de zero só é "sem login" quando o stdout fala de login
  (a regra do macOS desde 04/10); o resto é `Failed`. Com o selo de sem login, uma medição sem
  rede marcava todas as contas. Código zero sem linha `Current` continua sendo "sem login".
- 11/12/2026: o Claude Code 2.1.346 pôs um trecho de tempo decorrido entre o `used` e o `resets`
  da sessão e da semana (`· 37m of 5h ·`, `· day 3 of 7 ·`); a linha por modelo não ganhou. A
  regex exigia o `resets` logo depois do `used`, e o "Medir contas" passou a gravar só o Fable
  (5h e 7d em "—"). Agora a regex vai só até o `used` e `reset_segment` procura o trecho
  `resets …` entre os separados por `·`, em qualquer posição — trecho novo não custa mais a
  porcentagem.
