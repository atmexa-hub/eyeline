import AppKit
import SwiftUI

struct ScriptTextEditor: NSViewRepresentable {
    @Binding var text: String
    var scrollToken: Int
    var scrollUTF16: Int
    var selectionToken: Int
    var selectionUTF16: Int
    var fontSize: CGFloat = 16
    var onSelection: (Int) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let textView = EditorTextView()
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = true
        textView.isContinuousSpellCheckingEnabled = true
        textView.isGrammarCheckingEnabled = true
        textView.usesFindBar = true
        textView.isEditable = true
        textView.isSelectable = true
        textView.drawsBackground = false
        textView.textColor = .labelColor
        textView.insertionPointColor = .labelColor
        textView.font = .systemFont(ofSize: fontSize, weight: .regular)
        textView.textContainerInset = NSSize(width: 18, height: 16)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.delegate = context.coordinator
        textView.string = text

        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.documentView = textView
        scroll.autohidesScrollers = true
        context.coordinator.textView = textView
        return scroll
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? EditorTextView else { return }
        context.coordinator.parent = self
        if textView.string != text {
            let selection = textView.selectedRanges
            textView.string = text
            if context.coordinator.lastSelectionToken == selectionToken {
                textView.selectedRanges = selection
            }
        }
        if context.coordinator.lastScrollToken != scrollToken {
            let length = (text as NSString).length
            let range = NSRange(location: min(max(0, scrollUTF16), length), length: 0)
            textView.setSelectedRange(range)
            textView.scrollRangeToVisible(range)
            context.coordinator.lastScrollToken = scrollToken
        }
        let font = NSFont.systemFont(ofSize: fontSize, weight: .regular)
        if textView.font?.pointSize != fontSize {
            textView.font = font
        }
        if context.coordinator.lastSelectionToken != selectionToken {
            let length = (text as NSString).length
            let range = NSRange(location: min(max(0, selectionUTF16), length), length: 0)
            textView.setSelectedRange(range)
            context.coordinator.lastSelectionToken = selectionToken
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: ScriptTextEditor
        weak var textView: EditorTextView?
        var lastScrollToken = 0
        var lastSelectionToken = 0

        init(parent: ScriptTextEditor) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            let value = textView.string
            if parent.text != value {
                parent.text = value
            }
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            parent.onSelection(textView.selectedRange().location)
        }

        func textView(_ view: NSTextView, menu: NSMenu, for event: NSEvent, at charIndex: Int) -> NSMenu? {
            if menu.items.first?.title != "Insert Divider" {
                let item = NSMenuItem(title: "Insert Divider", action: #selector(insertDivider(_:)), keyEquivalent: "")
                item.target = self
                menu.insertItem(item, at: 0)
                menu.insertItem(.separator(), at: 1)
            }
            return menu
        }

        @objc nonisolated func insertDivider(_ sender: Any?) {
            MainActor.assumeIsolated {
                let location = self.textView?.selectedRange().location ?? self.parent.selectionUTF16
                self.parent.onSelection(location)
                AppModel.shared.scripts.insertDivider()
            }
        }
    }
}

final class EditorTextView: NSTextView {
    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = super.menu(for: event) ?? NSMenu()
        return menu
    }
}
