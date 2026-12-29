import Foundation
import CoreGraphics

// MARK: - 基础几何类型

public struct NormalizedPoint: Codable, Equatable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

public struct NormalizedRect: Codable, Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public static let full = NormalizedRect(x: 0, y: 0, width: 1, height: 1)
}

public struct RGBA: Equatable, Sendable {
    public var r: Double
    public var g: Double
    public var b: Double
    public var a: Double

    public init(r: Double, g: Double, b: Double, a: Double = 1.0) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    public static func fromHex(_ hex: String, fallback: RGBA = RGBA(r: 0.125, g: 0.129, b: 0.141, a: 1.0)) -> RGBA {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        guard cleaned.count == 6 || cleaned.count == 8, let value = UInt64(cleaned, radix: 16) else {
            return fallback
        }
        if cleaned.count == 6 {
            let r = Double((value >> 16) & 0xFF) / 255.0
            let g = Double((value >> 8) & 0xFF) / 255.0
            let b = Double(value & 0xFF) / 255.0
            return RGBA(r: r, g: g, b: b, a: 1.0)
        } else {
            let r = Double((value >> 24) & 0xFF) / 255.0
            let g = Double((value >> 16) & 0xFF) / 255.0
            let b = Double((value >> 8) & 0xFF) / 255.0
            let a = Double(value & 0xFF) / 255.0
            return RGBA(r: r, g: g, b: b, a: a)
        }
    }

    public func toHex() -> String {
        let ri = Int(max(0, min(1, r)) * 255.0 + 0.5)
        let gi = Int(max(0, min(1, g)) * 255.0 + 0.5)
        let bi = Int(max(0, min(1, b)) * 255.0 + 0.5)
        return String(format: "#%02X%02X%02X", ri, gi, bi)
    }
}

// MARK: - .screencut project.json 模型

public struct ProjectModel: Codable, Equatable, Sendable {
    public var name: String
    public var presetSourceID: String?
    public var sequences: [SequenceModel]
    public var style: StyleModel
    public var features: FeaturesModel?

    public init(
        name: String,
        presetSourceID: String? = "builtin-default",
        sequences: [SequenceModel],
        style: StyleModel = StyleModel(),
        features: FeaturesModel? = FeaturesModel()
    ) {
        self.name = name
        self.presetSourceID = presetSourceID
        self.sequences = sequences
        self.style = style
        self.features = features
    }
}

public struct SequenceModel: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var type: String
    public var sessionIndex: Double?
    public var slices: [SliceModel]
    public var magnifications: [MagnificationModel]

    public init(
        id: String = UUID().uuidString,
        name: String = "默认",
        type: String = "recording",
        sessionIndex: Double? = 0,
        slices: [SliceModel] = [],
        magnifications: [MagnificationModel] = []
    ) {
        self.id = id
        self.name = name
        self.type = type
        self.sessionIndex = sessionIndex
        self.slices = slices
        self.magnifications = magnifications
    }
}

public struct SliceModel: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var sourceStartMs: Double
    public var sourceEndMs: Double
    public var playbackRate: Double?
    public var microphoneGain: Double?
    public var systemGain: Double?
    public var pointerHidden: Bool?
    public var rawPointerMotion: Bool?

    public init(
        id: String = UUID().uuidString,
        sourceStartMs: Double,
        sourceEndMs: Double,
        playbackRate: Double? = 1.0,
        microphoneGain: Double? = 1.0,
        systemGain: Double? = 1.0,
        pointerHidden: Bool? = false,
        rawPointerMotion: Bool? = false
    ) {
        self.id = id
        self.sourceStartMs = sourceStartMs
        self.sourceEndMs = sourceEndMs
        self.playbackRate = playbackRate
        self.microphoneGain = microphoneGain
        self.systemGain = systemGain
        self.pointerHidden = pointerHidden
        self.rawPointerMotion = rawPointerMotion
    }

    public var effectiveRate: Double {
        let r = playbackRate ?? 1.0
        return r > 0 ? r : 1.0
    }

    public var sourceDurationMs: Double {
        max(0, sourceEndMs - sourceStartMs)
    }

    public var outputDurationMs: Double {
        sourceDurationMs / effectiveRate
    }
}

