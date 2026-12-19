import SwiftUI

// MARK: - Wordmark

struct Wordmark: View {
    var size: CGFloat = 26
    var body: some View {
        (Text("Margin").foregroundColor(Theme.ink) + Text(".").foregroundColor(Theme.accent))
            .font(.system(size: size, weight: .bold, design: .serif))
            .accessibilityLabel("Margin")
    }
}

// MARK: - Avatar

struct AvatarView: View {
    let profile: Profile?
    var size: CGFloat = 36

    var body: some View {
        ZStack {
            initials
            if let s = profile?.avatarURL, let url = URL(string: s) {
                AsyncImage(url: url) { phase in
                    if let image = phase.image { image.resizable().scaledToFill() }
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Theme.hairline, lineWidth: 0.5))
        .accessibilityHidden(true)
    }

    private var initials: some View {
        ZStack {
            Circle().fill(color)
            Text(letters)
                .font(.system(size: size * 0.4, weight: .semibold, design: .serif))
                .foregroundStyle(.white)
        }
    }

    private var letters: String {
        let parts = (profile?.name ?? "?").split(separator: " ").prefix(2)
        return parts.compactMap { $0.first }.map(String.init).joined().uppercased()
    }

    private var color: Color {
        guard let id = profile?.id else { return Theme.inkTertiary }
        let sum = id.uuidString.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return Theme.avatarPalette[sum % Theme.avatarPalette.count]
    }
}

// MARK: - Cover image

struct CoverImage: View {
    let urlString: String?

    var body: some View {
        Rectangle()
            .fill(Theme.placeholder)
            .overlay {
                if let s = urlString, let url = URL(string: s) {
                    AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.3))) { phase in
                        switch phase {
                        case .success(let image):
                            image.resizable().scaledToFill().transition(.opacity)
                        case .failure:
                            Image(systemName: "photo").foregroundStyle(Theme.inkTertiary)
                        default:
                            EmptyView()
                        }
                    }
                }
            }
            .clipped()
            .accessibilityHidden(true)
    }
}

// MARK: - Bookmark & follow

struct BookmarkButton: View {
    let articleID: UUID
    @Environment(AppState.self) private var app

    var body: some View {
        let on = app.bookmarkedIDs.contains(articleID)
        Button { app.toggleBookmark(articleID) } label: {
            Image(systemName: on ? "bookmark.fill" : "bookmark")
                .font(.system(size: 16, weight: .regular))
                .foregroundStyle(on ? Theme.accent : Theme.inkSecondary)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 34, height: 34)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(on ? "Remove bookmark" : "Bookmark")
    }
}

struct FollowButton: View {
    let authorID: UUID
    var compact = true
    @Environment(AppState.self) private var app

    var body: some View {
        if app.userID != authorID {
            let following = app.isFollowing(authorID)
            Button { app.toggleFollow(authorID) } label: {
                Text(following ? "Following" : "Follow").frame(minWidth: compact ? 64 : 90)
            }
            .buttonStyle(PillButtonStyle(filled: !following, compact: compact))
            .animation(.snappy, value: following)
        }
    }
}

// MARK: - Topic chip

struct TopicChip: View {
    let title: String
    var symbol: String? = nil
    var isSelected = false

    var body: some View {
        HStack(spacing: 6) {
            if let symbol { Image(systemName: symbol).font(.caption) }
            Text(title).font(.subheadline.weight(.medium))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .foregroundStyle(isSelected ? Theme.paper : Theme.ink)
        .background(Capsule().fill(isSelected ? Theme.ink : Theme.surface))
        .overlay(Capsule().strokeBorder(isSelected ? Color.clear : Theme.hairline, lineWidth: 1))
        .animation(.snappy(duration: 0.2), value: isSelected)
    }
}

struct TopicPickerGrid: View {
    @Binding var selection: Set<String>

    var body: some View {
        FlowLayout(spacing: 10) {
            ForEach(Topic.all) { topic in
                Button {
                    Haptics.tap()
                    if selection.contains(topic.slug) { selection.remove(topic.slug) } else { selection.insert(topic.slug) }
                } label: {
                    TopicChip(title: topic.name, symbol: topic.symbol, isSelected: selection.contains(topic.slug))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Empty state

struct EmptyStateView: View {
    let symbol: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(Theme.inkTertiary)
            Text(title)
                .font(.system(.title3, design: .serif, weight: .semibold))
                .foregroundStyle(Theme.ink)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(Theme.inkSecondary)
                .multilineTextAlignment(.center)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(PillButtonStyle(filled: false, compact: true))
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: 320)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 56)
        .padding(.horizontal, 24)
    }
}

// MARK: - Section header

struct SectionHeader: View {
    let title: String
    var body: some View {
        Text(title.uppercased())
            .font(Typo.eyebrow)
            .tracking(1.4)
            .foregroundStyle(Theme.inkSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Form fields

struct MarginField: View {
    let title: String
    @Binding var text: String
    var isSecure = false
    var keyboard: UIKeyboardType = .default
    var contentType: UITextContentType? = nil
    var autocapitalize = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.footnote.weight(.medium)).foregroundStyle(Theme.inkSecondary)
            Group {
                if isSecure {
                    SecureField("", text: $text)
                } else {
                    TextField("", text: $text)
                        .keyboardType(keyboard)
                        .textInputAutocapitalization(autocapitalize ? .words : .never)
                }
            }
            .textContentType(contentType)
            .autocorrectionDisabled()
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.hairline, lineWidth: 1))
        }
    }
}

// MARK: - Skeleton

struct ArticleRowSkeleton: View {
    @State private var pulse = false
    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 10) {
                RoundedRectangle(cornerRadius: 3).frame(width: 110, height: 10)
                RoundedRectangle(cornerRadius: 3).frame(height: 16)
                RoundedRectangle(cornerRadius: 3).frame(width: 200, height: 16)
                RoundedRectangle(cornerRadius: 3).frame(width: 90, height: 10)
            }
            RoundedRectangle(cornerRadius: 6).frame(width: 88, height: 88)
        }
        .foregroundStyle(Theme.placeholder)
        .opacity(pulse ? 0.5 : 1)
        .padding(.vertical, 18)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { pulse = true }
        }
    }
}

// MARK: - Flow layout

struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            widest = max(widest, x + size.width)
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: proposal.width ?? widest, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
