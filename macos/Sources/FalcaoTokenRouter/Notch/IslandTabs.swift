import AppKit
import SwiftUI
import CCUsageCore

/// As abas da ilha: círculos pretos soltos, flutuando por fora, à esquerda dela.
/// Só o ícone; o nome aparece ao parar o mouse. A marca amarela aponta onde há
/// algo esperando (sessão parada, e-mail não lido).
struct IslandRail: View {
    let state: IslandState

    var body: some View {
        VStack(spacing: NotchLayout.railSpacing) {
            ForEach(state.tabs) { tab in
                let on = state.currentTab == tab
                Button { state.tab = tab } label: {
                    Image(systemName: tab.icon)
                        .font(.system(size: 14, weight: on ? .semibold : .regular))
                        .foregroundStyle(on ? UsageColor.calm : .secondary)
                        .frame(width: NotchLayout.railButton, height: NotchLayout.railButton)
                        // Preto como a ilha, para ler como um pedaço solto dela.
                        .background(.black, in: .circle)
                        .overlay(Circle().strokeBorder(on ? UsageColor.calm.opacity(0.7) : .white.opacity(0.12)))
                        .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
                        .overlay(alignment: .topTrailing) {
                            if badge(tab) {
                                Circle().fill(UsageColor.warning).frame(width: 8, height: 8).offset(x: -1, y: 1)
                            }
                        }
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .help(Text(title(tab)))
                .accessibilityLabel(Text(title(tab)))
            }
        }
    }

    private func title(_ tab: IslandTab) -> LocalizedStringKey {
        switch tab {
        case .usage: "notch.tab.usage"
        case .sessions: "notch.tab.sessions"
        case .music: "notch.tab.music"
        case .agenda: "notch.tab.agenda"
        case .mail: "notch.tab.mail"
        case .system: "notch.tab.system"
        }
    }

    private func badge(_ tab: IslandTab) -> Bool {
        switch tab {
        case .sessions: !state.waiting.isEmpty
        case .mail: !state.mails.isEmpty
        default: false
        }
    }
}

/// O cartão de vidro das seções, o mesmo do painel de uso.
struct IslandCard<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .glassEffect(.regular, in: .rect(cornerRadius: 16))
    }
}

