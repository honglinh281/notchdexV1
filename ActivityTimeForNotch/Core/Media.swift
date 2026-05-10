import AppKit
import Combine
import Foundation

enum MediaPanelMetrics {
    static let defaultSize = CGSize(width: 364, height: 250)
    static let lyricsSize = CGSize(width: 364, height: 365)
}

struct MediaTimedLyricLine: Codable, Equatable {
    var time: TimeInterval
    var text: String
}

struct MediaPlaybackState: Equatable {
    var bundleIdentifier: String?
    var title: String
    var artist: String
    var album: String
    var artworkData: Data?
    var isPlaying: Bool
    var duration: TimeInterval
    var elapsedTime: TimeInterval
    var playbackRate: Double
    var lastUpdated: Date
    var plainLyrics: String
    var timedLyrics: [MediaTimedLyricLine]

    static let empty = MediaPlaybackState(
        bundleIdentifier: nil,
        title: "",
        artist: "",
        album: "",
        artworkData: nil,
        isPlaying: false,
        duration: 0,
        elapsedTime: 0,
        playbackRate: 0,
        lastUpdated: .distantPast,
        plainLyrics: "",
        timedLyrics: []
    )

    var hasPlayableMetadata: Bool {
        title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ||
            artist.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ||
            bundleIdentifier?.isEmpty == false
    }
}

struct MediaTrackIdentity: Equatable {
    var title: String
    var artist: String
    var album: String
    var bundleIdentifier: String?
    var artworkData: Data?

    init(state: MediaPlaybackState) {
        self.title = state.title.trimmingCharacters(in: .whitespacesAndNewlines)
        self.artist = state.artist.trimmingCharacters(in: .whitespacesAndNewlines)
        self.album = state.album.trimmingCharacters(in: .whitespacesAndNewlines)
        self.bundleIdentifier = state.bundleIdentifier
        self.artworkData = state.artworkData
    }

    var hasPlayableMetadata: Bool {
        title.isEmpty == false && artist.isEmpty == false
    }
}

struct MediaTrackChangeGate {
    private(set) var hasObservedPlayableTrack = false
    private var previousIdentity: MediaTrackIdentity?

    mutating func shouldEmitTrackChange(for state: MediaPlaybackState) -> Bool {
        let identity = MediaTrackIdentity(state: state)
        guard state.isPlaying, identity.hasPlayableMetadata else {
            return false
        }

        if hasObservedPlayableTrack == false {
            hasObservedPlayableTrack = true
            previousIdentity = identity
            return false
        }

        guard identity != previousIdentity else {
            return false
        }

        previousIdentity = identity
        return true
    }
}

struct MediaLyricsSnapshot: Equatable {
    var current: String
    var next: String
    var after: String

    static func unavailable(title: String, artist: String) -> MediaLyricsSnapshot {
        MediaLyricsSnapshot(
            current: "Lyrics unavailable",
            next: title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Not Playing" : title,
            after: artist
        )
    }
}

struct MediaSnapshot: Equatable {
    var title: String
    var artist: String
    var bundleIdentifier: String?
    var artworkData: Data?
    var isPlaying: Bool
    var currentTime: TimeInterval
    var duration: TimeInterval
    var progress: Double
    var formattedCurrentTime: String
    var formattedDuration: String
    var isLyricsVisible: Bool
    var lyrics: MediaLyricsSnapshot
    var canSeek: Bool

    static let empty = MediaSnapshot(
        title: "Not Playing",
        artist: "Waiting for media",
        bundleIdentifier: nil,
        artworkData: nil,
        isPlaying: false,
        currentTime: 0,
        duration: 0,
        progress: 0,
        formattedCurrentTime: "0:00",
        formattedDuration: "0:00",
        isLyricsVisible: false,
        lyrics: .unavailable(title: "Not Playing", artist: "Waiting for media"),
        canSeek: false
    )

