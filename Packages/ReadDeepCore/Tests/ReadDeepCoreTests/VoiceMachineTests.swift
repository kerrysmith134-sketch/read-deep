import Foundation
import Testing
@testable import ReadDeepCore

// =============================================================================
// SPEC-v0.4.md §3 — VoiceCaptureMachine (pure voice-capture reducer).
//
// Every expectation below traces to one row of the §3 table or one of its three
// notes. The machine is constructed and driven only through its public API; no
// expectation is copied from the backend implementation. The reducer is
// deterministic, so each test compares the _whole_ state (phase, text, elapsed,
// usedOnDevice) and the effect array — never just "它变了".
//
// Six notes that shape the assertions:
//   • text stores the trimmed transcript; inner newlines survive (§3 补充 1).
//   • an empty (or whitespace-only) text counts as "no text" (§3 补充 1).
//   • .start / .retry reset text, elapsed, usedOnDevice; .cancel resets all
//     (§3 补充 2).
//   • no path auto-sends; only after .presentForReview does the UI confirm
//     (§3 补充 3).
//   • maxDuration defaults to 60 s; tick only accumulates (§3 补充 4).
// =============================================================================

// MARK: - Assertions

/// Compares each field of `actual` with the expected value. Pass `nil` for any
/// field the SPEC leaves unspecified for that row (e.g. elapsed after `.stop`
/// with text) — an explicit "don't care" is safer than an invented contract.
private func expectState(
    _ actual: VoiceCaptureState,
    phase: VoiceCapturePhase? = nil,
    text: String? = nil,
    elapsed: TimeInterval? = nil,
    usedOnDevice: Bool? = nil,
    _ label: String = ""
) {
    let suffix = label.isEmpty ? "" : " (\(label))"
    if let phase {
        #expect(actual.phase == phase, "phase \(actual.phase) ≠ \(phase)\(suffix)")
    }
    if let text {
        #expect(
            actual.text == text,
            "text \(actual.text.debugDescription) ≠ \(text.debugDescription)\(suffix)"
        )
    }
    if let elapsed {
        #expect(actual.elapsed == elapsed, "elapsed \(actual.elapsed) ≠ \(elapsed)\(suffix)")
    }
    if let usedOnDevice {
        #expect(
            actual.usedOnDevice == usedOnDevice,
            "usedOnDevice \(actual.usedOnDevice) ≠ \(usedOnDevice)\(suffix)"
        )
    }
}

/// SPEC §3 last row: an illegal combination returns `[.none]` and leaves every
/// field untouched. Field-by-field plus whole-value equality so a partial reset
/// (e.g. clearing `text` but keeping `elapsed`) cannot slip through.
private func expectNoOp(
    _ machine: inout VoiceCaptureMachine,
    _ action: VoiceCaptureAction,
    _ label: String
) {
    let before = machine.state
    let effects = machine.handle(action)
    #expect(effects == [.none], "\(label): expected [.none], got \(effects)")
    #expect(machine.state.phase == before.phase, "\(label): phase changed")
    #expect(machine.state.text == before.text, "\(label): text changed")
    #expect(machine.state.elapsed == before.elapsed, "\(label): elapsed changed")
    #expect(machine.state.usedOnDevice == before.usedOnDevice, "\(label): usedOnDevice changed")
    #expect(machine.state == before, "\(label): state must be byte-for-byte unchanged")
}

// MARK: - Fixtures (built from the public API only)

private func transcript(
    _ text: String,
    isFinal: Bool = false,
    usedOnDevice: Bool = true
) -> VoiceCaptureAction {
    .transcript(VoiceTranscript(text: text, isFinal: isFinal, usedOnDevice: usedOnDevice))
}

/// `.start` → `.permission(granted: true)` → `.availability(.available(onDevice: true))`,
/// leaving the machine in `.listening` on the on-device model.
private func makeListening(
    policy: VoicePolicy = .default,
    text: String? = nil,
    elapsed: TimeInterval = 0
) -> VoiceCaptureMachine {
    var machine = VoiceCaptureMachine(policy: policy)
    _ = machine.handle(.start)
    _ = machine.handle(.permission(granted: true))
    _ = machine.handle(.availability(.available(onDevice: true)))
    if let text { _ = machine.handle(transcript(text)) }
    if elapsed > 0 { _ = machine.handle(.tick(elapsed)) }
    return machine
}

private func makeRequestingPermission() -> VoiceCaptureMachine {
    var machine = VoiceCaptureMachine()
    _ = machine.handle(.start)
    return machine
}

private func makeAwaitingConsent(policy: VoicePolicy = .default) -> VoiceCaptureMachine {
    var machine = VoiceCaptureMachine(policy: policy)
    _ = machine.handle(.start)
    _ = machine.handle(.permission(granted: true))
    _ = machine.handle(.availability(.available(onDevice: false)))
    return machine
}

