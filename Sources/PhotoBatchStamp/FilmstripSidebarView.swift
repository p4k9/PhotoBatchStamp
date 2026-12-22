import PhotoBatchCore
import SwiftUI
import UniformTypeIdentifiers

struct FilmstripSidebarView: View {
    @Bindable var viewModel: PhotoBatchViewModel
    @State private var isDropTargeted = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label("Photos (\(viewModel.items.count))", systemImage: "photo.stack")
                    .font(.headline)
                Spacer()
                Button {
                    viewModel.presentImportPanel()
                } label: {
                    Image(systemName: "plus")
                }
                .buttonStyle(.borderless)
                .help("Import photos or folders (⌘O)")

                if !viewModel.items.isEmpty {
                    Button {
                        viewModel.clearAllItems()
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.borderless)
                    .help("Clear all photos")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

            if !viewModel.items.isEmpty {
                Picker("Filter", selection: $viewModel.filmstripFilter) {
                    Text("All (\(viewModel.items.count))").tag(FilmstripFilter.all)
                    Text("Picked (\(viewModel.pickedCount))").tag(FilmstripFilter.picked)
                    Text("★ (\(viewModel.ratedCount))").tag(FilmstripFilter.rated)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .controlSize(.small)
                .padding(.horizontal, 10)
                .padding(.bottom, 8)
            }

            Divider()

            if viewModel.items.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "photo.badge.plus")
                        .font(.system(size: 30))
                        .foregroundStyle(.secondary)
                    Text("No photos yet")
                        .font(.subheadline.weight(.medium))
                    Text("Drop images or folders here")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("Import Photos…") {
                        viewModel.presentImportPanel()
                    }
                    .controlSize(.small)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding()
            } else if viewModel.filteredItems.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: viewModel.filmstripFilter == .picked ? "flag" : "star")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                    Text("No \(viewModel.filmstripFilter.displayName.lowercased()) photos")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("Show All") {
                        viewModel.filmstripFilter = .all
                    }
                    .controlSize(.small)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding()
            } else {
                List(selection: $viewModel.selectedItemID) {
                    ForEach(viewModel.filteredItems) { item in
                        FilmstripRowView(
                            item: item,
                            exifBadge: viewModel.exifBadge(for: item),
                            hasCopiedEdits: viewModel.copiedEdits != nil,
                            onTogglePick: { viewModel.togglePick(for: item.id) },
                            onSetRating: { viewModel.setRating($0, for: item.id) },
                            onCopyEdits: {
                                viewModel.selectedItemID = item.id
                                viewModel.copyEditsFromSelected()
                            },
                            onPasteEdits: {
                                viewModel.selectedItemID = item.id
                                viewModel.pasteEditsToSelected()
                            },
                            onExportSingle: { viewModel.presentExportSinglePhotoPanelAndRun(for: item) },
                            onRemove: { viewModel.removeItem(item) }
                        )
                        .tag(item.id)
                    }
                }
                .listStyle(.sidebar)
            }
        }
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2, dash: [6]))
                    .padding(6)
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            handleFileDrop(providers: providers, viewModel: viewModel)
        }
    }
}

private struct FilmstripRowView: View {
    let item: PhotoItem
    let exifBadge: String
    let hasCopiedEdits: Bool
    let onTogglePick: () -> Void
    let onSetRating: (Int) -> Void
    let onCopyEdits: () -> Void
    let onPasteEdits: () -> Void
    let onExportSingle: () -> Void
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            ZStack(alignment: .topTrailing) {
                Group {
                    if let thumb = item.thumbnail {
                        Image(nsImage: thumb)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } else {
                        ZStack {
                            Color.secondary.opacity(0.15)
                            Image(systemName: "photo")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(width: 48, height: 48)
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .overlay(
                    RoundedRectangle(cornerRadius: 5)
                        .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                )

                if item.isPicked {
                    Image(systemName: "flag.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(.white)
                        .padding(3)
                        .background(Color.accentColor, in: Circle())
                        .offset(x: 4, y: -4)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text(item.filename)
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 2)
                    Button(action: onTogglePick) {
                        Image(systemName: item.isPicked ? "flag.fill" : "flag")
                            .font(.caption2)
                            .foregroundStyle(item.isPicked ? Color.accentColor : Color.secondary.opacity(0.5))
                    }
                    .buttonStyle(.plain)
                    .help(item.isPicked ? "Unpick photo" : "Pick photo")
                }

                Text(exifBadge)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    // Compact interactive star rating
                    HStack(spacing: 1) {
                        ForEach(1...5, id: \.self) { star in
                            Image(systemName: star <= item.rating ? "star.fill" : "star")
                                .font(.system(size: 8.5))
                                .foregroundStyle(star <= item.rating ? Color.yellow : Color.secondary.opacity(0.35))
                                .onTapGesture {
                                    onSetRating(star)
                                }
                        }
                    }

                    if item.perPhotoCrop.map({ !$0.isFullImage }) ?? false {
                        Image(systemName: "crop")
                            .font(.caption2)
                            .foregroundStyle(.tint)
                    }
                    if item.perPhotoQuarterTurns % 4 != 0 {
                        Image(systemName: "rotate.right")
                            .font(.caption2)
                            .foregroundStyle(.tint)
                    }
                    if !item.perPhotoCaption.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Image(systemName: "text.bubble")
                            .font(.caption2)
                            .foregroundStyle(.tint)
                    }
                    if item.perPhotoDateOverride != nil {
                        Image(systemName: "calendar")
                            .font(.caption2)
                            .foregroundStyle(.tint)
                    }
                }
            }
        }
        .padding(.vertical, 3)
        .contextMenu {
            Button(item.isPicked ? "Unpick Photo" : "Pick Photo", action: onTogglePick)
            Menu("Rate Photo") {
                Button("No Rating") { onSetRating(0) }
                ForEach(1...5, id: \.self) { star in
                    Button(String(repeating: "★", count: star)) { onSetRating(star) }
                }
            }
            Divider()
            Button("Copy Edits", action: onCopyEdits)
            Button("Paste Edits", action: onPasteEdits)
                .disabled(!hasCopiedEdits)
            Divider()
            Button("Export This Photo…", action: onExportSingle)
            Button("Reveal in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([item.url])
            }
            Divider()
            Button("Remove from Batch", role: .destructive, action: onRemove)
        }
    }
}

@MainActor
func handleFileDrop(providers: [NSItemProvider], viewModel: PhotoBatchViewModel) -> Bool {
    let fileProviders = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
    guard !fileProviders.isEmpty else { return false }

    Task {
        var urls: [URL] = []
        for provider in fileProviders {
            if let url = await loadDroppedFileURL(from: provider) {
                urls.append(url)
            }
        }
        if !urls.isEmpty {
            viewModel.importURLs(urls)
        }
    }
    return true
}

@MainActor
private func loadDroppedFileURL(from provider: NSItemProvider) async -> URL? {
    await withCheckedContinuation { continuation in
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            if let data = item as? Data,
               let url = URL(dataRepresentation: data, relativeTo: nil) {
                continuation.resume(returning: url)
            } else if let url = item as? URL {
                continuation.resume(returning: url)
            } else {
                continuation.resume(returning: nil)
            }
        }
    }
}
