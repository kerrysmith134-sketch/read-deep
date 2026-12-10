import Foundation
import Observation

/// The app side of SPEC-v0.4 §3: turns `VoiceCaptureMachine`'s pure effects into
/// observable UI state, and feeds the machine the events it cannot produce by
/// itself (permission results, availability, transcripts, the 0.5 s tick).
///
/// This type has no reference to `AppContainer` and no way to send a turn. The
/// only path from speech to the coach is the review sheet's 「发送」, which the
/// session view routes through its own `send()`.
@MainActor
@Observable
final class VoiceCaptureModel {
    // Machine state mirrored for SwiftUI.
    private(set) var phase: VoiceCapturePhase = .idle
    private(set) var text = ""
    private(set) var elapsed: TimeInterval = 0
    private(set) var usedOnDevice = false

    /// The editable copy shown in the review sheet. Nothing sends it
    /// automatically.
    var reviewText = ""
    private(set) var isReviewPresented = false
    private(set) var isConsentPresented = false

    /// Reported once per failure / announcement; the view turns them into a
    /// toast and clears the hook.
    var onFailure: ((VoiceError) -> Void)?
    var onAnnounce: ((String) -> Void)?

    let policy: VoicePolicy

    private var machine: VoiceCaptureMachine
    private var transcriber: (any SpeechTranscribing)?
    private var streamTask: Task<Void, Never>?
    private var tickTask: Task<Void, Never>?

    init(policy: VoicePolicy = .default) {
        self.policy = policy
        self.machine = VoiceCaptureMachine(policy: policy)
    }

    /// Injected on appear: the real recogniser in the app, the demo one on the
    /// `-screen voice` routes.
    func attach(_ transcriber: any SpeechTranscribing) {
        self.transcriber = transcriber
    }

    var isCapturing: Bool {
        switch phase {
        case .requestingPermission, .awaitingOnlineConsent, .listening: true
        case .idle, .reviewing, .failed: false
        }
    }

    var isMicrophoneDenied: Bool {
        if case .failed(.permissionDenied) = phase { return true }
        return false
    }

    // MARK: Reader actions

    func start() async {
        guard !isCapturing, phase != .reviewing else { return }
        await handle(.start)
    }

    func stop() async {
        await handle(.stop)
    }

    func cancel() async {
        tickTask?.cancel()
        tickTask = nil
        isConsentPresented = false
        await handle(.cancel)
    }

    func allowOnline() async {
        isConsentPresented = false
        await handle(.allowOnline)
    }

    func denyOnline() async {
        await cancel()
    }

    /// The one and only way out of `.reviewing` with text the reader wants to
    /// send. Returns nil when the sheet is empty.
    func takeReviewText() async -> String? {
        let trimmed = reviewText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        isReviewPresented = false
        await handle(.cancel)
        return trimmed
    }

    func dismissReview() async {
        isReviewPresented = false
        await handle(.cancel)
    }

    // MARK: Machine plumbing

    private func handle(_ action: VoiceCaptureAction) async {
        let effects = machine.handle(action)
        sync()
        await run(effects)
    }

    private func sync() {
        let state = machine.state
        phase = state.phase
        text = state.text
        elapsed = state.elapsed
        usedOnDevice = state.usedOnDevice
    }

    private func run(_ effects: [VoiceCaptureEffect]) async {
        for effect in effects {
            switch effect {
            case .none:
                continue
            case .requestPermission:
                let granted = await transcriber?.requestPermission() ?? false
                guard granted else {
                    await handle(.permission(granted: false))
                    continue
                }
                await handle(.permission(granted: true))
                let availability = await transcriber?.availability() ?? .permissionDenied
                await handle(.availability(availability))
            case .beginListening(let preferOnDevice):
                await beginListening(preferOnDevice: preferOnDevice)
            case .stopListening:
                await stopListening()
            case .requestOnlineConsent:
                isConsentPresented = true
            case .presentForReview(let text):
                reviewText = text
                isReviewPresented = true
            case .fail(let error):
                onFailure?(error)
            case .announce(let message):
                onAnnounce?(message)
            }
        }
    }

    private func beginListening(preferOnDevice: Bool) async {
        guard let transcriber else { return }
        let stream = await transcriber.start(onDevicePreferred: preferOnDevice)
        startTicking()
        streamTask?.cancel()
        streamTask = Task { [weak self] in
            do {
                for try await transcript in stream {
                    guard let self, !Task.isCancelled else { return }
                    await self.handle(.transcript(transcript))
                }
            } catch {
                guard let self, !Task.isCancelled else { return }
                let failure = (error as? VoiceError) ?? .recognitionFailed("识别没成功，可以继续打字")
                // Keep whatever was already recognised: `.stop` moves to the
                // review sheet when there is text, and to `.idle` when there is
                // none. Never drop the reader's words silently.
                await self.handle(.stop)
                if failure != .cancelled {
                    self.onFailure?(failure)
                }
            }
        }
    }

    private func stopListening() async {
        tickTask?.cancel()
        tickTask = nil
        streamTask?.cancel()
        streamTask = nil
        await transcriber?.stop()
    }

    /// 0.5 s tick per SPEC §4. The machine only accumulates; the cadence is ours.
    private func startTicking() {
        tickTask?.cancel()
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                guard let self, self.phase == .listening else { return }
                await self.handle(.tick(0.5))
            }
        }
    }
}
