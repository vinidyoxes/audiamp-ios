import ImageIO
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct CoverEditor: View {
    let item: MediaItem
    let library: MediaLibrary
    let audio: AudioPlayer
    @Environment(\.dismiss) private var dismiss
    @State private var photo: PhotosPickerItem?
    @State private var showFiles = false
    @State private var saving = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                HStack(spacing: 14) {
                    MediaArtwork(title: item.title, kind: item.kind, size: 64,
                                 artworkURL: library.artworkURL(for: item))
                    Text(item.title).font(.headline).lineLimit(2)
                    if saving { ProgressView() }
                }
                Section {
                    PhotosPicker(selection: $photo, matching: .images) {
                        Label("Escolher das Fotos", systemImage: "photo.on.rectangle")
                    }
                    Button { showFiles = true } label: {
                        Label("Escolher em Arquivos", systemImage: "folder")
                    }
                    if item.customArtworkFilename != nil {
                        Button(role: .destructive) {
                            save { nil }
                        } label: {
                            Label("Remover capa personalizada", systemImage: "trash")
                        }
                    }
                } footer: {
                    Text("A capa fica salva no Audiamp. O arquivo de áudio original é preservado.")
                }
            }
            .disabled(saving)
            .navigationTitle("Editar capa")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }.disabled(saving)
                }
            }
        }
        .tint(AudiampTheme.accent)
        .interactiveDismissDisabled(saving)
        .onChange(of: photo) { selection in
            guard let selection else { return }
            save {
                guard let data = try await selection.loadTransferable(type: Data.self) else {
                    throw CoverError.invalidImage
                }
                return try await Task.detached(priority: .userInitiated) {
                    try coverJPEG(source: CGImageSourceCreateWithData(data as CFData, nil))
                }.value
            }
        }
        .fileImporter(isPresented: $showFiles, allowedContentTypes: [.image]) { result in
            save {
                let url = try result.get()
                return try await Task.detached(priority: .userInitiated) {
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    return try coverJPEG(source: CGImageSourceCreateWithURL(url as CFURL, nil))
                }.value
            }
        }
        .alert("Não foi possível salvar a capa", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func save(_ load: @escaping () async throws -> Data?) {
        guard !saving else { return }
        saving = true
        Task { @MainActor in
            defer { saving = false }
            do {
                let data = try await load()
                try library.setCover(data, for: item.id, player: audio)
                dismiss()
            } catch {
                photo = nil
                errorMessage = error.localizedDescription
            }
        }
    }
}

private enum CoverError: LocalizedError {
    case invalidImage
    var errorDescription: String? { "Escolha uma imagem válida para a capa." }
}

private func coverJPEG(source: CGImageSource?) throws -> Data {
    let options: [CFString: Any] = [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceThumbnailMaxPixelSize: 1200
    ]
    guard let source,
          let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
          let data = UIImage(cgImage: image).jpegData(compressionQuality: 0.9)
    else { throw CoverError.invalidImage }
    return data
}