/// Texto de estado vazio ou de orientação.
struct IslandHint: View {
    let key: LocalizedStringKey
    init(_ key: LocalizedStringKey) { self.key = key }
    var body: some View {
        Text(key).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Sessões

struct IslandSessionsTab: View {
    let state: IslandState
    var body: some View {
        IslandCard {
            if state.sessions.isEmpty { IslandHint("notch.sessions.empty") }
            ForEach(state.sessions) { s in
                HStack(spacing: 10) {
                    Image(systemName: icon(s.status))
                        .foregroundStyle(s.status == .waiting ? UsageColor.warning
                                         : s.status == .busy ? UsageColor.calm : .secondary)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: s.label)
                            .font(.callout.weight(s.status == .waiting ? .semibold : .regular))
                            .lineLimit(1)
                        Text(statusKey(s.status)).font(.caption2).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let since = s.statusUpdatedAt {
                        Text(since.formatted(.relative(presentation: .named)))
                            .font(.caption2).foregroundStyle(.tertiary)
                    }
                }
            }
        }
    }

    private func icon(_ s: LiveSession.Status) -> String {
        switch s {
        case .waiting: "exclamationmark.bubble.fill"
        case .busy: "ellipsis.circle.fill"
        default: "checkmark.circle"
        }
    }

    private func statusKey(_ s: LiveSession.Status) -> LocalizedStringKey {
        switch s {
        case .waiting: "notch.sessions.waiting"
        case .busy: "notch.sessions.busy"
        default: "notch.sessions.idle"
        }
    }
}

// MARK: - Música

struct IslandMusicTab: View {
    let state: IslandState
    var body: some View {
        IslandCard {
            if let m = state.music {
                HStack(spacing: 14) {
                    IslandArtwork(data: state.artwork, size: 84)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(verbatim: m.title).font(.headline).lineLimit(1)
                        Text(verbatim: [m.artist, m.album].compactMap { $0 }.joined(separator: " — "))
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        // Uma vez por segundo, e só com a aba aberta.
                        TimelineView(.periodic(from: .now, by: 1)) { ctx in
                            let pos = m.position(at: ctx.date) ?? 0
                            let dur = m.duration ?? 0
                            VStack(spacing: 3) {
                                ProgressView(value: dur > 0 ? min(pos / dur, 1) : 0)
                                    .tint(UsageColor.calm)
                                HStack {
                                    Text(verbatim: clock(pos))
                                    Spacer()
                                    Text(verbatim: dur > 0 ? clock(dur) : "")
                                }
                                .font(.caption2.monospacedDigit()).foregroundStyle(.tertiary)
                            }
                        }
                        HStack(spacing: 22) {
                            control("backward.fill", .previous)
                            control(m.playing ? "pause.fill" : "play.fill", .toggle, size: 20)
                            control("forward.fill", .next)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            } else {
                IslandHint("notch.music.empty")
            }
        }
    }

    private func control(_ icon: String, _ cmd: MediaCommand, size: CGFloat = 14) -> some View {
        Button { state.media(cmd) } label: {
            Image(systemName: icon).font(.system(size: size)).frame(width: 28, height: 24).contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func clock(_ s: Double) -> String { String(format: "%d:%02d", Int(s) / 60, Int(s) % 60) }
}

/// Capa da faixa, ou uma nota no lugar quando o player não manda capa.
struct IslandArtwork: View {
    let data: Data?
    let size: CGFloat
    var body: some View {
        Group {
            if let data, let img = NSImage(data: data) {
                Image(nsImage: img).resizable().scaledToFill()
            } else {
                Image(systemName: "music.note").font(.system(size: size * 0.35)).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.white.opacity(0.08))
            }
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: size * 0.14))
    }
}

/// Barrinhas no ritmo, ao lado do notch fechado. É o ritmo, não o áudio de verdade.
struct IslandEqualizer: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { ctx in
            let t = Int(ctx.date.timeIntervalSinceReferenceDate / 0.2)
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(0..<3) { i in
                    // Neutro: no notch fechado a cor fica para o anel e os avisos.
                    Capsule().fill(.white.opacity(0.75))
                        .frame(width: 2.5, height: CGFloat([4, 9, 6, 11, 5, 8][(t + i * 2) % 6]))
                }
            }
            .frame(height: 12, alignment: .bottom)
        }
    }
}

// MARK: - Agenda

struct IslandAgendaTab: View {
    let state: IslandState
    var body: some View {
        IslandCard {
            if !state.agendaGranted {
                IslandHint("notch.agenda.noAccess")
                Button("notch.agenda.allow") { state.requestAgenda() }.controlSize(.small)
            } else if state.meetings.isEmpty {
                IslandHint("notch.agenda.empty")
            }
            ForEach(state.meetings, id: \.start) { m in
                let now = state.now
                let soon = m.start > now && m.start.timeIntervalSince(now) <= Double(state.prefs.meetingLead) * 60
                HStack(spacing: 10) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(m.start <= now ? UsageColor.calm : soon ? UsageColor.warning : .white.opacity(0.25))
                        .frame(width: 3, height: 28)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: m.title).font(.callout.weight(.semibold)).lineLimit(1)
                        Text(verbatim: span(m)).font(.caption2).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if m.start <= now {
                        Text("notch.agenda.now").font(.caption2).foregroundStyle(UsageColor.calm)
                    } else {
                        Text(m.start.formatted(.relative(presentation: .numeric)))
                            .font(.caption2.weight(soon ? .bold : .regular))
                            .foregroundStyle(soon ? UsageColor.warning : .secondary)
                    }
                }
            }
        }
    }

    /// "14:00–15:00" hoje; "sex 14:00–15:00" nos outros dias.
    private func span(_ m: Meeting) -> String {
        let end = m.end.formatted(date: .omitted, time: .shortened)
        let start = Calendar.current.isDateInToday(m.start)
            ? m.start.formatted(date: .omitted, time: .shortened)
            : m.start.formatted(.dateTime.weekday(.abbreviated).hour().minute())
        return "\(start)–\(end)"
    }
}

