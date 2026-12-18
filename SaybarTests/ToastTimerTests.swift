import Foundation
import Testing
@testable import Saybar

struct ToastTimerTests {
    let start = Date(timeIntervalSince1970: 1_000)

    @Test func drainsOverItsDuration() {
        let timer = ToastTimer(duration: 5, start: start)
        #expect(timer.fractionRemaining(at: start) == 1)
        #expect(timer.fractionRemaining(at: start.addingTimeInterval(2.5)) == 0.5)
        #expect(timer.fractionRemaining(at: start.addingTimeInterval(5)) == 0)
        #expect(timer.isExpired(at: start.addingTimeInterval(5)))
        #expect(!timer.isExpired(at: start.addingTimeInterval(4.9)))
    }

    @Test func neverGoesBelowZero() {
        let timer = ToastTimer(duration: 3, start: start)
        #expect(timer.remaining(at: start.addingTimeInterval(60)) == 0)
        #expect(timer.fractionRemaining(at: start.addingTimeInterval(60)) == 0)
    }

    @Test func pauseHoldsTimeStill() {
        var timer = ToastTimer(duration: 5, start: start)
        timer.pause(at: start.addingTimeInterval(1))
        #expect(timer.isPaused)
        #expect(timer.remaining(at: start.addingTimeInterval(1)) == 4)
        #expect(timer.remaining(at: start.addingTimeInterval(30)) == 4)
    }

    @Test func resumeContinuesFromWhereItPaused() {
        var timer = ToastTimer(duration: 5, start: start)
        timer.pause(at: start.addingTimeInterval(1))
        timer.resume(at: start.addingTimeInterval(10))
        #expect(!timer.isPaused)
        #expect(timer.remaining(at: start.addingTimeInterval(12)) == 2)
        #expect(timer.isExpired(at: start.addingTimeInterval(14)))
    }

    @Test func repeatedPauseAndResumeAreHarmless() {
        var timer = ToastTimer(duration: 8, start: start)
        timer.pause(at: start.addingTimeInterval(2))
        timer.pause(at: start.addingTimeInterval(5))
        timer.resume(at: start.addingTimeInterval(6))
        timer.resume(at: start.addingTimeInterval(7))
        #expect(timer.remaining(at: start.addingTimeInterval(6)) == 6)
    }
}
