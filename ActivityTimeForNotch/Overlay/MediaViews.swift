import AppKit
import PhosphorSwift
import SwiftUI

struct MediaView: View {
    @ObservedObject var controller: MediaController

    private var snapshot: MediaSnapshot {
        controller.snapshot
    }

    private var panelSize: CGSize {
        snapshot.isLyricsVisible ? MediaPanelMetrics.lyricsSize : MediaPanelMetrics.defaultSize
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            NotchTokens.Surface.background

            VStack(spacing: MediaMetrics.contentGap) {
                MediaHeader(snapshot: snapshot) {
                    controller.toggleLyrics()
                }
                .frame(width: MediaMetrics.contentWidth, height: MediaMetrics.headerHeight)

                if snapshot.isLyricsVisible {
                    MediaLyricsBlock(lyrics: snapshot.lyrics)
                        .frame(width: MediaMetrics.contentWidth, height: MediaMetrics.lyricsHeight)
                }

                MediaControls(
                    snapshot: snapshot,
                    onPrevious: controller.previous,
                    onTogglePlayPause: controller.togglePlayPause,
                    onNext: controller.next,
                    onSeek: controller.seek(to:)
                )
                .frame(width: MediaMetrics.contentWidth, height: MediaMetrics.controlsHeight)
            }
            .frame(width: MediaMetrics.contentWidth, alignment: .top)
            .position(
                x: panelSize.width / 2,
                y: MediaMetrics.topPadding + (contentHeight / 2)
            )
        }
        .frame(width: panelSize.width, height: panelSize.height, alignment: .top)
    }

    private var contentHeight: CGFloat {
        MediaMetrics.headerHeight
            + MediaMetrics.contentGap
            + (snapshot.isLyricsVisible ? MediaMetrics.lyricsHeight + MediaMetrics.contentGap : 0)
            + MediaMetrics.controlsHeight
    }
}

private enum MediaMetrics {
    static let topPadding: CGFloat = 38
    static let contentWidth: CGFloat = 320
    static let contentGap: CGFloat = 24
    static let headerHeight: CGFloat = 48
    static let artworkSize: CGFloat = 48
    static let artworkRadius: CGFloat = 10
    static let titleColumnWidth: CGFloat = 220
    static let lyricsButtonSize: CGFloat = 20
    static let lyricsHeight: CGFloat = 91
    static let controlsHeight: CGFloat = 72
    static let controlButtonSize: CGFloat = 40
    static let controlIconSize: CGFloat = 18
    static let playIconSize: CGFloat = 22
    static let progressHeight: CGFloat = 6
    static let progressLabelWidth: CGFloat = 30
}

private struct MediaHeader: View {
    let snapshot: MediaSnapshot
    let onLyricsToggle: () -> Void

    var body: some View {
        HStack(alignment: .bottom, spacing: NotchTokens.Gap.px16) {
            MediaArtworkView(snapshot: snapshot)
                .frame(width: MediaMetrics.artworkSize, height: MediaMetrics.artworkSize)

            VStack(alignment: .leading, spacing: NotchTokens.Gap.px2) {
                MediaFadeText(snapshot.title)
                    .font(.system(size: 16, weight: .medium))
                    .tracking(-0.16)
                    .foregroundStyle(NotchTokens.Content.content100)
                    .frame(width: MediaMetrics.titleColumnWidth, height: 19, alignment: .leading)

                Text(snapshot.artist)
                    .font(.system(size: 13, weight: .regular))
                    .tracking(-0.13)
                    .foregroundStyle(NotchTokens.Content.content64)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(width: MediaMetrics.titleColumnWidth, height: 16, alignment: .leading)
            }
            .frame(width: MediaMetrics.titleColumnWidth, height: 37, alignment: .leading)

            Button(action: onLyricsToggle) {
                (snapshot.isLyricsVisible ? Ph.subtitlesSlash.bold : Ph.subtitles.bold)
                    .color(snapshot.isLyricsVisible ? NotchTokens.Icon.icon100 : NotchTokens.Icon.icon48)
                    .frame(width: MediaMetrics.lyricsButtonSize, height: MediaMetrics.lyricsButtonSize)
            }
            .buttonStyle(.plain)
            .frame(width: MediaMetrics.lyricsButtonSize, height: MediaMetrics.lyricsButtonSize)
            .accessibilityLabel(snapshot.isLyricsVisible ? "Hide lyrics" : "Show lyrics")
        }
        .frame(width: MediaMetrics.contentWidth, height: MediaMetrics.headerHeight, alignment: .bottom)
    }
}

