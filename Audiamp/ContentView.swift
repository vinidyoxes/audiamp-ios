import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct Audiobook: Codable, Identifiable {
    let id: String
    let filename: String
    let title: String
    let addedAt: Date
}

@MainActor
final class AudiobookLibrary: ObservableObject {
    @Published private(set) var books: [Audiobook] = []
    @Published private(set) var lastOpenedID: String?
    private let catalogKey = "audiamp.library.v1"
    private let lastKey = "audiamp.lastBook.v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: catalogKey),
           let decoded = try? JSONDecoder().decode([Audiobook].self, from: data) {
            books = decoded.filter { FileManager.default.fileExists(atPath: fileURL(for: $0).path) }
        }
        lastOpenedID = UserDefaults.standard.string(forKey: lastKey)
        persist()
    }

    private var folder: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Audiobooks", isDirectory: true)
    }

    func fileURL(for book: Audiobook) -> URL { folder.appendingPathComponent(book.filename) }

    func importFile(_ url: URL) throws -> Audiobook {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let id = UUID().uuidString
        let ext = url.pathExtension.lowercased()
        guard ["mp3", "m4a", "m4b", "aac", "wav"].contains(ext) else {
            throw NSError(domain: "Audiamp", code: 2, userInfo: [NSLocalizedDescriptionKey: "Formato de áudio não suportado."])
        }
        let filename = id + "." + ext
        try FileManager.default.copyItem(at: url, to: folder.appendingPathComponent(filename))
        let book = Audiobook(id: id, filename: filename,
                             title: url.deletingPathExtension().lastPathComponent, addedAt: Date())
        books.insert(book, at: 0)
        persist()
        return book
    }

    func open(_ book: Audiobook, with player: AudioPlayer) {
        lastOpenedID = book.id
        UserDefaults.standard.set(book.id, forKey: lastKey)
        player.load(fileURL(for: book), bookID: book.id, displayTitle: book.title)
    }

    func restore(with player: AudioPlayer) {
        guard let id = lastOpenedID, let book = books.first(where: { $0.id == id }) else { return }
        player.load(fileURL(for: book), bookID: book.id, displayTitle: book.title, autoplay: false)
    }

    func remove(_ book: Audiobook, player: AudioPlayer) {
        if player.currentBookID == book.id { player.unload() }
        try? FileManager.default.removeItem(at: fileURL(for: book))
        books.removeAll { $0.id == book.id }
        if lastOpenedID == book.id {
            lastOpenedID = nil
            UserDefaults.standard.removeObject(forKey: lastKey)
        }
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(books) {
            UserDefaults.standard.set(data, forKey: catalogKey)
        }
    }
}

struct ContentView: View {
    @EnvironmentObject private var audio: AudioPlayer
    @StateObject private var library = AudiobookLibrary()
    @State private var importing = false
    @State private var importError: String?
    @State private var selectedTab = 0
    @AppStorage("audiamp.skipInterval") private var skipInterval = 15

