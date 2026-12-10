import Foundation
import Testing

@testable import ReadDeepCore

// =============================================================================
// SPEC-v0.4.md §3 — the verbatim voice capture table.
//
// Every row is pinned on all four state fields and on the effect array,
// including order. Illegal action/phase combinations must return `[.none]`
// and leave the state untouched, field by field. Nothing here can send a
// turn: the machine only ever produces `presentForReview`.
// =============================================================================

@Suite("Backend/VoiceCaptureMachine")
struct VoiceCaptureMachineTests {

    // MARK: - Seeding (public actions only)

    /// Seeds a machine in `phase` by driving the public actions.
    private func seed(_ phase: VoiceCapturePhase) -> VoiceCaptureMachine {
        switch phase {
        case .idle:
            return VoiceCaptureMachine()
        case .requestingPermission:
            var machine = VoiceCaptureMachine()
            _ = machine.handle(.start)
            return machine
        case .awaitingOnlineConsent:
            var machine = VoiceCaptureMachine()
            _ = machine.handle(.start)
            _ = machine.handle(.permission(granted: true))
            _ = machine.handle(.availability(.available(onDevice: false)))
            return machine
        case .listening:
            var machine = seed(.awaitingOnlineConsent)
            _ = machine.handle(.allowOnline)
            return machine
        case .reviewing:
            var machine = seed(.listening)
            _ = machine.handle(.transcript(VoiceTranscript(text: "钉住这一句", isFinal: true, usedOnDevice: true)))
            return machine
        case .failed:
            var machine = VoiceCaptureMachine()
            _ = machine.handle(.start)
            _ = machine.handle(.permission(granted: false))
            return machine
        }
    }

    /// A machine that has started listening on device (usedOnDevice == true).
    private func listening(maxCharacters: Int = 5_000) -> VoiceCaptureMachine {
        var machine = VoiceCaptureMachine(policy: VoicePolicy(maxCharacters: maxCharacters))
        _ = machine.handle(.start)
        _ = machine.handle(.permission(granted: true))
        _ = machine.handle(.availability(.available(onDevice: true)))
        return machine
    }

    private func listeningWithText(_ text: String, maxCharacters: Int = 5_000) -> VoiceCaptureMachine {
        var machine = listening(maxCharacters: maxCharacters)
        _ = machine.handle(.transcript(VoiceTranscript(text: text, isFinal: false, usedOnDevice: false)))
        return machine
    }

    // MARK: - .start / .retry

    @Test("start from idle waits for the permission request")
    func startFromIdle() {
        var machine = VoiceCaptureMachine()
        let effects = machine.handle(.start)
        #expect(effects == [.requestPermission])
        #expect(machine.state == VoiceCaptureState(phase: .requestingPermission))
    }

    @Test("start from failed asks for permission again and clears elapsed")
    func startFromFailed() {
        var machine = seed(.listening)
        _ = machine.handle(.tick(61)) // no text -> failed(.tooLong), elapsed 61
        #expect(machine.state.phase == .failed(.tooLong(seconds: 60)))
        #expect(machine.state.elapsed == 61)

        let effects = machine.handle(.start)
        #expect(effects == [.requestPermission])
        #expect(machine.state == VoiceCaptureState(phase: .requestingPermission))
    }

    @Test("start works from every failed payload")
    func startFromAnyFailed() {
        var machine = seed(.requestingPermission)
        let failure = machine.handle(.availability(.unsupported("设备不支持")))
        #expect(failure == [.fail(.unsupportedDevice("设备不支持"))])
        #expect(machine.state.phase == .failed(.unsupportedDevice("设备不支持")))

        let effects = machine.handle(.start)
        #expect(effects == [.requestPermission])
        #expect(machine.state == VoiceCaptureState(phase: .requestingPermission))
    }

