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

@MainActor func runArtworkTintChecks() {
    suite("artwork tint: dark covers are lifted so the colour shows on black") {
        let t = ArtworkTint.tint(averageRed: 0.05, green: 0.07, blue: 0.20)
        expect(t != nil, "a navy cover has a colour")
        if let t {
            expect(max(t.red, t.green, t.blue) >= 0.55, "bright enough on black")
            expect(t.blue > t.red && t.blue > t.green, "still blue")
        }
    }
    suite("artwork tint: grey covers have no colour (stay white)") {
        expect(ArtworkTint.tint(averageRed: 0.30, green: 0.31, blue: 0.30) == nil, "grey")
        expect(ArtworkTint.tint(averageRed: 0.02, green: 0.02, blue: 0.02) == nil, "black")
    }
    suite("artwork tint: very bright covers are calmed") {
        let t = ArtworkTint.tint(averageRed: 1.0, green: 0.95, blue: 0.40)
        expect(t != nil, "yellow has a colour")
        if let t { expect(max(t.red, t.green, t.blue) <= 0.92, "not glaring") }
    }
}

@MainActor func runPlayerControlChecks() {
    suite("player controls: what each app supports") {
        let m = PlayerFeatures.of(.music), s = PlayerFeatures.of(.spotify), b = PlayerFeatures.of(.browser)
        expect(m.shuffle && m.favorite && m.volume, "Music: shuffle, like, volume")
        expectEqual(m.repeatModes, [.off, .all, .one])
        expect(s.shuffle && s.volume && !s.favorite, "Spotify: no like")
        expectEqual(s.repeatModes, [.off, .all], "Spotify: repeat on/off only")
        expect(!b.shuffle && !b.favorite && !b.volume && b.repeatModes.isEmpty, "Brave: none")
    }
    suite("player controls: repeat cycles through what the app has") {
        expectEqual(RepeatMode.off.next(in: PlayerFeatures.of(.music).repeatModes), .all)
        expectEqual(RepeatMode.all.next(in: PlayerFeatures.of(.music).repeatModes), .one)
        expectEqual(RepeatMode.one.next(in: PlayerFeatures.of(.music).repeatModes), .off)
        expectEqual(RepeatMode.all.next(in: PlayerFeatures.of(.spotify).repeatModes), .off)
    }
    suite("player controls: commands") {
        expectEqual(PlayerScript.setShuffle(true, app: .music), "set shuffle enabled to true")
        expectEqual(PlayerScript.setShuffle(false, app: .spotify), "set shuffling to false")
        expectEqual(PlayerScript.setRepeat(.one, app: .music), "set song repeat to one")
        expectEqual(PlayerScript.setRepeat(.all, app: .spotify), "set repeating to true")
        expectEqual(PlayerScript.setVolume(0.42, app: .music), "set sound volume to 42")
        expectEqual(PlayerScript.setVolume(1.7, app: .spotify), "set sound volume to 100", "clamped")
        expectEqual(PlayerScript.setFavorite(true), "set favorited of current track to true")
        expect(PlayerScript.query(app: .browser) == nil, "Brave isn't scriptable")
    }
    suite("player controls: reading the state back") {
        let m = PlayerScript.parseState(app: .music, shuffle: true, repeatRaw: "one", favorite: false, volume: 64)
        expectEqual(m.shuffle, true); expectEqual(m.repeatMode, .one); expectEqual(m.favorite, false); expectEqual(m.volume, 0.64)
        let s = PlayerScript.parseState(app: .spotify, shuffle: false, repeatRaw: "true", favorite: nil, volume: 100)
        expectEqual(s.repeatMode, .all); expectEqual(s.favorite, nil); expectEqual(s.volume, 1.0)
    }
}

@MainActor func runCoverPaletteChecks() {
    typealias RGB = ArtworkTint.RGB
    func hueOf(_ c: RGB) -> Double {
        let mx = max(c.red, c.green, c.blue), mn = min(c.red, c.green, c.blue)
        guard mx > mn else { return 0 }
        var h: Double
        if mx == c.red { h = (c.green - c.blue) / (mx - mn) } else if mx == c.green { h = 2 + (c.blue - c.red) / (mx - mn) } else { h = 4 + (c.red - c.green) / (mx - mn) }
        h = (h / 6).truncatingRemainder(dividingBy: 1); if h < 0 { h += 1 }
        return h
    }
    func hueGap(_ a: RGB, _ b: RGB) -> Double { let d = abs(hueOf(a) - hueOf(b)); return min(d, 1 - d) }
    let pink = RGB(red: 0.88, green: 0.34, blue: 0.50), purple = RGB(red: 0.55, green: 0.25, blue: 0.69)
    let blue = RGB(red: 0.15, green: 0.30, blue: 0.80), orange = RGB(red: 0.95, green: 0.50, blue: 0.10)
    let black = RGB(red: 0, green: 0, blue: 0)

    suite("cover palette: two-tone cover yields two distinct colours") {
        let p = CoverPalette.make(pixels: Array(repeating: pink, count: 128) + Array(repeating: purple, count: 128))
        expect(p != nil, "has a palette")
        if let p {
            expect(hueGap(p.primary, p.secondary) > 0.08, "hues differ")
            expect(max(p.primary.red, p.primary.green, p.primary.blue) >= 0.7, "primary legible")
            expect(max(p.secondary.red, p.secondary.green, p.secondary.blue) >= 0.7, "secondary legible")
        }
    }
    suite("cover palette: grey cover has none") {
        expect(CoverPalette.make(pixels: Array(repeating: RGB(red: 0.5, green: 0.5, blue: 0.5), count: 256)) == nil, "grey")
    }
    suite("cover palette: single colour falls back to a shade of itself") {
        let p = CoverPalette.make(pixels: Array(repeating: blue, count: 256))
        expect(p != nil, "has a palette")
        if let p {
            expect(hueGap(p.primary, p.secondary) <= 0.03, "same hue")
            let vp = max(p.primary.red, p.primary.green, p.primary.blue), vs = max(p.secondary.red, p.secondary.green, p.secondary.blue)
            expect(abs(vp - vs) >= 0.1, "value differs by at least 0.1")
            expect(vp >= 0.7 && vs >= 0.7, "legible")
        }
    }
    suite("cover palette: small colour patch on black still wins") {
        let p = CoverPalette.make(pixels: Array(repeating: black, count: 240) + Array(repeating: orange, count: 16))
        expect(p != nil, "has a palette")
        if let p {
            expect(hueGap(p.primary, orange) <= 0.03, "primary is orange")
            expect(max(p.secondary.red, p.secondary.green, p.secondary.blue) >= 0.7, "secondary legible")
        }
    }
    suite("cover palette: tinted shadows do not outvote real colour") {
        let shadow = RGB(red: 0.06, green: 0.08, blue: 0.06), darkGrey = RGB(red: 0.12, green: 0.12, blue: 0.12)
        let red = RGB(red: 0.85, green: 0.12, blue: 0.10)
        let p = CoverPalette.make(pixels: Array(repeating: shadow, count: 200) + Array(repeating: darkGrey, count: 40)
                                  + Array(repeating: red, count: 16))
        expect(p != nil, "has a palette")
        if let p { expect(hueGap(p.primary, red) <= 0.03, "primary is red, not a lifted green") }
    }
    suite("cover palette: an all-dark tinted cover has none") {
        expect(CoverPalette.make(pixels: Array(repeating: RGB(red: 0.06, green: 0.08, blue: 0.06), count: 256)) == nil, "dark green cast")
    }
}
