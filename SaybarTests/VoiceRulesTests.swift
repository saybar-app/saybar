import Foundation
import Testing
@testable import Saybar

struct SpeechLocaleTests {
    let supported = ["en_US", "en_GB", "en_IN", "en_AU", "fr_FR", "de_DE"].map(Locale.init(identifier:))

    @Test func usesTheUsersEnglishVariant() {
        #expect(SpeechLocale.choose(current: Locale(identifier: "en_IN"), supported: supported).identifier == "en_IN")
        #expect(SpeechLocale.choose(current: Locale(identifier: "en_GB"), supported: supported).identifier == "en_GB")
    }

    @Test func staysInEnglishForOtherLanguages() {
        #expect(SpeechLocale.choose(current: Locale(identifier: "fr_FR"), supported: supported).identifier == "en_US")
        #expect(SpeechLocale.choose(current: Locale(identifier: "de_DE"), supported: supported).identifier == "en_US")
    }

    @Test func fallsBackToUSEnglishForAnUnsupportedRegion() {
        #expect(SpeechLocale.choose(current: Locale(identifier: "en_KE"), supported: supported).identifier == "en_US")
    }
}

struct RecordingPolicyTests {
    let start = Date(timeIntervalSince1970: 1_000)

    func at(_ seconds: Double) -> Date {
        start.addingTimeInterval(seconds)
    }

    @Test func aVeryShortHoldIsDiscarded() {
        #expect(RecordingPolicy.isAccidentalHold(duration: 0.2))
        #expect(!RecordingPolicy.isAccidentalHold(duration: 0.6))
    }

    @Test func onceThereAreWordsOnlyNewWordsKeepATapRecordingGoing() {
        var clock = RecordingClock(startedAt: start, isTapMode: true)
        clock.heardWords(at: at(1))
        // Music or a video keeps the level up, but nothing new is recognised.
        for time in stride(from: 1.2, through: 3.0, by: 0.2) {
            clock.heardAudio(level: 0.9, at: at(time))
        }
        #expect(!clock.shouldStop(at: at(2.9)))
        #expect(clock.shouldStop(at: at(3.0)))
    }

    @Test func beforeAnyWordsLoudAudioCountsAsSpeech() {
        var clock = RecordingClock(startedAt: start, isTapMode: true)
        clock.heardAudio(level: 0.9, at: at(1.5))
        #expect(!clock.shouldStop(at: at(3.0)))
        #expect(clock.shouldStop(at: at(3.5)))
    }

    @Test func quietAudioNeverCountsAsSpeech() {
        var clock = RecordingClock(startedAt: start, isTapMode: true)
        clock.heardAudio(level: 0.1, at: at(1.5))
        #expect(clock.shouldStop(at: at(2.0)))
    }

    @Test func holdModeIgnoresSilence() {
        var clock = RecordingClock(startedAt: start, isTapMode: false)
        clock.heardWords(at: at(1))
        #expect(!clock.shouldStop(at: at(30)))
    }

    @Test func tapRecordingsEndAfterNinetySeconds() {
        var clock = RecordingClock(startedAt: start, isTapMode: true)
        clock.heardWords(at: at(89.5))
        #expect(!clock.shouldStop(at: at(89.9)))
        #expect(clock.shouldStop(at: at(RecordingPolicy.tapModeLimit)))
    }

    @Test func holdRecordingsEndAtTheFiveMinuteSafetyLimit() {
        var clock = RecordingClock(startedAt: start, isTapMode: false)
        clock.heardWords(at: at(299))
        #expect(!clock.shouldStop(at: at(120)))
        #expect(clock.shouldStop(at: at(RecordingPolicy.maximumDuration)))
    }

    @Test func elapsedTimeShowsPastThirtySecondsInTapMode() {
        let tap = RecordingClock(startedAt: start, isTapMode: true)
        #expect(tap.elapsedToShow(at: at(29)) == nil)
        #expect(tap.elapsedToShow(at: at(42.6)) == 42)
        let hold = RecordingClock(startedAt: start, isTapMode: false)
        #expect(hold.elapsedToShow(at: at(42)) == nil)
    }
}

struct AudioLevelTests {
    @Test func silenceIsZeroAndFullScaleIsOne() {
        #expect(AudioLevel.normalized(rms: 0) == 0)
        #expect(AudioLevel.normalized(rms: 1) == 1)
    }

    @Test func mapsDecibelsLinearlyBetweenFloorAndCeiling() {
        let midpoint = (AudioLevel.floorDecibels + AudioLevel.ceilingDecibels) / 2
        let rms = pow(10, midpoint / 20)
        #expect(abs(AudioLevel.normalized(rms: rms) - 0.5) < 0.001)
        #expect(AudioLevel.normalized(rms: pow(10, (AudioLevel.floorDecibels - 10) / 20)) == 0)
    }

    @Test func rmsOfASquareWaveIsItsAmplitude() {
        let samples: [Float] = [0.5, -0.5, 0.5, -0.5]
        let rms = samples.withUnsafeBufferPointer(AudioLevel.rms)
        #expect(abs(rms - 0.5) < 0.0001)
    }
}

struct KeyCapTests {
    @Test func theVoiceShortcutShowsControlOptionAndSpace() {
        #expect(KeyCombo.voiceNote.modifierGlyphs == ["⌃", "⌥"])
        #expect(KeyCombo.voiceNote.keyGlyph == nil)
        #expect(KeyCombo.typedNote.keyGlyph == "N")
    }
}
