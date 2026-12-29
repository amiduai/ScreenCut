import SwiftUI
import ScreenCutCore

@main
struct ScreenCutApp: App {
    @StateObject private var vm = StudioViewModel()

    var body: some Scene {
        WindowGroup("ScreenCut") {
            ContentView(vm: vm)
                .frame(minWidth: 1120, minHeight: 720)
                .onOpenURL { url in
                    if url.pathExtension == "screencut" {
                        vm.openProject(url: url)
                    }
                }
        }
        .defaultSize(width: 1320, height: 820)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("打开工程…") {
                    vm.openProjectPicker()
                }
                .keyboardShortcut("o", modifiers: [.command])

                Button("新建录屏…") {
                    vm.prepareRecordingSheet()
                }
                .keyboardShortcut("r", modifiers: [.command])

                Divider()

                Button("另存工程副本…") {
                    vm.saveCopyPicker()
                }
                .keyboardShortcut("s", modifiers: [.command, .shift])
                .disabled(vm.package == nil)

                Button("导出 MP4…") {
                    vm.exportPicker()
                }
                .keyboardShortcut("e", modifiers: [.command])
                .disabled(vm.package == nil)
            }

            CommandMenu("剪辑") {
                Button("撤销") {
                    vm.undo()
                }
                .keyboardShortcut("z", modifiers: [.command])
                .disabled(!vm.canUndo)

                Button("重做") {
                    vm.redo()
                }
                .keyboardShortcut("z", modifiers: [.command, .shift])
                .disabled(!vm.canRedo)

                Divider()

                Button("播放 / 暂停") {
                    vm.togglePlay()
                }
                .keyboardShortcut(.space, modifiers: [])
                .disabled(vm.package == nil)

                Button("在播放头切分片段") {
                    vm.splitAtPlayhead()
                }
                .keyboardShortcut("b", modifiers: [.command])
                .disabled(vm.package == nil)

                Button("删除选中片段") {
                    vm.deleteSelectedSlice()
                }
                .keyboardShortcut(.delete, modifiers: [])
                .disabled(vm.package == nil)

                Divider()

                Button("在播放头添加缩放") {
                    vm.addZoomAtPlayhead()
                }
                .keyboardShortcut("k", modifiers: [.command])
                .disabled(vm.package == nil)

                Button("自动生成缩放") {
                    vm.generateAutoZooms()
                }
                .keyboardShortcut("k", modifiers: [.command, .shift])
                .disabled(vm.package == nil)
            }
        }
    }
}
