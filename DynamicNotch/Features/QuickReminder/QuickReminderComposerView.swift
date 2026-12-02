// QuickReminderComposerView.swift
// DynamicNotch / Features / QuickReminder
//
// Apple-grade Quick Reminder composer engineered with Apple Human Interface Guidelines.
// Features:
// • Iconic Apple Reminders circular checkbox bullet with micro-interaction.
// • Direct, instantaneous first-responder keyboard focus on open.
// • Custom AppKit NSTextView backing for zero-latency typing, auto-wrap, and Reminders blue caret.
// • Smart quick-action chips (Bugün, Yarın, Önemli) for instant date/priority tagging.
// • Global keyboard orchestration:
//   - Return or Cmd + Return (↵ / ⌘↵) -> Saves reminder to Apple Reminders (iCloud).
//   - Escape (esc) -> Dismisses composer smoothly.
// • Liquid Glass Action Buttons with Specular Crest, Reminders blue gradient,
//   and tactile micro-press spring dynamics.

import SwiftUI
import AppKit

struct QuickReminderComposerView: View {

    let onSave: (String, ReminderDueOption, Bool) -> Void
    let onDismiss: () -> Void
    var onSetKeyFocus: ((Bool) -> Void)? = nil

    @State private var text: String = ""
    @State private var selectedDueOption: ReminderDueOption = .none
    @State private var isHighPriority: Bool = false
    @State private var isCheckedVisual: Bool = false
    @State private var isSaving: Bool = false

    // Exact Apple Reminders Brand Palette
    private let remindersBlueStart = Color(red: 0.10, green: 0.52, blue: 1.00) // #1A85FF
    private let remindersBlueEnd   = Color(red: 0.02, green: 0.38, blue: 0.94) // #0561F0
    private let remindersFlagRed   = Color(red: 1.00, green: 0.23, blue: 0.19) // Apple System Red

    private var isTurkish: Bool {
        if let preferred = Locale.preferredLanguages.first, preferred.lowercased().hasPrefix("tr") {
            return true
        }
        if let code = Locale.current.language.languageCode?.identifier, code.lowercased().hasPrefix("tr") {
            return true
        }
        return Locale.current.identifier.lowercased().hasPrefix("tr")
    }

