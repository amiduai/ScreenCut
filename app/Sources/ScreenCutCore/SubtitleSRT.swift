import Foundation

public struct ProjectedCue: Equatable, Identifiable, Sendable {
    public let id: String
    public let outputStartMs: Double
    public let outputEndMs: Double
    public let text: String
}

public enum SubtitleSRT {
    public static func project(subtitles: SubtitleDocument?, timeMap: TimeMap) -> [ProjectedCue] {
        guard let cues = subtitles?.cues, !cues.isEmpty else { return [] }
        var out: [ProjectedCue] = []
        for cue in cues {
            let ranges = timeMap.outputRanges(forSourceStart: cue.sourceStartMs, sourceEnd: cue.sourceEndMs)
            for (i, r) in ranges.enumerated() {
                out.append(
                    ProjectedCue(
                        id: i == 0 ? cue.id : "\(cue.id)#\(i)",
                        outputStartMs: r.outputStartMs,
                        outputEndMs: r.outputEndMs,
                        text: cue.text
                    )
                )
            }
        }
        return out.sorted { $0.outputStartMs < $1.outputStartMs }
    }

    public static func format(cues: [ProjectedCue]) -> String {
        cues.enumerated().map { idx, cue in
            """
            \(idx + 1)
            \(timestamp(cue.outputStartMs)) --> \(timestamp(cue.outputEndMs))
            \(cue.text)
            """
        }.joined(separator: "\n\n") + (cues.isEmpty ? "" : "\n")
    }

    public static func timestamp(_ ms: Double) -> String {
        let clamped = max(0, Int64(ms.rounded()))
        let hours = clamped / 3_600_000
        let minutes = (clamped % 3_600_000) / 60_000
        let seconds = (clamped % 60_000) / 1_000
        let millis = clamped % 1_000
        return String(format: "%02d:%02d:%02d,%03d", hours, minutes, seconds, millis)
    }
}