    static func make(
        from state: MediaPlaybackState,
        isLyricsVisible: Bool,
        canSeek: Bool,
        at date: Date
    ) -> MediaSnapshot {
        let title = state.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Not Playing"
            : state.title
        let artist = state.artist.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Waiting for media"
            : state.artist
        let currentTime = MediaPlaybackProgress.estimatedPosition(for: state, at: date)
        let duration = max(0, state.duration)

        return MediaSnapshot(
            title: title,
            artist: artist,
            bundleIdentifier: state.bundleIdentifier,
            artworkData: state.artworkData,
            isPlaying: state.isPlaying,
            currentTime: currentTime,
            duration: duration,
            progress: MediaPlaybackProgress.progress(currentTime: currentTime, duration: duration),
            formattedCurrentTime: MediaTimeFormatter.string(from: currentTime),
            formattedDuration: MediaTimeFormatter.string(from: duration),
            isLyricsVisible: isLyricsVisible,
            lyrics: MediaLyricsSelector.snapshot(for: state, at: date),
            canSeek: canSeek && duration > 0
        )
    }
}

enum MediaTimeFormatter {
    static func string(from seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds >= 0 else {
            return "0:00"
        }

        let totalSeconds = Int(seconds)
        return String(format: "%d:%02d", totalSeconds / 60, totalSeconds % 60)
    }
}

enum MediaPlaybackProgress {
    static func estimatedPosition(for state: MediaPlaybackState, at date: Date) -> TimeInterval {
        guard state.duration.isFinite, state.duration > 0 else {
            return 0
        }

        let base = max(0, state.elapsedTime)
        let estimated: TimeInterval
        if state.isPlaying {
            estimated = base + (date.timeIntervalSince(state.lastUpdated) * max(0, state.playbackRate))
        } else {
            estimated = base
        }

        return min(max(0, estimated), state.duration)
    }

    static func progress(currentTime: TimeInterval, duration: TimeInterval) -> Double {
        guard currentTime.isFinite, duration.isFinite, duration > 0 else {
            return 0
        }

        return min(max(currentTime / duration, 0), 1)
    }

    static func clampedSeekTime(_ value: TimeInterval, duration: TimeInterval) -> TimeInterval {
        guard value.isFinite, duration.isFinite, duration > 0 else {
            return 0
        }

        return min(max(0, value), duration)
    }
}

enum MediaLyricsSelector {
    static func snapshot(for state: MediaPlaybackState, at date: Date) -> MediaLyricsSnapshot {
        if state.timedLyrics.isEmpty == false {
            return timedSnapshot(for: state, at: date)
        }

        let plainLines = state.plainLyrics
            .split(separator: "\n")
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.isEmpty == false }

        if plainLines.isEmpty == false {
            return MediaLyricsSnapshot(
                current: plainLines[safe: 0] ?? "Lyrics",
                next: plainLines[safe: 1] ?? "",
                after: plainLines[safe: 2] ?? ""
            )
        }

        return .unavailable(title: state.title, artist: state.artist)
    }

    static func parseLRC(_ lrc: String) -> [MediaTimedLyricLine] {
        let pattern = #"\[(\d{1,2}):(\d{2})(?:\.(\d{1,2}))?\]"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return []
        }

        return lrc.split(separator: "\n").compactMap { rawLine in
            let line = String(rawLine)
            let nsLine = line as NSString
            let range = NSRange(location: 0, length: nsLine.length)
            guard let match = regex.firstMatch(in: line, range: range) else {
                return nil
            }

            let minutes = Double(nsLine.substring(with: match.range(at: 1))) ?? 0
            let seconds = Double(nsLine.substring(with: match.range(at: 2))) ?? 0
            let centisecondsRange = match.range(at: 3)
            let centiseconds = centisecondsRange.location == NSNotFound
                ? 0
                : (Double(nsLine.substring(with: centisecondsRange)) ?? 0)
            let textStart = match.range.location + match.range.length
            let text = nsLine.substring(from: textStart).trimmingCharacters(in: .whitespacesAndNewlines)
            guard text.isEmpty == false else {
                return nil
            }

            return MediaTimedLyricLine(
                time: (minutes * 60) + seconds + (centiseconds / 100),
                text: text
            )
        }
        .sorted { $0.time < $1.time }
    }

    private static func timedSnapshot(for state: MediaPlaybackState, at date: Date) -> MediaLyricsSnapshot {
        let sorted = state.timedLyrics.sorted { $0.time < $1.time }
        let elapsed = MediaPlaybackProgress.estimatedPosition(for: state, at: date)
        let currentIndex = sorted.lastIndex { $0.time <= elapsed } ?? 0

        return MediaLyricsSnapshot(
            current: sorted[safe: currentIndex]?.text ?? "Lyrics",
            next: sorted[safe: currentIndex + 1]?.text ?? "",
            after: sorted[safe: currentIndex + 2]?.text ?? ""
        )
    }
}

