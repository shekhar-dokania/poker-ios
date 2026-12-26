import AVFoundation
import Foundation
import UIKit

public enum PokerCue: String, CaseIterable, Sendable, Equatable {
    case checkKnock
    case chipCall
    case chipBet
    case allIn
    case foldMuck
    case foldWhip
    case chipSplash
    case chipShuffle
    case cardPeek
    case cardDeal
    case yourTurn
    case potWin
    case dragThreshold
    case sweatPulse
    case sweatReveal
}

public struct HapticWaveform: Sendable, Equatable {
    public let timingsMs: [Int]
    public let amplitudes: [Int]

    public init(timingsMs: [Int], amplitudes: [Int]) {
        self.timingsMs = timingsMs
        self.amplitudes = amplitudes
    }
}

public enum PokerHapticPatterns {
    public static func patternFor(_ cue: PokerCue) -> HapticWaveform {
        switch cue {
        case .checkKnock:
            return HapticWaveform(timingsMs: [0, 20, 165, 24], amplitudes: [0, 175, 0, 215])
        case .chipCall:
            return HapticWaveform(timingsMs: [0, 14, 30, 18], amplitudes: [0, 150, 0, 190])
        case .chipBet:
            return HapticWaveform(timingsMs: [0, 12, 26, 16, 26, 22], amplitudes: [0, 140, 0, 185, 0, 225])
        case .allIn:
            return HapticWaveform(timingsMs: [0, 18, 28, 26, 32, 52], amplitudes: [0, 160, 0, 215, 0, 255])
        case .foldMuck:
            return HapticWaveform(timingsMs: [0, 26], amplitudes: [0, 95])
        case .foldWhip:
            return HapticWaveform(timingsMs: [0, 10, 18, 14], amplitudes: [0, 130, 0, 165])
        case .chipSplash:
            return HapticWaveform(timingsMs: [0, 10, 22, 12, 20, 14, 24, 16], amplitudes: [0, 120, 0, 155, 0, 185, 0, 140])
        case .chipShuffle:
            return HapticWaveform(timingsMs: [0, 8, 22, 8, 22, 8, 22, 10, 22, 10, 52, 16], amplitudes: [0, 75, 0, 88, 0, 102, 0, 118, 0, 130, 0, 165])
        case .cardPeek:
            return HapticWaveform(timingsMs: [0, 10], amplitudes: [0, 80])
        case .cardDeal:
            return HapticWaveform(timingsMs: [0, 8], amplitudes: [0, 65])
        case .yourTurn:
            return HapticWaveform(timingsMs: [0, 14, 55, 16], amplitudes: [0, 110, 0, 130])
        case .potWin:
            return HapticWaveform(timingsMs: [0, 16, 45, 20, 45, 34], amplitudes: [0, 150, 0, 190, 0, 240])
        case .dragThreshold:
            return HapticWaveform(timingsMs: [0, 12], amplitudes: [0, 125])
        case .sweatPulse:
            return HapticWaveform(timingsMs: [0, 18, 95, 22], amplitudes: [0, 110, 0, 145])
        case .sweatReveal:
            return HapticWaveform(timingsMs: [0, 20, 30, 32], amplitudes: [0, 155, 0, 225])
        }
    }
}

public enum PokerSoundSynth {
    public static let sampleRate: Int = 22_050

    public static func synthesize(_ cue: PokerCue) -> [Int16] {
        switch cue {
        case .checkKnock: return synthesizeCheckKnock()
        case .chipCall: return synthesizeChipCall()
        case .chipBet: return synthesizeChipBet()
        case .allIn: return synthesizeAllIn()
        case .foldMuck: return synthesizeFoldMuck()
        case .foldWhip: return synthesizeFoldWhip()
        case .chipSplash: return synthesizeChipSplash()
        case .chipShuffle: return synthesizeChipShuffle()
        case .cardPeek: return synthesizeCardPeek()
        case .cardDeal: return synthesizeCardDeal()
        case .yourTurn: return synthesizeYourTurn()
        case .potWin: return synthesizePotWin()
        case .dragThreshold: return synthesizeChipTick()
        case .sweatPulse: return synthesizeSweatPulse()
        case .sweatReveal: return synthesizeSweatReveal()
        }
    }