    @Test("start is ignored outside idle and failed")
    func startIgnored() {
        for phase in [VoiceCapturePhase.requestingPermission, .awaitingOnlineConsent, .listening, .reviewing] {
            var machine = seed(phase)
            let before = machine.state
            let effects = machine.handle(.start)
            #expect(effects == [.none], "\(phase)")
            #expect(machine.state == before, "\(phase)")
        }
    }

    @Test("retry from failed restarts exactly like start")
    func retryFromFailed() {
        var machine = seed(.failed(.permissionDenied))
        _ = machine.handle(.retry)
        #expect(machine.state == VoiceCaptureState(phase: .requestingPermission))
        // and the flow continues as normal
        let effects = machine.handle(.permission(granted: true))
        #expect(effects == [.none])
    }

    @Test("retry resets elapsed accumulated before the failure")
    func retryResetsElapsed() {
        var machine = seed(.listening)
        _ = machine.handle(.tick(30))
        _ = machine.handle(.tick(30)) // 60 exactly, no text -> failed
        #expect(machine.state.phase == .failed(.tooLong(seconds: 60)))
        #expect(machine.state.elapsed == 60)

        _ = machine.handle(.retry)
        #expect(machine.state == VoiceCaptureState(phase: .requestingPermission))
    }

    @Test("retry is ignored outside failed")
    func retryIgnored() {
        for phase in [VoiceCapturePhase.idle, .requestingPermission, .awaitingOnlineConsent, .listening, .reviewing] {
            var machine = seed(phase)
            let before = machine.state
            let effects = machine.handle(.retry)
            #expect(effects == [.none], "\(phase)")
            #expect(machine.state == before, "\(phase)")
        }
    }

    // MARK: - .permission

    @Test("permission denial fails with permissionDenied")
    func permissionDenied() {
        var machine = seed(.requestingPermission)
        let before = machine.state
        let effects = machine.handle(.permission(granted: false))
        #expect(effects == [.fail(.permissionDenied)])
        #expect(machine.state.phase == .failed(.permissionDenied))
        #expect(machine.state.text == before.text)
        #expect(machine.state.elapsed == before.elapsed)
        #expect(machine.state.usedOnDevice == before.usedOnDevice)
    }

    @Test("permission granted leaves the state untouched and waits for availability")
    func permissionGranted() {
        var machine = seed(.requestingPermission)
        let before = machine.state
        let effects = machine.handle(.permission(granted: true))
        #expect(effects == [.none])
        #expect(machine.state == before)
    }

    @Test("permission is ignored outside requestingPermission")
    func permissionIgnored() {
        for phase in [VoiceCapturePhase.idle, .awaitingOnlineConsent, .listening, .reviewing, .failed(.permissionDenied)] {
            for granted in [true, false] {
                var machine = seed(phase)
                let before = machine.state
                let effects = machine.handle(.permission(granted: granted))
                #expect(effects == [.none], "\(phase) granted=\(granted)")
                #expect(machine.state == before, "\(phase) granted=\(granted)")
            }
        }
    }

    // MARK: - .availability

    @Test("on-device availability starts listening on device")
    func availabilityOnDevice() {
        var machine = seed(.requestingPermission)
        let effects = machine.handle(.availability(.available(onDevice: true)))
        #expect(effects == [.beginListening(preferOnDevice: true)])
        #expect(machine.state == VoiceCaptureState(phase: .listening, usedOnDevice: true))
    }

    @Test("missing on-device model asks for online consent when preferred")
    func availabilityNeedsConsent() {
        var machine = seed(.requestingPermission) // default policy prefers on device
        let effects = machine.handle(.availability(.available(onDevice: false)))
        #expect(effects == [.requestOnlineConsent])
        #expect(machine.state == VoiceCaptureState(phase: .awaitingOnlineConsent))
    }

