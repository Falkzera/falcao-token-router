import SwiftUI
import CCUsageCore

/// O desenho da ilha. Fechada: o filhote e o uso à esquerda do notch, a música
/// ou a reunião à direita, e por alguns segundos uma faixa embaixo (a música que
/// começou, o e-mail que chegou). Aberta: o filhote, as abas e a aba escolhida.
struct NotchView<Leading: View, Usage: View>: View {
    let model: NotchModel
    @ViewBuilder let leading: () -> Leading
    @ViewBuilder let usage: () -> Usage

    private var island: IslandState { model.island }

    var body: some View {
        let size = model.shapeSize
        ZStack(alignment: .top) {
            UnevenRoundedRectangle(bottomLeadingRadius: model.expanded ? 22 : 12,
                                   bottomTrailingRadius: model.expanded ? 22 : 12,
                                   style: .continuous)
                .fill(.black)
            if model.expanded {
                expanded
                    .padding(.top, model.geometry.height + 6)
                    .padding([.horizontal, .bottom], 14)
                    .fixedSize()
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { s in
                        model.expandedSize = CGSize(
                            width: max(s.width, NotchLayout.collapsed(model.geometry).width),
                            height: min(s.height, NotchLayout.panel.height))
                    }
                    .transition(.opacity)
            } else {
                VStack(spacing: 0) {
                    wings.frame(height: model.geometry.height)
                    if let peek = island.peek { peekRow(peek).transition(.opacity) }
                }
            }
        }
        .frame(width: size.width, height: size.height)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // O painel do Falcão segue a aparência do sistema; a ilha é sempre
        // preta, então o conteúdo dela se desenha no modo escuro.
        .environment(\.colorScheme, .dark)
        .animation(.spring(duration: 0.28), value: model.expanded)
        .animation(.spring(duration: 0.35), value: island.peek)
    }

    private func chick(_ size: CGFloat) -> some View {
        FalconChick(mood: island.mood(expanded: model.expanded), size: size,
                    music: island.musicPlaying, event: island.event)
    }

    private var wings: some View {
        HStack(spacing: 0) {
            HStack(spacing: 4) {
                chick(model.geometry.height - 4)
                leading()
            }
            .frame(width: NotchLayout.wing)
            Spacer(minLength: model.geometry.width)
            right.frame(width: NotchLayout.wing)
        }
    }

    /// À direita do notch, pela ordem de urgência: sessões esperando você, a
    /// reunião chegando, a música tocando.
    @ViewBuilder private var right: some View {
        if !island.waiting.isEmpty {
            Label { Text(verbatim: "\(island.waiting.count)") } icon: {
                Image(systemName: "exclamationmark.bubble.fill")
            }
            .font(.caption.weight(.bold)).foregroundStyle(UsageColor.warning)
            .help(Text("notch.sessions.waiting"))
        } else if let m = island.meetingSoon {
            Label { Text(verbatim: "\(m)m") } icon: { Image(systemName: "alarm.fill") }
                .font(.caption.weight(.semibold)).foregroundStyle(UsageColor.warning)
        } else if island.musicPlaying, island.peek != .music {
            HStack(spacing: 4) {
                if island.artwork != nil { IslandArtwork(data: island.artwork, size: 18) }
                IslandEqualizer()
            }
        }
    }

    @ViewBuilder private func peekRow(_ peek: IslandPeek) -> some View {
        HStack(spacing: 12) {
            switch peek {
            case .music:
                IslandArtwork(data: island.artwork, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: island.music?.title ?? "").font(.callout.weight(.semibold)).lineLimit(1)
                    Text(verbatim: island.music?.artist ?? "").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 8)
                IslandEqualizer()
            case .mail(let m):
                Image(systemName: "envelope.fill").font(.title3).foregroundStyle(UsageColor.calm)
                    .frame(width: 40, height: 40)
                    .background(.white.opacity(0.08), in: .rect(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: m.from).font(.callout.weight(.semibold)).lineLimit(1)
                    Text(verbatim: m.subject).font(.caption).lineLimit(1)
                    Text(verbatim: m.preview ?? "").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 18)
        .frame(height: NotchLayout.peekHeight)
    }

    /// O filhote no topo da lateral, as abas flutuando embaixo dele, e a aba
    /// aberta ao lado.
    private var expanded: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 10) {
                chick(40)
                IslandRail(state: island)
            }
            switch island.currentTab {
            case .usage: usage()
            case .sessions: IslandSessionsTab(state: island).frame(width: 330)
            case .music: IslandMusicTab(state: island)
            case .agenda: IslandAgendaTab(state: island).frame(width: 330)
            case .mail: IslandMailTab(state: island)
            }
        }
    }
}
