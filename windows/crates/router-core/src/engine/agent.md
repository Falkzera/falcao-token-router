# engine — o motor (≙ macos/Sources/CCUsageCore/Engine)

Modelos, formato da amostra, leitor de uso, credencial, rotação e o store. Sem UI, sem rede.

## Arquivos
- `provider.rs` — `Provider` (só `.anthropic` na v1), o trait `ProviderAdapter` (≙ protocolo do
  Swift: `credential_location`, `identity`, `write_identity`, `clear_identity`) e `IdentityError`.
- `config_dir.rs` — `ConfigDir {raw, isDefault}`: o perfil; assimetria do `.claude.json`
  (ao lado do padrão, dentro do dedicado) e o valor de ambiente (`None` no padrão).
- `account_model.rs` — `AccountIdentity` (email, org, tier, `oauthAccount` cru) e `Account`.
- `group_model.rs` — `AccountGroup` e `RouterConfig` (o `config.json`). serde camelCase,
  `accountIDs` renomeado à mão, ids MAIÚSCULOS.
- `group_usage.rs` — `UsageOrigin`, `GroupUsageSample`, `ModelUsage`, `GroupUsageStore`.
  A escrita preserva o bloco por modelo quando a amostra nova não o traz. `safe_stem` é a
  limpeza do e-mail no nome do arquivo (o histórico usa a mesma).
- `group_usage_reader.rs` — `GroupUsageReader`/`AccountUsage`: maior janela válida, empate
  vai para a de horizonte mais longo (`max_by` = último dos empatados, igual `max(by:<=)`).
- `usage_history.rs` — `UsageHistoryPoint`/`UsageHistory` (21/10/2026; o mesmo arquivo do macOS): um ponto
  por medição da SONDA em `<base>\history\<email>.jsonl` — o vocabulário da amostra, janela
  ausente fica ausente (nunca zero), as por modelo vão junto. `append` relê (linha ilegível é
  pulada), poda o que passou de 90 dias, ordena e regrava atômico; `read`/`last_sampled_at`;
  `clear` — o "Apagar o histórico…" dos Ajustes — apaga os `.jsonl` da pasta, e só eles (pasta
  ausente = nada a fazer).
- `measure_schedule.rs` — `MeasureSchedule` (21/10/2026): a regra PURA da medição de 5 em 5
  horas — vence quando a mais nova entre a última medição gravada e a última tentativa da
  agenda tem 5 h ou mais (ou nunca houve nenhuma).
- `anthropic_adapter.rs` — `AnthropicAdapter`: lê o `.claude.json` (`identity`), grava a
  identidade de forma **cirúrgica** (`write_identity` + `splice_identity`), diz onde mora a
  credencial (`<perfil>\.credentials.json`) e aprova as trocas entre contas da mesma
  organização (`approve_moves`: `move_key`, `same_org_moves`, `splice_moves`).
- `credential_store.rs` — ≙ `KeychainStore`: `CredentialBlob` (bytes OPACOS; `Debug` não mostra
  o conteúdo; `is_complete` = checagem estrutural "JSON completo com objeto `claudeAiOauth`", que
  pula os valores sem guardá-los), o trait `CredentialStore` e o `FileCredentialStore`
  (temp+rename com mtime novo, bytes idênticos não regravados, blob incompleto recusado na
  escrita e não devolvido na leitura, que espera ~0,2 s por uma escrita em andamento).
