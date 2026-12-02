// NotchKeyInterceptingTextEditor.swift
// DynamicNotch / UI / Components
//
// Shared AppKit NSTextView representable with immediate keyboard focus,
// custom caret color, editing shortcuts, Escape dismiss, and configurable Return commit.

import SwiftUI
import AppKit

struct NotchKeyInterceptingTextEditor: NSViewRepresentable {

    @Binding var text: String
    var placeholder: String
    var caretColor: NSColor
    var commitOnPlainReturn: Bool = false
    var onCommit: () -> Void
    var onCancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = false
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true

        let textView = KeyInterceptingTextView()
        textView.delegate = context.coordinator
        textView.drawsBackground = false
        textView.backgroundColor = .clear
        textView.textColor = .white
        textView.font = NSFont.systemFont(ofSize: 13, weight: .regular)
        textView.insertionPointColor = caretColor
        textView.isRichText = false
        textView.allowsUndo = true
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainerInset = NSSize(width: 0, height: 2)

        textView.placeholderString = placeholder
        textView.commitOnPlainReturn = commitOnPlainReturn
        textView.onCommit = onCommit
        textView.onCancel = onCancel

        scrollView.documentView = textView
        context.coordinator.textView = textView

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            textView.window?.makeFirstResponder(textView)
        }

        return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = nsView.documentView as? KeyInterceptingTextView else { return }
        if textView.string != text {
            textView.string = text
        }
        textView.insertionPointColor = caretColor
        textView.placeholderString = placeholder
        textView.commitOnPlainReturn = commitOnPlainReturn
        textView.onCommit = onCommit
        textView.onCancel = onCancel
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: NotchKeyInterceptingTextEditor
        weak var textView: KeyInterceptingTextView?

        init(_ parent: NotchKeyInterceptingTextEditor) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard let tv = notification.object as? NSTextView else { return }
            parent.text = tv.string
        }
    }
}

final class KeyInterceptingTextView: NSTextView {

    var placeholderString: String = ""
    var commitOnPlainReturn: Bool = false
    var onCommit: (() -> Void)?
    var onCancel: (() -> Void)?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.keyCode == 36 || event.keyCode == 76 {
            if event.modifierFlags.contains(.command) {
                onCommit?()
                return true
            }
            if commitOnPlainReturn && !event.modifierFlags.contains(.shift) {
                onCommit?()
                return true
            }
        }

        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        if flags == .command {
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "a":
                selectAll(nil)
                return true
            case "c":
                copy(nil)
                return true
            case "v":
                paste(nil)
                return true
            case "x":
                cut(nil)
                return true
            case "z":
                undoManager?.undo()
                return true
            default:
                break
            }
        } else if flags == [.command, .shift] {
            if event.charactersIgnoringModifiers?.lowercased() == "z" {
                undoManager?.redo()
                return true
            }
        }

        return super.performKeyEquivalent(with: event)
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            onCancel?()
            return
        }

        super.keyDown(with: event)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        if string.isEmpty && !placeholderString.isEmpty {
            let attributes: [NSAttributedString.Key: Any] = [
                .font: font ?? NSFont.systemFont(ofSize: 13, weight: .regular),
                .foregroundColor: NSColor(white: 1.0, alpha: 0.35)
            ]
            let origin = NSPoint(x: 0, y: textContainerInset.height)
            (placeholderString as NSString).draw(at: origin, withAttributes: attributes)
        }
    }
}
