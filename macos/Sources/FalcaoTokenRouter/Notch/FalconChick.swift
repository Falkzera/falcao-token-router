import SwiftUI
import CCUsageCore

/// Acontecimentos que ganham uma animação curta por cima do humor do momento.
struct IslandEvent: Equatable {
    enum Kind { case track, account, mail }
    let kind: Kind
    let start: Date

    var duration: Double {
        switch kind {
        case .track: 1.4
        case .account: 1.6
        case .mail: 2.6
        }
    }

    /// 0…1 enquanto a animação roda; nil fora dela.
    func progress(at t: Date) -> Double? {
        let p = t.timeIntervalSince(start) / duration
        return p >= 0 && p < 1 ? p : nil
    }
}

/// As cores do filhote. Penugem branca (filhote de falcão nasce branco), asas no
/// verde da marca, bico e pés amarelos, e a "lágrima" escura sob o olho, que é a
/// marca de rosto dos falcões.
private enum Ink {
    static let down = Color(red: 1.00, green: 1.00, blue: 1.00)
    static let downMid = Color(red: 0.92, green: 0.96, blue: 0.93)
    static let downShade = Color(red: 0.68, green: 0.78, blue: 0.71)
    static let outline = Color(red: 0.16, green: 0.29, blue: 0.22).opacity(0.85)
    static let wing = UsageColor.calm
    static let wingDark = Color(red: 0.18, green: 0.35, blue: 0.27)
    static let beak = Color(red: 0.98, green: 0.78, blue: 0.25)
    static let beakTip = Color(red: 0.26, green: 0.29, blue: 0.33)
    static let eye = Color(red: 0.07, green: 0.09, blue: 0.09)
    static let mask = Color(red: 0.22, green: 0.33, blue: 0.28)
    static let feet = Color(red: 0.96, green: 0.74, blue: 0.24)
    static let glow = Color(red: 0.32, green: 0.65, blue: 0.43)
}

private func oval(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> Path {
    Path(ellipseIn: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2))
}

private func fluff(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) -> GraphicsContext.Shading {
    .radialGradient(Gradient(colors: [Ink.down, Ink.downMid, Ink.downShade]),
                    center: CGPoint(x: cx, y: cy), startRadius: 1, endRadius: r)
}

private func ease(_ p: Double) -> Double { p < 0.5 ? 2 * p * p : 1 - pow(-2 * p + 2, 2) / 2 }

private extension GraphicsContext {
    /// Desenha girado em torno de um pivô (topete, asas, despertador).
    func rotated(_ deg: Double, around p: CGPoint, _ draw: (inout GraphicsContext) -> Void) {
        var c = self
        c.translateBy(x: p.x, y: p.y)
        c.rotate(by: .degrees(deg))
        c.translateBy(x: -p.x, y: -p.y)
        draw(&c)
    }
}

/// O mascote da ilha: um filhote de falcão desenhado em vetor num espaço 100×100.
struct FalconChick: View {
    let mood: IslandMood
    let size: CGFloat
    var music = false
    var event: IslandEvent?

    var body: some View {
        // 15 quadros por segundo acordado, 4 dormindo: suave e quase sem CPU.
        TimelineView(.periodic(from: .now, by: mood == .sleep && event == nil ? 0.25 : 1.0 / 15)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            let p = event?.progress(at: ctx.date)
            let kind = p == nil ? nil : event?.kind
            Canvas { gc, sz in
                let s = min(sz.width, sz.height) / 100
                gc.scaleBy(x: s, y: s)
                draw(&gc, t, kind: kind, p: p ?? 0)
            }
            .frame(width: size, height: size)
            .overlay { notes(t, burst: kind == .track ? p : nil) }
            .overlay(alignment: .top) {
                if mood == .needsYou {
                    Text(verbatim: "!")
                        .font(.system(size: size * 0.26, weight: .black, design: .rounded))
                        .foregroundStyle(.black)
                        .padding(.horizontal, size * 0.07)
                        .background(UsageColor.warning, in: .rect(cornerRadius: size * 0.08))
                        .opacity(sin(t * 6) > -0.5 ? 1 : 0.35)
                        .offset(x: size * 0.42, y: -size * 0.12)
                }
            }
            .overlay(alignment: .topTrailing) {
                if mood == .sleep && kind == nil {
                    Text(verbatim: Int(t) % 2 == 0 ? "z" : "Z")
                        .font(.system(size: size * 0.24, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.75))
                        .offset(x: size * 0.12, y: -size * 0.08)
                }
            }
            // Troca de conta: um giro em 3D, como virar uma carta.
            .rotation3DEffect(.degrees(kind == .account ? 360 * ease(p ?? 0) : 0), axis: (0, 1, 0))
            // Troca de música: um requebrado.
            .rotationEffect(.degrees(kind == .track ? sin((p ?? 0) * 4 * .pi) * 14 : 0))
            .offset(y: offsetY(t, kind: kind, p: p ?? 0))
        }
        .accessibilityHidden(true)
    }

