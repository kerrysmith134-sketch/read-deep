import Foundation

// =============================================================================
// Voice capture surface — FROZEN for v0.4.
//
// The recogniser is injected (real: Apple Speech in the app target, fake: tests
// and the -screen voice demo). The state machine is pure so every rule —
// permission denied, missing on-device model, 60 s cap, confirm-before-send —
// is testable without a microphone.
// =============================================================================

public enum VoiceAvailability: Sendable, Equatable {
    /// Recognition is possible. `onDevice` means the offline model is installed.
    case available(onDevice: Bool)
    case permissionDenied
    case unsupported(String)
}

public struct VoiceTranscript: Sendable, Equatable {
    public var text: String
    public var isFinal: Bool
    public var usedOnDevice: Bool

    public init(text: String, isFinal: Bool, usedOnDevice: Bool) {
        self.text = text
        self.isFinal = isFinal
        self.usedOnDevice = usedOnDevice
    }
}

public enum VoiceError: Error, Equatable, Sendable {
    case permissionDenied
    case unsupportedDevice(String)
    case onDeviceModelMissing
    case recognitionFailed(String)
    case tooLong(seconds: TimeInterval)
    case cancelled
}

/// Implemented by the app with `SFSpeechRecognizer` + `AVAudioEngine`; faked in
/// tests and in the screenshot demo. Audio is never persisted.
public protocol SpeechTranscribing: Sendable {
    func availability() async -> VoiceAvailability
    func requestPermission() async -> Bool
    func start(onDevicePreferred: Bool) async -> AsyncThrowingStream<VoiceTranscript, Error>
    func stop() async
    func cancel() async
}

public struct VoicePolicy: Sendable, Equatable {
    /// Hard cap from PRD v0.5.3: recordings are ≤60 s.
    public var maxDuration: TimeInterval
    /// Characters accepted after transcription before forcing a review.
    public var maxCharacters: Int
    /// Prefer the on-device model when it is installed.
    public var preferOnDevice: Bool

    public init(
        maxDuration: TimeInterval = 60,
        maxCharacters: Int = 5_000,
        preferOnDevice: Bool = true
    ) {
        self.maxDuration = maxDuration
        self.maxCharacters = maxCharacters
        self.preferOnDevice = preferOnDevice
    }

    public static let `default` = VoicePolicy()
}

public enum VoiceCapturePhase: Sendable, Equatable {
    case idle
    case requestingPermission
    /// On-device model missing: the user must allow online recognition.
    case awaitingOnlineConsent
    case listening
    /// Full text is shown for editing; nothing is sent until the user confirms.
    case reviewing
    case failed(VoiceError)
}

public struct VoiceCaptureState: Sendable, Equatable {
    public var phase: VoiceCapturePhase
    public var text: String
    public var elapsed: TimeInterval
    public var usedOnDevice: Bool

    public init(
        phase: VoiceCapturePhase = .idle,
        text: String = "",
        elapsed: TimeInterval = 0,
        usedOnDevice: Bool = false
    ) {
        self.phase = phase
        self.text = text
        self.elapsed = elapsed
        self.usedOnDevice = usedOnDevice
    }

    public static let idle = VoiceCaptureState()
}

public enum VoiceCaptureAction: Sendable, Equatable {
    case start
    case permission(granted: Bool)
    case availability(VoiceAvailability)
    case allowOnline
    case transcript(VoiceTranscript)
    case tick(TimeInterval)
    case stop
    case cancel
    case retry
}

public enum VoiceCaptureEffect: Sendable, Equatable {
    case none
    case requestPermission
    case beginListening(preferOnDevice: Bool)
    case stopListening
    case requestOnlineConsent
    case presentForReview(String)
    case fail(VoiceError)
    /// A single sentence the UI may show (e.g. "已改用在线识别").
    case announce(String)
}