@MainActor
protocol MediaPlaybackProviding: AnyObject {
    var playbackStatePublisher: AnyPublisher<MediaPlaybackState, Never> { get }

    func start()
    func refresh() async
    func stop()
}

@MainActor
protocol MediaCommandControlling: AnyObject {
    var canSeek: Bool { get }

    func togglePlayPause(for state: MediaPlaybackState) async -> Bool
    func previous(for state: MediaPlaybackState) async -> Bool
    func next(for state: MediaPlaybackState) async -> Bool
    func seek(to seconds: TimeInterval, for state: MediaPlaybackState) async -> Bool
}

@MainActor
final class MediaController: ObservableObject {
    @Published private(set) var snapshot: MediaSnapshot
    @Published private(set) var trackChangeToken = UUID()

    private let provider: MediaPlaybackProviding
    private let commands: MediaCommandControlling
    private let now: () -> Date
    private var playbackState: MediaPlaybackState
    private var trackChangeGate = MediaTrackChangeGate()
    private var isLyricsVisible = false
    private var cancellables = Set<AnyCancellable>()
    private var clockCancellable: AnyCancellable?

    init(
        provider: MediaPlaybackProviding,
        commands: MediaCommandControlling,
        initialState: MediaPlaybackState = .empty,
        now: @escaping () -> Date = Date.init
    ) {
        self.provider = provider
        self.commands = commands
        self.now = now
        self.playbackState = initialState
        self.snapshot = .make(from: initialState, isLyricsVisible: false, canSeek: commands.canSeek, at: now())

        provider.playbackStatePublisher
            .receive(on: RunLoop.main)
            .sink { [weak self] state in
                self?.apply(state)
            }
            .store(in: &cancellables)
    }

    static func makeDefault() -> MediaController {
        MediaController(
            provider: DefaultMediaPlaybackProvider(),
            commands: SystemFirstMediaCommandController()
        )
    }

    static func preview() -> MediaController {
        MediaController(
            provider: MockMediaPlaybackProvider(state: .preview),
            commands: NullMediaCommandController(),
            initialState: .preview
        )
    }

    func start() {
        provider.start()
        clockCancellable = Timer.publish(every: 1, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                self?.rebuildSnapshot()
            }
    }

    func stop() {
        clockCancellable?.cancel()
        clockCancellable = nil
        provider.stop()
    }

    func refreshImmediately() {
        Task {
            await provider.refresh()
        }
    }

    func flush() {}

    func toggleLyrics() {
        isLyricsVisible.toggle()
        rebuildSnapshot()
    }

    func togglePlayPause() {
        performCommand { [commands] state in
            await commands.togglePlayPause(for: state)
        }
    }

    func previous() {
        performCommand { [commands] state in
            await commands.previous(for: state)
        }
    }

    func next() {
        performCommand { [commands] state in
            await commands.next(for: state)
        }
    }

    func seek(to seconds: TimeInterval) {
        guard snapshot.canSeek else {
            return
        }

        let target = MediaPlaybackProgress.clampedSeekTime(seconds, duration: playbackState.duration)
        performCommand { [commands] state in
            await commands.seek(to: target, for: state)
        }
    }

