// FocusAlertView.swift
// DynamicNotch / Features / Focus

import SwiftUI

struct FocusAlertView: View {
    let isActive: Bool

    private var accentColor: Color {
        isActive ? .indigo : .gray
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                Circle()
                    .fill(accentColor.opacity(0.22))
                    .frame(width: 34, height: 34)

                Image(systemName: isActive ? "moon.fill" : "moon")
                    .font(.system(size: 17.5, weight: .semibold))
                    .foregroundColor(accentColor)
            }

            VStack(alignment: .leading, spacing: 1.5) {
                Text("Rahatsız Etmeyin")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)

                Text(isActive ? "Odak modu etkin" : "Odak modu kapatıldı")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(isActive ? .indigo.opacity(0.95) : .white.opacity(0.55))
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
    }
}
