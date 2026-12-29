import Foundation
import AVFoundation
import SwiftUI
import AppKit
import ScreenCutCore
import ScreenCutRender
import ScreenCutCapture

@MainActor
public final class StudioViewModel: ObservableObject {
    @Published public var package: ProjectPackage?
    @Published public var player: AVPlayer = AVPlayer()
    @Published public var isPlaying = false
    @Published public var currentOutputMs: Double = 0
    @Published public var totalOutputMs: Double = 0
    @Published public var currentZoom: ZoomState = .identity
    @Published public var statusMessage: String = "打开一个 .screencut 工程，或点击「录制」新建"
    @Published public var errorMessage: String?

    // 导出状态
    @Published public var isExporting = false
    @Published public var exportProgress: Double = 0
    @Published public var lastExportURL: URL?
    @Published public var exportResolution: Int = 1080
    @Published public var exportFPS: Int = 60
    @Published public var exportHEVC: Bool = false
    @Published public var exportSRT: Bool = true

    // 录制状态
    @Published public var showRecordSheet = false
    @Published public var availableDisplays: [CaptureDisplayInfo] = []
    @Published public var selectedDisplayID: CGDirectDisplayID = 0
    @Published public var recordFPS: Int = 60
    @Published public var recordSystemAudio: Bool = true
    @Published public var isRecording = false
    @Published public var isLoadingDisplays = false
    @Published public var recordError: String?
    @Published public var hasScreenCapturePermission = false

    // 剪辑选中态与撤销栈
    @Published public var selectedSliceID: String?
    @Published public var canUndo = false
    @Published public var canRedo = false
    @Published public var hasMotionTrack = false

    private var undoStack: [ProjectModel] = []
    private var redoStack: [ProjectModel] = []
    private var motionTrack: MotionTrack?
    private let captureEngine = CaptureEngine()
    private var timeObserver: Any?
    private var rebuildTask: Task<Void, Never>?
    private var currentBundle: CompositionBundle?

    public init() {
        setupTimeObserver()
        // 若启动参数携带工程路径则自动打开
        if let argPath = CommandLine.arguments.dropFirst().first(where: { $0.hasSuffix(".screencut") }) {
            let url = URL(fileURLWithPath: argPath)
            if FileManager.default.fileExists(atPath: url.path) {
                openProject(url: url)
            }
        }
    }

    private func setupTimeObserver() {
        let interval = CMTime(seconds: 1.0 / 30.0, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            Task { @MainActor in
                guard let self else { return }
                let ms = max(0, CMTimeGetSeconds(time) * 1000.0)
                self.currentOutputMs = ms
                if let pkg = self.package {
                    self.currentZoom = pkg.zoomSchedule.sample(atOutputMs: ms)
                }
                if self.player.rate == 0 {
                    self.isPlaying = false
                }
            }
        }
    }

    // MARK: - 打开 / 保存工程