    private func performCommand(_ command: @escaping (MediaPlaybackState) async -> Bool) {
        let state = playbackState
        Task {
            _ = await command(state)
            await refreshAfterCommand()
        }
    }

    private func refreshAfterCommand() async {
        try? await Task.sleep(nanoseconds: 150_000_000)
        await provider.refresh()
        try? await Task.sleep(nanoseconds: 600_000_000)
        await provider.refresh()
    }

    private func apply(_ state: MediaPlaybackState) {
        let shouldEmitTrackChange = trackChangeGate.shouldEmitTrackChange(for: state)
        playbackState = state
        rebuildSnapshot()
        if shouldEmitTrackChange {
            trackChangeToken = UUID()
        }
    }

    private func rebuildSnapshot() {
        snapshot = .make(
            from: playbackState,
            isLyricsVisible: isLyricsVisible,
            canSeek: commands.canSeek,
            at: now()
        )
    }
}

extension MediaPlaybackState {
    static let preview = MediaPlaybackState(
        bundleIdentifier: "com.apple.Music",
        title: "lại là cảm xúc này phải không?",
        artist: "marzuz • maiki",
        album: "",
        artworkData: nil,
        isPlaying: true,
        duration: 214,
        elapsedTime: 50,
        playbackRate: 1,
        lastUpdated: Date(),
        plainLyrics: """
        Là những lúc đi một mình trên phố vắng
        Lặng mình nghe thanh âm của mây gió
        Thở đều giai điệu
        """,
        timedLyrics: []
    )
}

@MainActor
final class MockMediaPlaybackProvider: MediaPlaybackProviding {
    private let subject: CurrentValueSubject<MediaPlaybackState, Never>

    var playbackStatePublisher: AnyPublisher<MediaPlaybackState, Never> {
        subject.eraseToAnyPublisher()
    }

    init(state: MediaPlaybackState = .empty) {
        self.subject = CurrentValueSubject(state)
    }

    func start() {}

    func refresh() async {}

    func stop() {}

    func update(_ state: MediaPlaybackState) {
        subject.send(state)
    }
}

@MainActor
final class DefaultMediaPlaybackProvider: MediaPlaybackProviding {
    private let provider: MediaPlaybackProviding

    var playbackStatePublisher: AnyPublisher<MediaPlaybackState, Never> {
        provider.playbackStatePublisher
    }

    init() {
        if let mediaRemote = MediaRemoteAdapterPlaybackProvider.makeIfAvailable() {
            self.provider = mediaRemote
        } else {
            self.provider = AppleScriptMediaPlaybackProvider()
        }
    }

    func start() {
        provider.start()
    }

    func refresh() async {
        await provider.refresh()
    }

    func stop() {
        provider.stop()
    }
}

struct MediaRemoteAdapterResources {
    var scriptURL: URL
    var frameworkURL: URL

    static func bundled(bundle: Bundle = .main) -> MediaRemoteAdapterResources? {
        let rootURL = bundle.url(forResource: "MediaRemoteAdapter", withExtension: nil)
        let scriptURL = rootURL?.appendingPathComponent("mediaremote-adapter.pl")
        let frameworkURL = rootURL?.appendingPathComponent("MediaRemoteAdapter.framework")

        if let scriptURL,
           let frameworkURL,
           FileManager.default.fileExists(atPath: scriptURL.path),
           FileManager.default.fileExists(atPath: frameworkURL.path) {
            return MediaRemoteAdapterResources(scriptURL: scriptURL, frameworkURL: frameworkURL)
        }

        let developmentRoot = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .deletingLastPathComponent()
            .appendingPathComponent("Nodex.byunitedLab/mediaremote-adapter")
        let developmentScriptURL = developmentRoot.appendingPathComponent("mediaremote-adapter.pl")
        let developmentFrameworkURL = developmentRoot.appendingPathComponent("MediaRemoteAdapter.framework")
        guard FileManager.default.fileExists(atPath: developmentScriptURL.path),
              FileManager.default.fileExists(atPath: developmentFrameworkURL.path) else {
            return nil
        }

        return MediaRemoteAdapterResources(
            scriptURL: developmentScriptURL,
            frameworkURL: developmentFrameworkURL
        )
    }
}

