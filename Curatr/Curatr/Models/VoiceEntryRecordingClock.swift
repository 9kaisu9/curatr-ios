import Foundation

/// The timing rules a Voice Entry recording runs to: it stops itself at two minutes — transcription
/// is billed by the minute, and a forgotten recording shouldn't run on — counting the last ten
/// seconds down first, and it turns the microphone's level into a 0–1 bar height for the waveform.
enum VoiceEntryRecordingClock {
    static let maxDuration: TimeInterval = 120
    static let countdownLength: TimeInterval = 10
    /// The quietest level the waveform tells apart from silence; anything below draws flat.
    static let floorDecibels: Float = -50

    /// "1:05" for 65 seconds in.
    static func elapsedText(_ elapsed: TimeInterval) -> String {
        let seconds = Int(elapsed)
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    /// Whole seconds left before the recording stops itself, rounded up — `nil` until the last
    /// `countdownLength` seconds.
    static func countdown(elapsed: TimeInterval) -> Int? {
        let remaining = maxDuration - elapsed
        guard remaining <= countdownLength, remaining > 0 else { return nil }
        return Int(remaining.rounded(.up))
    }

    static func hasReachedLimit(elapsed: TimeInterval) -> Bool {
        elapsed >= maxDuration
    }

    /// `AVAudioRecorder`'s average power (dBFS, 0 at full scale) as a bar height: linear between
    /// `floorDecibels` and 0, clamped to 0–1.
    static func level(fromDecibels decibels: Float) -> Double {
        Double(min(max((decibels - floorDecibels) / -floorDecibels, 0), 1))
    }
}
