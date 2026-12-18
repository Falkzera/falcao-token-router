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
                    .padding([.horizontal, .bottom], 14)
                    .fixedSize()
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { s in
                        model.expandedSize = CGSize(
                            width: max(s.width, model.symmetricWidth),
                            height: min(s.height, NotchLayout.panel.height))
                    }
                    .transition(.opacity)
            } else {
                VStack(spacing: 0) {
                    // A faixa fica no lugar do notch mesmo quando o desenho
                    // está centrado e mais largo (com o aviso embaixo).
                    wings.offset(x: model.wingsOffset - model.shapeOffset)
                    if let peek = island.peek { peekRow(peek).transition(.opacity) }
                }
            }
        }
        .frame(width: size.width, height: size.height)
        // As abas flutuam POR FORA da ilha, soltas à esquerda dela.
        .overlay(alignment: .topLeading) {
            if model.expanded {
                IslandRail(state: island)
                    .offset(x: -NotchLayout.rail, y: model.geometry.height + NotchLayout.railTop)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .offset(x: model.shapeOffset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // O painel do Falcão segue a aparência do sistema; a ilha é sempre
        // preta, então o conteúdo dela se desenha no modo escuro.
        .environment(\.colorScheme, .dark)
        .animation(.spring(duration: 0.28), value: model.expanded)
        .animation(.spring(duration: 0.35), value: island.peek)
        .animation(.spring(duration: 0.3), value: model.left)
        .animation(.spring(duration: 0.3), value: model.right)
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
            .fixedSize()
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { model.leftContent = $0 }
            // Cada lado encostado na sua ponta, com o mesmo respiro.
            .padding(.leading, NotchLayout.edge)
            .frame(width: model.left, alignment: .leading)
            Color.clear.frame(width: model.geometry.width)
            right
                .fixedSize()
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { model.rightContent = $0 }
                .padding(.trailing, NotchLayout.edge)
                .frame(width: model.right, alignment: .trailing)
                .clipped()
        }
        .frame(width: model.wingsWidth, height: model.geometry.height)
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

    /// A faixa do notch continua em cima (o filhote e o uso), e a aba aberta
    /// embaixo. As abas ficam fora, no `IslandRail`.
    private var contentWidth: CGFloat {
        max(model.symmetricWidth - 28, 330)
    }

    private var expanded: some View {
        VStack(spacing: 8) {
            // A faixa tem a largura do notch fechado e avança sobre a margem da
            // ilha (o `frame` menor a centra e deixa transbordar igual dos dois
            // lados). Se ocupasse a largura toda, a ilha ficaria 28 pontos mais
            // larga que a aba, e a aba encostaria à esquerda.
            wings
                .offset(x: model.wingsOffset)
                .frame(width: contentWidth)
            Group {
                switch island.currentTab {
                case .usage: usage()
                case .sessions: IslandSessionsTab(state: island)
                case .music: IslandMusicTab(state: island)
                case .agenda: IslandAgendaTab(state: island)
                case .mail: IslandMailTab(state: island)
                case .system: IslandSystemTab(state: island)
                }
            }
            // A aba ocupa a largura toda da ilha, que é a do notch com as asas;
            // nunca menos que os 330 do painel.
            .frame(width: contentWidth)
        }
    }
}
