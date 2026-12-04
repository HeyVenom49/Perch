import Foundation
import PerchCore

@MainActor func runBrowserChecks() {
    let now = Date(timeIntervalSince1970: 1_000)
    func p(_ s: String) -> BrowserMedia? { BrowserMedia.parse(Data(s.utf8)) }
    suite("browser payload: playing YouTube") {
        let m = p(#"{"state":"playing","title":"Lo-fi beats","artist":"Lofi Girl","site":"youtube.com","artwork":"https://i.ytimg.com/vi/x/hq.jpg","duration":3600,"position":120,"canNext":true,"canPrevious":false,"tab":7}"#)
        expectEqual(m?.state, .playing)
        expectEqual(m?.site, "youtube.com")
        expectEqual(m?.artwork?.host(), "i.ytimg.com")
        expectEqual(m?.canNext, true)
        let np = m?.nowPlaying(at: now)
        expectEqual(np?.app, .browser)
        expectEqual(np?.title, "Lo-fi beats")
        expectEqual(np?.album, "youtube.com", "site shown on the album line")
        expectEqual(np?.isPlaying, true)
        expectEqual(np?.position(at: now + 10), 130)
        expectEqual(np?.duration, 3600)
    }
    suite("browser payload: live stream and missing fields") {
        let m = p(#"{"state":"playing","title":"Live","site":"twitch.tv","duration":null,"position":5}"#)
        expect(m?.nowPlaying(at: now)?.duration == nil, "live has no duration")
        expectEqual(m?.nowPlaying(at: now)?.artist, "", "no artist")
        expectEqual(m?.canNext, false, "defaults off")
        let inf = p(#"{"state":"playing","title":"Inf","site":"x.com","duration":"Infinity"}"#)
        expect(inf?.nowPlaying(at: now)?.duration == nil, "non-numeric duration ignored")
    }
    suite("browser payload: paused, none, junk") {
        expectEqual(p(#"{"state":"paused","title":"T","site":"s"}"#)?.nowPlaying(at: now)?.isPlaying, false)
        expect(p(#"{"state":"none"}"#)?.nowPlaying(at: now) == nil, "nothing playing")
        expect(p(#"{"state":"playing","title":"   ","site":"s"}"#)?.nowPlaying(at: now) == nil, "untitled ignored")
        expect(p("not json") == nil, "junk")
        expect(p(#"{"state":"playing","title":"T","site":"s","artwork":"javascript:alert(1)"}"#)?.artwork == nil, "only http(s) artwork")
        let long = String(repeating: "a", count: 5000)
        expectEqual(p(#"{"state":"playing","title":"\#(long)","site":"s"}"#)?.title.count, 300, "title capped")
    }
    suite("browser command encoding") {
        let data = BrowserCommand.seek(42).json
        let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        expectEqual(obj?["action"] as? String, "seek")
        expectEqual(obj?["value"] as? Double, 42)
        expectEqual((try JSONSerialization.jsonObject(with: BrowserCommand.toggle.json) as? [String: Any])?["action"] as? String, "toggle")
    }
}
