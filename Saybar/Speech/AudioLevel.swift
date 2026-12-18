import AVFAudio
import Foundation

/// Loudness of an audio buffer, mapped to 0…1 on a decibel scale for the waveform.
nonisolated enum AudioLevel {
    static let floorDecibels: Float = -50
    static let ceilingDecibels: Float = -10

    static func normalized(rms: Float) -> Float {
        guard rms > 0 else { return 0 }
        let decibels = 20 * log10(rms)
        return min(1, max(0, (decibels - floorDecibels) / (ceilingDecibels - floorDecibels)))
    }

    static func rms(_ samples: UnsafeBufferPointer<Float>) -> Float {
        guard !samples.isEmpty else { return 0 }
        var sum: Float = 0
        for sample in samples {
            sum += sample * sample
        }
        return (sum / Float(samples.count)).squareRoot()
    }

    /// Level of the first channel of a float buffer; 0 for other sample formats.
    static func level(of buffer: AVAudioPCMBuffer) -> Float {
        guard let channel = buffer.floatChannelData?[0] else { return 0 }
        return normalized(rms: rms(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength))))
    }
}
