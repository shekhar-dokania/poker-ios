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
}