    private static func nextNoise(_ state: inout Int32) -> Double {
        var x = UInt32(bitPattern: state)
        x ^= x << 13
        x ^= x >> 17
        x ^= x << 5
        state = Int32(bitPattern: x)
        let normalized = Double(state) / Double(Int32.max)
        return min(1.0, max(-1.0, normalized))
    }

    private static func toPcm(_ buf: [Double], gain: Double = 0.85) -> [Int16] {
        var peak = 1e-6
        for v in buf {
            let a = abs(v)
            if a > peak { peak = a }
        }
        let scale = peak > 1.0 ? gain / peak : gain
        return buf.map { sample in
            let scaled = (sample * scale * 32767.0).rounded()
            let clamped = min(32767.0, max(-32767.0, scaled))
            return Int16(clamped)
        }
    }

    private static func addWoodKnock(
        _ buf: inout [Double],
        startSec: Double,
        amp: Double,
        brightness: Double,
        rng: inout Int32
    ) {
        let start = Int(startSec * Double(sampleRate))
        let len = Int(0.065 * Double(sampleRate))
        var phaseLow = 0.0
        var lpNoise = 0.0
        var hpPrev = 0.0
        for i in 0..<len {
            let idx = start + i
            guard idx >= 0 && idx < buf.count else { continue }
            let t = Double(i) / Double(sampleRate)

            let instFreq = (95.0 + 145.0 * exp(-t / 0.0065)) * brightness
            phaseLow += 2.0 * Double.pi * instFreq / Double(sampleRate)
            let thock = sin(phaseLow) * exp(-t / 0.010) * 0.85

            let mode1 = sin(2.0 * Double.pi * 375.0 * brightness * t) * exp(-t / 0.0065) * 0.42
            let mode2 = sin(2.0 * Double.pi * 645.0 * brightness * t) * exp(-t / 0.0042) * 0.28
            let mode3 = sin(2.0 * Double.pi * 1140.0 * brightness * t) * exp(-t / 0.0025) * 0.16

            let raw = nextNoise(&rng)
            lpNoise = lpNoise * 0.62 + raw * 0.38
            let bpImpact = lpNoise - hpPrev * 0.45
            hpPrev = lpNoise
            let transient = bpImpact * exp(-t / 0.0028) * 0.72

            let attack = min(1.0, t / 0.0012)
            buf[idx] += (thock + mode1 + mode2 + mode3 + transient) * attack * amp
        }
    }

    private static func addDryClayChipClack(
        _ buf: inout [Double],
        startSec: Double,
        amp: Double,
        pitchMul: Double,
        rng: inout Int32
    ) {
        let start = Int(startSec * Double(sampleRate))
        let len = Int(0.048 * Double(sampleRate))
        var lp1 = 0.0
        var lp2 = 0.0
        for i in 0..<len {
            let idx = start + i
            guard idx >= 0 && idx < buf.count else { continue }
            let t = Double(i) / Double(sampleRate)

            let n = nextNoise(&rng)
            lp1 = lp1 * 0.42 + n * 0.58
            lp2 = lp2 * 0.84 + lp1 * 0.16
            let ceramicBurst = (lp1 - lp2) * exp(-t / 0.0028) * 0.92

            let clayBody1 = sin(2.0 * Double.pi * 720.0 * pitchMul * t) * exp(-t / 0.0038) * 0.46
            let clayBody2 = sin(2.0 * Double.pi * 1280.0 * pitchMul * t) * exp(-t / 0.0024) * 0.30
            let feltThud = sin(2.0 * Double.pi * 150.0 * t) * exp(-t / 0.0085) * 0.24

            let attack = min(1.0, t / 0.0008)
            buf[idx] += (ceramicBurst + clayBody1 + clayBody2 + feltThud) * attack * amp
        }
    }

