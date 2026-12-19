import Foundation

/// Everything the app needs from a backend. `SupabaseBackend` is the real one;
/// `MockBackend` is an on-device implementation used for Demo mode and previews.
@MainActor
protocol Backend: AnyObject {
    // Auth
    func restoreSession() async -> UUID?
    func signUp(email: String, password: String, username: String, displayName: String) async throws -> UUID
    func signIn(email: String, password: String) async throws -> UUID
    func signOut() async throws

    // Profiles & storage
    func profile(id: UUID) async throws -> Profile
    func updateProfile(_ profile: Profile) async throws -> Profile
    func uploadImage(_ data: Data, bucket: String, path: String) async throws -> URL

    // Articles
    func feed(_ kind: FeedKind, for user: Profile?) async throws -> [Article]
    func trending(limit: Int) async throws -> [Article]
    func articles(topic: String) async throws -> [Article]
    func search(_ query: String) async throws -> SearchResults
    func article(id: UUID) async throws -> Article
    func articles(byAuthor authorID: UUID, status: ArticleStatus) async throws -> [Article]
    func saveArticle(id: UUID?, input: ArticleInput) async throws -> Article
    func deleteArticle(id: UUID) async throws
    func recordView(articleID: UUID, userID: UUID) async

    // Follows
    func followingIDs(userID: UUID) async throws -> [UUID]
    func setFollow(_ on: Bool, authorID: UUID, userID: UUID) async throws
    func followCounts(userID: UUID) async throws -> FollowCounts

    // Bookmarks
    func bookmarkedIDs(userID: UUID) async throws -> Set<UUID>
    func bookmarks(userID: UUID) async throws -> [Article]
    func setBookmark(_ on: Bool, articleID: UUID, userID: UUID) async throws

    // Collections
    func collections(userID: UUID) async throws -> [ReadingCollection]
    func createCollection(name: String, userID: UUID) async throws -> ReadingCollection
    func deleteCollection(id: UUID) async throws
    func articles(inCollection id: UUID) async throws -> [Article]
    func setArticle(_ articleID: UUID, inCollection collectionID: UUID, included: Bool) async throws
    func collectionIDs(containing articleID: UUID, userID: UUID) async throws -> Set<UUID>

    // History
    func history(userID: UUID) async throws -> [Article]
}

enum BackendError: LocalizedError {
    case notAuthenticated
    case invalidCredentials
    case emailConfirmationRequired
    case notFound
    case message(String)

    var errorDescription: String? {
        switch self {
        case .notAuthenticated: "Please sign in again."
        case .invalidCredentials: "That email and password don't match."
        case .emailConfirmationRequired: "Check your inbox to confirm your email, then sign in."
        case .notFound: "We couldn't find that."
        case .message(let m): m
        }
    }
}

enum SearchSanitizer {
    /// Keeps letters, numbers and spaces so user input can't break PostgREST filter syntax.
    static func clean(_ query: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(.whitespaces)
        let scalars = query.unicodeScalars.filter { allowed.contains($0) }
        return String(String.UnicodeScalarView(scalars)).trimmed
    }
}
