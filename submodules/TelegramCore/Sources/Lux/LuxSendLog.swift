import Foundation
import SwiftSignalKit

/// What happened to the last files that were sent: times, sizes and answers of the server, never a chat, a name or a text.
/// It stays in memory and is shown only to the user, in the check of the settings.
public enum LuxSendLog {
    public struct Event {
        public let date: Date
        public let en: String
        public let ru: String
    }

    private static let list = Atomic<[Event]>(value: [])
    private static let limit = 14

    static func add(en: String, ru: String) {
        let event = Event(date: Date(), en: en, ru: ru)
        let _ = LuxSendLog.list.modify { list in
            return Array((list + [event]).suffix(LuxSendLog.limit))
        }
        Logger.shared.log("LuxSendLog", en)
    }

    public static var events: [Event] {
        return LuxSendLog.list.with { $0 }
    }
}

/// How long one part of a file takes over each of the two network modules, nil when nothing came back.
public struct LuxSendingReport {
    public let currentIsNew: Bool
    public let current: Double?
    public let other: Double?
    public let hasOther: Bool
    public let waitingCount: Int
}

private func luxTimeOfPart(_ worker: Signal<Download, NoError>) -> Signal<Double?, NoError> {
    return worker
    |> take(1)
    |> mapToSignal { download -> Signal<Double?, NoError> in
        // Nothing of the user's: random bytes, which the server forgets by itself.
        var data = Data(count: 128 * 1024)
        data.withUnsafeMutableBytes { bytes -> Void in
            arc4random_buf(bytes.baseAddress!, bytes.count)
        }
        let part = download.uploadPart(fileId: Int64.random(in: Int64.min ... Int64.max), index: 0, data: data, asBigPart: false)
        return Signal { subscriber in
            let start = CFAbsoluteTimeGetCurrent()
            return part.start(error: { _ in
                subscriber.putNext(nil)
                subscriber.putCompletion()
            }, completed: {
                subscriber.putNext(CFAbsoluteTimeGetCurrent() - start)
                subscriber.putCompletion()
            })
        }
    }
    |> timeout(20.0, queue: Queue.concurrentDefaultQueue(), alternate: .single(nil))
}

/// Sends a small piece of random bytes over both network modules, to find out which one doesn't let files through.
public func luxSendingReport(engine: TelegramEngine) -> Signal<LuxSendingReport, NoError> {
    let account = engine.account
    let network = account.network
    let hasOther = network.luxHasOtherModule
    let other: Signal<Double?, NoError> = hasOther ? luxTimeOfPart(network.luxSpareUpload(tag: nil, otherModule: true)) : .single(nil)
    let waiting = account.pendingMessageManager.pendingMessageCount
    |> take(1)
    |> map { counts -> Int in
        return counts.values.reduce(0, +)
    }
    return combineLatest(luxTimeOfPart(network.luxSpareUpload(tag: nil, otherModule: false)), other, waiting)
    |> take(1)
    |> map { current, other, waiting -> LuxSendingReport in
        return LuxSendingReport(currentIsNew: network.engineKind == .rust, current: current, other: other, hasOther: hasOther, waitingCount: waiting)
    }
}
