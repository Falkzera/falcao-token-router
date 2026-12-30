import CoreGraphics
import EventKit
import Foundation
import SQLite3
import CCUsageCore

// As fontes da ilha além do Falcão: música, agenda, e-mail e iPhone. Nenhuma faz
// chamada de rede; todas leem o que o próprio macOS já tem.

// MARK: - Música

enum MediaCommand: Int { case toggle = 2, next = 4, previous = 5 }

/// O que está tocando, de qualquer player (Música, Spotify, navegador).
///
/// Desde o macOS 15.4 o MediaRemote só responde a processos assinados pela
/// Apple. O `/usr/bin/perl` é um deles: o adaptador (`np.dylib`, compilado do
/// `NowPlaying/adapter.m`) é carregado dentro dele e devolve JSON na saída
/// padrão. Fora do .app (no `swift run`) os recursos não existem e a música fica
/// desligada.
struct MusicReader {
    private let script = Bundle.main.url(forResource: "now-playing", withExtension: "pl")
    /// Em `Contents/Frameworks`, e não em `Resources`: código em `Resources`
    /// não é assinado pelo `codesign --deep`, e a notarização o recusaria.
    private let adapter = Bundle.main.privateFrameworksURL?.appending(path: "np.dylib")

    func read(artwork: Bool) -> (NowPlaying?, Data?) {
        guard let out = run(env: artwork ? ["NP_ARTWORK": "1"] : [:]) else { return (nil, nil) }
        let art = (try? JSONSerialization.jsonObject(with: out) as? [String: Any])?["artwork"] as? String
        return (NowPlaying(json: out), art.flatMap { Data(base64Encoded: $0) })
    }

    func send(_ cmd: MediaCommand) { _ = run(env: ["NP_COMMAND": String(cmd.rawValue)]) }

    private func run(env: [String: String]) -> Data? {
        guard let script, let adapter, FileManager.default.fileExists(atPath: adapter.path) else { return nil }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        p.arguments = [script.path, adapter.path]
        p.environment = ProcessInfo.processInfo.environment.merging(env) { $1 }
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return data
    }
}

// MARK: - Agenda

struct Meeting: Equatable {
    let title: String
    let start: Date
    let end: Date
}

/// O Calendário do macOS, com as contas que estiverem nele (Google incluído).
///
/// `@unchecked Sendable`: o único estado é o `EKEventStore`, que a Apple
/// documenta como seguro entre threads depois de criado.
final class Agenda: @unchecked Sendable {
    private let store = EKEventStore()
    var granted: Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }

    func requestAccess() async {
        _ = try? await store.requestFullAccessToEvents()
    }

    /// Em andamento e próximas, até 48h à frente, sem eventos de dia inteiro.
    func upcoming(now: Date) -> [Meeting] {
        guard granted else { return [] }
        let p = store.predicateForEvents(withStart: now.addingTimeInterval(-12 * 3600),
                                         end: now.addingTimeInterval(48 * 3600), calendars: nil)
        return store.events(matching: p)
            .filter { !$0.isAllDay && $0.endDate > now }
            .sorted { $0.startDate < $1.startDate }
            .prefix(8)
            .map { Meeting(title: $0.title ?? String(localized: "notch.agenda.untitled"),
                           start: $0.startDate, end: $0.endDate) }
    }
}

// MARK: - E-mail

struct Mail: Identifiable, Equatable {
    let id: Int64
    let from: String
    let subject: String
    let preview: String?
    let received: Date
}

enum MailError: Error { case noAccess, unexpected }

/// Não lidos das caixas de entrada do app Mail, lidos do índice local dele
/// (`~/Library/Mail/V*/MailData/Envelope Index`, SQLite). Sem rede, sem senha.
/// Precisa de Acesso Total ao Disco: o macOS protege `~/Library/Mail`.
enum MailReader {
    /// O índice fica em V10, V11… conforme a versão do macOS: vale o maior.
    static func indexURL() throws -> URL {
        let mail = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Mail")
        guard let dirs = try? FileManager.default.contentsOfDirectory(atPath: mail.path) else { throw MailError.noAccess }
        guard let v = dirs.filter({ $0.hasPrefix("V") })
            .max(by: { $0.localizedStandardCompare($1) == .orderedAscending })
        else { throw MailError.unexpected }
        return mail.appending(path: "\(v)/MailData/Envelope Index")
    }

