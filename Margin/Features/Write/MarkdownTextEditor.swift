import SwiftUI
import UIKit

/// Bridges the UITextView so the formatting bar can act on the current selection.
@Observable
@MainActor
final class EditorController {
    @ObservationIgnored weak var textView: UITextView?
    @ObservationIgnored var onTextChange: ((String) -> Void)?
    var isBodyFocused = false

    /// Wraps the selection (or a placeholder) with markers, e.g. ** for bold.
    func wrap(_ prefix: String, _ suffix: String, placeholder: String) {
        guard let tv = textView else { return }
        let range = tv.selectedRange
        let ns = tv.text as NSString
        let selected = range.length > 0 ? ns.substring(with: range) : placeholder
        let replacement = prefix + selected + suffix
        replace(range, with: replacement,
                select: NSRange(location: range.location + (prefix as NSString).length,
                                length: (selected as NSString).length))
    }

    /// Toggles a block prefix (heading, quote, list) on the current line.
    func toggleLinePrefix(_ prefix: String) {
        guard let tv = textView else { return }
        let ns = tv.text as NSString
        let lineRange = ns.lineRange(for: NSRange(location: tv.selectedRange.location, length: 0))
        var line = ns.substring(with: lineRange)
        let hadNewline = line.hasSuffix("\n")
        if hadNewline { line.removeLast() }

        var hadSame = false
        for known in ["### ", "## ", "# ", "> ", "- ", "1. "] where line.hasPrefix(known) {
            hadSame = known == prefix
            line.removeFirst(known.count)
            break
        }
        let newLine = (hadSame ? line : prefix + line) + (hadNewline ? "\n" : "")
        let caret = lineRange.location + (newLine as NSString).length - (hadNewline ? 1 : 0)
        replace(lineRange, with: newLine, select: NSRange(location: caret, length: 0))
    }

    func insertLink() {
        guard let tv = textView else { return }
        let range = tv.selectedRange
        let ns = tv.text as NSString
        let label = range.length > 0 ? ns.substring(with: range) : "link text"
        let url = "https://"
        let replacement = "[\(label)](\(url))"
        let urlStart = range.location + ("[\(label)](" as NSString).length
        replace(range, with: replacement, select: NSRange(location: urlStart, length: (url as NSString).length))
    }

    func insertBlock(_ block: String) {
        guard let tv = textView else { return }
        let range = tv.selectedRange
        let text = "\n\(block)\n"
        replace(range, with: text, select: NSRange(location: range.location + (text as NSString).length, length: 0))
    }

    private func replace(_ range: NSRange, with string: String, select: NSRange) {
        guard let tv = textView,
              let start = tv.position(from: tv.beginningOfDocument, offset: range.location),
              let end = tv.position(from: start, offset: range.length),
              let textRange = tv.textRange(from: start, to: end) else { return }
        tv.replace(textRange, withText: string)   // keeps undo working
        tv.selectedRange = select
        onTextChange?(tv.text)
        Haptics.tap()
    }
}

struct MarkdownTextEditor: UIViewRepresentable {
    @Binding var text: String
    let controller: EditorController

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let tv = UITextView()
        tv.delegate = context.coordinator
        let base = UIFont.preferredFont(forTextStyle: .title3)
        let descriptor = base.fontDescriptor.withDesign(.serif) ?? base.fontDescriptor
        tv.font = UIFont(descriptor: descriptor, size: 0)
        tv.adjustsFontForContentSizeCategory = true
        tv.textColor = .label
        tv.tintColor = UIColor(Theme.accent)
        tv.backgroundColor = .clear
        tv.isScrollEnabled = false
        tv.textContainerInset = .zero
        tv.textContainer.lineFragmentPadding = 0
        tv.autocapitalizationType = .sentences
        tv.smartQuotesType = .yes
        tv.text = text
        tv.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        controller.textView = tv
        let coordinator = context.coordinator
        controller.onTextChange = { newText in coordinator.parent.text = newText }
        return tv
    }

    func updateUIView(_ tv: UITextView, context: Context) {
        context.coordinator.parent = self
        if tv.text != text { tv.text = text }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        let width = proposal.width ?? 320
        let fitted = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: max(fitted.height, 280))
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: MarkdownTextEditor
        init(_ parent: MarkdownTextEditor) { self.parent = parent }

        func textViewDidChange(_ textView: UITextView) {
            parent.text = textView.text
            textView.invalidateIntrinsicContentSize()
        }

        func textViewDidBeginEditing(_ textView: UITextView) {
            MainActor.assumeIsolated { parent.controller.isBodyFocused = true }
        }

        func textViewDidEndEditing(_ textView: UITextView) {
            MainActor.assumeIsolated { parent.controller.isBodyFocused = false }
        }
    }
}

/// Formatting toolbar shown above the keyboard while editing the body.
struct FormatBar: View {
    let controller: EditorController
    var onDone: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 2) {
                    tool("bold", "Bold") { controller.wrap("**", "**", placeholder: "bold text") }
                    tool("italic", "Italic") { controller.wrap("_", "_", placeholder: "italic text") }
                    tool("textformat.size", "Heading") { controller.toggleLinePrefix("## ") }
                    tool("text.quote", "Quote") { controller.toggleLinePrefix("> ") }
                    tool("list.bullet", "Bulleted list") { controller.toggleLinePrefix("- ") }
                    tool("list.number", "Numbered list") { controller.toggleLinePrefix("1. ") }
                    tool("chevron.left.forwardslash.chevron.right", "Code") { controller.wrap("`", "`", placeholder: "code") }
                    tool("link", "Link") { controller.insertLink() }
                    tool("minus", "Divider") { controller.insertBlock("---") }
                }
                .padding(.horizontal, 8)
            }
            Divider().frame(height: 24)
            Button("Done", action: onDone)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 16)
        }
        .frame(height: 46)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }

    private func tool(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Theme.ink)
                .frame(width: 40, height: 40)
        }
        .accessibilityLabel(label)
    }
}
