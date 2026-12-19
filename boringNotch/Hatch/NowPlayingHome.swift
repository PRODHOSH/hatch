//
//  NowPlayingHome.swift
//  Hatch
//
//  The Home tab. One source playing: a full player laid out like the
//  iPhone's expanded Dynamic Island: art and title on top, a scrubbable
//  bar with times, controls centred. Spotify and YouTube in Chrome both
//  going: two compact rows, each with its own play/pause. A source that's
//  been paused for two minutes drops out, leaving the other one alone.
//
//  Spotify is read directly (it announces every change, so nothing polls);
//  everything else comes from the system's Now Playing.
//

import AppKit
import Combine
import SwiftUI

// MARK: - Sources

struct PlayerSnapshot: Equatable {
    var id: String              // bundle id
    var title: String
    var artist: String
    var art: NSImage?
    var isPlaying: Bool
    var elapsed: Double
    var duration: Double
    var stamp: Date             // when `elapsed` was true
    var shuffled = false

    func position(at date: Date) -> Double {
        guard duration > 0 else { return 0 }
        let p = isPlaying ? elapsed + date.timeIntervalSince(stamp) : elapsed
        return min(max(0, p), duration)
    }

    static func == (a: PlayerSnapshot, b: PlayerSnapshot) -> Bool {
        a.id == b.id && a.title == b.title && a.artist == b.artist && a.isPlaying == b.isPlaying
            && Int(a.elapsed) == Int(b.elapsed) && a.duration == b.duration && (a.art === b.art)
            && a.shuffled == b.shuffled
    }
}

@MainActor
final class HatchPlayers: ObservableObject {
    static let shared = HatchPlayers()
    static let spotifyID = "com.spotify.client"
    private static let idleGrace: TimeInterval = 120

    @Published private(set) var spotify: PlayerSnapshot?
    @Published private(set) var system: PlayerSnapshot?

    private let music = MusicManager.shared
    private var spotifyController: SpotifyController?
    private var spotifyLastPlaying = Date.distantPast
    private var systemLastPlaying = Date.distantPast
    private var bag = Set<AnyCancellable>()
    private var started = false
    private var expiry: Task<Void, Never>?