    private static func addFeltSlide(
        _ buf: inout [Double],
        startSec: Double,
        durSec: Double,
        amp: Double,
        rng: inout Int32
    ) {
        let start = Int(startSec * Double(sampleRate))
        let len = Int(durSec * Double(sampleRate))
        var lp1 = 0.0
        var lp2 = 0.0
        let safeLen = max(1, len)
        for i in 0..<len {
            let idx = start + i
            guard idx >= 0 && idx < buf.count else { break }
            let frac = Double(i) / Double(safeLen)
            let n = nextNoise(&rng)
            lp1 = lp1 * 0.68 + n * 0.32
            lp2 = lp2 * 0.93 + lp1 * 0.07
            let bp = lp1 - lp2
            let env = max(0.0, sin(Double.pi * frac)) * (1.0 - 0.25 * frac)
            buf[idx] += bp * env * amp
        }
    }

    private static func synthesizeCheckKnock() -> [Int16] {
        var buf = [Double](repeating: 0.0, count: Int(0.32 * Double(sampleRate)))
        var rng: Int32 = 0x1357_9BDF
        addWoodKnock(&buf, startSec: 0.004, amp: 0.88, brightness: 0.96, rng: &rng)
        addWoodKnock(&buf, startSec: 0.189, amp: 1.00, brightness: 1.04, rng: &rng)
        return toPcm(buf, gain: 0.92)
    }

    private static func synthesizeChipCall() -> [Int16] {
        var buf = [Double](repeating: 0.0, count: Int(0.14 * Double(sampleRate)))
        var rng: Int32 = 0x2468_ACE1
        addDryClayChipClack(&buf, startSec: 0.003, amp: 0.80, pitchMul: 0.97, rng: &rng)
        addDryClayChipClack(&buf, startSec: 0.051, amp: 1.00, pitchMul: 1.03, rng: &rng)
        return toPcm(buf, gain: 0.86)
    }

    private static func synthesizeChipBet() -> [Int16] {
        var buf = [Double](repeating: 0.0, count: Int(0.23 * Double(sampleRate)))
        var rng: Int32 = 0x369C_F125
        addFeltSlide(&buf, startSec: 0.002, durSec: 0.075, amp: 0.30, rng: &rng)
        addDryClayChipClack(&buf, startSec: 0.004, amp: 0.72, pitchMul: 0.94, rng: &rng)
        addDryClayChipClack(&buf, startSec: 0.050, amp: 0.86, pitchMul: 1.02, rng: &rng)
        addDryClayChipClack(&buf, startSec: 0.096, amp: 0.94, pitchMul: 1.07, rng: &rng)
        addDryClayChipClack(&buf, startSec: 0.148, amp: 1.00, pitchMul: 0.98, rng: &rng)
        return toPcm(buf, gain: 0.88)
    }

    private static func synthesizeAllIn() -> [Int16] {
        var buf = [Double](repeating: 0.0, count: Int(0.35 * Double(sampleRate)))
        var rng: Int32 = 0x5A3C_7E11
        addFeltSlide(&buf, startSec: 0.0, durSec: 0.145, amp: 0.65, rng: &rng)
        let hits = [0.032, 0.064, 0.098, 0.130, 0.168, 0.212]
        let pitches = [0.91, 0.99, 1.05, 0.95, 1.08, 1.01]
        for k in hits.indices {
            addDryClayChipClack(&buf, startSec: hits[k], amp: 0.68 + Double(k) * 0.055, pitchMul: pitches[k], rng: &rng)
        }
        let thudStart = Int(0.065 * Double(sampleRate))
        let thudLen = Int(0.11 * Double(sampleRate))
        for i in 0..<thudLen {
            let idx = thudStart + i
            guard idx >= 0 && idx < buf.count else { break }
            let t = Double(i) / Double(sampleRate)
            buf[idx] += sin(2.0 * Double.pi * 88.0 * t) * exp(-t / 0.026) * 0.65
        }
        return toPcm(buf, gain: 0.92)
    }

