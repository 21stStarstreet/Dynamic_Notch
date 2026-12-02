//
//  CatalogProportionalPreviewTile.swift
//  DynamicNotch
//
//  Proportional live preview renderer for Control Center sizes (Sliders, Media, Connectivity, Battery).
//

import SwiftUI
import AppKit

// MARK: - Proportional Live Preview Tile

struct CatalogProportionalPreviewTile: View {
    let kind: ControlModuleKind
    let gridSize: ControlGridSize
    let useBlackIconBackgrounds: Bool
    var connectivityItems: [ConnectivityControlKind]? = nil
    var pinnedShortcuts: [String]? = nil

    private var previewCellSize: CGFloat {
        kind == .connectivityCluster ? 44.0 : 52.0
    }

    private var previewSpacing: CGFloat {
        kind == .connectivityCluster ? 7.0 : 9.0
    }

    private var tileSize: CGSize {
        gridSize.pixelSize(cellSize: previewCellSize, spacing: previewSpacing)
    }

    private var tileShape: LiquidGlassTileShape {
        LiquidGlassTileShape(gridSize: gridSize, cellSize: previewCellSize)
    }

    private var usesVibrantRoundCircle: Bool {
        !kind.usesRichCatalogPreview && gridSize == .w1h1
    }

    private var backdropFill: Color {
        if usesVibrantRoundCircle {
            return useBlackIconBackgrounds ? .black : kind.accentColor
        }
        return Color(red: 0.142, green: 0.142, blue: 0.152) // #242427 Apple Dark Mode
    }

    var body: some View {
        ZStack {
            tileShape
                .fill(backdropFill)
                .overlay(
                    tileShape
                        .strokeBorder(
                            Color.white.opacity(usesVibrantRoundCircle ? 0.18 : 0.10),
                            lineWidth: 0.5
                        )
                )

            previewContent
                .padding(contentPadding)
                .frame(width: tileSize.width, height: tileSize.height)
        }
        .frame(width: tileSize.width, height: tileSize.height)
        .clipShape(tileShape)
        .shadow(color: Color.black.opacity(0.32), radius: 8, x: 0, y: 4)
    }

    private var usesLiveCardPreviewPadding: Bool {
        switch kind {
        case .spaces, .keepAwake, .appearance, .downloads, .shortcuts, .calendar, .clipboard, .reminders, .sound:
            return true
        default:
            return false
        }
    }