public struct MagnificationModel: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var type: String?
    public var zoom: Double
    public var targetNormalized: NormalizedPoint?
    public var sourceStartMs: Double
    public var sourceEndMs: Double
    public var edgeAffinity: Double?
    public var instant: Bool?
    public var disabled: Bool?
    public var generated: Bool?

    public init(
        id: String = UUID().uuidString,
        type: String? = "manual",
        zoom: Double = 1.5,
        targetNormalized: NormalizedPoint? = NormalizedPoint(x: 0.5, y: 0.5),
        sourceStartMs: Double,
        sourceEndMs: Double,
        edgeAffinity: Double? = 0.25,
        instant: Bool? = false,
        disabled: Bool? = false,
        generated: Bool? = false
    ) {
        self.id = id
        self.type = type
        self.zoom = zoom
        self.targetNormalized = targetNormalized
        self.sourceStartMs = sourceStartMs
        self.sourceEndMs = sourceEndMs
        self.edgeAffinity = edgeAffinity
        self.instant = instant
        self.disabled = disabled
        self.generated = generated
    }

    public var target: NormalizedPoint {
        targetNormalized ?? NormalizedPoint(x: 0.5, y: 0.5)
    }
}

public struct BasePresentation: Codable, Equatable, Sendable {
    public var type: String?
    public var cameraHidden: Bool?
    public var cameraAnchor: String?
    public var cameraAspect: String?
    public var cameraFraction: Double?
    public var cameraRadius: Double?
    public var cameraMirrored: Bool?

    public init(type: String? = "both") {
        self.type = type
    }
}

public struct StyleModel: Codable, Equatable, Sendable {
    public var backdropMode: String?
    public var backdropColor: String?
    public var backdropBlur: Double?
    public var wallpaperID: String?
    public var canvasAspect: NormalizedPoint?
    public var canvasPaddingScale: Double?
    public var cropNormalized: NormalizedRect?
    public var screenRadius: Double?
    public var shadowOpacity: Double?
    public var shadowSoftness: Double?
    public var shadowOffset: Double?
    public var shadowAngleDegrees: Double?
    public var masterGain: Double?
    public var basePresentation: BasePresentation?
    public var cameraHidden: Bool?
    public var cameraAnchor: String?
    public var cameraAspect: String?
    public var cameraCenterNormalized: NormalizedPoint?
    public var cameraFraction: Double?
    public var cameraRadius: Double?
    public var cameraMirrored: Bool?
    public var cameraZoomScale: Double?
    public var defaultZoomLevel: Double?
    public var pointerHidden: Bool?
    public var pointerScale: Double?
    public var watermarkEnabled: Bool?
    public var watermarkText: String?
    public var beautyEnabled: Bool?
    public var beautySmooth: Double?
    public var beautyBrighten: Double?

    public init(
        backdropMode: String? = "color",
        backdropColor: String? = "#202124",
        backdropBlur: Double? = 0,
        wallpaperID: String? = nil,
        canvasAspect: NormalizedPoint? = NormalizedPoint(x: 16, y: 9),
        canvasPaddingScale: Double? = 1.1,
        cropNormalized: NormalizedRect? = .full,
        screenRadius: Double? = 20,
        shadowOpacity: Double? = 0.5,
        shadowSoftness: Double? = 20,
        shadowOffset: Double? = 25,
        shadowAngleDegrees: Double? = 90,
        masterGain: Double? = 1.0,
        basePresentation: BasePresentation? = BasePresentation(type: "both"),
        cameraHidden: Bool? = false,
        cameraAnchor: String? = "bottom-right",
        cameraAspect: String? = "square",
        cameraCenterNormalized: NormalizedPoint? = NormalizedPoint(x: 1, y: 1),
        cameraFraction: Double? = 0.3,
        cameraRadius: Double? = 0.25,
        cameraMirrored: Bool? = false,
        cameraZoomScale: Double? = 0.7,
        defaultZoomLevel: Double? = 1.5,
        pointerHidden: Bool? = false,
        pointerScale: Double? = 2.0,
        watermarkEnabled: Bool? = false,
        watermarkText: String? = "ScreenCut",
        beautyEnabled: Bool? = false,
        beautySmooth: Double? = 0.45,
        beautyBrighten: Double? = 0.12
    ) {
        self.backdropMode = backdropMode
        self.backdropColor = backdropColor
        self.backdropBlur = backdropBlur
        self.wallpaperID = wallpaperID
        self.canvasAspect = canvasAspect
        self.canvasPaddingScale = canvasPaddingScale
        self.cropNormalized = cropNormalized
        self.screenRadius = screenRadius
        self.shadowOpacity = shadowOpacity
        self.shadowSoftness = shadowSoftness
        self.shadowOffset = shadowOffset
        self.shadowAngleDegrees = shadowAngleDegrees
        self.masterGain = masterGain
        self.basePresentation = basePresentation
        self.cameraHidden = cameraHidden
        self.cameraAnchor = cameraAnchor
        self.cameraAspect = cameraAspect
        self.cameraCenterNormalized = cameraCenterNormalized
        self.cameraFraction = cameraFraction
        self.cameraRadius = cameraRadius
        self.cameraMirrored = cameraMirrored
        self.cameraZoomScale = cameraZoomScale
        self.defaultZoomLevel = defaultZoomLevel
        self.pointerHidden = pointerHidden
        self.pointerScale = pointerScale
        self.watermarkEnabled = watermarkEnabled
        self.watermarkText = watermarkText
        self.beautyEnabled = beautyEnabled
        self.beautySmooth = beautySmooth
        self.beautyBrighten = beautyBrighten
    }
}

