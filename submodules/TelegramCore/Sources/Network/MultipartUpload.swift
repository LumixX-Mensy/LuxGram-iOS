import Foundation
import Postbox
internal import TelegramApi
import SwiftSignalKit
import MtProtoKit
import CryptoUtils
import ManagedFile

private typealias SignalKitTimer = SwiftSignalKit.Timer


struct UploadPart {
    let fileId: Int64
    let index: Int
    let data: Data
    let bigTotalParts: Int?
    let bigPart: Bool
}

private func md5(_ data: Data) -> Data {
    return data.withUnsafeBytes { rawBytes -> Data in
        let bytes = rawBytes.baseAddress!
        return CryptoMD5(bytes, Int32(data.count))
    }
}

final class MultipartUploadState {
    let aesKey: Data
    var aesIv: Data
    var effectiveSize: Int64 = 0
    
    init(encryptionKey: SecretFileEncryptionKey?) {
        if let encryptionKey = encryptionKey {
            self.aesKey = encryptionKey.aesKey
            self.aesIv = encryptionKey.aesIv
        } else {
            self.aesKey = Data()
            self.aesIv = Data()
        }
    }
    
    func transformHeader(data: Data) -> Data {
        assert(self.aesKey.isEmpty)
        self.effectiveSize += Int64(data.count)
        return data
    }
    
    func transform(data: Data) -> Data {
        if self.aesKey.count != 0 {
            var encryptedData = data
            var paddingSize = 0
            while (encryptedData.count + paddingSize) % 16 != 0 {
                paddingSize += 1
            }
            if paddingSize != 0 {
                encryptedData.count = encryptedData.count + paddingSize
            }
            let encryptedDataCount = encryptedData.count
            encryptedData.withUnsafeMutableBytes { rawBytes -> Void in
                let bytes = rawBytes.baseAddress!.assumingMemoryBound(to: UInt8.self)
                if paddingSize != 0 {
                    arc4random_buf(bytes.advanced(by: encryptedDataCount - paddingSize), paddingSize)
                }
                self.aesIv.withUnsafeMutableBytes { rawIv -> Void in
                    let iv = rawIv.baseAddress!.assumingMemoryBound(to: UInt8.self)
                    MTAesEncryptBytesInplaceAndModifyIv(bytes, encryptedDataCount, self.aesKey, iv)
                }
            }
            self.effectiveSize += Int64(encryptedData.count)
            return encryptedData
        } else {
            self.effectiveSize += Int64(data.count)
            return data
        }
    }
    
    func finalize() -> Int64 {
        return self.effectiveSize
    }
}

struct MultipartIntermediateResult {
    let id: Int64
    let partCount: Int32
    let md5Digest: String
    let size: Int64
    let bigTotalParts: Int?
}

enum MultipartUploadData {
    case resourceData(MediaResourceData)
    case data(Data)
    /// A file whose notes of the camera are blanked while it is read.
    case cleaned(MediaResourceData, LuxMediaPatches)
    
    var size: Int64 {
        switch self {
        case let .resourceData(data):
            return data.size
        case let .cleaned(_, patches):
            return patches.length
        case let .data(data):
            return Int64(data.count)
        }
    }
    var complete: Bool {
        switch self {
        case let .resourceData(data):
            return data.complete
        case .data, .cleaned:
            return true
        }
    }
}

enum HeaderPartState {
    case notStarted
    case uploading
    case ready
}

/// Which connection carried a file after the shared one was silent: the next files take it at once.
private enum LuxUploadRoute {
    private static let state = Atomic<(attempt: Int, until: Double)>(value: (attempt: 0, until: 0.0))
    
    static func worked(attempt: Int) {
        let _ = LuxUploadRoute.state.swap((attempt: attempt, until: CFAbsoluteTimeGetCurrent() + 30.0 * 60.0))
    }
    
    static var attempt: Int? {
        let state = LuxUploadRoute.state.with { $0 }
        return CFAbsoluteTimeGetCurrent() < state.until ? state.attempt : nil
    }
}

