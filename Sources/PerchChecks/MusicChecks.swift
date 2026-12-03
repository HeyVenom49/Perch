import Foundation
import PerchCore

@MainActor func runMusicChecks() {
    let t0 = Date(timeIntervalSince1970: 5_000)
    suite("Music playing") {
        let np = NowPlayingParser.parse(app: .music, userInfo: [
            "Name": "Song", "Artist": "Artist", "Album": "Album", "Player State": "Playing", "Total Time": 200_000,
        ], now: t0)
        expectEqual(np?.title, "Song")
        expectEqual(np?.artist, "Artist")
        expectEqual(np?.isPlaying, true)
        expectEqual(np?.duration, 200)
        expect(np?.position == nil, "Music notification has no position")
    }
    suite("Spotify paused position") {
        let np = NowPlayingParser.parse(app: .spotify, userInfo: [
            "Name": "Track", "Artist": "A", "Album": "B", "Player State": "Paused", "Duration": 180_000,
            "Playback Position": 42.0,
        ], now: t0)
        expectEqual(np?.isPlaying, false)
        expectEqual(np?.position(at: t0 + 100), 42)
    }
    suite("position interpolates and clamps") {
        var np = NowPlayingParser.parse(app: .spotify, userInfo: [
            "Name": "Track", "Artist": "A", "Album": "B", "Player State": "Playing", "Duration": 60_000,
            "Playback Position": 40.0,
        ], now: t0)!
        expectEqual(np.position(at: t0 + 10), 50)
        expectEqual(np.position(at: t0 + 100), 60)
        np.setPosition(5, at: t0)
        expectEqual(np.position(at: t0 + 1), 6)
    }
    suite("stopped or empty") {
        expect(NowPlayingParser.parse(app: .music, userInfo: ["Name": "x", "Player State": "Stopped"], now: t0) == nil, "stopped")
        expect(NowPlayingParser.parse(app: .spotify, userInfo: ["Player State": "Playing"], now: t0) == nil, "no name")
    }
}