@MainActor
final class MediaRemoteAdapterPlaybackProvider: MediaPlaybackProviding {
    private let resources: MediaRemoteAdapterResources
    private let subject = CurrentValueSubject<MediaPlaybackState, Never>(.empty)
    private var playbackState = MediaPlaybackState.empty
    private var process: Process?
    private var pipeHandler: MediaRemoteJSONLinesPipeHandler?
    private var streamTask: Task<Void, Never>?

    var playbackStatePublisher: AnyPublisher<MediaPlaybackState, Never> {
        subject.eraseToAnyPublisher()
    }

    static func makeIfAvailable(
        resources: MediaRemoteAdapterResources? = .bundled()
    ) -> MediaRemoteAdapterPlaybackProvider? {
        guard let resources else {
            return nil
        }

        return MediaRemoteAdapterPlaybackProvider(resources: resources)
    }

    init(resources: MediaRemoteAdapterResources) {
        self.resources = resources
    }

    func start() {
        guard process == nil else {
            return
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        process.arguments = [resources.scriptURL.path, resources.frameworkURL.path, "stream"]

        let pipeHandler = MediaRemoteJSONLinesPipeHandler()
        Task {
            process.standardOutput = await pipeHandler.getPipe()
            do {
                try process.run()
                self.process = process
                self.pipeHandler = pipeHandler
                self.streamTask = Task { [weak self] in
                    await self?.processStream(using: pipeHandler)
                }
            } catch {
                self.subject.send(.empty)
            }
        }
    }

    func refresh() async {}

    func stop() {
        streamTask?.cancel()
        streamTask = nil

        if let process, process.isRunning {
            process.terminate()
        }
        process = nil

        if let pipeHandler {
            Task {
                await pipeHandler.close()
            }
        }
        pipeHandler = nil
    }

    private func processStream(using pipeHandler: MediaRemoteJSONLinesPipeHandler) async {
        await pipeHandler.readJSONLines(as: MediaRemoteUpdate.self) { [weak self] update in
            self?.handle(update)
        }
    }

    private func handle(_ update: MediaRemoteUpdate) {
        let payload = update.payload
        let diff = update.diff ?? false
        var nextState = MediaPlaybackState.empty

        nextState.title = payload.title ?? (diff ? playbackState.title : "")
        nextState.artist = payload.artist ?? (diff ? playbackState.artist : "")
        nextState.album = payload.album ?? (diff ? playbackState.album : "")
        nextState.duration = payload.duration ?? (diff ? playbackState.duration : 0)
        nextState.elapsedTime = payload.elapsedTime ?? (diff ? playbackState.elapsedTime : 0)
        nextState.playbackRate = payload.playbackRate ?? (diff ? playbackState.playbackRate : 1)
        nextState.isPlaying = payload.playing ?? (diff ? playbackState.isPlaying : false)
        nextState.bundleIdentifier = payload.parentApplicationBundleIdentifier ??
            payload.bundleIdentifier ??
            (diff ? playbackState.bundleIdentifier : nil)
        nextState.artworkData = payload.decodedArtworkData ?? (diff ? playbackState.artworkData : nil)
        nextState.lastUpdated = payload.date ?? Date()
        nextState.plainLyrics = playbackState.plainLyrics
        nextState.timedLyrics = playbackState.timedLyrics

        playbackState = nextState
        subject.send(nextState)
    }
}

@MainActor
final class AppleScriptMediaPlaybackProvider: MediaPlaybackProviding {
    private let subject = CurrentValueSubject<MediaPlaybackState, Never>(.empty)
    private var timerCancellable: AnyCancellable?

