import AVFoundation
import Combine
import Foundation

enum MediaKind: String, Codable, CaseIterable, Hashable {
    case music
    case audiobook

    var title: String { self == .music ? "Música" : "Audiobook" }
    var icon: String { self == .music ? "music.note" : "book.closed.fill" }
}

struct MediaItem: Codable, Identifiable, Hashable {
    let id: String
    let filename: String
    var title: String
    var artist: String
    var album: String
    var kind: MediaKind
    var duration: Double
    let addedAt: Date
    var isFavorite: Bool
    var playCount: Int
    var lastPlayedAt: Date?
    var artworkFilename: String?
    var customArtworkFilename: String?
}

private struct LegacyAudiobook: Codable {
    let id: String
    let filename: String
    let title: String
    let addedAt: Date
}

@MainActor
final class MediaLibrary: ObservableObject {
    @Published private(set) var items: [MediaItem] = []
    @Published private(set) var lastOpenedID: String?

    private let catalogKey = "audiamp.library.v2"
    private let legacyCatalogKey = "audiamp.library.v1"
    private let lastKey = "audiamp.lastBook.v1"

    init() {
        loadCatalog()
        lastOpenedID = UserDefaults.standard.string(forKey: lastKey)
        removeMissingFiles()
        persist()
    }

    var musicCount: Int { items.filter { $0.kind == .music }.count }
    var audiobookCount: Int { items.filter { $0.kind == .audiobook }.count }
    var totalDuration: Double { items.reduce(0) { $0 + $1.duration } }

