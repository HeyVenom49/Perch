import AVFoundation
import PerchCore

/// Holds generator state for the real-time audio thread.
private final class NoiseRenderer: @unchecked Sendable {
    var generator: NoiseGenerator
    init(_ g: NoiseGenerator) { generator = g }
}

/// Plays a synthesised ambient sound with short fades to avoid clicks.
@MainActor final class NoisePlayer {
    private var engine: AVAudioEngine?
    private var fadeTimer: Timer?
    private(set) var current: NoiseGenerator.Sound?
    private var targetVolume: Float = 0.5
    private var restarts: [Date] = []

    func play(_ sound: NoiseGenerator.Sound, volume: Float) {
        targetVolume = volume
        if current == sound, engine?.isRunning == true { fade(to: volume, then: nil); return }
        teardown()
        let rate = 48_000.0
        let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)!
        let renderer = NoiseRenderer(NoiseGenerator(sound: sound, sampleRate: rate))
        let source = AVAudioSourceNode(format: format) { @Sendable _, _, frameCount, abl in  // runs on the real-time audio thread, never the main actor
            let buffers = UnsafeMutableAudioBufferListPointer(abl)
            guard let first = buffers.first, let data = first.mData else { return noErr }
            let out = UnsafeMutableBufferPointer(start: data.assumingMemoryBound(to: Float.self), count: Int(frameCount))
            renderer.generator.fill(out)
            for b in buffers.dropFirst() {
                b.mData?.copyMemory(from: data, byteCount: Int(frameCount) * MemoryLayout<Float>.size)
            }
            return noErr
        }
        let engine = AVAudioEngine()
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 0
        do { try engine.start() } catch { NSLog("Perch: audio start failed: \(error)"); return }
        self.engine = engine
        current = sound
        fade(to: volume, then: nil)
    }

    func setVolume(_ v: Float) {
        targetVolume = v
        // While fading out to stop, don't cancel the fade (that would leave noise playing while paused).
        guard fadeDone == nil, engine?.isRunning == true else { return }
        fadeTimer?.invalidate()
        fadeTimer = nil
        engine?.mainMixerNode.outputVolume = v
    }

    init() {
        // Output device changed (headphones, AirPods): AVAudioEngine stops; restart the current sound.
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil,
                                               queue: .main) { [weak self] note in
            let source = (note.object as AnyObject?).map(ObjectIdentifier.init)
            MainActor.assumeIsolated {
                guard let self, let engine = self.engine, source == ObjectIdentifier(engine),
                      let sound = self.current, self.fadeDone == nil else { return }
                // At most 3 restarts per 10 s, so a flapping device can't loop us.
                let now = Date()
                self.restarts = self.restarts.filter { now.timeIntervalSince($0) < 10 } + [now]
                guard self.restarts.count <= 3 else { return }
                let volume = self.targetVolume
                self.teardown()
                self.play(sound, volume: volume)
            }
        }
    }

    func stop() {
        guard engine != nil else { return }
        fade(to: 0) { [weak self] in self?.teardown() }
    }

    private func teardown() {
        fadeTimer?.invalidate()
        engine?.stop()
        engine = nil
        current = nil
    }

    /// ~300 ms linear fade.
    private var fadeFrom: Float = 0, fadeTarget: Float = 0, fadeStep = 0
    private var fadeDone: (@MainActor () -> Void)?
    private static let fadeSteps = 15

    private func fade(to target: Float, then done: (@MainActor () -> Void)?) {
        fadeTimer?.invalidate()
        guard let mixer = engine?.mainMixerNode else { done?(); return }
        fadeFrom = mixer.outputVolume
        fadeTarget = target
        fadeStep = 0
        fadeDone = done
        let t = Timer(timeInterval: 0.02, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.advanceFade() }
        }
        RunLoop.main.add(t, forMode: .common)   // keep fading while a menu is open
        fadeTimer = t
    }

    private func advanceFade() {
        guard let mixer = engine?.mainMixerNode else { fadeTimer?.invalidate(); fadeTimer = nil; return }
        fadeStep += 1
        mixer.outputVolume = fadeFrom + (fadeTarget - fadeFrom) * Float(fadeStep) / Float(Self.fadeSteps)
        if fadeStep >= Self.fadeSteps {
            fadeTimer?.invalidate(); fadeTimer = nil
            let done = fadeDone; fadeDone = nil
            done?()
        }
    }
}