/// Pure reducer. Behaviour is specified in SPEC-v0.4.md §3.
public struct VoiceCaptureMachine: Sendable {
    public private(set) var state: VoiceCaptureState
    public let policy: VoicePolicy

    public init(policy: VoicePolicy = .default) {
        self.policy = policy
        self.state = .idle
    }

    public mutating func handle(_ action: VoiceCaptureAction) -> [VoiceCaptureEffect] {
        switch action {
        case .start:
            switch state.phase {
            case .idle, .failed:
                state = VoiceCaptureState(phase: .requestingPermission)
                return [.requestPermission]
            default:
                return [.none]
            }

        case .retry:
            guard case .failed = state.phase else { return [.none] }
            state = VoiceCaptureState(phase: .requestingPermission)
            return [.requestPermission]

        case .permission(let granted):
            guard state.phase == .requestingPermission else { return [.none] }
            guard !granted else { return [.none] } // wait for `.availability`
            state.phase = .failed(.permissionDenied)
            return [.fail(.permissionDenied)]

        case .availability(let availability):
            guard state.phase == .requestingPermission else { return [.none] }
            switch availability {
            case .available(let onDevice):
                if onDevice {
                    state.phase = .listening
                    state.usedOnDevice = true
                    return [.beginListening(preferOnDevice: true)]
                }
                if policy.preferOnDevice {
                    state.phase = .awaitingOnlineConsent
                    return [.requestOnlineConsent]
                }
                state.phase = .listening
                state.usedOnDevice = false
                return [.beginListening(preferOnDevice: false)]

            case .permissionDenied:
                state.phase = .failed(.permissionDenied)
                return [.fail(.permissionDenied)]

            case .unsupported(let message):
                state.phase = .failed(.unsupportedDevice(message))
                return [.fail(.unsupportedDevice(message))]
            }

        case .allowOnline:
            guard state.phase == .awaitingOnlineConsent else { return [.none] }
            state.phase = .listening
            state.usedOnDevice = false
            return [.beginListening(preferOnDevice: false), .announce("已改用在线识别")]

        case .transcript(let transcript):
            guard state.phase == .listening else { return [.none] }
            let trimmed = transcript.text.trimmingCharacters(in: .whitespacesAndNewlines)
            let limit = max(0, policy.maxCharacters) // `prefix` traps on a negative length
            if trimmed.count > limit {
                // Truncation outranks the final verdict: cut, then review.
                let truncated = String(trimmed.prefix(limit))
                state.text = truncated
                state.phase = .reviewing
                return [.stopListening, .presentForReview(truncated)]
            }
            state.text = trimmed
            guard transcript.isFinal else { return [.none] }
            guard !trimmed.isEmpty else {
                state.phase = .failed(.recognitionFailed("没有识别到内容"))
                return [.stopListening, .fail(.recognitionFailed("没有识别到内容"))]
            }
            state.phase = .reviewing
            return [.stopListening, .presentForReview(trimmed)]

        case .tick(let delta):
            guard state.phase == .listening else { return [.none] }
            state.elapsed += delta
            guard state.elapsed >= policy.maxDuration else { return [.none] }
            guard !state.text.isEmpty else {
                let error = VoiceError.tooLong(seconds: policy.maxDuration)
                state.phase = .failed(error)
                return [.stopListening, .fail(error)]
            }
            state.phase = .reviewing
            return [.stopListening, .presentForReview(state.text)]

        case .stop:
            guard state.phase == .listening else { return [.none] }
            guard !state.text.isEmpty else {
                state = .idle
                return [.stopListening]
            }
            state.phase = .reviewing
            return [.stopListening, .presentForReview(state.text)]

        case .cancel:
            guard state.phase != .idle else { return [.none] }
            let wasListening = state.phase == .listening || state.phase == .awaitingOnlineConsent
            state = .idle
            if wasListening {
                return [.stopListening]
            }
            return [.none]
        }
    }
}