private func makeReviewing(
    policy: VoicePolicy = .default,
    text: String = "半句"
) -> VoiceCaptureMachine {
    var machine = makeListening(policy: policy, text: text)
    _ = machine.handle(transcript(text, isFinal: true))
    return machine
}

/// A `.failed` state carrying non-zero `text`/`elapsed`/`usedOnDevice` so the
/// "illegal action must not reset anything" assertions have something to lose.
private func makeFailed() -> VoiceCaptureMachine {
    var machine = makeListening(text: "半句", elapsed: 2)
    _ = machine.handle(transcript("", isFinal: true))
    return machine
}

private func machineInPhase(_ phase: VoiceCapturePhase) -> VoiceCaptureMachine {
    switch phase {
    case .idle:
        return VoiceCaptureMachine()
    case .requestingPermission:
        return makeRequestingPermission()
    case .awaitingOnlineConsent:
        return makeAwaitingConsent()
    case .listening:
        return makeListening(text: "半句", elapsed: 2)
    case .reviewing:
        return makeReviewing()
    case .failed:
        return makeFailed()
    }
}

/// Exhaustive over the frozen effect vocabulary. This helper is the compile-time
/// half of "the machine cannot send": if the enum grows a send-like case, this
/// switch stops compiling, and the runtime half (`allSatisfy`) fails.
private func isSendLike(_ effect: VoiceCaptureEffect) -> Bool {
    switch effect {
    case .none, .requestPermission, .beginListening, .stopListening,
         .requestOnlineConsent, .presentForReview, .fail, .announce:
        return false
    }
}

private func presentsForReview(_ effects: [VoiceCaptureEffect]) -> Bool {
    effects.contains { effect in
        if case .presentForReview = effect { return true }
        return false
    }
}

/// Fixture guard: proves the machine actually sits in the phase a test claims to
/// cover. Without this, a stub (or a broken builder) would let a "cancel from
/// failed" test pass while the machine never left `.idle`. `.failed` compares by
/// category because fixture and marker may carry different payloads.
private func phaseMatches(_ actual: VoiceCapturePhase, _ wanted: VoiceCapturePhase) -> Bool {
    switch (actual, wanted) {
    case (.failed, .failed):
        return true
    default:
        return actual == wanted
    }
}

private let blankRecognitionMessage = "没有识别到内容"
private let onlineAnnouncement = "已改用在线识别"

// =============================================================================
// MARK: - A. §3 table, row by row
// =============================================================================

@Suite("VoiceCaptureMachine §3 table")
struct VoiceMachineTableTests {
    // MARK: Initial state

    @Test("initial state is idle with every field zeroed")
    func initialState() {
        let machine = VoiceCaptureMachine()
        expectState(
            machine.state,
            phase: .idle,
            text: "",
            elapsed: 0,
            usedOnDevice: false
        )
        #expect(machine.state == VoiceCaptureState.idle)
    }

    // MARK: .start / .retry

    @Test("start from idle requests permission")
    func startFromIdle() {
        var machine = VoiceCaptureMachine()
        let effects = machine.handle(.start)
        #expect(effects == [.requestPermission])
        expectState(
            machine.state,
            phase: .requestingPermission,
            text: "",
            elapsed: 0,
            usedOnDevice: false
        )
    }

    @Test("start from failed resets text elapsed and usedOnDevice")
    func startFromFailedResets() {
        var machine = makeFailed()
        // The fixture must actually carry state, otherwise "reset" is untested.
        expectState(machine.state, phase: .failed(.recognitionFailed(blankRecognitionMessage)))

        let effects = machine.handle(.start)
        #expect(effects == [.requestPermission])
        expectState(
            machine.state,
            phase: .requestingPermission,
            text: "",
            elapsed: 0,
            usedOnDevice: false
        )
    }

    @Test("retry from failed behaves exactly like start")
    func retryFromFailed() {
        var machine = makeFailed()
        let effects = machine.handle(.retry)
        #expect(effects == [.requestPermission])
        expectState(
            machine.state,
            phase: .requestingPermission,
            text: "",
            elapsed: 0,
            usedOnDevice: false
        )
    }

    // MARK: .permission

    @Test("permission denied fails with permissionDenied and emits fail")
    func permissionDenied() {
        var machine = makeRequestingPermission()
        let effects = machine.handle(.permission(granted: false))
        #expect(effects == [.fail(.permissionDenied)])
        expectState(machine.state, phase: .failed(.permissionDenied))
    }

    @Test("permission granted leaves the state untouched and waits")
    func permissionGranted() {
        var machine = makeRequestingPermission()
        let before = machine.state
        let effects = machine.handle(.permission(granted: true))
        #expect(effects == [.none])
        expectState(
            machine.state,
            phase: .requestingPermission,
            text: "",
            elapsed: 0,
            usedOnDevice: false
        )
        #expect(machine.state == before)
    }

    // MARK: .availability, three outcomes

