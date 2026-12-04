import Accelerate

/// Turns raw audio samples into FFT magnitudes for `SpectrumShaper`.
///
/// Samples are mixed to mono and gathered into `fftSize`-sample frames; each full frame is
/// Hann-windowed and run through a vDSP real FFT. The result is `fftSize / 2` linear magnitudes,
/// scaled so a full-scale sine reads about 1 in its bin. Until a full frame has arrived the
/// methods return nil; when one call completes several frames, the newest frame wins.
public struct SpectrumAnalyzer: Sendable {
    public let fftSize: Int
    private let setup: Setup
    private let window: [Float]
    private var frame: [Float]
    private var filled = 0

    public init(fftSize: Int = 1024) {
        let log2n = vDSP_Length(max(1, Int(log2(Double(max(fftSize, 2))).rounded(.down))))
        let n = 1 << Int(log2n)
        self.fftSize = n
        self.setup = Setup(log2n: log2n)
        self.window = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized,
                                  count: n, isHalfWindow: false)
        self.frame = [Float](repeating: 0, count: n)
    }

    /// Interleaved samples (`channels` per frame); channels are averaged to mono.
    public mutating func magnitudes(interleaved samples: UnsafeBufferPointer<Float>, channels: Int) -> [Float]? {
        let ch = max(channels, 1)
        var ready = false
        var i = 0
        while i + ch <= samples.count {
            var sum: Float = 0
            for c in 0..<ch { sum += samples[i + c] }
            if append(sum / Float(ch)) { ready = true }
            i += ch
        }
        return ready ? transform() : nil
    }

    /// Mono samples.
    public mutating func magnitudes(mono samples: [Float]) -> [Float]? {
        var ready = false
        for s in samples where append(s) { ready = true }
        return ready ? transform() : nil
    }

    /// Adds one sample; true when that completes a frame (the frame stays intact until the next append).
    private mutating func append(_ s: Float) -> Bool {
        if filled == fftSize { filled = 0 }
        frame[filled] = s
        filled += 1
        return filled == fftSize
    }

    private func transform() -> [Float] {
        let n = fftSize, half = n / 2
        var windowed = [Float](repeating: 0, count: n)
        vDSP.multiply(frame, window, result: &windowed)
        var real = [Float](repeating: 0, count: half)
        var imag = [Float](repeating: 0, count: half)
        var out = [Float](repeating: 0, count: half)
        real.withUnsafeMutableBufferPointer { rp in
            imag.withUnsafeMutableBufferPointer { ip in
                var split = DSPSplitComplex(realp: rp.baseAddress!, imagp: ip.baseAddress!)
                windowed.withUnsafeBytes { raw in
                    vDSP_ctoz(raw.bindMemory(to: DSPComplex.self).baseAddress!, 2, &split, 1, vDSP_Length(half))
                }
                vDSP_fft_zrip(setup.fft, &split, 1, setup.log2n, FFTDirection(kFFTDirection_Forward))
                // zrip is 2x the DFT, and a Hann window halves a sine's peak: |X| = A * n / 2.
                let scale = 2 / Float(n)
                for k in 1..<half {
                    out[k] = sqrt(rp[k] * rp[k] + ip[k] * ip[k]) * scale
                }
                out[0] = abs(rp[0]) / Float(n)   // DC (Nyquist, packed in imagp[0], is dropped)
            }
        }
        return out
    }

    /// Owns the vDSP setup; read-only after creation, so copies of the analyzer can share it.
    private final class Setup: @unchecked Sendable {
        let fft: FFTSetup
        let log2n: vDSP_Length
        init(log2n: vDSP_Length) {
            self.log2n = log2n
            self.fft = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2))!
        }
        deinit { vDSP_destroy_fftsetup(fft) }
    }
}