// MARK: - E-mail

struct IslandMailTab: View {
    let state: IslandState
    var body: some View {
        IslandCard {
            if state.mailError != nil {
                IslandHint("notch.mail.noAccess")
                Button("notch.mail.openPrivacy") {
                    NSWorkspace.shared.open(URL(string:
                        "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!)
                }
                .controlSize(.small)
            } else if state.mails.isEmpty {
                IslandHint("notch.mail.empty")
            }
            ForEach(state.mails.prefix(6)) { m in
                Button { NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Mail.app")) } label: {
                    HStack(alignment: .top, spacing: 10) {
                        Circle().fill(UsageColor.calm).frame(width: 6, height: 6).padding(.top, 5)
                        VStack(alignment: .leading, spacing: 1) {
                            HStack {
                                Text(verbatim: m.from).font(.callout.weight(.semibold)).lineLimit(1)
                                Spacer()
                                Text(m.received.formatted(.relative(presentation: .named)))
                                    .font(.caption2).foregroundStyle(.tertiary)
                            }
                            Text(verbatim: m.subject).font(.caption).lineLimit(1)
                            if let p = m.preview {
                                Text(verbatim: p).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            if state.mails.count > 6 {
                Text(String(format: String(localized: "notch.mail.more.format"), state.mails.count - 6))
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Sistema

/// CPU, memória, disco, rede e bateria. As barras usam o mesmo semáforo do uso
/// das contas: cor só quando há algo a dizer.
struct IslandSystemTab: View {
    let state: IslandState

    var body: some View {
        let s = state.systemStats, m = state.system
        IslandCard {
            meter("notch.system.cpu", s.cpu, detail: s.cpu.map(Format.percent) ?? "—")
            meter("notch.system.memory", fraction(m.memoryUsed, m.memoryTotal),
                  detail: "\(bytes(m.memoryUsed)) / \(bytes(m.memoryTotal))")
            if let free = m.diskFree, let total = m.diskTotal, total > 0 {
                meter("notch.system.disk", Double(total - free) / Double(total),
                      detail: String(format: String(localized: "notch.system.diskFree.format"), bytes(UInt64(free))))
            }
            HStack {
                Text("notch.system.network").font(.callout)
                Spacer()
                Label { Text(verbatim: rate(s.download)) } icon: { Image(systemName: "arrow.down") }
                Label { Text(verbatim: rate(s.upload)) } icon: { Image(systemName: "arrow.up") }
            }
            .font(.caption.monospacedDigit())
            if let b = m.battery {
                meter("notch.system.battery", b, detail: Format.percent(b), invert: true,
                      icon: m.charging ? "bolt.fill" : nil)
            }
        }
    }

    /// Bateria é ao contrário: pouca carga é que preocupa.
    private func meter(_ title: LocalizedStringKey, _ value: Double?, detail: String,
                       invert: Bool = false, icon: String? = nil) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                Text(title).font(.callout)
                if let icon { Image(systemName: icon).font(.caption2).foregroundStyle(UsageColor.calm) }
                Spacer()
                Text(verbatim: detail).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            ProgressView(value: min(max(value ?? 0, 0), 1))
                .tint(value.map { UsageColor.bar(invert ? 1 - $0 : $0) } ?? .secondary)
        }
    }

    private func fraction(_ a: UInt64, _ b: UInt64) -> Double? { b > 0 ? Double(a) / Double(b) : nil }

    private func bytes(_ n: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(n), countStyle: .memory)
    }

    private func rate(_ v: Double?) -> String {
        guard let v else { return "—" }
        return ByteCountFormatter.string(fromByteCount: Int64(v), countStyle: .binary) + "/s"
    }
}