    @Test("availability on-device starts listening with the on-device preference")
    func availabilityOnDevice() {
        var machine = makeRequestingPermission()
        let effects = machine.handle(.availability(.available(onDevice: true)))
        #expect(effects == [.beginListening(preferOnDevice: true)])
        expectState(
            machine.state,
            phase: .listening,
            text: "",
            elapsed: 0,
            usedOnDevice: true
        )
    }

    @Test("availability off-device with preferOnDevice asks for online consent")
    func availabilityOffDevicePreferringOnDevice() {
        var machine = makeRequestingPermission()
        let effects = machine.handle(.availability(.available(onDevice: false)))
        #expect(effects == [.requestOnlineConsent])
        expectState(machine.state, phase: .awaitingOnlineConsent, usedOnDevice: false)
        // The machine must not begin listening before consent.
        #expect(!effects.contains(.beginListening(preferOnDevice: false)))
    }

    @Test("availability off-device without preferOnDevice listens online")
    func availabilityOffDeviceWithoutPreference() {
        var machine = VoiceCaptureMachine(policy: VoicePolicy(preferOnDevice: false))
        _ = machine.handle(.start)
        _ = machine.handle(.permission(granted: true))
        let effects = machine.handle(.availability(.available(onDevice: false)))
        #expect(effects == [.beginListening(preferOnDevice: false)])
        expectState(
            machine.state,
            phase: .listening,
            text: "",
            elapsed: 0,
            usedOnDevice: false
        )
    }

    @Test("availability permissionDenied fails with permissionDenied")
    func availabilityPermissionDenied() {
        var machine = makeRequestingPermission()
        let effects = machine.handle(.availability(.permissionDenied))
        #expect(effects == [.fail(.permissionDenied)])
        expectState(machine.state, phase: .failed(.permissionDenied))
    }

    @Test("availability unsupported carries the message into unsupportedDevice")
    func availabilityUnsupported() {
        var machine = makeRequestingPermission()
        let message = "该设备没有端上识别模型"
        let effects = machine.handle(.availability(.unsupported(message)))
        #expect(effects == [.fail(.unsupportedDevice(message))])
        expectState(machine.state, phase: .failed(.unsupportedDevice(message)))
    }

    // MARK: .allowOnline

    @Test("allowOnline switches to online listening and announces it")
    func allowOnline() {
        var machine = makeAwaitingConsent()
        let effects = machine.handle(.allowOnline)
        #expect(effects == [.beginListening(preferOnDevice: false), .announce(onlineAnnouncement)])
        expectState(
            machine.state,
            phase: .listening,
            text: "",
            elapsed: 0,
            usedOnDevice: false
        )
    }

    // MARK: .transcript

    @Test("a partial transcript replaces the text and emits nothing")
    func partialTranscript() {
        var machine = makeListening()
        let effects = machine.handle(transcript("今天读了三页"))
        #expect(effects == [.none])
        expectState(machine.state, phase: .listening, text: "今天读了三页", elapsed: 0)
    }

    @Test("a partial transcript trims the edges and keeps inner newlines")
    func partialTranscriptTrim() {
        var machine = makeListening()
        let effects = machine.handle(transcript("  第一行\n第二行  "))
        #expect(effects == [.none])
        expectState(
            machine.state,
            phase: .listening,
            text: "第一行\n第二行"
        )
        #expect(machine.state.text.contains("\n"), "inner newline must survive trimming")
    }

    @Test("a final transcript enters review with the full text")
    func finalTranscript() {
        var machine = makeListening()
        let effects = machine.handle(transcript("今天读了三页", isFinal: true))
        #expect(effects == [.stopListening, .presentForReview("今天读了三页")])
        expectState(machine.state, phase: .reviewing, text: "今天读了三页")
    }

    @Test("a final empty transcript fails with recognitionFailed")
    func finalEmptyTranscript() {
        var machine = makeListening()
        let effects = machine.handle(transcript("", isFinal: true))
        #expect(effects == [.stopListening, .fail(.recognitionFailed(blankRecognitionMessage))])
        expectState(machine.state, phase: .failed(.recognitionFailed(blankRecognitionMessage)))
    }

    @Test("a final whitespace-only transcript counts as empty")
    func finalWhitespaceOnlyTranscript() {
        var machine = makeListening()
        let effects = machine.handle(transcript(" \n\t ", isFinal: true))
        #expect(effects == [.stopListening, .fail(.recognitionFailed(blankRecognitionMessage))])
        expectState(machine.state, phase: .failed(.recognitionFailed(blankRecognitionMessage)))
    }

    // MARK: .stop

    @Test("stop with text enters review")
    func stopWithText() {
        var machine = makeListening(text: "说到一半", elapsed: 12.5)
        let effects = machine.handle(.stop)
        #expect(effects == [.stopListening, .presentForReview("说到一半")])
        expectState(machine.state, phase: .reviewing, text: "说到一半")
    }

    @Test("stop without text returns to idle and resets elapsed")
    func stopWithoutText() {
        var machine = makeListening(elapsed: 12.5)
        let effects = machine.handle(.stop)
        #expect(effects == [.stopListening])
        expectState(machine.state, phase: .idle, text: "", elapsed: 0)
    }