    var playbackStatePublisher: AnyPublisher<MediaPlaybackState, Never> {
        subject.eraseToAnyPublisher()
    }

    func start() {
        Task {
            await refresh()
        }

        timerCancellable = Timer.publish(every: 2, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                Task {
                    await self?.refresh()
                }
            }
    }

    func refresh() async {
        if let musicState = await fetchAppleMusicState() {
            subject.send(musicState)
            return
        }

        if let spotifyState = await fetchSpotifyState() {
            subject.send(spotifyState)
            return
        }

        subject.send(.empty)
    }

    func stop() {
        timerCancellable?.cancel()
        timerCancellable = nil
    }

    private func fetchAppleMusicState() async -> MediaPlaybackState? {
        guard NSWorkspace.shared.runningApplications.contains(where: { $0.bundleIdentifier == "com.apple.Music" }) else {
            return nil
        }

        let script = """
        tell application "Music"
            try
                set playerState to player state is playing
                set currentTrackName to name of current track
                set currentTrackArtist to artist of current track
                set currentTrackAlbum to album of current track
                set trackPosition to player position
                set trackDuration to duration of current track
                try
                    set artData to data of artwork 1 of current track
                on error
                    set artData to ""
                end try
                try
                    set lyricText to lyrics of current track
                on error
                    set lyricText to ""
                end try
                return {playerState, currentTrackName, currentTrackArtist, currentTrackAlbum, trackPosition, trackDuration, artData, lyricText}
            on error
                return {}
            end try
        end tell
        """

        guard let descriptor = MediaAppleScript.execute(script),
              descriptor.numberOfItems >= 8 else {
            return nil
        }

        return MediaPlaybackState(
            bundleIdentifier: "com.apple.Music",
            title: descriptor.atIndex(2)?.stringValue ?? "",
            artist: descriptor.atIndex(3)?.stringValue ?? "",
            album: descriptor.atIndex(4)?.stringValue ?? "",
            artworkData: descriptor.atIndex(7)?.data as Data?,
            isPlaying: descriptor.atIndex(1)?.booleanValue ?? false,
            duration: descriptor.atIndex(6)?.doubleValue ?? 0,
            elapsedTime: descriptor.atIndex(5)?.doubleValue ?? 0,
            playbackRate: 1,
            lastUpdated: Date(),
            plainLyrics: descriptor.atIndex(8)?.stringValue ?? "",
            timedLyrics: []
        )
    }

    private func fetchSpotifyState() async -> MediaPlaybackState? {
        guard NSWorkspace.shared.runningApplications.contains(where: { $0.bundleIdentifier == "com.spotify.client" }) else {
            return nil
        }

        let script = """
        tell application "Spotify"
            try
                set playerState to player state is playing
                set currentTrackName to name of current track
                set currentTrackArtist to artist of current track
                set currentTrackAlbum to album of current track
                set trackPosition to player position
                set trackDuration to (duration of current track) / 1000
                set artURL to artwork url of current track
                return {playerState, currentTrackName, currentTrackArtist, currentTrackAlbum, trackPosition, trackDuration, artURL}
            on error
                return {}
            end try
        end tell
        """

        guard let descriptor = MediaAppleScript.execute(script),
              descriptor.numberOfItems >= 7 else {
            return nil
        }

        let artworkURLString = descriptor.atIndex(7)?.stringValue ?? ""
        let artworkData: Data?
        if let url = URL(string: artworkURLString) {
            artworkData = try? await URLSession.shared.data(from: url).0
        } else {
            artworkData = nil
        }

        return MediaPlaybackState(
            bundleIdentifier: "com.spotify.client",
            title: descriptor.atIndex(2)?.stringValue ?? "",
            artist: descriptor.atIndex(3)?.stringValue ?? "",
            album: descriptor.atIndex(4)?.stringValue ?? "",
            artworkData: artworkData,
            isPlaying: descriptor.atIndex(1)?.booleanValue ?? false,
            duration: descriptor.atIndex(6)?.doubleValue ?? 0,
            elapsedTime: descriptor.atIndex(5)?.doubleValue ?? 0,
            playbackRate: 1,
            lastUpdated: Date(),
            plainLyrics: "",
            timedLyrics: []
        )
    }
}

@MainActor
final class NullMediaCommandController: MediaCommandControlling {
    var canSeek: Bool { false }

