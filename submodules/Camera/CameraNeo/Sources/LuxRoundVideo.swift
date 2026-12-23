import Foundation
import AVFoundation
import CoreMedia
import CoreVideo
import SwiftSignalKit
import LuxVoice

/// What the user chose for video messages. It is read when a recorder is made, so nothing changes in the middle of
/// a recording.
public struct LuxRoundVideo: Equatable {
    /// The side of the picture in pixels, an even number.
    public let side: Int
    /// Bits of the picture per second.
    public let bitrate: Int
    /// Who speaks in it, see `LuxVoiceChanger`. Zero is the user's own voice.
    public let voice: Int
    public let fps: Int
    /// The picture keeps its corners: it goes as an ordinary video.
    public let isSquare: Bool
    /// Whether the phone may steady the picture.
    public let isSteady: Bool
    /// The same person speaks after a pause as before it.
    let speaker: LuxSoundChanger?

    public init(side: Int, bitrate: Int, voice: Int, fps: Int, isSquare: Bool, isSteady: Bool) {
        self.side = side
        self.bitrate = bitrate
        self.voice = voice
        self.fps = fps
        self.isSquare = isSquare
        self.isSteady = isSteady
        self.speaker = voice == 0 ? nil : LuxSoundChanger(voice: voice)
    }

    public static let current = Atomic<LuxRoundVideo>(value: LuxRoundVideo(side: 480, bitrate: 1_200_000, voice: 0, fps: 30, isSquare: false, isSteady: true))

    public func withVoice(_ voice: Int) -> LuxRoundVideo {
        return LuxRoundVideo(side: self.side, bitrate: self.bitrate, voice: voice, fps: self.fps, isSquare: self.isSquare, isSteady: self.isSteady)
    }

    /// Two cameras at once give neither large pictures nor sixty frames, so then only one of them works at a time.
    var needsWholeCamera: Bool {
        return self.side > 720 || self.fps > 30
    }

    /// Whether the phone steadies the picture that goes into the recording now.
    public static let isStabilized = Atomic<Bool>(value: false)
}

private struct LuxCaptureCandidate {
    let format: AVCaptureDevice.Format
    let short: Int
    let area: Int
    let hasFps: Bool
    let isSteady: Bool
    let isWide: Bool
    let maximumFps: Double
}

/// The smallest picture of the camera that has every pixel the video needs, with its frames per second where the camera
/// can do them.
func luxCaptureFormat(for device: AVCaptureDevice, video: LuxRoundVideo) -> AVCaptureDevice.Format? {
    let isFront = device.position == .front
    let candidates = device.formats.compactMap { format -> LuxCaptureCandidate? in
        let subtype = CMFormatDescriptionGetMediaSubType(format.formatDescription)
        guard subtype == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange || subtype == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange else {
            return nil
        }
        let dimensions = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
        let width = Int(dimensions.width)
        let height = Int(dimensions.height)
        let isWide = width * 9 == height * 16
        // The rear camera is shown as 16:9. The front one sees more in 4:3, which only its photo formats have beyond 1440.
        guard isWide || (isFront && width * 3 == height * 4 && height <= 1440) else {
            return nil
        }
        let ranges = format.videoSupportedFrameRateRanges
        guard ranges.contains(where: { $0.minFrameRate <= 30.0 && $0.maxFrameRate >= 30.0 }) else {
            return nil
        }
        return LuxCaptureCandidate(
            format: format,
            short: min(width, height),
            area: width * height,
            hasFps: ranges.contains(where: { $0.minFrameRate <= Double(video.fps) && $0.maxFrameRate >= Double(video.fps) }),
            isSteady: format.isVideoStabilizationModeSupported(.standard),
            isWide: isWide,
            maximumFps: ranges.map(\.maxFrameRate).max() ?? 0.0
        )
    }
    let best = candidates.min { lhs, rhs in
        let lhsIsEnough = lhs.short >= video.side
        let rhsIsEnough = rhs.short >= video.side
        if lhsIsEnough != rhsIsEnough {
            return lhsIsEnough
        }
        if !lhsIsEnough && lhs.short != rhs.short {
            return lhs.short > rhs.short
        }
        if lhs.hasFps != rhs.hasFps {
            return lhs.hasFps
        }
        if video.isSteady && lhs.isSteady != rhs.isSteady {
            return lhs.isSteady
        }
        if isFront && lhs.isWide != rhs.isWide {
            return !lhs.isWide
        }
        if lhs.area != rhs.area {
            return lhs.area < rhs.area
        }
        return lhs.maximumFps < rhs.maximumFps
    }
    return best?.format
}

/// Sixty frames where they are wanted and the camera has them in the format it works in now.
func luxFrameRate(of device: AVCaptureDevice, video: LuxRoundVideo) -> Double {
    let fps = Double(video.fps)
    let hasFps = device.activeFormat.videoSupportedFrameRateRanges.contains(where: { $0.minFrameRate <= fps && $0.maxFrameRate >= fps })
    return hasFps ? fps : roundVideoCaptureFrameRate
}
