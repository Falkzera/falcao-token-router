//! O que é específico do Claude Code, atrás do [`ProviderAdapter`].
//!
//! Concentra num lugar só o que se descobriu observando o Claude Code — o
//! `.claude.json` com a identidade, onde ele mora, o que precisa estar nele para
//! um perfil dedicado não abrir o assistente de login. Nada disto está
//! documentado; quando uma versão do Claude Code mudar algo, muda-se aqui.

use std::path::PathBuf;

use serde_json::{Map, Value};

use super::account_model::AccountIdentity;
use super::config_dir::ConfigDir;
use super::provider::{IdentityError, Provider, ProviderAdapter};
use crate::platform::atomic_write::read_retrying;
use crate::platform::json_file::{edit_object, JsonFileError};

pub struct AnthropicAdapter;

impl AnthropicAdapter {
    /// A parte pura da leitura, sem I/O — testável com bytes.
    pub fn identity_from_bytes(data: &[u8]) -> Option<AccountIdentity> {
        let root: Value = serde_json::from_slice(data).ok()?;
        let oauth = root.get("oauthAccount")?.as_object()?;
        let email = oauth.get("emailAddress")?.as_str()?.to_string();
        let organization_name = oauth
            .get("organizationName")
            .and_then(Value::as_str)
            .map(String::from);
        // O tier fica em `organizationRateLimitTier`; o de usuário é o fallback
        // para conta pessoal sem organização.
        let rate_limit_tier = oauth
            .get("organizationRateLimitTier")
            .and_then(Value::as_str)
            .or_else(|| oauth.get("userRateLimitTier").and_then(Value::as_str))
            .map(String::from);

        Some(AccountIdentity {
            email,
            organization_name,
            rate_limit_tier,
            raw: oauth.clone(),
        })
    }

    /// O "splice": põe a identidade no objeto raiz do `.claude.json` mexendo só
    /// no que é atrelado à conta. Com o `preserve_order` do `serde_json`, o
    /// `insert` numa chave existente troca o valor **no lugar**, e a remoção é
    /// por `shift` (o `remove` padrão trocaria a última chave de posição).
    pub fn splice_identity(root: &mut Map<String, Value>, identity: &AccountIdentity) {
        root.insert(
            "oauthAccount".to_string(),
            Value::Object(identity.raw.clone()),
        );
        // Sem esta chave o Claude Code trata o perfil como primeira execução e
        // abre o assistente de login — sem nem consultar a credencial. Identidade
        // escrita = conta já autenticada, então o onboarding está feito.
        root.insert("hasCompletedOnboarding".to_string(), Value::Bool(true));
        // O cache de uso pertence à conta anterior; deixá-lo carimbaria a nova
        // com números que não são dela até o Claude Code sobrescrever.
        root.shift_remove("cachedUsageUtilization");
    }

    /// A chave com que o Claude Code lembra uma troca aprovada:
    /// `login:<conta>:<org>>login:<conta>:<org>`.
    ///
    /// Desde o 2.1.331 cada transcript tem dono (a conta que o começou), e a
    /// sessão viva cuja conta troca para e pergunta se segue com a nova. No
    /// 2.1.346 (12/12/2026) o diálogo ganhou "Continue, and don't ask again for
    /// <de> → <para>", que grava esta chave com `true` em `approvedAccountMoves`
    /// no `.claude.json` do perfil. Formato lido no arquivo de verdade; os ids
    /// são os `accountUuid`/`organizationUuid` do `oauthAccount`, e `login` é o
    /// meio da conta (OAuth do claude.ai, o único que o router rotaciona). O JS
    /// agora vem compilado e não deu para ler se o sentido inverso também vale —
    /// por isso `same_org_moves` aprova os dois.
    pub fn move_key(from: &AccountIdentity, to: &AccountIdentity) -> Option<String> {
        let (from_account, from_org) = owner(from)?;
        let (to_account, to_org) = owner(to)?;
        Some(format!(
            "login:{from_account}:{from_org}>login:{to_account}:{to_org}"
        ))
    }

    /// As trocas a aprovar: todo par ordenado de contas distintas da MESMA
    /// organização. Entre organizações a pergunta tem motivo — a conversa de
    /// uma passaria a correr na conta da outra — e fica com o usuário. Todos os
    /// pares, e não só "a que sai → a que entra": o dono do transcript é quem o
    /// começou, que depois de duas trocas já não é a conta que sai.
    pub fn same_org_moves(identities: &[&AccountIdentity]) -> Vec<String> {
        let mut keys = Vec::new();
        for from in identities {
            for to in identities {
                let (Some((from_account, from_org)), Some((to_account, to_org))) =
                    (owner(from), owner(to))
                else {
                    continue;
                };
                if from_account == to_account || from_org != to_org {
                    continue;
                }
                if let Some(key) = Self::move_key(from, to) {
                    if !keys.contains(&key) {
                        keys.push(key);
                    }
                }
            }
        }
        keys
    }

