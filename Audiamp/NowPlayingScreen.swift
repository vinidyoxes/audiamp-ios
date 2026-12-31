import SwiftUI

struct NowPlayingScreen: View {
    @ObservedObject var library: MediaLibrary
    @ObservedObject var audio: AudioPlayer
    let editCover: (MediaItem) -> Void
    @AppStorage("audiamp.skipInterval") private var skipInterval = 15
    @State private var showQueue = false
    @State private var showSleepTimer = false

    var body: some View {
        GeometryReader { proxy in
            if let id = audio.currentItemID {
                player(size: proxy.size)
                    .id(id)
            } else {
                VStack(spacing: 12) {
                    MediaArtwork(title: "Audiamp", kind: .music,
                                 size: min(220, proxy.size.width * 0.55, proxy.size.height * 0.38))
                    Text("Nada reproduzindo").font(.title2.bold())
                    Text("Escolha uma música ou um audiobook na biblioteca.")
                        .foregroundStyle(AudiampTheme.secondaryText)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(AudiampTheme.playerBackground.ignoresSafeArea())
        .sheet(isPresented: $showQueue) { queueSheet }
        .confirmationDialog("Pausar em", isPresented: $showSleepTimer, titleVisibility: .visible) {
            ForEach([15, 30, 45, 60, 90], id: \.self) { minutes in
                Button("\(minutes) minutos") { audio.startSleepTimer(minutes: minutes) }
            }
            if audio.sleepTimerEnd != nil {
                Button("Desativar timer", role: .destructive) { audio.cancelSleepTimer() }
            }
        }
    }

    @ViewBuilder
    private func player(size: CGSize) -> some View {
        if size.width > size.height && size.width >= 520 {
            HStack(spacing: 14) {
                VStack(spacing: 6) {
                    header
                    fittedArtwork
                }
                .frame(width: min(300, size.width * 0.38))
                controls(compact: true, landscape: true)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .dynamicTypeSize(...DynamicTypeSize.large)
        } else {
            let gap = min(19, max(6, (size.height - 540) / 10))
            VStack(spacing: gap) {
                header
                fittedArtwork
                controls(compact: size.height < 640, landscape: false)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, min(26, size.width / 15))
            .padding(.vertical, gap)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
    }

    // Only the artwork takes the remaining space after controls and text are measured.
    private var fittedArtwork: some View {
        GeometryReader { space in
            artwork(side: max(0, min(space.size.width, space.size.height)))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func artwork(side: CGFloat) -> some View {
        MediaArtwork(title: audio.title, kind: audio.kind, size: side, artworkURL: audio.artworkURL)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 35).onEnded { value in
                    let movement = value.translation
                    guard abs(movement.width) > 60, abs(movement.width) > abs(movement.height) else { return }
                    if movement.width < 0 { audio.next() } else { audio.previous() }
                }
            )
    }

    private var header: some View {
        HStack(spacing: 11) {
            WaveMark()
                .foregroundStyle(AudiampTheme.accent)
                .frame(width: 40, height: 40)
                .background(AudiampTheme.accentSurface, in: RoundedRectangle(cornerRadius: 13))
            VStack(alignment: .leading, spacing: 3) {
                Text("REPRODUZINDO AGORA")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1.4)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .foregroundStyle(AudiampTheme.accent)
                Text(audio.kind.title).font(.subheadline.bold())
            }
            Spacer(minLength: 0)
            Menu {
                if let item = library.item(id: audio.currentItemID) {
                    Button { editCover(item) } label: {
                        Label("Editar capa", systemImage: "photo")
                    }
                    Button { library.toggleFavorite(item.id) } label: {
                        Label(item.isFavorite ? "Remover dos favoritos" : "Favoritar",
                              systemImage: item.isFavorite ? "heart.fill" : "heart")
                    }
                }
                Button { audio.toggleShuffle() } label: {
                    Label(audio.isShuffling ? "Desativar aleatório" : "Ativar aleatório", systemImage: "shuffle")
                }
                Picker("Repetição", selection: $audio.repeatMode) {
                    ForEach(RepeatMode.allCases, id: \.self) { mode in
                        Text(mode.accessibilityLabel).tag(mode)
                    }
                }
                if audio.kind == .music {
                    Button { audio.toggleBookmark() } label: {
                        Label(audio.currentBookmark == nil ? "Marcar posição" : "Remover marcador",
                              systemImage: audio.currentBookmark == nil ? "bookmark" : "bookmark.slash")
                    }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .overlay { Circle().strokeBorder(AudiampTheme.separator) }
                    .contentShape(Circle())
            }
            .accessibilityLabel("Mais opções")
        }
    }

    private func controls(compact: Bool, landscape: Bool) -> some View {
        VStack(spacing: landscape ? 3 : (compact ? 8 : 14)) {
            VStack(alignment: .leading, spacing: landscape ? 0 : 4) {
                Text(audio.title)
                    .font(landscape ? .headline : .title.bold())
                    .tracking(-0.9)
                    .lineLimit(compact ? 1 : 2)
                    .minimumScaleFactor(0.85)
                Text(artist)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AudiampTheme.secondaryText)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            PlaybackTimeline(audio: audio, skipInterval: skipInterval, compact: landscape)
            transport(compact: compact)
            utilities
        }
        .buttonStyle(.plain)
    }

    private var artist: String {
        if audio.kind == .audiobook && (audio.artist.isEmpty || audio.artist == "Artista desconhecido") {
            return "Autor desconhecido"
        }
        return audio.artist.isEmpty ? "Artista desconhecido" : audio.artist
    }

    private func transport(compact: Bool) -> some View {
        let diameter: CGFloat = compact ? 64 : 76
        return HStack(spacing: 0) {
            Button { audio.previous() } label: {
                Image(systemName: "backward.end.fill").frame(width: 44, height: 44)
            }
            .accessibilityLabel("Faixa anterior")
            Spacer(minLength: 0)
            if audio.kind == .audiobook {
                skipButton(backward: true, size: compact ? 46 : 52)
            } else {
                Button { audio.toggleShuffle() } label: {
                    Image(systemName: "shuffle")
                        .foregroundStyle(audio.isShuffling ? AudiampTheme.accent : .white)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Aleatório")
                .accessibilityValue(audio.isShuffling ? "Ativado" : "Desativado")
            }
            Spacer(minLength: 0)
            Button { audio.toggle() } label: {
                Image(systemName: audio.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: diameter * 0.33, weight: .bold))
                    .offset(x: audio.isPlaying ? 0 : 1.5)
                    .foregroundStyle(Color(red: 0.19, green: 0.07, blue: 0.03))
                    .frame(width: diameter, height: diameter)
                    .background(AudiampTheme.accent, in: Circle())
            }
            .accessibilityLabel(audio.isPlaying ? "Pausar" : "Reproduzir")
            Spacer(minLength: 0)
            if audio.kind == .audiobook {
                skipButton(backward: false, size: compact ? 46 : 52)
            } else {
                Button { audio.cycleRepeatMode() } label: {
                    Image(systemName: audio.repeatMode.icon)
                        .foregroundStyle(audio.repeatMode == .off ? Color.white : AudiampTheme.accent)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel(audio.repeatMode.accessibilityLabel)
            }
            Spacer(minLength: 0)
            Button { audio.next() } label: {
                Image(systemName: "forward.end.fill").frame(width: 44, height: 44)
            }
            .accessibilityLabel("Próxima faixa")
        }
        .font(.system(size: 17, weight: .medium))
    }

    private func skipButton(backward: Bool, size: CGFloat) -> some View {
        Button { audio.skip(Double(skipInterval) * (backward ? -1 : 1)) } label: {
            ZStack {
                Image(systemName: backward ? "gobackward" : "goforward")
                    .font(.system(size: size * 0.48, weight: .medium))
                Text("\(skipInterval)")
                    .font(.system(size: size * 0.19, weight: .bold))
                    .offset(y: 1.5)
            }
            .frame(width: size, height: size)
            .background(AudiampTheme.surface, in: Circle())
            .overlay { Circle().strokeBorder(AudiampTheme.separator) }
        }
        .accessibilityLabel(backward ? "Voltar \(skipInterval) segundos" : "Avançar \(skipInterval) segundos")
    }

    private var utilities: some View {
        HStack(spacing: 0) {
            Menu {
                ForEach([0.75, 1, 1.25, 1.5, 1.75, 2, 2.5] as [Float], id: \.self) { value in
                    Button { audio.setSpeed(value) } label: {
                        if audio.speed == value {
                            Label(speedLabel(value), systemImage: "checkmark")
                        } else {
                            Text(speedLabel(value))
                        }
                    }
                }
            } label: {
                VStack(spacing: 4) {
                    Text(speedLabel(audio.speed))
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(AudiampTheme.accent)
                        .frame(width: 50, height: 25)
                        .background(AudiampTheme.accentSurface, in: RoundedRectangle(cornerRadius: 8))
                    caption("Velocidade")
                }
                .frame(maxWidth: .infinity, minHeight: 48)
                .contentShape(Rectangle())
            }
            .accessibilityLabel("Velocidade")
            .accessibilityValue(speedLabel(audio.speed))

            let timerActive = audio.sleepTimerEnd != nil
            Button { showSleepTimer = true } label: {
                actionLabel(timerActive ? formatTime(audio.sleepTimerRemaining) : "Timer",
                            icon: timerActive ? "moon.fill" : "moon", active: timerActive)
            }
            .accessibilityLabel("Timer")
            .accessibilityValue(timerActive ? formatTime(audio.sleepTimerRemaining) : "Desativado")

            if audio.kind == .audiobook {
                let marked = audio.currentBookmark != nil
                Button { audio.toggleBookmark() } label: {
                    actionLabel(marked ? "Marcado" : "Marcar",
                                icon: marked ? "bookmark.fill" : "bookmark", active: marked)
                }
                .accessibilityLabel(marked ? "Remover marcador" : "Marcar posição")
                .accessibilityHint(marked ? "Remove o marcador atual." : "Consulte os marcadores na fila.")
            } else if let item = library.item(id: audio.currentItemID) {
                Button { library.toggleFavorite(item.id) } label: {
                    actionLabel("Favorito", icon: item.isFavorite ? "heart.fill" : "heart", active: item.isFavorite)
                }
                .accessibilityValue(item.isFavorite ? "Sim" : "Não")
            }

            Button { showQueue = true } label: {
                actionLabel("Fila", icon: "text.alignleft")
            }
            .accessibilityLabel("Fila e marcadores")
        }
    }

    private func speedLabel(_ speed: Float) -> String {
        String(format: "%.3gx", Double(speed))
    }

    private func actionLabel(_ title: String, icon: String, active: Bool = false) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(active ? AudiampTheme.accent : .white)
                .frame(height: 25)
            caption(title)
        }
        .frame(maxWidth: .infinity, minHeight: 48)
        .contentShape(Rectangle())
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.medium))
            .foregroundStyle(AudiampTheme.secondaryText)
            .lineLimit(1)
            .minimumScaleFactor(0.72)
    }

    private var queueSheet: some View {
        NavigationStack {
            List {
                Section("Fila") {
                    ForEach(audio.queue) { source in
                        Button { audio.playQueueItem(id: source.id); showQueue = false } label: {
                            HStack(spacing: 12) {
                                Image(systemName: source.id == audio.currentItemID ? "waveform" : source.kind.icon)
                                    .foregroundStyle(source.id == audio.currentItemID ? AudiampTheme.accent : AudiampTheme.secondaryText)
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
                    Section("Marcadores") {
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
                                .accessibilityLabel("Excluir marcador")
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(AudiampTheme.background)
            .navigationTitle("Fila de reprodução")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fechar") { showQueue = false }
                }
            }
        }
        .tint(AudiampTheme.accent)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
