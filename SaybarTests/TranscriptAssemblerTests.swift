import Testing
@testable import Saybar

struct TranscriptAssemblerTests {
    @Test func volatileResultsReplaceEachOther() {
        var transcript = TranscriptAssembler()
        transcript.apply("Buy a", isFinal: false)
        transcript.apply("Buy a tripod", isFinal: false)
        #expect(transcript.display == "Buy a tripod")
        #expect(transcript.finalized.isEmpty)
    }

    @Test func finalResultsAppendAndClearTheGuess() {
        var transcript = TranscriptAssembler()
        transcript.apply("Buy a tripod", isFinal: false)
        transcript.apply("Buy a tripod.", isFinal: true)
        transcript.apply("Before the trip", isFinal: false)
        #expect(transcript.finalized == "Buy a tripod.")
        #expect(transcript.display == "Buy a tripod. Before the trip")
        transcript.apply(" Before the trip.", isFinal: true)
        #expect(transcript.volatile.isEmpty)
        #expect(transcript.textToSave == "Buy a tripod. Before the trip.")
    }

    @Test func joinsWithOneSpaceAndKeepsPunctuationTight() {
        #expect(TranscriptAssembler.join("Hello", "world") == "Hello world")
        #expect(TranscriptAssembler.join("Hello ", "world") == "Hello world")
        #expect(TranscriptAssembler.join("Hello", " world") == "Hello world")
        #expect(TranscriptAssembler.join("Hello", ", world") == "Hello, world")
        #expect(TranscriptAssembler.join("", "world") == "world")
        #expect(TranscriptAssembler.join("Hello", "") == "Hello")
    }

    @Test func savesWhatWasHeardIfNothingWasFinalised() {
        var transcript = TranscriptAssembler()
        transcript.apply("call the dentist", isFinal: false)
        #expect(transcript.textToSave == "call the dentist")
    }

    @Test func aLeftoverGuessIsSavedWhenFinishingFails() {
        // Finalising threw or timed out: the last words never became final. Keep them anyway.
        var transcript = TranscriptAssembler()
        transcript.apply("Work on the orbit application", isFinal: true)
        transcript.apply("and then the Lumen", isFinal: false)
        #expect(transcript.textToSave == "Work on the orbit application and then the Lumen")
        #expect(transcript.hasUnfinalisedTail)
    }

    @Test func aCompleteTranscriptHasNoTail() {
        var transcript = TranscriptAssembler()
        transcript.apply("Book the train tickets.", isFinal: true)
        #expect(!transcript.hasUnfinalisedTail)
    }

    @Test func emptyTranscriptIsEmpty() {
        var transcript = TranscriptAssembler()
        #expect(transcript.isEmpty)
        transcript.apply("   ", isFinal: true)
        #expect(transcript.isEmpty)
        #expect(transcript.textToSave.isEmpty)
    }

    @Test func keepsWordingExactlyAsRecognised() {
        var transcript = TranscriptAssembler()
        transcript.apply("Remind me: iOS 26 — not 25!", isFinal: true)
        #expect(transcript.textToSave == "Remind me: iOS 26 — not 25!")
    }
}
