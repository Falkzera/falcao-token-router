import Foundation

/// O que é específico do Claude Code, atrás do `ProviderAdapter`.
///
/// Concentra num lugar só cada coisa que se descobriu observando o Claude Code
/// em agosto/2026 — o nome do item de chaveiro, o `.claude.json` com a
/// identidade, onde ele mora. Nada disto está documentado, então quando uma
/// versão do Claude Code mudar algo, muda-se aqui, e o motor não sente.
public struct AnthropicAdapter: ProviderAdapter {
    public let provider: Provider = .anthropic

    /// Injetável para os testes lerem e escreverem em arquivos temporários.
    private let readFile: @Sendable (URL) -> Data?
    private let writeFile: @Sendable (Data, URL) throws -> Void

    public init(
        readFile: @escaping @Sendable (URL) -> Data? = { try? Data(contentsOf: $0) },
        writeFile: @escaping @Sendable (Data, URL) throws -> Void = { data, url in
            try data.write(to: url, options: .atomic)
        }
    ) {
        self.readFile = readFile
        self.writeFile = writeFile
    }

    public func keychainService(forConfigDir dir: ConfigDir) -> String {
        dir.isDefault
            ? "Claude Code-credentials"
            : "Claude Code-credentials-\(dir.keychainHash)"
    }

    public func identity(inConfigDir dir: ConfigDir) -> AccountIdentity? {
        guard let data = readFile(dir.globalConfigURL),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let oauth = root["oauthAccount"] as? [String: Any],
              let email = oauth["emailAddress"] as? String
        else { return nil }

        return AccountIdentity(
            email: email,
            organizationName: oauth["organizationName"] as? String,
            // O tier fica em `organizationRateLimitTier`; o de usuário é o
            // fallback para conta pessoal sem organização.
            rateLimitTier: (oauth["organizationRateLimitTier"] as? String)
                ?? (oauth["userRateLimitTier"] as? String),
            raw: oauth.mapValues(JSONValue.init(any:)))
    }

    public func writeIdentity(_ identity: AccountIdentity, toConfigDir dir: ConfigDir) throws {
        let url = dir.globalConfigURL
        // Garante o diretório do perfil: um grupo dedicado pode nunca ter sido
        // criado no disco antes da primeira ativação, e escrever o
        // `.claude.json` num diretório inexistente falharia. Para o perfil
        // padrão, o pai é o home, que sempre existe.
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Preserva o resto do `.claude.json` — só a identidade e o que é
        // atrelado a ela mudam. Um arquivo ausente vira um objeto novo.
        var root = (readFile(url)
            .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }) ?? [:]

        root["oauthAccount"] = identity.raw.mapValues(\.anyValue)
        // Sem esta chave o Claude Code trata o perfil como primeira execução e
        // abre o assistente de login — sem nem consultar o chaveiro. Identidade
        // escrita = conta já autenticada, então o onboarding está feito.
        root["hasCompletedOnboarding"] = true
        // O cache de uso pertence à conta anterior; deixá-lo carimbaria a nova
        // com números que não são dela até o Claude Code sobrescrever.
        root.removeValue(forKey: "cachedUsageUtilization")