final class MultipartUploadManager {
    var parallelParts: Int
    private let luxKeepsPartSize: Bool
    var defaultPartSize: Int64
    var bigTotalParts: Int?
    var bigParts: Bool
    private let forceNoBigParts: Bool
    private let useLargerParts: Bool
    
    let queue = Queue()
    let fileId: Int64
    
    let dataSignal: Signal<MultipartUploadData, NoError>
    
    var committedOffset: Int64
    let uploadPart: (UploadPart) -> Signal<Void, UploadPartError>
    let progress: (Float) -> Void
    let completed: (MultipartIntermediateResult?) -> Void
    
    var uploadingParts: [Int64: (Int64, Disposable)] = [:]
    var uploadedParts: [Int64: Int64] = [:]
    
    /// A part that is on its way, kept to send it again over another connection.
    private struct LuxSentPart {
        let part: UploadPart
        let size: Int64
        let completed: () -> Void
    }
    
    private var luxSentParts: [Int64: LuxSentPart] = [:]
    /// Opens a connection of its own for this file, used when the shared one stopped answering.
    private let luxOpenSpare: (Int) -> Signal<Download, NoError>
    private let luxUploadSparePart: (Download, UploadPart) -> Signal<Void, UploadPartError>
    /// The server asked to wait: that is no silence.
    private let luxIsWaiting: () -> Bool
    private var luxSpare: Download?
    private var luxStallCount = 0
    private var luxSpareAttempt = 0
    private var luxLastAnswer: Double = 0.0
    private var luxStallTimer: SwiftSignalKit.Timer?
    
    let dataDisposable = MetaDisposable()
    var resourceData: MultipartUploadData?
    
    var headerPartState: HeaderPartState
    let headerSize: () -> Int64
    var heldHeaderLength: Int64 = 0
    var pendingHeaderOffsets: [Int64] = []
    
    let state: MultipartUploadState
    
    init(headerSize: @escaping () -> Int64, data: Signal<MultipartUploadData, NoError>, encryptionKey: SecretFileEncryptionKey?, hintFileSize: Int64?, hintFileIsLarge: Bool, forceNoBigParts: Bool, useLargerParts: Bool, increaseParallelParts: Bool, uploadPart: @escaping (UploadPart) -> Signal<Void, UploadPartError>, luxOpenSpare: @escaping (Int) -> Signal<Download, NoError>, luxUploadSparePart: @escaping (Download, UploadPart) -> Signal<Void, UploadPartError>, luxIsWaiting: @escaping () -> Bool, progress: @escaping (Float) -> Void, completed: @escaping (MultipartIntermediateResult?) -> Void) {
        self.dataSignal = data
        self.luxKeepsPartSize = increaseParallelParts
        self.luxOpenSpare = luxOpenSpare
        self.luxUploadSparePart = luxUploadSparePart
        self.luxIsWaiting = luxIsWaiting
        
        var fileId: Int64 = 0
        arc4random_buf(&fileId, 8)
        self.fileId = fileId
        
        if increaseParallelParts {
            self.parallelParts = 30
        } else {
            self.parallelParts = 3
        }
        
        self.forceNoBigParts = forceNoBigParts
        self.useLargerParts = useLargerParts
        
        self.state = MultipartUploadState(encryptionKey: encryptionKey)
        
        self.committedOffset = 0
        self.uploadPart = uploadPart
        self.progress = progress
        self.completed = completed
        
        self.headerSize = headerSize
        if headerSize() == 0 {
            self.headerPartState = .ready
        } else {
            self.headerPartState = .notStarted
        }
        
        if let hintFileSize = hintFileSize, hintFileSize > 10 * 1024 * 1024, !forceNoBigParts {
            self.defaultPartSize = 512 * 1024
            self.bigTotalParts = Int((hintFileSize / self.defaultPartSize) + (hintFileSize % self.defaultPartSize == 0 ? 0 : 1))
            self.bigParts = true
        } else if hintFileIsLarge, !forceNoBigParts {
            self.defaultPartSize = 512 * 1024
            self.bigTotalParts = nil
            self.bigParts = true
        } else if useLargerParts {
            self.bigParts = false
            self.defaultPartSize = 256 * 1024
            self.bigTotalParts = nil
        } else {
            self.bigParts = false
            self.defaultPartSize = 128 * 1024
            self.bigTotalParts = nil
        }
    }
    
