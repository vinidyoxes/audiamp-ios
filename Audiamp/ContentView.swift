import SwiftUI
import UniformTypeIdentifiers
import UIKit

private enum AppSection: String, CaseIterable, Hashable {
    case library = "Biblioteca"
    case player = "Player"
    case settings = "Ajustes"

    var icon: String {
        switch self {
        case .library: return "book"
        case .player: return "waveform"
        case .settings: return "slider.horizontal.3"
        }
    }
}

private enum LibraryFilter: String, CaseIterable, Hashable {
    case all = "Tudo"
    case music = "Músicas"
    case audiobooks = "Livros"
    case favorites = "Favoritos"
}

struct ContentView: View {
    @EnvironmentObject private var audio: AudioPlayer
    @StateObject private var library = MediaLibrary()
    @State private var section: AppSection = .library
    @State private var importing = false
    @State private var importError: String?
    @State private var editingCover: MediaItem?

    var body: some View {
        ZStack {
            AudiampTheme.background.ignoresSafeArea()
            VStack(spacing: 0) {
                Group {
                    switch section {
                    case .library:
                        LibraryScreen(
                            library: library,
                            audio: audio,
                            importing: $importing,
                            editCover: { editingCover = $0 },
                            openPlayer: { section = .player }
                        )
                    case .player:
                        NowPlayingScreen(library: library, audio: audio, editCover: { editingCover = $0 })
                    case .settings:
                        SettingsScreen(library: library, audio: audio)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if section != .player, audio.currentItemID != nil {
                    MiniPlayer(audio: audio) { section = .player }
                        .padding(.horizontal, 12)
                        .padding(.bottom, 8)
                }

                BottomDock(section: $section)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            if audio.currentItemID == nil { library.restore(with: audio) }
        }
        .onChange(of: audio.currentItemID) { id in
            if let id { library.markPlayed(id) }
        }
        .sheet(item: $editingCover) { item in
            CoverEditor(item: item, library: library, audio: audio)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $importing) {
            AudioDocumentPicker { result in
                importing = false
                switch result {
                case .success(let urls):
                    do {
                        let imported = try library.importFiles(urls)
                        if let first = imported.first {
                            library.open(first, with: audio, queue: imported)
                            section = .player
                        }
                    } catch {
                        importError = "Não foi possível importar: \(error.localizedDescription)"
                    }
                case .failure(let error):
                    importError = "Erro ao selecionar arquivo: \(error.localizedDescription)"
                }
            }
        }
        .alert("Falha na importação", isPresented: Binding(
            get: { importError != nil },
            set: { if !$0 { importError = nil } }
        )) {
            Button("OK") { importError = nil }
        } message: {
            Text(importError ?? "")
        }
    }
}

private struct LibraryScreen: View {
    @ObservedObject var library: MediaLibrary
    @ObservedObject var audio: AudioPlayer
    @Binding var importing: Bool
    let editCover: (MediaItem) -> Void
    let openPlayer: () -> Void
    @State private var search = ""
    @State private var filter: LibraryFilter = .all

    private var filteredItems: [MediaItem] {
        library.items
            .filter { item in
                switch filter {
                case .all: return true
                case .music: return item.kind == .music
                case .audiobooks: return item.kind == .audiobook
                case .favorites: return item.isFavorite
                }
            }
            .filter { item in
                search.isEmpty || [item.title, item.artist, item.album]
                    .joined(separator: " ")
                    .localizedCaseInsensitiveContains(search)
            }
            .sorted { ($0.lastPlayedAt ?? $0.addedAt) > ($1.lastPlayedAt ?? $1.addedAt) }
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                header
                if library.items.isEmpty {
                    emptyState
                } else if filteredItems.isEmpty {
                    noResults
                } else {
                    libraryList
                }
            }
            .padding(.bottom, 18)
        }
        .scrollIndicators(.hidden)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("AUDIAMP")
                        .font(.system(size: 27, weight: .black, design: .rounded))
                        .tracking(1.4)
                    Text("Sua coleção. Seu som.")
                        .font(.caption)
                        .foregroundStyle(AudiampTheme.secondaryText)
                }
                Spacer()
                Button { importing = true } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 18, weight: .bold))
                        .frame(width: 44, height: 44)
                        .background(AudiampTheme.accent, in: Circle())
                        .foregroundStyle(.black)
                }
                .accessibilityLabel("Importar áudios")
            }

            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(AudiampTheme.secondaryText)
                TextField("Faixa, artista ou álbum", text: $search)
                    .textInputAutocapitalization(.never)
                if !search.isEmpty {
                    Button { search = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(AudiampTheme.secondaryText)
                    }
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 46)
            .background(AudiampTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(LibraryFilter.allCases, id: \.self) { option in
                        Button { filter = option } label: {
                            Text(option.rawValue)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(filter == option ? Color.black : Color.white.opacity(0.72))
                                .padding(.horizontal, 15)
                                .frame(height: 34)
                                .background(
                                    filter == option ? AudiampTheme.accent : AudiampTheme.surface,
                                    in: Capsule()
                                )
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 18)
    }

    private var libraryList: some View {
        VStack(spacing: 0) {
            HStack {
                Text("\(filteredItems.count) ITENS")
                    .font(.caption2.weight(.bold))
                    .tracking(1.3)
                    .foregroundStyle(AudiampTheme.secondaryText)
                Spacer()
                Image(systemName: "arrow.up.arrow.down")
                    .font(.caption)
                    .foregroundStyle(AudiampTheme.secondaryText)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 8)

            ForEach(filteredItems) { item in
                Button {
                    library.open(item, with: audio, queue: filteredItems)
                    openPlayer()
                } label: {
                    MediaRow(
                        item: item,
                        isPlaying: audio.currentItemID == item.id,
                        artworkURL: library.artworkURL(for: item)
                    )
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button { editCover(item) } label: {
                        Label("Editar capa", systemImage: "photo")
                    }
                    Button {
                        library.toggleFavorite(item.id)
                    } label: {
                        Label(item.isFavorite ? "Remover dos favoritos" : "Favoritar", systemImage: item.isFavorite ? "heart.slash" : "heart")
                    }
                    Button {
                        library.toggleKind(item.id)
                    } label: {
                        Label("Marcar como \(item.kind == .music ? "audiobook" : "música")", systemImage: "arrow.triangle.2.circlepath")
                    }
                    Button(role: .destructive) {
                        library.remove(item, player: audio)
                    } label: {
                        Label("Remover", systemImage: "trash")
                    }
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle().fill(AudiampTheme.accent.opacity(0.12)).frame(width: 112, height: 112)
                Image(systemName: "waveform.badge.plus")
                    .font(.system(size: 45, weight: .light))
                    .foregroundStyle(AudiampTheme.accent)
            }
            Text("Sua biblioteca está vazia")
                .font(.title3.bold())
            Text("Importe músicas ou audiobooks do app Arquivos. O Audiamp mantém tudo disponível offline.")
                .font(.subheadline)
                .foregroundStyle(AudiampTheme.secondaryText)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 310)
            Button { importing = true } label: {
                Label("Importar arquivos", systemImage: "square.and.arrow.down")
                    .font(.headline)
                    .foregroundStyle(.black)
                    .padding(.horizontal, 20)
                    .frame(height: 48)
                    .background(AudiampTheme.accent, in: Capsule())
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 70)
        .padding(.horizontal, 24)
    }

    private var noResults: some View {
        VStack(spacing: 12) {
            Image(systemName: "magnifyingglass").font(.largeTitle)
            Text("Nenhum resultado").font(.headline)
            Text("Tente outro termo ou filtro.").foregroundStyle(AudiampTheme.secondaryText)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 70)
    }
}

private struct MediaRow: View {
    let item: MediaItem
    let isPlaying: Bool
    let artworkURL: URL?

    var body: some View {
        HStack(spacing: 13) {
            MediaArtwork(title: item.title, kind: item.kind, size: 58, artworkURL: artworkURL)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    if isPlaying {
                        Image(systemName: "waveform")
                            .font(.caption2.bold())
                            .foregroundStyle(AudiampTheme.accent)
                    }
                    Text(item.title)
                        .font(.system(size: 16, weight: .semibold))
                        .lineLimit(1)
                }
                Text(item.artist + (item.album.isEmpty ? "" : "  •  " + item.album))
                    .font(.caption)
                    .foregroundStyle(AudiampTheme.secondaryText)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Image(systemName: item.kind.icon)
                    Text(item.kind.title.uppercased())
                    if item.duration > 0 {
                        Text("•")
                        Text(formatCompact(item.duration))
                    }
                }
                .font(.system(size: 9, weight: .bold))
                .tracking(0.7)
                .foregroundStyle(isPlaying ? AudiampTheme.accent : AudiampTheme.secondaryText)
            }
            Spacer()
            if item.isFavorite {
                Image(systemName: "heart.fill")
                    .font(.caption)
                    .foregroundStyle(AudiampTheme.accent)
            }
            Image(systemName: "ellipsis")
                .foregroundStyle(AudiampTheme.secondaryText)
                .frame(width: 28)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }
}