public struct FeaturesModel: Codable, Equatable, Sendable {
    public var export: ExportSettings?

    public init(export: ExportSettings? = ExportSettings()) {
        self.export = export
    }
}

public struct ExportSettings: Codable, Equatable, Sendable {
    public var resolution: Int?
    public var fps: Int?
    public var quality: String?
    public var format: String?
    public var hevc: Bool?
    public var burnSubtitles: Bool?
    public var exportSRT: Bool?
    public var fileName: String?
    public var directoryPath: String?

    public init(
        resolution: Int? = 1080,
        fps: Int? = 60,
        quality: String? = "standard",
        format: String? = "mp4",
        hevc: Bool? = false,
        burnSubtitles: Bool? = false,
        exportSRT: Bool? = true,
        fileName: String? = nil,
        directoryPath: String? = nil
    ) {
        self.resolution = resolution
        self.fps = fps
        self.quality = quality
        self.format = format
        self.hevc = hevc
        self.burnSubtitles = burnSubtitles
        self.exportSRT = exportSRT
        self.fileName = fileName
        self.directoryPath = directoryPath
    }
}

// MARK: - 字幕模型

public struct SubtitleDocument: Codable, Equatable, Sendable {
    public var cues: [SubtitleCue]

    public init(cues: [SubtitleCue] = []) {
        self.cues = cues
    }
}

public struct SubtitleCue: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var sourceStartMs: Double
    public var sourceEndMs: Double
    public var text: String

    public init(id: String = UUID().uuidString, sourceStartMs: Double, sourceEndMs: Double, text: String) {
        self.id = id
        self.sourceStartMs = sourceStartMs
        self.sourceEndMs = sourceEndMs
        self.text = text
    }
}

// MARK: - 通道资源

public struct ChannelAsset: Equatable, Identifiable, Sendable {
    public var id: String { url.lastPathComponent }
    public var index: Int
    public var kind: String // display | webcam | microphone | system-audio
    public var sessionIndex: Int
    public var url: URL

    public init(index: Int, kind: String, sessionIndex: Int, url: URL) {
        self.index = index
        self.kind = kind
        self.sessionIndex = sessionIndex
        self.url = url
    }
}

// MARK: - 完整工程包

public struct ProjectPackage: Equatable, Sendable {
    public var url: URL
    public var model: ProjectModel
    public var channels: [ChannelAsset]
    public var subtitles: SubtitleDocument?

    public init(url: URL, model: ProjectModel, channels: [ChannelAsset], subtitles: SubtitleDocument? = nil) {
        self.url = url
        self.model = model
        self.channels = channels
        self.subtitles = subtitles
    }

    public var primarySequence: SequenceModel {
        model.sequences.first ?? SequenceModel(slices: [], magnifications: [])
    }

    public var displayVideoURL: URL? {
        channels.first(where: { $0.kind == "display" })?.url
    }

    public var webcamVideoURL: URL? {
        channels.first(where: { $0.kind == "webcam" })?.url
    }

    public var microphoneAudioURL: URL? {
        channels.first(where: { $0.kind == "microphone" })?.url
    }

    public var systemAudioURL: URL? {
        channels.first(where: { $0.kind == "system-audio" })?.url
    }

    public var timeMap: TimeMap {
        TimeMap(slices: primarySequence.slices)
    }

    public var zoomSchedule: ZoomSchedule {
        ZoomSchedule(magnifications: primarySequence.magnifications, timeMap: timeMap)
    }
}