    deinit {
        let uploadingParts = self.uploadingParts
        let dataDisposable = self.dataDisposable
        
        self.queue.async {
            for (_, (_, disposable)) in uploadingParts {
                disposable.dispose()
            }
            dataDisposable.dispose()
        }
    }
    
    func start() {
        self.queue.async { [self] in
            if let attempt = LuxUploadRoute.attempt {
                self.luxTakeSpare(attempt: attempt)
            }
            self.dataDisposable.set((self.dataSignal
            |> deliverOn(self.queue)).startStrict(next: { [weak self] data in
                if let strongSelf = self {
                    strongSelf.resourceData = data
                    strongSelf.checkState()
                }
            }))
            
            let luxStallTimer = SwiftSignalKit.Timer(timeout: 2.0, repeat: true, completion: { [weak self] in
                self?.luxCheckStall()
            }, queue: self.queue)
            self.luxStallTimer = luxStallTimer
            luxStallTimer.start()
        }
    }
    
    func cancel() {
        self.queue.async {
            self.luxStallTimer?.invalidate()
            self.luxStallTimer = nil
            self.luxSentParts.removeAll()
            for (_, (_, disposable)) in self.uploadingParts {
                disposable.dispose()
            }
        }
    }
    
    /// Sends one part and remembers it until the server has it. An error of the connection is not the end of the file.
    private func luxSend(offset: Int64, size: Int64, part: UploadPart, completed: @escaping () -> Void) {
        if self.uploadingParts.isEmpty {
            self.luxLastAnswer = CFAbsoluteTimeGetCurrent()
        }
        self.luxSentParts[offset] = LuxSentPart(part: part, size: size, completed: completed)
        
        let upload: Signal<Void, UploadPartError>
        if let luxSpare = self.luxSpare {
            upload = self.luxUploadSparePart(luxSpare, part)
        } else {
            upload = self.uploadPart(part)
        }
        let signal = luxRepeatedPart(upload, attempt: 1, queue: self.queue)
        |> deliverOn(self.queue)
        self.uploadingParts[offset] = (size, signal.startStrict(error: { [weak self] _ in
            self?.completed(nil)
        }, completed: { [weak self] in
            guard let self else {
                return
            }
            self.luxLastAnswer = CFAbsoluteTimeGetCurrent()
            if self.luxSpare != nil && self.luxStallCount > 0 {
                LuxUploadRoute.worked(attempt: self.luxSpareAttempt)
            }
            self.luxSentParts.removeValue(forKey: offset)
            completed()
        }))
    }
    
    /// One recording whose connection is stuck would hold up every next one in its chat. When the server has been silent
    /// for too long, everything that is on its way goes again over a new connection.
    private func luxCheckStall() {
        if self.uploadingParts.isEmpty {
            return
        }
        let now = CFAbsoluteTimeGetCurrent()
        if self.luxIsWaiting() {
            self.luxLastAnswer = now
            return
        }
        var sentBytes: Int64 = 0
        for (_, (size, _)) in self.uploadingParts {
            sentBytes += size
        }
        // A slow network is no stuck connection: 20 KB in a second is enough to be waited for, 40 KB the first time.
        let speed = self.luxStallCount == 0 ? 40.0 : 20.0
        let limit = max(6.0 + 8.0 * Double(min(self.luxStallCount, 4)), Double(sentBytes) / (speed * 1024.0))
        if now - self.luxLastAnswer < limit {
            return
        }
        self.luxStallCount += 1
        self.luxLastAnswer = now
        Logger.shared.log("MultipartUpload", "no answer for \(Int(limit)) s, \(self.uploadingParts.count) parts go again over a new connection")
        
        LuxSendLog.add(en: "no answer for \(Int(limit)) s, trying another connection", ru: "\(Int(limit)) с без ответа, пробую другое соединение")
        
        self.luxTakeSpare(attempt: self.luxSpareAttempt + 1)
    }
    