    private func offsetY(_ t: Double, kind: IslandEvent.Kind?, p: Double) -> CGFloat {
        switch kind {
        case .track: return -sin(p * .pi) * size * 0.22
        case .account: return -sin(p * .pi) * size * 0.12
        case .mail: return p < 0.4 ? 0 : -abs(sin((p - 0.4) * 3 * .pi)) * size * 0.08
        case nil: break
        }
        if mood == .needsYou { return -abs(sin(t * .pi / 0.3)) * size * 0.08 }
        if mood == .working { return 0 }
        if music && mood != .sleep { return sin(t * 2 * .pi / 0.6) * size * 0.03 }  // no ritmo
        return sin(t * 2 * .pi / 2.4) * size * 0.015  // respirando
    }

    /// Notas saindo dos fones: uma de cada vez tocando; um leque quando a faixa troca.
    @ViewBuilder private func notes(_ t: Double, burst: Double?) -> some View {
        if let p = burst {
            ForEach(0..<4, id: \.self) { i in
                let angle = (-60.0 + Double(i) * 40) * .pi / 180
                Text(verbatim: i % 2 == 0 ? "♪" : "♫")
                    .font(.system(size: size * 0.28, weight: .bold))
                    .foregroundStyle(Ink.glow)
                    .offset(x: sin(angle) * size * 0.75 * p, y: -cos(angle) * size * 0.6 * p)
                    .opacity(1 - p)
            }
        } else if music && mood != .sleep && mood != .needsYou {
            ForEach(0..<2, id: \.self) { i in
                let phase = (t / 1.8 + Double(i) / 2).truncatingRemainder(dividingBy: 1)
                Text(verbatim: i == 0 ? "♪" : "♫")
                    .font(.system(size: size * 0.2, weight: .bold))
                    .foregroundStyle(Ink.glow.opacity(0.9))
                    .offset(x: size * (0.38 + 0.25 * phase), y: -size * (0.1 + 0.3 * phase) + sin(phase * 6) * 2)
                    .opacity(phase < 0.15 ? phase / 0.15 : 1 - (phase - 0.15) / 0.85)
            }
        }
    }