private struct SettingsScreen: View {
    @ObservedObject var library: MediaLibrary
    @ObservedObject var audio: AudioPlayer
    @AppStorage("audiamp.skipInterval") private var skipInterval = 15

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("AJUSTES")
                        .font(.system(size: 27, weight: .black, design: .rounded))
                        .tracking(1.2)
                    Text("Controle a experiência de reprodução")
                        .font(.caption)
                        .foregroundStyle(AudiampTheme.secondaryText)
                }

                SettingsCard(title: "REPRODUÇÃO", icon: "play.fill") {
                    Picker("Avançar e retroceder", selection: $skipInterval) {
                        ForEach([10, 15, 30, 45, 60], id: \.self) { value in
                            Text("\(value) segundos").tag(value)
                        }
                    }
                    .tint(AudiampTheme.accent)
                }

                SettingsCard(title: "BIBLIOTECA", icon: "externaldrive.fill") {
                    VStack(spacing: 12) {
                        StatRow(label: "Músicas", value: "\(library.musicCount)")
                        Divider().overlay(AudiampTheme.separator)
                        StatRow(label: "Audiobooks", value: "\(library.audiobookCount)")
                        Divider().overlay(AudiampTheme.separator)
                        StatRow(label: "Tempo total", value: formatCompact(library.totalDuration))
                    }
                }

                SettingsCard(title: "SOBRE", icon: "waveform") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Audiamp")
                            .font(.headline)
                        Text("Player offline para músicas e audiobooks, criado com SwiftUI e AVFoundation.")
                            .font(.subheadline)
                            .foregroundStyle(AudiampTheme.secondaryText)
                    }
                }
            }
            .padding(20)
        }
        .scrollIndicators(.hidden)
        .onChange(of: skipInterval) { audio.updateRemoteSkipInterval($0) }
    }
}

