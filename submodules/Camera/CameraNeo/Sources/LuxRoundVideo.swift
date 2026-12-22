import Foundation
import SwiftSignalKit

/// What the user chose for video messages. It is read when a recorder is made, so nothing changes in the middle of
/// a recording.
public struct LuxRoundVideo: Equatable {
    /// The side of the square picture in pixels, a multiple of sixteen.
    public let side: Int
    /// Bits of the picture per second.
    public let bitrate: Int

    public init(side: Int, bitrate: Int) {
        self.side = side
        self.bitrate = bitrate
    }

    public static let current = Atomic<LuxRoundVideo>(value: LuxRoundVideo(side: 480, bitrate: 1_200_000))

    /// Whether the phone steadies the picture that goes into the recording now.
    public static let isStabilized = Atomic<Bool>(value: false)
}
