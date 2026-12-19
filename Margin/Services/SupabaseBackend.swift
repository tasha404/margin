#if canImport(Supabase)
import Foundation
import Supabase

@MainActor
final class SupabaseBackend: Backend {
    private let client: SupabaseClient
    /// Every article query embeds its author profile.
    private let articleColumns = "*, author:profiles(*)"

    init() {
        client = SupabaseClient(supabaseURL: AppConfig.supabaseURL, supabaseKey: AppConfig.supabaseAnonKey)
    }

    // MARK: Auth

    func restoreSession() async -> UUID? {
        guard let session = try? await client.auth.session else { return nil }
        return session.user.id
    }

    func signUp(email: String, password: String, username: String, displayName: String) async throws -> UUID {
        let response = try await client.auth.signUp(
            email: email,
            password: password,
            data: ["username": .string(username), "display_name": .string(displayName)]
        )
        guard response.session != nil else { throw BackendError.emailConfirmationRequired }
        return response.user.id
    }

    func signIn(email: String, password: String) async throws -> UUID {
        do {
            let session = try await client.auth.signIn(email: email, password: password)
            return session.user.id
        } catch {
            throw BackendError.invalidCredentials
        }
    }

    func signOut() async throws {
        try await client.auth.signOut()
    }

    // MARK: Profiles & storage

    func profile(id: UUID) async throws -> Profile {
        try await client.from("profiles")
            .select()
            .eq("id", value: id.uuidString)
            .single()
            .execute()
            .value
    }

    func updateProfile(_ profile: Profile) async throws -> Profile {
        struct Update: Encodable {
            let username: String
            let display_name: String
            let bio: String
            let avatar_url: String?
            let interests: [String]
        }
        let update = Update(username: profile.username, display_name: profile.displayName,
                            bio: profile.bio, avatar_url: profile.avatarURL, interests: profile.interests)
        return try await client.from("profiles")
            .update(update)
            .eq("id", value: profile.id.uuidString)
            .select()
            .single()
            .execute()
            .value
    }

    func uploadImage(_ data: Data, bucket: String, path: String) async throws -> URL {
        _ = try await client.storage.from(bucket)
            .upload(path, data: data, options: FileOptions(contentType: "image/jpeg", upsert: true))
        return try client.storage.from(bucket).getPublicURL(path: path)
    }

    // MARK: Articles

    private func publishedQuery() -> PostgrestFilterBuilder {
        client.from("articles").select(articleColumns).eq("status", value: "published")
    }

    private func latest(limit: Int = 40) async throws -> [Article] {
        try await publishedQuery()
            .order("published_at", ascending: false)
            .limit(limit)
            .execute()
            .value
    }

    func feed(_ kind: FeedKind, for user: Profile?) async throws -> [Article] {
        switch kind {
        case .forYou:
            let interests = user?.interests ?? []
            guard !interests.isEmpty else { return try await latest() }
            let personalised: [Article] = try await publishedQuery()
                .in("topic", values: interests)
                .order("published_at", ascending: false)
                .limit(40)
                .execute()
                .value
            return personalised.isEmpty ? try await latest() : personalised
        case .following:
            guard let uid = user?.id else { return [] }
            let ids = try await followingIDs(userID: uid)
            guard !ids.isEmpty else { return [] }
            return try await publishedQuery()
                .in("author_id", values: ids.map(\.uuidString))
                .order("published_at", ascending: false)
                .limit(40)
                .execute()
                .value
        case .latest:
            return try await latest()
        }
    }

    func trending(limit: Int) async throws -> [Article] {
        try await publishedQuery()
            .order("views", ascending: false)
            .limit(limit)
            .execute()
            .value
    }

    func articles(topic: String) async throws -> [Article] {
        try await publishedQuery()
            .eq("topic", value: topic)
            .order("published_at", ascending: false)
            .limit(50)
            .execute()
            .value
    }

    func search(_ query: String) async throws -> SearchResults {
        let q = SearchSanitizer.clean(query)
        guard !q.isEmpty else { return SearchResults() }
        let pattern = "%\(q.replacingOccurrences(of: " ", with: "%"))%"

        let articles: [Article] = try await publishedQuery()
            .or("title.ilike.\(pattern),subtitle.ilike.\(pattern)")
            .order("views", ascending: false)
            .limit(30)
            .execute()
            .value

        let writers: [Profile] = try await client.from("profiles")
            .select()
            .or("username.ilike.\(pattern),display_name.ilike.\(pattern)")
            .limit(20)
            .execute()
            .value

        let lower = q.lowercased()
        let topics = Topic.all.filter { $0.name.lowercased().contains(lower) }
        return SearchResults(articles: articles, writers: writers, topics: topics)
    }

    func article(id: UUID) async throws -> Article {
        try await client.from("articles")
            .select(articleColumns)
            .eq("id", value: id.uuidString)
            .single()
            .execute()
            .value
    }

    func articles(byAuthor authorID: UUID, status: ArticleStatus) async throws -> [Article] {
        try await client.from("articles")
            .select(articleColumns)
            .eq("author_id", value: authorID.uuidString)
            .eq("status", value: status.rawValue)
            .order("updated_at", ascending: false)
            .execute()
            .value
    }

    func saveArticle(id: UUID?, input: ArticleInput) async throws -> Article {
        if let id {
            return try await client.from("articles")
                .update(input)
                .eq("id", value: id.uuidString)
                .select(articleColumns)
                .single()
                .execute()
                .value
        } else {
            return try await client.from("articles")
                .insert(input)
                .select(articleColumns)
                .single()
                .execute()
                .value
        }
    }

