import Foundation
@preconcurrency import AVFoundation
import ScreenCutCore

public enum ExporterError: LocalizedError {
    case cannotCreateSession
    case failed(String)

    public var errorDescription: String? {
        switch self {
        case .cannotCreateSession:
            return "无法创建 AVAssetExportSession"
        case .failed(let msg):
            return "导出失败：\(msg)"
        }
    }
}

public enum Exporter {
    public static func exportMP4(
        bundle: CompositionBundle,
        destinationURL: URL,
        useHEVC: Bool = false,
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) async throws {
        let preset = useHEVC ? AVAssetExportPresetHEVCHighestQuality : AVAssetExportPresetHighestQuality
        guard let session = AVAssetExportSession(asset: bundle.composition, presetName: preset) else {
            throw ExporterError.cannotCreateSession
        }

        if FileManager.default.fileExists(atPath: destinationURL.path) {
            try FileManager.default.removeItem(at: destinationURL)
        }

        session.outputURL = destinationURL
        session.outputFileType = .mp4
        session.videoComposition = bundle.videoComposition
        session.audioMix = bundle.audioMix
        session.shouldOptimizeForNetworkUse = true

        let progressTask: Task<Void, Never>?
        if let onProgress {
            final class SessionBox: @unchecked Sendable {
                let session: AVAssetExportSession
                init(_ session: AVAssetExportSession) { self.session = session }
            }
            let box = SessionBox(session)
            progressTask = Task {
                while !Task.isCancelled {
                    onProgress(Double(box.session.progress))
                    if box.session.status == .completed || box.session.status == .failed || box.session.status == .cancelled {
                        break
                    }
                    try? await Task.sleep(nanoseconds: 120_000_000)
                }
            }
        } else {
            progressTask = nil
        }

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            session.exportAsynchronously {
                continuation.resume()
            }
        }
        progressTask?.cancel()
        onProgress?(1.0)

        switch session.status {
        case .completed:
            return
        case .failed:
            throw ExporterError.failed(session.error?.localizedDescription ?? "未知错误")
        case .cancelled:
            throw ExporterError.failed("用户已取消")
        default:
            throw ExporterError.failed("意外状态 \(session.status.rawValue)")
        }
    }
}
