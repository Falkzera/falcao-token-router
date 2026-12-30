import Foundation
import Testing
@testable import CCUsageCore

@Suite struct IslandTests {
    @Test func waitingSessionBeatsEverything() {
        #expect(IslandMood.resolve(sessionWaiting: true, meetingSoon: true, overThreshold: true,
                                   sessionBusy: true, awake: true) == .needsYou)
        #expect(IslandMood.resolve(sessionWaiting: false, meetingSoon: true, overThreshold: true,
                                   sessionBusy: true, awake: true) == .meeting)
        #expect(IslandMood.resolve(sessionWaiting: false, meetingSoon: false, overThreshold: false,
                                   sessionBusy: true, awake: false) == .working)
    }

    @Test func nothingHappeningSleeps() {
        #expect(IslandMood.resolve(sessionWaiting: false, meetingSoon: false, overThreshold: false,
                                   sessionBusy: false, awake: false) == .sleep)
    }

    private func track(playing: Bool, elapsed: Double = 30) -> NowPlaying? {
        NowPlaying(json: Data("""
            {"title":"Faixa","artist":"Artista","duration":200,"elapsedtime":\(elapsed),
             "playbackrate":1,"timestamp":1000,"playing":\(playing)}
            """.utf8))
    }

    /// Tocando, a posição anda com o relógio desde a amostra; pausada, fica.
    @Test func positionAdvancesOnlyWhilePlaying() throws {
        let later = Date(timeIntervalSince1970: 1_010)
        #expect(try #require(track(playing: true)).position(at: later) == 40)
        #expect(try #require(track(playing: false)).position(at: later) == 30)
    }

    @Test func positionStopsAtTheEndOfTheTrack() throws {
        let much = Date(timeIntervalSince1970: 9_999)
        #expect(try #require(track(playing: true, elapsed: 190)).position(at: much) == 200)
    }

    @Test func noTitleMeansNoTrack() {
        #expect(NowPlaying(json: Data(#"{"playing":true}"#.utf8)) == nil)
        #expect(NowPlaying(json: Data("lixo".utf8)) == nil)
    }
}
