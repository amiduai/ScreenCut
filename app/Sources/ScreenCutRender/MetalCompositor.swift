import Foundation
@preconcurrency import AVFoundation
import CoreImage
import CoreImage.CIFilterBuiltins
import CoreGraphics
import ScreenCutCore
#if canImport(AppKit)
import AppKit
#endif

// MARK: - 渲染指令（不可变快照）

public final class ScreenCutRenderConfig: @unchecked Sendable {
    public let canvasSize: CGSize
    public let style: StyleModel
    public let zoomSchedule: ZoomSchedule
    public let screenTrackID: CMPersistentTrackID
    public let webcamTrackID: CMPersistentTrackID?
    public let screenNaturalSize: CGSize
    public let webcamNaturalSize: CGSize?
    public let backdropImage: CIImage?

    public init(
        canvasSize: CGSize,
        style: StyleModel,
        zoomSchedule: ZoomSchedule,
        screenTrackID: CMPersistentTrackID,
        webcamTrackID: CMPersistentTrackID?,
        screenNaturalSize: CGSize,
        webcamNaturalSize: CGSize?,
        backdropImage: CIImage?
    ) {
        self.canvasSize = canvasSize
        self.style = style
        self.zoomSchedule = zoomSchedule
        self.screenTrackID = screenTrackID
        self.webcamTrackID = webcamTrackID
        self.screenNaturalSize = screenNaturalSize
        self.webcamNaturalSize = webcamNaturalSize
        self.backdropImage = backdropImage
    }
}

public final class ScreenCutCompositionInstruction: NSObject, AVVideoCompositionInstructionProtocol, @unchecked Sendable {
    public let timeRange: CMTimeRange
    public let enablePostProcessing: Bool = false
    public let containsTweening: Bool = true
    public let requiredSourceTrackIDs: [NSValue]?
    public let passthroughTrackID: CMPersistentTrackID = kCMPersistentTrackID_Invalid
    public let config: ScreenCutRenderConfig

    public init(timeRange: CMTimeRange, config: ScreenCutRenderConfig) {
        self.timeRange = timeRange
        self.config = config
        var ids: [NSValue] = [NSNumber(value: config.screenTrackID)]
        if let camID = config.webcamTrackID {
            ids.append(NSNumber(value: camID))
        }
        self.requiredSourceTrackIDs = ids
        super.init()
    }
}

// MARK: - GPU (CoreImage/Metal) 合成器

public final class ScreenCutCompositor: NSObject, AVVideoCompositing, @unchecked Sendable {
    private let ciContext: CIContext = {
        if let device = MTLCreateSystemDefaultDevice() {
            return CIContext(mtlDevice: device, options: [.cacheIntermediates: false])
        }
        return CIContext(options: [.useSoftwareRenderer: false])
    }()

