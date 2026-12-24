import Foundation

/// A round video that is written again before it goes needs its recording until then. In the temporary folder of the
/// system it was lost when LuxGram was closed or updated, and the message never went.
public enum LuxRecordings {
    private static func directory() -> URL? {
        guard let base = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true) else {
            return nil
        }
        let url = base.appendingPathComponent("lux-recordings", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true, attributes: nil)
        return url
    }

    /// The path of the kept file, or the same path when it can't be kept.
    public static func keep(_ path: String) -> String {
        guard let directory = LuxRecordings.directory() else {
            return path
        }
        let source = URL(fileURLWithPath: path)
        let target = directory.appendingPathComponent(source.lastPathComponent)
        if FileManager.default.fileExists(atPath: target.path) {
            return target.path
        }
        do {
            // A second name of the same file takes no room.
            try FileManager.default.linkItem(at: source, to: target)
        } catch {
            do {
                try FileManager.default.copyItem(at: source, to: target)
            } catch {
                return path
            }
        }
        return target.path
    }

    /// After an update the folder of the app has another path.
    public static func find(_ path: String) -> String {
        if FileManager.default.fileExists(atPath: path) {
            return path
        }
        guard let directory = LuxRecordings.directory() else {
            return path
        }
        let kept = directory.appendingPathComponent(URL(fileURLWithPath: path).lastPathComponent).path
        return FileManager.default.fileExists(atPath: kept) ? kept : path
    }

    /// Recordings older than three days were sent long ago.
    static func clean() {
        DispatchQueue.global(qos: .utility).async {
            guard let directory = LuxRecordings.directory(), let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.creationDateKey], options: []) else {
                return
            }
            let limit = Date().addingTimeInterval(-3.0 * 24.0 * 60.0 * 60.0)
            for file in files {
                if let date = (try? file.resourceValues(forKeys: [.creationDateKey]))?.creationDate, date < limit {
                    try? FileManager.default.removeItem(at: file)
                }
            }
        }
    }
}
