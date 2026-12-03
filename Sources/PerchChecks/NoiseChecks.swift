import Foundation
import PerchCore

func render(_ sound: NoiseGenerator.Sound, seed: UInt64, seconds: Double) -> [Float] {
    var g = NoiseGenerator(sound: sound, sampleRate: 48_000, seed: seed)
    var out: [Float] = []
    var chunk = [Float](repeating: 0, count: 512)
    while Double(out.count) < seconds * 48_000 {
        chunk.withUnsafeMutableBufferPointer { g.fill($0) }
        out += chunk
    }
    return out
}

@MainActor func runNoiseChecks() {
    for sound in NoiseGenerator.Sound.allCases {
        suite("noise \(sound.rawValue)") {
            let s = render(sound, seed: 42, seconds: 5)
            expect(s.allSatisfy { $0.isFinite && $0 >= -1 && $0 <= 1 }, "bounded, finite")
            let rms = sqrt(s.reduce(0) { $0 + Double($1 * $1) } / Double(s.count))
            expect(rms > 0.03 && rms < 0.35, "rms \(rms) in range")
            let again = render(sound, seed: 42, seconds: 0.03)
            expectEqual(Array(s.prefix(1024)), Array(again.prefix(1024)), "deterministic")
            let other = render(sound, seed: 43, seconds: 0.03)
            expect(Array(s.prefix(1024)) != Array(other.prefix(1024)), "seed matters")
        }
    }
}