    public var sourcePixelBufferAttributes: [String: any Sendable]? {
        [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
    }

    public var requiredPixelBufferAttributesForRenderContext: [String: any Sendable] {
        [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
    }

    public func renderContextChanged(_ newRenderContext: AVVideoCompositionRenderContext) {}

    public func startRequest(_ request: AVAsynchronousVideoCompositionRequest) {
        guard let instruction = request.videoCompositionInstruction as? ScreenCutCompositionInstruction,
              let outputBuffer = request.renderContext.newPixelBuffer() else {
            request.finish(with: NSError(domain: "ScreenCutCompositor", code: -1))
            return
        }

        let cfg = instruction.config
        let canvasW = cfg.canvasSize.width
        let canvasH = cfg.canvasSize.height
        let canvasRect = CGRect(x: 0, y: 0, width: canvasW, height: canvasH)
        let outputMs = CMTimeGetSeconds(request.compositionTime) * 1000.0

        // 1. 背景层（纯色 / 渐变 / 系统壁纸）
        var composite = makeBackdrop(canvasRect: canvasRect, style: cfg.style, wallpaper: cfg.backdropImage)

        // 2. 屏幕画面几何 + 平滑缩放
        if let screenBuffer = request.sourceFrame(byTrackID: cfg.screenTrackID) {
            let screenImg = CIImage(cvPixelBuffer: screenBuffer)
            let srcExtent = screenImg.extent
            let paddingScale = max(1.0, cfg.style.canvasPaddingScale ?? 1.1)
            let targetMaxW = canvasW / paddingScale
            let targetMaxH = canvasH / paddingScale

            let aspect = srcExtent.height > 0 ? (srcExtent.width / srcExtent.height) : (16.0 / 9.0)
            var frameW = targetMaxW
            var frameH = frameW / aspect
            if frameH > targetMaxH {
                frameH = targetMaxH
                frameW = frameH * aspect
            }
            let frameX = (canvasW - frameW) * 0.5
            let frameY = (canvasH - frameH) * 0.5
            let frameRect = CGRect(x: frameX, y: frameY, width: frameW, height: frameH)

            // 动态缩放采样（cubic ease-in-out）
            let zoom = cfg.zoomSchedule.sample(atOutputMs: outputMs)
            let zoomedScreen: CIImage
            if zoom.zoom > 1.001 {
                let cropW = srcExtent.width / zoom.zoom
                let cropH = srcExtent.height / zoom.zoom
                // CoreImage 坐标系原点在左下，工程 targetNormalized 原点在左上
                let centerX = srcExtent.minX + zoom.centerX * srcExtent.width
                let centerY = srcExtent.minY + (1.0 - zoom.centerY) * srcExtent.height
                var cropX = centerX - cropW * 0.5
                var cropY = centerY - cropH * 0.5
                cropX = max(srcExtent.minX, min(srcExtent.maxX - cropW, cropX))
                cropY = max(srcExtent.minY, min(srcExtent.maxY - cropH, cropY))
                let cropped = screenImg.cropped(to: CGRect(x: cropX, y: cropY, width: cropW, height: cropH))
                let sx = frameW / cropW
                let sy = frameH / cropH
                zoomedScreen = cropped
                    .transformed(by: CGAffineTransform(translationX: -cropX, y: -cropY))
                    .transformed(by: CGAffineTransform(scaleX: sx, y: sy))
                    .transformed(by: CGAffineTransform(translationX: frameX, y: frameY))
            } else {
                let sx = frameW / max(1, srcExtent.width)
                let sy = frameH / max(1, srcExtent.height)
                zoomedScreen = screenImg
                    .transformed(by: CGAffineTransform(translationX: -srcExtent.minX, y: -srcExtent.minY))
                    .transformed(by: CGAffineTransform(scaleX: sx, y: sy))
                    .transformed(by: CGAffineTransform(translationX: frameX, y: frameY))
            }

            // 缩放圆角半径以适配不同输出分辨率
            let radius = CGFloat(cfg.style.screenRadius ?? 20.0) * (canvasW / 1920.0)

            // 3. 阴影层
            let shadowOpacity = cfg.style.shadowOpacity ?? 0.5
            if shadowOpacity > 0.01 {
                let softness = CGFloat(cfg.style.shadowSoftness ?? 20.0) * (canvasW / 1920.0)
                let offsetDist = CGFloat(cfg.style.shadowOffset ?? 25.0) * (canvasW / 1920.0)
                let angleRad = (cfg.style.shadowAngleDegrees ?? 90.0) * .pi / 180.0
                let dx = CGFloat(cos(angleRad)) * offsetDist
                let dy = -CGFloat(sin(angleRad)) * offsetDist

                let shadowRect = frameRect.offsetBy(dx: dx, dy: dy)
                if let shadowMask = makeRoundedMask(rect: shadowRect, radius: radius, canvasRect: canvasRect) {
                    let blur = CIFilter.gaussianBlur()
                    blur.inputImage = shadowMask
                    blur.radius = Float(max(1, softness * 0.6))
                    let blurred = (blur.outputImage ?? shadowMask).cropped(to: canvasRect)
                    let black = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: shadowOpacity)).cropped(to: canvasRect)
                    let shadow = black.applyingFilter("CIBlendWithMask", parameters: [
                        kCIInputBackgroundImageKey: CIImage(color: .clear).cropped(to: canvasRect),
                        kCIInputMaskImageKey: blurred
                    ])
                    composite = shadow.composited(over: composite)
                }
            }

            // 4. 圆角裁剪屏幕并叠加
            if let mask = makeRoundedMask(rect: frameRect, radius: radius, canvasRect: canvasRect) {
                let roundedScreen = zoomedScreen.applyingFilter("CIBlendWithMask", parameters: [
                    kCIInputBackgroundImageKey: CIImage(color: .clear).cropped(to: canvasRect),
                    kCIInputMaskImageKey: mask
                ])
                composite = roundedScreen.composited(over: composite)
            } else {
                composite = zoomedScreen.composited(over: composite)
            }
        }

        // 5. 摄像头画中画（可选）
        let hideCam = cfg.style.cameraHidden == true
            || cfg.style.basePresentation?.cameraHidden == true
            || cfg.style.basePresentation?.type == "screen"
        if !hideCam, let camID = cfg.webcamTrackID, let camBuffer = request.sourceFrame(byTrackID: camID) {
            var camImg = CIImage(cvPixelBuffer: camBuffer)
            let ext = camImg.extent
            let side = min(ext.width, ext.height)
            let sqRect = CGRect(x: ext.midX - side * 0.5, y: ext.midY - side * 0.5, width: side, height: side)
            camImg = camImg.cropped(to: sqRect)
            if cfg.style.cameraMirrored == true {
                camImg = camImg
                    .transformed(by: CGAffineTransform(translationX: -sqRect.midX, y: -sqRect.midY))
                    .transformed(by: CGAffineTransform(scaleX: -1, y: 1))
                    .transformed(by: CGAffineTransform(translationX: sqRect.midX, y: sqRect.midY))
            }

            // 轻量 GPU 美颜（磨皮 + 提亮，零模型依赖，60fps 实时）
            if cfg.style.beautyEnabled == true {
                let smooth = max(0, min(1, cfg.style.beautySmooth ?? 0.45))
                let brighten = max(0, min(1, cfg.style.beautyBrighten ?? 0.12))
                if smooth > 0.02 {
                    let nr = CIFilter.noiseReduction()
                    nr.inputImage = camImg
                    nr.noiseLevel = Float(0.015 + smooth * 0.055)
                    nr.sharpness = Float(0.55 - smooth * 0.25)
                    if let smoothed = nr.outputImage?.cropped(to: sqRect) {
                        camImg = smoothed
                    }
                }
                if brighten > 0.01 {
                    let exp = CIFilter.exposureAdjust()
                    exp.inputImage = camImg
                    exp.ev = Float(brighten * 0.85)
                    if let lifted = exp.outputImage?.cropped(to: sqRect) {
                        camImg = lifted
                    }
                }
                let tone = CIFilter.colorControls()
                tone.inputImage = camImg
                tone.saturation = Float(1.0 + brighten * 0.10)
                tone.contrast = Float(1.0 + smooth * 0.04)
                if let toned = tone.outputImage?.cropped(to: sqRect) {
                    camImg = toned
                }
            }

            let frac = max(0.1, min(0.55, cfg.style.cameraFraction ?? 0.3))
            let pipSize = min(canvasW, canvasH) * frac
            let margin = min(canvasW, canvasH) * 0.045
            let anchor = cfg.style.cameraAnchor ?? "bottom-right"
            let pipX: CGFloat = anchor.contains("left") ? margin : (canvasW - pipSize - margin)
            let pipY: CGFloat = anchor.contains("top") ? (canvasH - pipSize - margin) : margin
            let pipRect = CGRect(x: pipX, y: pipY, width: pipSize, height: pipSize)

            let scale = pipSize / max(1, side)
            let placed = camImg
                .transformed(by: CGAffineTransform(translationX: -sqRect.minX, y: -sqRect.minY))
                .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
                .transformed(by: CGAffineTransform(translationX: pipX, y: pipY))

            let camRadius = pipSize * CGFloat(max(0, min(0.5, cfg.style.cameraRadius ?? 0.25)))
            if let mask = makeRoundedMask(rect: pipRect, radius: camRadius, canvasRect: canvasRect) {
                let roundedCam = placed.applyingFilter("CIBlendWithMask", parameters: [
                    kCIInputBackgroundImageKey: CIImage(color: .clear).cropped(to: canvasRect),
                    kCIInputMaskImageKey: mask
                ])
                composite = roundedCam.composited(over: composite)
            }
        }

        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        ciContext.render(composite.cropped(to: canvasRect), to: outputBuffer, bounds: canvasRect, colorSpace: colorSpace)
        request.finish(withComposedVideoFrame: outputBuffer)
    }