- `default_profile_guard.rs` — antes da 1ª escrita do router no perfil padrão (`~\.claude`), copia o
  login que havia (`.credentials.json` + `oauthAccount`) para `<base>\backups\default-profile-<ts>\`.
- `rotation_engine.rs` — ≙ `RotationEngine`, regra por regra: conta ativa pela identidade do
  perfil; `activate` (reativar só espelha grupo→casa; recusa conta ativa noutro grupo; espelha a
  que sai; copia casa→grupo e grava a identidade); `mirror_group_to_home` (só se mudou);
  `push_home_to_group` (só pós-relogin); `mirror_active`; `probe_config_dir` (ativa → perfil do
  grupo, nunca a casa); `next_account`/`rotation_target` (sem amostra = fresca; limiar estrito);
  `successors` (quem assume o grupo da conta ativa removida: com folga antes, as demais depois,
  cada parte na ordem).
- `account_login_service.rs` — `login_result`: identidade no `.claude.json` **e** credencial
  completa na casa; uma sem a outra é login pela metade.
- `router_config_store/` — ≙ `RouterConfigStore` (sem UI). Um tipo só, a fachada que a UI
  chama, dividido por motivo de mudança: `mod.rs` (tipos, construção, leitura do estado,
  persistência), `groups.rs`, `accounts.rs` (login/relogin), `rotation.rs` (o que toca
  credencial e a medição — inclusive `scheduled_measure_plans`, o plano da agenda de 5 em 5
  horas, e `clear_history`, que apaga o histórico sob a trava do motor) e `terminal.rs`
  (integração de shell). Era um arquivo de 869 linhas — quebrado
  em 24/09/2026 pela régua de 600 linhas de produção (ver `CONTRIBUTING.md`).
- `engine_lock.rs` — trava entre processos (mutex nomeado `Local\com.synqo.falcao-router.engine.<fnv>`,
  nome derivado da base) em volta de toda escrita de credencial do store e da CLI.
- `session_launcher.rs` — ≙ `SessionLauncher`: `group_named` (sem caixa, sem espaço nas pontas) e
  `prepare` (ativa com folga → próxima com folga → ativa → primeira; erro de ativação vira
  `NoUsableAccount`). O processo fica na CLI.
- `provider_env.rs` — ≙ `ProviderEnv`, **sem caixa**: listas do macOS + `WINDOWS_KEYS`/`WINDOWS_PREFIXES`
  (token OAuth por variável/arquivo/descritor, `CLAUDE_SECURESTORAGE_CONFIG_DIR`, perfil/org
  alternativos, identidade federada, Foundry, Bedrock por token); `without_nested_session`
  (`CLAUDE_CODE*`, `CLAUDECODE`) para sonda e login; `with_var`.
- `session_registry.rs` — ≙ `SessionRegistry`/`ProcessLiveness`: lê `<perfil>\sessions\*.json`
  (exige `pid` e `cwd`), `procStart` FILETIME (Windows) ou `ctime` (macOS), filtra `pidDomain`
  de outra máquina, confere o processo (tolerância 300 s; sem prova confia no pid), mais nova
  primeiro.
- `router_paths.rs` — base `%LOCALAPPDATA%\com.synqo.falcao-router` (override `ROUTER_APP_SUPPORT`),
  com `config.json`, `usage\`, o `statusline.json` (a escolha da status line — o mesmo arquivo
  do macOS desde o #17; o modo "meu comando" é só daqui) e o `history\` (o histórico das
  medições).

- `shell_integration.rs` — ≙ `ShellIntegration`: a `statusLine` (`/` e sem aspas; com espaço, 8.3;
  sem 8.3, aspas do shell detectado — `&` no PowerShell; `--profile` nos grupos dedicados),
  `install_status_line` cirúrgico, obsolescência por igualdade exata; `shell.ps1` (UTF-8 com BOM,
  CRLF) e `shell.sh` (sem BOM, LF), ambos sem `exec` e **encadeando** uma função `claude` que já
  existia no perfil (marcador `falcao-router-shim` — no bash como comando `:`, porque o
  `declare -f` joga fora comentários); linhas de perfil ASCII guardadas por `Test-Path`/`[ -f ]`;
  `ShellTargets` (os dois `$PROFILE` sob a Documentos real, `.bashrc`); `ensure_bash_profile`.
- `terminal_report.rs` — o estado da integração POR SHELL (novo, fase 5): edições do PowerShell
  (5.1 do sistema; `pwsh` no `ProgramFiles` ou no PATH), política efetiva sem o escopo Process e
  a correção consentida (`RemoteSigned` em CurrentUser), `function claude` do usuário (UTF-8 e
  UTF-16LE), perfil de login do Git Bash, scripts atuais/obsoletos, e o `TerminalReport` que a
  tela de Grupos mostra e o `doctor` confere.
- `profile_sharing.rs` — ≙ `ProfileSharing`: pastas por junction; arquivos por symlink quando o
  Windows deixa, senão plano B (`CLAUDE.md`/`keybindings.json` copiados com mtime da origem e
  sincronizados — mais novo vence, backup do sobrescrito, só o que está no manifesto
  `.falcao-router-sync.json`; `history.jsonl` fica por grupo). Nunca troca item real do grupo.

## Decisões
- 22/09/2026: portado 1:1 do Swift. Datas ISO-8601 **sem fração**; `origin` ausente = sensor.
- 22/09/2026: `write_identity` é cirúrgico — troca só `oauthAccount`, põe
  `hasCompletedOnboarding: true`, tira `cachedUsageUtilization` (`shift_remove`: o `remove` do
  `serde_json` com `preserve_order` troca a última chave de lugar). Preserva ordem e chaves que só
  diferem em caixa; **recusa** arquivo existente e ilegível (o macOS o trocava por `{}`); arquivo
  vazio conta como ausente; relê depois de gravar. Saída com recuo de 2 (como o Claude Code).
- 22/09/2026: a credencial é arquivo; `ProviderAdapter::credential_location` (≙ `keychainService`)
  devolve `<perfil>\.credentials.json` nos dois tipos de perfil. Os 4 testes de hash do macOS não
  se aplicam; no lugar, testes de onde a credencial mora.
- 22/09/2026: o store diverge do macOS de propósito: home injetada (os testes do macOS usavam a
  real); erro tipado (texto só na UI); `config.json` ilegível guardado de lado
  (`config.unreadable-<ts>.json`) no 1º `save`, nunca sobrescrito; reordenar não tira do grupo a
  conta que a lista esqueceu; remover conta só apaga pasta sob `<base>\accounts\`.
- 22/09/2026: trava do motor é segurança a mais, não portão — sem ela no prazo (5 s), segue.
- O item do GRUPO não é apagado ao remover conta nem grupo (paridade macOS): pode haver sessão viva.
- 22/10/2026: remover a conta ATIVA passa o grupo para a próxima (`hand_over` no `accounts.rs`,
  na ordem do `successors`, pulando quem não pode assumir) — a troca a quente de sempre, a sessão
  viva segue pela próxima. Antes o grupo seguia servido pela conta removida e a tela o mostrava
  sem conta em uso; a rotação nem o corrigia com "Trocar sozinho" desligado. Sem próxima (era a
  única), o item fica, pela regra acima.

- 22/09/2026: a função `claude` do router ENCADEIA a que já existia no perfil (nesta máquina o
  perfil do PowerShell define uma que escolhe a conta do `claude` puro) — sobrescrevê-la mudaria
  em silêncio a conta do `claude` sem grupo. `claude <grupo>` vai para o router; o resto, para ela.
- 22/09/2026: a status line de grupo dedicado leva `--profile`; o sensor prefere o
  `CLAUDE_CONFIG_DIR` e cai no `--profile` quando a variável não chega (subprocesso raspado).

- 22/09/2026: `measure_accounts` do store é síncrono e usa `probe_targets` — o perfil de cada
  conta decidido com o config na mão (ativa → grupo). Desde a fase 5 o app não o chama: usa
  `measure_plan` → `MeasurePlan::run` (fora da trava do store) → `finish_measure`, e o
  `measure_accounts` ficou só para os testes.

- 22/09/2026 (fase 5, o que o app pede ao store):
  - `add_group_with(nome, padrão?)`: o 1º grupo pode nascer DEDICADO. O `rotation_target` ativa a
    primeira conta de um grupo sem ativa, então um grupo padrão trocaria o login do `~\.claude`
    (com backup) em até 180 s depois da primeira conta — o app pergunta antes quando
    `foreign_default_login` acha lá um login que o router não conhece.
  - `exclusive_account_ids`: o número certo na confirmação de apagar grupo (o macOS contava a
    compartilhada, que não é apagada).
  - Medição em três passos (`measure_plan` → `MeasurePlan::run` → `finish_measure`): o app só
    segura o store para planejar e publicar; a sonda leva segundos por conta.
  - `discard_pending_home`: login cancelado ou duplicado apaga a casa reservada (pode ter
    credencial de verdade) — nunca a de conta registrada (relogin usa a mesma casa), nunca fora
    de `<base>\accounts\`.
- 23/09/2026: `discard_wrong_relogin` — o relogin que voltou com OUTRA conta deixou o login dela
  na casa desta, e "Usar" serviria a outra conta com o nome desta (o macOS deixava). A credencial
  estranha sai (a conta fica sem login, o estado honesto); só age quando a casa tem mesmo outra
  identidade.
- 04/10/2026: "uma conta, um lugar" passou a contar o `~\.claude` (≙ macOS #23). Depois de
  "deixar o ~\.claude livre", a conta de lá continua servindo o `claude` puro, e a rotação a
  ativava também no dedicado novo. `where_else_live` olha os outros grupos E o perfil padrão
  quando nenhum grupo o usa (o motor recebe o perfil com `with_default_profile`; o store e a CLI
  sempre o passam). `clear_default`/`make_default` espelham a ativa e esvaziam o dedicado de
  destino e o que fica para trás (`reset_profile`; nunca o `~\.claude`).
- 04/10/2026: a rotação só escolhe quem `can_serve` (login na casa, viva em nenhum outro perfil);
  ativa sem amostra conta como fresca; login de fora num perfil não é trocado sozinho. O
  `activate` devolve o grupo ao que era se a identidade não grava (`NotPersisted` incluído) e não
  troca se o espelho da conta que sai falhar. O lançamento sem ativa sobe na primeira que pode
  servir.
- 04/10/2026: o comando da status line só vai cru com letra, dígito e `-_./:~`. Olhar só o
  espaço deixava `'`, `&`, `(` passarem — um usuário `D'Angelo` ficava sem sensor.
- 04/10/2026: saiu o que nada lia. `ProviderAdapter::launch_command` e `LaunchPlan.executable`:
  quem acha o `claude` é o resolvedor único (`usage/claude_binary.rs`), e o plano só levava o
  nome para um teste conferir. `usage_sampled_at` relia a pasta `usage\` inteira a cada refresh para
  ninguém usar (a idade vem de `usage_detail`). Também `set_nickname`, `display_name`,
  `LaunchError::UnknownGroup`, `SessionLauncher::engine` e `TerminalReport::blocked_by_policy`
  (a tela lê o `policy_blocks` de cada shell).
- 21/10/2026 (histórico de uso, decidido com o usuário):
  - Só a SONDA entra no histórico (a agenda de 5 em 5 horas, o "Medir contas" e o `router
    measure`); o sensor não. Quem grava é o `measure_into`, depois da amostra e sob a mesma
    trava — falha no histórico não desfaz a medição.
  - Pasta própria (`history\`), não o `usage\`: aquele é a última amostra, regravada pelo
    sensor a cada render, e o contrato com o macOS.
  - Regravar o arquivo inteiro (temp + rename) em vez de acrescentar: queda nunca deixa linha
    pela metade, e a poda de 90 dias vai junto. ~5 pontos por dia, arquivo pequeno.
  - A agenda conta a TENTATIVA (sucesso ou falha) além do último ponto: sem ela, uma conta
    deslogada seria sondada a cada volta do laço. As tentativas moram no app (memória).
  - `scheduled_measure_plans`: um plano por grupo, só as contas vencidas, cada conta uma vez (a
    que está em dois grupos vai no primeiro), a ativa pelo perfil do grupo (`probe_targets`).
- 23/10/2026: a conta SEM LOGIN fica marcada (`is_signed_out`). O aviso da medição dizia só
  "N conta(s) não responderam" e não deixava saber qual relogar. `MeasureSummary` passou a ser
  conta por conta (`measured: Vec<Id>`, `failed`, `signed_out: Vec<Id>` — só o `NotSignedIn`
  da sonda; prazo/formato novo falham sem veredito sobre o login). Marca também "Usar" sem
  credencial na casa (`NoCredential`). Sai quando a conta prova o contrário: responde à sonda,
  relogin renovado, ou amostra do sensor MAIS NOVA que a marca (um `/login` no terminal, sem o
  app; a data da amostra não tem fração, então a do mesmo segundo não conta). Só em memória —
  o formato em disco é o contrato com o macOS.
- 25/10/2026: a medição de 5 em 5 horas também marca e desmarca (`note_login_state`), sem o
  aviso vermelho, que é da última ação do usuário. Sem o campo `usage_sampled_at` (saiu em
  04/10), o `refresh_usage` lê a data das amostras só quando há alguma conta marcada.
- 25/10/2026: o `hand_over` pula a conta marcada sem login. A credencial da casa dela a sonda
  já viu morta, e sem amostra ela vinha primeiro na fila: passar o grupo para ela derrubava as
  sessões que a conta removida ainda atendia.
- 12/12/2026: a troca aprova as trocas entre as contas do grupo da MESMA organização, nos dois
  sentidos, antes de gravar credencial e identidade (`ProviderAdapter::approve_moves`, melhor
  esforço). Desde o 2.1.331 a sessão viva cuja conta troca para e pergunta; o 2.1.346 deu ao
  diálogo "Continue, and don't ask again", que grava
  `approvedAccountMoves["login:<conta>:<org>>login:<conta>:<org>"] = true` no `.claude.json` do
  perfil (formato lido no arquivo de verdade; o JS agora é bytecode, então o sentido inverso não
  se pôde ler — por isso os dois). Todos os pares, não só sai→entra: o dono do transcript é quem
  o começou. Entre organizações a pergunta fica, decisão do usuário. Só regrava se falta chave;
  chave existente e formato desconhecido ficam como estão. Falta conferir numa sessão viva de
  verdade que a aprovação gravada de fora é vista.