    @Test("an online-only policy listens online without asking")
    func availabilityOnlineWithoutConsent() {
        var machine = VoiceCaptureMachine(policy: VoicePolicy(preferOnDevice: false))
        _ = machine.handle(.start)
        _ = machine.handle(.permission(granted: true))
        let effects = machine.handle(.availability(.available(onDevice: false)))
        #expect(effects == [.beginListening(preferOnDevice: false)])
        #expect(machine.state == VoiceCaptureState(phase: .listening, usedOnDevice: false))
    }

    @Test("availability permissionDenied fails with permissionDenied")
    func availabilityPermissionDenied() {
        var machine = seed(.requestingPermission)
        let effects = machine.handle(.availability(.permissionDenied))
        #expect(effects == [.fail(.permissionDenied)])
        #expect(machine.state == VoiceCaptureState(phase: .failed(.permissionDenied)))
    }

    @Test("an unsupported device carries its message into the error")
    func availabilityUnsupported() {
        var machine = seed(.requestingPermission)
        let message = "这台设备不支持语音识别"
        let effects = machine.handle(.availability(.unsupported(message)))
        #expect(effects == [.fail(.unsupportedDevice(message))])
        #expect(machine.state == VoiceCaptureState(phase: .failed(.unsupportedDevice(message))))
    }

    @Test("availability is ignored outside requestingPermission")
    func availabilityIgnored() {
        let availabilities: [VoiceAvailability] = [
            .available(onDevice: true),
            .available(onDevice: false),
            .permissionDenied,
            .unsupported("x"),
        ]
        for phase in [VoiceCapturePhase.idle, .awaitingOnlineConsent, .listening, .reviewing, .failed(.permissionDenied)] {
            for availability in availabilities {
                var machine = seed(phase)
                let before = machine.state
                let effects = machine.handle(.availability(availability))
                #expect(effects == [.none], "\(phase) \(availability)")
                #expect(machine.state == before, "\(phase) \(availability)")
            }
        }
    }

    // MARK: - .allowOnline

    @Test("allowOnline begins online listening and announces it, in order")
    func allowOnline() {
        var machine = seed(.awaitingOnlineConsent)
        let effects = machine.handle(.allowOnline)
        #expect(effects == [.beginListening(preferOnDevice: false), .announce("已改用在线识别")])
        #expect(machine.state == VoiceCaptureState(phase: .listening, usedOnDevice: false))
    }

    @Test("allowOnline is ignored outside awaitingOnlineConsent")
    func allowOnlineIgnored() {
        for phase in [VoiceCapturePhase.idle, .requestingPermission, .listening, .reviewing, .failed(.permissionDenied)] {
            var machine = seed(phase)
            let before = machine.state
            let effects = machine.handle(.allowOnline)
            #expect(effects == [.none], "\(phase)")
            #expect(machine.state == before, "\(phase)")
        }
    }

    // MARK: - .transcript

    @Test("a partial transcript updates the text and keeps listening")
    func partialTranscript() {
        var machine = seed(.listening)
        let effects = machine.handle(.transcript(VoiceTranscript(text: "读到一半", isFinal: false, usedOnDevice: true)))
        #expect(effects == [.none])
        #expect(machine.state == VoiceCaptureState(phase: .listening, text: "读到一半", usedOnDevice: false))
    }

    @Test("text is stored trimmed with inner newlines preserved")
    func textTrimmed() {
        var machine = listening()
        _ = machine.handle(.transcript(VoiceTranscript(text: "  第一行\n第二行  \n", isFinal: false, usedOnDevice: false)))
        #expect(machine.state.text == "第一行\n第二行")
        #expect(machine.state.phase == .listening)

        // whitespace-only is "no text", not a one-space transcript
        _ = machine.handle(.transcript(VoiceTranscript(text: " \n\t ", isFinal: false, usedOnDevice: false)))
        #expect(machine.state.text == "")
        #expect(machine.state.phase == .listening)
    }