    // MARK: .cancel, every non-idle phase

    @Test("cancel from listening stops listening and resets everything")
    func cancelFromListening() {
        var machine = makeListening(text: "半句", elapsed: 7.5)
        let effects = machine.handle(.cancel)
        #expect(effects == [.stopListening])
        expectState(machine.state, phase: .idle, text: "", elapsed: 0, usedOnDevice: false)
        #expect(machine.state == VoiceCaptureState.idle)
    }

    @Test("cancel from awaitingOnlineConsent stops listening")
    func cancelFromAwaitingConsent() {
        var machine = makeAwaitingConsent()
        #expect(machine.state.phase == .awaitingOnlineConsent, "fixture must be awaitingOnlineConsent")
        let effects = machine.handle(.cancel)
        #expect(effects == [.stopListening])
        #expect(machine.state == VoiceCaptureState.idle)
    }

    @Test("cancel from reviewing emits nothing and resets")
    func cancelFromReviewing() {
        var machine = makeReviewing(text: "已经识别完的一句")
        #expect(machine.state.phase == .reviewing, "fixture must be reviewing")
        let effects = machine.handle(.cancel)
        #expect(effects == [.none])
        expectState(machine.state, phase: .idle, text: "", elapsed: 0, usedOnDevice: false)
        #expect(machine.state == VoiceCaptureState.idle)
    }

    @Test("cancel from failed emits nothing")
    func cancelFromFailed() {
        var machine = makeFailed()
        #expect(phaseMatches(machine.state.phase, .failed(.permissionDenied)), "fixture must be failed")
        let effects = machine.handle(.cancel)
        #expect(effects == [.none])
        #expect(machine.state == VoiceCaptureState.idle)
    }

    @Test("cancel from requestingPermission emits nothing")
    func cancelFromRequestingPermission() {
        var machine = makeRequestingPermission()
        #expect(machine.state.phase == .requestingPermission, "fixture must be requestingPermission")
        let effects = machine.handle(.cancel)
        #expect(effects == [.none])
        #expect(machine.state == VoiceCaptureState.idle)
    }

    @Test("cancel from idle is a no-op")
    func cancelFromIdle() {
        var machine = VoiceCaptureMachine()
        expectNoOp(&machine, .cancel, "cancel in idle")
    }

    // MARK: Illegal phase combinations — [.none] and no field changes (§3 row 64)

    @Test("start is a no-op outside idle and failed")
    func startNoOpOutsideAllowedPhases() {
        let phases: [VoiceCapturePhase] = [
            .requestingPermission, .awaitingOnlineConsent, .listening, .reviewing,
        ]
        for phase in phases {
            var machine = machineInPhase(phase)
            #expect(phaseMatches(machine.state.phase, phase), "fixture did not reach \(phase)")
            expectNoOp(&machine, .start, "start in \(phase)")
        }
    }

    @Test("retry is a no-op outside failed")
    func retryNoOpOutsideFailed() {
        let phases: [VoiceCapturePhase] = [
            .idle, .requestingPermission, .awaitingOnlineConsent, .listening, .reviewing,
        ]
        for phase in phases {
            var machine = machineInPhase(phase)
            #expect(phaseMatches(machine.state.phase, phase), "fixture did not reach \(phase)")
            expectNoOp(&machine, .retry, "retry in \(phase)")
        }
    }

    @Test("permission is a no-op outside requestingPermission")
    func permissionNoOpOutsideRequestingPermission() {
        let phases: [VoiceCapturePhase] = [
            .idle, .awaitingOnlineConsent, .listening, .reviewing, .failed(.permissionDenied),
        ]
        for phase in phases {
            for granted in [true, false] {
                var machine = machineInPhase(phase)
                #expect(phaseMatches(machine.state.phase, phase), "fixture did not reach \(phase)")
                expectNoOp(&machine, .permission(granted: granted), "permission(\(granted)) in \(phase)")
            }
        }
    }

    @Test("availability is a no-op outside requestingPermission")
    func availabilityNoOpOutsideRequestingPermission() {
        let phases: [VoiceCapturePhase] = [
            .idle, .awaitingOnlineConsent, .listening, .reviewing, .failed(.permissionDenied),
        ]
        let availabilities: [VoiceAvailability] = [
            .available(onDevice: true), .available(onDevice: false), .permissionDenied,
            .unsupported("不支持"),
        ]
        for phase in phases {
            for availability in availabilities {
                var machine = machineInPhase(phase)
                #expect(phaseMatches(machine.state.phase, phase), "fixture did not reach \(phase)")
                expectNoOp(&machine, .availability(availability), "availability(\(availability)) in \(phase)")
            }
        }
    }

