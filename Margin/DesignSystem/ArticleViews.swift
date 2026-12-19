import SwiftUI

struct ArticleMetaText: View {
    let article: Article
    var body: some View {
        HStack(spacing: 5) {
            Text(article.displayDate.editorialShort)
            Text("·")
            Text("\(article.readingMinutes) min read")
        }
        .font(.footnote)
        .foregroundStyle(Theme.inkTertiary)
    }
}

struct AuthorLine: View {
    let author: Profile?
    var size: CGFloat = 22
    var body: some View {
        HStack(spacing: 8) {
            AvatarView(profile: author, size: size)
            Text(author?.name ?? "Unknown writer")
                .font(.footnote.weight(.medium))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
        }
    }
}

/// Compact list row: text on the left, square thumbnail on the right.
struct ArticleRow: View {
    let article: Article
    var showsAuthor = true

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if showsAuthor { AuthorLine(author: article.author) }
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(article.displayTitle)
                        .font(Typo.cardTitle)
                        .foregroundStyle(Theme.ink)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                    if !article.excerpt.isEmpty {
                        Text(article.excerpt)
                            .font(.subheadline)
                            .foregroundStyle(Theme.inkSecondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                }
                Spacer(minLength: 0)
                if let cover = article.coverURL {
                    CoverImage(urlString: cover)
                        .frame(width: 88, height: 88)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }
            }
            HStack {
                ArticleMetaText(article: article)
                Spacer()
                BookmarkButton(articleID: article.id)
            }
            .padding(.top, -4)
        }
        .padding(.vertical, 16)
        .contentShape(Rectangle())
    }
}

/// Large editorial card used at the top of feeds.
struct FeaturedArticleCard: View {
    let article: Article

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CoverImage(urlString: article.coverURL)
                .aspectRatio(16 / 10, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            if let topic = article.topicInfo {
                Text(topic.name.uppercased())
                    .font(Typo.eyebrow).tracking(1.4)
                    .foregroundStyle(Theme.accent)
                    .padding(.top, 4)
            }
            Text(article.displayTitle)
                .font(Typo.featuredTitle)
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            if !article.subtitle.isEmpty {
                Text(article.subtitle)
                    .font(Typo.subtitle)
                    .foregroundStyle(Theme.inkSecondary)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
            }
            HStack {
                AuthorLine(author: article.author)
                Text("·").foregroundStyle(Theme.inkTertiary)
                ArticleMetaText(article: article)
                Spacer()
                BookmarkButton(articleID: article.id)
            }
        }
        .padding(.bottom, 12)
        .contentShape(Rectangle())
    }
}

/// Numbered horizontally-scrolling list of trending stories.
struct TrendingStrip: View {
    let articles: [Article]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                Image(systemName: "chart.line.uptrend.xyaxis").font(.caption)
                SectionHeader(title: "Trending on Margin")
            }
            .foregroundStyle(Theme.inkSecondary)
            .padding(.horizontal, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(Array(articles.enumerated()), id: \.element.id) { index, article in
                        NavigationLink(value: Route.article(article)) {
                            TrendingCard(rank: index + 1, article: article)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
        .padding(.vertical, 22)
        .background(Theme.surface.opacity(0.6))
    }
}

struct TrendingCard: View {
    let rank: Int
    let article: Article

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(rank < 10 ? "0\(rank)" : "\(rank)")
                .font(.system(size: 28, weight: .bold, design: .serif))
                .foregroundStyle(Theme.hairline)
            VStack(alignment: .leading, spacing: 8) {
                AuthorLine(author: article.author, size: 18)
                Text(article.displayTitle)
                    .font(.system(.headline, design: .serif, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                ArticleMetaText(article: article)
            }
        }
        .frame(width: 260, alignment: .leading)
    }
}

struct WriterRow: View {
    let profile: Profile
    var body: some View {
        HStack(spacing: 12) {
            AvatarView(profile: profile, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(profile.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                Text(profile.bio.isEmpty ? "@\(profile.username)" : profile.bio)
                    .font(.footnote).foregroundStyle(Theme.inkSecondary).lineLimit(1)
            }
            Spacer()
            FollowButton(authorID: profile.id)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}