    /// Everything that is on its way goes again over another connection. The server takes a part twice without harm.
    private func luxTakeSpare(attempt: Int) {
        self.luxSpareAttempt = attempt
        let _ = (self.luxOpenSpare(attempt)
        |> take(1)
        |> deliverOn(self.queue)).startStandalone(next: { [weak self] download in
            guard let self else {
                return
            }
            self.luxSpare = download
            let sentParts = self.luxSentParts
            for (offset, sentPart) in sentParts {
                self.uploadingParts[offset]?.1.dispose()
                self.luxSend(offset: offset, size: sentPart.size, part: sentPart.part, completed: sentPart.completed)
            }
        })
    }
    
    func checkState() {
        if let resourceData = self.resourceData, !resourceData.complete, !self.bigParts, !self.forceNoBigParts, resourceData.size > 10 * 1024 * 1024, self.uploadedParts.isEmpty, self.uploadingParts.isEmpty {
            self.defaultPartSize = 512 * 1024
            self.bigTotalParts = nil
            self.bigParts = true
            self.committedOffset = 0
        }
        if let resourceData = self.resourceData, resourceData.complete && resourceData.size != 0 {
            if self.committedOffset == 0 && self.uploadedParts.isEmpty && self.uploadingParts.isEmpty {
                if resourceData.size > 10 * 1024 * 1024, !self.forceNoBigParts {
                    self.defaultPartSize = 512 * 1024
                    self.bigTotalParts = Int(resourceData.size / self.defaultPartSize) + (resourceData.size % self.defaultPartSize == 0 ? 0 : 1)
                    self.bigParts = true
                } else {
                    self.bigParts = false
                    if self.useLargerParts {
                        self.defaultPartSize = 256 * 1024
                    } else if self.luxKeepsPartSize {
                        self.defaultPartSize = 16 * 1024
                    } else if resourceData.size <= 1024 * 1024 {
                        self.defaultPartSize = 64 * 1024
                    } else {
                        // A round video: with three parts of 16 KB on their way it took far longer than the network needs.
                        self.defaultPartSize = 128 * 1024
                        self.parallelParts = 8
                    }
                    self.bigTotalParts = nil
                }
            }
        }
        
        var updatedCommittedOffset = false
        for offset in self.uploadedParts.keys.sorted() {
            if offset == self.committedOffset {
                let partSize = self.uploadedParts[offset]!
                self.committedOffset += partSize
                updatedCommittedOffset = true
                let _ = self.uploadedParts.removeValue(forKey: offset)
            }
        }
        if updatedCommittedOffset {
            if let resourceData = self.resourceData, resourceData.complete && resourceData.size != 0 {
                self.progress(Float(self.committedOffset) / Float(resourceData.size))
            }
        }
        
        if let resourceData = self.resourceData, resourceData.complete, self.committedOffset >= resourceData.size {
            switch self.headerPartState {
                case .ready:
                    let effectiveSize = self.state.finalize()
                    let effectivePartCount = Int32(effectiveSize / self.defaultPartSize + (effectiveSize % self.defaultPartSize == 0 ? 0 : 1))
                    var currentBigTotalParts = self.bigTotalParts
                    if self.bigParts {
                        currentBigTotalParts = Int(resourceData.size / self.defaultPartSize) + (resourceData.size % self.defaultPartSize == 0 ? 0 : 1)
                    }
                    self.completed(MultipartIntermediateResult(id: self.fileId, partCount: effectivePartCount, md5Digest: "", size: resourceData.size, bigTotalParts: currentBigTotalParts))
                case .notStarted:
                    let headerLength = self.heldHeaderLength > 0 ? self.heldHeaderLength : self.defaultPartSize
                    var offsets = Array(stride(from: Int64(0), to: min(headerLength, resourceData.size), by: Int(self.defaultPartSize)))
                    if offsets.isEmpty {
                        offsets = [0]
                    }
                    self.pendingHeaderOffsets = offsets
                    self.headerPartState = .uploading
                    self.uploadPendingHeaderParts(resourceData: resourceData)
                case .uploading:
                    self.uploadPendingHeaderParts(resourceData: resourceData)
            }
        } else if let resourceData = self.resourceData, self.state.aesKey.isEmpty || resourceData.complete {
            while uploadingParts.count < self.parallelParts {
                switch self.headerPartState {
                    case .notStarted:
                        if self.committedOffset == 0, !resourceData.complete, resourceData.size > 0 {
                            let headerSize = max(1, self.headerSize())
                            let headerParts = headerSize / self.defaultPartSize + (headerSize % self.defaultPartSize == 0 ? 0 : 1)
                            self.heldHeaderLength = headerParts * self.defaultPartSize
                            self.committedOffset += self.heldHeaderLength
                        }
                    case .ready, .uploading:
                        break
                }
                
                var nextOffset = self.committedOffset
                for (offset, (size, _)) in self.uploadingParts {
                    nextOffset = max(nextOffset, offset + size)
                }
                for (offset, partSize) in self.uploadedParts {
                    nextOffset = max(nextOffset, offset + partSize)
                }
                
                let partOffset = nextOffset
                let partSize = min(resourceData.size - partOffset, self.defaultPartSize)
                
                if nextOffset < resourceData.size && partSize > 0 && (resourceData.complete || partSize == self.defaultPartSize) {
                    let partIndex = Int(partOffset / self.defaultPartSize)
                    if let partData = self.readPart(resourceData: resourceData, offset: partOffset, size: partSize) {
                        let partData = self.state.transform(data: partData)
                        var currentBigTotalParts = self.bigTotalParts
                        if self.bigParts && resourceData.complete && partOffset + partSize == resourceData.size {
                            currentBigTotalParts = Int(resourceData.size / self.defaultPartSize) + (resourceData.size % self.defaultPartSize == 0 ? 0 : 1)
                        }
                        let part = UploadPart(fileId: self.fileId, index: partIndex, data: partData, bigTotalParts: currentBigTotalParts, bigPart: self.bigParts)
                        if partIndex == 0 {
                            switch self.headerPartState {
                                case .notStarted:
                                    self.headerPartState = .uploading
                                case .ready, .uploading:
                                    break
                            }
                        }
                        self.luxSend(offset: partOffset, size: partSize, part: part, completed: { [weak self] in
                            if let strongSelf = self {
                                strongSelf.uploadingParts.removeValue(forKey: partOffset)?.1.dispose()
                                strongSelf.uploadedParts[partOffset] = partSize
                                if partIndex == 0 {
                                    strongSelf.headerPartState = .ready
                                }
                                strongSelf.checkState()
                            }
                        })
                    } else {
                        self.completed(nil)
                        return
                    }
                } else {
                    break
                }
            }
        }
    }
    