    @Test("allowOnline is a no-op outside awaitingOnlineConsent")
    func allowOnlineNoOpOutsideConsent() {
        let phases: [VoiceCapturePhase] = [
            .idle, .requestingPermission, .listening, .reviewing, .failed(.permissionDenied),
        ]
        for phase in phases {
            var machine = machineInPhase(phase)
            #expect(phaseMatches(machine.state.phase, phase), "fixture did not reach \(phase)")
            expectNoOp(&machine, .allowOnline, "allowOnline in \(phase)")
        }
    }

    @Test("a transcript is a no-op outside listening")
    func transcriptNoOpOutsideListening() {
        let phases: [VoiceCapturePhase] = [
            .idle, .requestingPermission, .awaitingOnlineConsent, .reviewing,
            .failed(.permissionDenied),
        ]
        for phase in phases {
            for isFinal in [false, true] {
                var machine = machineInPhase(phase)
                #expect(phaseMatches(machine.state.phase, phase), "fixture did not reach \(phase)")
                expectNoOp(
                    &machine,
                    transcript("迟到的转写", isFinal: isFinal),
                    "transcript(isFinal: \(isFinal)) in \(phase)"
                )
            }
        }
    }

    @Test("a tick is a no-op outside listening")
    func tickNoOpOutsideListening() {
        let phases: [VoiceCapturePhase] = [
            .idle, .requestingPermission, .awaitingOnlineConsent, .reviewing,
            .failed(.permissionDenied),
        ]
        for phase in phases {
            var machine = machineInPhase(phase)
            #expect(phaseMatches(machine.state.phase, phase), "fixture did not reach \(phase)")
            expectNoOp(&machine, .tick(0.5), "tick in \(phase)")
        }
    }

    @Test("stop is a no-op outside listening")
    func stopNoOpOutsideListening() {
        let phases: [VoiceCapturePhase] = [
            .idle, .requestingPermission, .awaitingOnlineConsent, .reviewing,
            .failed(.permissionDenied),
        ]
        for phase in phases {
            var machine = machineInPhase(phase)
            #expect(phaseMatches(machine.state.phase, phase), "fixture did not reach \(phase)")
            expectNoOp(&machine, .stop, "stop in \(phase)")
        }
    }
}

// =============================================================================
// MARK: - B. 60 s cap
// =============================================================================

@Suite("VoiceCaptureMachine 60s cap")
struct VoiceMachineDurationTests {
    @Test("a tick below the cap accumulates elapsed and emits nothing")
    func tickBelowCap() {
        var machine = makeListening(text: "还在说")
        let effects = machine.handle(.tick(30))
        #expect(effects == [.none])
        expectState(machine.state, phase: .listening, text: "还在说", elapsed: 30)
    }

    @Test("59.9 seconds is still listening")
    func justUnderTheCap() {
        var machine = makeListening(text: "差一点")
        let effects = machine.handle(.tick(59.9))
        #expect(effects == [.none])
        expectState(machine.state, phase: .listening, text: "差一点", elapsed: 59.9)
        #expect(machine.state.elapsed < 60)
    }

    @Test("exactly 60.0 seconds with text enters review")
    func capWithText() {
        var machine = makeListening(text: "六十分钟")
        let effects = machine.handle(.tick(60))
        #expect(effects == [.stopListening, .presentForReview("六十分钟")])
        expectState(machine.state, phase: .reviewing, text: "六十分钟", elapsed: 60)
    }

    @Test("exactly 60.0 seconds without text fails tooLong")
    func capWithoutText() {
        var machine = makeListening()
        let effects = machine.handle(.tick(60))
        #expect(effects == [.stopListening, .fail(.tooLong(seconds: 60))])
        expectState(machine.state, phase: .failed(.tooLong(seconds: 60)), elapsed: 60)
    }

    @Test("120 UI ticks of 0.5 s cross the cap exactly at 60")
    func halfSecondTicks() {
        var machine = makeListening(text: "连续说一分钟")
        for _ in 0..<119 {
            #expect(machine.handle(.tick(0.5)) == [.none])
        }
        expectState(machine.state, phase: .listening, elapsed: 59.5)

        let effects = machine.handle(.tick(0.5))
        #expect(effects == [.stopListening, .presentForReview("连续说一分钟")])
        expectState(machine.state, phase: .reviewing, elapsed: 60)
    }

    @Test("ticking past the cap with text still reviews with the last text")
    func tickPastCap() {
        var machine = makeListening(text: "继续说")
        _ = machine.handle(.tick(59))
        let effects = machine.handle(.tick(2))
        #expect(effects == [.stopListening, .presentForReview("继续说")])
        expectState(machine.state, phase: .reviewing, text: "继续说", elapsed: 61)
    }

    @Test("tooLong carries the policy duration not the elapsed time")
    func tooLongUsesPolicyDuration() {
        var machine = VoiceCaptureMachine(policy: VoicePolicy(maxDuration: 2))
        _ = machine.handle(.start)
        _ = machine.handle(.permission(granted: true))
        _ = machine.handle(.availability(.available(onDevice: true)))
        let effects = machine.handle(.tick(5))
        #expect(effects == [.stopListening, .fail(.tooLong(seconds: 2))])
        expectState(machine.state, phase: .failed(.tooLong(seconds: 2)), elapsed: 5)
    }