    @Test("partials never enter reviewing")
    func partialsStayListening() {
        var machine = listening()
        for text in ["一", "一二", "一二三 四"] {
            let effects = machine.handle(.transcript(VoiceTranscript(text: text, isFinal: false, usedOnDevice: true)))
            #expect(effects == [.none], "\(text)")
            #expect(machine.state.phase == .listening, "\(text)")
        }
    }

    @Test("a final transcript enters reviewing with the trimmed text")
    func finalTranscript() {
        var machine = listening()
        let effects = machine.handle(.transcript(VoiceTranscript(text: "  今天读到了什么  ", isFinal: true, usedOnDevice: false)))
        #expect(effects == [.stopListening, .presentForReview("今天读到了什么")])
        #expect(machine.state == VoiceCaptureState(phase: .reviewing, text: "今天读到了什么", usedOnDevice: true))
    }

    @Test("a final empty transcript fails with recognitionFailed")
    func finalEmpty() {
        var machine = listening()
        let effects = machine.handle(.transcript(VoiceTranscript(text: "", isFinal: true, usedOnDevice: false)))
        #expect(effects == [.stopListening, .fail(.recognitionFailed("没有识别到内容"))])
        #expect(machine.state == VoiceCaptureState(phase: .failed(.recognitionFailed("没有识别到内容")), usedOnDevice: true))
    }

    @Test("a whitespace-only final transcript counts as empty")
    func finalWhitespaceOnly() {
        var machine = listening()
        let effects = machine.handle(.transcript(VoiceTranscript(text: " \n\t ", isFinal: true, usedOnDevice: false)))
        #expect(effects == [.stopListening, .fail(.recognitionFailed("没有识别到内容"))])
        #expect(machine.state.phase == .failed(.recognitionFailed("没有识别到内容")))
    }

    @Test("a partial with text followed by an empty final still fails")
    func partialThenEmptyFinal() {
        var machine = listening()
        _ = machine.handle(.transcript(VoiceTranscript(text: "有人说话", isFinal: false, usedOnDevice: false)))
        let effects = machine.handle(.transcript(VoiceTranscript(text: "   ", isFinal: true, usedOnDevice: false)))
        #expect(effects == [.stopListening, .fail(.recognitionFailed("没有识别到内容"))])
        #expect(machine.state.phase == .failed(.recognitionFailed("没有识别到内容")))
        #expect(machine.state.text == "")
    }

    @Test("transcripts are ignored outside listening")
    func transcriptIgnored() {
        for phase in [VoiceCapturePhase.idle, .requestingPermission, .awaitingOnlineConsent, .reviewing, .failed(.permissionDenied)] {
            for isFinal in [false, true] {
                var machine = seed(phase)
                let before = machine.state
                let effects = machine.handle(
                    .transcript(VoiceTranscript(text: "不该写进来", isFinal: isFinal, usedOnDevice: true))
                )
                #expect(effects == [.none], "\(phase) final=\(isFinal)")
                #expect(machine.state == before, "\(phase) final=\(isFinal)")
            }
        }
    }

    // MARK: - Character truncation at maxCharacters

    @Test("a partial longer than maxCharacters is truncated by Character and reviewed")
    func truncatesPartial() {
        var machine = listening(maxCharacters: 100)
        let family = "👨‍👩‍👧‍👦" // one Character, many scalars
        let long = String(repeating: family, count: 101)
        #expect(long.count == 101)

        let effects = machine.handle(.transcript(VoiceTranscript(text: long, isFinal: false, usedOnDevice: true)))
        let expected = String(repeating: family, count: 100)
        #expect(effects == [.stopListening, .presentForReview(expected)])
        #expect(machine.state.phase == .reviewing)
        #expect(machine.state.text == expected)
        #expect(machine.state.text.count == 100)
    }