private struct MediaArtworkView: View {
    let snapshot: MediaSnapshot

    var body: some View {
        Group {
            if let artworkData = snapshot.artworkData,
               let image = NSImage(data: artworkData) {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else if let bundleIdentifier = snapshot.bundleIdentifier {
                AppIconView(bundleIdentifier: bundleIdentifier)
            } else {
                RoundedRectangle(cornerRadius: MediaMetrics.artworkRadius, style: .continuous)
                    .fill(NotchTokens.Surface.surface12)
                    .overlay {
                        Ph.musicNotes.fill
                            .color(NotchTokens.Icon.icon64)
                            .frame(width: NotchTokens.IconSize.px24, height: NotchTokens.IconSize.px24)
                    }
            }
        }
        .frame(width: MediaMetrics.artworkSize, height: MediaMetrics.artworkSize)
        .clipShape(RoundedRectangle(cornerRadius: MediaMetrics.artworkRadius, style: .continuous))
    }
}

private struct MediaFadeText: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .lineLimit(1)
            .truncationMode(.tail)
            .overlay(alignment: .leading) {
                LinearGradient(
                    colors: [NotchTokens.Surface.background, NotchTokens.Surface.background.opacity(0)],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: 0)
            }
            .overlay(alignment: .trailing) {
                LinearGradient(
                    colors: [NotchTokens.Surface.background.opacity(0), NotchTokens.Surface.background],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: 28)
                .allowsHitTesting(false)
            }
    }
}

private struct MediaLyricsBlock: View {
    let lyrics: MediaLyricsSnapshot

    var body: some View {
        ZStack(alignment: .top) {
            VStack(spacing: NotchTokens.Gap.px8) {
                Text(lyrics.current)
                    .font(.system(size: 22, weight: .medium))
                    .tracking(-0.22)
                    .foregroundStyle(NotchTokens.Content.content100)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .multilineTextAlignment(.center)
                    .frame(width: MediaMetrics.contentWidth, height: 26)

                Text(lyrics.next)
                    .font(.system(size: 17, weight: .medium))
                    .tracking(-0.17)
                    .foregroundStyle(NotchTokens.Content.content64)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .multilineTextAlignment(.center)
                    .frame(width: MediaMetrics.contentWidth, height: 20)

                Text(lyrics.after)
                    .font(.system(size: 14, weight: .medium))
                    .tracking(-0.14)
                    .foregroundStyle(NotchTokens.Content.content32)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .multilineTextAlignment(.center)
                    .frame(width: MediaMetrics.contentWidth, height: 17)
            }
            .padding(.top, NotchTokens.Gap.px12)

            LinearGradient(
                colors: [NotchTokens.Surface.background.opacity(0), NotchTokens.Surface.background],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(width: MediaMetrics.contentWidth, height: 56)
            .offset(y: 40)
            .allowsHitTesting(false)
        }
    }
}

private struct MediaControls: View {
    let snapshot: MediaSnapshot
    let onPrevious: () -> Void
    let onTogglePlayPause: () -> Void
    let onNext: () -> Void
    let onSeek: (TimeInterval) -> Void