    @Test("a custom maxDuration still reviews at its own boundary")
    func customDurationBoundary() {
        var machine = VoiceCaptureMachine(policy: VoicePolicy(maxDuration: 2))
        _ = machine.handle(.start)
        _ = machine.handle(.permission(granted: true))
        _ = machine.handle(.availability(.available(onDevice: true)))
        _ = machine.handle(transcript("两秒"))
        #expect(machine.handle(.tick(1.5)) == [.none])
        let effects = machine.handle(.tick(0.5))
        #expect(effects == [.stopListening, .presentForReview("两秒")])
        expectState(machine.state, phase: .reviewing, text: "两秒", elapsed: 2)
    }
}

// =============================================================================
// MARK: - C. maxCharacters (Character semantics, ZWJ-safe)
// =============================================================================

@Suite("VoiceCaptureMachine maxCharacters")
struct VoiceMachineCharacterLimitTests {
    private let policy = VoicePolicy(maxCharacters: 100)

    @Test("a 120-character partial is truncated to 100 and reviewed")
    func longPartialIsTruncated() {
        let original = String(repeating: "汉", count: 120)
        let truncated = String(original.prefix(100))
        var machine = makeListening(policy: policy)
        let effects = machine.handle(transcript(original))
        #expect(effects == [.stopListening, .presentForReview(truncated)])
        expectState(machine.state, phase: .reviewing, text: truncated)
        #expect(machine.state.text.count == 100)
    }

    @Test("truncation counts Characters not UTF-16 units")
    func truncationCountsGraphemeClusters() {
        // Each repeat is one Character but seven scalars (4 people + 3 ZWJ), so a
        // UTF-16 or scalar-based cut would split a family emoji in half.
        let family = "👨‍👩‍👧‍👦"
        let original = String(repeating: family, count: 120)
        let expected = String(original.prefix(100))
        var machine = makeListening(policy: policy)
        let effects = machine.handle(transcript(original, isFinal: true))
        #expect(effects == [.stopListening, .presentForReview(expected)])
        #expect(machine.state.text == expected)
        #expect(machine.state.text.count == 100)
        #expect(!machine.state.text.hasSuffix("\u{200D}"), "a ZWJ cluster must not be cut open")
        #expect(machine.state.text.hasSuffix(family), "the last Character must be a whole family")
    }

    @Test("truncation keeps the leading characters")
    func truncationKeepsPrefix() {
        let head = "开场十个字清清楚楚"
        let original = head + String(repeating: "尾", count: 110)
        var machine = makeListening(policy: policy)
        _ = machine.handle(transcript(original))
        #expect(machine.state.text.hasPrefix(head))
        #expect(machine.state.text.count == 100)
    }

    @Test("a final transcript is truncated the same way")
    func longFinalIsTruncated() {
        let original = String(repeating: "字", count: 150)
        let expected = String(original.prefix(100))
        var machine = makeListening(policy: policy)
        let effects = machine.handle(transcript(original, isFinal: true))
        #expect(effects == [.stopListening, .presentForReview(expected)])
        expectState(machine.state, phase: .reviewing, text: expected)
    }

    @Test("text exactly at the limit is not truncated")
    func exactlyAtLimitFinal() {
        let original = String(repeating: "刚", count: 100)
        var machine = makeListening(policy: policy)
        let effects = machine.handle(transcript(original, isFinal: true))
        #expect(effects == [.stopListening, .presentForReview(original)])
        expectState(machine.state, phase: .reviewing, text: original)
        #expect(machine.state.text == original)
    }

    @Test("a partial transcript exactly at the limit keeps listening")
    func exactlyAtLimitPartial() {
        let original = String(repeating: "刚", count: 100)
        var machine = makeListening(policy: policy)
        let effects = machine.handle(transcript(original))
        #expect(effects == [.none])
        expectState(machine.state, phase: .listening, text: original)
    }

    @Test("one character over the limit drops only the excess")
    func oneOverLimit() {
        let original = String(repeating: "边", count: 101)
        let expected = String(original.prefix(100))
        var machine = makeListening(policy: policy)
        let effects = machine.handle(transcript(original, isFinal: true))
        #expect(effects == [.stopListening, .presentForReview(expected)])
        #expect(machine.state.text.count == 100)
    }

    @Test("truncation applies after trimming")
    func trimmingHappensBeforeTruncation() {
        let core = String(repeating: "中", count: 120)
        let original = "   " + core + "   "
        let expected = String(core.prefix(100))
        var machine = makeListening(policy: policy)
        let effects = machine.handle(transcript(original))
        #expect(effects == [.stopListening, .presentForReview(expected)])
        expectState(machine.state, phase: .reviewing, text: expected)
    }