    private static func synthesizeFoldMuck() -> [Int16] {
        var buf = [Double](repeating: 0.0, count: Int(0.16 * Double(sampleRate)))
        var rng: Int32 = 0x71B2_9C43
        addFeltSlide(&buf, startSec: 0.002, durSec: 0.145, amp: 0.88, rng: &rng)
        return toPcm(buf, gain: 0.70)
    }

    private static func synthesizeFoldWhip() -> [Int16] {
        var buf = [Double](repeating: 0.0, count: Int(0.115 * Double(sampleRate)))
        var rng: Int32 = 0x52D8_4A91
        let snapLen = Int(0.022 * Double(sampleRate))
        var prev = 0.0
        for i in 0..<snapLen {
            let t = Double(i) / Double(sampleRate)
            let n = nextNoise(&rng)
            let hp = n - prev * 0.72
            prev = n
            buf[i] += hp * exp(-t / 0.006) * 0.85
        }
        addFeltSlide(&buf, startSec: 0.006, durSec: 0.095, amp: 0.92, rng: &rng)
        return toPcm(buf, gain: 0.78)
    }

    private static func synthesizeChipSplash() -> [Int16] {
        var buf = [Double](repeating: 0.0, count: Int(0.26 * Double(sampleRate)))
        var rng: Int32 = 0x6C41_B3E7
        addFeltSlide(&buf, startSec: 0.002, durSec: 0.065, amp: 0.28, rng: &rng)
        let times = [0.005, 0.036, 0.068, 0.104, 0.148]
        let amps = [0.76, 0.94, 0.88, 0.98, 0.72]
        let pitches = [0.93, 1.06, 0.98, 1.11, 1.02]
        for k in times.indices {
            addDryClayChipClack(&buf, startSec: times[k], amp: amps[k], pitchMul: pitches[k], rng: &rng)
        }
        return toPcm(buf, gain: 0.88)
    }

    private static func synthesizeChipShuffle() -> [Int16] {
        var buf = [Double](repeating: 0.0, count: Int(0.39 * Double(sampleRate)))
        var rng: Int32 = 0x4E8A_31C7
        addFeltSlide(&buf, startSec: 0.002, durSec: 0.060, amp: 0.22, rng: &rng)
        let hits = [0.062, 0.090, 0.117, 0.143, 0.169, 0.195]
        let pitches = [0.95, 1.02, 0.98, 1.06, 1.01, 1.09]
        for k in hits.indices {
            addDryClayChipClack(&buf, startSec: hits[k], amp: 0.62 + Double(k) * 0.045, pitchMul: pitches[k], rng: &rng)
        }
        addDryClayChipClack(&buf, startSec: 0.262, amp: 0.92, pitchMul: 0.96, rng: &rng)
        addDryClayChipClack(&buf, startSec: 0.302, amp: 0.68, pitchMul: 1.00, rng: &rng)
        return toPcm(buf, gain: 0.84)
    }

    private static func synthesizeCardPeek() -> [Int16] {
        let len = Int(0.050 * Double(sampleRate))
        var buf = [Double](repeating: 0.0, count: len)
        var rng: Int32 = 0x49AF_1237
        var prev = 0.0
        for i in 0..<len {
            let t = Double(i) / Double(sampleRate)
            let n = nextNoise(&rng)
            let hp = n - prev * 0.78
            prev = n
            let env = exp(-t / 0.014) * max(0.0, sin(Double.pi * (t / 0.050)))
            buf[i] = hp * env * 0.65
        }
        return toPcm(buf, gain: 0.40)
    }

