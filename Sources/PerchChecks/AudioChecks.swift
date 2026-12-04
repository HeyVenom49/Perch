import Foundation
import PerchCore

@MainActor func runAudioChecks() {
    func spectrum(bin: Int, value: Float, size: Int = 2048) -> [Float] {
        var m = [Float](repeating: 0, count: size / 2)
        m[bin] = value
        return m
    }
    func make() -> SpectrumShaper {
        SpectrumShaper(bands: 24, sampleRate: 48_000, fftSize: 2048)
    }
    let dt = 1.0 / 30.0

    suite("spectrum bands are log-spaced") {
        var low = make()
        let lo = low.push(magnitudes: spectrum(bin: 4, value: 1), dt: dt) // ~94 Hz
        let loIdx = lo.indices.max { lo[$0] < lo[$1] }!
        expect(lo.count == 24 && loIdx < 6, "100 Hz lit band \(loIdx)")
        var high = make()
        let hi = high.push(magnitudes: spectrum(bin: 213, value: 1), dt: dt) // ~4991 Hz
        let hiIdx = hi.indices.max { hi[$0] < hi[$1] }!
        expect(hiIdx >= 18, "5 kHz lit band \(hiIdx)")
    }

    suite("spectrum attack and release") {
        var s = make()
        let up = s.push(magnitudes: spectrum(bin: 40, value: 1), dt: dt)
        expect(up.max()! >= 0.6, "attack \(up.max()!)")
        let zeros = [Float](repeating: 0, count: 1024)
        var out = up
        for _ in 0..<5 { out = s.push(magnitudes: zeros, dt: dt) }
        expect(out.max()! <= 0.4, "after 0.15 s \(out.max()!)")
        for _ in 0..<13 { out = s.push(magnitudes: zeros, dt: dt) }
        expect(out.max()! <= 0.05, "after 0.6 s \(out.max()!)")
    }

    suite("spectrum normalises quiet signals") {
        var s = make()
        var out: [Float] = []
        for _ in 0..<90 { out = s.push(magnitudes: spectrum(bin: 40, value: 0.01), dt: dt) }
        expect(out.max()! >= 0.5, "quiet settled at \(out.max()!)")
        expect(out.max()! <= 1, "clamped")
    }

    suite("spectrum silence detection") {
        var s = make()
        let zeros = [Float](repeating: 0, count: 1024)
        expect(!s.isSilent, "not silent initially")
        for _ in 0..<14 { _ = s.push(magnitudes: zeros, dt: dt) } // 0.467 s
        expect(!s.isSilent, "not yet silent at 0.47 s")
        _ = s.push(magnitudes: zeros, dt: dt) // 0.5 s
        expect(s.isSilent, "silent after 0.5 s")
        _ = s.push(magnitudes: spectrum(bin: 40, value: 0.5), dt: dt)
        expect(!s.isSilent, "audio clears silence")
    }

    suite("spectrum procedural fallback") {
        let a = SpectrumShaper.procedural(bands: 24, time: 0)
        let b = SpectrumShaper.procedural(bands: 24, time: 0.2)
        expectEqual(a.count, 24)
        expect(a.allSatisfy { $0 >= 0.15 && $0 <= 1 } && b.allSatisfy { $0 >= 0.15 && $0 <= 1 }, "range")
        expect(a != b, "moves over time")
    }
}