    @Test("the default policy caps at 5000 characters")
    func defaultCharacterLimit() {
        let original = String(repeating: "长", count: 5_001)
        let expected = String(original.prefix(5_000))
        var machine = makeListening()
        let effects = machine.handle(transcript(original, isFinal: true))
        #expect(effects == [.stopListening, .presentForReview(expected)])
        expectState(machine.state, phase: .reviewing, text: expected)
        #expect(machine.state.text.count == 5_000)
    }
}

// =============================================================================
// MARK: - D. Never auto-send (SPEC §3 补充 3, G4)
// =============================================================================

@Suite("VoiceCaptureMachine no auto-send")
struct VoiceMachineNoAutoSendTests {
    @Test("the full flow ends in review and never emits a send-like effect")
    func fullFlow() {
        var machine = VoiceCaptureMachine()
        var flow: [VoiceCaptureEffect] = []
        flow += machine.handle(.start)
        flow += machine.handle(.permission(granted: true))
        flow += machine.handle(.availability(.available(onDevice: true)))
        flow += machine.handle(transcript("今天"))
        flow += machine.handle(transcript("今天读了三页"))
        flow += machine.handle(transcript("今天读了三页", isFinal: true))

        #expect(flow == [
            .requestPermission,
            .none,
            .beginListening(preferOnDevice: true),
            .none,
            .none,
            .stopListening,
            .presentForReview("今天读了三页"),
        ])

        // Compile-time guard (exhaustive switch) + runtime guard: no effect in
        // the vocabulary can carry a turn to the coach.
        #expect(flow.allSatisfy { !isSendLike($0) })

        // Exactly one hand-off, and it is the last thing the machine does.
        let handOffs = flow.filter { effect in
            if case .presentForReview = effect { return true }
            return false
        }
        #expect(handOffs.count == 1)
        #expect(flow.last == .presentForReview("今天读了三页"))
        expectState(machine.state, phase: .reviewing, text: "今天读了三页", usedOnDevice: true)
    }

    @Test("every terminal path stops listening before presenting for review")
    func terminalPathsStopListeningFirst() {
        var finalPath = makeListening(text: "结束")
        let finalEffects = finalPath.handle(transcript("结束", isFinal: true))

        var tickPath = makeListening(text: "超时")
        let tickEffects = tickPath.handle(.tick(60))

        var stopPath = makeListening(text: "手动停")
        let stopEffects = stopPath.handle(.stop)

        for (label, effects, text) in [
            ("final", finalEffects, "结束"),
            ("tick", tickEffects, "超时"),
            ("stop", stopEffects, "手动停"),
        ] {
            #expect(effects == [.stopListening, .presentForReview(text)], "\(label) path")
            #expect(effects.first == .stopListening, "\(label) must stop the mic first")
        }
    }

    @Test("no failure path presents text for review")
    func failurePathsDoNotPresent() {
        var blank = makeListening()
        let blankEffects = blank.handle(transcript("", isFinal: true))

        var tooLong = makeListening()
        let tooLongEffects = tooLong.handle(.tick(60))

        #expect(!presentsForReview(blankEffects))
        #expect(!presentsForReview(tooLongEffects))
        #expect(blank.state.phase == .failed(.recognitionFailed(blankRecognitionMessage)))
        #expect(tooLong.state.phase == .failed(.tooLong(seconds: 60)))
    }

    @Test("a second final transcript in review is ignored and sends nothing")
    func secondFinalInReviewIsIgnored() {
        var machine = makeReviewing(text: "只发送一次")
        #expect(machine.state.phase == .reviewing, "fixture must be reviewing")
        #expect(machine.state.text == "只发送一次", "fixture must carry the reviewed text")
        expectNoOp(
            &machine,
            transcript("只发送一次", isFinal: true),
            "second final in reviewing"
        )
    }

    @Test("the online fallback still waits for a final transcript")
    func onlineFallbackWaitsForFinal() {
        var machine = makeAwaitingConsent()
        var flow: [VoiceCaptureEffect] = []
        flow += machine.handle(.allowOnline)
        flow += machine.handle(transcript("在线识别的半句"))
        #expect(!presentsForReview(flow), "partials must never reach review")
        #expect(machine.state.phase == .listening)

        let finalEffects = machine.handle(transcript("在线识别的整句", isFinal: true))
        #expect(finalEffects == [.stopListening, .presentForReview("在线识别的整句")])
        expectState(machine.state, phase: .reviewing, text: "在线识别的整句")
    }
}

// =============================================================================
// MARK: - E. trim semantics (SPEC §3 补充 1)
// =============================================================================

@Suite("VoiceCaptureMachine trim")
struct VoiceMachineTrimTests {
    @Test("trim removes leading and trailing whitespace")
    func trimEdges() {
        let cases: [(input: String, expected: String)] = [
            ("  你好  ", "你好"),
            ("\n 你好\t", "你好"),
            ("\t\n 一句话 \n\t", "一句话"),
        ]
        for (input, expected) in cases {
            var machine = makeListening()
            let effects = machine.handle(transcript(input))
            #expect(effects == [.none], "\(input.debugDescription)")
            expectState(machine.state, text: expected, "\(input.debugDescription)")
        }
    }