    public func openProjectPicker() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.treatsFilePackagesAsDirectories = false
        panel.message = "请选择 .screencut 工程包"
        if panel.runModal() == .OK, let url = panel.url {
            openProject(url: url)
        }
    }

    public func openProject(url: URL) {
        do {
            let pkg = try ProjectLoader.load(from: url)
            self.package = pkg
            self.exportResolution = pkg.model.features?.export?.resolution ?? 1080
            self.exportFPS = pkg.model.features?.export?.fps ?? 60
            self.exportHEVC = pkg.model.features?.export?.hevc ?? false
            self.exportSRT = pkg.model.features?.export?.exportSRT ?? true
            self.totalOutputMs = pkg.timeMap.totalOutputMs
            self.currentOutputMs = 0
            self.selectedSliceID = pkg.primarySequence.slices.first?.id
            self.undoStack.removeAll()
            self.redoStack.removeAll()
            self.syncUndoFlags()
            self.motionTrack = MotionTrack.load(from: url)
            self.hasMotionTrack = (self.motionTrack?.clicks.isEmpty == false)
            self.statusMessage = self.hasMotionTrack
                ? "已加载：\(pkg.model.name)（检测到 \(self.motionTrack!.clicks.count) 次点击，可一键自动缩放）"
                : "已加载：\(pkg.model.name)"
            self.errorMessage = nil
            rebuildComposition(preservePosition: false)
        } catch {
            self.errorMessage = error.localizedDescription
        }
    }

    public func saveCopyPicker() {
        guard let pkg = package else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(pkg.model.name)-copy.screencut"
        panel.message = "另存为新的 .screencut 工程副本（不会覆盖原工程）"
        if panel.runModal() == .OK, let dest = panel.url {
            do {
                try ProjectLoader.saveCopy(package: pkg, to: dest)
                statusMessage = "已保存副本：\(dest.lastPathComponent)"
            } catch {
                errorMessage = "保存副本失败：\(error.localizedDescription)"
            }
        }
    }

    // MARK: - 实时合成重建

    public func scheduleRebuild() {
        rebuildTask?.cancel()
        rebuildTask = Task {
            try? await Task.sleep(nanoseconds: 140_000_000)
            guard !Task.isCancelled else { return }
            rebuildComposition(preservePosition: true)
        }
    }

    public func rebuildComposition(preservePosition: Bool) {
        guard let pkg = package else { return }
        let seekMs = preservePosition ? currentOutputMs : 0
        let wasPlaying = isPlaying

        Task {
            do {
                let bundle = try await CompositionBuilder.build(
                    package: pkg,
                    resolutionHeight: min(1080, exportResolution),
                    fpsOverride: exportFPS
                )
                self.currentBundle = bundle
                self.totalOutputMs = bundle.durationMs
                let item = AVPlayerItem(asset: bundle.composition)
                item.videoComposition = bundle.videoComposition
                item.audioMix = bundle.audioMix
                self.player.replaceCurrentItem(with: item)
                let targetTime = CMTime(seconds: seekMs / 1000.0, preferredTimescale: 600)
                await self.player.seek(to: targetTime, toleranceBefore: .zero, toleranceAfter: .zero)
                self.currentZoom = pkg.zoomSchedule.sample(atOutputMs: seekMs)
                if wasPlaying {
                    self.player.play()
                    self.isPlaying = true
                }
            } catch {
                self.player.replaceCurrentItem(with: nil)
                self.isPlaying = false
                self.errorMessage = "无法加载工程画面：\(error.localizedDescription)"
                self.statusMessage = "工程画面加载失败（视频文件可能损坏）"
            }
        }
    }

    // MARK: - 播放控制

    public func togglePlay() {
        guard package != nil else { return }
        if isPlaying {
            player.pause()
            isPlaying = false
        } else {
            if currentOutputMs >= totalOutputMs - 40 {
                seek(toOutputMs: 0)
            }
            player.play()
            isPlaying = true
        }
    }

    public func seek(toOutputMs ms: Double) {
        let clamped = max(0, min(totalOutputMs, ms))
        currentOutputMs = clamped
        let time = CMTime(seconds: clamped / 1000.0, preferredTimescale: 600)
        player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
        if let pkg = package {
            currentZoom = pkg.zoomSchedule.sample(atOutputMs: clamped)
        }
    }

    // MARK: - 撤销 / 重做

    private func pushUndoSnapshot() {
        guard let pkg = package else { return }
        undoStack.append(pkg.model)
        if undoStack.count > 40 {
            undoStack.removeFirst()
        }
        redoStack.removeAll()
        syncUndoFlags()
    }

    private func syncUndoFlags() {
        canUndo = !undoStack.isEmpty
        canRedo = !redoStack.isEmpty
    }

    public func undo() {
        guard var pkg = package, let prev = undoStack.popLast() else { return }
        redoStack.append(pkg.model)
        pkg.model = prev
        package = pkg
        syncUndoFlags()
        scheduleRebuild()
        statusMessage = "已撤销上一步操作"
    }

    public func redo() {
        guard var pkg = package, let next = redoStack.popLast() else { return }
        undoStack.append(pkg.model)
        pkg.model = next
        package = pkg
        syncUndoFlags()
        scheduleRebuild()
        statusMessage = "已重做操作"
    }

    // MARK: - 时间线切刀 / 删除 / 倍速

    public func splitAtPlayhead() {
        guard var pkg = package, !pkg.model.sequences.isEmpty else { return }
        let tm = pkg.timeMap
        guard let seg = tm.segments.first(where: { currentOutputMs > $0.outputStartMs + 120 && currentOutputMs < $0.outputEndMs - 120 }) else {
            statusMessage = "请将播放头移到片段中间后再切分"
            return
        }
        let splitSourceMs = seg.sourceStartMs + (currentOutputMs - seg.outputStartMs) * seg.rate
        guard let idx = pkg.model.sequences[0].slices.firstIndex(where: { $0.id == seg.slice.id }) else { return }

        pushUndoSnapshot()
        let orig = pkg.model.sequences[0].slices[idx]
        var left = orig
        left.sourceEndMs = splitSourceMs
        let right = SliceModel(
            id: UUID().uuidString,
            sourceStartMs: splitSourceMs,
            sourceEndMs: orig.sourceEndMs,
            playbackRate: orig.playbackRate,
            microphoneGain: orig.microphoneGain,
            systemGain: orig.systemGain,
            pointerHidden: orig.pointerHidden,
            rawPointerMotion: orig.rawPointerMotion
        )
        pkg.model.sequences[0].slices.replaceSubrange(idx...idx, with: [left, right])
        selectedSliceID = right.id
        package = pkg
        scheduleRebuild()
        statusMessage = "已在 \(formatTime(currentOutputMs)) 切分为两段"
    }

    public func deleteSelectedSlice() {
        guard var pkg = package, !pkg.model.sequences.isEmpty else { return }
        guard pkg.model.sequences[0].slices.count > 1 else {
            statusMessage = "至少保留一个画面片段"
            return
        }
        let targetID = selectedSliceID ?? pkg.model.sequences[0].slices.last?.id
        guard let id = targetID,
              let idx = pkg.model.sequences[0].slices.firstIndex(where: { $0.id == id }) else { return }

        pushUndoSnapshot()
        pkg.model.sequences[0].slices.remove(at: idx)
        let newSelected = pkg.model.sequences[0].slices[min(idx, pkg.model.sequences[0].slices.count - 1)].id
        selectedSliceID = newSelected
        package = pkg
        scheduleRebuild()
        statusMessage = "已删除片段（⌘Z 可撤销）"
    }

    public func setSelectedSliceRate(_ rate: Double) {
        guard var pkg = package, !pkg.model.sequences.isEmpty else { return }
        let targetID = selectedSliceID ?? pkg.model.sequences[0].slices.first?.id
        guard let id = targetID,
              let idx = pkg.model.sequences[0].slices.firstIndex(where: { $0.id == id }) else { return }

        pushUndoSnapshot()
        pkg.model.sequences[0].slices[idx].playbackRate = rate
        package = pkg
        scheduleRebuild()
        statusMessage = String(format: "已将选中片段倍速设为 %.2f×", rate)
    }

    public var selectedSliceRate: Double {
        guard let pkg = package else { return 1.0 }
        let id = selectedSliceID ?? pkg.primarySequence.slices.first?.id
        return pkg.primarySequence.slices.first(where: { $0.id == id })?.effectiveRate ?? 1.0
    }

    // MARK: - 自动缩放（点击聚合）

    public func generateAutoZooms() {
        guard var pkg = package, !pkg.model.sequences.isEmpty else { return }
        let maxSrc = pkg.primarySequence.slices.map(\.sourceEndMs).max() ?? pkg.timeMap.totalOutputMs
        let generated: [MagnificationModel]
        if let track = motionTrack, !track.clicks.isEmpty {
            generated = track.generateAutoZooms(
                defaultZoom: pkg.model.style.defaultZoomLevel ?? 1.6,
                maxSourceMs: maxSrc
            )
        } else {
            // 无点击日志时，生成演示用居中平滑缩放（每 4s 一段）
            let dur = max(1200, maxSrc)
            let start = min(dur * 0.15, 600)
            let end = min(dur, start + min(2600, dur * 0.55))
            generated = [
                MagnificationModel(
                    type: "follow-click-groups",
                    zoom: pkg.model.style.defaultZoomLevel ?? 1.5,
                    targetNormalized: NormalizedPoint(x: 0.5, y: 0.5),
                    sourceStartMs: start,
                    sourceEndMs: end,
                    edgeAffinity: 0.25,
                    instant: false,
                    disabled: false,
                    generated: true
                )
            ]
        }
        guard !generated.isEmpty else {
            statusMessage = "未检测到可聚合的点击事件"
            return
        }
        pushUndoSnapshot()
        pkg.model.sequences[0].magnifications.removeAll { $0.generated == true }
        pkg.model.sequences[0].magnifications.append(contentsOf: generated)
        package = pkg
        scheduleRebuild()
        statusMessage = "已自动生成 \(generated.count) 个缩放窗口"
    }

    // MARK: - 编辑快捷操作

    public func updateStyle(_ mutate: (inout StyleModel) -> Void) {
        guard var pkg = package else { return }
        mutate(&pkg.model.style)
        package = pkg
        scheduleRebuild()
    }

    public func addZoomAtPlayhead() {
        guard var pkg = package, !pkg.model.sequences.isEmpty else { return }
        pushUndoSnapshot()
        let srcStart = pkg.timeMap.sourceMs(forOutputMs: currentOutputMs) ?? 0
        let srcEnd = srcStart + 2000
        let mag = MagnificationModel(
            type: "manual",
            zoom: pkg.model.style.defaultZoomLevel ?? 1.5,
            targetNormalized: NormalizedPoint(x: 0.5, y: 0.5),
            sourceStartMs: srcStart,
            sourceEndMs: srcEnd,
            instant: false,
            disabled: false,
            generated: false
        )
        pkg.model.sequences[0].magnifications.append(mag)
        package = pkg
        scheduleRebuild()
        statusMessage = "已在 \(formatTime(currentOutputMs)) 添加缩放窗口"
    }

    public func toggleZoom(id: String) {
        guard var pkg = package, !pkg.model.sequences.isEmpty else { return }
        if let idx = pkg.model.sequences[0].magnifications.firstIndex(where: { $0.id == id }) {
            pushUndoSnapshot()
            let cur = pkg.model.sequences[0].magnifications[idx].disabled ?? false
            pkg.model.sequences[0].magnifications[idx].disabled = !cur
            package = pkg
            scheduleRebuild()
        }
    }

    public func updateZoomLevel(id: String, zoom: Double) {
        guard var pkg = package, !pkg.model.sequences.isEmpty else { return }
        if let idx = pkg.model.sequences[0].magnifications.firstIndex(where: { $0.id == id }) {
            pkg.model.sequences[0].magnifications[idx].zoom = zoom
            package = pkg
            scheduleRebuild()
        }
    }

    public func removeZoom(id: String) {
        guard var pkg = package, !pkg.model.sequences.isEmpty else { return }
        pushUndoSnapshot()
        pkg.model.sequences[0].magnifications.removeAll { $0.id == id }
        package = pkg
        scheduleRebuild()
    }

    // MARK: - 导出

    public func exportPicker() {
        guard let pkg = package else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.mpeg4Movie]
        panel.nameFieldStringValue = "\(pkg.model.name).mp4"
        if panel.runModal() == .OK, let dest = panel.url {
            startExport(to: dest)
        }
    }

    private func startExport(to destination: URL) {
        guard let pkg = package else { return }
        isExporting = true
        exportProgress = 0
        errorMessage = nil
        statusMessage = "正在导出 \(destination.lastPathComponent)…"

        Task {
            do {
                let bundle = try await CompositionBuilder.build(
                    package: pkg,
                    resolutionHeight: exportResolution,
                    fpsOverride: exportFPS
                )
                try await Exporter.exportMP4(
                    bundle: bundle,
                    destinationURL: destination,
                    useHEVC: exportHEVC
                ) { [weak self] p in
                    Task { @MainActor in
                        self?.exportProgress = p
                    }
                }
                if exportSRT, let subs = pkg.subtitles, !subs.cues.isEmpty {
                    let projected = SubtitleSRT.project(subtitles: subs, timeMap: pkg.timeMap)
                    let srtText = SubtitleSRT.format(cues: projected)
                    let srtURL = destination.deletingPathExtension().appendingPathExtension("srt")
                    try srtText.write(to: srtURL, atomically: true, encoding: .utf8)
                }
                self.lastExportURL = destination
                self.statusMessage = "导出完成：\(destination.lastPathComponent)"
            } catch {
                self.errorMessage = "导出失败：\(error.localizedDescription)"
                self.statusMessage = "导出失败"
            }
            self.isExporting = false
        }
    }

    // MARK: - ScreenCaptureKit 录制

    public func prepareRecordingSheet() {
        showRecordSheet = true
        refreshDisplays()
    }

    public func refreshDisplays() {
        isLoadingDisplays = true
        recordError = nil
        hasScreenCapturePermission = CGPreflightScreenCaptureAccess()

        if !hasScreenCapturePermission {
            _ = CGRequestScreenCaptureAccess()
        }

        Task {
            defer { self.isLoadingDisplays = false }
            do {
                let displays = try await CaptureEngine.availableDisplays()
                self.availableDisplays = displays
                self.hasScreenCapturePermission = true
                if let first = displays.first {
                    if !displays.contains(where: { $0.id == self.selectedDisplayID }) {
                        self.selectedDisplayID = first.id
                    }
                } else {
                    self.recordError = "未检测到可用显示器，请确认录屏权限后点击「重启应用」。"
                }
            } catch {
                self.availableDisplays = []
                self.hasScreenCapturePermission = CGPreflightScreenCaptureAccess()
                self.recordError = "读取显示器失败：\(error.localizedDescription)\n（注：重新打包/重签名后的 App 需在系统设置关闭再开启「录屏权限」，并重启 ScreenCut）"
            }
        }
    }

    public func openScreenRecordingSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    public func relaunchApp() {
        let bundleURL = Bundle.main.bundleURL
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: bundleURL, configuration: config) { _, _ in
            Task { @MainActor in
                NSApplication.shared.terminate(nil)
            }
        }
    }

    public func startRecording() {
        let moviesDir = FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask).first!
            .appendingPathComponent("ScreenCut", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: moviesDir, withIntermediateDirectories: true)
        } catch {
            errorMessage = error.localizedDescription
            return
        }

        Task {
            do {
                _ = try await captureEngine.startRecording(
                    displayID: selectedDisplayID,
                    outputDirectory: moviesDir,
                    fps: recordFPS,
                    captureSystemAudio: recordSystemAudio
                )
                self.isRecording = true
                self.showRecordSheet = false
                self.statusMessage = "正在录制屏幕…"
            } catch {
                self.errorMessage = "启动录制失败：\(error.localizedDescription)"
            }
        }
    }

    public func stopRecording() {
        Task {
            do {
                let pkgURL = try await captureEngine.stopRecording()
                self.isRecording = false
                self.openProject(url: pkgURL)
                self.statusMessage = "录制完成并已打开：\(pkgURL.lastPathComponent)"
            } catch {
                self.isRecording = false
                self.errorMessage = "停止录制失败：\(error.localizedDescription)"
            }
        }
    }

    // MARK: - 格式化

    public func formatTime(_ ms: Double) -> String {
        let totalSeconds = max(0, ms / 1000.0)
        let mins = Int(totalSeconds) / 60
        let secs = Int(totalSeconds) % 60
        let tenths = Int((totalSeconds - floor(totalSeconds)) * 10)
        return String(format: "%02d:%02d.%d", mins, secs, tenths)
    }
}