    /// Conta do Gmail guarda TODA mensagem na pasta "Todos os e-mails"; a caixa
    /// de entrada é uma etiqueta, na tabela `labels` (conferido num índice V10
    /// real, 12/2026: as pastas INBOX do Gmail não tinham mensagem nenhuma).
    /// Conta IMAP comum guarda na própria pasta INBOX. O filtro aceita os dois.
    private static let unreadInbox = """
        SELECT m.ROWID, a.address, a.comment, s.subject, su.summary, m.date_received
        FROM messages m
        JOIN mailboxes mb ON mb.ROWID = m.mailbox
        LEFT JOIN addresses a ON a.ROWID = m.sender
        LEFT JOIN subjects s ON s.ROWID = m.subject
        LEFT JOIN summaries su ON su.ROWID = m.summary
        WHERE m.read = 0 AND m.deleted = 0 AND (upper(mb.url) LIKE '%/INBOX' OR EXISTS (
            SELECT 1 FROM labels l JOIN mailboxes lb ON lb.ROWID = l.mailbox_id
            WHERE l.message_id = m.ROWID AND upper(lb.url) LIKE '%/INBOX'))
        ORDER BY m.date_received DESC
        LIMIT 25
        """

    static func unread() throws -> [Mail] {
        var db: OpaquePointer?
        guard sqlite3_open_v2(try indexURL().path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            sqlite3_close(db)
            throw MailError.noAccess
        }
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, 500)
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, unreadInbox, -1, &stmt, nil) == SQLITE_OK else { throw MailError.unexpected }
        defer { sqlite3_finalize(stmt) }

        func text(_ i: Int32) -> String? {
            sqlite3_column_text(stmt, i).map { String(cString: $0) }.flatMap { $0.isEmpty ? nil : $0 }
        }
        var out: [Mail] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            out.append(Mail(
                id: sqlite3_column_int64(stmt, 0),
                from: text(2) ?? text(1) ?? String(localized: "notch.mail.unknownSender"),
                subject: text(3) ?? String(localized: "notch.mail.noSubject"),
                preview: text(4)?.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression),
                received: Date(timeIntervalSince1970: sqlite3_column_double(stmt, 5))))
        }
        return out
    }
}

// MARK: - iPhone

/// Segundos desde o último teclado, mouse ou trackpad: "longe do Mac".
func secondsSinceInput() -> Double {
    CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
}

/// Avisos no iPhone sem app no celular: um lembrete com alarme numa lista própria
/// do Lembretes. O iCloud sincroniza e o iPhone da mesma conta toca o alarme.
/// Chega com alguns segundos de atraso, que é o tempo da sincronização.
final class PhoneAlerts: @unchecked Sendable {  // idem `Agenda`
    private let store = EKEventStore()
    private let listName = "Falcão"
    /// Onde fica o identificador da lista que o app criou.
    private let listKey = "phoneAlertsListID"
    var granted: Bool { EKEventStore.authorizationStatus(for: .reminder) == .fullAccess }

    func requestAccess() async {
        _ = try? await store.requestFullAccessToReminders()
    }

    /// A lista na mesma conta da lista padrão (o iCloud, normalmente); cria se faltar.
    ///
    /// Reconhecida pelo identificador guardado, nunca pelo nome: `cleanup` apaga
    /// o que há nela, e adotar uma lista "Falcão" que a pessoa já tivesse apagaria
    /// os lembretes dela. O iCloud pode trocar o identificador numa sincronização
    /// completa; aí nasce outra lista, e lista repetida é melhor que lembrete perdido.
    private func list() throws -> EKCalendar {
        if let id = UserDefaults.standard.string(forKey: listKey),
           let l = store.calendar(withIdentifier: id) { return l }
        let l = EKCalendar(for: .reminder, eventStore: store)
        l.title = listName
        l.source = store.defaultCalendarForNewReminders()?.source
            ?? store.sources.first { $0.sourceType == .calDAV }
        try store.saveCalendar(l, commit: true)
        UserDefaults.standard.set(l.calendarIdentifier, forKey: listKey)
        return l
    }

    func send(_ title: String, _ notes: String? = nil) {
        guard granted, let list = try? list() else { return }
        let r = EKReminder(eventStore: store)
        r.calendar = list
        r.title = title
        r.notes = notes
        let fire = Date.now.addingTimeInterval(5)
        r.dueDateComponents = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fire)
        r.addAlarm(EKAlarm(absoluteDate: fire))
        try? store.save(r, commit: true)
        cleanup(list)
    }

    /// Aviso é descartável: apaga os da lista com mais de 6h.
    private func cleanup(_ list: EKCalendar) {
        let old = Date.now.addingTimeInterval(-6 * 3600)
        store.fetchReminders(matching: store.predicateForReminders(in: [list])) { [store] items in
            for r in items ?? [] where (r.creationDate ?? .now) < old { try? store.remove(r, commit: false) }
            try? store.commit()
        }
    }
}