    private func readPart(resourceData: MultipartUploadData, offset: Int64, size: Int64) -> Data? {
        switch resourceData {
            case let .resourceData(data):
                guard size > 0, let reader = data.reader() else {
                    return nil
                }
                var partData = Data(count: Int(size))
                let readCount = partData.withUnsafeMutableBytes { bytes -> Int in
                    return reader.read(bytes.baseAddress!, count: Int(size), at: offset)
                }
                return readCount == Int(size) ? partData : nil
            case let .cleaned(data, patches):
                guard size > 0, let reader = data.reader() else {
                    return nil
                }
                var partData = Data(count: Int(size))
                let readCount = partData.withUnsafeMutableBytes { bytes -> Int in
                    return reader.read(bytes.baseAddress!, count: Int(size), at: offset)
                }
                guard readCount == Int(size) else {
                    return nil
                }
                patches.apply(to: &partData, at: offset)
                return partData
            case let .data(data):
                if data.count >= offset + size {
                    return data.subdata(in: Int(offset) ..< Int(offset + size))
                } else {
                    return nil
                }
        }
    }
    
    private func uploadPendingHeaderParts(resourceData: MultipartUploadData) {
        while !self.pendingHeaderOffsets.isEmpty && self.uploadingParts.count < self.parallelParts {
            let partOffset = self.pendingHeaderOffsets.removeFirst()
            let partSize = min(resourceData.size - partOffset, self.defaultPartSize)
            guard let fileData = self.readPart(resourceData: resourceData, offset: partOffset, size: partSize) else {
                self.pendingHeaderOffsets.removeAll()
                self.completed(nil)
                return
            }
            let partData = self.state.transformHeader(data: fileData)
            var currentBigTotalParts: Int? = nil
            if self.bigParts {
                currentBigTotalParts = Int(resourceData.size / self.defaultPartSize) + (resourceData.size % self.defaultPartSize == 0 ? 0 : 1)
            }
            let part = UploadPart(fileId: self.fileId, index: Int(partOffset / self.defaultPartSize), data: partData, bigTotalParts: currentBigTotalParts, bigPart: self.bigParts)
            self.luxSend(offset: partOffset, size: partSize, part: part, completed: { [weak self] in
                if let strongSelf = self {
                    strongSelf.uploadingParts.removeValue(forKey: partOffset)?.1.dispose()
                    if strongSelf.pendingHeaderOffsets.isEmpty && strongSelf.uploadingParts.isEmpty {
                        strongSelf.headerPartState = .ready
                    }
                    strongSelf.checkState()
                }
            })
        }
    }
}