private struct SettingsCard<Content: View>: View {
    let title: String
    let icon: String
    let content: Content

    init(title: String, icon: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.icon = icon
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Label(title, systemImage: icon)
                .font(.caption.bold())
                .tracking(1.1)
                .foregroundStyle(AudiampTheme.accent)
            content
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .audiampCard()
    }
}

private struct StatRow: View {
    let label: String
    let value: String
    var body: some View {
        HStack {
            Text(label).foregroundStyle(AudiampTheme.secondaryText)
            Spacer()
            Text(value).fontWeight(.semibold)
        }
        .font(.subheadline)
    }
}

private struct MiniPlayer: View {
    @ObservedObject var audio: AudioPlayer
    let open: () -> Void

    var body: some View {
        HStack(spacing: 11) {
            HStack(spacing: 11) {
                MediaArtwork(title: audio.title, kind: audio.kind, size: 45, artworkURL: audio.artworkURL)
                VStack(alignment: .leading, spacing: 3) {
                    Text(audio.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(audio.artist).font(.caption2).foregroundStyle(AudiampTheme.secondaryText).lineLimit(1)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: open)
            Spacer()
            Button { audio.toggle() } label: {
                Image(systemName: audio.isPlaying ? "pause.fill" : "play.fill")
                    .frame(width: 36, height: 36)
                    .background(AudiampTheme.accent, in: Circle())
                    .foregroundStyle(.black)
            }
            Button { audio.next() } label: {
                Image(systemName: "forward.end.fill")
                    .foregroundStyle(.white)
                    .frame(width: 30)
            }
        }
        .padding(8)
        .audiampCard()
    }
}

private struct BottomDock: View {
    @Binding var section: AppSection

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppSection.allCases, id: \.self) { item in
                let selected = section == item
                Button { section = item } label: {
                    VStack(spacing: 4) {
                        Group {
                            if item == .player {
                                WaveMark()
                            } else {
                                Image(systemName: item.icon)
                                    .font(.system(size: 18, weight: .medium))
                            }
                        }
                        .frame(width: 54, height: 30)
                        .background(selected ? AudiampTheme.accentSurface : Color.clear, in: Capsule())
                        Text(item.rawValue)
                            .font(.caption.weight(selected ? .bold : .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(selected ? AudiampTheme.accent : AudiampTheme.secondaryText)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(AudiampTheme.elevated.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(AudiampTheme.separator).frame(height: 1) }
    }
}

private struct AudioDocumentPicker: UIViewControllerRepresentable {
    let completion: (Result<[URL], Error>) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(completion: completion) }
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(
            forOpeningContentTypes: [.audio, .mp3, .mpeg4Audio],
            asCopy: true
        )
        picker.allowsMultipleSelection = true
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let completion: (Result<[URL], Error>) -> Void
        init(completion: @escaping (Result<[URL], Error>) -> Void) { self.completion = completion }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard !urls.isEmpty else {
                completion(.failure(NSError(
                    domain: "Audiamp",
                    code: 1,
                    userInfo: [NSLocalizedDescriptionKey: "Nenhum arquivo selecionado."]
                )))
                return
            }
            completion(.success(urls))
        }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            completion(.success([]))
        }
    }
}

private func formatCompact(_ seconds: Double) -> String {
    guard seconds.isFinite else { return "0 min" }
    let value = Int(max(0, seconds))
    if value >= 3600 { return "\(value / 3600)h \((value / 60) % 60)min" }
    if value >= 60 { return "\(value / 60) min" }
    return "\(value)s"
}