    private func makeBackdrop(canvasRect: CGRect, style: StyleModel, wallpaper: CIImage?) -> CIImage {
        let mode = style.backdropMode ?? "color"
        if (mode == "system" || mode == "wallpaper"), let wp = wallpaper {
            let ext = wp.extent
            let sx = canvasRect.width / max(1, ext.width)
            let sy = canvasRect.height / max(1, ext.height)
            let s = max(sx, sy)
            var img = wp
                .transformed(by: CGAffineTransform(translationX: -ext.midX, y: -ext.midY))
                .transformed(by: CGAffineTransform(scaleX: s, y: s))
                .transformed(by: CGAffineTransform(translationX: canvasRect.midX, y: canvasRect.midY))
                .cropped(to: canvasRect)
            if let blurAmt = style.backdropBlur, blurAmt > 0.5 {
                let blur = CIFilter.gaussianBlur()
                blur.inputImage = img
                blur.radius = Float(blurAmt * 18.0)
                img = (blur.outputImage ?? img).cropped(to: canvasRect)
            }
            return img
        }

        if mode == "gradient" {
            let preset = style.wallpaperID ?? "aurora"
            return makeStudioGradient(preset: preset, canvasRect: canvasRect)
        }

        let rgba = RGBA.fromHex(style.backdropColor ?? "#202124")
        return CIImage(color: CIColor(red: rgba.r, green: rgba.g, blue: rgba.b, alpha: 1.0)).cropped(to: canvasRect)
    }