    func deleteArticle(id: UUID) async throws {
        try await client.from("articles").delete().eq("id", value: id.uuidString).execute()
    }

    func recordView(articleID: UUID, userID: UUID) async {
        struct Row: Encodable { let user_id: UUID; let article_id: UUID; let read_at: Date }
        _ = try? await client.from("reading_history")
            .upsert(Row(user_id: userID, article_id: articleID, read_at: Date()), onConflict: "user_id,article_id")
            .execute()
        _ = try? await client.rpc("increment_views", params: ["article_id": articleID.uuidString]).execute()
    }

    // MARK: Follows

    func followingIDs(userID: UUID) async throws -> [UUID] {
        struct Row: Decodable { let following_id: UUID }
        let rows: [Row] = try await client.from("follows")
            .select("following_id")
            .eq("follower_id", value: userID.uuidString)
            .execute()
            .value
        return rows.map(\.following_id)
    }

    func setFollow(_ on: Bool, authorID: UUID, userID: UUID) async throws {
        if on {
            try await client.from("follows")
                .insert(["follower_id": userID.uuidString, "following_id": authorID.uuidString])
                .execute()
        } else {
            try await client.from("follows")
                .delete()
                .eq("follower_id", value: userID.uuidString)
                .eq("following_id", value: authorID.uuidString)
                .execute()
        }
    }

    func followCounts(userID: UUID) async throws -> FollowCounts {
        let followers = try await client.from("follows")
            .select("*", head: true, count: .exact)
            .eq("following_id", value: userID.uuidString)
            .execute()
            .count ?? 0
        let following = try await client.from("follows")
            .select("*", head: true, count: .exact)
            .eq("follower_id", value: userID.uuidString)
            .execute()
            .count ?? 0
        return FollowCounts(followers: followers, following: following)
    }

    // MARK: Bookmarks

    private struct EmbeddedArticle: Decodable { let article: Article? }

    func bookmarkedIDs(userID: UUID) async throws -> Set<UUID> {
        struct Row: Decodable { let article_id: UUID }
        let rows: [Row] = try await client.from("bookmarks")
            .select("article_id")
            .eq("user_id", value: userID.uuidString)
            .execute()
            .value
        return Set(rows.map(\.article_id))
    }

    func bookmarks(userID: UUID) async throws -> [Article] {
        let rows: [EmbeddedArticle] = try await client.from("bookmarks")
            .select("created_at, article:articles(\(articleColumns))")
            .eq("user_id", value: userID.uuidString)
            .order("created_at", ascending: false)
            .execute()
            .value
        return rows.compactMap(\.article)
    }

    func setBookmark(_ on: Bool, articleID: UUID, userID: UUID) async throws {
        if on {
            try await client.from("bookmarks")
                .upsert(["user_id": userID.uuidString, "article_id": articleID.uuidString], onConflict: "user_id,article_id")
                .execute()
        } else {
            try await client.from("bookmarks")
                .delete()
                .eq("user_id", value: userID.uuidString)
                .eq("article_id", value: articleID.uuidString)
                .execute()
        }
    }

    // MARK: Collections

    func collections(userID: UUID) async throws -> [ReadingCollection] {
        try await client.from("collections")
            .select("*, collection_items(count)")
            .eq("user_id", value: userID.uuidString)
            .order("created_at", ascending: false)
            .execute()
            .value
    }

    func createCollection(name: String, userID: UUID) async throws -> ReadingCollection {
        try await client.from("collections")
            .insert(["user_id": userID.uuidString, "name": name])
            .select("*, collection_items(count)")
            .single()
            .execute()
            .value
    }

    func deleteCollection(id: UUID) async throws {
        try await client.from("collections").delete().eq("id", value: id.uuidString).execute()
    }

    func articles(inCollection id: UUID) async throws -> [Article] {
        let rows: [EmbeddedArticle] = try await client.from("collection_items")
            .select("added_at, article:articles(\(articleColumns))")
            .eq("collection_id", value: id.uuidString)
            .order("added_at", ascending: false)
            .execute()
            .value
        return rows.compactMap(\.article)
    }

    func setArticle(_ articleID: UUID, inCollection collectionID: UUID, included: Bool) async throws {
        if included {
            try await client.from("collection_items")
                .upsert(["collection_id": collectionID.uuidString, "article_id": articleID.uuidString],
                        onConflict: "collection_id,article_id")
                .execute()
        } else {
            try await client.from("collection_items")
                .delete()
                .eq("collection_id", value: collectionID.uuidString)
                .eq("article_id", value: articleID.uuidString)
                .execute()
        }
    }

    func collectionIDs(containing articleID: UUID, userID: UUID) async throws -> Set<UUID> {
        // RLS only returns items from the current user's collections.
        struct Row: Decodable { let collection_id: UUID }
        let rows: [Row] = try await client.from("collection_items")
            .select("collection_id")
            .eq("article_id", value: articleID.uuidString)
            .execute()
            .value
        return Set(rows.map(\.collection_id))
    }

    // MARK: History

    func history(userID: UUID) async throws -> [Article] {
        let rows: [EmbeddedArticle] = try await client.from("reading_history")
            .select("read_at, article:articles(\(articleColumns))")
            .eq("user_id", value: userID.uuidString)
            .order("read_at", ascending: false)
            .limit(50)
            .execute()
            .value
        return rows.compactMap(\.article)
    }
}
#endif
