import AVFAudio
import Speech

/// Audio for the transcriber, already converted to its format, plus a loudness level per buffer.
nonisolated struct AudioStreams: Sendable {
    let audio: AsyncStream<AnalyzerInput>
    let levels: AsyncStream<Float>
}

nonisolated enum AudioSourceError: Error {
    case noInputDevice
    case unsupportedFormat
    case cannotStart(Error)
}

/// Where a voice note's audio comes from: the microphone, or a file in debug builds.
nonisolated protocol AudioSource: AnyObject, Sendable {
    /// Starts producing audio converted to `format`. The streams end when `stop()` is called.
    func start(convertingTo format: AVAudioFormat) throws -> AudioStreams
    func stop()
}

nonisolated enum AudioConversion {
    /// Converts one buffer. The converter keeps its state between calls, so successive buffers
    /// join up without clicks.
    static func convert(_ buffer: AVAudioPCMBuffer, with converter: AVAudioConverter, to format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let ratio = format.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 32
        guard let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return nil }
        nonisolated(unsafe) var supplied = false
        nonisolated(unsafe) let input = buffer
        var error: NSError?
        let status = converter.convert(to: output, error: &error) { _, inputStatus in
            if supplied {
                inputStatus.pointee = .noDataNow
                return nil
            }
            supplied = true
            inputStatus.pointee = .haveData
            return input
        }
        guard status != .error, output.frameLength > 0 else { return nil }
        return output
    }
}
