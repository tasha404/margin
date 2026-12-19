import Foundation

/// On-device backend used when Supabase isn't configured.
/// Data is persisted as JSON in Application Support, so it survives relaunches.
@MainActor
final class MockBackend: Backend {
    static let demoEmail = "demo@margin.app"
    static let demoPassword = "margin123"

    private struct Credential: Codable { var userID: UUID; var password: String }
    private struct Follow: Codable, Hashable { var follower: UUID; var following: UUID }
    private struct Mark: Codable, Hashable { var userID: UUID; var articleID: UUID; var date: Date }
    private struct CollectionRecord: Codable { var id: UUID; var userID: UUID; var name: String; var createdAt: Date }
    private struct CollectionItem: Codable { var collectionID: UUID; var articleID: UUID; var date: Date }

    private struct Store: Codable {
        var profiles: [UUID: Profile] = [:]
        var articles: [UUID: Article] = [:]
        var credentials: [String: Credential] = [:]
        var follows: [Follow] = []
        var bookmarks: [Mark] = []
        var history: [Mark] = []
        var collections: [CollectionRecord] = []
        var items: [CollectionItem] = []
        var sessionUserID: UUID?
    }

    private var store: Store
    private let directory: URL
    private var fileURL: URL { directory.appendingPathComponent("store.json") }

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MarginDemo", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        directory = dir
        let url = dir.appendingPathComponent("store.json")
        if let data = try? Data(contentsOf: url), let decoded = try? JSONDecoder().decode(Store.self, from: data) {
            store = decoded
        } else {
            store = MockBackend.seed()
        }
    }

    func reset() {
        store = MockBackend.seed()
        persist()
    }

    private static func seed() -> Store {
        var s = Store()
        for p in SampleData.authors { s.profiles[p.id] = p }
        for a in SampleData.articles() { s.articles[a.id] = a }
        let demo = Profile(id: UUID(), username: "reader", displayName: "Demo Reader", bio: "",
                           avatarURL: nil, interests: [], createdAt: .now)
        s.profiles[demo.id] = demo
        s.credentials[demoEmail] = Credential(userID: demo.id, password: demoPassword)
        let a = SampleData.authors
        s.follows = [
            Follow(follower: a[3].id, following: a[0].id),
            Follow(follower: a[1].id, following: a[0].id),
            Follow(follower: a[0].id, following: a[2].id),
            Follow(follower: a[4].id, following: a[3].id),
            Follow(follower: a[2].id, following: a[1].id),
        ]
        return s
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(store) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    private func pause() async { try? await Task.sleep(for: .milliseconds(180)) }

    private func hydrate(_ article: Article) -> Article {
        var a = article
        a.author = store.profiles[a.authorID]
        return a
    }

    private var published: [Article] {
        store.articles.values
            .filter { $0.status == .published }
            .sorted { $0.displayDate > $1.displayDate }
            .map(hydrate)
    }

    // MARK: Auth

    func restoreSession() async -> UUID? {
        guard let id = store.sessionUserID, store.profiles[id] != nil else { return nil }
        return id
    }

    func signUp(email: String, password: String, username: String, displayName: String) async throws -> UUID {
        await pause()
        let key = email.lowercased().trimmed
        guard store.credentials[key] == nil else { throw BackendError.message("An account with this email already exists.") }
        guard !store.profiles.values.contains(where: { $0.username == username }) else {
            throw BackendError.message("That username is taken.")
        }
        let profile = Profile(id: UUID(), username: username, displayName: displayName, bio: "",
                              avatarURL: nil, interests: [], createdAt: .now)
        store.profiles[profile.id] = profile
        store.credentials[key] = Credential(userID: profile.id, password: password)
        store.sessionUserID = profile.id
        persist()
        return profile.id
    }

    func signIn(email: String, password: String) async throws -> UUID {
        await pause()
        guard let cred = store.credentials[email.lowercased().trimmed], cred.password == password else {
            throw BackendError.invalidCredentials
        }
        store.sessionUserID = cred.userID
        persist()
        return cred.userID
    }

    func signOut() async throws {
        store.sessionUserID = nil
        persist()
    }

    // MARK: Profiles

    func profile(id: UUID) async throws -> Profile {
        guard let p = store.profiles[id] else { throw BackendError.notFound }
        return p
    }

    func updateProfile(_ profile: Profile) async throws -> Profile {
        await pause()
        if store.profiles.values.contains(where: { $0.username == profile.username && $0.id != profile.id }) {
            throw BackendError.message("That username is taken.")
        }
        store.profiles[profile.id] = profile
        persist()
        return profile
    }

    func uploadImage(_ data: Data, bucket: String, path: String) async throws -> URL {
        let dir = directory.appendingPathComponent("images", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("\(bucket)_\(path.replacingOccurrences(of: "/", with: "_"))")
        try data.write(to: url, options: .atomic)
        return url
    }

    // MARK: Articles

    func feed(_ kind: FeedKind, for user: Profile?) async throws -> [Article] {
        await pause()
        switch kind {
        case .forYou:
            let interests = Set(user?.interests ?? [])
            let matches = published.filter { interests.contains($0.topic ?? "") }
            return matches.isEmpty ? published : matches
        case .following:
            guard let uid = user?.id else { return [] }
            let ids = Set(store.follows.filter { $0.follower == uid }.map(\.following))
            return published.filter { ids.contains($0.authorID) }
        case .latest:
            return published
        }
    }

    func trending(limit: Int) async throws -> [Article] {
        Array(published.sorted { $0.views > $1.views }.prefix(limit))
    }

    func articles(topic: String) async throws -> [Article] {
        await pause()
        return published.filter { $0.topic == topic }
    }

    func search(_ query: String) async throws -> SearchResults {
        await pause()
        let q = SearchSanitizer.clean(query).lowercased()
        guard !q.isEmpty else { return SearchResults() }
        let articles = published.filter {
            $0.title.lowercased().contains(q) || $0.subtitle.lowercased().contains(q)
                || $0.tags.contains(where: { $0.contains(q) })
        }
        let writers = store.profiles.values.filter {
            $0.username.lowercased().contains(q) || $0.displayName.lowercased().contains(q)
        }.sorted { $0.name < $1.name }
        let topics = Topic.all.filter { $0.name.lowercased().contains(q) }
        return SearchResults(articles: articles, writers: writers, topics: topics)
    }

    func article(id: UUID) async throws -> Article {
        guard let a = store.articles[id] else { throw BackendError.notFound }
        if a.status == .draft && a.authorID != store.sessionUserID { throw BackendError.notFound }
        return hydrate(a)
    }

    func articles(byAuthor authorID: UUID, status: ArticleStatus) async throws -> [Article] {
        await pause()
        return store.articles.values
            .filter { $0.authorID == authorID && $0.status == status }
            .sorted { $0.updatedAt > $1.updatedAt }
            .map(hydrate)
    }

    func saveArticle(id: UUID?, input: ArticleInput) async throws -> Article {
        await pause()
        let article: Article
        if let id, var existing = store.articles[id] {
            existing.title = input.title
            existing.subtitle = input.subtitle
            existing.body = input.body
            existing.coverURL = input.coverURL
            existing.topic = input.topic
            existing.tags = input.tags
            existing.status = input.status
            existing.readingMinutes = input.readingMinutes
            existing.publishedAt = input.publishedAt
            existing.updatedAt = input.updatedAt
            article = existing
        } else {
            article = Article(id: UUID(), authorID: input.authorID, title: input.title, subtitle: input.subtitle,
                              body: input.body, coverURL: input.coverURL, topic: input.topic, tags: input.tags,
                              status: input.status, readingMinutes: input.readingMinutes, views: 0,
                              createdAt: input.updatedAt, updatedAt: input.updatedAt,
                              publishedAt: input.publishedAt, author: nil)
        }
        store.articles[article.id] = article
        persist()
        return hydrate(article)
    }

    func deleteArticle(id: UUID) async throws {
        store.articles[id] = nil
        store.bookmarks.removeAll { $0.articleID == id }
        store.history.removeAll { $0.articleID == id }
        store.items.removeAll { $0.articleID == id }
        persist()
    }

    func recordView(articleID: UUID, userID: UUID) async {
        store.history.removeAll { $0.userID == userID && $0.articleID == articleID }
        store.history.append(Mark(userID: userID, articleID: articleID, date: .now))
        if var a = store.articles[articleID], a.status == .published, a.authorID != userID {
            a.views += 1
            store.articles[articleID] = a
        }
        persist()
    }

    // MARK: Follows

    func followingIDs(userID: UUID) async throws -> [UUID] {
        store.follows.filter { $0.follower == userID }.map(\.following)
    }

    func setFollow(_ on: Bool, authorID: UUID, userID: UUID) async throws {
        let f = Follow(follower: userID, following: authorID)
        store.follows.removeAll { $0 == f }
        if on { store.follows.append(f) }
        persist()
    }

    func followCounts(userID: UUID) async throws -> FollowCounts {
        FollowCounts(followers: store.follows.filter { $0.following == userID }.count,
                     following: store.follows.filter { $0.follower == userID }.count)
    }

    // MARK: Bookmarks

    func bookmarkedIDs(userID: UUID) async throws -> Set<UUID> {
        Set(store.bookmarks.filter { $0.userID == userID }.map(\.articleID))
    }

    func bookmarks(userID: UUID) async throws -> [Article] {
        await pause()
        return store.bookmarks
            .filter { $0.userID == userID }
            .sorted { $0.date > $1.date }
            .compactMap { store.articles[$0.articleID] }
            .map(hydrate)
    }

    func setBookmark(_ on: Bool, articleID: UUID, userID: UUID) async throws {
        store.bookmarks.removeAll { $0.userID == userID && $0.articleID == articleID }
        if on { store.bookmarks.append(Mark(userID: userID, articleID: articleID, date: .now)) }
        persist()
    }

    // MARK: Collections

    private func makeCollection(_ r: CollectionRecord) -> ReadingCollection {
        ReadingCollection(id: r.id, userID: r.userID, name: r.name, createdAt: r.createdAt,
                          itemCount: store.items.filter { $0.collectionID == r.id }.count)
    }

    func collections(userID: UUID) async throws -> [ReadingCollection] {
        await pause()
        return store.collections
            .filter { $0.userID == userID }
            .sorted { $0.createdAt > $1.createdAt }
            .map(makeCollection)
    }

    func createCollection(name: String, userID: UUID) async throws -> ReadingCollection {
        let record = CollectionRecord(id: UUID(), userID: userID, name: name, createdAt: .now)
        store.collections.append(record)
        persist()
        return makeCollection(record)
    }

    func deleteCollection(id: UUID) async throws {
        store.collections.removeAll { $0.id == id }
        store.items.removeAll { $0.collectionID == id }
        persist()
    }

    func articles(inCollection id: UUID) async throws -> [Article] {
        await pause()
        return store.items
            .filter { $0.collectionID == id }
            .sorted { $0.date > $1.date }
            .compactMap { store.articles[$0.articleID] }
            .map(hydrate)
    }

    func setArticle(_ articleID: UUID, inCollection collectionID: UUID, included: Bool) async throws {
        store.items.removeAll { $0.collectionID == collectionID && $0.articleID == articleID }
        if included { store.items.append(CollectionItem(collectionID: collectionID, articleID: articleID, date: .now)) }
        persist()
    }

    func collectionIDs(containing articleID: UUID, userID: UUID) async throws -> Set<UUID> {
        let mine = Set(store.collections.filter { $0.userID == userID }.map(\.id))
        return Set(store.items.filter { $0.articleID == articleID && mine.contains($0.collectionID) }.map(\.collectionID))
    }

    // MARK: History

    func history(userID: UUID) async throws -> [Article] {
        await pause()
        return store.history
            .filter { $0.userID == userID }
            .sorted { $0.date > $1.date }
            .compactMap { store.articles[$0.articleID] }
            .map(hydrate)
    }
}