    var body: some View {
        VStack(spacing: NotchTokens.Gap.px16) {
            HStack(spacing: 0) {
                MediaDeviceIcon()
                    .frame(width: MediaMetrics.controlButtonSize, height: MediaMetrics.controlButtonSize)

                Spacer(minLength: 0)

                HStack(spacing: NotchTokens.Gap.px8) {
                    MediaControlButton(icon: Ph.skipBack.fill, iconSize: MediaMetrics.controlIconSize, action: onPrevious)
                    MediaControlButton(
                        icon: snapshot.isPlaying ? Ph.pause.fill : Ph.play.fill,
                        iconSize: MediaMetrics.playIconSize,
                        action: onTogglePlayPause
                    )
                    MediaControlButton(icon: Ph.skipForward.fill, iconSize: MediaMetrics.controlIconSize, action: onNext)
                }
                .frame(width: 136, height: MediaMetrics.controlButtonSize)

                Spacer(minLength: 0)

                MediaDeviceIcon()
                    .frame(width: MediaMetrics.controlButtonSize, height: MediaMetrics.controlButtonSize)
            }
            .frame(width: MediaMetrics.contentWidth, height: MediaMetrics.controlButtonSize)

            HStack(spacing: NotchTokens.Gap.px8) {
                Text(snapshot.formattedCurrentTime)
                    .mediaTimeLabel(color: NotchTokens.Content.content100, alignment: .leading)

                MediaProgressScrubber(snapshot: snapshot, onSeek: onSeek)
                    .frame(height: 10)

                Text(snapshot.formattedDuration)
                    .mediaTimeLabel(color: NotchTokens.Content.content48, alignment: .trailing)
            }
            .frame(width: MediaMetrics.contentWidth, height: 16)
        }
    }
}

private struct MediaDeviceIcon: View {
    var body: some View {
        Ph.airplay.fill
            .color(NotchTokens.Icon.icon48)
            .frame(width: NotchTokens.IconSize.px20, height: NotchTokens.IconSize.px20)
    }
}

private struct MediaControlButton: View {
    let icon: Image
    let iconSize: CGFloat
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            icon
                .color(NotchTokens.Icon.icon100)
                .frame(width: iconSize, height: iconSize)
                .frame(width: MediaMetrics.controlButtonSize, height: MediaMetrics.controlButtonSize)
                .background(
                    Circle()
                        .fill(isHovering ? NotchTokens.Surface.surface16 : NotchTokens.Surface.surface12)
                )
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.14)) {
                isHovering = hovering
            }
        }
    }
}

private struct MediaProgressScrubber: View {
    let snapshot: MediaSnapshot
    let onSeek: (TimeInterval) -> Void
    @State private var dragProgress: Double?

    var body: some View {
        GeometryReader { proxy in
            let progress = dragProgress ?? snapshot.progress
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(NotchTokens.Surface.surface20)
                    .frame(height: MediaMetrics.progressHeight)

                Capsule()
                    .fill(NotchTokens.Surface.surface100)
                    .frame(
                        width: max(0, min(proxy.size.width, proxy.size.width * progress)),
                        height: MediaMetrics.progressHeight
                    )
            }
            .frame(height: proxy.size.height)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard snapshot.canSeek, proxy.size.width > 0 else {
                            return
                        }

                        dragProgress = min(max(value.location.x / proxy.size.width, 0), 1)
                    }
                    .onEnded { value in
                        guard snapshot.canSeek, proxy.size.width > 0 else {
                            dragProgress = nil
                            return
                        }

                        let progress = min(max(value.location.x / proxy.size.width, 0), 1)
                        dragProgress = nil
                        onSeek(snapshot.duration * progress)
                    }
            )
        }
    }
}

private extension Text {
    func mediaTimeLabel(color: Color, alignment: Alignment) -> some View {
        self
            .font(.system(size: 13, weight: .regular))
            .tracking(-0.13)
            .monospacedDigit()
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .frame(width: MediaMetrics.progressLabelWidth, alignment: alignment)
    }
}
