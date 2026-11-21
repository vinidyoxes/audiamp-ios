import SwiftUI
import UniformTypeIdentifiers
import UIKit

private enum AppSection: String, CaseIterable, Hashable {
    case library = "Biblioteca"
    case player = "Player"
    case settings = "Ajustes"

    var icon: String {
        switch self {
        case .library: return "square.grid.2x2.fill"
        case .player: return "waveform.circle.fill"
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
                            openPlayer: { section = .player }
                        )
                    case .player:
                        NowPlayingScreen(library: library, audio: audio)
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

private struct NowPlayingScreen: View {
    @ObservedObject var library: MediaLibrary
    @ObservedObject var audio: AudioPlayer
    @AppStorage("audiamp.skipInterval") private var skipInterval = 15
    @State private var showQueue = false
    @State private var showSleepTimer = false

    private var currentItem: MediaItem? { library.item(id: audio.currentItemID) }

    var body: some View {
        ZStack {
            if let artworkURL = audio.artworkURL,
               let image = UIImage(contentsOfFile: artworkURL.path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .blur(radius: 55)
                    .scaleEffect(1.25)
                    .opacity(0.34)
                    .ignoresSafeArea()
                LinearGradient(
                    colors: [Color.black.opacity(0.22), AudiampTheme.background.opacity(0.78), AudiampTheme.background],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
            } else {
                LinearGradient(
                    colors: [AudiampTheme.accent.opacity(0.24), AudiampTheme.background, AudiampTheme.background],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()
            }

            if audio.currentItemID == nil {
                emptyPlayer
            } else {
                GeometryReader { geometry in
                    let compact = geometry.size.height < 650
                    ScrollView {
                        VStack(spacing: compact ? 13 : 20) {
                            playerHeader
                            MediaArtwork(
                                title: audio.title,
                                kind: audio.kind,
                                size: min(geometry.size.width - 72, compact ? 245 : 330),
                                hero: true,
                                artworkURL: audio.artworkURL
                            )
                            .gesture(
                                DragGesture(minimumDistance: 35)
                                    .onEnded { value in
                                        if value.translation.width < -60 { audio.next() }
                                        if value.translation.width > 60 { audio.previous() }
                                    }
                            )
                            trackInfo
                            timeline
                            transport
                            utilityControls
                            if audio.kind == .audiobook { audiobookControls }
                        }
                        .padding(.horizontal, 24)
                        .padding(.top, 12)
                        .padding(.bottom, 18)
                    }
                    .scrollIndicators(.hidden)
                }
            }
        }
        .sheet(isPresented: $showQueue) { queueSheet }
        .confirmationDialog("Sleep timer", isPresented: $showSleepTimer, titleVisibility: .visible) {
            ForEach([15, 30, 45, 60, 90], id: \.self) { minutes in
                Button("\(minutes) minutos") { audio.startSleepTimer(minutes: minutes) }
            }
            if audio.sleepTimerEnd != nil {
                Button("Cancelar timer", role: .destructive) { audio.cancelSleepTimer() }
            }
        }
    }

    private var playerHeader: some View {
        HStack {
            Button { showQueue = true } label: {
                Image(systemName: "list.bullet")
            }
            Spacer()
            VStack(spacing: 2) {
                Text("REPRODUZINDO AGORA")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1.8)
                Text(audio.kind.title)
                    .font(.caption2)
                    .foregroundStyle(AudiampTheme.secondaryText)
            }
            Spacer()
            Menu {
                if let id = audio.currentItemID {
                    Button { library.toggleFavorite(id) } label: {
                        Label(currentItem?.isFavorite == true ? "Desfavoritar" : "Favoritar", systemImage: "heart")
                    }
                }
                Button { audio.addBookmark() } label: {
                    Label("Adicionar bookmark", systemImage: "bookmark")
                }
                Button { showSleepTimer = true } label: {
                    Label("Sleep timer", systemImage: "moon.zzz")
                }
            } label: {
                Image(systemName: "ellipsis")
            }
        }
        .font(.headline)
        .foregroundStyle(.white)
        .frame(height: 34)
    }

    private var trackInfo: some View {
        VStack(spacing: 5) {
            Text(audio.title)
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .lineLimit(2)
                .multilineTextAlignment(.center)
            Text(audio.artist.isEmpty ? "Artista desconhecido" : audio.artist)
                .font(.subheadline)
                .foregroundStyle(AudiampTheme.secondaryText)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    private var timeline: some View {
        VStack(spacing: 5) {
            Slider(
                value: Binding(
                    get: { min(audio.currentTime, max(1, audio.duration)) },
                    set: { audio.seek($0) }
                ),
                in: 0...max(1, audio.duration)
            )
            .tint(AudiampTheme.accent)
            HStack {
                Text(formatTime(audio.currentTime))
                Spacer()
                if audio.sleepTimerEnd != nil {
                    Label(formatCompact(audio.sleepTimerRemaining), systemImage: "moon.zzz.fill")
                        .foregroundStyle(AudiampTheme.accent)
                }
                Spacer()
                Text("-" + formatTime(max(0, audio.duration - audio.currentTime)))
            }
            .font(.caption2.monospacedDigit())
            .foregroundStyle(AudiampTheme.secondaryText)
        }
    }

    private var transport: some View {
        HStack(spacing: 28) {
            Button { audio.previous() } label: {
                Image(systemName: "backward.end.fill")
                    .font(.system(size: 27))
            }
            Button { audio.toggle() } label: {
                Image(systemName: audio.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 30, weight: .black))
                    .offset(x: audio.isPlaying ? 0 : 2)
                    .frame(width: 76, height: 76)
                    .background(AudiampTheme.accent, in: Circle())
                    .foregroundStyle(.black)
                    .shadow(color: AudiampTheme.accent.opacity(0.25), radius: 20)
            }
            .accessibilityLabel(audio.isPlaying ? "Pausar" : "Reproduzir")
            Button { audio.next() } label: {
                Image(systemName: "forward.end.fill")
                    .font(.system(size: 27))
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
    }

    private var utilityControls: some View {
        HStack {
            PlayerUtilityButton(
                icon: "shuffle",
                title: "Aleatório",
                active: audio.isShuffling,
                action: audio.toggleShuffle
            )
            Spacer()
            PlayerUtilityButton(icon: "list.bullet", title: "Fila", active: false) { showQueue = true }
            Spacer()
            PlayerUtilityButton(
                icon: audio.repeatMode.icon,
                title: audio.repeatMode == .off ? "Repetir" : audio.repeatMode.accessibilityLabel,
                active: audio.repeatMode != .off,
                action: audio.cycleRepeatMode
            )
            Spacer()
            PlayerUtilityButton(
                icon: currentItem?.isFavorite == true ? "heart.fill" : "heart",
                title: "Favorito",
                active: currentItem?.isFavorite == true
            ) {
                if let id = audio.currentItemID { library.toggleFavorite(id) }
            }
        }
        .padding(.horizontal, 4)
    }

    private var audiobookControls: some View {
        HStack(spacing: 10) {
            Button { audio.skip(-Double(skipInterval)) } label: {
                Label("\(skipInterval)s", systemImage: "gobackward")
            }
            Menu {
                ForEach([0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.5], id: \.self) { value in
                    Button { audio.setSpeed(Float(value)) } label: {
                        if audio.speed == Float(value) {
                            Label(String(format: "%.2gx", value), systemImage: "checkmark")
                        } else {
                            Text(String(format: "%.2gx", value))
                        }
                    }
                }
            } label: {
                Label(String(format: "%.2gx", Double(audio.speed)), systemImage: "speedometer")
            }
            Button { audio.skip(Double(skipInterval)) } label: {
                Label("\(skipInterval)s", systemImage: "goforward")
            }
        }
        .font(.caption.weight(.bold))
        .labelStyle(.titleAndIcon)
        .buttonStyle(AudiampPillButtonStyle())
    }

    private var queueSheet: some View {
        NavigationStack {
            List {
                Section("Fila") {
                    ForEach(audio.queue) { source in
                        Button { audio.playQueueItem(id: source.id); showQueue = false } label: {
                            HStack(spacing: 12) {
                                Image(systemName: source.id == audio.currentItemID ? "waveform" : source.kind.icon)
                                    .foregroundStyle(source.id == audio.currentItemID ? AudiampTheme.accent : .secondary)
                                    .frame(width: 24)
                                VStack(alignment: .leading) {
                                    Text(source.title).lineLimit(1)
                                    Text(source.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                            }
                        }
                        .foregroundStyle(.primary)
                    }
                }
                if !audio.bookmarks.isEmpty {
                    Section("Bookmarks") {
                        ForEach(audio.bookmarks, id: \.self) { bookmark in
                            HStack {
                                Button {
                                    audio.seek(bookmark)
                                    showQueue = false
                                } label: {
                                    Label(formatTime(bookmark), systemImage: "bookmark.fill")
                                        .foregroundStyle(.primary)
                                }
                                Spacer()
                                Button(role: .destructive) {
                                    audio.removeBookmark(bookmark)
                                } label: {
                                    Image(systemName: "trash")
                                }
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(AudiampTheme.background)
            .navigationTitle("Fila de reprodução")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var emptyPlayer: some View {
        VStack(spacing: 18) {
            MediaArtwork(title: "Audiamp", kind: .music, size: 220, hero: true)
            Text("Nada reproduzindo").font(.title2.bold())
            Text("Escolha uma música ou audiobook na sua biblioteca.")
                .foregroundStyle(AudiampTheme.secondaryText)
                .multilineTextAlignment(.center)
        }
        .padding(30)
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

private struct MediaArtwork: View {
    let title: String
    let kind: MediaKind
    let size: CGFloat
    var hero = false
    var artworkURL: URL? = nil

    private var initials: String {
        let words = title.split(separator: " ").prefix(2)
        let value = words.compactMap(\.first).map(String.init).joined()
        return value.isEmpty ? "A" : value.uppercased()
    }

    var body: some View {
        ZStack {
            if let artworkURL, let image = UIImage(contentsOfFile: artworkURL.path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                LinearGradient(
                    colors: [AudiampTheme.accent, Color(red: 0.48, green: 0.08, blue: 0.16), AudiampTheme.surface],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Circle()
                    .stroke(Color.white.opacity(0.11), lineWidth: hero ? 16 : 5)
                    .frame(width: size * 0.66)
                Circle()
                    .stroke(Color.black.opacity(0.25), lineWidth: hero ? 8 : 3)
                    .frame(width: size * 0.42)
                Text(initials)
                    .font(.system(size: size * (hero ? 0.18 : 0.22), weight: .black, design: .rounded))
                    .foregroundStyle(.white.opacity(0.88))
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Image(systemName: kind.icon)
                            .font(.system(size: max(9, size * 0.10), weight: .bold))
                            .foregroundStyle(.black)
                            .frame(width: max(20, size * 0.20), height: max(20, size * 0.20))
                            .background(AudiampTheme.accentSoft, in: Circle())
                    }
                }
                .padding(size * 0.08)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: hero ? 24 : 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: hero ? 24 : 12, style: .continuous)
                .stroke(Color.white.opacity(0.09), lineWidth: 1)
        }
        .shadow(color: .black.opacity(hero ? 0.42 : 0.2), radius: hero ? 28 : 8, y: hero ? 16 : 4)
        .accessibilityHidden(true)
    }
}

private struct PlayerUtilityButton: View {
    let icon: String
    let title: String
    let active: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 17, weight: .semibold))
                Text(title).font(.system(size: 9, weight: .medium)).lineLimit(1)
            }
            .foregroundStyle(active ? AudiampTheme.accent : AudiampTheme.secondaryText)
            .frame(minWidth: 54)
        }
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
        HStack {
            ForEach(AppSection.allCases, id: \.self) { item in
                Button { section = item } label: {
                    VStack(spacing: 4) {
                        Image(systemName: item.icon).font(.system(size: 19, weight: .semibold))
                        Text(item.rawValue).font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(section == item ? AudiampTheme.accent : AudiampTheme.secondaryText)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
            }
        }
        .padding(.top, 10)
        .padding(.bottom, 5)
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) { Rectangle().fill(AudiampTheme.separator).frame(height: 1) }
    }
}

private struct AudiampPillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(configuration.isPressed ? AudiampTheme.accent : .white)
            .padding(.horizontal, 11)
            .frame(height: 38)
            .background(AudiampTheme.surface, in: Capsule())
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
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

private func formatTime(_ seconds: Double) -> String {
    guard seconds.isFinite else { return "00:00" }
    let value = Int(max(0, seconds))
    if value >= 3600 {
        return String(format: "%d:%02d:%02d", value / 3600, (value / 60) % 60, value % 60)
    }
    return String(format: "%02d:%02d", value / 60, value % 60)
}

private func formatCompact(_ seconds: Double) -> String {
    guard seconds.isFinite else { return "0 min" }
    let value = Int(max(0, seconds))
    if value >= 3600 { return "\(value / 3600)h \((value / 60) % 60)min" }
    if value >= 60 { return "\(value / 60) min" }
    return "\(value)s"
}
