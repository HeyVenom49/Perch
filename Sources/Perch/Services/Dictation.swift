import AVFoundation
import Speech

/// On-device dictation for adding tasks. Audio never leaves the Mac.
@MainActor @Observable final class Dictation {
    private(set) var isListening = false
    private(set) var error: String?

    @ObservationIgnored private var engine: AVAudioEngine?
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?
    @ObservationIgnored private var silenceWork: DispatchWorkItem?
    @ObservationIgnored private var starting = false
    @ObservationIgnored private var cancelledWhileStarting = false

    static let silenceTimeout: TimeInterval = 2

    func toggle(onText: @escaping @MainActor (String) -> Void) {
        if isListening || starting { stop() } else { Task { await start(onText: onText) } }
    }

    func start(onText: @escaping @MainActor (String) -> Void) async {
        guard !starting, !isListening else { return }
        starting = true
        cancelledWhileStarting = false
        defer { starting = false }
        error = nil
        guard await Self.speechAuthorized() else {
            error = "Speech recognition is off for Perch (System Settings › Privacy & Security › Speech Recognition)."
            return
        }
        guard await AVCaptureDevice.requestAccess(for: .audio) else {
            error = "Microphone access is off for Perch (System Settings › Privacy & Security › Microphone)."
            return
        }
        // Clicked again or the panel closed while macOS was asking for permission: don't open the mic.
        guard !cancelledWhileStarting else { return }
        guard let recognizer = SFSpeechRecognizer(), recognizer.isAvailable, recognizer.supportsOnDeviceRecognition else {
            error = "On-device dictation isn't available for your language."
            return
        }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let box = UncheckedRequest(request: request)
        input.installTap(onBus: 0, bufferSize: 1024, format: input.outputFormat(forBus: 0)) { @Sendable buffer, _ in
            box.request.append(buffer)   // audio thread
        }
        do { try engine.start() } catch {
            input.removeTap(onBus: 0)
            self.error = "Couldn't start the microphone."
            return
        }
        self.engine = engine
        self.request = request
        isListening = true
        armSilenceTimer()
        task = recognizer.recognitionTask(with: request) { @Sendable [weak self] result, err in
            let text = result?.bestTranscription.formattedString
            let done = (result?.isFinal ?? false) || err != nil
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, self.isListening else { return }
                    if let text, !text.isEmpty { onText(text); self.armSilenceTimer() }
                    if done { self.stop() }
                }
            }
        }
    }

    /// Stops listening and releases the microphone.
    func stop() {
        if starting { cancelledWhileStarting = true }
        silenceWork?.cancel()
        guard isListening else { return }
        isListening = false
        engine?.stop()
        engine?.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.finish()
        engine = nil
        request = nil
        task = nil
    }

    private func armSilenceTimer() {
        silenceWork?.cancel()
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.stop() } }
        silenceWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.silenceTimeout, execute: work)
    }

    private static func speechAuthorized() async -> Bool {
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized: return true
        case .notDetermined:
            return await withCheckedContinuation { c in
                // @Sendable: Speech calls this on a background queue.
                SFSpeechRecognizer.requestAuthorization { @Sendable status in c.resume(returning: status == .authorized) }
            }
        default: return false
        }
    }
}

private struct UncheckedRequest: @unchecked Sendable { let request: SFSpeechAudioBufferRecognitionRequest }
