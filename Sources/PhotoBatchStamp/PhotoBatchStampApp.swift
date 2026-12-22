import AppKit
import PhotoBatchCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var onOpenURLs: (([URL]) -> Void)?
    private var pendingURLs: [URL] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Ensure launching via `swift run` brings the window to the foreground as a normal macOS app.
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        if let onOpenURLs {
            onOpenURLs(urls)
        } else {
            pendingURLs.append(contentsOf: urls)
        }
    }

    func flushPendingURLs() {
        guard !pendingURLs.isEmpty, let onOpenURLs else { return }
        let urls = pendingURLs
        pendingURLs.removeAll()
        onOpenURLs(urls)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
struct PhotoBatchStampApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var viewModel = PhotoBatchViewModel()

    var body: some Scene {
        WindowGroup("PhotoBatchStamp") {
            MainWorkspaceView(viewModel: viewModel)
                .frame(minWidth: 1040, minHeight: 640)
                .onAppear {
                    appDelegate.onOpenURLs = { urls in
                        viewModel.importURLs(urls)
                    }
                    appDelegate.flushPendingURLs()
                }
                .onOpenURL { url in
                    viewModel.importURLs([url])
                }
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Import Photos or Folders…") {
                    viewModel.presentImportPanel()
                }
                .keyboardShortcut("o", modifiers: [.command])

                Divider()

                Button("Export Current Photo…") {
                    viewModel.presentExportSinglePhotoPanelAndRun()
                }
                .keyboardShortcut("e", modifiers: [.command])
                .disabled(viewModel.selectedItem == nil || viewModel.isExporting)

                Button("Export Batch…") {
                    viewModel.presentExportPanelAndRun()
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(viewModel.items.isEmpty || viewModel.isExporting)
            }

            CommandMenu("Photo") {
                Button("Previous Photo") {
                    viewModel.selectPreviousItem()
                }
                .keyboardShortcut(.leftArrow, modifiers: [.command])
                .disabled(viewModel.selectedItemIndex == nil || viewModel.selectedItemIndex == 0)

                Button("Next Photo") {
                    viewModel.selectNextItem()
                }
                .keyboardShortcut(.rightArrow, modifiers: [.command])
                .disabled(viewModel.selectedItemIndex == nil || viewModel.selectedItemIndex == viewModel.items.count - 1)

                Divider()

                Button("Rotate Left 90°") {
                    viewModel.rotateSelectedPhoto(quarterTurnsDelta: -1)
                }
                .keyboardShortcut("[", modifiers: [.command])
                .disabled(viewModel.selectedItem == nil)

                Button("Rotate Right 90°") {
                    viewModel.rotateSelectedPhoto(quarterTurnsDelta: 1)
                }
                .keyboardShortcut("]", modifiers: [.command])
                .disabled(viewModel.selectedItem == nil)

                Divider()

                Button(viewModel.isCropping ? "Apply Crop" : "Crop Photo") {
                    viewModel.toggleCropMode()
                }
                .keyboardShortcut("k", modifiers: [.command])
                .disabled(viewModel.selectedItem == nil)

                Button("AI Auto-Crop") {
                    viewModel.runAIAutoCrop()
                }
                .keyboardShortcut("a", modifiers: [.command, .shift])
                .disabled(viewModel.selectedItem == nil || viewModel.isRunningAutoCrop)

                Divider()

                Button("Reset to Original") {
                    viewModel.resetSelectedPhotoToOriginal()
                }
                .keyboardShortcut("r", modifiers: [.command, .option])
                .disabled(viewModel.selectedItem == nil || !viewModel.hasAnyEditsToReset)
            }
        }
    }
}

private struct MainWorkspaceView: View {
    @Bindable var viewModel: PhotoBatchViewModel

    var body: some View {
        HSplitView {
            FilmstripSidebarView(viewModel: viewModel)
                .frame(minWidth: 210, idealWidth: 240, maxWidth: 320)

            PreviewCanvasView(viewModel: viewModel)
                .frame(minWidth: 500, maxWidth: .infinity, maxHeight: .infinity)

            InspectorView(viewModel: viewModel)
        }
    }
}
