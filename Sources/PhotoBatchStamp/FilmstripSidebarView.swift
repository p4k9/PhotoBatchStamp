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
            } else {
                List(selection: $viewModel.selectedItemID) {
                    ForEach(viewModel.items) { item in
                        FilmstripRowView(
                            item: item,
                            exifBadge: viewModel.exifBadge(for: item),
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
    let onExportSingle: () -> Void
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 10) {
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

            VStack(alignment: .leading, spacing: 3) {
                Text(item.filename)
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.middle)

                Text(exifBadge)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                if item.perPhotoQuarterTurns % 4 != 0
                    || !item.perPhotoCaption.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    || (item.perPhotoCrop.map { !$0.isFullImage } ?? false)
                    || item.perPhotoDateOverride != nil {
                    HStack(spacing: 4) {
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

            Spacer(minLength: 4)
        }
        .padding(.vertical, 3)
        .contextMenu {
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