    /// Re-check once a paused source's grace runs out, so it drops off Home.
    private func scheduleExpiry() {
        expiry?.cancel()
        expiry = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(Self.idleGrace + 1))
            guard !Task.isCancelled else { return }
            self?.objectWillChange.send()
        }
    }

    func start() {
        guard !started else { return }
        started = true

        // System Now Playing, through Boring Notch's MusicManager.
        music.objectWillChange
            .debounce(for: .milliseconds(120), scheduler: RunLoop.main)
            .sink { [weak self] in self?.readSystem() }
            .store(in: &bag)
        readSystem()

        // Spotify directly, only while it's running.
        attachSpotifyIfRunning()
        let ws = NSWorkspace.shared.notificationCenter
        ws.publisher(for: NSWorkspace.didLaunchApplicationNotification)
            .merge(with: ws.publisher(for: NSWorkspace.didTerminateApplicationNotification))
            .compactMap { ($0.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier }
            .filter { $0 == HatchPlayers.spotifyID }
            .sink { [weak self] _ in self?.attachSpotifyIfRunning() }
            .store(in: &bag)
    }

    private func readSystem() {
        guard let id = music.bundleIdentifier, !music.songTitle.isEmpty, !music.isPlayerIdle || music.isPlaying else {
            if system != nil { system = nil }
            return
        }
        if music.isPlaying { systemLastPlaying = Date() }
        let snap = PlayerSnapshot(id: id, title: music.songTitle, artist: music.artistName, art: music.albumArt,
                                  isPlaying: music.isPlaying, elapsed: music.elapsedTime,
                                  duration: music.songDuration, stamp: music.timestampDate,
                                  shuffled: music.isShuffled)
        if snap != system { system = snap }
        if !snap.isPlaying { scheduleExpiry() }
    }

    private func attachSpotifyIfRunning() {
        let running = NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == Self.spotifyID }
        if running, spotifyController == nil {
            let controller = SpotifyController()
            spotifyController = controller
            controller.playbackStatePublisher
                .receive(on: RunLoop.main)
                .sink { [weak self] state in self?.readSpotify(state) }
                .store(in: &bag)
        } else if !running {
            spotifyController = nil
            spotify = nil
        }
    }

    private func readSpotify(_ s: PlaybackState) {
        guard !s.title.isEmpty, s.title != "Unknown" else { spotify = nil; return }
        if s.isPlaying { spotifyLastPlaying = Date() }
        let art = s.artwork.flatMap(NSImage.init(data:)) ?? spotify?.art
        let snap = PlayerSnapshot(id: Self.spotifyID, title: s.title, artist: s.artist, art: art,
                                  isPlaying: s.isPlaying, elapsed: s.currentTime,
                                  duration: s.duration, stamp: s.lastUpdated,
                                  shuffled: s.isShuffled)
        if snap != spotify { spotify = snap }
        if !snap.isPlaying { scheduleExpiry() }
    }

    /// What Home shows, most relevant first. Two entries means two players.
    var visible: [PlayerSnapshot] {
        let now = Date()
        func alive(_ p: PlayerSnapshot, last: Date) -> Bool { p.isPlaying || now.timeIntervalSince(last) < Self.idleGrace }

        // System already is Spotify: just one player.
        if let system, system.id == Self.spotifyID { return [spotify ?? system] }

        var list: [PlayerSnapshot] = []
        if let spotify, alive(spotify, last: spotifyLastPlaying) { list.append(spotify) }
        if let system, alive(system, last: systemLastPlaying) { list.append(system) }
        if list.isEmpty { list = [spotify ?? system].compactMap { $0 } }
        // Playing first.
        return list.sorted { $0.isPlaying && !$1.isPlaying }
    }

    // MARK: Controls, routed to the right app

    func toggle(_ p: PlayerSnapshot) { route(p) { await $0.togglePlay() } system: { $0.togglePlay() } }
    func next(_ p: PlayerSnapshot) { route(p) { await $0.nextTrack() } system: { $0.nextTrack() } }
    func previous(_ p: PlayerSnapshot) { route(p) { await $0.previousTrack() } system: { $0.previousTrack() } }
    func shuffle(_ p: PlayerSnapshot) { route(p) { await $0.toggleShuffle() } system: { $0.toggleShuffle() } }
    func seek(_ p: PlayerSnapshot, to t: Double) { route(p) { await $0.seek(to: t) } system: { $0.seek(to: t) } }

    private func route(_ p: PlayerSnapshot,
                       spotify: @escaping (SpotifyController) async -> Void,
                       system: (MusicManager) -> Void) {
        if p.id == Self.spotifyID, let c = spotifyController {
            Task { await spotify(c) }
        } else {
            system(music)
        }
    }
}

// MARK: - Home

struct HatchHomeView: View {
    @ObservedObject private var players = HatchPlayers.shared
    let albumArtNamespace: Namespace.ID