    private var contentPadding: EdgeInsets {
        if usesLiveCardPreviewPadding {
            switch gridSize {
            case .w3h1, .w4h1:
                return EdgeInsets(top: 7, leading: 8, bottom: 7, trailing: 8)
            case .w2h2, .w3h2, .w4h2:
                return EdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10)
            default:
                break
            }
        }
        switch gridSize {
        case .w1h1:
            return EdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 6)
        case .w1h2:
            return EdgeInsets(top: 9, leading: 6, bottom: 9, trailing: 6)
        case .w2h1, .w3h1, .w4h1:
            return EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12)
        case .w2h2, .w3h2, .w4h2:
            return EdgeInsets(top: 11, leading: 12, bottom: 11, trailing: 12)
        }
    }

    @ViewBuilder
    private var previewContent: some View {
        switch kind {
        case .volumeSlider, .brightnessSlider, .keyboardBrightnessSlider:
            sliderPreview
        case .mediaPlayer:
            mediaPreview
        case .connectivityCluster:
            connectivityPreview
        case .batteryStatus:
            batteryPreview
        case .spaces:
            spacesPreview
        case .keepAwake:
            keepAwakePreview
        case .appearance:
            appearancePreview
        case .downloads:
            downloadsPreview
        case .shortcuts:
            shortcutsPreview
        case .calendar:
            calendarPreview
        case .clipboard:
            clipboardPreview
        case .reminders:
            remindersPreview
        case .sound:
            soundPreview
        default:
            quickActionPreview
        }
    }

    // MARK: Sliders Preview

    @ViewBuilder
    private var sliderPreview: some View {
        switch gridSize {
        case .w1h1:
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.10), lineWidth: 2.2)
                    .frame(width: 40, height: 40)
                Circle()
                    .trim(from: 0, to: 0.72)
                    .stroke(kind.accentColor, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 40, height: 40)
                Image(systemName: kind.systemImage)
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundColor(.white)
            }

        case .w1h2:
            VStack(spacing: 5) {
                Text("%72")
                    .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.68))

                MiniLiquidGlassScrubber(
                    tint: kind.accentColor,
                    axis: .vertical,
                    trackLength: 52,
                    fraction: 0.72
                )

                Image(systemName: kind.systemImage)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(kind.accentColor)
            }

        case .w2h1, .w3h1, .w4h1:
            VStack(spacing: 4) {
                HStack(spacing: 5) {
                    Image(systemName: kind.systemImage)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(kind.accentColor)

                    if gridSize != .w2h1 {
                        Text(kind.title)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.white.opacity(0.90))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    Text("%72")
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .foregroundColor(.white.opacity(0.65))
                }

                MiniLiquidGlassScrubber(
                    tint: kind.accentColor,
                    axis: .horizontal,
                    trackLength: max(68, tileSize.width - 28),
                    fraction: 0.72
                )
            }

        case .w2h2, .w3h2, .w4h2:
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 7) {
                    ZStack {
                        Circle()
                            .fill(kind.accentColor.opacity(0.18))
                            .frame(width: 26, height: 26)
                        Image(systemName: kind.systemImage)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(kind.accentColor)
                    }

                    if gridSize != .w2h2 {
                        Text(kind.title)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    Text("%72")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(.white.opacity(0.75))
                }

                Spacer(minLength: 4)

                if gridSize == .w2h2 {
                    Text(kind.title)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .padding(.bottom, 5)
                }

                MiniLiquidGlassScrubber(
                    tint: kind.accentColor,
                    axis: .horizontal,
                    trackLength: max(76, tileSize.width - 26),
                    fraction: 0.72
                )
            }
        }
    }

    // MARK: Media Preview

    @ViewBuilder
    private var mediaPreview: some View {
        switch gridSize {
        case .w2h1, .w3h1, .w4h1:
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .fill(useBlackIconBackgrounds ? Color.black : kind.accentColor)
                    .frame(width: 34, height: 34)
                    .overlay(
                        Image(systemName: "music.note")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white)
                    )

                VStack(alignment: .leading, spacing: 3.5) {
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.84))
                        .frame(width: gridSize == .w2h1 ? 34 : (gridSize == .w3h1 ? 56 : 86), height: 4)
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.32))
                        .frame(width: gridSize == .w2h1 ? 22 : (gridSize == .w3h1 ? 38 : 54), height: 3)
                }

                Spacer(minLength: 2)

                HStack(spacing: 6) {
                    if gridSize == .w4h1 {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.white.opacity(0.75))
                    }
                    Circle()
                        .fill(Color.white)
                        .frame(width: 22, height: 22)
                        .overlay(
                            Image(systemName: "play.fill")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundColor(.black)
                                .offset(x: 0.5)
                        )
                    if gridSize == .w3h1 || gridSize == .w4h1 {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.white.opacity(0.75))
                    }
                }
            }

        case .w2h2:
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(useBlackIconBackgrounds ? Color.black : kind.accentColor)
                        .frame(width: 34, height: 34)
                        .overlay(
                            Image(systemName: "music.note")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(.white)
                        )

                    Spacer()

                    HStack(spacing: 2) {
                        ForEach([7.0, 12.0, 9.0, 5.0], id: \.self) { h in
                            Capsule(style: .continuous)
                                .fill(kind.accentColor)
                                .frame(width: 2.2, height: h)
                        }
                    }
                }

                Spacer(minLength: 4)

                VStack(alignment: .leading, spacing: 3.5) {
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.86))
                        .frame(width: 68, height: 4.5)
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.34))
                        .frame(width: 44, height: 3)
                }

                Spacer(minLength: 4)

                HStack {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white.opacity(0.78))
                    Spacer()
                    Circle()
                        .fill(Color.white)
                        .frame(width: 24, height: 24)
                        .overlay(
                            Image(systemName: "play.fill")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.black)
                                .offset(x: 0.5)
                        )
                    Spacer()
                    Image(systemName: "forward.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white.opacity(0.78))
                }
            }

        case .w3h2, .w4h2:
            let artDim: CGFloat = gridSize == .w4h2 ? 76 : 62
            HStack(spacing: 11) {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(useBlackIconBackgrounds ? Color.black : kind.accentColor)
                    .frame(width: artDim, height: artDim)
                    .overlay(
                        Image(systemName: "music.note")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundColor(.white)
                    )

                VStack(alignment: .leading, spacing: 0) {
                    Capsule(style: .continuous)
                        .fill(kind.accentColor.opacity(0.75))
                        .frame(width: 28, height: 3)

                    Spacer(minLength: 4)

                    VStack(alignment: .leading, spacing: 4) {
                        Capsule(style: .continuous)
                            .fill(Color.white.opacity(0.86))
                            .frame(width: gridSize == .w4h2 ? 96 : 66, height: 5)
                        Capsule(style: .continuous)
                            .fill(Color.white.opacity(0.34))
                            .frame(width: gridSize == .w4h2 ? 64 : 44, height: 3.5)
                    }

                    Spacer(minLength: 4)

                    HStack(spacing: gridSize == .w4h2 ? 12 : 7) {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white.opacity(0.78))
                        Circle()
                            .fill(Color.white)
                            .frame(width: 24, height: 24)
                            .overlay(
                                Image(systemName: "play.fill")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(.black)
                                    .offset(x: 0.5)
                            )
                        Image(systemName: "forward.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white.opacity(0.78))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

        default:
            Image(systemName: kind.systemImage)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.white)
        }
    }

    // MARK: Connectivity Preview

    @ViewBuilder
    private var connectivityPreview: some View {
        let resolved = ConnectivityControlKind.normalized(
            connectivityItems ?? ConnectivityControlKind.defaultItems(for: gridSize),
            for: gridSize
        )

        switch gridSize {
        case .w1h1:
            let first = resolved.first ?? .wifi
            MiniConnectivityOrb(
                symbol: first.systemImage,
                color: first.accentColor,
                diameter: 32,
                iconSize: 13.5,
                useBlackIconBackgrounds: useBlackIconBackgrounds
            )

        case .w2h1, .w3h1, .w4h1:
            HStack(spacing: resolved.count >= 4 ? 7 : 8) {
                ForEach(resolved) { control in
                    MiniConnectivityOrb(
                        symbol: control.systemImage,
                        color: control.accentColor,
                        diameter: 28,
                        iconSize: 11,
                        useBlackIconBackgrounds: useBlackIconBackgrounds
                    )
                }
            }

        case .w2h2, .w3h2, .w4h2:
            let orbSize: CGFloat = gridSize == .w2h2 ? 32 : 34
            let hSpacing: CGFloat = gridSize == .w2h2 ? 7 : (gridSize == .w3h2 ? 9 : 10)
            let vSpacing: CGFloat = gridSize == .w2h2 ? 7 : 8
            if resolved.count <= 2 {
                HStack(spacing: hSpacing) {
                    ForEach(resolved) { control in
                        MiniConnectivityOrb(
                            symbol: control.systemImage,
                            color: control.accentColor,
                            diameter: orbSize,
                            iconSize: 13,
                            useBlackIconBackgrounds: useBlackIconBackgrounds
                        )
                    }
                }
            } else {
                let topCount = min(gridSize.colSpan, (resolved.count + 1) / 2)
                let topRow = Array(resolved.prefix(topCount))
                let bottomRow = Array(resolved.dropFirst(topCount))

                VStack(spacing: vSpacing) {
                    HStack(spacing: hSpacing) {
                        ForEach(topRow) { control in
                            MiniConnectivityOrb(
                                symbol: control.systemImage,
                                color: control.accentColor,
                                diameter: orbSize,
                                iconSize: 13,
                                useBlackIconBackgrounds: useBlackIconBackgrounds
                            )
                        }
                    }

                    if !bottomRow.isEmpty {
                        HStack(spacing: hSpacing) {
                            ForEach(bottomRow) { control in
                                MiniConnectivityOrb(
                                    symbol: control.systemImage,
                                    color: control.accentColor,
                                    diameter: orbSize,
                                    iconSize: 13,
                                    useBlackIconBackgrounds: useBlackIconBackgrounds
                                )
                            }
                        }
                    }
                }
            }

        default:
            EmptyView()
        }
    }

    // MARK: Battery Preview

    @ViewBuilder
    private var batteryPreview: some View {
        switch gridSize {
        case .w1h1:
            MiniBatteryRing(accentColor: kind.accentColor, diameter: 38, strokeWidth: 3.0, boltSize: 13)

        case .w2h1, .w3h1:
            HStack(spacing: 8) {
                MiniBatteryRing(accentColor: kind.accentColor, diameter: 30, strokeWidth: 2.6, boltSize: 10.5)

                VStack(alignment: .leading, spacing: 1) {
                    Text("%78")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundColor(.white)
                    if gridSize == .w3h1 {
                        Text("Pil Durumu")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.55))
                    }
                }
            }

        case .w2h2, .w3h2:
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    MiniBatteryRing(accentColor: kind.accentColor, diameter: 32, strokeWidth: 2.8, boltSize: 11.5)
                    Spacer()
                    Text("%78")
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                        .foregroundColor(.white)
                }

                Spacer()

                Text(kind.title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)

                Text("Güç & Şarj")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundColor(.white.opacity(0.52))
                    .lineLimit(1)
            }

        default:
            EmptyView()
        }
    }
}