    @Test("truncation wins over the final verdict")
    func truncationBeforeFinal() {
        var machine = listening(maxCharacters: 100)
        let long = String(repeating: "读", count: 130)
        let effects = machine.handle(.transcript(VoiceTranscript(text: long, isFinal: true, usedOnDevice: false)))
        let expected = String(repeating: "读", count: 100)
        #expect(effects == [.stopListening, .presentForReview(expected)])
        #expect(machine.state == VoiceCaptureState(phase: .reviewing, text: expected, usedOnDevice: true))
    }

    @Test("truncation never splits a grapheme cluster")
    func truncationKeepsClusters() {
        var machine = listening(maxCharacters: 100)
        let composed = "e\u{0301}" // é as base + combining acute
        let long = String(repeating: composed, count: 101)
        _ = machine.handle(.transcript(VoiceTranscript(text: long, isFinal: false, usedOnDevice: false)))
        #expect(machine.state.text == String(repeating: composed, count: 100))
        #expect(machine.state.text.unicodeScalars.count == 200)
        #expect(machine.state.phase == .reviewing)
    }

    @Test("the limit counts Characters, not unicode scalars")
    func limitCountsCharacters() {
        var machine = listening(maxCharacters: 100)
        let flag = "🇨🇳" // one Character, two scalars
        let text = String(repeating: flag, count: 100)
        let effects = machine.handle(.transcript(VoiceTranscript(text: text, isFinal: false, usedOnDevice: false)))
        #expect(effects == [.none])
        #expect(machine.state.phase == .listening)
        #expect(machine.state.text == text)
    }

    @Test("exactly maxCharacters is not truncated")
    func atLimit() {
        var machine = listening(maxCharacters: 100)
        let text = String(repeating: "字", count: 100)
        let effects = machine.handle(.transcript(VoiceTranscript(text: text, isFinal: false, usedOnDevice: false)))
        #expect(effects == [.none])
        #expect(machine.state == VoiceCaptureState(phase: .listening, text: text, usedOnDevice: true))
    }

    @Test("a final at exactly maxCharacters is reviewed whole")
    func finalAtLimit() {
        var machine = listening(maxCharacters: 100)
        let text = String(repeating: "字", count: 100)
        let effects = machine.handle(.transcript(VoiceTranscript(text: text, isFinal: true, usedOnDevice: false)))
        #expect(effects == [.stopListening, .presentForReview(text)])
        #expect(machine.state.phase == .reviewing)
        #expect(machine.state.text == text)
    }

    @Test("truncation trims before measuring")
    func truncationTrimsFirst() {
        var machine = listening(maxCharacters: 100)
        let padded = "  " + String(repeating: "字", count: 101) + "  "
        _ = machine.handle(.transcript(VoiceTranscript(text: padded, isFinal: false, usedOnDevice: false)))
        #expect(machine.state.text.count == 100)
        #expect(machine.state.text == String(repeating: "字", count: 100))
    }

    // MARK: - .tick and the 60 s cap

    @Test("ticks below the cap only accumulate elapsed")
    func ticksAccumulate() {
        var machine = listening()
        let first = machine.handle(.tick(0.5))
        #expect(first == [.none])
        #expect(machine.state == VoiceCaptureState(phase: .listening, elapsed: 0.5, usedOnDevice: true))
        #expect(machine.state.elapsed == 0.5)

        let second = machine.handle(.tick(58.0))
        #expect(second == [.none])
        #expect(machine.state.elapsed == 58.5)
        #expect(machine.state.phase == .listening)
    }

    @Test("59.9 s with text is still listening")
    func justBelowCap() {
        var machine = listeningWithText("还有一点")
        let effects = machine.handle(.tick(59.9))
        #expect(effects == [.none])
        #expect(machine.state.phase == .listening)
        #expect(abs(machine.state.elapsed - 59.9) < 1e-9)
    }

    @Test("60.0 s with text moves to reviewing")
    func capWithText() {
        var machine = listeningWithText("时间到了")
        let effects = machine.handle(.tick(60))
        #expect(effects == [.stopListening, .presentForReview("时间到了")])
        #expect(machine.state.phase == .reviewing)
        #expect(machine.state.text == "时间到了")
        #expect(machine.state.elapsed == 60)
    }

