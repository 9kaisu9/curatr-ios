import XCTest
@testable import Curatr

final class VoiceEntryRecordingClockTests: XCTestCase {
    func testElapsedTextReadsMinutesAndSeconds() {
        XCTAssertEqual(VoiceEntryRecordingClock.elapsedText(0), "0:00")
        XCTAssertEqual(VoiceEntryRecordingClock.elapsedText(42.7), "0:42")
        XCTAssertEqual(VoiceEntryRecordingClock.elapsedText(65), "1:05")
    }

    func testNoCountdownBeforeTheLastTenSeconds() {
        XCTAssertNil(VoiceEntryRecordingClock.countdown(elapsed: 0))
        XCTAssertNil(VoiceEntryRecordingClock.countdown(elapsed: 109.9))
    }

    func testCountdownRoundsTheSecondsLeftUp() {
        XCTAssertEqual(VoiceEntryRecordingClock.countdown(elapsed: 110), 10)
        XCTAssertEqual(VoiceEntryRecordingClock.countdown(elapsed: 112.5), 8)
        XCTAssertEqual(VoiceEntryRecordingClock.countdown(elapsed: 119.9), 1)
    }

    func testRecordingStopsAtTwoMinutes() {
        XCTAssertFalse(VoiceEntryRecordingClock.hasReachedLimit(elapsed: 119.9))
        XCTAssertTrue(VoiceEntryRecordingClock.hasReachedLimit(elapsed: 120))
    }

    func testLevelMapsDecibelsOntoZeroToOne() {
        XCTAssertEqual(VoiceEntryRecordingClock.level(fromDecibels: -160), 0)
        XCTAssertEqual(VoiceEntryRecordingClock.level(fromDecibels: -50), 0)
        XCTAssertEqual(VoiceEntryRecordingClock.level(fromDecibels: -25), 0.5, accuracy: 0.001)
        XCTAssertEqual(VoiceEntryRecordingClock.level(fromDecibels: 0), 1)
        XCTAssertEqual(VoiceEntryRecordingClock.level(fromDecibels: 3), 1)
    }
}
