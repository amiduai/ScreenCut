import Foundation

/// 时间线分段映射（成片时间 outputMs ↔ 源素材时间 sourceMs）
public struct TimelineSegment: Equatable, Identifiable, Sendable {
    public var id: String { slice.id }
    public let slice: SliceModel
    public let outputStartMs: Double
    public let outputEndMs: Double

    public var sourceStartMs: Double { slice.sourceStartMs }
    public var sourceEndMs: Double { slice.sourceEndMs }
    public var rate: Double { slice.effectiveRate }
    public var outputDurationMs: Double { outputEndMs - outputStartMs }
}

public struct OutputRange: Equatable, Sendable {
    public let outputStartMs: Double
    public let outputEndMs: Double

    public init(outputStartMs: Double, outputEndMs: Double) {
        self.outputStartMs = outputStartMs
        self.outputEndMs = outputEndMs
    }
}

public struct TimeMap: Equatable, Sendable {
    public let segments: [TimelineSegment]
    public let totalOutputMs: Double

    public init(slices: [SliceModel]) {
        var cursor = 0.0
        var built: [TimelineSegment] = []
        for slice in slices {
            let duration = slice.outputDurationMs
            guard duration > 0 else { continue }
            built.append(TimelineSegment(slice: slice, outputStartMs: cursor, outputEndMs: cursor + duration))
            cursor += duration
        }
        self.segments = built
        self.totalOutputMs = cursor
    }

    /// 将源时间区间投影到成片时间区间列表（若跨过被剪掉的段，会被截断成多段）
    public func outputRanges(forSourceStart sourceStartMs: Double, sourceEnd sourceEndMs: Double) -> [OutputRange] {
        guard sourceEndMs > sourceStartMs else { return [] }
        var result: [OutputRange] = []
        for seg in segments {
            let lo = max(sourceStartMs, seg.sourceStartMs)
            let hi = min(sourceEndMs, seg.sourceEndMs)
            guard hi > lo else { continue }
            let outLo = seg.outputStartMs + (lo - seg.sourceStartMs) / seg.rate
            let outHi = seg.outputStartMs + (hi - seg.sourceStartMs) / seg.rate
            if let last = result.last, abs(last.outputEndMs - outLo) < 0.5 {
                result[result.count - 1] = OutputRange(outputStartMs: last.outputStartMs, outputEndMs: outHi)
            } else {
                result.append(OutputRange(outputStartMs: outLo, outputEndMs: outHi))
            }
        }
        return result
    }

    /// 成片时间 → 源时间
    public func sourceMs(forOutputMs outputMs: Double) -> Double? {
        guard !segments.isEmpty else { return nil }
        let clamped = max(0, min(totalOutputMs, outputMs))
        for seg in segments {
            if clamped >= seg.outputStartMs && clamped <= seg.outputEndMs {
                return seg.sourceStartMs + (clamped - seg.outputStartMs) * seg.rate
            }
        }
        return segments.last?.sourceEndMs
    }
}
