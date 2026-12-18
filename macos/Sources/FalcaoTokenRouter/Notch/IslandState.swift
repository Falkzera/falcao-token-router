import AppKit
import CCUsageCore

/// As abas da ilha aberta. A primeira é o painel de uso do Falcão.
enum IslandTab: String, CaseIterable, Identifiable {
    case usage, sessions, music, agenda, mail, system
    var id: String { rawValue }

    var icon: String {
        switch self {
        case .usage: "chart.bar.fill"
        case .sessions: "terminal.fill"
        case .music: "music.note"
        case .agenda: "calendar"
        case .mail: "envelope.fill"
        case .system: "cpu"
        }
    }
}

/// O que aparece por alguns segundos embaixo do notch fechado, sem abrir a ilha.
enum IslandPeek: Equatable {
    case music
    case mail(Mail)
}

/// O estado vivo da ilha: sessões, música, agenda, e-mail, o humor do mascote e
/// os avisos no iPhone. As contas e o uso vêm do `RouterConfigStore`, que já é a
/// fonte do resto do app.
@MainActor @Observable
final class IslandState {
    var tab = IslandTab.usage
    var sessions: [LiveSession] = []
    var music: NowPlaying?
    var artwork: Data?
    var meetings: [Meeting] = []
    var mails: [Mail] = []
    var mailError: MailError?
    var peek: IslandPeek?
    var event: IslandEvent?
    /// Para ver a animação de reunião sem ter uma (botão dos Ajustes).
    var meetingPreviewUntil = Date.distantPast
    var now = Date.now
    var systemStats = SystemStats()
    var system = SystemSnapshot()
    var agendaGranted = false
    var phoneGranted = false

    @ObservationIgnored let router: RouterConfigStore
    @ObservationIgnored let settings: AppSettings
    @ObservationIgnored private let musicReader = MusicReader()
    @ObservationIgnored private let agenda = Agenda()
    @ObservationIgnored private let phone = PhoneAlerts()
    @ObservationIgnored private var musicBusy = false
    @ObservationIgnored private var musicLoaded = false
    @ObservationIgnored private var peekUntil = Date.distantPast
    @ObservationIgnored private var lastMailID: Int64?
    @ObservationIgnored private var lastStatus: [Int32: LiveSession.Status]?
    @ObservationIgnored private var lastActive: [UUID: UUID] = [:]
    @ObservationIgnored private var wasOver = false
    @ObservationIgnored private var lastSample: SystemSample?
    @ObservationIgnored private var timers: [Timer] = []

    init(router: RouterConfigStore, settings: AppSettings) {
        self.router = router
        self.settings = settings
    }

    var prefs: NotchPreferences { settings.notch }

    var tabs: [IslandTab] {
        IslandTab.allCases.filter {
            switch $0 {
            case .usage, .sessions: true
            case .music: prefs.music
            case .agenda: prefs.agenda
            case .mail: prefs.mail
            case .system: prefs.system
            }
        }
    }

    var currentTab: IslandTab { tabs.contains(tab) ? tab : .usage }