    var body: some View {
        let list = players.visible
        ZStack {
            if list.count >= 2 {
                VStack(spacing: 8) {
                    ForEach(list.prefix(2), id: \.id) { p in
                        CompactPlayerRow(player: p)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                }
                .transition(.opacity)
            } else if let p = list.first {
                FullPlayer(player: p, albumArtNamespace: albumArtNamespace)
                    .transition(.opacity)
            } else {
                NothingPlaying()
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 6)
        .padding(.top, 2)
        .padding(.bottom, 8)
        .animation(StatusStyle.spring, value: list.map(\.id))
        .onAppear { players.start() }
    }
}

/// One source: big artwork on the left, everything else beside it, the
/// whole block centred in the notch.
private struct FullPlayer: View {
    let player: PlayerSnapshot
    let albumArtNamespace: Namespace.ID
    @ObservedObject private var players = HatchPlayers.shared

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            Artwork(image: player.art, appID: player.id, size: 112, radius: 20)
                .matchedGeometryEffect(id: "albumArt", in: albumArtNamespace)
                .scaleEffect(player.isPlaying ? 1 : 0.94)
                .shadow(color: .black.opacity(0.5), radius: 10, y: 4)
                .animation(.spring(response: 0.45, dampingFraction: 0.75), value: player.isPlaying)

            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(player.title)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(player.artist)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(StatusStyle.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    Equalizer(playing: player.isPlaying)
                }

                Scrubber(player: player)

                HStack(spacing: 0) {
                    TransportButton(symbol: "shuffle", size: 13, tint: player.shuffled ? .green : StatusStyle.secondary) { players.shuffle(player) }
                    Spacer(minLength: 0)
                    TransportButton(symbol: "backward.fill", size: 16) { players.previous(player) }
                    Spacer(minLength: 0)
                    TransportButton(symbol: player.isPlaying ? "pause.fill" : "play.fill", size: 24) { players.toggle(player) }
                    Spacer(minLength: 0)
                    TransportButton(symbol: "forward.fill", size: 16) { players.next(player) }
                    Spacer(minLength: 0)
                    AudioOutputButton(size: 14)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }
}

/// Two sources at once: each gets a row with its own controls.
private struct CompactPlayerRow: View {
    let player: PlayerSnapshot
    @ObservedObject private var players = HatchPlayers.shared

    var body: some View {
        HStack(spacing: 10) {
            Artwork(image: player.art, appID: player.id, size: 42, radius: 10)
            VStack(alignment: .leading, spacing: 4) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(player.title)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(player.isPlaying ? 1 : 0.6))
                        .lineLimit(1)
                    Text(player.artist)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(StatusStyle.secondary)
                        .lineLimit(1)
                }
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    ProgressLine(fraction: player.duration > 0 ? player.position(at: ctx.date) / player.duration : 0, height: 3)
                }
                .frame(height: 3)
            }
            Spacer(minLength: 6)
            HStack(spacing: 14) {
                TransportButton(symbol: "backward.fill", size: 12) { players.previous(player) }
                Button { players.toggle(player) } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.black)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(.white))
                        .contentShape(Circle())
                }
                .buttonStyle(PressableStyle())
                TransportButton(symbol: "forward.fill", size: 12) { players.next(player) }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(player.isPlaying ? 0.08 : 0.05)))
    }
}

/// Nothing playing: one tap starts Spotify or Apple Music.
private struct NothingPlaying: View {
    private struct Source: Identifiable {
        let id: String      // bundle id
        let name: String
        let script: String  // AppleScript app name
    }

    private static let sources = [
        Source(id: "com.spotify.client", name: "Spotify", script: "Spotify"),
        Source(id: "com.apple.Music", name: "Apple Music", script: "Music"),
    ]

    private var installed: [Source] {
        Self.sources.filter { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0.id) != nil }
    }

    var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 3) {
                Text("Nothing playing")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                Text("Pick up where you left off")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(StatusStyle.secondary)
            }
            HStack(spacing: 10) {
                ForEach(installed) { source in
                    PlaySourceButton(name: source.name, bundleID: source.id) {
                        Self.play(source)
                    }
                }
            }
        }
    }

    /// Opens the app (AppleScript launches it if needed) and starts playback.
    private static func play(_ source: Source) {
        DispatchQueue.global(qos: .userInitiated).async {
            var error: NSDictionary?
            NSAppleScript(source: "tell application \"\(source.script)\" to play")?.executeAndReturnError(&error)
            if error != nil, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: source.id) {
                DispatchQueue.main.async { NSWorkspace.shared.openApplication(at: url, configuration: .init()) }
            }
        }
    }
}

private struct PlaySourceButton: View {
    let name: String
    let bundleID: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 26, height: 26)
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text("Play")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(StatusStyle.secondary)
                    Text(name)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.white)
                }
                Image(systemName: "play.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white.opacity(0.8))
                    .padding(.leading, 4)
            }
            .padding(.leading, 8)
            .padding(.trailing, 12)
            .padding(.vertical, 7)
            .background(Capsule().fill(Color.white.opacity(hovering ? 0.14 : 0.08)))
            .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .onHover { h in withAnimation(.smooth(duration: 0.15)) { hovering = h } }
        .accessibilityLabel("Play \(name)")
    }
}