    /// Acrescenta as chaves que faltam em `approvedAccountMoves`; devolve se
    /// mudou algo. Chave existente fica como está (inclusive com outro valor),
    /// e um `approvedAccountMoves` que não é objeto é formato desconhecido:
    /// não se mexe.
    pub fn splice_moves(root: &mut Map<String, Value>, keys: &[String]) -> bool {
        if keys.is_empty() {
            return false;
        }
        let entry = root
            .entry("approvedAccountMoves")
            .or_insert_with(|| Value::Object(Map::new()));
        let Value::Object(moves) = entry else {
            return false;
        };
        let mut changed = false;
        for key in keys {
            if !moves.contains_key(key) {
                moves.insert(key.clone(), Value::Bool(true));
                changed = true;
            }
        }
        changed
    }
}

/// A conta e a organização de uma identidade, como o Claude Code as nomeia.
fn owner(identity: &AccountIdentity) -> Option<(&str, &str)> {
    let field = |name: &str| {
        identity
            .raw
            .get(name)
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
    };
    Some((field("accountUuid")?, field("organizationUuid")?))
}

fn identity_error(e: JsonFileError) -> IdentityError {
    match e {
        JsonFileError::Unreadable { path, reason } => IdentityError::Unreadable { path, reason },
        JsonFileError::Io { path, source } => IdentityError::Io { path, source },
    }
}

impl ProviderAdapter for AnthropicAdapter {
    fn provider(&self) -> Provider {
        Provider::Anthropic
    }

    /// `<perfil>\.credentials.json` — no padrão, `%USERPROFILE%\.claude\.credentials.json`.
    /// Conferido no Windows 11 com o Claude Code 2.1.280 (22/09/2026): arquivo,
    /// nada no Credential Manager. (`CLAUDE_SECURESTORAGE_CONFIG_DIR` desviaria a
    /// leitura para outra pasta; o router a remove de todo processo que lança.)
    fn credential_location(&self, dir: &ConfigDir) -> PathBuf {
        dir.path().join(".credentials.json")
    }

    fn identity(&self, dir: &ConfigDir) -> Option<AccountIdentity> {
        let data = read_retrying(&dir.global_config_path()).ok()?;
        Self::identity_from_bytes(&data)
    }

    /// Grava a identidade de forma **cirúrgica**: lê o `.claude.json` que houver,
    /// troca só `oauthAccount`/`hasCompletedOnboarding`/`cachedUsageUtilization`
    /// e regrava preservando todas as outras chaves, na ordem em que estavam
    /// (inclusive as que só diferem em caixa, que o Windows tem). Um arquivo
    /// existente e ilegível é **recusado**, nunca substituído; ausente ou vazio
    /// vira um objeto novo (grupo dedicado que nunca foi ativado — a pasta do
    /// perfil é criada). Depois de gravar, relê para conferir.
    fn write_identity(
        &self,
        identity: &AccountIdentity,
        dir: &ConfigDir,
    ) -> Result<(), IdentityError> {
        let path = dir.global_config_path();
        edit_object(&path, |root| Self::splice_identity(root, identity)).map_err(identity_error)?;

        match self.identity(dir) {
            Some(back) if back.email == identity.email => Ok(()),
            _ => Err(IdentityError::NotPersisted { path }),
        }
    }

    fn clear_identity(&self, dir: &ConfigDir) -> Result<(), IdentityError> {
        let path = dir.global_config_path();
        if !path.exists() {
            return Ok(());
        }
        edit_object(&path, |root| {
            root.shift_remove("oauthAccount");
            root.shift_remove("cachedUsageUtilization");
        })
        .map_err(identity_error)
    }

    /// Grava as trocas entre contas da mesma organização (`same_org_moves`).
    /// Só regrava quando falta alguma: o `.claude.json` é o arquivo que o
    /// Claude Code grava o tempo todo, e cada troca o regravaria à toa. Sem par
    /// a aprovar, nem um perfil sem `.claude.json` ganha um.
    fn approve_moves(
        &self,
        accounts: &[&AccountIdentity],
        dir: &ConfigDir,
    ) -> Result<(), IdentityError> {
        let keys = Self::same_org_moves(accounts);
        if keys.is_empty() {
            return Ok(());
        }
        let path = dir.global_config_path();
        if let Ok(data) = read_retrying(&path) {
            if let Ok(Value::Object(mut root)) = serde_json::from_slice::<Value>(&data) {
                if !Self::splice_moves(&mut root, &keys) {
                    return Ok(());
                }
            }
        }
        edit_object(&path, |root| {
            Self::splice_moves(root, &keys);
        })
        .map_err(identity_error)
    }
}