/// The same part up to five times, a little later each time. What the server refuses for good is not sent again.
private func luxRepeatedPart(_ signal: Signal<Void, UploadPartError>, attempt: Int, queue: Queue) -> Signal<Void, UploadPartError> {
    return signal
    |> `catch` { error -> Signal<Void, UploadPartError> in
        switch error {
        case .invalidMedia:
            return .fail(error)
        case .generic:
            if attempt >= 5 {
                return .fail(error)
            }
            return luxRepeatedPart(signal, attempt: attempt + 1, queue: queue)
            |> delay(Double(attempt) * 0.7, queue: queue)
        }
    }
}

enum MultipartUploadResult {
    case progress(Float)
    case inputFile(Api.InputFile)
    case inputSecretFile(Api.InputEncryptedFile, Int64, SecretFileEncryptionKey)
}

public enum MultipartUploadSource {
    case resource(MediaResourceReference)
    case data(Data)
    case custom(Signal<MediaResourceData, NoError>)
    case tempFile(TempBoxFile)
}

enum MultipartUploadError {
    case generic
}

func multipartUpload(network: Network, postbox: Postbox, source: MultipartUploadSource, encrypt: Bool, tag: MediaResourceFetchTag?, hintFileSize: Int64?, hintFileIsLarge: Bool, forceNoBigParts: Bool, useLargerParts: Bool = false, increaseParallelParts: Bool = false, useMultiplexedRequests: Bool = true, useCompression: Bool = false) -> Signal<MultipartUploadResult, MultipartUploadError> {
    enum UploadInterface {
        case download(Download)
        case multiplexed(manager: MultiplexedRequestManager, datacenterId: Int, consumerId: Int64)
    }
    
    let uploadInterface: Signal<UploadInterface, NoError>
    if useMultiplexedRequests {
        uploadInterface = .single(.multiplexed(manager: network.multiplexedRequestManager, datacenterId: network.datacenterId, consumerId: Int64.random(in: Int64.min ... Int64.max)))
    } else {
        uploadInterface = network.upload(tag: tag)
        |> map { download -> UploadInterface in
            return .download(download)
        }
    }
    
    return uploadInterface
    |> mapToSignalPromotingError { uploadInterface -> Signal<MultipartUploadResult, MultipartUploadError> in
        return Signal { [network] subscriber in
            var encryptionKey: SecretFileEncryptionKey?
            if encrypt {
                var aesKey = Data()
                aesKey.count = 32
                var aesIv = Data()
                aesIv.count = 32
                aesKey.withUnsafeMutableBytes { rawBytes -> Void in
                    let bytes = rawBytes.baseAddress!
                    arc4random_buf(bytes, 32)
                }
                aesIv.withUnsafeMutableBytes { rawBytes -> Void in
                    let bytes = rawBytes.baseAddress!
                    arc4random_buf(bytes, 32)
                }
                encryptionKey = SecretFileEncryptionKey(aesKey: aesKey, aesIv: aesIv)
            }
            
            let dataSignal: Signal<MultipartUploadData, NoError>
            let headerSize: () -> Int64
            let fetchedResource: Signal<Void, FetchResourceError>
            // Nothing of a damaged file is sent: it could still tell where it was made.
            let cleaned: (MultipartUploadData?) -> Signal<MultipartUploadData, NoError> = { data in
                guard let data else {
                    subscriber.putError(.generic)
                    return .complete()
                }
                return .single(data)
            }
            let cleansFiles = LuxSettings.current.cleanFiles
            switch source {
                case let .resource(resource):
                    let resourceValue = resource.resource
                    if cleansFiles && (resourceValue as? LuxOwnMediaResource)?.isWrittenByApp != true {
                        dataSignal = postbox.mediaBox.resourceData(resourceValue, option: .complete(waitUntilFetchStatus: false))
                        |> filter { data -> Bool in
                            return data.complete
                        }
                        |> take(1)
                        |> deliverOn(Queue.concurrentDefaultQueue())
                        |> mapToSignal { data -> Signal<MultipartUploadData, NoError> in
                            return cleaned(luxCleanedUploadData(data))
                        }
                        headerSize = { 0 }
                    } else {
                        dataSignal = postbox.mediaBox.resourceData(resourceValue, option: .incremental(waitUntilFetchStatus: true)) |> map { MultipartUploadData.resourceData($0) }
                        headerSize = { Int64(resourceValue.headerSize) }
                    }
                    fetchedResource = fetchedMediaResource(mediaBox: postbox.mediaBox, userLocation: .other, userContentType: .other, reference: resource)
                    |> map { _ in }
                case let .tempFile(file):
                    if let size = fileSize(file.path) {
                        let fileData = MediaResourceData(path: file.path, offset: 0, size: size, complete: true)
                        dataSignal = cleaned(cleansFiles ? luxCleanedUploadData(fileData) : .resourceData(fileData))
                        headerSize = { 0 }
                        fetchedResource = .complete()
                    } else {
                        subscriber.putError(.generic)
                        return EmptyDisposable
                    }
                case let .data(data):
                    // Without a tag it is something else than a picture: a voice, an encrypted passport.
                    dataSignal = cleaned(cleansFiles && tag != nil ? luxCleanedUploadData(data) : .data(data))
                    headerSize = { 0 }
                    fetchedResource = .complete()
                case let .custom(signal):
                    headerSize = { 1024 }
                    dataSignal = signal
                    |> map { data in
                        print("**data \(data) \(data.complete)")
                        return MultipartUploadData.resourceData(data)
                    }
                    fetchedResource = .complete()
            }
            
            // The file of a message that was not sent before may be gone: it would be waited for without an end.
            let luxFileCheck = MetaDisposable()
            if case let .resource(resource) = source, resource.resource is LocalFileMediaResource {
                let exists: Signal<Bool, NoError> = postbox.mediaBox.resourceData(resource.resource, option: .incremental(waitUntilFetchStatus: false))
                |> filter { data -> Bool in
                    return data.complete || data.size > 0
                }
                |> take(1)
                |> map { _ -> Bool in
                    return true
                }
                |> timeout(12.0, queue: Queue.concurrentDefaultQueue(), alternate: .single(false))
                luxFileCheck.set(exists.startStrict(next: { exists in
                    if !exists {
                        LuxSendLog.add(en: "the file to send is gone", ru: "файла для отправки больше нет")
                        subscriber.putError(.generic)
                    }
                }))
            }
            let luxStart = CFAbsoluteTimeGetCurrent()
            
            let luxWaitsUntil = Atomic<Double>(value: 0.0)
            let onFloodWaitError: (String) -> Void = { [weak network] error in
                let _ = luxWaitsUntil.swap(CFAbsoluteTimeGetCurrent() + 30.0)
                guard let network else {
                    return
                }
                if error.hasPrefix("FLOOD_PREMIUM_WAIT") {
                    network.addNetworkSpeedLimitedEvent(event: .upload)
                }
            }
            
            let manager = MultipartUploadManager(headerSize: headerSize, data: dataSignal, encryptionKey: encryptionKey, hintFileSize: hintFileSize, hintFileIsLarge: hintFileIsLarge, forceNoBigParts: forceNoBigParts, useLargerParts: useLargerParts, increaseParallelParts: increaseParallelParts, uploadPart: { part in
                switch uploadInterface {
                case let .download(download):
                    return download.uploadPart(fileId: part.fileId, index: part.index, data: part.data, asBigPart: part.bigPart, bigTotalParts: part.bigTotalParts, useCompression: useCompression, onFloodWaitError: onFloodWaitError)
                case let .multiplexed(multiplexed, datacenterId, consumerId):
                    return Download.uploadPart(multiplexedManager: multiplexed, datacenterId: datacenterId, consumerId: consumerId, tag: nil, fileId: part.fileId, index: part.index, data: part.data, asBigPart: part.bigPart, bigTotalParts: part.bigTotalParts, useCompression: useCompression, onFloodWaitError: onFloodWaitError)
                }
            }, luxOpenSpare: { attempt in
                // First a new connection, then the other network module, in turns.
                return network.luxSpareUpload(tag: tag, otherModule: attempt % 2 == 0)
            }, luxUploadSparePart: { download, part in
                return download.uploadPart(fileId: part.fileId, index: part.index, data: part.data, asBigPart: part.bigPart, bigTotalParts: part.bigTotalParts, useCompression: useCompression, onFloodWaitError: onFloodWaitError)
            }, luxIsWaiting: {
                return CFAbsoluteTimeGetCurrent() < luxWaitsUntil.with { $0 }
            }, progress: { progress in
                subscriber.putNext(.progress(progress))
            }, completed: { result in
                if let result = result {
                    let kilobytes = (result.size + 1023) / 1024
                    let seconds = String(format: "%.1f", CFAbsoluteTimeGetCurrent() - luxStart)
                    LuxSendLog.add(en: "\(kilobytes) KB uploaded in \(seconds) s", ru: "\(kilobytes) КБ загружено за \(seconds) с")
                    if let encryptionKey = encryptionKey {
                        let keyDigest = md5(encryptionKey.aesKey + encryptionKey.aesIv)
                        var fingerprint: Int32 = 0
                        keyDigest.withUnsafeBytes { rawBytes -> Void in
                            let bytes = rawBytes.baseAddress!.assumingMemoryBound(to: UInt8.self)
                            
                            withUnsafeMutableBytes(of: &fingerprint, { ptr -> Void in
                                let uintPtr = ptr.baseAddress!.assumingMemoryBound(to: UInt8.self)
                                uintPtr[0] = bytes[0] ^ bytes[4]
                                uintPtr[1] = bytes[1] ^ bytes[5]
                                uintPtr[2] = bytes[2] ^ bytes[6]
                                uintPtr[3] = bytes[3] ^ bytes[7]
                            })
                        }
                        if let _ = result.bigTotalParts {
                            let inputFile = Api.InputEncryptedFile.inputEncryptedFileBigUploaded(.init(id: result.id, parts: result.partCount, keyFingerprint: fingerprint))
                            subscriber.putNext(.inputSecretFile(inputFile, result.size, encryptionKey))
                        } else {
                            let inputFile = Api.InputEncryptedFile.inputEncryptedFileUploaded(.init(id: result.id, parts: result.partCount, md5Checksum: result.md5Digest, keyFingerprint: fingerprint))
                            subscriber.putNext(.inputSecretFile(inputFile, result.size, encryptionKey))
                        }
                    } else {
                        if let _ = result.bigTotalParts {
                            let inputFile = Api.InputFile.inputFileBig(.init(id: result.id, parts: result.partCount, name: "file.jpg"))
                            subscriber.putNext(.inputFile(inputFile))
                        } else {
                            let inputFile = Api.InputFile.inputFile(.init(id: result.id, parts: result.partCount, name: "file.jpg", md5Checksum: result.md5Digest))
                            subscriber.putNext(.inputFile(inputFile))
                        }
                    }
                    subscriber.putCompletion()
                } else {
                    LuxSendLog.add(en: "a file was not uploaded", ru: "файл не загрузился")
                    subscriber.putError(.generic)
                }
            })

            manager.start()
            
            let fetchedResourceDisposable = fetchedResource.start(error: { _ in
                subscriber.putError(.generic)
            })
            
            return ActionDisposable {
                manager.cancel()
                luxFileCheck.dispose()
                fetchedResourceDisposable.dispose()
            }
        }
    }
}
