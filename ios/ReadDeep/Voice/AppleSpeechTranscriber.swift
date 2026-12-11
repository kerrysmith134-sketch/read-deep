import AVFoundation
import Foundation
import Speech

/// `SpeechTranscribing` on Apple Speech: zh-CN, on-device first.
///
/// Two hard rules from SPEC-v0.4 §4 carry the privacy promise and are enforced
/// here, not in the UI: audio is never written to disk, and a transcript is
/// never printed or logged.
///
/// A `final class` with a lock (rather than an actor) because the audio tap
/// callback runs on a real-time thread and must only touch the local `request`
/// it captured; everything else is short, lock-guarded state.
final class AppleSpeechTranscriber: SpeechTranscribing, @unchecked Sendable {
    private static let locale = Locale(identifier: "zh-CN")

    /// `AVAudioSession` configuration blocks on the audio system; iOS logs
    /// "This method can lead to UI unresponsiveness if called on the main
    /// thread" when it runs on main. One serial queue keeps activate and
    /// deactivate in call order (a detached task would let a stale deactivation
    /// land after the next activation) while staying off the main thread.
    private static let sessionQueue = DispatchQueue(
        label: "com.readdeep.speech.audio-session",
        qos: .userInitiated
    )

    private let engine = AVAudioEngine()
    private let lock = NSLock()

    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var continuation: AsyncThrowingStream<VoiceTranscript, Error>.Continuation?
    private var usesOnDevice = false
    private var isTapped = false

    init() {}

    // MARK: Availability

    /// Never prompts. The UI asks for permission only when the reader taps the
    /// microphone, so launching the app is silent.
    func availability() async -> VoiceAvailability {
        guard SFSpeechRecognizer.authorizationStatus() == .authorized else {
            return .permissionDenied
        }
        guard AVAudioApplication.shared.recordPermission == .granted else {
            return .permissionDenied
        }
        guard let recognizer = SFSpeechRecognizer(locale: Self.locale) else {
            return .unsupported("这台设备暂时不能识别中文")
        }
        return .available(onDevice: recognizer.supportsOnDeviceRecognition)
    }

    func requestPermission() async -> Bool {
        guard await Self.requestSpeechAuthorization() else { return false }
        return await Self.requestMicrophonePermission()
    }

