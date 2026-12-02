// SettingsWindowController.swift
// DynamicNotch / UI / Settings
//
// Manages the standalone macOS Preferences window.

import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController: NSWindowController, NSWindowDelegate {

    private weak var viewModel: NotchViewModel?
    var onWindowClose: (() -> Void)?

    convenience init(viewModel: NotchViewModel? = nil) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 440, height: 635),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "DynamicNotch Ayarları"
        window.contentMinSize = NSSize(width: 440, height: 480)
        window.contentMaxSize = NSSize(width: 440, height: 760)
        let hostingView = NSHostingView(rootView: SettingsView(viewModel: viewModel))
        hostingView.sizingOptions = []
        window.contentView = hostingView
        window.center()
        window.isReleasedWhenClosed = false
        self.init(window: window)
        self.viewModel = viewModel
        window.delegate = self
    }

    func show() {
        if let window, window.contentView == nil {
            let hostingView = NSHostingView(rootView: SettingsView(viewModel: viewModel))
            hostingView.sizingOptions = []
            window.contentView = hostingView
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) {
        window?.contentView = nil
        onWindowClose?()
    }
}
