import SwiftUI

/// Articles are stored as lightweight Markdown. This renders it with
/// editorial typography: headings, paragraphs, quotes, lists, code, dividers, images.
enum MarkdownBlock {
    case heading(level: Int, text: String)
    case paragraph(String)
    case quote(String)
    case bullets([String])
    case numbered([String])
    case code(String)
    case divider
    case image(url: String, alt: String)
}

enum MarkdownParser {
    private enum Kind { case paragraph, quote, bullets, numbered }

    static func parse(_ text: String) -> [MarkdownBlock] {
        var blocks: [MarkdownBlock] = []
        var buffer: [String] = []
        var current: Kind?
        var code: [String]?

        func flush() {
            guard let kind = current, !buffer.isEmpty else { buffer = []; current = nil; return }
            switch kind {
            case .paragraph: blocks.append(.paragraph(buffer.joined(separator: " ")))
            case .quote: blocks.append(.quote(buffer.joined(separator: " ")))
            case .bullets: blocks.append(.bullets(buffer))
            case .numbered: blocks.append(.numbered(buffer))
            }
            buffer = []
            current = nil
        }

        func add(_ kind: Kind, _ line: String) {
            if current != kind { flush() }
            current = kind
            buffer.append(line)
        }

        for raw in text.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)

            if var lines = code {
                if line.hasPrefix("```") {
                    blocks.append(.code(lines.joined(separator: "\n")))
                    code = nil
                } else {
                    lines.append(raw)
                    code = lines
                }
                continue
            }

            if line.hasPrefix("```") { flush(); code = []; continue }
            if line.isEmpty { flush(); continue }

            if line.hasPrefix("### ") { flush(); blocks.append(.heading(level: 3, text: String(line.dropFirst(4)))); continue }
            if line.hasPrefix("## ") { flush(); blocks.append(.heading(level: 2, text: String(line.dropFirst(3)))); continue }
            if line.hasPrefix("# ") { flush(); blocks.append(.heading(level: 1, text: String(line.dropFirst(2)))); continue }
            if line == "---" || line == "***" { flush(); blocks.append(.divider); continue }

            if let match = line.wholeMatch(of: #/!\[(.*)\]\((.+)\)/#) {
                flush()
                blocks.append(.image(url: String(match.output.2), alt: String(match.output.1)))
                continue
            }
            if line.hasPrefix(">") {
                add(.quote, line.dropFirst().trimmingCharacters(in: .whitespaces))
                continue
            }
            if line.hasPrefix("- ") || line.hasPrefix("* ") {
                add(.bullets, String(line.dropFirst(2)))
                continue
            }
            if let match = line.prefixMatch(of: #/\d+\.\s+/#) {
                add(.numbered, String(line[match.range.upperBound...]))
                continue
            }
            add(.paragraph, line)
        }
        if let lines = code { blocks.append(.code(lines.joined(separator: "\n"))) }
        flush()
        return blocks
    }

    static func inline(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
    }
}

struct MarkdownView: View {
    let markdown: String

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            ForEach(Array(MarkdownParser.parse(markdown).enumerated()), id: \.offset) { _, block in
                view(for: block)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
    }

    @ViewBuilder
    private func view(for block: MarkdownBlock) -> some View {
        switch block {
        case .heading(let level, let text):
            Text(MarkdownParser.inline(text))
                .font(level == 1 ? .system(.title, design: .serif, weight: .bold)
                      : level == 2 ? .system(.title2, design: .serif, weight: .bold)
                      : .system(.title3, design: .serif, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .padding(.top, 10)

        case .paragraph(let text):
            Text(MarkdownParser.inline(text))
                .font(Typo.body)
                .foregroundStyle(Theme.ink.opacity(0.92))
                .lineSpacing(7)
                .fixedSize(horizontal: false, vertical: true)

        case .quote(let text):
            HStack(alignment: .top, spacing: 16) {
                Rectangle().fill(Theme.accent).frame(width: 3)
                Text(MarkdownParser.inline(text))
                    .font(Typo.quote)
                    .foregroundStyle(Theme.ink)
                    .lineSpacing(6)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 4)

        case .bullets(let items):
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text("•").font(Typo.body).foregroundStyle(Theme.inkSecondary)
                        Text(MarkdownParser.inline(item)).font(Typo.body).foregroundStyle(Theme.ink.opacity(0.92))
                            .lineSpacing(6).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

        case .numbered(let items):
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text("\(index + 1).").font(Typo.body.monospacedDigit()).foregroundStyle(Theme.inkSecondary)
                        Text(MarkdownParser.inline(item)).font(Typo.body).foregroundStyle(Theme.ink.opacity(0.92))
                            .lineSpacing(6).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

        case .code(let code):
            ScrollView(.horizontal, showsIndicators: false) {
                Text(code)
                    .font(.system(.callout, design: .monospaced))
                    .foregroundStyle(Theme.ink)
                    .padding(16)
            }
            .background(RoundedRectangle(cornerRadius: 8).fill(Theme.placeholder))

        case .divider:
            Text("· · ·")
                .font(.system(.title2, design: .serif))
                .foregroundStyle(Theme.inkTertiary)
                .frame(maxWidth: .infinity)

        case .image(let url, let alt):
            VStack(spacing: 8) {
                CoverImage(urlString: url)
                    .aspectRatio(3 / 2, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                if !alt.isEmpty {
                    Text(alt).font(.footnote).foregroundStyle(Theme.inkTertiary)
                }
            }
        }
    }
}
