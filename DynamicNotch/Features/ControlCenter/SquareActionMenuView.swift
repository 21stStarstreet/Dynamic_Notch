// SquareActionMenuView.swift
// DynamicNotch / Features / ControlCenter

import SwiftUI

// MARK: - Quick Action Menu View (iOS 26 / macOS 26 Liquid Glass Control Center Host)

struct SquareActionMenuView: View {

    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject private var controlCenterManager = ControlCenterManager.shared

    private var metrics: QuickActionMenuMetrics {
        QuickActionMenuGeometryEngine.calculate(screen: ScreenHelper.targetScreen)
    }

    var body: some View {
        ZStack(alignment: .top) {
            if viewModel.isShowingSpacesSubpanel {
                DesktopSpacesSwitcherView(
                    viewModel: viewModel,
                    metrics: metrics,
                    onBack: {
                        withAnimation(.spring(response: 0.42, dampingFraction: 0.66)) {
                            viewModel.isShowingSpacesSubpanel = false
                        }
                    }
                )
                .transition(
                    .asymmetric(
                        insertion: .opacity.combined(with: .scale(scale: 0.94)),
                        removal: .opacity.combined(with: .scale(scale: 0.94))
                    )
                )
            } else {
                ControlCenterGridView(
                    viewModel: viewModel,
                    manager: controlCenterManager,
                    metrics: metrics
                )
                .transition(
                    .asymmetric(
                        insertion: .opacity.combined(with: .scale(scale: 0.96)),
                        removal: .opacity.combined(with: .scale(scale: 0.96))
                    )
                )
            }
        }
        .frame(width: metrics.bodyWidth, height: metrics.totalPanelHeight, alignment: .top)
        .onDisappear {
            viewModel.setKeyFocus(false)
            if controlCenterManager.isBusyEditing {
                controlCenterManager.exitEditMode()
            }
        }
    }
}
