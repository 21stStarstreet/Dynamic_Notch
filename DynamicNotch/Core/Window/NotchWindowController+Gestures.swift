// NotchWindowController+Gestures.swift
// DynamicNotch / Core / Window
//
// 2-Finger Trackpad Gesture & Horizontal Scroll View Wheel Handling.

import AppKit

extension NotchWindowController {

    // MARK: - 2-Finger Trackpad Gesture & Scroll View Handling

    private func effectiveLocationInWindow(for event: NSEvent) -> NSPoint {
        if let eventWindow = event.window, eventWindow == self.window {
            return event.locationInWindow
        }
        return window.convertPoint(fromScreen: NSEvent.mouseLocation)
    }

    private func findScrollView(at locationInWindow: NSPoint, in view: NSView) -> NSScrollView? {
        let localPoint = view.convert(locationInWindow, from: nil)
        guard view.bounds.contains(localPoint) else { return nil }

        for sub in view.subviews.reversed() {
            if let found = findScrollView(at: locationInWindow, in: sub) {
                return found
            }
        }

        if let scrollView = view as? NSScrollView {
            return scrollView
        }

        return nil
    }

    private func isCursorOverScrollableContent(at locationInWindow: NSPoint, isHorizontal: Bool) -> Bool {
        guard let contentView = window.contentView else { return false }
        guard let scrollView = findScrollView(at: locationInWindow, in: contentView) else { return false }

        if isHorizontal {
            let docW = scrollView.documentView?.frame.width ?? 0
            let clipW = scrollView.contentView.frame.width
            // If the document content is wider than the visible clip area, horizontal scrolling is active
            return scrollView.hasHorizontalScroller || docW > (clipW + 2.0)
        } else {
            let docH = scrollView.documentView?.frame.height ?? 0
            let clipH = scrollView.contentView.frame.height
            return scrollView.hasVerticalScroller || docH > (clipH + 2.0)
        }
    }

    @discardableResult
    func handleMouseWheelOnHorizontalScrollView(_ event: NSEvent) -> Bool {
        guard isWindowExpanded, event.type == .scrollWheel else { return false }
        guard let contentView = window.contentView else { return false }

        let loc = effectiveLocationInWindow(for: event)
        guard let scrollView = findScrollView(at: loc, in: contentView) else { return false }

        let docW = scrollView.documentView?.frame.width ?? 0
        let clipW = scrollView.contentView.frame.width
        let docH = scrollView.documentView?.frame.height ?? 0
        let clipH = scrollView.contentView.frame.height

        let canScrollHorizontally = scrollView.hasHorizontalScroller || docW > (clipW + 2.0)
        let canScrollVertically = scrollView.hasVerticalScroller || docH > (clipH + 2.0)

        // Only handle horizontal-only scroll views (e.g. Clipboard carousel, Shelf items)
        guard canScrollHorizontally && !canScrollVertically else { return false }

        // If the event already has significant horizontal travel (e.g. trackpad 2-finger horizontal swipe
        // or dedicated horizontal thumb wheel), let native AppKit/SwiftUI handle it
        if abs(event.scrollingDeltaX) > 0.5 || abs(event.deltaX) > 0.5 {
            return false
        }

        // Must have vertical scroll wheel activity
        guard abs(event.scrollingDeltaY) > 0.01 || abs(event.deltaY) > 0.01 else {
            return false
        }

        let clipView = scrollView.contentView
        guard let docView = scrollView.documentView else { return false }

        let maxScrollX = max(0.0, docView.frame.width - clipView.bounds.width)
        guard maxScrollX > 0 else { return true }

        let rawDelta: CGFloat
        if event.hasPreciseScrollingDeltas {
            rawDelta = event.scrollingDeltaY
        } else if abs(event.scrollingDeltaY) > 0.1 {
            rawDelta = event.scrollingDeltaY * 2.5
        } else {
            rawDelta = event.deltaY * 36.0
        }

        let currentX = clipView.bounds.origin.x
        let targetX = min(max(0.0, currentX - rawDelta), maxScrollX)

        if abs(targetX - currentX) > 0.01 {
            clipView.scroll(to: NSPoint(x: targetX, y: clipView.bounds.origin.y))
            scrollView.reflectScrolledClipView(clipView)
            NotificationCenter.default.post(name: NSView.boundsDidChangeNotification, object: clipView)
        }

        return true
    }