    /// Idempotente: ligar a ilha de novo não empilha timers.
    func start() {
        guard timers.isEmpty else { return }
        agendaGranted = agenda.granted
        phoneGranted = phone.granted
        if prefs.agenda && !agendaGranted { requestAgenda() }
        tick()
        // ponytail: consulta de arquivos pequenos a cada 2s; FSEvents se pesar.
        // Duas leituras por segundo seriam demais, e "precisa de você" não pode
        // esperar o laço de 3 minutos da rotação.
        timers = [
            Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in
                MainActor.assumeIsolated { self.tick() }
            },
            Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { _ in
                MainActor.assumeIsolated { self.refreshMail() }
            },
            Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in
                MainActor.assumeIsolated { self.refreshAgenda() }
            },
        ]
        refreshMail()
        refreshAgenda()
    }

    /// Ilha desligada não lê nada: sem isto o `perl` da música seguia rodando a
    /// cada 2 s até reiniciar o app (revisão do PR, 12/2026).
    func stop() {
        timers.forEach { $0.invalidate() }
        timers = []
        music = nil
        lastStatus = nil
        lastSample = nil
    }

    private func tick() {
        now = .now
        refreshSessions()
        refreshAccounts()
        if prefs.music { refreshMusic() } else { music = nil }
        if prefs.system { refreshSystem() } else { lastSample = nil }
    }

    /// Leituras de microssegundos (contadores do kernel): cabem na fila principal.
    private func refreshSystem() {
        let sample = SystemReader.sample()
        systemStats = .between(lastSample, sample)
        lastSample = sample
        system = SystemReader.snapshot()
    }

    // MARK: - Sessões e contas

    /// As sessões do Claude Code de todos os perfis: os dos grupos e o padrão.
    /// O mesmo registro que o painel usa para o selo de sessões do grupo.
    private func refreshSessions() {
        var dirs = router.config.groups.map(\.configDir)
        if !dirs.contains(where: \.isDefault) { dirs.append(.standard()) }
        var seen = Set<Int32>()
        sessions = dirs.flatMap { SessionRegistry.liveSessions(in: $0) }.filter { seen.insert($0.pid).inserted }

        // Transições que valem aviso; a primeira leitura só registra o estado.
        if let before = lastStatus {
            for s in sessions {
                if s.status == .waiting && before[s.pid] != .waiting {
                    notifyPhone(String(format: String(localized: "notch.phone.waiting.format"), s.label))
                } else if s.status == .idle && before[s.pid] == .busy {
                    notifyPhone(String(format: String(localized: "notch.phone.done.format"), s.label))
                }
            }
        }
        lastStatus = Dictionary(sessions.map { ($0.pid, $0.status) }, uniquingKeysWith: { a, _ in a })
    }

    /// A troca de conta do Falcão vira animação; passar do limiar, aviso.
    private func refreshAccounts() {
        let active = router.activeByGroup
        if !lastActive.isEmpty && active != lastActive { trigger(.account) }
        lastActive = active
        let over = overThreshold
        if over && !wasOver { notifyPhone(String(localized: "notch.phone.threshold")) }
        wasOver = over
    }

    /// Alguma conta ativa passou do limiar do próprio grupo.
    var overThreshold: Bool {
        router.config.groups.contains { g in
            guard let id = router.activeByGroup[g.id], let used = router.usageSnapshot[id] else { return false }
            return used * 100 >= g.thresholdPercent
        }
    }

    // MARK: - Humor

    var waiting: [LiveSession] { sessions.filter { $0.status == .waiting } }

    /// Minutos até a próxima reunião, só dentro da antecedência escolhida.
    var meetingSoon: Int? {
        guard prefs.agenda, let m = meetings.first(where: { $0.start > now }) else { return nil }
        let mins = m.start.timeIntervalSince(now) / 60
        return mins <= Double(prefs.meetingLead) ? Int(mins.rounded(.up)) : nil
    }

    var musicPlaying: Bool { music?.playing == true }

    func mood(expanded: Bool) -> IslandMood {
        IslandMood.resolve(sessionWaiting: !waiting.isEmpty,
                           meetingSoon: meetingSoon != nil || now < meetingPreviewUntil,
                           overThreshold: overThreshold,
                           sessionBusy: sessions.contains { $0.status == .busy },
                           awake: expanded || musicPlaying || event?.progress(at: .now) != nil)
    }

    func trigger(_ kind: IslandEvent.Kind) { event = IslandEvent(kind: kind, start: .now) }

    func showPeek(_ item: IslandPeek, seconds: Double = 5) {
        peekUntil = .now + seconds
        peek = item
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(seconds + 0.1))
            if Date.now >= self.peekUntil { self.peek = nil }
        }
    }

    // MARK: - Música

    /// Cada leitura leva ~0,4s (espera o sistema responder): roda fora da fila
    /// principal. A capa só é pedida quando a faixa muda.
    private func refreshMusic() {
        guard !musicBusy else { return }
        musicBusy = true
        let reader = musicReader, current = music?.title
        Task.detached {
            let first = reader.read(artwork: false).0
            let changed = first?.title != current
            let (np, art) = changed && first != nil ? reader.read(artwork: true) : (first, nil)
            await MainActor.run {
                let before = self.music
                self.music = np
                // Começou a tocar (faixa nova ou saiu da pausa); na abertura do app, não.
                if self.musicLoaded, let np, np.playing, changed || before?.playing != true {
                    self.showPeek(.music)
                    self.trigger(.track)
                }
                self.musicLoaded = true
                if changed { self.artwork = art }
                self.musicBusy = false
            }
        }
    }

    func media(_ cmd: MediaCommand) {
        let reader = musicReader
        Task.detached {
            reader.send(cmd)
            try? await Task.sleep(for: .milliseconds(300))
            await MainActor.run { self.refreshMusic() }
        }
    }

    // MARK: - Agenda, e-mail, iPhone

    func requestAgenda() {
        Task {
            await agenda.requestAccess()
            agendaGranted = agenda.granted
            refreshAgenda()
        }
    }

    private func refreshAgenda() {
        meetings = prefs.agenda ? agenda.upcoming(now: .now) : []
    }

    func refreshMail() {
        guard prefs.mail else { mails = []; mailError = nil; return }
        Task.detached {
            let result = Result { try MailReader.unread() }
            await MainActor.run {
                switch result {
                case .success(let list):
                    self.mailError = nil
                    // Novo de verdade: id acima do maior já visto, e recebido há pouco.
                    if let last = self.lastMailID,
                       let fresh = list.first(where: { $0.id > last && $0.received > .now - 900 }) {
                        self.showPeek(.mail(fresh), seconds: 7)
                        self.trigger(.mail)
                    }
                    self.lastMailID = max(self.lastMailID ?? 0, list.map(\.id).max() ?? 0)
                    self.mails = list
                case .failure(let e):
                    self.mailError = e as? MailError ?? .unexpected
                }
            }
        }
    }

    func requestPhone() {
        Task {
            await phone.requestAccess()
            phoneGranted = phone.granted
        }
    }

    /// Só vai ao iPhone com o usuário longe do Mac — perto, a ilha já avisou —
    /// ou com `force`, no botão de teste.
    func notifyPhone(_ title: String, _ notes: String? = nil, force: Bool = false) {
        guard force || (prefs.phone && secondsSinceInput() >= Double(prefs.awayMinutes * 60)) else { return }
        phone.send(title, notes)
    }
}
