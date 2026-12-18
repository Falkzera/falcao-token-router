import Foundation

/// O que o mascote da ilha está fazendo, do mais calmo ao mais urgente.
public enum IslandMood: Int, Comparable, Sendable {
    /// Nada acontecendo.
    case sleep
    /// Acordado: ilha aberta, música tocando, ou logo depois de um evento.
    case idle
    /// Alguma sessão do Claude Code trabalhando: no notebook.
    case working
    /// A conta ativa de algum grupo passou do limiar: faíscas.
    case alert
    /// Reunião começando em breve: despertador.
    case meeting
    /// Alguma sessão parou esperando o usuário: balão "!".
    case needsYou

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    /// O humor é o do sinal mais urgente. "Precisa de você" vence tudo porque é
    /// o único que trava trabalho até o usuário agir; o resto informa.
    public static func resolve(sessionWaiting: Bool, meetingSoon: Bool, overThreshold: Bool,
                               sessionBusy: Bool, awake: Bool) -> IslandMood {
        if sessionWaiting { return .needsYou }
        if meetingSoon { return .meeting }
        if overThreshold { return .alert }
        if sessionBusy { return .working }
        return awake ? .idle : .sleep
    }
}

/// A faixa que o macOS diz estar tocando, como o adaptador do MediaRemote a entrega.
public struct NowPlaying: Equatable, Sendable {
    public let title: String
    public let artist: String?
    public let album: String?
    public let duration: Double?
    public let elapsed: Double?
    public let rate: Double
    public let timestamp: Date?
    public let playing: Bool

    /// Do JSON do adaptador (`now-playing.pl`). Sem título não há faixa.
    public init?(json: Data) {
        guard let obj = try? JSONSerialization.jsonObject(with: json) as? [String: Any],
              let title = obj["title"] as? String, !title.isEmpty
        else { return nil }
        self.title = title
        artist = obj["artist"] as? String
        album = obj["album"] as? String
        duration = obj["duration"] as? Double
        elapsed = obj["elapsedtime"] as? Double
        rate = obj["playbackrate"] as? Double ?? 1
        timestamp = (obj["timestamp"] as? Double).map { Date(timeIntervalSince1970: $0) }
        playing = obj["playing"] as? Bool ?? false
    }

    /// O MediaRemote dá a posição num instante (`elapsed` em `timestamp`); daí
    /// em diante ela anda sozinha, na velocidade de reprodução. Ler o sistema a
    /// cada segundo só para mover a barra custaria um processo por segundo.
    public func position(at now: Date) -> Double? {
        guard let elapsed else { return nil }
        let drift = playing ? (timestamp.map { now.timeIntervalSince($0) } ?? 0) * rate : 0
        return min(elapsed + drift, duration ?? .infinity)
    }
}
