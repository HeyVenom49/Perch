import Foundation

/// Synthesised ambient sounds (no audio files). Deterministic for a given seed.
public struct NoiseGenerator: Sendable {
    public enum Sound: String, CaseIterable, Codable, Sendable {
        case brown, pink, rain, ocean
        public var label: String { rawValue.capitalized }
    }

    public let sound: Sound
    let sampleRate: Double
    private var rng: UInt64

    // pink (Paul Kellet) state
    private var b0 = 0.0, b1 = 0.0, b2 = 0.0, b3 = 0.0, b4 = 0.0, b5 = 0.0, b6 = 0.0
    // brown state
    private var brownState = 0.0
    // rain state
    private var hpPrevIn = 0.0, hpPrevOut = 0.0, dropEnv = 0.0, dropDecay = 0.0, dropTone = 0.0, dropPhase = 0.0
    // ocean state
    private var t = 0.0, swellPeriod = 9.0, swellPhase = 0.0

    public init(sound: Sound, sampleRate: Double, seed: UInt64 = .random(in: 1...UInt64.max)) {
        self.sound = sound
        self.sampleRate = sampleRate
        self.rng = seed == 0 ? 0x9E3779B97F4A7C15 : seed
    }

    public mutating func fill(_ out: UnsafeMutableBufferPointer<Float>) {
        for i in out.indices {
            let v: Double
            switch sound {
            case .pink: v = pink() * 0.9
            case .brown: v = brown() * 0.95
            case .rain: v = rain()
            case .ocean: v = ocean()
            }
            out[i] = Float(max(-1, min(1, v)))
        }
    }

    // MARK: Sources

    /// xorshift64* → uniform in [-1, 1).
    private mutating func white() -> Double {
        rng ^= rng >> 12; rng ^= rng << 25; rng ^= rng >> 27
        let x = rng &* 2685821657736338717
        return Double(x >> 11) / Double(1 << 53) * 2 - 1
    }

    private mutating func uniform01() -> Double { (white() + 1) / 2 }

    private mutating func pink() -> Double {
        let w = white()
        b0 = 0.99886 * b0 + w * 0.0555179
        b1 = 0.99332 * b1 + w * 0.0750759
        b2 = 0.96900 * b2 + w * 0.1538520
        b3 = 0.86650 * b3 + w * 0.3104856
        b4 = 0.55000 * b4 + w * 0.5329522
        b5 = -0.7616 * b5 - w * 0.0168980
        let p = b0 + b1 + b2 + b3 + b4 + b5 + b6 + w * 0.5362
        b6 = w * 0.115926
        return p * 0.11
    }

    private mutating func brown() -> Double {
        brownState = (brownState + 0.02 * white()) / 1.02
        return brownState * 3.5
    }

    private mutating func rain() -> Double {
        // Bed: pink noise through a one-pole high-pass (~400 Hz).
        let x = pink()
        let rc = 1 / (2 * Double.pi * 400), dt = 1 / sampleRate
        let a = rc / (rc + dt)
        let hp = a * (hpPrevOut + x - hpPrevIn)
        hpPrevIn = x; hpPrevOut = hp
        // Droplets: Poisson (~25/s), short decaying tone bursts.
        if uniform01() < 25 / sampleRate {
            dropEnv = 0.25 + 0.35 * uniform01()
            let decaySeconds = 0.005 + 0.010 * uniform01()
            dropDecay = exp(-1 / (decaySeconds * sampleRate))
            dropTone = 1800 + 2600 * uniform01()
        }
        dropPhase += 2 * Double.pi * dropTone / sampleRate
        let drop = dropEnv * sin(dropPhase)
        dropEnv *= dropDecay
        return hp * 1.6 + drop
    }

    private mutating func ocean() -> Double {
        t += 1 / sampleRate
        swellPhase += 2 * Double.pi / (swellPeriod * sampleRate)
        if swellPhase > 2 * Double.pi {
            swellPhase -= 2 * Double.pi
            swellPeriod = 9 * (0.8 + 0.4 * uniform01())   // ±20% drift per wave
        }
        let swell = 0.55 + 0.45 * sin(swellPhase)
        return brown() * swell * 1.1
    }
}