    private static func synthesizeCardDeal() -> [Int16] {
        let len = Int(0.055 * Double(sampleRate))
        var buf = [Double](repeating: 0.0, count: len)
        var rng: Int32 = 0x63E1_8821
        addFeltSlide(&buf, startSec: 0.004, durSec: 0.048, amp: 0.55, rng: &rng)
        var prev = 0.0
        let snapLen = Int(0.025 * Double(sampleRate))
        for i in 0..<min(len, snapLen) {
            let t = Double(i) / Double(sampleRate)
            let n = nextNoise(&rng)
            let hp = n - prev * 0.62
            prev = n
            buf[i] += hp * exp(-t / 0.0065) * 0.70
        }
        return toPcm(buf, gain: 0.54)
    }

    private static func synthesizeYourTurn() -> [Int16] {
        var buf = [Double](repeating: 0.0, count: Int(0.060 * Double(sampleRate)))
        var rng: Int32 = 0x28D4_7713
        addWoodKnock(&buf, startSec: 0.003, amp: 0.55, brightness: 0.88, rng: &rng)
        return toPcm(buf, gain: 0.45)
    }

    private static func synthesizePotWin() -> [Int16] {
        var buf = [Double](repeating: 0.0, count: Int(0.38 * Double(sampleRate)))
        var rng: Int32 = 0x19F3_4A7B
        addFeltSlide(&buf, startSec: 0.005, durSec: 0.27, amp: 0.72, rng: &rng)
        let hits = [0.018, 0.052, 0.088, 0.120, 0.158, 0.194, 0.232, 0.272]
        let pitches = [0.92, 1.04, 0.96, 1.08, 0.94, 1.02, 1.06, 0.98]
        for k in hits.indices {
            addDryClayChipClack(&buf, startSec: hits[k], amp: 0.50 + Double(k) * 0.055, pitchMul: pitches[k], rng: &rng)
        }
        return toPcm(buf, gain: 0.84)
    }

    private static func synthesizeChipTick() -> [Int16] {
        var buf = [Double](repeating: 0.0, count: Int(0.032 * Double(sampleRate)))
        var rng: Int32 = 0x0B1E_5529
        addDryClayChipClack(&buf, startSec: 0.001, amp: 0.58, pitchMul: 1.05, rng: &rng)
        return toPcm(buf, gain: 0.36)
    }

    private static func synthesizeSweatPulse() -> [Int16] {
        var buf = [Double](repeating: 0.0, count: Int(0.26 * Double(sampleRate)))
        let beats = [0.005, 0.115]
        let amps = [0.68, 0.92]
        let beatLen = Int(0.095 * Double(sampleRate))
        for b in beats.indices {
            let start = Int(beats[b] * Double(sampleRate))
            for i in 0..<beatLen {
                let idx = start + i
                guard idx >= 0 && idx < buf.count else { break }
                let t = Double(i) / Double(sampleRate)
                let freq = 62.0 - 14.0 * (1.0 - exp(-t / 0.018))
                let attack = min(1.0, t / 0.004)
                buf[idx] += sin(2.0 * Double.pi * freq * t) * exp(-t / 0.028) * attack * amps[b]
            }
        }
        return toPcm(buf, gain: 0.52)
    }

    private static func synthesizeSweatReveal() -> [Int16] {
        var buf = [Double](repeating: 0.0, count: Int(0.16 * Double(sampleRate)))
        var rng: Int32 = 0x41B9_220D
        addFeltSlide(&buf, startSec: 0.0, durSec: 0.055, amp: 0.72, rng: &rng)
        var prev = 0.0
        let snapLen = Int(0.035 * Double(sampleRate))
        for i in 0..<min(buf.count, snapLen) {
            let t = Double(i) / Double(sampleRate)
            let n = nextNoise(&rng)
            let hp = n - prev * 0.65
            prev = n
            buf[i] += hp * exp(-t / 0.0075) * 0.85
        }
        let thudStart = Int(0.015 * Double(sampleRate))
        let thudLen = Int(0.12 * Double(sampleRate))
        for i in 0..<thudLen {
            let idx = thudStart + i
            guard idx >= 0 && idx < buf.count else { break }
            let t = Double(i) / Double(sampleRate)
            buf[idx] += sin(2.0 * Double.pi * 92.0 * t) * exp(-t / 0.028) * 0.78
        }
        return toPcm(buf, gain: 0.78)
    }
}