        let data = try JSONSerialization.data(withJSONObject: root,
                                              options: [.prettyPrinted, .sortedKeys])
        try writeFile(data, url)
    }

    public func clearIdentity(inConfigDir dir: ConfigDir) throws {
        let url = dir.globalConfigURL
        // Arquivo ausente ou ilegível fica como está: nada a tirar, e um
        // arquivo que não se lê não se regrava.
        guard let data = readFile(url),
              var root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              root["oauthAccount"] != nil
        else { return }
        root.removeValue(forKey: "oauthAccount")
        root.removeValue(forKey: "cachedUsageUtilization")
        let out = try JSONSerialization.data(withJSONObject: root,
                                             options: [.prettyPrinted, .sortedKeys])
        try writeFile(out, url)
    }

    public func launchCommand() -> (executable: String, arguments: [String]) {
        ("claude", [])
    }

    // MARK: - Trocas aprovadas

    /// A chave com que o Claude Code lembra uma troca aprovada:
    /// `login:<conta>:<org>>login:<conta>:<org>`.
    ///
    /// Desde o 2.1.331 cada transcript tem dono (a conta que o começou), e a
    /// sessão viva cuja conta troca para e pergunta se segue com a nova. No
    /// 2.1.346 (12/12/2026) o diálogo ganhou "Continue, and don't ask again for
    /// <de> → <para>", que grava esta chave com `true` em `approvedAccountMoves`
    /// no `.claude.json` do perfil. Formato lido no arquivo de verdade (no
    /// Windows; o JavaScript é o mesmo); os ids são os `accountUuid` /
    /// `organizationUuid` do `oauthAccount`, e `login` é o meio da conta (OAuth
    /// do claude.ai, o único que o router rotaciona). O JS agora vem compilado e
    /// não deu para ler se o sentido inverso também vale — por isso
    /// `sameOrgMoves` aprova os dois.
    public static func moveKey(from: AccountIdentity, to: AccountIdentity) -> String? {
        guard let f = owner(from), let t = owner(to) else { return nil }
        return "login:\(f.account):\(f.org)>login:\(t.account):\(t.org)"
    }

    /// As trocas a aprovar: todo par ordenado de contas distintas da MESMA
    /// organização. Entre organizações a pergunta tem motivo — a conversa de uma
    /// passaria a correr na conta da outra — e fica com o usuário. Todos os
    /// pares, e não só "a que sai → a que entra": o dono do transcript é quem o
    /// começou, que depois de duas trocas já não é a conta que sai.
    public static func sameOrgMoves(_ identities: [AccountIdentity]) -> [String] {
        var keys: [String] = []
        for from in identities {
            for to in identities {
                guard let f = owner(from), let t = owner(to),
                      f.account != t.account, f.org == t.org,
                      let key = moveKey(from: from, to: to), !keys.contains(key)
                else { continue }
                keys.append(key)
            }
        }
        return keys
    }

    /// Acrescenta as chaves que faltam em `approvedAccountMoves`; devolve se
    /// mudou algo. Chave existente fica como está (inclusive com outro valor),
    /// e um `approvedAccountMoves` que não é objeto é formato desconhecido: não
    /// se mexe.
    static func spliceMoves(_ root: inout [String: Any], keys: [String]) -> Bool {
        guard !keys.isEmpty else { return false }
        var moves: [String: Any] = [:]
        if let existing = root["approvedAccountMoves"] {
            guard let object = existing as? [String: Any] else { return false }
            moves = object
        }
        var changed = false
        for key in keys where moves[key] == nil {
            moves[key] = true
            changed = true
        }
        if changed { root["approvedAccountMoves"] = moves }
        return changed
    }

    /// Grava as trocas entre contas da mesma organização (`sameOrgMoves`). Só
    /// regrava quando falta alguma: o `.claude.json` é o arquivo que o Claude
    /// Code grava o tempo todo. Sem par a aprovar, nada acontece; um arquivo
    /// que existe e não se lê não é regravado.
    public func approveMoves(between accounts: [AccountIdentity],
                             inConfigDir dir: ConfigDir) throws {
        let keys = Self.sameOrgMoves(accounts)
        guard !keys.isEmpty else { return }
        let url = dir.globalConfigURL
        var root: [String: Any] = [:]
        if let data = readFile(url) {
            guard let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            else { return }
            root = parsed
        }
        guard Self.spliceMoves(&root, keys: keys) else { return }
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let out = try JSONSerialization.data(withJSONObject: root,
                                             options: [.prettyPrinted, .sortedKeys])
        try writeFile(out, url)
    }

    /// A conta e a organização de uma identidade, como o Claude Code as nomeia.
    private static func owner(_ identity: AccountIdentity) -> (account: String, org: String)? {
        guard let account = identity.raw["accountUuid"]?.stringValue, !account.isEmpty,
              let org = identity.raw["organizationUuid"]?.stringValue, !org.isEmpty
        else { return nil }
        return (account, org)
    }
}
