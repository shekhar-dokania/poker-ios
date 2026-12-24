import XCTest
@testable import ClubPokerCore

final class PokerFeedbackEngineTests: XCTestCase {

    func testSoundEffectsDefaultToEnabled() {
        XCTAssertTrue(GameplayDisplayPrefs().soundEffectsEnabled)
    }

    func testAllHapticWaveformsAreWellFormed() {
        for cue in PokerCue.allCases {
            let wf = PokerHapticPatterns.patternFor(cue)
            XCTAssertEqual(wf.timingsMs.count, wf.amplitudes.count, "timings/amplitudes mismatch for \(cue)")
            XCTAssertFalse(wf.timingsMs.isEmpty, "empty waveform for \(cue)")
            XCTAssertTrue(wf.timingsMs.allSatisfy { $0 >= 0 }, "non-negative timings for \(cue)")
            XCTAssertTrue(wf.amplitudes.allSatisfy { (0...255).contains($0) }, "valid amplitude range for \(cue)")
            XCTAssertTrue(wf.amplitudes.contains { $0 > 0 }, "must contain at least one active pulse for \(cue)")
        }
    }

    func testAllSynthesizedSoundClipsProduceAudibleBoundedPcm() {
        for cue in PokerCue.allCases {
            let pcm = PokerSoundSynth.synthesize(cue)
            XCTAssertGreaterThanOrEqual(pcm.count, 500, "PCM clip too short for \(cue)")
            let maxPeak = pcm.map { abs(Int($0)) }.max() ?? 0
            XCTAssertGreaterThan(maxPeak, 2000, "PCM clip silent for \(cue) (peak=\(maxPeak))")
            XCTAssertLessThanOrEqual(maxPeak, 32767, "PCM clip clipped for \(cue) (peak=\(maxPeak))")
        }
    }

    func testPlaybackGateSuppressesBackgroundAndResumeBurst() {
        var gate = PokerFeedbackPlaybackGate()

        gate.setForegroundActive(false, nowUptime: 10.0)
        XCTAssertFalse(gate.shouldPlaySound(cue: .chipBet, nowUptime: 10.1))
        XCTAssertFalse(gate.shouldPlaySound(cue: .yourTurn, nowUptime: 10.2))

        // Resume from Dynamic Island starts 0.85s quiet window for catch-up action cues.
        gate.setForegroundActive(true, nowUptime: 20.0)
        XCTAssertFalse(gate.shouldPlaySound(cue: .chipBet, nowUptime: 20.1))
        XCTAssertFalse(gate.shouldPlaySound(cue: .foldMuck, nowUptime: 20.5))
        // Urgent yourTurn cue is allowed once during resume window.
        XCTAssertTrue(gate.shouldPlaySound(cue: .yourTurn, nowUptime: 20.52))
        XCTAssertFalse(gate.shouldPlaySound(cue: .yourTurn, nowUptime: 20.56))

        // After quiet window, normal opponent actions play again with 60ms coalescing.
        XCTAssertTrue(gate.shouldPlaySound(cue: .chipCall, nowUptime: 20.9))
        XCTAssertFalse(gate.shouldPlaySound(cue: .chipBet, nowUptime: 20.92))
        XCTAssertTrue(gate.shouldPlaySound(cue: .chipBet, nowUptime: 21.0))
    }
}
