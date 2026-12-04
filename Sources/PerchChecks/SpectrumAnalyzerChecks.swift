import Foundation
import PerchCore

@MainActor func runSpectrumAnalyzerChecks() {
    let size = 1024
    let rate: Float = 48_000

    suite("analyzer finds a 1 kHz sine in bin 21") {
        var a = SpectrumAnalyzer(fftSize: size)
        // Stereo interleaved, both channels the same full-scale sine.
        var samples = [Float](repeating: 0, count: size * 2)
        for i in 0..<size {
            let v = sin(2 * Float.pi * 1000 * Float(i) / rate)
            samples[2 * i] = v
            samples[2 * i + 1] = v
        }
        let half = samples.withUnsafeBufferPointer { buf in
            a.magnitudes(interleaved: UnsafeBufferPointer(rebasing: buf[0..<size]), channels: 2)
        }
        expect(half == nil, "no frame from half a frame")
        let mags = samples.withUnsafeBufferPointer { buf in
            a.magnitudes(interleaved: UnsafeBufferPointer(rebasing: buf[size...]), channels: 2)
        }
        guard let mags else { expect(false, "full frame returned nil"); return }
        expectEqual(mags.count, size / 2, "bin count")
        let peak = mags.indices.max { mags[$0] < mags[$1] }!
        expect(abs(peak - 21) <= 1, "peak bin \(peak)")
        expect(mags[peak] > 0.5 && mags[peak] < 1.5, "full-scale sine ~1, got \(mags[peak])")
    }

    suite("analyzer silence is silent") {
        var a = SpectrumAnalyzer(fftSize: size)
        let zeros = [Float](repeating: 0, count: size)
        let mags = zeros.withUnsafeBufferPointer { a.magnitudes(interleaved: $0, channels: 1) }
        guard let mags else { expect(false, "full frame returned nil"); return }
        expect(mags.allSatisfy { $0 < 1e-6 }, "silence max \(mags.max() ?? -1)")
    }

    suite("analyzer mono samples entry point") {
        var a = SpectrumAnalyzer(fftSize: size)
        let mono = (0..<size).map { sin(2 * Float.pi * 1000 * Float($0) / rate) }
        let mags = a.magnitudes(mono: mono)
        expect(mags != nil, "mono full frame")
        if let mags { expect(abs((mags.indices.max { mags[$0] < mags[$1] }!) - 21) <= 1, "mono peak") }
    }
}
