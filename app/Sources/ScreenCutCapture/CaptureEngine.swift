import Foundation
@preconcurrency import ScreenCaptureKit
@preconcurrency import AVFoundation
import CoreMedia
import ScreenCutCore

public struct CaptureDisplayInfo: Identifiable, Sendable, Hashable {
    public let id: CGDirectDisplayID
    public let width: Int
    public let height: Int
    public let name: String

    public init(id: CGDirectDisplayID, width: Int, height: Int, name: String) {
        self.id = id
        self.width = width
        self.height = height
        self.name = name
    }
}

public enum CaptureEngineError: LocalizedError {
    case displayNotFound
    case writerSetupFailed(String)
    case writerFailed(String)
    case noFramesCaptured
    case noActiveSession

    public var errorDescription: String? {
        switch self {
        case .displayNotFound:
            return "未找到选中的显示器，请检查录屏权限"
        case .writerSetupFailed(let msg):
            return "初始化录像写入器失败：\(msg)"
        case .writerFailed(let msg):
            return "录像写入失败：\(msg)"
        case .noFramesCaptured:
            return "没有采集到有效视频帧，请确认录屏权限已开启"
        case .noActiveSession:
            return "当前没有正在进行的录制会话"
        }
    }
}

/// 原生 ScreenCaptureKit 录屏引擎，输出标准 `.screencut` 工程包
/// 视频（channel-1-display-0.mp4）与系统声（channel-4-system-audio-0.m4a）分轨写入，互不拖累
public final class CaptureEngine: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    private var stream: SCStream?

    // 视频写入器
    private var videoWriter: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var videoSessionStarted = false
    private var firstVideoPTS: CMTime?
    private var lastVideoPTS: CMTime?
    private var videoFrameCount = 0
    private var videoWriteError: String?

    // 音频写入器（独立文件，防止音频格式异常破坏视频 moov）
    private var audioWriter: AVAssetWriter?
    private var audioInput: AVAssetWriterInput?
    private var audioSessionStarted = false
    private var lastAudioPTS: CMTime?

    private var packageURL: URL?
    private var projectName: String = "新录制"
    private let sampleQueue = DispatchQueue(label: "com.screencut.capture.samples")

    public private(set) var isRecording = false

    public static func availableDisplays() async throws -> [CaptureDisplayInfo] {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        return content.displays.enumerated().map { idx, d in
            CaptureDisplayInfo(id: d.displayID, width: d.width, height: d.height, name: "显示器 \(idx + 1)（\(d.width)×\(d.height)）")
        }
    }

    public func startRecording(
        displayID: CGDirectDisplayID,
        outputDirectory: URL,
        fps: Int = 60,
        captureSystemAudio: Bool = true
    ) async throws -> URL {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == displayID }) ?? content.displays.first else {
            throw CaptureEngineError.displayNotFound
        }

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let stamp = formatter.string(from: Date())
        self.projectName = "录制 \(stamp)"
        let pkgURL = outputDirectory.appendingPathComponent("\(projectName).screencut")
        let recURL = pkgURL.appendingPathComponent("recording")
        try FileManager.default.createDirectory(at: recURL, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: pkgURL.appendingPathComponent("cache"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: pkgURL.appendingPathComponent("transcript"), withIntermediateDirectories: true)

        // 视频分轨：channel-1-display-0.mp4（带定期 fragment，防崩溃丢 moov）
        let displayMP4 = recURL.appendingPathComponent("channel-1-display-0.mp4")
        let vWriter = try AVAssetWriter(outputURL: displayMP4, fileType: .mp4)
        vWriter.movieFragmentInterval = CMTime(seconds: 2, preferredTimescale: 600)

        let width = max(2, (display.width / 2) * 2)
        let height = max(2, (display.height / 2) * 2)
        let videoSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: 12_000_000,
                AVVideoExpectedSourceFrameRateKey: fps,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel
            ]
        ]
        let vInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        vInput.expectsMediaDataInRealTime = true
        guard vWriter.canAdd(vInput) else {
            throw CaptureEngineError.writerSetupFailed("无法添加视频轨道")
        }
        vWriter.add(vInput)

        // 系统声分轨：channel-4-system-audio-0.m4a（可选）
        var aWriter: AVAssetWriter?
        var aInput: AVAssetWriterInput?
        if captureSystemAudio {
            let sysAudioURL = recURL.appendingPathComponent("channel-4-system-audio-0.m4a")
            if let aw = try? AVAssetWriter(outputURL: sysAudioURL, fileType: .m4a) {
                let audioSettings: [String: Any] = [
                    AVFormatIDKey: kAudioFormatMPEG4AAC,
                    AVSampleRateKey: 48_000,
                    AVNumberOfChannelsKey: 2,
                    AVEncoderBitRateKey: 128_000
                ]
                let ai = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
                ai.expectsMediaDataInRealTime = true
                if aw.canAdd(ai) {
                    aw.add(ai)
                    aWriter = aw
                    aInput = ai
                }
            }
        }

        let config = SCStreamConfiguration()
        config.width = width
        config.height = height
        config.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(max(15, fps)))
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.showsCursor = true
        config.queueDepth = 6
        config.capturesAudio = (aWriter != nil)
        config.sampleRate = 48_000
        config.channelCount = 2

        let filter = SCContentFilter(display: display, excludingWindows: [])
        let scStream = SCStream(filter: filter, configuration: config, delegate: self)
        try scStream.addStreamOutput(self, type: .screen, sampleHandlerQueue: sampleQueue)
        if aWriter != nil {
            try scStream.addStreamOutput(self, type: .audio, sampleHandlerQueue: sampleQueue)
        }

        guard vWriter.startWriting() else {
            throw CaptureEngineError.writerSetupFailed(vWriter.error?.localizedDescription ?? "video startWriting 失败")
        }
        _ = aWriter?.startWriting()

        sampleQueue.sync {
            self.videoWriter = vWriter
            self.videoInput = vInput
            self.videoSessionStarted = false
            self.firstVideoPTS = nil
            self.lastVideoPTS = nil
            self.videoFrameCount = 0
            self.videoWriteError = nil

            self.audioWriter = aWriter
            self.audioInput = aInput
            self.audioSessionStarted = false
            self.lastAudioPTS = nil

            self.packageURL = pkgURL
            self.stream = scStream
        }

        do {
            try await scStream.startCapture()
        } catch {
            sampleQueue.sync {
                vWriter.cancelWriting()
                aWriter?.cancelWriting()
                self.videoWriter = nil
                self.audioWriter = nil
                self.stream = nil
            }
            throw error
        }

        self.isRecording = true
        return pkgURL
    }

    public func stopRecording() async throws -> URL {
        guard let scStream = stream, let pkgURL = packageURL else {
            throw CaptureEngineError.noActiveSession
        }

        try? await scStream.stopCapture()
        self.isRecording = false
        self.stream = nil

        // 在串行队列中安全收尾视频与音频写入器
        let result: (frames: Int, durationMs: Double, videoError: String?) = await withCheckedContinuation { continuation in
            sampleQueue.async {
                let vWriter = self.videoWriter
                let vInput = self.videoInput
                let aWriter = self.audioWriter
                let aInput = self.audioInput
                let frames = self.videoFrameCount
                let firstPTS = self.firstVideoPTS
                let lastPTS = self.lastVideoPTS
                let recordedErr = self.videoWriteError

                self.videoWriter = nil
                self.videoInput = nil
                self.audioWriter = nil
                self.audioInput = nil

                let group = DispatchGroup()
                var finishErr: String? = recordedErr

                if let vw = vWriter {
                    if self.videoSessionStarted, vw.status == .writing {
                        vInput?.markAsFinished()
                        group.enter()
                        vw.finishWriting {
                            if vw.status != .completed {
                                finishErr = vw.error?.localizedDescription ?? "AVAssetWriter 状态异常：\(vw.status.rawValue)"
                            }
                            group.leave()
                        }
                    } else {
                        if vw.status == .failed {
                            finishErr = vw.error?.localizedDescription ?? finishErr
                        }
                        vw.cancelWriting()
                    }
                }

                if let aw = aWriter {
                    if self.audioSessionStarted, aw.status == .writing {
                        aInput?.markAsFinished()
                        group.enter()
                        aw.finishWriting {
                            group.leave()
                        }
                    } else {
                        aw.cancelWriting()
                    }
                }

                group.notify(queue: .global()) {
                    let dur: Double
                    if let f = firstPTS, let l = lastPTS, l > f {
                        dur = max(200, CMTimeGetSeconds(l - f) * 1000.0)
                    } else {
                        dur = 0
                    }
                    continuation.resume(returning: (frames, dur, finishErr))
                }
            }
        }

        if let err = result.videoError {
            throw CaptureEngineError.writerFailed(err)
        }
        guard result.frames > 0, result.durationMs > 0 else {
            throw CaptureEngineError.noFramesCaptured
        }

        // 若未写入有效音频，删掉空文件避免播放器报错
        let sysAudioURL = pkgURL.appendingPathComponent("recording/channel-4-system-audio-0.m4a")
        if let attrs = try? FileManager.default.attributesOfItem(atPath: sysAudioURL.path),
           let size = attrs[.size] as? Int64, size < 1024 {
            try? FileManager.default.removeItem(at: sysAudioURL)
        }

        let model = ProjectModel(
            name: projectName,
            sequences: [
                SequenceModel(
                    name: "默认",
                    slices: [SliceModel(sourceStartMs: 0, sourceEndMs: result.durationMs)],
                    magnifications: []
                )
            ],
            style: StyleModel(backdropMode: "system", screenRadius: 20, shadowOpacity: 0.5),
            features: FeaturesModel(export: ExportSettings(resolution: 1080, fps: 60, quality: "standard", fileName: projectName))
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(model)
        try data.write(to: pkgURL.appendingPathComponent("project.json"), options: .atomic)

        let manifest: [String: String] = [
            "createdBy": "ScreenCut 0.8.4",
            "formatVersion": "1"
        ]
        let mData = try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted])
        try mData.write(to: pkgURL.appendingPathComponent("manifest.json"), options: .atomic)

        return pkgURL
    }

    public func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard sampleBuffer.isValid, CMSampleBufferDataIsReady(sampleBuffer) else { return }
        let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        guard pts.isValid, !pts.isIndefinite else { return }

        if type == .screen {
            // 关键修复：仅接受状态为 .complete 且包含真实 CVPixelBuffer 的视频帧
            guard let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
                  let statusRaw = attachments.first?[.status] as? Int,
                  let status = SCFrameStatus(rawValue: statusRaw),
                  status == .complete,
                  CMSampleBufferGetImageBuffer(sampleBuffer) != nil else {
                return
            }

            guard let vw = videoWriter, let vInput = videoInput else { return }
            if vw.status == .failed {
                videoWriteError = vw.error?.localizedDescription ?? "视频写入器进入失败状态"
                return
            }
            guard vw.status == .writing else { return }

            if !videoSessionStarted {
                vw.startSession(atSourceTime: pts)
                videoSessionStarted = true
                firstVideoPTS = pts
            }
            if let last = lastVideoPTS, pts <= last {
                return
            }
            if vInput.isReadyForMoreMediaData {
                if vInput.append(sampleBuffer) {
                    lastVideoPTS = pts
                    videoFrameCount += 1
                } else {
                    videoWriteError = vw.error?.localizedDescription ?? "视频帧 append 失败"
                }
            }
        } else if type == .audio {
            // 音频独立写入，等待视频首帧对齐后再启动会话
            guard videoSessionStarted, let firstPTS = firstVideoPTS, pts >= firstPTS else { return }
            guard sampleBuffer.numSamples > 0, let aw = audioWriter, let aInput = audioInput, aw.status == .writing else { return }
            if !audioSessionStarted {
                aw.startSession(atSourceTime: pts)
                audioSessionStarted = true
            }
            if let last = lastAudioPTS, pts <= last {
                return
            }
            if aInput.isReadyForMoreMediaData {
                if aInput.append(sampleBuffer) {
                    lastAudioPTS = pts
                }
            }
        }
    }

    public func stream(_ stream: SCStream, didStopWithError error: Error) {
        sampleQueue.async {
            self.videoWriteError = error.localizedDescription
            self.isRecording = false
        }
    }
}