    @Test("60.0 s without text fails with tooLong(60)")
    func capWithoutText() {
        var machine = listening()
        let effects = machine.handle(.tick(60))
        #expect(effects == [.stopListening, .fail(.tooLong(seconds: 60))])
        #expect(machine.state == VoiceCaptureState(
            phase: .failed(.tooLong(seconds: 60)),
            elapsed: 60,
            usedOnDevice: true
        ))
    }

    @Test("61 s with text still reviews with the accumulated elapsed")
    func pastCapWithText() {
        var machine = listeningWithText("多出来的一秒")
        let effects = machine.handle(.tick(61))
        #expect(effects == [.stopListening, .presentForReview("多出来的一秒")])
        #expect(machine.state.phase == .reviewing)
        #expect(machine.state.elapsed == 61)
    }

    @Test("61 s without text fails using policy.maxDuration")
    func pastCapWithoutText() {
        var machine = listening()
        _ = machine.handle(.tick(61))
        #expect(machine.state.phase == .failed(.tooLong(seconds: 60)))
        #expect(machine.state.elapsed == 61)
    }

    @Test("accumulated ticks trip the cap once the total reaches maxDuration")
    func accumulatedTicks() {
        var machine = listeningWithText("累计")
        for _ in 0..<119 {
            let effects = machine.handle(.tick(0.5))
            #expect(effects == [.none])
        }
        #expect(machine.state.phase == .listening) // 59.5 s
        let effects = machine.handle(.tick(0.5)) // 60.0 s
        #expect(effects == [.stopListening, .presentForReview("累计")])
        #expect(machine.state.phase == .reviewing)
    }

    @Test("the cap uses policy.maxDuration, not a hard-coded 60")
    func customDuration() {
        var machine = VoiceCaptureMachine(policy: VoicePolicy(maxDuration: 5))
        _ = machine.handle(.start)
        _ = machine.handle(.permission(granted: true))
        _ = machine.handle(.availability(.available(onDevice: true)))
        _ = machine.handle(.tick(5))
        #expect(machine.state.phase == .failed(.tooLong(seconds: 5)))
    }

    @Test("ticks are ignored outside listening")
    func tickIgnored() {
        for phase in [VoiceCapturePhase.idle, .requestingPermission, .awaitingOnlineConsent, .reviewing, .failed(.permissionDenied)] {
            var machine = seed(phase)
            let before = machine.state
            let effects = machine.handle(.tick(10))
            #expect(effects == [.none], "\(phase)")
            #expect(machine.state == before, "\(phase)")
        }
    }

    // MARK: - .stop

    @Test("stop with text moves to reviewing and keeps elapsed")
    func stopWithText() {
        var machine = listeningWithText("手动停止")
        _ = machine.handle(.tick(1.5))
        let effects = machine.handle(.stop)
        #expect(effects == [.stopListening, .presentForReview("手动停止")])
        #expect(machine.state.phase == .reviewing)
        #expect(machine.state.text == "手动停止")
        #expect(machine.state.elapsed == 1.5)
    }

    @Test("stop without text returns to idle and resets elapsed")
    func stopWithoutText() {
        var machine = listening()
        _ = machine.handle(.tick(3))
        let effects = machine.handle(.stop)
        #expect(effects == [.stopListening])
        #expect(machine.state == .idle)
        #expect(machine.state.elapsed == 0)
        #expect(machine.state.text == "")
    }

    @Test("stop is ignored outside listening")
    func stopIgnored() {
        for phase in [VoiceCapturePhase.idle, .requestingPermission, .awaitingOnlineConsent, .reviewing, .failed(.permissionDenied)] {
            var machine = seed(phase)
            let before = machine.state
            let effects = machine.handle(.stop)
            #expect(effects == [.none], "\(phase)")
            #expect(machine.state == before, "\(phase)")
        }
    }

    // MARK: - .cancel

    @Test("cancel from listening stops the recogniser and resets everything")
    func cancelListening() {
        var machine = listening()
        _ = machine.handle(.transcript(VoiceTranscript(text: "取消前的半句", isFinal: false, usedOnDevice: false)))
        _ = machine.handle(.tick(2))
        let effects = machine.handle(.cancel)
        #expect(effects == [.stopListening])
        #expect(machine.state == .idle)
        #expect(machine.state.text == "")
        #expect(machine.state.elapsed == 0)
        #expect(machine.state.usedOnDevice == false)
    }

    @Test("cancel from awaitingOnlineConsent stops the pending listening")
    func cancelAwaitingConsent() {
        var machine = seed(.awaitingOnlineConsent)
        let effects = machine.handle(.cancel)
        #expect(effects == [.stopListening])
        #expect(machine.state == .idle)
    }

    @Test("cancel from reviewing resets without touching the recogniser")
    func cancelReviewing() {
        var machine = seed(.reviewing)
        let effects = machine.handle(.cancel)
        #expect(effects == [.none])
        #expect(machine.state == .idle)
    }

    @Test("cancel from failed resets silently")
    func cancelFailed() {
        var machine = seed(.failed(.permissionDenied))
        let effects = machine.handle(.cancel)
        #expect(effects == [.none])
        #expect(machine.state == .idle)
    }

    @Test("cancel from requestingPermission resets silently")
    func cancelRequestingPermission() {
        var machine = seed(.requestingPermission)
        let effects = machine.handle(.cancel)
        #expect(effects == [.none])
        #expect(machine.state == .idle)
    }

    @Test("cancel from idle is a no-op")
    func cancelIdle() {
        var machine = VoiceCaptureMachine()
        let before = machine.state
        let effects = machine.handle(.cancel)
        #expect(effects == [.none])
        #expect(machine.state == before)
    }

    // MARK: - Illegal combinations keep every field

    @Test("an illegal action leaves every field untouched")
    func illegalActionKeepsEveryField() {
        var machine = listeningWithText(" 已存在的文本 ")
        _ = machine.handle(.tick(7))
        let before = machine.state
        let effects = machine.handle(.retry)
        #expect(effects == [.none])
        #expect(machine.state.phase == before.phase)
        #expect(machine.state.text == before.text)
        #expect(machine.state.elapsed == before.elapsed)
        #expect(machine.state.usedOnDevice == before.usedOnDevice)
        #expect(machine.state == before)
    }

    // MARK: - Full flow

    @Test("the full flow ends in reviewing and never sends on its own")
    func fullFlow() {
        var machine = VoiceCaptureMachine()
        var effects: [VoiceCaptureEffect] = []
        effects += machine.handle(.start)
        effects += machine.handle(.permission(granted: true))
        effects += machine.handle(.availability(.available(onDevice: true)))
        effects += machine.handle(.transcript(VoiceTranscript(text: "  我的想法 ", isFinal: false, usedOnDevice: true)))
        #expect(effects == [.requestPermission, .none, .beginListening(preferOnDevice: true), .none])

        let final = machine.handle(.transcript(VoiceTranscript(text: "  我的想法 是…… ", isFinal: true, usedOnDevice: true)))
        #expect(final == [.stopListening, .presentForReview("我的想法 是……")])
        #expect(machine.state == VoiceCaptureState(
            phase: .reviewing,
            text: "我的想法 是……",
            usedOnDevice: true
        ))

        // reviewing is terminal for the machine: no further effect can send.
        let tick = machine.handle(.tick(10))
        #expect(tick == [.none])
        let stop = machine.handle(.stop)
        #expect(stop == [.none])
        #expect(machine.state.phase == .reviewing)

        let cancel = machine.handle(.cancel)
        #expect(cancel == [.none])
        #expect(machine.state == .idle)
    }
}