    func handleScrollOrSwipeEvent(_ event: NSEvent) {
        guard event.timestamp != lastProcessedEventTimestamp else { return }
        lastProcessedEventTimestamp = event.timestamp

        guard let vm = viewModel, vm.isExpanded else {
            accumulatedScrollX = 0.0
            accumulatedScrollY = 0.0
            isHorizontalSwipeTriggered = false
            return
        }

        // Dedicated 3-finger system swipe gesture always works unless actively scrubbing or inside an interactive card
        if event.type == .swipe {
            guard !vm.isInteractingWithControl && !vm.isHoveringSlider else { return }
            if event.deltaX < 0 && vm.canSwipeToSquareMenu {
                vm.switchToSquareMenu(isUserGesture: true)
            } else if event.deltaX > 0 && vm.displayedContent == .emptySquareMenu && !ControlCenterManager.shared.isBusyEditing {
                vm.restoreFromSquareMenu()
            }
            return
        }

        guard event.type == .scrollWheel else { return }

        // 1. If user is currently dragging or hovering a slider/control, suppress all card-level gesture switching
        guard !vm.isInteractingWithControl && !vm.isHoveringSlider else {
            accumulatedScrollX = 0.0
            accumulatedScrollY = 0.0
            isHorizontalSwipeTriggered = false
            return
        }

        // 2. SHIELD ALL INTERACTIVE UTILITY CARDS & ACTIVE CANVAS/SCROLL VIEWS:
        // Dedicated interactive utility cards (Clipboard, Scribble, Shelf, Notes, Reminders, Drives, etc.)
        // require focused interaction and must NEVER be interrupted by accidental swipe/scroll navigation!
        guard vm.canSwipeToSquareMenu || vm.displayedContent == .emptySquareMenu else {
            accumulatedScrollX = 0.0
            accumulatedScrollY = 0.0
            isHorizontalSwipeTriggered = false
            return
        }

        // 3. Check if the cursor is directly over an active horizontal scroll view (e.g. Clipboard carousel, Shelf strip)
        // If so, the scroll wheel event belongs entirely to the scroll view, NOT to the card navigation!
        let loc = effectiveLocationInWindow(for: event)
        if isCursorOverScrollableContent(at: loc, isHorizontal: true) {
            accumulatedScrollX = 0.0
            accumulatedScrollY = 0.0
            isHorizontalSwipeTriggered = false
            return
        }

        if event.phase == .began {
            accumulatedScrollX = 0.0
            accumulatedScrollY = 0.0
            isHorizontalSwipeTriggered = false
        }

        // Ignore inertial momentum tail events after fingers leave the trackpad
        guard event.momentumPhase == [] else { return }

        if event.phase == .changed || event.phase == .began || (event.phase == [] && event.hasPreciseScrollingDeltas) {
            accumulatedScrollX += event.scrollingDeltaX
            accumulatedScrollY += event.scrollingDeltaY

            guard !isHorizontalSwipeTriggered else { return }

            let absX = abs(accumulatedScrollX)
            let absY = abs(accumulatedScrollY)
            let threshold: CGFloat = 48.0

            // Require clear horizontal dominance: horizontal travel must be at least 1.4× vertical travel
            if absX > threshold && absX > (absY * 1.40) {
                // In macOS Natural Scrolling (system default):
                // Swiping fingers left on trackpad produces scrollingDeltaX < 0.
                // In Inverted Scrolling:
                // Swiping fingers left produces scrollingDeltaX > 0.
                let isLeftSwipe = event.isDirectionInvertedFromDevice ? (accumulatedScrollX < 0) : (accumulatedScrollX > 0)
                let isRightSwipe = event.isDirectionInvertedFromDevice ? (accumulatedScrollX > 0) : (accumulatedScrollX < 0)

                if isLeftSwipe && vm.canSwipeToSquareMenu {
                    isHorizontalSwipeTriggered = true
                    vm.switchToSquareMenu(isUserGesture: true)
                } else if isRightSwipe && vm.displayedContent == .emptySquareMenu && !ControlCenterManager.shared.isBusyEditing {
                    isHorizontalSwipeTriggered = true
                    vm.restoreFromSquareMenu()
                }
            }
        }

        if event.phase == .ended || event.phase == .cancelled {
            accumulatedScrollX = 0.0
            accumulatedScrollY = 0.0
            isHorizontalSwipeTriggered = false
        }
    }
}
