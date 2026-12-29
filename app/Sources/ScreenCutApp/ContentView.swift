import SwiftUI
import AVKit
import UniformTypeIdentifiers
import ScreenCutCore

/// ScreenCut 深色工作台色板：#111216 / #FFFFFF / #FFD43B / #5AA9FF
private enum StudioPalette {
    static let voidBg = Color(red: 0.051, green: 0.055, blue: 0.067)       // #0D0E11
    static let titlebarBg = Color(red: 0.067, green: 0.071, blue: 0.086)   // #111216
    static let panelBg = Color(red: 0.067, green: 0.071, blue: 0.086)      // #111216
    static let timelineBg = Color(red: 0.059, green: 0.063, blue: 0.075)   // #0F1013
    static let controlBg = Color(red: 0.102, green: 0.110, blue: 0.133)    // #1A1C22
    static let controlActive = Color(red: 0.145, green: 0.157, blue: 0.188)// #252830
    static let hairline = Color.white.opacity(0.08)
    static let hairlineStrong = Color.white.opacity(0.15)

    static let textPrimary = Color.white                                   // #FFFFFF
    static let textSecondary = Color(red: 0.620, green: 0.635, blue: 0.678)// #9EA2AD
    static let textTertiary = Color(red: 0.388, green: 0.408, blue: 0.455) // #636874

    static let accent = Color(red: 1.000, green: 0.831, blue: 0.231)       // #FFD43B 金黄主色
    static let accentSoft = Color(red: 1.000, green: 0.831, blue: 0.231)   // #FFD43B
    static let sky = Color(red: 0.353, green: 0.663, blue: 1.000)          // #5AA9FF 晴空蓝
    static let clipTop = Color(red: 0.353, green: 0.663, blue: 1.000).opacity(0.28)
    static let clipBottom = Color(red: 0.353, green: 0.663, blue: 1.000).opacity(0.16)
    static let clipStroke = Color(red: 0.353, green: 0.663, blue: 1.000).opacity(0.65)
    static let zoomTop = Color(red: 1.000, green: 0.831, blue: 0.231).opacity(0.28)
    static let zoomBottom = Color(red: 1.000, green: 0.831, blue: 0.231).opacity(0.16)
    static let zoomStroke = Color(red: 1.000, green: 0.831, blue: 0.231).opacity(0.75)
    static let danger = Color(red: 1.0, green: 0.302, blue: 0.310)         // #FF4D4F
}

struct ContentView: View {
    @ObservedObject var vm: StudioViewModel
    @State private var inspectorTab: Int = 0
    @State private var isDropTargeted = false

    private let gradientPresets: [(id: String, name: String, c0: Color, c1: Color, c2: Color)] = [
        ("aurora", "极光", Color(red: 0.16, green: 0.24, blue: 0.56), Color(red: 0.42, green: 0.26, blue: 0.72), Color(red: 0.10, green: 0.58, blue: 0.74)),
        ("sunset", "晚霞", Color(red: 0.96, green: 0.52, blue: 0.36), Color(red: 0.86, green: 0.28, blue: 0.52), Color(red: 0.32, green: 0.20, blue: 0.56)),
        ("ocean", "深海", Color(red: 0.06, green: 0.26, blue: 0.52), Color(red: 0.08, green: 0.52, blue: 0.72), Color(red: 0.22, green: 0.76, blue: 0.78)),
        ("forest", "松林", Color(red: 0.08, green: 0.26, blue: 0.24), Color(red: 0.14, green: 0.48, blue: 0.38), Color(red: 0.52, green: 0.74, blue: 0.46)),
        ("peach", "桃雾", Color(red: 0.98, green: 0.78, blue: 0.68), Color(red: 0.94, green: 0.56, blue: 0.64), Color(red: 0.66, green: 0.52, blue: 0.88)),
        ("midnight", "午夜", Color(red: 0.07, green: 0.09, blue: 0.16), Color(red: 0.14, green: 0.16, blue: 0.28), Color(red: 0.24, green: 0.22, blue: 0.40))
    ]

    private let backdropPresets: [(name: String, hex: String)] = [
        ("石墨", "#202124"),
        ("曜石", "#0F172A"),
        ("靛夜", "#1E1B4B"),
        ("墨绿", "#14532D"),
        ("浅雾", "#E5E7EB")
    ]

    var body: some View {
        VStack(spacing: 0) {
            // 统一无边框深色标题栏（与红绿灯融合）
            unifiedTitlebar

            Rectangle().fill(StudioPalette.hairline).frame(height: 1)

            // 主工作区：左侧影院级预览 + 右侧停靠式深色检查器
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    previewStage
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    transportBar
                }
                .background(StudioPalette.voidBg)
                .frame(minWidth: 680)

                Rectangle().fill(StudioPalette.hairline).frame(width: 1)

                inspectorPanel
                    .frame(width: 288)
                    .background(StudioPalette.panelBg)
            }

