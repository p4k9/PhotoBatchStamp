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
    @AppStorage("showWelcomeOnLaunch") private var showWelcomeOnLaunch: Bool = true
    @State private var showSplash: Bool = true
    @State private var hasInitializedSplash: Bool = false
    @State private var viewModel = PhotoBatchViewModel()

    var body: some Scene {
        WindowGroup("PhotoBatchStamp") {
            ZStack {
                if showSplash {
                    WelcomeSplashView(
                        showOnStartup: $showWelcomeOnLaunch,
                        onContinue: {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                showSplash = false
                            }
                        },
                        onImportAndContinue: {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                showSplash = false
                            }
                            viewModel.presentImportPanel()
                        }
                    )
                    .transition(.opacity)
                } else {
                    MainWorkspaceView(viewModel: viewModel)
                        .transition(.opacity)
                }
            }
            .frame(minWidth: 1040, minHeight: 640)
            .onAppear {
                if !hasInitializedSplash {
                    hasInitializedSplash = true
                    showSplash = showWelcomeOnLaunch
                }
                appDelegate.onOpenURLs = { urls in
                    showSplash = false
                    viewModel.importURLs(urls)
                }
                appDelegate.flushPendingURLs()
            }
            .onOpenURL { url in
                showSplash = false
                viewModel.importURLs([url])
            }
        }
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Show Welcome Screen") {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showSplash = true
                    }
                }
            }

            CommandGroup(replacing: .undoRedo) {
                Button("Undo") {
                    viewModel.undo()
                }
                .keyboardShortcut("z", modifiers: [.command])
                .disabled(!viewModel.canUndo)

                Button("Redo") {
                    viewModel.redo()
                }
                .keyboardShortcut("z", modifiers: [.command, .shift])
                .disabled(!viewModel.canRedo)
            }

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
                .disabled(viewModel.itemsToExport.isEmpty || viewModel.isExporting)

                Button("Export Contact Sheet…") {
                    viewModel.presentExportContactSheetPanelAndRun()
                }
                .keyboardShortcut("e", modifiers: [.command, .shift, .option])
                .disabled(viewModel.itemsToExport.isEmpty || viewModel.isExporting)
            }

            CommandMenu("Photo") {
                Button(viewModel.workspaceMode == .darkroom ? "Switch to Stamp Mode" : "Open Darkroom Editor") {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        viewModel.workspaceMode = (viewModel.workspaceMode == .darkroom) ? .stamp : .darkroom
                    }
                }
                .keyboardShortcut("d", modifiers: [.command])

                Divider()

                Button("Previous Photo") {
                    viewModel.selectPreviousItem()
                }
                .keyboardShortcut(.leftArrow, modifiers: [.command])
                .disabled(viewModel.selectedItem == nil)

                Button("Next Photo") {
                    viewModel.selectNextItem()
                }
                .keyboardShortcut(.rightArrow, modifiers: [.command])
                .disabled(viewModel.selectedItem == nil)

                Divider()

                Button("Auto Enhance") {
                    viewModel.toggleAutoEnhance()
                }
                .keyboardShortcut("e", modifiers: [.command, .option])
                .disabled(viewModel.selectedItem == nil)

                Button("White Balance Eyedropper") {
                    if viewModel.workspaceMode != .darkroom {
                        viewModel.workspaceMode = .darkroom
                    }
                    viewModel.isPickingWhiteBalance.toggle()
                }
                .keyboardShortcut("w", modifiers: [.command, .option])
                .disabled(viewModel.selectedItem == nil)

                Button("Flip Horizontal") {
                    viewModel.toggleFlipHorizontal()
                }
                .disabled(viewModel.selectedItem == nil)

                Button("Flip Vertical") {
                    viewModel.toggleFlipVertical()
                }
                .disabled(viewModel.selectedItem == nil)

                Divider()

                Button(viewModel.isComparingSplit ? "Hide Before / After Split" : "Before / After Split") {
                    viewModel.isComparingSplit.toggle()
                    if viewModel.isComparingSplit { viewModel.isCropping = false }
                }
                .keyboardShortcut("\\", modifiers: [])
                .disabled(viewModel.selectedItem == nil)

                Divider()

                Button("Zoom In") {
                    viewModel.zoomInCanvas()
                }
                .keyboardShortcut("=", modifiers: [.command])
                .disabled(viewModel.selectedItem == nil)

                Button("Zoom Out") {
                    viewModel.zoomOutCanvas()
                }
                .keyboardShortcut("-", modifiers: [.command])
                .disabled(viewModel.selectedItem == nil || viewModel.canvasZoom <= 1.01)

                Button("Zoom to Fit") {
                    viewModel.resetCanvasZoom()
                }
                .keyboardShortcut("0", modifiers: [.command, .option])
                .disabled(viewModel.selectedItem == nil || viewModel.canvasZoom <= 1.01)

                Divider()

                Button("Copy Edits") {
                    viewModel.copyEditsFromSelected()
                }
                .keyboardShortcut("c", modifiers: [.command, .option])
                .disabled(viewModel.selectedItem == nil)

                Button("Paste Edits") {
                    viewModel.pasteEditsToSelected()
                }
                .keyboardShortcut("v", modifiers: [.command, .option])
                .disabled(viewModel.copiedEdits == nil || viewModel.selectedItem == nil)

                Button("Paste Edits to All Photos") {
                    viewModel.pasteEditsToAllPhotos()
                }
                .disabled(viewModel.copiedEdits == nil || viewModel.items.isEmpty)

                Divider()

                Button("Toggle Pick Flag") {
                    viewModel.togglePick()
                }
                .keyboardShortcut("p", modifiers: [.command, .option])
                .disabled(viewModel.selectedItem == nil)

                Menu("Rate Photo") {
                    Button("Clear Rating") { viewModel.setRating(0) }
                        .keyboardShortcut("0", modifiers: [.command])
                    Button("★☆☆☆☆") { viewModel.setRating(1) }
                        .keyboardShortcut("1", modifiers: [.command])
                    Button("★★☆☆☆") { viewModel.setRating(2) }
                        .keyboardShortcut("2", modifiers: [.command])
                    Button("★★★☆☆") { viewModel.setRating(3) }
                        .keyboardShortcut("3", modifiers: [.command])
                    Button("★★★★☆") { viewModel.setRating(4) }
                        .keyboardShortcut("4", modifiers: [.command])
                    Button("★★★★★") { viewModel.setRating(5) }
                        .keyboardShortcut("5", modifiers: [.command])
                }
                .disabled(viewModel.selectedItem == nil)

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

                Button("AI Auto-Crop All Photos") {
                    viewModel.runAIAutoCropAll()
                }
                .disabled(viewModel.items.isEmpty || viewModel.isRunningAutoCrop)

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
            if viewModel.workspaceMode == .stamp || viewModel.showFilmstripInDarkroom {
                FilmstripSidebarView(viewModel: viewModel)
                    .frame(minWidth: 210, idealWidth: 240, maxWidth: 320)
            }

            PreviewCanvasView(viewModel: viewModel)
                .frame(minWidth: 500, maxWidth: .infinity, maxHeight: .infinity)

            if viewModel.workspaceMode == .darkroom {
                DarkroomInspectorView(viewModel: viewModel)
            } else {
                InspectorView(viewModel: viewModel)
            }
        }
        .preferredColorScheme(viewModel.workspaceMode == .darkroom ? .dark : nil)
    }
}