    @Test("trim preserves inner newlines and spaces")
    func trimPreservesInnerWhitespace() {
        var machine = makeListening()
        let effects = machine.handle(transcript("  第一行\n第二行 间  ", isFinal: true))
        #expect(effects == [.stopListening, .presentForReview("第一行\n第二行 间")])
        expectState(machine.state, text: "第一行\n第二行 间")
        #expect(machine.state.text.contains("\n"))
        #expect(machine.state.text.contains("第二行 间"))
    }

    @Test("a whitespace-only final transcript fails instead of reviewing")
    func whitespaceOnlyFinalFails() {
        var machine = makeListening(text: "已经有半句")
        let effects = machine.handle(transcript("  \n\t  ", isFinal: true))
        #expect(effects == [.stopListening, .fail(.recognitionFailed(blankRecognitionMessage))])
        #expect(!presentsForReview(effects))
        #expect(machine.state.phase == .failed(.recognitionFailed(blankRecognitionMessage)))
    }

    @Test("a whitespace-only stop is treated as no text")
    func whitespaceOnlyStopIsEmpty() {
        var machine = makeListening()
        _ = machine.handle(transcript("   "))
        expectState(machine.state, phase: .listening, text: "")
        _ = machine.handle(.tick(10))
        let effects = machine.handle(.stop)
        #expect(effects == [.stopListening])
        expectState(machine.state, phase: .idle, text: "", elapsed: 0)
    }

    @Test("ticking to the cap with whitespace-only text fails tooLong")
    func whitespaceOnlyCapFails() {
        var machine = makeListening()
        _ = machine.handle(transcript(" \n "))
        let effects = machine.handle(.tick(60))
        #expect(effects == [.stopListening, .fail(.tooLong(seconds: 60))])
        #expect(!presentsForReview(effects))
        expectState(machine.state, phase: .failed(.tooLong(seconds: 60)))
    }
}

// =============================================================================
// MARK: - F. Edges pinned by SPEC-v0.4.md §3 (accepted from the implementation)
//
// These six boundary bullets were added to §3 after the first implementation
// pass: they are part of the contract now, so they get their own tests.
// =============================================================================

@Suite("VoiceCaptureMachine frozen edges")
struct VoiceMachineEdgeTests {
    @Test("a final empty transcript clears the text")
    func finalEmptyClearsText() {
        var machine = makeListening(text: "半句")
        let effects = machine.handle(transcript("", isFinal: true))
        #expect(effects == [.stopListening, .fail(.recognitionFailed(blankRecognitionMessage))])
        expectState(
            machine.state,
            phase: .failed(.recognitionFailed(blankRecognitionMessage)),
            text: ""
        )
    }

    @Test("a transcript never changes usedOnDevice")
    func transcriptDoesNotChangeUsedOnDevice() {
        var machine = makeListening() // on-device availability ⇒ usedOnDevice = true
        #expect(machine.state.usedOnDevice)

        // A transcript that claims to be off-device must not rewrite the flag.
        _ = machine.handle(transcript("部分", usedOnDevice: false))
        expectState(machine.state, phase: .listening, usedOnDevice: true)

        let effects = machine.handle(transcript("完整", isFinal: true, usedOnDevice: false))
        #expect(effects == [.stopListening, .presentForReview("完整")])
        expectState(machine.state, phase: .reviewing, usedOnDevice: true)
    }

    @Test("elapsed is not clamped when it passes the cap")
    func elapsedIsNotClamped() {
        var machine = VoiceCaptureMachine(policy: VoicePolicy(maxDuration: 2))
        _ = machine.handle(.start)
        _ = machine.handle(.permission(granted: true))
        _ = machine.handle(.availability(.available(onDevice: true)))
        let effects = machine.handle(.tick(65))
        #expect(effects == [.stopListening, .fail(.tooLong(seconds: 2))])
        expectState(machine.state, phase: .failed(.tooLong(seconds: 2)), elapsed: 65)
    }

    @Test("maxCharacters of zero truncates to an empty review")
    func zeroMaxCharacters() {
        var machine = VoiceCaptureMachine(policy: VoicePolicy(maxCharacters: 0))
        _ = machine.handle(.start)
        _ = machine.handle(.permission(granted: true))
        _ = machine.handle(.availability(.available(onDevice: true)))
        let effects = machine.handle(transcript("一些字", isFinal: true))
        #expect(effects == [.stopListening, .presentForReview("")])
        expectState(machine.state, phase: .reviewing, text: "")
    }

    @Test("stop without text also resets usedOnDevice")
    func stopWithoutTextResetsUsedOnDevice() {
        var machine = makeListening(elapsed: 3)
        #expect(machine.state.usedOnDevice)
        let effects = machine.handle(.stop)
        #expect(effects == [.stopListening])
        expectState(machine.state, phase: .idle, text: "", elapsed: 0, usedOnDevice: false)
        #expect(machine.state == VoiceCaptureState.idle)
    }
}
