import Foundation
import UIKit
import AVFoundation
import Photos
import SwiftSignalKit
import Display
import TelegramCore
import TelegramPresentationData
import AccountContext
import LegacyComponents
import LegacyMediaPickerUI
import UndoUI

extension MediaPickerScreenImpl {
    /// The chosen thing, when it is one video of the gallery and nothing else.
    func luxOnlyVideo() -> PHAsset? {
        guard let selected = self.interaction?.selectionState?.selectedItems(), selected.count == 1, let asset = (selected.first as? TGMediaAsset)?.backingAsset, asset.mediaType == .video else {
            return nil
        }
        return asset
    }

    func luxSendRound(_ asset: PHAsset) {
        guard let preparedCompletion = self.preparedCompletion, self.luxRoundDisposable == nil else {
            return
        }
        let strings = self.context.sharedContext.currentPresentationData.with { $0 }.strings
        self.luxTell(luxString(strings, en: "Making a round video…", ru: "Делаю кружочек…"))
        self.luxRoundDisposable = (luxRoundVideo(context: self.context, asset: asset)
        |> deliverOnMainQueue).startStrict(next: { [weak self] media in
            guard let self else {
                return
            }
            self.luxRoundDisposable = nil
            guard let media else {
                self.luxTell(luxString(strings, en: "This video can't be made round.", ru: "Из этого видео кружочек не получился."))
                return
            }
            let message = LegacyAssetPickerEnqueueMessage(message: .message(text: "", attributes: [], inlineStickers: [:], mediaReference: .standalone(media: media), threadId: nil, replyToMessageId: nil, replyToStoryId: nil, localGroupingKey: nil, correlationId: nil, bubbleUpEmojiOrStickersets: []), uniqueId: nil, isFile: false)
            preparedCompletion(true, .single([message]), 1, false, nil, nil, { _ in
                return nil
            }, { [weak self] in
                self?.dismiss(animated: true)
            })
        })
    }

    private func luxTell(_ text: String) {
        let presentationData = self.context.sharedContext.currentPresentationData.with { $0 }
        self.present(UndoOverlayController(presentationData: presentationData, content: .info(title: nil, text: text, timeout: nil, customUndoText: nil), elevatedLayout: false, action: { _ in
            return false
        }), in: .current)
    }
}

/// Makes a video message out of a video of the gallery: the middle of the picture, no more than a minute. Nil when it did not work.
func luxRoundVideo(context: AccountContext, asset: PHAsset) -> Signal<EngineRawMedia?, NoError> {
    return Signal { subscriber in
        let queue = DispatchQueue(label: "luxgram.round")
        let session = Atomic<AVAssetExportSession?>(value: nil)
        let isCancelled = Atomic<Bool>(value: false)

        let options = PHVideoRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .highQualityFormat
        let request = PHImageManager.default().requestAVAsset(forVideo: asset, options: options, resultHandler: { video, _, _ in
            queue.async {
                guard let video, let track = video.tracks(withMediaType: .video).first, track.naturalSize.width > 0.0, track.naturalSize.height > 0.0 else {
                    subscriber.putNext(nil)
                    subscriber.putCompletion()
                    return
                }
                let length = CMTimeMinimum(video.duration, CMTime(seconds: 60.0, preferredTimescale: 600))

                // Telegram keeps a circle only up to a certain weight, so the next attempt is always a lighter one.
                let attempts: [(side: CGFloat, preset: String)] = [
                    (CGFloat(LuxSettings.circleSide), AVAssetExportPreset1280x720),
                    (480.0, AVAssetExportPreset640x480),
                    (384.0, AVAssetExportPresetMediumQuality)
                ]
                func attempt(_ index: Int) {
                    if isCancelled.with({ $0 }) {
                        return
                    }
                    guard index < attempts.count else {
                        subscriber.putNext(nil)
                        subscriber.putCompletion()
                        return
                    }
                    let (side, preset) = attempts[index]
                    guard let export = AVAssetExportSession(asset: video, presetName: preset) else {
                        attempt(index + 1)
                        return
                    }
                    let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("lux-round-\(UUID().uuidString).mp4")
                    export.outputURL = url
                    export.outputFileType = .mp4
                    export.shouldOptimizeForNetworkUse = true
                    export.timeRange = CMTimeRange(start: .zero, duration: length)
                    export.videoComposition = luxSquare(track: track, duration: video.duration, side: side)
                    // The place and the day of the shooting stay on the phone.
                    export.metadata = []
                    export.metadataItemFilter = .forSharing()
                    let _ = session.swap(export)
                    export.exportAsynchronously(completionHandler: {
                        queue.async {
                            defer {
                                let _ = try? FileManager.default.removeItem(at: url)
                            }
                            guard export.status == .completed, let data = try? Data(contentsOf: url), !data.isEmpty, Int64(data.count) <= LuxSettings.circleBytes else {
                                attempt(index + 1)
                                return
                            }
                            subscriber.putNext(luxRoundFile(context: context, url: url, data: data, side: side, duration: length.seconds))
                            subscriber.putCompletion()
                        }
                    })
                }
                attempt(0)
            }
        })
        return ActionDisposable {
            let _ = isCancelled.swap(true)
            PHImageManager.default().cancelImageRequest(request)
            session.with({ $0 })?.cancelExport()
        }
    }
}

