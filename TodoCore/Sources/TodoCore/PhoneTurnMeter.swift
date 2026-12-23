import Foundation

// Concept T2 4.3 (card 017E91CF): the app measures on its own clock from the end of speech to the first tone it plays, and
// the holes in that voice. Both ends are local, so clocks of app and server never mix. Numbers only, nothing that was said.

/// One turn as the app measured it.
public struct PhoneTurnTiming: Equatable, Sendable {
    /// End of speech to the first tone the device plays.
    public let firstToneMs: Int
    /// Holes of more than 200 ms in the voice of the answer.
    public let gaps: Int
    public init(firstToneMs: Int, gaps: Int) { self.firstToneMs = firstToneMs; self.gaps = gaps }
}

/// Fed with the microphone and with the voice handed to the speaker; `finish()` returns a turn once.
/// "End of speech" is the last loud 20 ms window before the answer: the same level as the barge-in (`PhoneBargeIn`),
/// and at least 100 ms of it, so a click is not a sentence.
public struct PhoneTurnMeter: Sendable {
    private static let frame = 480                       // 20 ms of PCM16 24 kHz
    private static let threshold = 0.03 * 32_768         // RMS
    private static let speechWindows = 5                 // 100 ms
    private static let pauseWindows = 25                 // 500 ms of silence end a sentence
    /// Speech longer ago than this was not what the voice answers.
    private static let stale: Duration = .seconds(30)
    private static let hole: Duration = .milliseconds(200)

    private var pending: [Int16] = []
    private var loud = 0
    private var quiet = 0
    private var speechEnd: ContinuousClock.Instant?
    private var answer: (firstToneMs: Int, gaps: Int, until: ContinuousClock.Instant)?

    public init() {}

    /// A microphone chunk (PCM16 little endian, 24 kHz, mono) whose last sample was captured at `end`.
    public mutating func heard(_ pcm: Data, end: ContinuousClock.Instant) {
        pcm.withUnsafeBytes { raw in
            for i in 0..<(raw.count / 2) { pending.append(Int16(littleEndian: raw.loadUnaligned(fromByteOffset: i * 2, as: Int16.self))) }
        }
        var consumed = 0
        while pending.count - consumed >= Self.frame {
            var sum = 0.0
            for sample in pending[consumed..<(consumed + Self.frame)] { sum += Double(sample) * Double(sample) }
            consumed += Self.frame
            if (sum / Double(Self.frame)).squareRoot() >= Self.threshold {
                loud += 1; quiet = 0
                if loud >= Self.speechWindows { speechEnd = end - .seconds(Double(pending.count - consumed) / 24_000) }
            } else {
                quiet += 1
                if quiet > Self.pauseWindows { loud = 0 }
            }
        }
        pending.removeFirst(consumed)
    }

    /// Voice handed to the speaker: audible from `start` for `duration`.
    public mutating func play(from start: ContinuousClock.Instant, duration: Duration) {
        if var running = answer {
            if start - running.until > Self.hole { running.gaps += 1 }
            running.until = max(running.until, start) + duration
            answer = running
        } else if let end = speechEnd {
            speechEnd = nil
            let wait = start - end
            guard wait <= Self.stale else { return }
            let ms = wait.components.seconds * 1_000 + wait.components.attoseconds / 1_000_000_000_000_000
            answer = (max(0, Int(ms)), 0, start + duration)
        }
    }

    /// The answer is complete or was cut: what was measured, once. Without voice yet, the speech is kept.
    public mutating func finish() -> PhoneTurnTiming? {
        defer { answer = nil }
        return answer.map { PhoneTurnTiming(firstToneMs: $0.firstToneMs, gaps: $0.gaps) }
    }

    /// A button was tapped: what the voice says now does not answer what was said before.
    public mutating func forget() { speechEnd = nil; loud = 0 }
}
