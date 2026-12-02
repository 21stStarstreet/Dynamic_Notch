//
//  CatalogProportionalPreviewTile+Widgets.swift
//  DynamicNotch
//
//  Rich interactive widget previews (Spaces, Keep Awake, Appearance, Downloads, Shortcuts, Calendar, Clipboard, Reminders, Sound, Quick Actions).
//

import SwiftUI

extension CatalogProportionalPreviewTile {

    // MARK: Spaces Preview

    @ViewBuilder
    var spacesPreview: some View {
        switch gridSize {
        case .w3h1, .w4h1:
            let isWide4 = (gridSize == .w4h1)
            HStack(spacing: isWide4 ? 7 : 5) {
                Image(systemName: kind.systemImage)
                    .font(.system(size: isWide4 ? 13 : 12, weight: .semibold))
                    .foregroundColor(.white.opacity(0.74))
                    .frame(width: isWide4 ? 26 : 22, height: 36)

                Rectangle()
                    .fill(Color.white.opacity(0.10))
                    .frame(width: 1, height: 16)

                HStack(spacing: isWide4 ? 5 : 4) {
                    ForEach(1...4, id: \.self) { index in
                        previewSpaceSegment(
                            index: index,
                            isCurrent: index == 1,
                            shape: Capsule(style: .continuous),
                            fontSize: isWide4 ? 12.5 : 11.5
                        )
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 36)
            }

        case .w2h2, .w3h2, .w4h2:
            let isCompactWidth = (gridSize == .w2h2)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: isCompactWidth ? .center : .top, spacing: 0) {
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 4) {
                            Image(systemName: kind.systemImage)
                                .font(.system(size: isCompactWidth ? 9.5 : 10.5, weight: .semibold))
                                .foregroundColor(.white.opacity(0.78))

                            Text("Masaüstüler")
                                .font(.system(size: isCompactWidth ? 9.5 : 11, weight: .semibold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }

                        if !isCompactWidth {
                            Text("Masaüstü 1 · 4 Alan")
                                .font(.system(size: 8.5, weight: .medium))
                                .foregroundColor(.white.opacity(0.45))
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 3)

                    Image(systemName: "chevron.right")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundColor(.white.opacity(0.36))
                        .padding(.top, isCompactWidth ? 0 : 1.5)
                }

                Spacer(minLength: isCompactWidth ? 6 : 8)

                if isCompactWidth {
                    VStack(spacing: 5) {
                        HStack(spacing: 5) {
                            previewSpaceSegment(
                                index: 1,
                                isCurrent: true,
                                shape: RoundedRectangle(cornerRadius: 8.5, style: .continuous),
                                fontSize: 11.5
                            )
                            previewSpaceSegment(
                                index: 2,
                                isCurrent: false,
                                shape: RoundedRectangle(cornerRadius: 8.5, style: .continuous),
                                fontSize: 11.5
                            )
                        }
                        HStack(spacing: 5) {
                            previewSpaceSegment(
                                index: 3,
                                isCurrent: false,
                                shape: RoundedRectangle(cornerRadius: 8.5, style: .continuous),
                                fontSize: 11.5
                            )
                            previewSpaceSegment(
                                index: 4,
                                isCurrent: false,
                                shape: RoundedRectangle(cornerRadius: 8.5, style: .continuous),
                                fontSize: 11.5
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    HStack(spacing: gridSize == .w4h2 ? 6.5 : 5) {
                        ForEach(1...4, id: \.self) { index in
                            previewSpaceSegment(
                                index: index,
                                isCurrent: index == 1,
                                shape: RoundedRectangle(cornerRadius: 10, style: .continuous),
                                fontSize: 13.0
                            )
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                }
            }

        default:
            quickActionPreview
        }
    }

    private func previewSpaceSegment<ShapeType: InsettableShape>(
        index: Int,
        isCurrent: Bool,
        shape: ShapeType,
        fontSize: CGFloat
    ) -> some View {
        previewPillButton(
            title: "\(index)",
            isActive: isCurrent,
            shape: shape,
            fontSize: fontSize
        )
    }

    private func previewPillButton<ShapeType: InsettableShape>(
        icon: String? = nil,
        title: String,
        isActive: Bool,
        shape: ShapeType,
        fontSize: CGFloat
    ) -> some View {
        HStack(spacing: 4) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: max(9, fontSize - 1.5), weight: isActive ? .bold : .semibold))
            }
            Text(title)
                .font(.system(size: fontSize, weight: isActive ? .bold : .semibold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .foregroundColor(isActive ? Color.black.opacity(0.88) : Color.white.opacity(0.76))
        .padding(.horizontal, 5)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            shape.fill(isActive ? Color(white: 0.96) : Color.white.opacity(0.08))
        )
        .overlay(
            Group {
                if !isActive {
                    shape.strokeBorder(Color.white.opacity(0.06), lineWidth: 0.5)
                }
            }
        )
    }

    private func previewHorizontalBar<Content: View>(
        icon: String,
        iconColor: Color? = nil,
        isActive: Bool = false,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let isWide4 = (gridSize == .w4h1)
        return HStack(spacing: isWide4 ? 7 : 5) {
            Image(systemName: icon)
                .font(.system(size: isWide4 ? 13 : 12, weight: .semibold))
                .foregroundColor(isActive ? Color.black.opacity(0.88) : (iconColor ?? .white.opacity(0.76)))
                .frame(width: isWide4 ? 26 : 22, height: 36)
                .background(
                    Capsule(style: .continuous)
                        .fill(isActive ? Color(white: 0.96) : Color.clear)
                )

            Rectangle()
                .fill(Color.white.opacity(0.10))
                .frame(width: 1, height: 16)

            content()
                .frame(maxWidth: .infinity)
                .frame(height: 36)
        }
    }

    private func previewCardHeader(
        icon: String,
        iconColor: Color? = nil,
        title: String,
        subtitle: String?,
        isCompactWidth: Bool,
        trailingIcon: String = "chevron.right"
    ) -> some View {
        HStack(alignment: isCompactWidth ? .center : .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Image(systemName: icon)
                        .font(.system(size: isCompactWidth ? 9.5 : 10.5, weight: .semibold))
                        .foregroundColor(iconColor ?? .white.opacity(0.78))

                    Text(title)
                        .font(.system(size: isCompactWidth ? 9.5 : 11, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                }

                if let subtitle, !isCompactWidth {
                    Text(subtitle)
                        .font(.system(size: 8.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.45))
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 3)

            Image(systemName: trailingIcon)
                .font(.system(size: 8.5, weight: .semibold))
                .foregroundColor(.white.opacity(0.36))
                .padding(.top, isCompactWidth ? 0 : 1.5)
        }
    }

    // MARK: Keep Awake Preview

    @ViewBuilder
    var keepAwakePreview: some View {
        let options = ["30d", "1s", "2s", "∞"]
        switch gridSize {
        case .w3h1, .w4h1:
            previewHorizontalBar(icon: kind.systemImage, isActive: true) {
                HStack(spacing: gridSize == .w4h1 ? 5 : 4) {
                    ForEach(Array(options.enumerated()), id: \.offset) { idx, label in
                        previewPillButton(
                            title: label,
                            isActive: idx == 1,
                            shape: Capsule(style: .continuous),
                            fontSize: 11
                        )
                    }
                }
            }

        case .w2h2, .w3h2:
            let isCompact = (gridSize == .w2h2)
            VStack(alignment: .leading, spacing: 0) {
                previewCardHeader(
                    icon: kind.systemImage,
                    title: "Uyanık Tut",
                    subtitle: "1 sa kaldı",
                    isCompactWidth: isCompact,
                    trailingIcon: "circle.fill"
                )
                Spacer(minLength: isCompact ? 6 : 8)
                if isCompact {
                    VStack(spacing: 5) {
                        HStack(spacing: 5) {
                            previewPillButton(title: "30d", isActive: false, shape: RoundedRectangle(cornerRadius: 8.5, style: .continuous), fontSize: 11)
                            previewPillButton(title: "1s", isActive: true, shape: RoundedRectangle(cornerRadius: 8.5, style: .continuous), fontSize: 11)
                        }
                        HStack(spacing: 5) {
                            previewPillButton(title: "2s", isActive: false, shape: RoundedRectangle(cornerRadius: 8.5, style: .continuous), fontSize: 11)
                            previewPillButton(title: "∞", isActive: false, shape: RoundedRectangle(cornerRadius: 8.5, style: .continuous), fontSize: 11)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    HStack(spacing: 5) {
                        ForEach(Array(options.enumerated()), id: \.offset) { idx, label in
                            previewPillButton(title: label, isActive: idx == 1, shape: RoundedRectangle(cornerRadius: 10, style: .continuous), fontSize: 12)
                        }
                    }
                    .frame(height: 40)
                }
            }

        default:
            quickActionPreview
        }
    }

    // MARK: Appearance Preview

    @ViewBuilder
    var appearancePreview: some View {
        switch gridSize {
        case .w3h1, .w4h1:
            HStack(spacing: 6) {
                previewPillButton(
                    icon: "moon.fill",
                    title: "Koyu Mod",
                    isActive: true,
                    shape: Capsule(style: .continuous),
                    fontSize: 10.5
                )
                previewPillButton(
                    icon: "sun.horizon.fill",
                    title: "Night Shift",
                    isActive: false,
                    shape: Capsule(style: .continuous),
                    fontSize: 10.5
                )
            }
            .frame(height: 36)

        case .w2h2, .w3h2:
            let isCompact = (gridSize == .w2h2)
            VStack(alignment: .leading, spacing: 0) {
                previewCardHeader(
                    icon: kind.systemImage,
                    title: "Görünüm",
                    subtitle: "Koyu Mod Açık",
                    isCompactWidth: isCompact
                )
                Spacer(minLength: isCompact ? 6 : 8)
                HStack(spacing: 5) {
                    previewPillButton(
                        icon: "moon.fill",
                        title: isCompact ? "Koyu" : "Koyu Mod",
                        isActive: true,
                        shape: RoundedRectangle(cornerRadius: 10, style: .continuous),
                        fontSize: isCompact ? 9.5 : 10.5
                    )
                    previewPillButton(
                        icon: "sun.horizon.fill",
                        title: isCompact ? "Shift" : "Night Shift",
                        isActive: false,
                        shape: RoundedRectangle(cornerRadius: 10, style: .continuous),
                        fontSize: isCompact ? 9.5 : 10.5
                    )
                }
                .frame(height: isCompact ? nil : 40)
                .frame(maxHeight: isCompact ? .infinity : 40)
            }

        default:
            quickActionPreview
        }
    }

    // MARK: Downloads Preview

    @ViewBuilder
    var downloadsPreview: some View {
        switch gridSize {
        case .w3h1, .w4h1:
            previewHorizontalBar(icon: kind.systemImage, isActive: true) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Xcode_16.xip")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Spacer()
                        Text("%68")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .foregroundColor(.white.opacity(0.74))
                    }
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.14))
                        Capsule().fill(Color(white: 0.96)).frame(width: gridSize == .w4h1 ? 105 : 68)
                    }
                    .frame(height: 3)
                }
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Capsule(style: .continuous).fill(Color.white.opacity(0.08)))
            }

        case .w2h2, .w3h2, .w4h2:
            let isCompact = (gridSize == .w2h2)
            VStack(alignment: .leading, spacing: 0) {
                previewCardHeader(
                    icon: kind.systemImage,
                    title: "İndirmeler",
                    subtitle: "1 aktif indirme",
                    isCompactWidth: isCompact
                )
                Spacer(minLength: 6)
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text("Arşiv.zip")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Spacer()
                        Text("%68")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .foregroundColor(.white.opacity(0.78))
                    }
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.14))
                        Capsule().fill(Color(white: 0.96)).frame(width: isCompact ? 56 : 92)
                    }
                    .frame(height: 3)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.white.opacity(0.08))
                )
            }

        default:
            quickActionPreview
        }
    }

    // MARK: Shortcuts Preview

    @ViewBuilder
    var shortcutsPreview: some View {
        let customNames = (pinnedShortcuts ?? [])
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let fallbackNames = ["Çalışma", "Temizle", "Yedekle", "Odak", "Plan", "Not"]
        let names = Array((customNames.isEmpty ? fallbackNames : customNames).prefix(gridSize.shortcutMaxItems))

        switch gridSize {
        case .w2h1 where !customNames.isEmpty:
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(useBlackIconBackgrounds ? Color.black : kind.accentColor)
                        .overlay(
                            Circle()
                                .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                        )
                        .frame(width: 32, height: 32)
                    Image(systemName: kind.systemImage)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundColor(.white)
                }

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(kind.title)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(names[0])
                        .font(.system(size: 9, weight: .medium))
                        .foregroundColor(.white.opacity(0.75))
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }

        case .w3h1, .w4h1:
            previewHorizontalBar(icon: kind.systemImage) {
                HStack(spacing: 4) {
                    ForEach(Array(names.enumerated()), id: \.offset) { idx, label in
                        previewPillButton(
                            icon: "play.fill",
                            title: label,
                            isActive: idx == 0,
                            shape: Capsule(style: .continuous),
                            fontSize: 10
                        )
                    }
                }
            }

        case .w2h2, .w3h2, .w4h2:
            let isCompact = (gridSize == .w2h2)
            let cols = isCompact ? 2 : 3
            VStack(alignment: .leading, spacing: 0) {
                previewCardHeader(
                    icon: kind.systemImage,
                    title: "Kestirmeler",
                    subtitle: customNames.isEmpty ? "\(names.count) Kestirme" : "Özel · \(names.count) Kestirme",
                    isCompactWidth: isCompact
                )
                Spacer(minLength: 6)

                if names.count <= cols {
                    HStack(spacing: 5) {
                        ForEach(Array(names.enumerated()), id: \.offset) { idx, label in
                            previewPillButton(
                                icon: "play.fill",
                                title: label,
                                isActive: idx == 0,
                                shape: RoundedRectangle(cornerRadius: 8.5, style: .continuous),
                                fontSize: 9.5
                            )
                        }
                    }
                    .frame(height: 32)
                } else {
                    let topCount = Int(ceil(Double(names.count) / 2.0))
                    let top = Array(names.prefix(topCount))
                    let bottom = Array(names.dropFirst(topCount))
                    VStack(spacing: 5) {
                        HStack(spacing: 5) {
                            ForEach(Array(top.enumerated()), id: \.offset) { idx, label in
                                previewPillButton(
                                    icon: "play.fill",
                                    title: label,
                                    isActive: idx == 0,
                                    shape: RoundedRectangle(cornerRadius: 8.5, style: .continuous),
                                    fontSize: 9.5
                                )
                            }
                        }
                        HStack(spacing: 5) {
                            ForEach(Array(bottom.enumerated()), id: \.offset) { _, label in
                                previewPillButton(
                                    icon: "play.fill",
                                    title: label,
                                    isActive: false,
                                    shape: RoundedRectangle(cornerRadius: 8.5, style: .continuous),
                                    fontSize: 9.5
                                )
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }

        default:
            quickActionPreview
        }
    }

    // MARK: Calendar, Clipboard, Reminders & Sound Previews

    @ViewBuilder
    var calendarPreview: some View {
        switch gridSize {
        case .w3h1, .w4h1:
            previewHorizontalBar(icon: kind.systemImage, iconColor: kind.accentColor) {
                HStack(spacing: 5) {
                    HStack(spacing: 5) {
                        Capsule().fill(Color.blue).frame(width: 2.5, height: 18)
                        Text("Tasarım Toplantısı")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Capsule(style: .continuous).fill(Color.white.opacity(0.08)))

                    previewPillButton(title: "Katıl", isActive: true, shape: Capsule(style: .continuous), fontSize: 10)
                        .frame(width: 46)
                }
            }

        case .w2h2, .w3h2, .w4h2:
            let isCompact = (gridSize == .w2h2)
            VStack(alignment: .leading, spacing: 0) {
                previewCardHeader(
                    icon: kind.systemImage,
                    iconColor: kind.accentColor,
                    title: "Takvim",
                    subtitle: "2 planlı",
                    isCompactWidth: isCompact
                )
                Spacer(minLength: 6)
                HStack(spacing: 5) {
                    HStack(spacing: 6) {
                        Capsule().fill(Color.blue).frame(width: 2.5, height: 22)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Ekip Toplantısı")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            Text("14:00")
                                .font(.system(size: 8.5, weight: .medium))
                                .foregroundColor(.white.opacity(0.5))
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 8)
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.08)))

                    if !isCompact {
                        previewPillButton(title: "Katıl", isActive: true, shape: RoundedRectangle(cornerRadius: 10, style: .continuous), fontSize: 10.5)
                            .frame(width: 46, height: 40)
                    }
                }
            }

        default:
            quickActionPreview
        }
    }

    @ViewBuilder
    var clipboardPreview: some View {
        switch gridSize {
        case .w3h1, .w4h1:
            previewHorizontalBar(icon: kind.systemImage) {
                previewPillButton(icon: "doc.text.fill", title: "https://apple.com", isActive: false, shape: Capsule(style: .continuous), fontSize: 10.5)
            }

        case .w2h2, .w3h2, .w4h2:
            let isCompact = (gridSize == .w2h2)
            VStack(alignment: .leading, spacing: 0) {
                previewCardHeader(icon: kind.systemImage, title: "Pano", subtitle: "4 öğe", isCompactWidth: isCompact)
                Spacer(minLength: 6)
                VStack(spacing: 5) {
                    previewPillButton(icon: "doc.text.fill", title: "Not taslağı...", isActive: false, shape: RoundedRectangle(cornerRadius: 8.5, style: .continuous), fontSize: 9.5)
                    previewPillButton(icon: "link", title: "apple.com/tr", isActive: false, shape: RoundedRectangle(cornerRadius: 8.5, style: .continuous), fontSize: 9.5)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

        default:
            quickActionPreview
        }
    }

    @ViewBuilder
    var remindersPreview: some View {
        switch gridSize {
        case .w3h1, .w4h1:
            previewHorizontalBar(icon: kind.systemImage) {
                HStack(spacing: 6) {
                    Circle().strokeBorder(Color.white.opacity(0.45), lineWidth: 1.2).frame(width: 12, height: 12)
                    Text("Sunumu gözden geçir")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 9)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Capsule(style: .continuous).fill(Color.white.opacity(0.08)))
            }

        case .w2h2, .w3h2, .w4h2:
            let isCompact = (gridSize == .w2h2)
            VStack(alignment: .leading, spacing: 0) {
                previewCardHeader(icon: kind.systemImage, title: "Anımsatıcılar", subtitle: "2 bekliyor", isCompactWidth: isCompact, trailingIcon: "plus")
                Spacer(minLength: 6)
                VStack(spacing: 5) {
                    previewPillButton(icon: "circle", title: "Sunum", isActive: false, shape: RoundedRectangle(cornerRadius: 8.5, style: .continuous), fontSize: 9.5)
                    previewPillButton(icon: "circle", title: "E-posta", isActive: false, shape: RoundedRectangle(cornerRadius: 8.5, style: .continuous), fontSize: 9.5)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

        default:
            quickActionPreview
        }
    }

    @ViewBuilder
    var soundPreview: some View {
        switch gridSize {
        case .w3h1, .w4h1:
            previewHorizontalBar(icon: kind.systemImage) {
                HStack(spacing: 5) {
                    previewPillButton(icon: "airpodspro", title: "AirPods Pro", isActive: true, shape: Capsule(style: .continuous), fontSize: 10)
                    previewPillButton(icon: "laptopcomputer", title: "Hoparlör", isActive: false, shape: Capsule(style: .continuous), fontSize: 10)
                }
            }

        case .w2h2, .w3h2, .w4h2:
            let isCompact = (gridSize == .w2h2)
            VStack(alignment: .leading, spacing: 0) {
                previewCardHeader(icon: kind.systemImage, title: "AirPods Pro", subtitle: "S:%85 · Sğ:%85", isCompactWidth: isCompact)
                Spacer(minLength: 6)
                VStack(spacing: 5) {
                    previewPillButton(icon: "airpodspro", title: "AirPods Pro", isActive: true, shape: RoundedRectangle(cornerRadius: 8.5, style: .continuous), fontSize: 9.5)
                    previewPillButton(icon: "laptopcomputer", title: "MacBook Pro", isActive: false, shape: RoundedRectangle(cornerRadius: 8.5, style: .continuous), fontSize: 9.5)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

        default:
            quickActionPreview
        }
    }

    // MARK: Quick Actions Preview

    @ViewBuilder
    var quickActionPreview: some View {
        switch gridSize {
        case .w1h1:
            Image(systemName: kind.systemImage)
                .font(.system(size: 19, weight: .semibold))
                .foregroundColor(.white)

        case .w2h1, .w3h1, .w4h1:
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(useBlackIconBackgrounds ? Color.black : kind.accentColor)
                        .overlay(
                            Circle()
                                .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                        )
                        .frame(width: 32, height: 32)
                    Image(systemName: kind.systemImage)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundColor(.white)
                }

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(kind.title)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)

                    if gridSize == .w3h1 || gridSize == .w4h1 {
                        Text(kind.subtitle)
                            .font(.system(size: 9, weight: .regular))
                            .foregroundColor(.white.opacity(0.50))
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 0)
            }

        case .w2h2, .w3h2, .w4h2:
            VStack(alignment: .leading, spacing: 0) {
                ZStack {
                    Circle()
                        .fill(useBlackIconBackgrounds ? Color.black : kind.accentColor)
                        .overlay(
                            Circle()
                                .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                        )
                        .frame(width: 34, height: 34)
                    Image(systemName: kind.systemImage)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundColor(.white)
                }

                Spacer(minLength: 4)

                Text(kind.title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)

                Text(kind.subtitle)
                    .font(.system(size: 9.5, weight: .regular))
                    .foregroundColor(.white.opacity(0.50))
                    .lineLimit(gridSize == .w2h2 ? 1 : 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

        default:
            EmptyView()
        }
    }
}
