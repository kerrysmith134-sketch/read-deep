import Foundation
import CryptoKit
@testable import ReadDeepCore

// =============================================================================
// Shared fixtures for the ReadDeepCore contract suite.
//
// Everything here is derived from SPEC-v0.1.md §3 only. Nothing in this file is
// allowed to encode an assumption taken from the backend implementation.
// =============================================================================

// MARK: - Independent SPEC reference rules

/// SPEC §3.1 transition rule, re-implemented here (not copied from Engine.swift)
/// so the suite compares two independent encodings of the same contract.
func specTransitionAllowed(from: ReadingStage, to: ReadingStage) -> Bool {
    if from == .internalize { return from == to }      // rule 0: internalize is terminal
    if from == to { return true }                      // rule 1
    if to == .internalize { return true }              // rule 2
    let delta = to.order - from.order
    if delta == 1 || delta == 2 { return true }        // rule 3
    if from.order - to.order == 1 { return true }      // rule 4
    return false
}

/// SPEC §3.2 multiple-question rule, encoded once so both Guardrails and
/// isSingleQuestion tests share it.
func specHasMultipleQuestions(_ question: String) -> Bool {
    let marks = question.filter { $0 == "?" || $0 == "？" }.count
    if marks > 1 { return true }
    let coordinators = ["并且", "同时", "以及", "另外", "还有", "and", "or"]
    let interrogatives = ["什么", "为什么", "怎么", "如何", "哪", "是否", "多少", "吗"]
    let hasCoordinator = coordinators.contains { question.localizedCaseInsensitiveContains($0) }
    let interrogativeCount = interrogatives.filter { question.contains($0) }.count
    return hasCoordinator && interrogativeCount >= 2
}

func sha256Hex(_ text: String) -> String {
    SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
}

// MARK: - Fixtures

func makeTurn(
    role: TurnRole = .user,
    content: String = "用户说了一句话",
    status: TurnStatus = .complete,
    stage: ReadingStage? = nil
) -> TurnSnapshot {
    TurnSnapshot(role: role, content: content, status: status, stage: stage)
}

func makeCard(
    title: String = "卡片",
    expression: String = "我的表达",
    judgment: String = "我的判断",
    evidence: String = "我的依据",
    openQuestion: String = "我的疑问",
    transfer: String = "现实迁移",
    version: Int = 1
) -> CardSnapshot {
    CardSnapshot(
        title: title,
        expression: expression,
        judgment: judgment,
        evidence: evidence,
        openQuestion: openQuestion,
        transfer: transfer,
        version: version
    )
}

func makeMove(
    id: String,
    genre: String = "any",
    subgenre: String? = nil,
    mode: String? = nil,
    stage: String = "retell",
    move: String = "招式"
) -> CoachMove {
    CoachMove(
        id: id,
        genre: genre,
        subgenre: subgenre,
        mode: mode,
        stage: stage,
        move: move
    )
}

func makeOutput(
    profile: GenreProfile = .literature,
    stage: ReadingStage = .clarify,
    moveID: String = "m1",
    acknowledgment: String = "我听到你说的了。",
    question: String = "这段是谁在讲？",
    stop: Bool = false
) -> CoachOutput {
    CoachOutput(
        profile: profile,
        stage: stage,
        moveID: moveID,
        acknowledgment: acknowledgment,
        question: question,
        stop: stop
    )
}

func makeContext(
    goal: String? = nil,
    profile: ProfileContext = ProfileContext(genre: .literature),
    stage: ReadingStage = .clarify,
    recentTurns: [TurnSnapshot] = [],
    authorizedCards: [CardSnapshot] = [],
    coachNotes: [CoachNoteSnapshot] = []
) -> CoachContext {
    CoachContext(
        goal: goal,
        profile: profile,
        stage: stage,
        recentTurns: recentTurns,
        authorizedCards: authorizedCards,
        coachNotes: coachNotes
    )
}

/// The JSON shape the model must emit (SPEC §3.5 / §3.4).
func coachJSON(
    profile: String = "literature",
    stage: String = "clarify",
    moveID: String = "m1",
    acknowledgment: String = "我听到你说的了。",
    question: String = "这段是谁在讲？",
    stop: Bool = false
) -> String {
    """
    {"profile":"\(profile)","stage":"\(stage)","move_id":"\(moveID)","acknowledgment":"\(acknowledgment)","question":"\(question)","stop":\(stop)}
    """
}
