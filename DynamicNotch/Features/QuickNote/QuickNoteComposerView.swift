// QuickNoteComposerView.swift
// DynamicNotch / Features / QuickNote
//
// Apple-grade Quick Note composer engineered with Apple Human Interface Guidelines.
// Features:
// • Direct, instantaneous first-responder keyboard focus on open.
// • Custom AppKit NSTextView backing for zero-latency typing, auto-wrap, and caret styling.
// • Global keyboard orchestration:
//   - Cmd + Return (⌘↵) -> Saves note to Apple Notes.
//   - Escape (esc) -> Dismisses composer smoothly.
// • Liquid Glass Action Buttons with Specular Crest, Apple Notes gold gradient,
//   and tactile micro-press spring dynamics.

import SwiftUI
import AppKit

struct QuickNoteComposerView: View {

    let onSave: (String) -> Void
    let onDismiss: () -> Void
    var onSetKeyFocus: ((Bool) -> Void)? = nil

    @State private var text: String = ""
    @State private var isSaving: Bool = false

    // Exact Apple Notes Brand Gold / Amber Palettes
    private let notesAmberStart = Color(red: 0.98, green: 0.76, blue: 0.28) // #FAB247
    private let notesAmberEnd   = Color(red: 0.86, green: 0.54, blue: 0.10) // #DB8A1A

    private var isTurkish: Bool {
        Locale.current.language.languageCode?.identifier.hasPrefix("tr") == true
    }

    private var canSave: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSaving
    }

    var body: some View {
        VStack(spacing: 9) {

            // MARK: - Header (Icon, Title, Shortcut Hint & Close)
            HStack(alignment: .center, spacing: 8) {
                // Apple Notes Squircle Icon
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [notesAmberStart, notesAmberEnd],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 22, height: 22)
                        .shadow(color: notesAmberStart.opacity(0.30), radius: 3, y: 1)

                    Image(systemName: "note.text")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                }

                // Header Title
                Text(isTurkish ? "Hızlı Not" : "Quick Note")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white.opacity(0.92))

                Spacer(minLength: 4)

                // Shortcut Hint: ⌘↵ save (identically styled to "esc cancel" in footer)
                HStack(spacing: 4) {
                    HStack(spacing: 2) {
                        Text("⌘")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        Text("↵")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                    }
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.white.opacity(0.07))
                    )

                    Text(isTurkish ? "kaydet" : "save")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.white.opacity(0.40))
                }
                .foregroundColor(.white.opacity(0.40))
            }
            .padding(.horizontal, 4)

            // MARK: - Editor Canvas
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white.opacity(0.04))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.12), Color.white.opacity(0.04)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 1
                            )
                    )

                NotchKeyInterceptingTextEditor(
                    text: $text,
                    placeholder: isTurkish ? "Bir not yazın..." : "Write a note...",
                    caretColor: NSColor(red: 0.98, green: 0.76, blue: 0.28, alpha: 1.0),
                    commitOnPlainReturn: false,
                    onCommit: {
                        commitSave()
                    },
                    onCancel: {
                        dismissComposer()
                    }
                )
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
            }
            .frame(height: 62)
            .onHover { hovering in
                NotchViewModel.shared?.setHoveringInteractiveScrollZone(hovering)
            }

            // MARK: - Footer Actions Row
            HStack(alignment: .center, spacing: 8) {
                // Secondary Shortcut Hint (Esc)
                HStack(spacing: 4) {
                    Text("esc")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1.5)
                        .background(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(Color.white.opacity(0.07))
                        )

                    Text(isTurkish ? "vazgeç" : "cancel")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.white.opacity(0.40))
                }
                .foregroundColor(.white.opacity(0.40))

                Spacer(minLength: 8)

                // 1. Cancel Button
                AppleTintedCapsuleButton(
                    title: isTurkish ? "Vazgeç" : "Cancel",
                    role: .neutral,
                    size: .mini,
                    fillsWidth: false
                ) {
                    dismissComposer()
                }

                // 2. Borderless Tinted Save Button (Apple Notes Amber)
                AppleTintedCapsuleButton(
                    title: isTurkish ? "Kaydet" : "Save",
                    systemImage: "checkmark",
                    role: .custom(notesAmberStart),
                    size: .mini,
                    fillsWidth: false,
                    isLoading: isSaving,
                    isDisabled: !canSave
                ) {
                    commitSave()
                }
            }
            .frame(height: 28)
            .padding(.horizontal, 4)
        }
        .frame(height: 130)
        .onAppear {
            onSetKeyFocus?(true)
        }
        .onDisappear {
            NotchViewModel.shared?.setHoveringInteractiveScrollZone(false)
            onSetKeyFocus?(false)
        }
    }

    private func commitSave() {
        guard canSave else { return }
        isSaving = true
        onSave(text)
    }

    private func dismissComposer() {
        onSetKeyFocus?(false)
        onDismiss()
    }
}
