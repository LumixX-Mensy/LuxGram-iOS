import Foundation
import AVFoundation

public final class LuxVoicePitch {
    public static func process(inputURL: URL, outputURL: URL, pitchShift: Float, completion: @escaping (Bool) -> Void) {
        guard pitchShift != 1.0 else {
            try? FileManager.default.copyItem(at: inputURL, to: outputURL)
            completion(true)
            return
        }

        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        let pitchUnit = AVAudioUnitTimePitch()
        pitchUnit.pitch = (pitchShift - 1.0) * 1200.0

        engine.attach(player)
        engine.attach(pitchUnit)
        engine.connect(player, to: pitchUnit, format: nil)
        engine.connect(pitchUnit, to: engine.mainMixerNode, format: nil)

        guard let file = try? AVAudioFile(forReading: inputURL) else {
            completion(false)
            return
        }

        let format = file.processingFormat
        let frameCount = AVAudioFrameCount(file.length)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else {
            completion(false)
            return
        }

        do {
            try file.read(into: buffer)
        } catch {
            completion(false)
            return
        }

        guard let outputFile = try? AVAudioFile(forWriting: outputURL, settings: file.fileFormat.settings) else {
            completion(false)
            return
        }

        engine.mainMixerNode.installTap(onBus: 0, bufferSize: 4096, format: format) { tapBuffer, _ in
            try? outputFile.write(from: tapBuffer)
        }

        do {
            try engine.start()
            player.scheduleBuffer(buffer, completionHandler: {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    engine.mainMixerNode.removeTap(onBus: 0)
                    engine.stop()
                    completion(true)
                }
            })
            player.play()
        } catch {
            completion(false)
        }
    }
}