private final class AudioPlaybackWorker: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.example.clubpoker.audio", qos: .userInteractive)
    private var engine: AVAudioEngine?
    private var player: AVAudioPlayerNode?
    private var audioFormat: AVAudioFormat?
    private var buffers: [PokerCue: AVAudioPCMBuffer] = [:]
    private var released = false

    init() {
        queue.async { [weak self] in
            self?.prepareIfPossible()
        }
    }

    private func prepareIfPossible() {
        guard !released else { return }
        guard let format = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: Double(PokerSoundSynth.sampleRate),
            channels: 1,
            interleaved: false
        ) else {
            return
        }
        audioFormat = format
        for cue in PokerCue.allCases {
            if released { return }
            let pcm = PokerSoundSynth.synthesize(cue)
            if let buf = makeBuffer(pcm: pcm, format: format) {
                buffers[cue] = buf
            }
        }
    }

    private func makeBuffer(pcm: [Int16], format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard !pcm.isEmpty,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(pcm.count)),
              let channelData = buffer.floatChannelData
        else {
            return nil
        }
        buffer.frameLength = AVAudioFrameCount(pcm.count)
        let dest = channelData[0]
        for i in pcm.indices {
            dest[i] = Float(pcm[i]) / 32767.0
        }
        return buffer
    }

    private func ensureEngineRunning() -> Bool {
        guard !released else { return false }
        if let engine, engine.isRunning, player != nil {
            return true
        }
        guard let format = audioFormat else { return false }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.ambient, options: [.mixWithOthers])
            try session.setActive(true, options: [])

            let eng = engine ?? AVAudioEngine()
            let node = player ?? AVAudioPlayerNode()
            if node.engine == nil {
                eng.attach(node)
                eng.connect(node, to: eng.mainMixerNode, format: format)
            }
            eng.prepare()
            try eng.start()
            engine = eng
            player = node
            return true
        } catch {
            return false
        }
    }

    func flushPendingBuffers() {
        queue.async { [weak self] in
            guard let self, !self.released else { return }
            self.player?.stop()
        }
    }

    func play(cue: PokerCue) {
        queue.async { [weak self] in
            guard let self, !self.released else { return }
            guard let format = self.audioFormat else { return }
            let buffer = self.buffers[cue] ?? {
                let pcm = PokerSoundSynth.synthesize(cue)
                let built = self.makeBuffer(pcm: pcm, format: format)
                self.buffers[cue] = built
                return built
            }()
            guard let buffer, self.ensureEngineRunning(), let player = self.player else { return }
            player.scheduleBuffer(buffer, at: nil, options: [.interrupts], completionHandler: nil)
            if !player.isPlaying {
                player.play()
            }
        }
    }

    func release() {
        queue.async { [weak self] in
            guard let self else { return }
            self.released = true
            self.player?.stop()
            self.engine?.stop()
            self.player = nil
            self.engine = nil
            self.buffers.removeAll()
        }
    }
}

public struct PokerFeedbackPlaybackGate {
    public static let resumeQuietWindowSec: TimeInterval = 0.85
    public static let minInterCueIntervalSec: TimeInterval = 0.06
    public static let sameCueCooldownSec: TimeInterval = 0.14

    public private(set) var isForegroundActive: Bool = true
    private var suppressNonUrgentUntilUptime: TimeInterval = -.infinity
    private var lastAnySoundUptime: TimeInterval = -10.0
    private var lastCueUptime: [PokerCue: TimeInterval] = [:]

    public init() {}

    public mutating func setForegroundActive(_ active: Bool, nowUptime: TimeInterval) {
        if !active {
            isForegroundActive = false
            return
        }
        let wasInactive = !isForegroundActive
        isForegroundActive = true
        if wasInactive {
            suppressNonUrgentUntilUptime = nowUptime + Self.resumeQuietWindowSec
        }
    }

