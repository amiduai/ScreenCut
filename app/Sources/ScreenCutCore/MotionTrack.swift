import Foundation

/// 光标轨迹采样点（兼容 `input/motion-0.json` 常见字段）
public struct MotionSample: Equatable, Sendable {
    public let sourceMs: Double
    public let x: Double // 归一化 [0, 1]，原点左上
    public let y: Double // 归一化 [0, 1]，原点左上
    public let isClick: Bool

    public init(sourceMs: Double, x: Double, y: Double, isClick: Bool = false) {
        self.sourceMs = sourceMs
        self.x = x
        self.y = y
        self.isClick = isClick
    }
}

/// 仿 Screen Studio 二阶弹簧光标平滑 + 点击聚合自动缩放生成器
public struct MotionTrack: Equatable, Sendable {
    public let samples: [MotionSample]

    public init(samples: [MotionSample]) {
        self.samples = samples.sorted { $0.sourceMs < $1.sourceMs }
    }

    public var clicks: [MotionSample] {
        samples.filter(\.isClick)
    }

    /// 尝试从工程包的 `input/motion-0.json` 读取光标事件
    public static func load(from packageURL: URL) -> MotionTrack? {
        let candidates = [
            packageURL.appendingPathComponent("input/motion-0.json"),
            packageURL.appendingPathComponent("recording/motion-0.json")
        ]
        guard let url = candidates.first(where: { FileManager.default.fileExists(atPath: $0.path) }),
              let data = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: data) else {
            return nil
        }

        var rawItems: [[String: Any]] = []
        if let arr = json as? [[String: Any]] {
            rawItems = arr
        } else if let dict = json as? [String: Any] {
            if let moves = dict["moves"] as? [[String: Any]] { rawItems.append(contentsOf: moves) }
            if let events = dict["events"] as? [[String: Any]] { rawItems.append(contentsOf: events) }
            if let clicks = dict["clicks"] as? [[String: Any]] {
                for var c in clicks {
                    c["_isClick"] = true
                    rawItems.append(c)
                }
            }
        }

        var parsed: [MotionSample] = []
        for item in rawItems {
            let t = (item["sourceMs"] as? Double)
                ?? (item["timeMs"] as? Double)
                ?? (item["t"] as? Double)
                ?? ((item["timestamp"] as? Double).map { $0 * 1000.0 })
            let nx = (item["nx"] as? Double) ?? (item["x"] as? Double)
            let ny = (item["ny"] as? Double) ?? (item["y"] as? Double)
            guard let sourceMs = t, let x = nx, let y = ny else { continue }
            guard x >= 0, x <= 1, y >= 0, y <= 1 else { continue }
            let typeStr = (item["type"] as? String ?? item["kind"] as? String ?? "").lowercased()
            let isClick = (item["_isClick"] as? Bool == true)
                || typeStr.contains("click")
                || typeStr.contains("down")
            parsed.append(MotionSample(sourceMs: sourceMs, x: x, y: y, isClick: isClick))
        }
        return parsed.isEmpty ? nil : MotionTrack(samples: parsed)
    }

    /// 聚合点击事件，自动生成 `follow-click-groups` 缩放窗口
    public func generateAutoZooms(
        defaultZoom: Double = 1.6,
        clusterGapMs: Double = 1800,
        leadInMs: Double = 250,
        tailOutMs: Double = 900,
        maxSourceMs: Double? = nil
    ) -> [MagnificationModel] {
        let clickEvents = clicks
        guard !clickEvents.isEmpty else { return [] }

        var groups: [[MotionSample]] = [[clickEvents[0]]]
        for c in clickEvents.dropFirst() {
            if let last = groups[groups.count - 1].last, c.sourceMs - last.sourceMs <= clusterGapMs {
                groups[groups.count - 1].append(c)
            } else {
                groups.append([c])
            }
        }

        return groups.map { group in
            let start = max(0, group.first!.sourceMs - leadInMs)
            var end = group.last!.sourceMs + tailOutMs
            if let maxMs = maxSourceMs {
                end = min(maxMs, end)
            }
            let avgX = group.map(\.x).reduce(0, +) / Double(group.count)
            let avgY = group.map(\.y).reduce(0, +) / Double(group.count)
            return MagnificationModel(
                type: "follow-click-groups",
                zoom: defaultZoom,
                targetNormalized: NormalizedPoint(x: max(0.15, min(0.85, avgX)), y: max(0.15, min(0.85, avgY))),
                sourceStartMs: start,
                sourceEndMs: max(start + 800, end),
                edgeAffinity: 0.25,
                instant: false,
                disabled: false,
                generated: true
            )
        }
    }

    /// 二阶临界阻尼弹簧平滑光标位置
    public func smoothedPosition(atSourceMs targetMs: Double, stiffness: Double = 220, damping: Double = 28) -> NormalizedPoint? {
        guard let first = samples.first else { return nil }
        guard targetMs > first.sourceMs else { return NormalizedPoint(x: first.x, y: first.y) }

        var px = first.x
        var py = first.y
        var vx = 0.0
        var vy = 0.0
        let dt = 1.0 / 60.0
        let stepMs = dt * 1000.0

        var t = first.sourceMs
        var idx = 0
        while t < targetMs {
            while idx + 1 < samples.count && samples[idx + 1].sourceMs <= t {
                idx += 1
            }
            let target = samples[idx]
            let ax = stiffness * (target.x - px) - damping * vx
            let ay = stiffness * (target.y - py) - damping * vy
            vx += ax * dt
            vy += ay * dt
            px += vx * dt
            py += vy * dt
            t += stepMs
        }
        return NormalizedPoint(x: max(0, min(1, px)), y: max(0, min(1, py)))
    }
}