            Rectangle().fill(StudioPalette.hairline).frame(height: 1)

            // 底部停靠式深色时间线
            timelinePanel
                .frame(height: 174)
                .background(StudioPalette.timelineBg)
        }
        .background(StudioPalette.voidBg)
        .ignoresSafeArea(.container, edges: .top)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $vm.showRecordSheet) {
            RecordingSheet(vm: vm)
        }
        .alert("操作提示", isPresented: Binding(
            get: { vm.errorMessage != nil },
            set: { if !$0 { vm.errorMessage = nil } }
        )) {
            Button("好", role: .cancel) { vm.errorMessage = nil }
        } message: {
            Text(vm.errorMessage ?? "")
        }
    }

    // MARK: - 顶部统一标题栏（Screen Studio 风格）

    private var unifiedTitlebar: some View {
        HStack(spacing: 10) {
            // 为 macOS 红绿灯按钮预留安全区
            Spacer().frame(width: 68)

            HStack(spacing: 7) {
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(StudioPalette.accent)
                        .frame(width: 20, height: 20)
                    Image(systemName: "play.fill")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(StudioPalette.titlebarBg)
                        .offset(x: 0.8)
                }

                Text("ScreenCut")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(StudioPalette.textPrimary)

                if let pkg = vm.package {
                    Text("/")
                        .font(.system(size: 12))
                        .foregroundStyle(StudioPalette.textTertiary)
                    Text(pkg.model.name)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(StudioPalette.textSecondary)
                        .lineLimit(1)

                    Text("\(String(vm.exportResolution))p · \(String(vm.exportFPS))fps")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(StudioPalette.textSecondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(StudioPalette.controlBg)
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .stroke(StudioPalette.hairline, lineWidth: 1)
                        )
                }
            }

            Spacer()

            HStack(spacing: 6) {
                darkHeaderButton(title: "打开", icon: "folder", action: vm.openProjectPicker)
                    .help("打开 .screencut 工程 (⌘O)")

                if vm.isRecording {
                    Button(action: vm.stopRecording) {
                        HStack(spacing: 5) {
                            Circle().fill(Color.white).frame(width: 6, height: 6)
                            Text("停止录制")
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        .padding(.horizontal, 10)
                        .frame(height: 26)
                        .foregroundStyle(.white)
                        .background(StudioPalette.danger)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .buttonStyle(.plain)
                } else {
                    darkHeaderButton(title: "录制", icon: "record.circle", tint: StudioPalette.danger, action: vm.prepareRecordingSheet)
                        .help("新建录屏 (⌘R)")
                }

                darkHeaderButton(title: "另存", icon: "square.and.arrow.down", disabled: vm.package == nil, action: vm.saveCopyPicker)
                    .help("另存副本 (⇧⌘S)")

                Button(action: vm.exportPicker) {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.up.forward.app.fill")
                            .font(.system(size: 11, weight: .semibold))
                        Text(vm.isExporting ? "导出中…" : "导出")
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 26)
                    .foregroundStyle(vm.package == nil || vm.isExporting ? StudioPalette.textTertiary : StudioPalette.titlebarBg)
                    .background(
                        vm.package == nil || vm.isExporting
                            ? StudioPalette.controlBg
                            : StudioPalette.accent
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(Color.white.opacity(vm.package == nil ? 0.06 : 0.25), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .disabled(vm.package == nil || vm.isExporting)
                .help("导出 MP4 (⌘E)")
            }
        }
        .padding(.trailing, 14)
        .frame(height: 44)
        .background(StudioPalette.titlebarBg)
    }

    private func darkHeaderButton(
        title: String,
        icon: String,
        tint: Color = StudioPalette.textSecondary,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(disabled ? StudioPalette.textTertiary : tint)
                Text(title)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(disabled ? StudioPalette.textTertiary : StudioPalette.textPrimary)
            }
            .padding(.horizontal, 9)
            .frame(height: 26)
            .background(StudioPalette.controlBg)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(StudioPalette.hairline, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }

    // MARK: - 影院级深色预览舞台

    private var previewStage: some View {
        ZStack {
            StudioPalette.voidBg

            if vm.package != nil {
                PlayerContainerView(player: vm.player)
                    .aspectRatio(16.0 / 9.0, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(Color.white.opacity(0.09), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.65), radius: 28, y: 12)
                    .padding(.horizontal, 26)
                    .padding(.top, 16)
                    .padding(.bottom, 10)
            } else {
                emptyState
            }

            if isDropTargeted {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(StudioPalette.accent, style: StrokeStyle(lineWidth: 2, dash: [7, 5]))
                    .background(Color.white.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .padding(18)
                    .overlay(
                        VStack(spacing: 8) {
                            Image(systemName: "arrow.down.doc.fill")
                                .font(.system(size: 28))
                                .foregroundStyle(StudioPalette.accent)
                            Text("松开以打开 .screencut 工程")
                                .font(.headline)
                                .foregroundStyle(StudioPalette.textPrimary)
                        }
                    )
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            guard let provider = providers.first else { return false }
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                guard let data = item as? Data,
                      let url = URL(dataRepresentation: data, relativeTo: nil) else {
                    return
                }
                if url.pathExtension == "screencut" {
                    Task { @MainActor in
                        vm.openProject(url: url)
                    }
                }
            }
            return true
        }
    }

    private var emptyState: some View {
        VStack(spacing: 18) {
            ZStack {
                LinearGradient(
                    colors: [
                        Color(red: 0.13, green: 0.14, blue: 0.17),
                        Color(red: 0.08, green: 0.09, blue: 0.11)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                RadialGradient(
                    colors: [StudioPalette.accentSoft.opacity(0.24), .clear],
                    center: UnitPoint(x: 0.80, y: 0.22),
                    startRadius: 4,
                    endRadius: 120
                )
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color(red: 0.06, green: 0.065, blue: 0.08).opacity(0.95))
                    .frame(width: 170, height: 102)
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .stroke(Color.white.opacity(0.16), lineWidth: 1)
                    )
                    .overlay(
                        Image(systemName: "play.fill")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(.white.opacity(0.9))
                    )
                    .shadow(color: .black.opacity(0.55), radius: 14, y: 8)
            }
            .frame(width: 240, height: 144)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color.white.opacity(0.10), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.45), radius: 24, y: 12)

            VStack(spacing: 4) {
                Text("拖入 .screencut 工程，或开始新录制")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(StudioPalette.textPrimary)
                Text("Metal/CoreImage 合成 · 光标弹簧平滑 · 6 款弥散渐变背景")
                    .font(.system(size: 12.5))
                    .foregroundStyle(StudioPalette.textSecondary)
            }

            HStack(spacing: 10) {
                Button(action: vm.openProjectPicker) {
                    Label("打开工程", systemImage: "folder.fill")
                        .font(.system(size: 12.5, weight: .semibold))
                        .padding(.horizontal, 14)
                        .frame(height: 32)
                        .foregroundStyle(StudioPalette.voidBg)
                        .background(StudioPalette.accent)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(.plain)

                Button(action: vm.prepareRecordingSheet) {
                    Label("开始录制", systemImage: "record.circle")
                        .font(.system(size: 12.5, weight: .medium))
                        .padding(.horizontal, 14)
                        .frame(height: 32)
                        .foregroundStyle(StudioPalette.textPrimary)
                        .background(StudioPalette.controlBg)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .stroke(StudioPalette.hairlineStrong, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - 极简深色播控条（左工具 / 中播控 / 右缩放）

    private var transportBar: some View {
        ZStack {
            // 居中播放控制
            HStack(spacing: 12) {
                Button {
                    vm.seek(toOutputMs: max(0, vm.currentOutputMs - 1000))
                } label: {
                    Image(systemName: "backward.end.fill")
                        .font(.system(size: 11.5))
                        .foregroundStyle(StudioPalette.textSecondary)
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .disabled(vm.package == nil)

                Button(action: vm.togglePlay) {
                    ZStack {
                        Circle()
                            .fill(Color.white)
                            .frame(width: 30, height: 30)
                        Image(systemName: vm.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(StudioPalette.voidBg)
                            .offset(x: vm.isPlaying ? 0 : 1)
                    }
                }
                .buttonStyle(.plain)
                .disabled(vm.package == nil)
                .help("播放 / 暂停 (Space)")

                Button {
                    vm.seek(toOutputMs: min(vm.totalOutputMs, vm.currentOutputMs + 1000))
                } label: {
                    Image(systemName: "forward.end.fill")
                        .font(.system(size: 11.5))
                        .foregroundStyle(StudioPalette.textSecondary)
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .disabled(vm.package == nil)

                Text("\(vm.formatTime(vm.currentOutputMs)) / \(vm.formatTime(vm.totalOutputMs))")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(StudioPalette.textSecondary)
                    .padding(.leading, 4)
            }

            // 左右工具分布
            HStack(spacing: 6) {
                // 左侧剪辑工具组
                HStack(spacing: 4) {
                    transportIconButton(icon: "arrow.uturn.backward", disabled: !vm.canUndo, help: "撤销 (⌘Z)", action: vm.undo)
                    transportIconButton(icon: "scissors", disabled: vm.package == nil, help: "切分 (⌘B)", action: vm.splitAtPlayhead)
                    transportIconButton(icon: "trash", tint: StudioPalette.danger.opacity(0.9), disabled: vm.package == nil, help: "删除片段 (Delete)", action: vm.deleteSelectedSlice)

                    Menu {
                        ForEach([0.5, 1.0, 1.25, 1.5, 2.0, 3.0], id: \.self) { rate in
                            Button(String(format: "%.2g×", rate)) {
                                vm.setSelectedSliceRate(rate)
                            }
                        }
                    } label: {
                        Text(String(format: "%.2g×", vm.selectedSliceRate))
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(StudioPalette.textPrimary)
                            .padding(.horizontal, 7)
                            .frame(height: 24)
                            .background(StudioPalette.controlBg)
                            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .stroke(StudioPalette.hairline, lineWidth: 1)
                            )
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .disabled(vm.package == nil)
                }

                Spacer()

                // 右侧缩放工具组
                HStack(spacing: 6) {
                    Button(action: vm.generateAutoZooms) {
                        HStack(spacing: 4) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 10.5, weight: .semibold))
                            Text("自动缩放")
                                .font(.system(size: 10.5, weight: .medium))
                        }
                        .padding(.horizontal, 8)
                        .frame(height: 24)
                        .foregroundStyle(StudioPalette.accentSoft)
                        .background(StudioPalette.zoomTop.opacity(0.45))
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .stroke(StudioPalette.zoomStroke.opacity(0.55), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(vm.package == nil)
                    .help("一键自动生成缩放 (⇧⌘K)")

                    HStack(spacing: 3) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 9.5))
                        Text(String(format: "%.1f×", vm.currentZoom.zoom))
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    }
                    .padding(.horizontal, 7)
                    .frame(height: 24)
                    .foregroundStyle(vm.currentZoom.zoom > 1.02 ? StudioPalette.titlebarBg : StudioPalette.textSecondary)
                    .background(vm.currentZoom.zoom > 1.02 ? StudioPalette.accent : StudioPalette.controlBg)
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .stroke(vm.currentZoom.zoom > 1.02 ? StudioPalette.accent : StudioPalette.hairline, lineWidth: 1)
                    )
                }
            }
            .padding(.horizontal, 18)
        }
        .frame(height: 44)
        .background(StudioPalette.voidBg)
    }

    private func transportIconButton(
        icon: String,
        tint: Color = StudioPalette.textSecondary,
        disabled: Bool,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(disabled ? StudioPalette.textTertiary : tint)
                .frame(width: 26, height: 24)
                .background(StudioPalette.controlBg)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .stroke(StudioPalette.hairline, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .help(help)
    }

    // MARK: - 右侧停靠式深色检查器

    private var inspectorPanel: some View {
        VStack(spacing: 0) {
            HStack(spacing: 3) {
                inspectorIconTab(tag: 0, icon: "macwindow", label: "屏幕")
                inspectorIconTab(tag: 1, icon: "video", label: "摄像头")
                inspectorIconTab(tag: 2, icon: "plus.magnifyingglass", label: "缩放")
                inspectorIconTab(tag: 3, icon: "square.and.arrow.up", label: "导出")
            }
            .padding(8)
            .background(StudioPalette.panelBg)

            Rectangle().fill(StudioPalette.hairline).frame(height: 1)

            ScrollView {
                if vm.package == nil {
                    VStack(spacing: 8) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 20))
                            .foregroundStyle(StudioPalette.textTertiary)
                        Text("打开工程后可调节参数")
                            .font(.system(size: 11.5))
                            .foregroundStyle(StudioPalette.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 70)
                } else {
                    VStack(alignment: .leading, spacing: 18) {
                        switch inspectorTab {
                        case 0: screenInspector
                        case 1: cameraInspector
                        case 2: zoomInspector
                        default: exportInspector
                        }
                    }
                    .padding(14)
                }
            }
        }
    }

    private func inspectorIconTab(tag: Int, icon: String, label: String) -> some View {
        let active = inspectorTab == tag
        return Button {
            withAnimation(.easeOut(duration: 0.12)) {
                inspectorTab = tag
            }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 12.5, weight: active ? .semibold : .regular))
                Text(label)
                    .font(.system(size: 9.5, weight: active ? .semibold : .medium))
            }
            .foregroundStyle(active ? StudioPalette.textPrimary : StudioPalette.textTertiary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(active ? StudioPalette.controlActive : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var screenInspector: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let style = vm.package?.model.style {
                VStack(alignment: .leading, spacing: 9) {
                    sectionTitle("背景")

                    HStack(spacing: 4) {
                        darkSegButton("壁纸", active: (style.backdropMode ?? "color") == "system") {
                            vm.updateStyle { $0.backdropMode = "system" }
                        }
                        darkSegButton("渐变", active: (style.backdropMode ?? "color") == "gradient") {
                            vm.updateStyle { $0.backdropMode = "gradient" }
                        }
                        darkSegButton("颜色", active: (style.backdropMode ?? "color") == "color") {
                            vm.updateStyle { $0.backdropMode = "color" }
                        }
                    }
                    .padding(3)
                    .background(StudioPalette.controlBg)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))

                    if (style.backdropMode ?? "color") == "gradient" {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 3), spacing: 7) {
                            ForEach(gradientPresets, id: \.id) { preset in
                                let isSelected = (style.wallpaperID ?? "aurora") == preset.id
                                ZStack {
                                    LinearGradient(
                                        colors: [preset.c0, preset.c1],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                    RadialGradient(
                                        colors: [preset.c2.opacity(0.85), .clear],
                                        center: UnitPoint(x: 0.78, y: 0.24),
                                        startRadius: 2,
                                        endRadius: 46
                                    )
                                    Text(preset.name)
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(.white.opacity(0.95))
                                        .shadow(color: .black.opacity(0.4), radius: 2, y: 1)
                                }
                                .frame(height: 42)
                                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .stroke(isSelected ? StudioPalette.accent : Color.white.opacity(0.10), lineWidth: isSelected ? 2 : 1)
                                )
                                .onTapGesture {
                                    vm.updateStyle {
                                        $0.backdropMode = "gradient"
                                        $0.wallpaperID = preset.id
                                    }
                                }
                            }
                        }
                        .padding(.top, 2)
                    }

                    if (style.backdropMode ?? "color") == "color" {
                        HStack(spacing: 8) {
                            ForEach(backdropPresets, id: \.hex) { preset in
                                let c = RGBA.fromHex(preset.hex)
                                let isSelected = (style.backdropColor ?? "#202124").uppercased() == preset.hex
                                Circle()
                                    .fill(Color(red: c.r, green: c.g, blue: c.b))
                                    .frame(width: 24, height: 24)
                                    .overlay(
                                        Circle()
                                            .stroke(isSelected ? StudioPalette.accent : Color.white.opacity(0.20), lineWidth: isSelected ? 2.5 : 1)
                                    )
                                    .onTapGesture {
                                        vm.updateStyle { $0.backdropColor = preset.hex }
                                    }
                                    .help(preset.name)
                            }
                            Spacer()
                        }
                        .padding(.top, 2)
                    }
                }

                Rectangle().fill(StudioPalette.hairline).frame(height: 1)

                VStack(alignment: .leading, spacing: 14) {
                    sectionTitle("画布与边框")

                    if (style.backdropMode ?? "color") == "system" {
                        sliderRow("背景模糊", value: style.backdropBlur ?? 0, range: 0...1) { v in
                            vm.updateStyle { $0.backdropBlur = v }
                        }
                    }

                    sliderRow("边距比例", value: style.canvasPaddingScale ?? 1.1, range: 1.0...1.5, format: "%.2f") { v in
                        vm.updateStyle { $0.canvasPaddingScale = v }
                    }

                    sliderRow("圆角半径", value: style.screenRadius ?? 20, range: 0...60, format: "%.0f px") { v in
                        vm.updateStyle { $0.screenRadius = v }
                    }

                    sliderRow("阴影强度", value: style.shadowOpacity ?? 0.5, range: 0...1) { v in
                        vm.updateStyle { $0.shadowOpacity = v }
                    }

                    sliderRow("阴影偏移", value: style.shadowOffset ?? 25, range: 0...60, format: "%.0f px") { v in
                        vm.updateStyle { $0.shadowOffset = v }
                    }
                }
            }
        }
    }

    private var cameraInspector: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let style = vm.package?.model.style {
                sectionTitle("摄像头画中画")

                Toggle("显示摄像头", isOn: Binding(
                    get: { !(style.cameraHidden ?? false) },
                    set: { show in vm.updateStyle { $0.cameraHidden = !show } }
                ))
                .font(.system(size: 12))
                .foregroundStyle(StudioPalette.textPrimary)

                VStack(alignment: .leading, spacing: 6) {
                    Text("位置")
                        .font(.system(size: 11))
                        .foregroundStyle(StudioPalette.textSecondary)
                    HStack(spacing: 4) {
                        darkSegButton("左上", active: (style.cameraAnchor ?? "bottom-right") == "top-left") {
                            vm.updateStyle { $0.cameraAnchor = "top-left" }
                        }
                        darkSegButton("右上", active: (style.cameraAnchor ?? "bottom-right") == "top-right") {
                            vm.updateStyle { $0.cameraAnchor = "top-right" }
                        }
                        darkSegButton("左下", active: (style.cameraAnchor ?? "bottom-right") == "bottom-left") {
                            vm.updateStyle { $0.cameraAnchor = "bottom-left" }
                        }
                        darkSegButton("右下", active: (style.cameraAnchor ?? "bottom-right") == "bottom-right") {
                            vm.updateStyle { $0.cameraAnchor = "bottom-right" }
                        }
                    }
                    .padding(3)
                    .background(StudioPalette.controlBg)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }

                sliderRow("大小比例", value: style.cameraFraction ?? 0.3, range: 0.15...0.5) { v in
                    vm.updateStyle { $0.cameraFraction = v }
                }

                sliderRow("圆角", value: style.cameraRadius ?? 0.25, range: 0...0.5) { v in
                    vm.updateStyle { $0.cameraRadius = v }
                }

                Toggle("镜像翻转", isOn: Binding(
                    get: { style.cameraMirrored ?? false },
                    set: { v in vm.updateStyle { $0.cameraMirrored = v } }
                ))
                .font(.system(size: 12))
                .foregroundStyle(StudioPalette.textPrimary)

                Rectangle().fill(StudioPalette.hairline).frame(height: 1)

                sectionTitle("轻量美颜（GPU 实时）")

                Toggle("开启美颜", isOn: Binding(
                    get: { style.beautyEnabled ?? false },
                    set: { v in vm.updateStyle { $0.beautyEnabled = v } }
                ))
                .font(.system(size: 12))
                .foregroundStyle(StudioPalette.textPrimary)

                if style.beautyEnabled == true {
                    sliderRow("磨皮", value: style.beautySmooth ?? 0.45, range: 0...1) { v in
                        vm.updateStyle { $0.beautySmooth = v }
                    }
                    sliderRow("提亮", value: style.beautyBrighten ?? 0.12, range: 0...1) { v in
                        vm.updateStyle { $0.beautyBrighten = v }
                    }
                }
            }
        }
    }

    private var zoomInspector: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                sectionTitle("缩放窗口")
                Spacer()
                Button(action: vm.generateAutoZooms) {
                    Text("自动")
                        .font(.system(size: 10.5, weight: .semibold))
                        .padding(.horizontal, 8)
                        .frame(height: 22)
                        .foregroundStyle(StudioPalette.accentSoft)
                        .background(StudioPalette.zoomTop.opacity(0.45))
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
                .buttonStyle(.plain)

                Button(action: vm.addZoomAtPlayhead) {
                    Text("+ 添加")
                        .font(.system(size: 10.5, weight: .medium))
                        .padding(.horizontal, 8)
                        .frame(height: 22)
                        .foregroundStyle(StudioPalette.textPrimary)
                        .background(StudioPalette.controlBg)
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .stroke(StudioPalette.hairline, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }

            let mags = vm.package?.primarySequence.magnifications ?? []
            if mags.isEmpty {
                Text("暂无缩放窗口。在时间线上移动播放头后点击「+ 添加」或「自动」。")
                    .font(.system(size: 11.5))
                    .foregroundStyle(StudioPalette.textSecondary)
                    .padding(.top, 8)
            } else {
                ForEach(mags) { mag in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Toggle("", isOn: Binding(
                                get: { !(mag.disabled ?? false) },
                                set: { _ in vm.toggleZoom(id: mag.id) }
                            ))
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.mini)

                            Text("\(vm.formatTime(mag.sourceStartMs)) – \(vm.formatTime(mag.sourceEndMs))")
                                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(StudioPalette.textPrimary)
                            Spacer()
                            Button {
                                vm.removeZoom(id: mag.id)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 11))
                                    .foregroundStyle(StudioPalette.danger.opacity(0.85))
                            }
                            .buttonStyle(.borderless)
                        }
                        sliderRow("倍率", value: mag.zoom, range: 1.1...3.0, format: "%.2f×") { v in
                            vm.updateZoomLevel(id: mag.id, zoom: v)
                        }
                    }
                    .padding(10)
                    .background(StudioPalette.controlBg)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(StudioPalette.hairline, lineWidth: 1)
                    )
                }
            }
        }
    }

    private var exportInspector: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("导出成片")

            Picker("分辨率", selection: $vm.exportResolution) {
                Text("720p HD").tag(720)
                Text("1080p Full HD").tag(1080)
                Text("1440p 2K").tag(1440)
                Text("2160p 4K").tag(2160)
            }
            .font(.system(size: 12))

            HStack(spacing: 4) {
                darkSegButton("30 fps", active: vm.exportFPS == 30) { vm.exportFPS = 30 }
                darkSegButton("60 fps", active: vm.exportFPS == 60) { vm.exportFPS = 60 }
            }
            .padding(3)
            .background(StudioPalette.controlBg)
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))

            Toggle("HEVC (H.265) 编码", isOn: $vm.exportHEVC)
                .font(.system(size: 12))
                .foregroundStyle(StudioPalette.textPrimary)
            Toggle("同时导出 SRT 字幕", isOn: $vm.exportSRT)
                .font(.system(size: 12))
                .foregroundStyle(StudioPalette.textPrimary)

            if vm.isExporting {
                VStack(alignment: .leading, spacing: 5) {
                    ProgressView(value: vm.exportProgress)
                        .tint(StudioPalette.accent)
                    Text(String(format: "正在导出… %.0f%%", vm.exportProgress * 100))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(StudioPalette.textSecondary)
                }
            }

            Button(action: vm.exportPicker) {
                Label("导出 MP4", systemImage: "arrow.up.forward.app.fill")
                    .font(.system(size: 12.5, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 34)
                    .foregroundStyle(StudioPalette.voidBg)
                    .background(StudioPalette.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(vm.isExporting)

            if let url = vm.lastExportURL {
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                } label: {
                    Label("在 Finder 中显示", systemImage: "magnifyingglass")
                        .font(.system(size: 12))
                        .frame(maxWidth: .infinity)
                        .frame(height: 30)
                        .foregroundStyle(StudioPalette.textPrimary)
                        .background(StudioPalette.controlBg)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .stroke(StudioPalette.hairline, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func darkSegButton(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: active ? .semibold : .medium))
                .foregroundStyle(active ? StudioPalette.textPrimary : StudioPalette.textSecondary)
                .frame(maxWidth: .infinity)
                .frame(height: 24)
                .background(active ? StudioPalette.controlActive : Color.clear)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(StudioPalette.textSecondary)
    }

    private func sliderRow(
        _ title: String,
        value: Double,
        range: ClosedRange<Double>,
        format: String = "%.2f",
        onChange: @escaping @MainActor (Double) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.system(size: 11.5))
                    .foregroundStyle(StudioPalette.textPrimary)
                Spacer()
                Text(String(format: format, value))
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(StudioPalette.textSecondary)
            }
            Slider(
                value: Binding(
                    get: { value },
                    set: { newVal in
                        Task { @MainActor in
                            onChange(newVal)
                        }
                    }
                ),
                in: range
            )
            .tint(StudioPalette.accent)
            .controlSize(.small)
        }
    }

    // MARK: - 底部深色双轨时间线

    private var timelinePanel: some View {
        VStack(spacing: 0) {
            if let pkg = vm.package {
                GeometryReader { geo in
                    let total = max(1, pkg.timeMap.totalOutputMs)
                    let width = max(200, geo.size.width - 28)

                    ZStack(alignment: .topLeading) {
                        VStack(spacing: 8) {
                            // 刻度尺
                            timeRuler(width: width, totalMs: total)
                                .frame(height: 18)

                            // 蓝色视频切片轨
                            ZStack(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(Color.white.opacity(0.025))
                                    .frame(width: width, height: 42)
                                ForEach(pkg.timeMap.segments) { seg in
                                    let x = width * (seg.outputStartMs / total)
                                    let w = max(20, width * (seg.outputDurationMs / total) - 3)
                                    let isSelected = vm.selectedSliceID == seg.id
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(
                                            LinearGradient(
                                                colors: [StudioPalette.clipTop, StudioPalette.clipBottom],
                                                startPoint: .top,
                                                endPoint: .bottom
                                            )
                                        )
                                        .frame(width: w, height: 40)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                .stroke(isSelected ? Color.white.opacity(0.85) : StudioPalette.clipStroke.opacity(0.45), lineWidth: isSelected ? 1.5 : 1)
                                        )
                                        .overlay(
                                            Text(String(format: "片段 %.1fs · %.2g×", seg.outputDurationMs / 1000.0, seg.rate))
                                                .font(.system(size: 11, weight: .semibold))
                                                .foregroundStyle(StudioPalette.sky.opacity(0.98))
                                        )
                                        .offset(x: x)
                                        .onTapGesture {
                                            vm.selectedSliceID = seg.id
                                        }
                                }
                            }

                            // 紫色缩放轨
                            ZStack(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(Color.white.opacity(0.02))
                                    .frame(width: width, height: 34)
                                ForEach(pkg.zoomSchedule.windows) { win in
                                    let x = width * (win.outputStartMs / total)
                                    let w = max(24, width * ((win.outputEndMs - win.outputStartMs) / total))
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(
                                            LinearGradient(
                                                colors: [StudioPalette.zoomTop, StudioPalette.zoomBottom],
                                                startPoint: .top,
                                                endPoint: .bottom
                                            )
                                        )
                                        .frame(width: w, height: 32)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                .stroke(StudioPalette.zoomStroke.opacity(0.65), lineWidth: 1)
                                        )
                                        .overlay(
                                            Text(String(format: "自动缩放 %.1f×", win.zoom))
                                                .font(.system(size: 11, weight: .semibold))
                                                .foregroundStyle(StudioPalette.accent)
                                        )
                                        .offset(x: x)
                                        .onTapGesture {
                                            vm.seek(toOutputMs: win.outputStartMs)
                                        }
                                }
                            }

                            Spacer(minLength: 2)

                            HStack {
                                Text(vm.statusMessage)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(StudioPalette.textTertiary)
                                Spacer()
                                Text("Space 播放 · ⌘B 切分 · Delete 删除 · ⌘Z 撤销 · ⇧⌘K 自动缩放")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(StudioPalette.textTertiary)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.top, 10)
                        .padding(.bottom, 10)

                        // 红色圆点播放头
                        let headX = 14 + width * (vm.currentOutputMs / total)
                        VStack(spacing: 0) {
                            Circle()
                                .fill(StudioPalette.danger)
                                .frame(width: 9, height: 9)
                                .shadow(color: StudioPalette.danger.opacity(0.5), radius: 3)
                            Rectangle()
                                .fill(StudioPalette.danger.opacity(0.95))
                                .frame(width: 1.5, height: 98)
                        }
                        .offset(x: min(max(10, headX - 4.5), 14 + width - 9), y: 20)
                    }
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                let ratio = max(0, min(1, (value.location.x - 14) / width))
                                vm.seek(toOutputMs: total * ratio)
                            }
                    )
                }
            } else {
                VStack(spacing: 6) {
                    Text("时间线空空如也")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(StudioPalette.textSecondary)
                    Text("打开 .screencut 工程或开始录屏后，这里会显示片段与缩放轨道")
                        .font(.system(size: 11))
                        .foregroundStyle(StudioPalette.textTertiary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func timeRuler(width: CGFloat, totalMs: Double) -> some View {
        let totalSec = max(1.0, totalMs / 1000.0)
        let ticks = max(2, min(6, Int(totalSec.rounded())))
        return ZStack(alignment: .leading) {
            ForEach(0...ticks, id: \.self) { i in
                let ratio = CGFloat(i) / CGFloat(ticks)
                let x = width * ratio
                VStack(alignment: i == ticks ? .trailing : (i == 0 ? .leading : .center), spacing: 2) {
                    Text(shortTime(totalMs * Double(ratio)))
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(StudioPalette.textTertiary)
                    Rectangle()
                        .fill(Color.white.opacity(0.16))
                        .frame(width: 1, height: 4)
                }
                .offset(x: min(max(0, x - (i == ticks ? 28 : (i == 0 ? 0 : 14))), width - 28))
            }
        }
        .frame(width: width, alignment: .leading)
    }

    private func shortTime(_ ms: Double) -> String {
        let total = max(0, Int((ms / 1000.0).rounded()))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

// MARK: - AVPlayerView 封装

private struct PlayerContainerView: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.player = player
        view.controlsStyle = .none
        view.videoGravity = .resizeAspect
        return view
    }

    func updateNSView(_ nsView: AVPlayerView, context: Context) {
        if nsView.player !== player {
            nsView.player = player
        }
    }
}

// MARK: - 录屏弹窗

private struct RecordingSheet: View {
    @ObservedObject var vm: StudioViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 10) {
                Image(systemName: "record.circle.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(StudioPalette.danger)
                VStack(alignment: .leading, spacing: 2) {
                    Text("新建录屏")
                        .font(.title3.weight(.semibold))
                    Text("使用原生 ScreenCaptureKit 采集屏幕与系统音频")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if vm.isLoadingDisplays {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("正在获取显示器列表…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 6)
            } else if vm.availableDisplays.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text(vm.recordError ?? "未获取到显示器，请在系统设置开启「ScreenCut」录屏权限后重启应用。")
                        .font(.caption)
                        .foregroundStyle(StudioPalette.danger)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 8) {
                        Button("刷新") { vm.refreshDisplays() }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        Button("打开系统设置") { vm.openScreenRecordingSettings() }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        Button("重启应用") { vm.relaunchApp() }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                    }
                }
                .padding(10)
                .background(StudioPalette.danger.opacity(0.10))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            } else {
                HStack {
                    Picker("显示器", selection: $vm.selectedDisplayID) {
                        ForEach(vm.availableDisplays) { d in
                            Text(d.name).tag(d.id)
                        }
                    }
                    Button {
                        vm.refreshDisplays()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .buttonStyle(.borderless)
                    .help("刷新显示器列表")
                }
            }

            Picker("帧率", selection: $vm.recordFPS) {
                Text("30 fps").tag(30)
                Text("60 fps").tag(60)
            }
            .pickerStyle(.segmented)

            Toggle("同时录制系统声音", isOn: $vm.recordSystemAudio)

            Text("录制将保存至 ~/Movies/ScreenCut/ 为标准 .screencut 工程包，停止后自动打开编辑。")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack {
                Button("取消") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button {
                    vm.startRecording()
                } label: {
                    Label("开始录制", systemImage: "record.circle")
                }
                .buttonStyle(.borderedProminent)
                .tint(StudioPalette.danger)
                .disabled(vm.availableDisplays.isEmpty)
            }
        }
        .padding(22)
        .frame(width: 440)
    }
}