    // ponytail: um desenho só, com os adereços por humor; separar em peças se
    // um segundo mascote aparecer.
    private func draw(_ gc: inout GraphicsContext, _ t: Double, kind: IslandEvent.Kind?, p: Double) {
        let asleep = mood == .sleep && kind == nil
        let happy = kind == .track || kind == .account
        let excited = mood == .alert || mood == .needsYou || mood == .meeting || kind == .mail

        // Topete de penugem: balança acordado, deita dormindo, arrepia agitado.
        let sway = asleep ? 30 : sin(t * 2 * .pi / (happy ? 0.5 : 2.2)) * (excited || happy ? 14 : 7)
        gc.rotated(sway, around: CGPoint(x: 50, y: 32)) { c in
            for (dx, h, tilt) in [(-5.0, 13.0, -22.0), (0.0, 17.0, 0.0), (5.0, 12.0, 24.0)] {
                c.rotated(tilt, around: CGPoint(x: 50 + dx, y: 32)) { cc in
                    var wisp = Path()
                    wisp.move(to: CGPoint(x: 47 + dx, y: 32))
                    wisp.addQuadCurve(to: CGPoint(x: 50 + dx, y: 32 - h), control: CGPoint(x: 45 + dx, y: 32 - h * 0.6))
                    wisp.addQuadCurve(to: CGPoint(x: 53 + dx, y: 32), control: CGPoint(x: 55 + dx, y: 32 - h * 0.6))
                    cc.fill(wisp, with: fluff(50 + dx, 32 - h, h))
                    cc.stroke(wisp, with: .color(Ink.outline), lineWidth: 0.8)
                }
            }
        }

        // Asinhas verdes: abertas chamando você, segurando o e-mail ou comemorando.
        if mood != .working || kind != nil {
            let up = mood == .needsYou || happy || (kind == .mail && p > 0.3)
            for (x, dir) in [(18.0, -1.0), (82.0, 1.0)] {
                let flap = happy || mood == .needsYou ? sin(t * 14) * 10 : 0
                gc.rotated(up ? -dir * (55 + flap) : dir * 14, around: CGPoint(x: x - dir * 3, y: 56)) { c in
                    let wing = oval(x, 66, 7, 13)
                    c.fill(wing, with: .linearGradient(Gradient(colors: [Ink.wing, Ink.wingDark]),
                                                       startPoint: CGPoint(x: x, y: 54), endPoint: CGPoint(x: x, y: 79)))
                    c.stroke(wing, with: .color(Ink.outline), lineWidth: 0.9)
                    for k in 0..<3 {  // as pontas das penas
                        var tip = Path()
                        tip.move(to: CGPoint(x: x - 4 + Double(k) * 4, y: 72))
                        tip.addLine(to: CGPoint(x: x - 3 + Double(k) * 4, y: 78))
                        c.stroke(tip, with: .color(Ink.wingDark), style: StrokeStyle(lineWidth: 1, lineCap: .round))
                    }
                }
            }
        }

        // Pés com três dedos.
        for x in [38.0, 62.0] {
            var toes = Path()
            for dx in [-4.0, 0.0, 4.0] {
                toes.move(to: CGPoint(x: x, y: 88))
                toes.addLine(to: CGPoint(x: x + dx, y: 94))
            }
            gc.stroke(toes, with: .color(Ink.feet), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
        }

        // Corpo de penugem com pintinhas no peito.
        let body = oval(50, 60, 33, 31)
        gc.fill(body, with: fluff(40, 46, 52))
        gc.stroke(body, with: .color(Ink.outline), lineWidth: 1.2)
        for (x, y) in [(42.0, 76.0), (50.0, 79.0), (58.0, 76.0), (46.0, 83.0), (54.0, 83.0)] {
            gc.fill(oval(x, y, 1.2, 1.6), with: .color(Ink.downShade.opacity(0.9)))
        }

        // Olhos: felizes (^ ^) nos eventos, fechados dormindo, abertos e curiosos à toa.
        let blink = asleep || (!happy && t.truncatingRemainder(dividingBy: 4) < 0.14)
        let cycle = t.truncatingRemainder(dividingBy: 15)
        var look: CGFloat = mood == .idle ? (cycle > 6 && cycle < 7.6 ? -2.5 : cycle > 9.6 && cycle < 11.2 ? 2.5 : 0) : 0
        if mood == .meeting || kind == .mail { look = 2.5 }  // olha para o despertador / o envelope
        for x in [37.0, 63.0] {
            // A lágrima do falcão, descendo do olho.
            var tear = Path()
            tear.move(to: CGPoint(x: x - 3, y: 58))
            tear.addQuadCurve(to: CGPoint(x: x, y: 69), control: CGPoint(x: x - 4, y: 65))
            tear.addQuadCurve(to: CGPoint(x: x + 3, y: 58), control: CGPoint(x: x + 4, y: 65))
            gc.fill(tear, with: .color(Ink.mask.opacity(0.55)))
            if happy {
                var arc = Path()
                arc.move(to: CGPoint(x: x - 5, y: 54))
                arc.addQuadCurve(to: CGPoint(x: x + 5, y: 54), control: CGPoint(x: x, y: 46))
                gc.stroke(arc, with: .color(Ink.eye), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            } else if blink {
                var lid = Path()
                lid.move(to: CGPoint(x: x - 5.5, y: 53))
                lid.addQuadCurve(to: CGPoint(x: x + 5.5, y: 53), control: CGPoint(x: x, y: 57))
                gc.stroke(lid, with: .color(Ink.eye), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
            } else {
                let wide: CGFloat = excited ? 1.12 : 1
                gc.fill(oval(x + look, 52, 7.4 * wide, 7.8 * wide), with: .color(Ink.beak.opacity(0.9)))  // anel amarelo
                gc.fill(oval(x + look, 52, 5.8 * wide, 6.4 * wide), with: .color(Ink.eye))
                gc.fill(oval(x + look - 1.8, 49.5, 2.2, 2.2), with: .color(.white))
                gc.fill(oval(x + look + 2, 55, 0.9, 0.9), with: .color(.white.opacity(0.7)))
            }
        }

        // Bico curvo: amarelo, com a ponta escura em gancho. Abre quando agitado.
        let open: CGFloat = excited || happy ? 2.6 : 0
        var upper = Path()
        upper.move(to: CGPoint(x: 44, y: 58))
        upper.addQuadCurve(to: CGPoint(x: 56, y: 58), control: CGPoint(x: 50, y: 54))
        upper.addQuadCurve(to: CGPoint(x: 50, y: 67), control: CGPoint(x: 56, y: 63))
        upper.addQuadCurve(to: CGPoint(x: 44, y: 58), control: CGPoint(x: 44, y: 63))
        gc.fill(upper, with: .color(Ink.beak))
        gc.stroke(upper, with: .color(Ink.outline), lineWidth: 0.8)
        gc.fill(oval(50, 65.5, 1.8, 1.8), with: .color(Ink.beakTip))
        if open > 0 {
            gc.fill(oval(50, 66 + open, 3.2, open), with: .color(Color(red: 0.85, green: 0.35, blue: 0.35)))
        }

        // Fones quando tem música.
        if music {
            var band = Path()
            band.move(to: CGPoint(x: 18, y: 50))
            band.addQuadCurve(to: CGPoint(x: 82, y: 50), control: CGPoint(x: 50, y: 6))
            gc.stroke(band, with: .color(Color(white: 0.18)), style: StrokeStyle(lineWidth: 5, lineCap: .round))
            gc.stroke(band, with: .color(Color(white: 0.85)), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
            let pulse = asleep ? 0 : abs(sin(t * 2 * .pi / 0.6)) * 0.6
            for x in [16.0, 84.0] {
                let cup = Path(roundedRect: CGRect(x: x - 5.5, y: 44, width: 11, height: 17), cornerRadius: 4.5)
                gc.fill(cup, with: .linearGradient(Gradient(colors: [Color(white: 0.35), Color(white: 0.12)]),
                                                   startPoint: CGPoint(x: x, y: 44), endPoint: CGPoint(x: x, y: 61)))
                gc.fill(oval(x, 52.5, 2.2 + pulse, 2.2 + pulse), with: .color(Ink.glow))
            }
        }

        // Notebook quando o Claude está trabalhando: tampa na frente, garras digitando.
        if mood == .working && kind == nil {
            let lid = Path(roundedRect: CGRect(x: 26, y: 70, width: 48, height: 20), cornerRadius: 3)
            gc.fill(lid, with: .linearGradient(Gradient(colors: [Color(white: 0.78), Color(white: 0.48)]),
                                               startPoint: CGPoint(x: 30, y: 70), endPoint: CGPoint(x: 70, y: 90)))
            gc.stroke(lid, with: .color(.black.opacity(0.35)), lineWidth: 0.8)
            gc.fill(oval(50, 80, 3, 3), with: .color(Ink.glow.opacity(0.55 + 0.4 * abs(sin(t * 1.5)))))
            var deck = Path()
            deck.addLines([CGPoint(x: 21, y: 90), CGPoint(x: 79, y: 90), CGPoint(x: 84, y: 96), CGPoint(x: 16, y: 96)])
            deck.closeSubpath()
            gc.fill(deck, with: .color(Color(white: 0.86)))
            let tap = Int(t * 7) % 2
            for (i, x) in [30.0, 70.0].enumerated() {
                let wingTip = oval(x, i == tap ? 87 : 90, 5.5, 4)
                gc.fill(wingTip, with: .color(Ink.wing))
                gc.stroke(wingTip, with: .color(Ink.outline), lineWidth: 0.8)
            }
        }

        // E-mail chegando: o envelope voa da direita e ele segura, sacudindo.
        if kind == .mail {
            let fly = min(p / 0.35, 1)
            let x = 128 - (128 - 72) * ease(fly)
            let y = 60 - sin(fly * .pi) * 22 + (fly >= 1 ? sin(t * 12) * 1.5 : 0)
            gc.rotated(fly < 1 ? (1 - fly) * 40 : sin(t * 10) * 6, around: CGPoint(x: x, y: y)) { c in
                let env = Path(roundedRect: CGRect(x: x - 12, y: y - 8, width: 24, height: 16), cornerRadius: 2)
                c.fill(env, with: .color(.white))
                c.stroke(env, with: .color(Ink.outline), lineWidth: 1)
                var flap = Path()
                flap.move(to: CGPoint(x: x - 12, y: y - 8))
                flap.addLine(to: CGPoint(x: x, y: y + 1))
                flap.addLine(to: CGPoint(x: x + 12, y: y - 8))
                c.stroke(flap, with: .color(Ink.outline), lineWidth: 1)
                c.fill(oval(x, y + 1, 2.2, 2.2), with: .color(UsageColor.critical))
            }
        }

        // Reunião chegando: despertador tocando do lado.
        if mood == .meeting && kind == nil {
            gc.rotated(sin(t * 40) * 12, around: CGPoint(x: 86, y: 80)) { c in
                for bx in [80.0, 92.0] { c.fill(oval(bx, 66, 3.5, 3), with: .color(UsageColor.warning)) }
                c.fill(oval(86, 76, 10, 10), with: .color(UsageColor.critical))
                c.fill(oval(86, 76, 7.5, 7.5), with: .color(.white))
                var hands = Path()
                hands.move(to: CGPoint(x: 86, y: 76)); hands.addLine(to: CGPoint(x: 86, y: 70.5))
                hands.move(to: CGPoint(x: 86, y: 76)); hands.addLine(to: CGPoint(x: 90, y: 77))
                c.stroke(hands, with: .color(Ink.eye), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
                for lx in [76.0, 96.0] { c.fill(oval(lx, 86, 1.6, 2.4), with: .color(Ink.eye)) }
            }
            if Int(t * 8) % 2 == 0 {  // as linhas do toque
                for (x1, x2) in [(72.0, 68.0), (100.0, 104.0)] {
                    var ring = Path()
                    ring.move(to: CGPoint(x: x1, y: 70)); ring.addLine(to: CGPoint(x: x2, y: 66))
                    ring.move(to: CGPoint(x: x1, y: 76)); ring.addLine(to: CGPoint(x: x2, y: 76))
                    gc.stroke(ring, with: .color(UsageColor.warning), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                }
            }
        }

        // Conta passou do limiar: faíscas.
        if mood == .alert && kind == nil && Int(t * 6) % 2 == 0 {
            for (x, dir) in [(8.0, -1.0), (92.0, 1.0)] {
                var spark = Path()
                spark.addLines([CGPoint(x: x, y: 44), CGPoint(x: x + 5 * dir, y: 51), CGPoint(x: x + 1 * dir, y: 52),
                                CGPoint(x: x + 6 * dir, y: 61)])
                gc.stroke(spark, with: .color(UsageColor.warning),
                          style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
        }

        // Troca de conta: o anel do logo do Falcão girando em volta.
        if kind == .account {
            var ring = Path()
            ring.addArc(center: CGPoint(x: 50, y: 58), radius: 44, startAngle: .degrees(p * 720 - 90),
                        endAngle: .degrees(p * 720 + 180), clockwise: false)
            gc.stroke(ring, with: .color(.white.opacity(0.25 * (1 - p))), style: StrokeStyle(lineWidth: 5))
            gc.stroke(ring, with: .color(.white.opacity(1 - p)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        }
    }
}
