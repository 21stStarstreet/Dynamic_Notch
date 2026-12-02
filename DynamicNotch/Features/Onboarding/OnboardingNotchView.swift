// OnboardingNotchView.swift
// DynamicNotch / Features / Onboarding / Views
//
// Apple-grade multi-step onboarding presentation hosted directly inside
// the DynamicNotch window. Features fluid typography, liquid glass buttons,
// page indicators, and non-blocking spring transitions.

import SwiftUI

struct OnboardingNotchView: View {
    let step: OnboardingStep
    let onStepChange: (OnboardingStep) -> Void
    let onFinish: () -> Void

    @Environment(\.openURL) private var openURL
    @State private var isShortcutsAllCompleted: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)

            // Content Area
            Group {
                switch step {
                case .welcome:
                    welcomeContent
                case .shortcuts:
                    InteractiveShortcutTrainerView(
                        onProceed: {
                            handlePrimaryAction()
                        },
                        onAllCompletedChanged: { completed in
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                isShortcutsAllCompleted = completed
                            }
                        }
                    )
                case .permissions, .support, .community:
                    detailContent(for: step)
                }
            }
            .transition(.asymmetric(
                insertion: .opacity.combined(with: .scale(scale: 0.96)),
                removal: .opacity.combined(with: .scale(scale: 1.04))
            ))
            .id(step)

            Spacer(minLength: 8)

            // Bottom Navigation & Actions Row
            if !(step == .shortcuts && isShortcutsAllCompleted) {
                bottomActionBar
            } else {
                HStack {
                    Spacer()
                    paginationDots
                    Spacer()
                }
                .frame(height: 32)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Step 1: Welcome Banner

    private var welcomeContent: some View {
        VStack(spacing: 8) {
            WelcomeAnimatedTextView(isSingleRound: false)

            Text(step.subtitle)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundColor(.white.opacity(0.85))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .lineSpacing(2.0)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 10)
        }
    }

    // MARK: - Steps 2, 3, 4: Rich Feature Presentation

    private func detailContent(for currentStep: OnboardingStep) -> some View {
        HStack(alignment: .center, spacing: 16) {
            OnboardingBadgeView(step: currentStep)

            VStack(alignment: .leading, spacing: 4) {
                Text(currentStep.title)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .lineLimit(1)

                Text(currentStep.subtitle)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.white.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(2.0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
    }

    // MARK: - Bottom Action Bar & Navigation

    private var bottomActionBar: some View {
        HStack(alignment: .center, spacing: 0) {
            // Secondary Action (Geç / Atla / Ayarları Aç / Telegram'a Katıl)
            if let secTitle = step.secondaryButtonTitle {
                AppleTintedCapsuleButton(
                    title: secTitle,
                    role: .neutral,
                    size: .compact,
                    fillsWidth: false
                ) {
                    handleSecondaryAction()
                }
            }

            Spacer()

            // Apple Pagination Dots
            paginationDots

            Spacer()

            // Primary Action (Sürdür / İzinlere Geç / Başla)
            AppleTintedCapsuleButton(
                title: step.primaryButtonTitle,
                trailingSystemImage: step != .community ? "arrow.right" : "checkmark",
                role: .custom(step.accentColor),
                size: .compact,
                fillsWidth: false
            ) {
                handlePrimaryAction()
            }
        }
    }

    private var paginationDots: some View {
        HStack(spacing: 5) {
            ForEach(OnboardingStep.allCases, id: \.rawValue) { s in
                Capsule()
                    .fill(s == step ? Color.white : Color.white.opacity(0.24))
                    .frame(width: s == step ? 16 : 5, height: 5)
                    .animation(.spring(response: 0.35, dampingFraction: 0.75), value: step)
            }
        }
    }

    // MARK: - Actions

    private func handlePrimaryAction() {
        withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) {
            switch step {
            case .welcome:
                onStepChange(.shortcuts)
            case .shortcuts:
                onStepChange(.permissions)
            case .permissions:
                // Projeyi githubda yıldızlama kısmını kodları silmeden atlamak için:
                // onStepChange(.support)
                onStepChange(.community)
            case .support:
                onStepChange(.community)
            case .community:
                onFinish()
            }
        }
    }

    private func handleSecondaryAction() {
        if step == .welcome {
            onFinish()
        } else if step == .shortcuts {
            withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) {
                onStepChange(.permissions)
            }
        } else if let url = step.secondaryActionURL {
            openURL(url)
        }
    }
}