/// The middle of the picture as a square, turned the way it was shot.
private func luxSquare(track: AVAssetTrack, duration: CMTime, side: CGFloat) -> AVVideoComposition {
    let turned = CGRect(origin: CGPoint(), size: track.naturalSize).applying(track.preferredTransform)
    let shortest = min(turned.width, turned.height)
    let scale = side / shortest
    let transform = track.preferredTransform
        .concatenating(CGAffineTransform(translationX: -turned.minX - (turned.width - shortest) / 2.0, y: -turned.minY - (turned.height - shortest) / 2.0))
        .concatenating(CGAffineTransform(scaleX: scale, y: scale))

    let layer = AVMutableVideoCompositionLayerInstruction(assetTrack: track)
    layer.setTransform(transform, at: .zero)
    let instruction = AVMutableVideoCompositionInstruction()
    instruction.timeRange = CMTimeRange(start: .zero, duration: duration)
    instruction.layerInstructions = [layer]

    let composition = AVMutableVideoComposition()
    composition.renderSize = CGSize(width: side, height: side)
    composition.frameDuration = CMTime(value: 1, timescale: 30)
    composition.instructions = [instruction]
    return composition
}

private func luxRoundFile(context: AccountContext, url: URL, data: Data, side: CGFloat, duration: Double) -> EngineRawMedia {
    var previews: [TelegramMediaImageRepresentation] = []
    let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
    generator.maximumSize = CGSize(width: 320.0, height: 320.0)
    if let image = try? generator.copyCGImage(at: .zero, actualTime: nil), let preview = UIImage(cgImage: image).jpegData(compressionQuality: 0.4) {
        let resource = LocalFileMediaResource(fileId: Int64.random(in: Int64.min ... Int64.max))
        context.engine.resources.storeResourceData(id: EngineMediaResource.Id(resource.id), data: preview, synchronous: true)
        previews.append(TelegramMediaImageRepresentation(dimensions: PixelDimensions(width: Int32(image.width), height: Int32(image.height)), resource: resource, progressiveSizes: [], immediateThumbnailData: nil, hasVideo: false, isPersonal: false))
    }
    let resource = LocalFileMediaResource(fileId: Int64.random(in: Int64.min ... Int64.max), size: Int64(data.count))
    context.engine.resources.storeResourceData(id: EngineMediaResource.Id(resource.id), data: data, synchronous: true)
    return TelegramMediaFile(
        fileId: EngineMedia.Id(namespace: Namespaces.Media.LocalFile, id: Int64.random(in: Int64.min ... Int64.max)),
        partialReference: nil,
        resource: resource,
        previewRepresentations: previews,
        videoThumbnails: [],
        immediateThumbnailData: nil,
        mimeType: "video/mp4",
        size: Int64(data.count),
        attributes: [
            .FileName(fileName: "video.mp4"),
            .Video(duration: duration, size: PixelDimensions(width: Int32(side), height: Int32(side)), flags: [.instantRoundVideo], preloadSize: nil, coverTime: nil, videoCodec: nil)
        ],
        alternativeRepresentations: []
    )
}
