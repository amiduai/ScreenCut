import Foundation
@preconcurrency import AVFoundation
import CoreImage
import ScreenCutCore

public struct CompositionBundle: @unchecked Sendable {
    public let composition: AVMutableComposition
    public let videoComposition: AVMutableVideoComposition
    public let audioMix: AVMutableAudioMix
    public let canvasSize: CGSize
    public let fps: Int
    public let durationMs: Double
}

public enum CompositionBuilderError: LocalizedError {
    case missingDisplayTrack(URL)
    case noValidSlices

    public var errorDescription: String? {
        switch self {
        case .missingDisplayTrack(let url):
            return "未在工程中找到屏幕录制视频通道：\(url.path)"
        case .noValidSlices:
            return "工程时间线没有有效的视频片段（slice）"
        }
    }
}

public enum CompositionBuilder {
    public static func build(
        package: ProjectPackage,
        resolutionHeight: Int? = nil,
        fpsOverride: Int? = nil
    ) async throws -> CompositionBundle {
        guard let displayURL = package.displayVideoURL else {
            throw CompositionBuilderError.missingDisplayTrack(package.url)
        }
        let slices = package.primarySequence.slices.filter { $0.sourceDurationMs > 0 }
        guard !slices.isEmpty else {
            throw CompositionBuilderError.noValidSlices
        }

        let targetHeight = resolutionHeight ?? package.model.features?.export?.resolution ?? 1080
        let aspect = package.model.style.canvasAspect ?? NormalizedPoint(x: 16, y: 9)
        let ratio = (aspect.y > 0) ? (aspect.x / aspect.y) : (16.0 / 9.0)
        let canvasW = Int((Double(targetHeight) * ratio).rounded() / 2.0) * 2
        let canvasH = (targetHeight / 2) * 2
        let canvasSize = CGSize(width: max(320, canvasW), height: max(180, canvasH))
        let fps = max(15, min(120, fpsOverride ?? package.model.features?.export?.fps ?? 60))

        let composition = AVMutableComposition()
        guard let compScreenTrack = composition.addMutableTrack(
            withMediaType: .video,
            preferredTrackID: kCMPersistentTrackID_Invalid
        ) else {
            throw CompositionBuilderError.missingDisplayTrack(displayURL)
        }

        let displayAsset = AVURLAsset(url: displayURL)
        guard let srcScreenTrack = try await displayAsset.loadTracks(withMediaType: .video).first else {
            throw CompositionBuilderError.missingDisplayTrack(displayURL)
        }
        let screenNaturalSize = try await srcScreenTrack.load(.naturalSize)

        // 可选摄像头轨道
        var compWebcamTrack: AVMutableCompositionTrack?
        var srcWebcamTrack: AVAssetTrack?
        var webcamNaturalSize: CGSize?
        if let camURL = package.webcamVideoURL {
            let camAsset = AVURLAsset(url: camURL)
            if let track = try? await camAsset.loadTracks(withMediaType: .video).first {
                compWebcamTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
                srcWebcamTrack = track
                webcamNaturalSize = try? await track.load(.naturalSize)
            }
        }

        // 可选音频轨道（麦克风 + 系统声）
        var compMicTrack: AVMutableCompositionTrack?
        var srcMicTrack: AVAssetTrack?
        if let micURL = package.microphoneAudioURL {
            let micAsset = AVURLAsset(url: micURL)
            if let track = try? await micAsset.loadTracks(withMediaType: .audio).first {
                compMicTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
                srcMicTrack = track
            }
        }

        var compSysTrack: AVMutableCompositionTrack?
        var srcSysTrack: AVAssetTrack?
        if let sysURL = package.systemAudioURL {
            let sysAsset = AVURLAsset(url: sysURL)
            if let track = try? await sysAsset.loadTracks(withMediaType: .audio).first {
                compSysTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
                srcSysTrack = track
            }
        }

        let audioMix = AVMutableAudioMix()
        var audioParams: [AVMutableAudioMixInputParameters] = []
        let micParams = compMicTrack.map { AVMutableAudioMixInputParameters(track: $0) }
        let sysParams = compSysTrack.map { AVMutableAudioMixInputParameters(track: $0) }
        let masterGain = Float(package.model.style.masterGain ?? 1.0)

        let timescale: CMTimeScale = 60000
        var cursor = CMTime.zero
        for slice in slices {
            let srcStart = CMTime(seconds: slice.sourceStartMs / 1000.0, preferredTimescale: timescale)
            let srcDur = CMTime(seconds: slice.sourceDurationMs / 1000.0, preferredTimescale: timescale)
            let srcRange = CMTimeRange(start: srcStart, duration: srcDur)
            let rate = slice.effectiveRate
            let dstDur = CMTime(seconds: slice.outputDurationMs / 1000.0, preferredTimescale: timescale)
            let dstRange = CMTimeRange(start: cursor, duration: dstDur)

            try compScreenTrack.insertTimeRange(srcRange, of: srcScreenTrack, at: cursor)
            if abs(rate - 1.0) > 0.001 {
                compScreenTrack.scaleTimeRange(CMTimeRange(start: cursor, duration: srcDur), toDuration: dstDur)
            }

            if let cCam = compWebcamTrack, let sCam = srcWebcamTrack {
                let sCamDur = (try? await sCam.load(.timeRange).duration) ?? srcDur
                if srcStart < sCamDur {
                    let clampedDur = min(srcDur, sCamDur - srcStart)
                    let camRange = CMTimeRange(start: srcStart, duration: clampedDur)
                    try? cCam.insertTimeRange(camRange, of: sCam, at: cursor)
                    if abs(rate - 1.0) > 0.001 {
                        cCam.scaleTimeRange(CMTimeRange(start: cursor, duration: clampedDur), toDuration: dstDur)
                    }
                }
            }

            if let cMic = compMicTrack, let sMic = srcMicTrack {
                let sDur = (try? await sMic.load(.timeRange).duration) ?? srcDur
                if srcStart < sDur {
                    let clampedDur = min(srcDur, sDur - srcStart)
                    try? cMic.insertTimeRange(CMTimeRange(start: srcStart, duration: clampedDur), of: sMic, at: cursor)
                    if abs(rate - 1.0) > 0.001 {
                        cMic.scaleTimeRange(CMTimeRange(start: cursor, duration: clampedDur), toDuration: dstDur)
                    }
                    micParams?.setVolume(Float(slice.microphoneGain ?? 1.0) * masterGain, at: cursor)
                }
            }

            if let cSys = compSysTrack, let sSys = srcSysTrack {
                let sDur = (try? await sSys.load(.timeRange).duration) ?? srcDur
                if srcStart < sDur {
                    let clampedDur = min(srcDur, sDur - srcStart)
                    try? cSys.insertTimeRange(CMTimeRange(start: srcStart, duration: clampedDur), of: sSys, at: cursor)
                    if abs(rate - 1.0) > 0.001 {
                        cSys.scaleTimeRange(CMTimeRange(start: cursor, duration: clampedDur), toDuration: dstDur)
                    }
                    sysParams?.setVolume(Float(slice.systemGain ?? 1.0) * masterGain, at: cursor)
                }
            }

            _ = dstRange
            cursor = cursor + dstDur
        }

        if let p = micParams { audioParams.append(p) }
        if let p = sysParams { audioParams.append(p) }
        audioMix.inputParameters = audioParams

        let wallpaper: CIImage? = (package.model.style.backdropMode == "system" || package.model.style.backdropMode == "wallpaper")
            ? ScreenCutCompositor.loadSystemWallpaper()
            : nil

        let cfg = ScreenCutRenderConfig(
            canvasSize: canvasSize,
            style: package.model.style,
            zoomSchedule: package.zoomSchedule,
            screenTrackID: compScreenTrack.trackID,
            webcamTrackID: compWebcamTrack?.trackID,
            screenNaturalSize: screenNaturalSize,
            webcamNaturalSize: webcamNaturalSize,
            backdropImage: wallpaper
        )

        let videoComposition = AVMutableVideoComposition()
        videoComposition.customVideoCompositorClass = ScreenCutCompositor.self
        videoComposition.renderSize = canvasSize
        videoComposition.frameDuration = CMTime(value: 1, timescale: CMTimeScale(fps))
        videoComposition.instructions = [
            ScreenCutCompositionInstruction(
                timeRange: CMTimeRange(start: .zero, duration: cursor),
                config: cfg
            )
        ]

        return CompositionBundle(
            composition: composition,
            videoComposition: videoComposition,
            audioMix: audioMix,
            canvasSize: canvasSize,
            fps: fps,
            durationMs: CMTimeGetSeconds(cursor) * 1000.0
        )
    }
}