    func togglePlayPause(for state: MediaPlaybackState) async -> Bool { false }
    func previous(for state: MediaPlaybackState) async -> Bool { false }
    func next(for state: MediaPlaybackState) async -> Bool { false }
    func seek(to seconds: TimeInterval, for state: MediaPlaybackState) async -> Bool { false }
}

enum MediaPlaybackSystemCommand: Equatable {
    case previous
    case playPause
    case next

    var keyCode: Int {
        switch self {
        case .playPause:
            return 16
        case .next:
            return 17
        case .previous:
            return 18
        }
    }
}

protocol MediaSystemCommandSending {
    func send(_ command: MediaPlaybackSystemCommand) -> Bool
}

protocol MediaApplicationCommanding {
    func togglePlayPause(bundleIdentifier: String?) async -> Bool
    func previous(bundleIdentifier: String?) async -> Bool
    func next(bundleIdentifier: String?) async -> Bool
    func seek(to seconds: TimeInterval, bundleIdentifier: String?) async -> Bool
}

struct SystemMediaKeyCommandSender: MediaSystemCommandSending {
    func send(_ command: MediaPlaybackSystemCommand) -> Bool {
        guard let downEvent = mediaKeyEvent(command: command, isDown: true),
              let upEvent = mediaKeyEvent(command: command, isDown: false),
              let downCGEvent = downEvent.cgEvent,
              let upCGEvent = upEvent.cgEvent else {
            return false
        }

        downCGEvent.post(tap: .cghidEventTap)
        upCGEvent.post(tap: .cghidEventTap)
        return true
    }

    private func mediaKeyEvent(command: MediaPlaybackSystemCommand, isDown: Bool) -> NSEvent? {
        let keyState = isDown ? 0xA : 0xB
        let data1 = (command.keyCode << 16) | (keyState << 8)
        return NSEvent.otherEvent(
            with: .systemDefined,
            location: .zero,
            modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(isDown ? 0xA00 : 0xB00)),
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            subtype: 8,
            data1: data1,
            data2: -1
        )
    }
}

@MainActor
final class SystemFirstMediaCommandController: MediaCommandControlling {
    private let systemSender: MediaSystemCommandSending
    private let fallback: MediaApplicationCommanding

    var canSeek: Bool { true }

    init(
        systemSender: MediaSystemCommandSending = SystemMediaKeyCommandSender(),
        fallback: MediaApplicationCommanding = AppleScriptMediaApplicationCommander()
    ) {
        self.systemSender = systemSender
        self.fallback = fallback
    }

    func togglePlayPause(for state: MediaPlaybackState) async -> Bool {
        await sendSystemFirst(.playPause, bundleIdentifier: state.bundleIdentifier) { bundleIdentifier in
            await fallback.togglePlayPause(bundleIdentifier: bundleIdentifier)
        }
    }

    func previous(for state: MediaPlaybackState) async -> Bool {
        await sendSystemFirst(.previous, bundleIdentifier: state.bundleIdentifier) { bundleIdentifier in
            await fallback.previous(bundleIdentifier: bundleIdentifier)
        }
    }

    func next(for state: MediaPlaybackState) async -> Bool {
        await sendSystemFirst(.next, bundleIdentifier: state.bundleIdentifier) { bundleIdentifier in
            await fallback.next(bundleIdentifier: bundleIdentifier)
        }
    }

    func seek(to seconds: TimeInterval, for state: MediaPlaybackState) async -> Bool {
        await fallback.seek(to: seconds, bundleIdentifier: state.bundleIdentifier)
    }

