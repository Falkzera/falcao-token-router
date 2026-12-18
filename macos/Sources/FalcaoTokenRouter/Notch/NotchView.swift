import SwiftUI

/// O desenho do notch: fechado, as asas ao lado do recorte da tela; aberto, o
/// painel inteiro embaixo dele.
struct NotchView<Leading: View, Expanded: View>: View {
    let model: NotchModel
    @ViewBuilder let leading: () -> Leading
    @ViewBuilder let expanded: () -> Expanded

    var body: some View {
        let size = model.shapeSize
        ZStack(alignment: .top) {
            UnevenRoundedRectangle(bottomLeadingRadius: model.expanded ? 22 : 10,
                                   bottomTrailingRadius: model.expanded ? 22 : 10,
                                   style: .continuous)
                .fill(.black)
            if model.expanded {
                expanded()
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
                HStack(spacing: 0) {
                    leading()
                        .frame(width: NotchLayout.wing, alignment: .center)
                    Spacer(minLength: model.geometry.width)
                    Color.clear.frame(width: NotchLayout.wing)
                }
                .frame(height: model.geometry.height)
            }
        }
        .frame(width: size.width, height: size.height)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // O painel do Falcão segue a aparência do sistema; o notch é sempre preto,
        // então o conteúdo dele se desenha no modo escuro para o texto ter contraste.
        .environment(\.colorScheme, .dark)
        .animation(.spring(duration: 0.28), value: model.expanded)
    }
}
