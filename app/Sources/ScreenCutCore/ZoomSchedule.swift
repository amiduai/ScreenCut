import Foundation

public struct ZoomWindow: Equatable, Identifiable, Sendable {
    public let id: String
    public let zoom: Double
    public let target: NormalizedPoint
    public let outputStartMs: Double
    public let outputEndMs: Double
    public let instant: Bool
}

public struct ZoomState: Equatable, Sendable {
    public let zoom: Double
    public let centerX: Double
    public let centerY: Double

    public static let identity = ZoomState(zoom: 1.0, centerX: 0.5, centerY: 0.5)
}

public struct ZoomSchedule: Equatable, Sendable {
    /// 缩放平滑过渡时长（毫秒）
    public static let defaultEaseMs: Double = 420.0

    public let windows: [ZoomWindow]

    public init(magnifications: [MagnificationModel], timeMap: TimeMap) {
        var built: [ZoomWindow] = []
        for mag in magnifications {
            if mag.disabled == true { continue }
            guard mag.zoom > 1.001 else { continue }
            let ranges = timeMap.outputRanges(forSourceStart: mag.sourceStartMs, sourceEnd: mag.sourceEndMs)
            for (i, r) in ranges.enumerated() {
                built.append(
                    ZoomWindow(
                        id: i == 0 ? mag.id : "\(mag.id)#\(i)",
                        zoom: mag.zoom,
                        target: mag.target,
                        outputStartMs: r.outputStartMs,
                        outputEndMs: r.outputEndMs,
                        instant: mag.instant == true
                    )
                )
            }
        }
        self.windows = built.sorted { $0.outputStartMs < $1.outputStartMs }
    }

    /// 采样指定成片时刻的缩放状态（使用 cubic ease-in-out 过渡，比线性更接近原 App）
    public func sample(atOutputMs outputMs: Double) -> ZoomState {
        var best = ZoomState.identity
        for w in windows {
            let ease = w.instant ? 0 : min(Self.defaultEaseMs, (w.outputEndMs - w.outputStartMs) * 0.4)
            let start = w.outputStartMs
            let end = w.outputEndMs
            guard outputMs >= start && outputMs <= end else { continue }

            let t: Double
            if ease <= 0.001 {
                t = 1.0
            } else if outputMs < start + ease {
                // 若窗口从 0ms 开始，直接从放大态进入以匹配样例工程观感
                t = start <= 1.0 ? 1.0 : Self.smoothStep((outputMs - start) / ease)
            } else if outputMs > end - ease {
                t = Self.smoothStep((end - outputMs) / ease)
            } else {
                t = 1.0
            }

            let z = 1.0 + (w.zoom - 1.0) * t
            let cx = 0.5 + (w.target.x - 0.5) * t
            let cy = 0.5 + (w.target.y - 0.5) * t
            if z > best.zoom {
                best = ZoomState(zoom: z, centerX: cx, centerY: cy)
            }
        }
        return best
    }

    private static func smoothStep(_ x: Double) -> Double {
        let v = max(0, min(1, x))
        return v * v * (3.0 - 2.0 * v)
    }
}
