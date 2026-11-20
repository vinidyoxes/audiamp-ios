import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct ContentView: View {
    @EnvironmentObject private var audio: AudioPlayer
    @State private var importing = false
    @State private var importError: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Image(systemName: "headphones.circle.fill")
                    .font(.system(size: 90))
                    .foregroundStyle(.mint)
                Text(audio.title).font(.title2.bold()).lineLimit(2)
                VStack(spacing: 8) {
                    Slider(value: Binding(
                        get: { min(audio.currentTime, max(1, audio.duration)) },
                        set: { audio.seek($0) }
                    ), in: 0...max(1, audio.duration))
                    HStack {
                        Text(format(audio.currentTime))
                        Spacer()
                        Text(format(audio.duration))
                    }.font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
                HStack(spacing: 40) {
                    Button { audio.skip(-10) } label: { Image(systemName: "gobackward.10") }
                    Button { audio.toggle() } label: {
                        Image(systemName: audio.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 62))
                    }
                    Button { audio.skip(30) } label: { Image(systemName: "goforward.30") }
                }.font(.title).foregroundStyle(.mint)
                HStack {
                    Text("Velocidade")
                    Spacer()
                    Picker("Velocidade", selection: Binding(
                        get: { audio.speed },
                        set: { audio.setSpeed($0) }
                    )) {
                        ForEach([0.75, 1.0, 1.25, 1.5, 1.75, 2.0], id: \.self) { value in
                            Text(String(format: "%.2gx", value)).tag(Float(value))
                        }
                    }.pickerStyle(.menu)
                }
                Button("Importar audiobook") { importing = true }
                    .buttonStyle(.borderedProminent)
                Spacer()
                Text("Primeiro MVP: arquivos locais. Google Drive virá depois.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .padding(24)
            .navigationTitle("Audiamp")
            .sheet(isPresented: $importing) {
                AudioDocumentPicker { result in
                    importing = false
                    switch result {
                    case .success(let url):
                        importAudio(url)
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

    private func importAudio(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("Audiobooks", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let destination = folder.appendingPathComponent(UUID().uuidString + "-" + url.lastPathComponent)
            try FileManager.default.copyItem(at: url, to: destination)
            audio.load(destination)
        } catch {
            importError = "Não foi possível importar o áudio: \(error.localizedDescription)"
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
            forOpeningContentTypes: [.audio, .mp3, .mpeg4Audio],
            asCopy: true
        )
        picker.allowsMultipleSelection = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let completion: (Result<URL, Error>) -> Void

        init(completion: @escaping (Result<URL, Error>) -> Void) {
            self.completion = completion
        }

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