    private var folder: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Audiobooks", isDirectory: true)
    }

    private var artworkFolder: URL {
        folder.appendingPathComponent("Artwork", isDirectory: true)
    }

    func fileURL(for item: MediaItem) -> URL { folder.appendingPathComponent(item.filename) }

    func importFiles(_ urls: [URL]) throws -> [MediaItem] {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: artworkFolder, withIntermediateDirectories: true)
        var imported: [MediaItem] = []
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let ext = url.pathExtension.lowercased()
            guard ["mp3", "m4a", "m4b", "aac", "wav", "aiff", "caf"].contains(ext) else {
                throw NSError(
                    domain: "Audiamp",
                    code: 2,
                    userInfo: [NSLocalizedDescriptionKey: "O formato .\(ext) não é suportado."]
                )
            }
            let id = UUID().uuidString
            let filename = id + "." + ext
            let destination = folder.appendingPathComponent(filename)
            try FileManager.default.copyItem(at: url, to: destination)
            let metadata = readMetadata(from: destination)
            var artworkFilename: String?
            if let artwork = metadata.artwork {
                let name = id + ".artwork"
                try? artwork.write(to: artworkFolder.appendingPathComponent(name), options: .atomic)
                artworkFilename = name
            }
            let item = MediaItem(
                id: id,
                filename: filename,
                title: metadata.title ?? url.deletingPathExtension().lastPathComponent,
                artist: metadata.artist ?? "Artista desconhecido",
                album: metadata.album ?? "",
                kind: ext == "m4b" ? .audiobook : .music,
                duration: metadata.duration,
                addedAt: Date(),
                isFavorite: false,
                playCount: 0,
                lastPlayedAt: nil,
                artworkFilename: artworkFilename
            )
            items.insert(item, at: 0)
            imported.append(item)
            persist()
        }
        return imported
    }

    func open(_ item: MediaItem, with player: AudioPlayer, queue: [MediaItem]? = nil) {
        lastOpenedID = item.id
        UserDefaults.standard.set(item.id, forKey: lastKey)
        let queueItems = queue ?? items
        player.load(source(for: item), queue: queueItems.map { source(for: $0) })
    }

    func restore(with player: AudioPlayer) {
        guard let id = lastOpenedID, let item = items.first(where: { $0.id == id }) else { return }
        player.load(source(for: item), queue: items.map { source(for: $0) }, autoplay: false)
    }

    func source(for item: MediaItem) -> PlaybackSource {
        PlaybackSource(
            id: item.id,
            url: fileURL(for: item),
            title: item.title,
            artist: item.artist,
            album: item.album,
            kind: item.kind,
            artworkURL: artworkURL(for: item)
        )
    }

    func artworkURL(for item: MediaItem) -> URL? {
        if let name = item.customArtworkFilename {
            let custom = artworkFolder.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: custom.path) { return custom }
        }
        guard let filename = item.artworkFilename else { return nil }
        let url = artworkFolder.appendingPathComponent(filename)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func setCover(_ jpeg: Data?, for id: String, player: AudioPlayer) throws {
        guard let item = item(id: id) else { return }
        var filename: String?
        if let jpeg {
            try FileManager.default.createDirectory(at: artworkFolder, withIntermediateDirectories: true)
            let name = UUID().uuidString + ".jpg"
            try jpeg.write(to: artworkFolder.appendingPathComponent(name), options: .atomic)
            filename = name
        }
        update(id) { $0.customArtworkFilename = filename }
        if let updated = self.item(id: id) {
            player.updateArtwork(for: id, url: artworkURL(for: updated))
        }
        if let old = item.customArtworkFilename {
            try? FileManager.default.removeItem(at: artworkFolder.appendingPathComponent(old))
        }
    }

    func item(id: String?) -> MediaItem? {
        guard let id else { return nil }
        return items.first { $0.id == id }
    }

    func toggleFavorite(_ id: String) {
        update(id) { $0.isFavorite.toggle() }
    }

    func toggleKind(_ id: String) {
        update(id) { $0.kind = $0.kind == .music ? .audiobook : .music }
    }

    func markPlayed(_ id: String) {
        update(id) {
            $0.playCount += 1
            $0.lastPlayedAt = Date()
        }
    }

    func remove(_ item: MediaItem, player: AudioPlayer) {
        if player.currentItemID == item.id { player.unload() }
        try? FileManager.default.removeItem(at: fileURL(for: item))
        for name in [item.customArtworkFilename, item.artworkFilename].compactMap({ $0 }) {
            try? FileManager.default.removeItem(at: artworkFolder.appendingPathComponent(name))
        }
        items.removeAll { $0.id == item.id }
        if lastOpenedID == item.id {
            lastOpenedID = nil
            UserDefaults.standard.removeObject(forKey: lastKey)
        }
        persist()
    }

    private func update(_ id: String, mutate: (inout MediaItem) -> Void) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        mutate(&items[index])
        persist()
    }

    private func loadCatalog() {
        if let data = UserDefaults.standard.data(forKey: catalogKey),
           let decoded = try? JSONDecoder().decode([MediaItem].self, from: data) {
            items = decoded
            return
        }
        if let data = UserDefaults.standard.data(forKey: legacyCatalogKey),
           let legacy = try? JSONDecoder().decode([LegacyAudiobook].self, from: data) {
            items = legacy.map {
                MediaItem(
                    id: $0.id,
                    filename: $0.filename,
                    title: $0.title,
                    artist: "Autor desconhecido",
                    album: "",
                    kind: .audiobook,
                    duration: 0,
                    addedAt: $0.addedAt,
                    isFavorite: false,
                    playCount: 0,
                    lastPlayedAt: nil,
                    artworkFilename: nil
                )
            }
        }
    }

    private func removeMissingFiles() {
        items = items.filter { FileManager.default.fileExists(atPath: fileURL(for: $0).path) }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: catalogKey)
        }
    }

    private func readMetadata(from url: URL) -> (
        title: String?,
        artist: String?,
        album: String?,
        duration: Double,
        artwork: Data?
    ) {
        let asset = AVURLAsset(url: url)
        let metadata = asset.commonMetadata
        func value(_ identifier: AVMetadataIdentifier) -> String? {
            AVMetadataItem.metadataItems(from: metadata, filteredByIdentifier: identifier).first?.stringValue
        }
        let seconds = asset.duration.seconds
        let artworkItem = AVMetadataItem.metadataItems(
            from: metadata,
            filteredByIdentifier: .commonIdentifierArtwork
        ).first
        return (
            value(.commonIdentifierTitle),
            value(.commonIdentifierArtist),
            value(.commonIdentifierAlbumName),
            seconds.isFinite ? max(0, seconds) : 0,
            artworkItem?.dataValue
        )
    }
}