    var body: some View {
        TabView(selection: $selectedTab) {
            libraryScreen
                .tabItem { Label("Biblioteca", systemImage: "books.vertical.fill") }
                .tag(0)
            playerScreen
                .tabItem { Label("Reprodutor", systemImage: "play.circle.fill") }
                .tag(1)
            settingsScreen
                .tabItem { Label("Ajustes", systemImage: "gearshape.fill") }
                .tag(2)
        }
        .tint(.mint)
        .onAppear {
            if audio.currentBookID == nil { library.restore(with: audio) }
        }
        .sheet(isPresented: $importing) {
            AudioDocumentPicker { result in
                importing = false
                switch result {
                case .success(let url):
                    do {
                        let book = try library.importFile(url)
                        library.open(book, with: audio)
                        selectedTab = 1
                    } catch {
                        importError = "Não foi possível importar o áudio: \(error.localizedDescription)"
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

    private var libraryScreen: some View {
        NavigationStack {
            Group {
                if library.books.isEmpty {
                    VStack(spacing: 14) {
                        Image(systemName: "books.vertical")
                            .font(.system(size: 48))
                            .foregroundStyle(.secondary)
                        Text("Sua biblioteca está vazia")
                            .font(.title3.bold())
                        Text("Importe um audiobook uma vez para encontrá-lo aqui sempre que voltar.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        Button("Importar audiobook") { importing = true }
                            .buttonStyle(.borderedProminent)
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(library.books) { book in
                            Button {
                                library.open(book, with: audio)
                                selectedTab = 1
                            } label: {
                                HStack(spacing: 14) {
                                    Image(systemName: "book.closed.fill")
                                        .font(.title2).foregroundStyle(.mint)
                                        .frame(width: 44, height: 52)
                                        .background(.mint.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(book.title).font(.headline).foregroundStyle(.primary).lineLimit(2)
                                        if audio.currentBookID == book.id {
                                            Text("Ouvindo agora").font(.caption).foregroundStyle(.mint)
                                        } else {
                                            Text("Toque para ouvir").font(.caption).foregroundStyle(.secondary)
                                        }
                                    }
                                    Spacer()
                                    Image(systemName: "play.circle").foregroundStyle(.secondary)
                                }.padding(.vertical, 5)
                            }
                            .swipeActions {
                                Button("Remover", role: .destructive) { library.remove(book, player: audio) }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Biblioteca")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { importing = true } label: { Label("Importar", systemImage: "plus") }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if audio.currentBookID != nil {
                    Button { selectedTab = 1 } label: {
                        HStack {
                            Image(systemName: "waveform").foregroundStyle(.mint)
                            Text(audio.title).lineLimit(1)
                            Spacer()
                            Image(systemName: "chevron.up")
                        }
                        .font(.subheadline.weight(.medium))
                        .padding()
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
                        .padding(.horizontal)
                    }
                }
            }
        }
    }

    // Compact, height-aware player inspired by Poweramp's dense transport layout.
    private var playerScreen: some View {
        GeometryReader { geometry in
            let compact = geometry.size.height < 720
            let tight = geometry.size.height < 580
            let coverSide = min(geometry.size.width - 92, max(90, geometry.size.height * (tight ? 0.19 : compact ? 0.24 : 0.30)))
            VStack(spacing: tight ? 6 : compact ? 10 : 16) {
                HStack {
                    Button { selectedTab = 0 } label: {
                        Label("Biblioteca", systemImage: "chevron.down")
                            .font(.subheadline.weight(.medium))
                    }
                    Spacer()
                    Text("REPRODUZINDO")
                        .font(.caption2.weight(.semibold))
                        .tracking(2)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button { importing = true } label: {
                        Image(systemName: "plus")
                            .font(.headline)
                    }
                    .accessibilityLabel("Importar audiobook")
                }
                .buttonStyle(.plain)

                Spacer(minLength: 0)

                Image(systemName: "waveform")
                    .font(.system(size: coverSide * 0.34, weight: .ultraLight))
                    .foregroundStyle(.mint)
                    .frame(width: coverSide, height: coverSide)
                    .background(
                        LinearGradient(
                            colors: [.mint.opacity(0.22), .teal.opacity(0.07)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        in: RoundedRectangle(cornerRadius: 16)
                    )
                    .accessibilityHidden(true)

                VStack(spacing: 4) {
                    Text(audio.title)
                        .font(.system(size: tight ? 16 : compact ? 18 : 21, weight: .semibold))
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                    Text("AUDIOBOOK")
                        .font(.caption2.weight(.medium))
                        .tracking(1.5)
                        .foregroundStyle(.secondary)
                }

                VStack(spacing: 3) {
                    Slider(
                        value: Binding(
                            get: { min(audio.currentTime, max(1, audio.duration)) },
                            set: { audio.seek($0) }
                        ),
                        in: 0...max(1, audio.duration)
                    )
                    .tint(.mint)
                    .disabled(audio.currentBookID == nil)
                    HStack {
                        Text(format(audio.currentTime))
                        Spacer()
                        Text("-" + format(max(0, audio.duration - audio.currentTime)))
                    }
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                }

                HStack(spacing: 0) {
                    Spacer()
                    Button { audio.skip(-Double(skipInterval)) } label: {
                        skipButton(backward: true)
                    }
                    Spacer()
                    Button { audio.toggle() } label: {
                        Image(systemName: audio.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: tight ? 48 : compact ? 58 : 66))
                            .foregroundStyle(.mint)
                    }
                    .accessibilityLabel(audio.isPlaying ? "Pausar" : "Reproduzir")
                    Spacer()
                    Button { audio.skip(Double(skipInterval)) } label: {
                        skipButton(backward: false)
                    }
                    Spacer()
                }
                .buttonStyle(.plain)
                .disabled(audio.currentBookID == nil)

                HStack {
                    Spacer()
                    Menu {
                        ForEach([0.75, 1.0, 1.25, 1.5, 1.75, 2.0], id: \.self) { value in
                            Button {
                                audio.setSpeed(Float(value))
                            } label: {
                                if audio.speed == Float(value) {
                                    Label(String(format: "%.2gx", value), systemImage: "checkmark")
                                } else {
                                    Text(String(format: "%.2gx", value))
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "speedometer")
                                .font(.subheadline)
                            Text(String(format: "%.2gx", Double(audio.speed)))
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(.mint)
                        .padding(.horizontal, 12)
                        .frame(height: 34)
                        .background(Color.secondary.opacity(0.08), in: Capsule())
                    }
                    .accessibilityLabel("Velocidade de reprodução")
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 22)
            .padding(.top, tight ? 4 : compact ? 8 : 16)
            .padding(.bottom, tight ? 2 : 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func skipButton(backward: Bool) -> some View {
        VStack(spacing: 2) {
            Image(systemName: backward ? "gobackward" : "goforward")
                .font(.system(size: 27))
            Text("\(skipInterval)s")
                .font(.caption2.weight(.semibold))
        }
        .foregroundStyle(.primary)
        .frame(width: 62, height: 55)
        .accessibilityLabel(backward ? "Voltar \(skipInterval) segundos" : "Avançar \(skipInterval) segundos")
    }

    private var settingsScreen: some View {
        NavigationStack {
            Form {
                Section("Reprodução") {
                    Picker("Avançar e retroceder", selection: $skipInterval) {
                        ForEach([10, 15, 30, 60], id: \.self) { value in
                            Text("\(value) segundos").tag(value)
                        }
                    }
                }
                Section {
                    Text("Seus audiobooks ficam armazenados no iPhone. O progresso de cada livro é salvo automaticamente.")
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Ajustes")
        }
    }

    private func format(_ seconds: Double) -> String {
        guard seconds.isFinite else { return "00:00" }
        let s = Int(max(0, seconds))
        return String(format: "%02d:%02d:%02d", s / 3600, (s / 60) % 60, s % 60)
    }
}

private struct AudioDocumentPicker: UIViewControllerRepresentable {
    let completion: (Result<URL, Error>) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(completion: completion) }
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(
            forOpeningContentTypes: [.audio, .mp3, .mpeg4Audio], asCopy: true
        )
        picker.allowsMultipleSelection = false
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}
    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let completion: (Result<URL, Error>) -> Void
        init(completion: @escaping (Result<URL, Error>) -> Void) { self.completion = completion }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let url = urls.first else {
                completion(.failure(NSError(domain: "Audiamp", code: 1,
                    userInfo: [NSLocalizedDescriptionKey: "Nenhum arquivo selecionado."])))
                return
            }
            completion(.success(url))
        }
    }
}
