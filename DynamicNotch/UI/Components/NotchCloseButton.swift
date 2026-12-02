// NotchCloseButton.swift
// DynamicNotch / UI / Components

import SwiftUI

// MARK: - Standard Apple Modal Close Button (Unified Modal Component)

struct NotchCloseButton: View {
    var tooltip: String = "Kapat"
    var action: () -> Void

    var body: some View {
        AppleTintedIconCircleButton(
            systemImage: "xmark",
            role: .neutral,
            diameter: 28,
            iconSize: 10,
            action: action
        )
        .help(tooltip)
    }
}

typealias ModalCloseButton = NotchCloseButton