    private func makeStudioGradient(preset: String, canvasRect: CGRect) -> CIImage {
        let palettes: [String: (CIColor, CIColor, CIColor)] = [
            "aurora": (
                CIColor(red: 0.16, green: 0.24, blue: 0.56, alpha: 1),
                CIColor(red: 0.42, green: 0.26, blue: 0.72, alpha: 1),
                CIColor(red: 0.10, green: 0.58, blue: 0.74, alpha: 1)
            ),
            "sunset": (
                CIColor(red: 0.96, green: 0.52, blue: 0.36, alpha: 1),
                CIColor(red: 0.86, green: 0.28, blue: 0.52, alpha: 1),
                CIColor(red: 0.32, green: 0.20, blue: 0.56, alpha: 1)
            ),
            "ocean": (
                CIColor(red: 0.06, green: 0.26, blue: 0.52, alpha: 1),
                CIColor(red: 0.08, green: 0.52, blue: 0.72, alpha: 1),
                CIColor(red: 0.22, green: 0.76, blue: 0.78, alpha: 1)
            ),
            "forest": (
                CIColor(red: 0.08, green: 0.26, blue: 0.24, alpha: 1),
                CIColor(red: 0.14, green: 0.48, blue: 0.38, alpha: 1),
                CIColor(red: 0.52, green: 0.74, blue: 0.46, alpha: 1)
            ),
            "peach": (
                CIColor(red: 0.98, green: 0.78, blue: 0.68, alpha: 1),
                CIColor(red: 0.94, green: 0.56, blue: 0.64, alpha: 1),
                CIColor(red: 0.66, green: 0.52, blue: 0.88, alpha: 1)
            ),
            "midnight": (
                CIColor(red: 0.07, green: 0.09, blue: 0.16, alpha: 1),
                CIColor(red: 0.14, green: 0.16, blue: 0.28, alpha: 1),
                CIColor(red: 0.24, green: 0.22, blue: 0.40, alpha: 1)
            )
        ]
        let (c0, c1, c2) = palettes[preset] ?? palettes["aurora"]!

        let base = CIFilter.linearGradient()
        base.point0 = CGPoint(x: 0, y: canvasRect.height)
        base.point1 = CGPoint(x: canvasRect.width, y: 0)
        base.color0 = c0
        base.color1 = c1
        var img = (base.outputImage ?? CIImage(color: c0)).cropped(to: canvasRect)

        // 叠加柔和径向光斑，做出类似 macOS Sequoia / Screen Studio 的高级弥散渐变
        let glow = CIFilter.radialGradient()
        glow.center = CGPoint(x: canvasRect.width * 0.78, y: canvasRect.height * 0.76)
        glow.radius0 = 0
        glow.radius1 = Float(max(canvasRect.width, canvasRect.height) * 0.72)
        glow.color0 = CIColor(red: c2.red, green: c2.green, blue: c2.blue, alpha: 0.78)
        glow.color1 = CIColor(red: c2.red, green: c2.green, blue: c2.blue, alpha: 0.0)
        if let g = glow.outputImage?.cropped(to: canvasRect) {
            img = g.composited(over: img).cropped(to: canvasRect)
        }
        return img
    }

    private func makeRoundedMask(rect: CGRect, radius: CGFloat, canvasRect: CGRect) -> CIImage? {
        let gen = CIFilter.roundedRectangleGenerator()
        gen.extent = rect
        gen.radius = Float(max(0, min(radius, min(rect.width, rect.height) * 0.5)))
        gen.color = .white
        guard let whiteRect = gen.outputImage else { return nil }
        return whiteRect.composited(over: CIImage(color: .black).cropped(to: canvasRect)).cropped(to: canvasRect)
    }

    public static func loadSystemWallpaper() -> CIImage? {
        #if canImport(AppKit)
        if let screen = NSScreen.main,
           let url = NSWorkspace.shared.desktopImageURL(for: screen),
           let img = CIImage(contentsOf: url) {
            return img
        }
        #endif
        return nil
    }
}