    private var canSave: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSaving
    }

    var body: some View {
        VStack(spacing: 8) {

            // MARK: - Row 1: Header (Icon, Title & ⌘↵ Shortcut Badge)
            HStack(alignment: .center, spacing: 8) {
                // Apple Reminders Squircle Icon
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [remindersBlueStart, remindersBlueEnd],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 22, height: 22)
                        .shadow(color: remindersBlueStart.opacity(0.35), radius: 3, y: 1)

                    Image(systemName: "list.bullet")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                }

                // Header Title
                Text(isTurkish ? "Hızlı Anımsatıcı" : "Quick Reminder")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white.opacity(0.92))

                Spacer(minLength: 4)

                // Shortcut Hint: ⌘↵ save
                HStack(spacing: 3) {
                    HStack(spacing: 1.5) {
                        Text("⌘")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        Text("↵")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                    }
                    .padding(.horizontal, 4.5)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.white.opacity(0.08))
                    )

                    Text(isTurkish ? "kaydet" : "save")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.white.opacity(0.40))
                }
                .foregroundColor(.white.opacity(0.40))
            }
            .padding(.horizontal, 2)

            // MARK: - Row 2: Editor Canvas (Iconic Circle Checkbox + Text Input)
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
                                lineWidth: 0.75
                            )
                    )

                HStack(alignment: .top, spacing: 8) {
                    // Apple Reminders Iconic Circular Bullet Button
                    Button {
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.70)) {
                            isCheckedVisual.toggle()
                        }
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                    } label: {
                        ZStack {
                            Circle()
                                .strokeBorder(
                                    isCheckedVisual ? remindersBlueStart : Color.white.opacity(0.35),
                                    lineWidth: 1.6
                                )
                                .frame(width: 16, height: 16)

                            if isCheckedVisual {
                                Circle()
                                    .fill(remindersBlueStart)
                                    .frame(width: 10, height: 10)
                                    .transition(.scale.combined(with: .opacity))
                            }
                        }
                        .frame(width: 18, height: 18)
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 3)

                    // Text Editor
                    NotchKeyInterceptingTextEditor(
                        text: $text,
                        placeholder: isTurkish ? "Anımsatıcı ekle..." : "Add a reminder...",
                        caretColor: NSColor(red: 0.10, green: 0.52, blue: 1.00, alpha: 1.0),
                        commitOnPlainReturn: true,
                        onCommit: {
                            commitSave()
                        },
                        onCancel: {
                            dismissComposer()
                        }
                    )
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
            }
            .frame(height: 50)
            .onHover { hovering in
                NotchViewModel.shared?.setHoveringInteractiveScrollZone(hovering)
            }

            // MARK: - Row 3: Unified Controls Bar (Chips on Left + Actions on Right)
            HStack(alignment: .center, spacing: 6) {
                // Chip 1: Bugün
                quickChip(
                    title: isTurkish ? "Bugün" : "Today",
                    symbol: "calendar.badge.clock",
                    isSelected: selectedDueOption == .today,
                    accentColor: remindersBlueStart
                ) {
                    withAnimation(.spring(response: 0.22, dampingFraction: 0.78)) {
                        selectedDueOption = (selectedDueOption == .today) ? .none : .today
                    }
                }

                // Chip 2: Yarın
                quickChip(
                    title: isTurkish ? "Yarın" : "Tomorrow",
                    symbol: "sunrise.fill",
                    isSelected: selectedDueOption == .tomorrow,
                    accentColor: remindersBlueStart
                ) {
                    withAnimation(.spring(response: 0.22, dampingFraction: 0.78)) {
                        selectedDueOption = (selectedDueOption == .tomorrow) ? .none : .tomorrow
                    }
                }

                // Chip 3: Önemli (Flag)
                quickChip(
                    title: isTurkish ? "Önemli" : "Flag",
                    symbol: "flag.fill",
                    isSelected: isHighPriority,
                    accentColor: remindersFlagRed
                ) {
                    withAnimation(.spring(response: 0.22, dampingFraction: 0.78)) {
                        isHighPriority.toggle()
                    }
                }

                Spacer(minLength: 6)

                AppleTintedCapsuleButton(
                    title: isTurkish ? "Vazgeç" : "Cancel",
                    role: .neutral,
                    size: .mini,
                    fillsWidth: false
                ) {
                    dismissComposer()
                }
                .help(isTurkish ? "Vazgeç (Esc)" : "Cancel (Esc)")

                AppleTintedCapsuleButton(
                    title: isTurkish ? "Kaydet" : "Save",
                    systemImage: "checkmark",
                    role: .primary,
                    size: .mini,
                    fillsWidth: false,
                    isLoading: isSaving,
                    isDisabled: !canSave
                ) {
                    commitSave()
                }
            }
            .frame(height: 28)
            .padding(.horizontal, 2)
        }
        .frame(height: 116)
        .onAppear {
            onSetKeyFocus?(true)
        }
        .onDisappear {
            NotchViewModel.shared?.setHoveringInteractiveScrollZone(false)
            onSetKeyFocus?(false)
        }
    }

    // MARK: - Quick Chip Component

    private func quickChip(
        title: String,
        symbol: String,
        isSelected: Bool,
        accentColor: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
            action()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 9, weight: .semibold))

                Text(title)
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? accentColor : Color.white.opacity(0.76))
            .padding(.horizontal, 11)
            .frame(height: 26)
            .background(
                Capsule(style: .continuous)
                    .fill(isSelected ? accentColor.opacity(0.24) : Color.white.opacity(0.09))
            )
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Actions

    private func commitSave() {
        guard canSave else { return }
        isSaving = true
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
        onSave(text, selectedDueOption, isHighPriority)
    }

    private func dismissComposer() {
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
        onDismiss()
    }
}
