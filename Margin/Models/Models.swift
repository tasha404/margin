import Foundation
import SwiftUI

// MARK: - Profile

struct Profile: Codable, Identifiable, Hashable {
    let id: UUID
    var username: String
    var displayName: String
    var bio: String
    var avatarURL: String?
    var interests: [String]
    var createdAt: Date?

    enum CodingKeys: String, CodingKey {
        case id, username, bio, interests
        case displayName = "display_name"
        case avatarURL = "avatar_url"
        case createdAt = "created_at"
    }

    var name: String { displayName.trimmed.isEmpty ? username : displayName }
    var firstName: String { name.split(separator: " ").first.map(String.init) ?? name }
}

// MARK: - Article

enum ArticleStatus: String, Codable, Hashable {
    case draft, published
}

struct Article: Codable, Identifiable, Hashable {
    let id: UUID
    var authorID: UUID
    var title: String
    var subtitle: String
    var body: String
    var coverURL: String?
    var topic: String?
    var tags: [String]
    var status: ArticleStatus
    var readingMinutes: Int
    var views: Int
    var createdAt: Date
    var updatedAt: Date
    var publishedAt: Date?
    var author: Profile?

    enum CodingKeys: String, CodingKey {
        case id, title, subtitle, body, topic, tags, status, views, author
        case authorID = "author_id"
        case coverURL = "cover_url"
        case readingMinutes = "reading_minutes"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case publishedAt = "published_at"
    }

    var displayDate: Date { publishedAt ?? updatedAt }
    var topicInfo: Topic? { Topic.named(topic) }
    var displayTitle: String { title.trimmed.isEmpty ? "Untitled story" : title }
    var excerpt: String {
        if !subtitle.trimmed.isEmpty { return subtitle }
        let plain = body
            .replacingOccurrences(of: "#", with: "")
            .replacingOccurrences(of: "*", with: "")
            .replacingOccurrences(of: ">", with: "")
            .trimmed
        return String(plain.prefix(140))
    }
}

/// The writable subset of an article, sent to the backend on insert/update.
struct ArticleInput: Encodable {
    var authorID: UUID
    var title: String
    var subtitle: String
    var body: String
    var coverURL: String?
    var topic: String?
    var tags: [String]
    var status: ArticleStatus
    var readingMinutes: Int
    var publishedAt: Date?
    var updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case title, subtitle, body, topic, tags, status
        case authorID = "author_id"
        case coverURL = "cover_url"
        case readingMinutes = "reading_minutes"
        case publishedAt = "published_at"
        case updatedAt = "updated_at"
    }

    // Encode optionals explicitly as null so they can be cleared.
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(authorID, forKey: .authorID)
        try c.encode(title, forKey: .title)
        try c.encode(subtitle, forKey: .subtitle)
        try c.encode(body, forKey: .body)
        try c.encode(coverURL, forKey: .coverURL)
        try c.encode(topic, forKey: .topic)
        try c.encode(tags, forKey: .tags)
        try c.encode(status, forKey: .status)
        try c.encode(readingMinutes, forKey: .readingMinutes)
        try c.encode(publishedAt, forKey: .publishedAt)
        try c.encode(updatedAt, forKey: .updatedAt)
    }
}

// MARK: - Collections

struct ReadingCollection: Identifiable, Hashable {
    let id: UUID
    var userID: UUID
    var name: String
    var createdAt: Date
    var itemCount: Int
}

extension ReadingCollection: Decodable {
    private enum Keys: String, CodingKey {
        case id, name
        case userID = "user_id"
        case createdAt = "created_at"
        case items = "collection_items"
    }
    private struct CountRow: Decodable { let count: Int }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        id = try c.decode(UUID.self, forKey: .id)
        userID = try c.decode(UUID.self, forKey: .userID)
        name = try c.decode(String.self, forKey: .name)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        itemCount = (try? c.decode([CountRow].self, forKey: .items).first?.count) ?? 0
    }
}

// MARK: - Topics

struct Topic: Identifiable, Hashable {
    let slug: String
    let name: String
    let symbol: String
    var id: String { slug }

    static let all: [Topic] = [
        Topic(slug: "technology", name: "Technology", symbol: "cpu"),
        Topic(slug: "programming", name: "Programming", symbol: "chevron.left.forwardslash.chevron.right"),
        Topic(slug: "design", name: "Design", symbol: "paintbrush.pointed"),
        Topic(slug: "writing", name: "Writing", symbol: "pencil.line"),
        Topic(slug: "science", name: "Science", symbol: "atom"),
        Topic(slug: "productivity", name: "Productivity", symbol: "checkmark.circle"),
        Topic(slug: "self", name: "Self", symbol: "leaf"),
        Topic(slug: "culture", name: "Culture", symbol: "theatermasks"),
        Topic(slug: "business", name: "Business", symbol: "chart.line.uptrend.xyaxis"),
        Topic(slug: "health", name: "Health", symbol: "heart"),
        Topic(slug: "travel", name: "Travel", symbol: "airplane"),
        Topic(slug: "food", name: "Food", symbol: "fork.knife"),
    ]

    static func named(_ slug: String?) -> Topic? {
        guard let slug else { return nil }
        return all.first { $0.slug == slug }
    }
}

// MARK: - Misc

enum FeedKind: String, CaseIterable, Identifiable {
    case forYou = "For you"
    case following = "Following"
    case latest = "Latest"
    var id: String { rawValue }
}

struct SearchResults {
    var articles: [Article] = []
    var writers: [Profile] = []
    var topics: [Topic] = []
    var isEmpty: Bool { articles.isEmpty && writers.isEmpty && topics.isEmpty }
}

struct FollowCounts: Hashable {
    var followers = 0
    var following = 0
}

enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}
