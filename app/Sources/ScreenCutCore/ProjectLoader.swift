import Foundation

public enum ProjectLoaderError: LocalizedError {
    case missingProjectJSON(URL)
    case decodeFailed(URL, Error)

    public var errorDescription: String? {
        switch self {
        case .missingProjectJSON(let url):
            return "未在工程包中找到 project.json：\(url.path)"
        case .decodeFailed(let url, let err):
            return "解析 project.json 失败（\(url.path)）：\(err.localizedDescription)"
        }
    }
}

public enum ProjectLoader {
    public static func load(from packageURL: URL) throws -> ProjectPackage {
        let projectJSONURL = packageURL.appendingPathComponent("project.json")
        guard FileManager.default.fileExists(atPath: projectJSONURL.path) else {
            throw ProjectLoaderError.missingProjectJSON(packageURL)
        }
        let data = try Data(contentsOf: projectJSONURL)
        let model: ProjectModel
        do {
            model = try JSONDecoder().decode(ProjectModel.self, from: data)
        } catch {
            throw ProjectLoaderError.decodeFailed(projectJSONURL, error)
        }

        let channels = scanChannels(in: packageURL.appendingPathComponent("recording"))
        let subtitles = loadSubtitles(from: packageURL.appendingPathComponent("subtitles.json"))
        return ProjectPackage(url: packageURL, model: model, channels: channels, subtitles: subtitles)
    }

    public static func scanChannels(in recordingDir: URL) -> [ChannelAsset] {
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: recordingDir,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        // 匹配 channel-<index>-<kind>-<session>.<ext>
        let pattern = #"^channel-(\d+)-([a-z-]+)-(\d+)\.(mp4|mov|m4a|wav)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }

        var found: [ChannelAsset] = []
        for url in entries {
            let name = url.lastPathComponent
            let range = NSRange(name.startIndex..<name.endIndex, in: name)
            guard let match = regex.firstMatch(in: name, range: range),
                  let idxRange = Range(match.range(at: 1), in: name),
                  let kindRange = Range(match.range(at: 2), in: name),
                  let sessRange = Range(match.range(at: 3), in: name),
                  let idx = Int(name[idxRange]),
                  let sess = Int(name[sessRange]) else {
                continue
            }
            found.append(ChannelAsset(index: idx, kind: String(name[kindRange]), sessionIndex: sess, url: url))
        }
        return found.sorted { ($0.index, $0.sessionIndex) < ($1.index, $1.sessionIndex) }
    }

    private static func loadSubtitles(from url: URL) -> SubtitleDocument? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        // 兼容常见 subtitles.json 结构
        if let doc = try? JSONDecoder().decode(SubtitleDocument.self, from: data) {
            return doc
        }
        struct RawCue: Decodable {
            let id: String?
            let startMs: Double?
            let endMs: Double?
            let sourceStartMs: Double?
            let sourceEndMs: Double?
            let text: String?
        }
        struct RawDoc: Decodable {
            let cues: [RawCue]?
            let segments: [RawCue]?
        }
        guard let raw = try? JSONDecoder().decode(RawDoc.self, from: data) else { return nil }
        let items = raw.cues ?? raw.segments ?? []
        let cues = items.compactMap { item -> SubtitleCue? in
            let s = item.sourceStartMs ?? item.startMs
            let e = item.sourceEndMs ?? item.endMs
            guard let start = s, let end = e, let text = item.text, !text.isEmpty else { return nil }
            return SubtitleCue(id: item.id ?? UUID().uuidString, sourceStartMs: start, sourceEndMs: end, text: text)
        }
        return SubtitleDocument(cues: cues)
    }

    /// 另存一份工程副本（不就地篡改原工程）
    public static func saveCopy(package: ProjectPackage, to destinationURL: URL) throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: destinationURL.path) {
            try fm.removeItem(at: destinationURL)
        }
        try fm.copyItem(at: package.url, to: destinationURL)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(package.model)
        try data.write(to: destinationURL.appendingPathComponent("project.json"), options: .atomic)
    }
}
