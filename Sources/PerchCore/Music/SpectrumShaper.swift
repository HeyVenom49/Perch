import Foundation

/// Turns raw FFT magnitudes into smoothed, normalised 0...1 bar heights.
/// Pure maths: the audio tap feeds `push` roughly 30 times a second.
public struct SpectrumShaper: Sendable {
    static let attack = 0.03
    static let release = 0.15
    static let peakDecay = 3.0
    static let minPeak: Float = 0.02
    static let silenceThreshold: Float = 1e-4
    static let silenceDuration = 0.5

    public let bands: Int
    /// For each band, the FFT bin indices whose frequency falls inside it.
    private let bandBins: [[Int]]
    private var smoothed: [Float]
    private var peak: Float = 0
    private var silentFor = 0.0

    public init(bands: Int, sampleRate: Double, fftSize: Int,
                minHz: Double = 60, maxHz: Double = 12_000) {
        let n = max(bands, 1)
        self.bands = n
        self.smoothed = [Float](repeating: 0, count: n)
        let binCount = max(fftSize / 2, 1)
        let ratio = maxHz / minHz
        func edge(_ k: Int) -> Double { minHz * pow(ratio, Double(k) / Double(n)) }
        var map = [[Int]](repeating: [], count: n)
        for i in 0..<binCount {
            let f = Double(i) * sampleRate / Double(fftSize)
            guard f >= minHz, f <= maxHz else { continue }
            var b = Int(floor(log(f / minHz) / log(ratio) * Double(n)))
            b = min(max(b, 0), n - 1)
            map[b].append(i)
        }
        // Coarse resolution can leave low bands empty: borrow the nearest bin.
        for b in 0..<n where map[b].isEmpty {
            let centre = sqrt(edge(b) * edge(b + 1))
            let nearest = Int((centre * Double(fftSize) / sampleRate).rounded())
            map[b] = [min(max(nearest, 0), binCount - 1)]
        }
        self.bandBins = map
    }

    /// True when the last push had any raw band at or above 1e-4 (real sound, not a silent stream).
    public private(set) var audible = false

    /// True once every raw band has stayed below 1e-4 for 0.5 s.
    public var isSilent: Bool { silentFor >= Self.silenceDuration - 1e-9 }

    public mutating func push(magnitudes: [Float], dt: Double) -> [Float] {
        let dt = max(dt, 0)
        var raw = [Float](repeating: 0, count: bands)
        for b in 0..<bands {
            var m: Float = 0
            for i in bandBins[b] where i < magnitudes.count { m = max(m, magnitudes[i]) }
            raw[b] = m.isFinite ? m : 0
        }

        let loudest = raw.max() ?? 0
        audible = loudest >= Self.silenceThreshold
        silentFor = audible ? 0 : silentFor + dt

        let attackK = Float(1 - exp(-dt / Self.attack))
        let releaseK = Float(1 - exp(-dt / Self.release))
        for b in 0..<bands {
            let k = raw[b] > smoothed[b] ? attackK : releaseK
            smoothed[b] += (raw[b] - smoothed[b]) * k
        }

        peak = max(loudest, peak * Float(exp(-dt / Self.peakDecay)))
        let divisor = max(peak, Self.minPeak)
        return smoothed.map { min(max($0 / divisor, 0), 1) }
    }

    /// Fallback motion when live audio is unavailable; values 0.15...1.
    public static func procedural(bands: Int, time: Double) -> [Float] {
        (0..<max(bands, 0)).map { i in
            let p = Double(i)
            let a = sin(time * 2.1 + p * 0.9)
            let b = sin(time * 3.7 + p * 1.7 + 1.3)
            let v = 0.5 + 0.5 * (0.6 * a + 0.4 * b)
            return Float(0.15 + 0.85 * min(max(v, 0), 1))
        }
    }
}