    private func sendSystemFirst(
        _ command: MediaPlaybackSystemCommand,
        bundleIdentifier: String?,
        fallbackCommand: (String?) async -> Bool
    ) async -> Bool {
        if systemSender.send(command) {
            return true
        }

        return await fallbackCommand(bundleIdentifier)
    }
}

struct AppleScriptMediaApplicationCommander: MediaApplicationCommanding {
    func togglePlayPause(bundleIdentifier: String?) async -> Bool {
        await execute(bundleIdentifier: bundleIdentifier, musicCommand: "playpause", spotifyCommand: "playpause")
    }

    func previous(bundleIdentifier: String?) async -> Bool {
        await execute(bundleIdentifier: bundleIdentifier, musicCommand: "previous track", spotifyCommand: "previous track")
    }

    func next(bundleIdentifier: String?) async -> Bool {
        await execute(bundleIdentifier: bundleIdentifier, musicCommand: "next track", spotifyCommand: "next track")
    }

    func seek(to seconds: TimeInterval, bundleIdentifier: String?) async -> Bool {
        let target = max(0, seconds)
        return await execute(
            bundleIdentifier: bundleIdentifier,
            musicCommand: "set player position to \(target)",
            spotifyCommand: "set player position to \(target)"
        )
    }

    private func execute(
        bundleIdentifier: String?,
        musicCommand: String,
        spotifyCommand: String
    ) async -> Bool {
        let script: String
        if bundleIdentifier == "com.apple.Music" {
            script = "tell application \"Music\" to \(musicCommand)"
        } else if bundleIdentifier == "com.spotify.client" {
            script = "tell application \"Spotify\" to \(spotifyCommand)"
        } else {
            return false
        }

        return await MainActor.run {
            MediaAppleScript.execute(script) != nil
        }
    }
}

enum MediaAppleScript {
    @MainActor
    static func execute(_ source: String) -> NSAppleEventDescriptor? {
        var error: NSDictionary?
        return NSAppleScript(source: source)?.executeAndReturnError(&error)
    }
}

private struct MediaRemoteUpdate: Decodable {
    var payload: MediaRemotePayload
    var diff: Bool?
}

private struct MediaRemotePayload: Decodable {
    var title: String?
    var artist: String?
    var album: String?
    var duration: Double?
    var elapsedTime: Double?
    var artworkData: String?
    var timestamp: String?
    var playbackRate: Double?
    var playing: Bool?
    var parentApplicationBundleIdentifier: String?
    var bundleIdentifier: String?

    var decodedArtworkData: Data? {
        artworkData.flatMap { Data(base64Encoded: $0.trimmingCharacters(in: .whitespacesAndNewlines)) }
    }

    var date: Date? {
        timestamp.flatMap { ISO8601DateFormatter().date(from: $0) }
    }
}

actor MediaRemoteJSONLinesPipeHandler {
    private let pipe = Pipe()
    private var buffer = ""

    func getPipe() -> Pipe {
        pipe
    }

    func readJSONLines<T: Decodable>(as type: T.Type, onLine: @escaping (T) async -> Void) async {
        let handle = pipe.fileHandleForReading

        while Task.isCancelled == false {
            let data = handle.availableData
            guard data.isEmpty == false else {
                break
            }

            guard let chunk = String(data: data, encoding: .utf8) else {
                continue
            }

            buffer.append(chunk)
            while let range = buffer.range(of: "\n") {
                let line = String(buffer[..<range.lowerBound])
                buffer = String(buffer[range.upperBound...])
                guard line.isEmpty == false,
                      let lineData = line.data(using: .utf8),
                      let decoded = try? JSONDecoder().decode(type, from: lineData) else {
                    continue
                }
                await onLine(decoded)
            }
        }
    }

    func close() {
        pipe.fileHandleForReading.closeFile()
        pipe.fileHandleForWriting.closeFile()
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        guard indices.contains(index) else {
            return nil
        }

        return self[index]
    }
}
