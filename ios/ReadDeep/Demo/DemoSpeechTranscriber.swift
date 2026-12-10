import Foundation

/// Screenshot-only `SpeechTranscribing`: types a fixed transcript character by
/// character and never touches the microphone or the speech authorisation.
///
/// It drives the *same* `VoiceCaptureMachine` as the real recogniser, so the
/// two screenshots show the shipping state machine, not a mock view.
final class DemoSpeechTranscriber: SpeechTranscribing, @unchecked Sendable {
    /// `false` stops at partial results so the recording bar can be captured;
    /// `true` sends a final result and the review sheet opens by itself.
    private let completes: Bool
    private let script: String
    private let lock = NSLock()
    private var task: Task<Void, Never>?
    private var continuation: AsyncThrowingStream<VoiceTranscript, Error>.Continuation?

    init(
        completes: Bool,
        script: String = "差序格局。他把中国人的关系讲成水波纹，一圈圈推出去，越推越薄。"
    ) {
        self.completes = completes
        self.script = script
    }

    func availability() async -> VoiceAvailability {
        .available(onDevice: true)
    }

    /// No system prompt: the demo route must never request the microphone.
    func requestPermission() async -> Bool {
        true
    }

    func start(onDevicePreferred: Bool) async -> AsyncThrowingStream<VoiceTranscript, Error> {
        finish()

        let (stream, continuation) = AsyncThrowingStream<VoiceTranscript, Error>.makeStream()
        lock.withLock { self.continuation = continuation }

        let completes = self.completes
        let characters = Array(script)
        let work = Task { [weak self] in
            var shown = ""
            var index = 0
            while index < characters.count {
                if Task.isCancelled { return }
                shown.append(characters[index])
                index += 1
                continuation.yield(VoiceTranscript(
                    text: shown,
                    isFinal: false,
                    usedOnDevice: onDevicePreferred
                ))
                try? await Task.sleep(for: .milliseconds(90))
            }
            guard !Task.isCancelled else { return }
            if completes {
                continuation.yield(VoiceTranscript(
                    text: shown,
                    isFinal: true,
                    usedOnDevice: onDevicePreferred
                ))
            }
            self?.finish()
        }
        lock.withLock { task = work }
        return stream
    }

    func stop() async {
        finish()
    }

    func cancel() async {
        finish()
    }

    private func finish() {
        let (work, continuation) = lock.withLock {
            () -> (Task<Void, Never>?, AsyncThrowingStream<VoiceTranscript, Error>.Continuation?) in
            let work = task
            let continuation = self.continuation
            task = nil
            self.continuation = nil
            return (work, continuation)
        }
        work?.cancel()
        continuation?.finish()
    }
}