    public mutating func shouldPlaySound(cue: PokerCue, nowUptime: TimeInterval) -> Bool {
        guard isForegroundActive else { return false }
        if nowUptime < suppressNonUrgentUntilUptime, cue != .yourTurn {
            return false
        }
        if nowUptime - (lastCueUptime[cue] ?? -10.0) < Self.sameCueCooldownSec {
            return false
        }
        if cue != .yourTurn, nowUptime - lastAnySoundUptime < Self.minInterCueIntervalSec {
            return false
        }
        lastCueUptime[cue] = nowUptime
        lastAnySoundUptime = nowUptime
        return true
    }
}

@MainActor
public final class PokerFeedbackEngine: ObservableObject {
    public static let shared = PokerFeedbackEngine()

    private let audioWorker = AudioPlaybackWorker()
    private var playbackGate = PokerFeedbackPlaybackGate()
    private var released = false

    private let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private let mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    private let heavyImpact = UIImpactFeedbackGenerator(style: .heavy)
    private let selectionFeedback = UISelectionFeedbackGenerator()
    private let notificationFeedback = UINotificationFeedbackGenerator()

    public init() {}

    public func setForegroundActive(_ active: Bool) {
        playbackGate.setForegroundActive(active, nowUptime: ProcessInfo.processInfo.systemUptime)
        audioWorker.flushPendingBuffers()
    }

    public func play(_ cue: PokerCue, playSound: Bool, playHaptic: Bool) {
        guard !released else { return }
        guard UIApplication.shared.applicationState == .active else {
            audioWorker.flushPendingBuffers()
            return
        }
        let nowUptime = ProcessInfo.processInfo.systemUptime
        if !playbackGate.isForegroundActive {
            playbackGate.setForegroundActive(true, nowUptime: nowUptime)
            audioWorker.flushPendingBuffers()
        }
        if playHaptic {
            triggerHaptic(cue)
        }
        if playSound && playbackGate.shouldPlaySound(cue: cue, nowUptime: nowUptime) {
            audioWorker.play(cue: cue)
        }
    }

    public func playDetent(playHaptic: Bool) {
        guard !released, playHaptic else { return }
        selectionFeedback.selectionChanged()
    }

    private func triggerHaptic(_ cue: PokerCue) {
        switch cue {
        case .checkKnock, .chipBet:
            mediumImpact.impactOccurred()
        case .chipCall, .dragThreshold, .yourTurn:
            lightImpact.impactOccurred()
        case .allIn:
            heavyImpact.impactOccurred(intensity: 1.0)
        case .foldWhip:
            lightImpact.impactOccurred(intensity: 0.85)
        case .chipSplash:
            mediumImpact.impactOccurred(intensity: 0.78)
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 45_000_000)
                guard let self, !self.released else { return }
                self.lightImpact.impactOccurred(intensity: 0.55)
            }
        case .chipShuffle:
            lightImpact.impactOccurred(intensity: 0.50)
            Task { @MainActor [weak self] in
                let steps: [(UInt64, CGFloat)] = [
                    (34_000_000, 0.60),
                    (34_000_000, 0.70),
                    (34_000_000, 0.78),
                ]
                for (delayNs, intensity) in steps {
                    try? await Task.sleep(nanoseconds: delayNs)
                    guard let self, !self.released else { return }
                    self.lightImpact.impactOccurred(intensity: intensity)
                }
                try? await Task.sleep(nanoseconds: 63_000_000)
                guard let self, !self.released else { return }
                self.mediumImpact.impactOccurred(intensity: 0.65)
            }
        case .foldMuck, .cardPeek, .cardDeal:
            selectionFeedback.selectionChanged()
        case .potWin:
            notificationFeedback.notificationOccurred(.success)
        case .sweatPulse:
            mediumImpact.impactOccurred(intensity: 0.72)
        case .sweatReveal:
            heavyImpact.impactOccurred(intensity: 0.92)
        }
    }

    public func release() {
        guard !released else { return }
        released = true
        audioWorker.release()
    }
}