// MARK: - Pieces

private struct Artwork: View {
    let image: NSImage?
    let appID: String
    let size: CGFloat
    let radius: CGFloat

    /// App icons are looked up once, not on every redraw.
    @MainActor private static var icons: [String: NSImage] = [:]
    @MainActor private static func icon(_ id: String) -> NSImage? {
        if let cached = icons[id] { return cached }
        guard let image = AppIconAsNSImage(for: id) else { return nil }
        icons[id] = image
        return image
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Group {
                if let image {
                    Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fill)
                } else {
                    LinearGradient(colors: [Color(white: 0.22), Color(white: 0.12)], startPoint: .top, endPoint: .bottom)
                        .overlay(Image(systemName: "music.note").foregroundStyle(StatusStyle.secondary))
                }
            }
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))

            if let icon = Self.icon(appID) {
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: max(18, size * 0.26), height: max(18, size * 0.26))
                    .shadow(color: .black.opacity(0.45), radius: 3, y: 1)
                    .offset(x: size * 0.06, y: size * 0.06)
            }
        }
        .frame(width: size, height: size)
    }
}

/// A bar you can drag to seek, elapsed and remaining underneath.
private struct Scrubber: View {
    let player: PlayerSnapshot
    @ObservedObject private var players = HatchPlayers.shared
    @State private var dragFraction: Double?
    @State private var hovering = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let pos = dragFraction.map { $0 * player.duration } ?? player.position(at: ctx.date)
            let fraction = player.duration > 0 ? pos / player.duration : 0
            VStack(spacing: 4) {
                GeometryReader { geo in
                    ProgressLine(fraction: fraction, height: hovering || dragFraction != nil ? 7 : 5)
                        .frame(maxHeight: .infinity)
                        .contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 0)
                            .onChanged { v in dragFraction = min(max(0, v.location.x / geo.size.width), 1) }
                            .onEnded { _ in
                                if let f = dragFraction { players.seek(player, to: f * player.duration) }
                                dragFraction = nil
                            })
                }
                .frame(height: 9)
                .onHover { h in withAnimation(.smooth(duration: 0.2)) { hovering = h } }
                HStack {
                    Text(Self.time(pos))
                    Spacer()
                    Text("-" + Self.time(max(0, player.duration - pos)))
                }
                .font(.system(size: 10, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(StatusStyle.secondary)
            }
        }
    }

    static func time(_ s: Double) -> String {
        let t = Int(s.rounded(.down))
        return t >= 3600 ? String(format: "%d:%02d:%02d", t / 3600, (t % 3600) / 60, t % 60)
                         : String(format: "%d:%02d", t / 60, t % 60)
    }
}

private struct ProgressLine: View {
    let fraction: Double
    let height: CGFloat

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.18))
                Capsule().fill(.white)
                    .frame(width: max(height, geo.size.width * min(max(fraction, 0), 1)))
            }
        }
        .frame(height: height)
        .animation(.linear(duration: 0.25), value: fraction)
    }
}

private struct TransportButton: View {
    let symbol: String
    let size: CGFloat
    var tint: Color = .white
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(tint)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: size * 1.8, height: size * 1.6)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
    }
}

/// Shrinks a touch while pressed, like a button on iPhone.
private struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.86 : 1)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// A waveform that ripples while playing. The symbol effect runs in the
/// render server, so SwiftUI doesn't redraw anything per frame.
private struct Equalizer: View {
    let playing: Bool

    var body: some View {
        Image(systemName: "waveform")
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(.white.opacity(playing ? 0.9 : 0.35))
            .symbolEffect(.variableColor.iterative.dimInactiveLayers, options: .repeating, isActive: playing)
            .frame(width: 24)
    }
}