    private static func requestSpeechAuthorization() async -> Bool {
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized:
            return true
        case .denied, .restricted:
            return false
        case .notDetermined:
            return await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { status in
                    continuation.resume(returning: status == .authorized)
                }
            }
        @unknown default:
            return false
        }
    }

    private static func requestMicrophonePermission() async -> Bool {
        switch AVAudioApplication.shared.recordPermission {
        case .granted:
            return true
        case .denied:
            return false
        case .undetermined:
            return await withCheckedContinuation { continuation in
                AVAudioApplication.requestRecordPermission { granted in
                    continuation.resume(returning: granted)
                }
            }
        @unknown default:
            return false
        }
    }

    // MARK: Capture

    func start(onDevicePreferred: Bool) async -> AsyncThrowingStream<VoiceTranscript, Error> {
        finish(throwing: nil)

        let (stream, continuation) = AsyncThrowingStream<VoiceTranscript, Error>.makeStream()
        lock.withLock { self.continuation = continuation }

        guard let recognizer = SFSpeechRecognizer(locale: Self.locale) else {
            finish(throwing: .unsupportedDevice("这台设备暂时不能识别中文"))
            return stream
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        let onDevice = onDevicePreferred && recognizer.supportsOnDeviceRecognition
        // Only ask for the offline model when it is actually installed;
        // otherwise the request fails with "model missing" instead of falling
        // back to the online path the reader consented to.
        request.requiresOnDeviceRecognition = onDevice

        do {
            try await Self.activateRecordSession()
        } catch {
            finish(throwing: .recognitionFailed("麦克风没能打开，可以继续打字"))
            return stream
        }

        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        // The simulator (and a device with a busy input) reports 0 Hz; starting
        // the engine then raises an ObjC exception, so refuse cleanly instead.
        guard format.sampleRate > 0, format.channelCount > 0 else {
            deactivateSession()
            finish(throwing: .unsupportedDevice("这台设备上录音不可用"))
            return stream
        }

        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }

        lock.withLock {
            self.request = request
            self.usesOnDevice = onDevice
            self.isTapped = true
        }

        engine.prepare()
        do {
            try engine.start()
        } catch {
            finish(throwing: .recognitionFailed("麦克风没能启动，可以继续打字"))
            return stream
        }

        let task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            self?.consume(result: result, error: error)
        }
        lock.withLock { recognitionTask = task }
        return stream
    }

    /// Ends the request without cancelling the task, so the recogniser may still
    /// deliver its final result; the stream itself is closed here because the
    /// UI already has everything it needs after `endAudio`.
    func stop() async {
        finish(throwing: nil)
    }

    func cancel() async {
        let task = lock.withLock { () -> SFSpeechRecognitionTask? in
            let task = recognitionTask
            recognitionTask = nil
            return task
        }
        task?.cancel()
        finish(throwing: nil)
    }

    // MARK: Result handling

    private func consume(result: SFSpeechRecognitionResult?, error: Error?) {
        if let error {
            let mapped = Self.voiceError(from: error)
            if mapped == .cancelled {
                finish(throwing: nil)
            } else {
                finish(throwing: mapped)
            }
            return
        }
        guard let result else { return }
        let onDevice = lock.withLock { usesOnDevice }
        emit(VoiceTranscript(
            text: result.bestTranscription.formattedString,
            isFinal: result.isFinal,
            usedOnDevice: onDevice
        ))
        if result.isFinal {
            finish(throwing: nil)
        }
    }

    private func emit(_ transcript: VoiceTranscript) {
        let continuation = lock.withLock { self.continuation }
        continuation?.yield(transcript)
    }

    private func finish(throwing error: VoiceError?) {
        let continuation = lock.withLock { () -> AsyncThrowingStream<VoiceTranscript, Error>.Continuation? in
            let continuation = self.continuation
            self.continuation = nil
            return continuation
        }
        teardownAudio()
        if let error {
            continuation?.finish(throwing: error)
        } else {
            continuation?.finish()
        }
    }

    /// Idempotent: a second call finds no tap, no running engine, no request.
    private func teardownAudio() {
        let (tapped, request) = lock.withLock {
            () -> (Bool, SFSpeechAudioBufferRecognitionRequest?) in
            let tapped = isTapped
            let request = self.request
            isTapped = false
            self.request = nil
            recognitionTask = nil
            return (tapped, request)
        }
        if tapped {
            engine.inputNode.removeTap(onBus: 0)
        }
        if engine.isRunning {
            engine.stop()
        }
        request?.endAudio()
        deactivateSession()
    }

    /// Runs on `sessionQueue`, never on main. The thrown error is mapped to the
    /// same reader-facing message by the caller.
    private static func activateRecordSession() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            sessionQueue.async {
                do {
                    let session = AVAudioSession.sharedInstance()
                    try session.setCategory(.record, mode: .measurement, options: [.duckOthers])
                    try session.setActive(true, options: .notifyOthersOnDeactivation)
                    continuation.resume(returning: ())
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    /// Fire-and-forget on `sessionQueue`: teardown is synchronous and never
    /// awaits, but ordering with the next activation is still guaranteed.
    private func deactivateSession() {
        Self.sessionQueue.async {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    // MARK: Errors

    /// Apple reports these in `kAFAssistantErrorDomain`; the messages stay
    /// reader-facing and never contain the transcript.
    private static func voiceError(from error: Error) -> VoiceError {
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain, nsError.code == NSURLErrorCancelled {
            return .cancelled
        }
        switch nsError.code {
        case 1101:
            // No on-device model for this locale.
            return .onDeviceModelMissing
        case 1110, 1117:
            return .recognitionFailed("识别被中断了，再试一次")
        case 203, 216:
            return .recognitionFailed("这次没听清，再说一遍，或者直接打字")
        default:
            return .recognitionFailed("识别没成功，可以继续打字")
        }
    }
}
