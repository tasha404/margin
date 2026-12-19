import SwiftUI
import Observation

struct Banner: Identifiable, Equatable {
    let id = UUID()
    let message: String
    var isError = false
}

/// Global session + lightweight shared state (bookmarks, follows, banners).
@Observable
@MainActor
final class AppState {
    let backend: Backend

    private(set) var userID: UUID?
    private(set) var currentUser: Profile?
    private(set) var bookmarkedIDs: Set<UUID> = []
    private(set) var followingIDs: Set<UUID> = []
    private(set) var isRestoring = true
    var banner: Banner?

    /// Bumped when articles change (publish, edit, delete) so lists reload.
    var articlesVersion = 0
    /// Bumped when bookmarks / collections change.
    var libraryVersion = 0

    var isDemoMode: Bool { backend is MockBackend }

    enum Phase: Equatable { case loading, signedOut, onboarding, ready }

    var phase: Phase {
        if isRestoring { return .loading }
        guard userID != nil else { return .signedOut }
        if let user = currentUser, user.interests.isEmpty { return .onboarding }
        return .ready
    }

    init(backend: Backend? = nil) {
        if let backend {
            self.backend = backend
        } else if AppConfig.isSupabaseConfigured {
            #if canImport(Supabase)
            self.backend = SupabaseBackend()
            #else
            self.backend = MockBackend()   // Supabase package not added (e.g. Swift Playground)
            #endif
        } else {
            self.backend = MockBackend()
        }
    }

    // MARK: Session

    func bootstrap() async {
        guard isRestoring else { return }
        if let id = await backend.restoreSession() {
            await didAuthenticate(id)
        }
        isRestoring = false
    }

    func signIn(email: String, password: String) async throws {
        let id = try await backend.signIn(email: email, password: password)
        await didAuthenticate(id)
    }

    func signUp(email: String, password: String, username: String, displayName: String) async throws {
        let id = try await backend.signUp(email: email, password: password, username: username, displayName: displayName)
        await didAuthenticate(id)
    }

    func signOut() async {
        try? await backend.signOut()
        userID = nil
        currentUser = nil
        bookmarkedIDs = []
        followingIDs = []
    }

    private func didAuthenticate(_ id: UUID) async {
        userID = id
        currentUser = try? await backend.profile(id: id)
        bookmarkedIDs = (try? await backend.bookmarkedIDs(userID: id)) ?? []
        followingIDs = Set((try? await backend.followingIDs(userID: id)) ?? [])
    }

    func refreshCurrentUser() async {
        guard let id = userID else { return }
        if let p = try? await backend.profile(id: id) { currentUser = p }
    }

    func updateProfile(_ profile: Profile) async throws {
        currentUser = try await backend.updateProfile(profile)
    }

    func updateInterests(_ slugs: [String]) async throws {
        guard var user = currentUser else { throw BackendError.notAuthenticated }
        user.interests = slugs
        try await updateProfile(user)
        articlesVersion += 1
    }

    // MARK: Bookmarks & follows (optimistic)

    func toggleBookmark(_ articleID: UUID) {
        guard let uid = userID else { return }
        let on = !bookmarkedIDs.contains(articleID)
        if on { bookmarkedIDs.insert(articleID) } else { bookmarkedIDs.remove(articleID) }
        Haptics.tap()
        Task {
            do {
                try await backend.setBookmark(on, articleID: articleID, userID: uid)
                libraryVersion += 1
                if on { show("Saved to your library") }
            } catch {
                if on { bookmarkedIDs.remove(articleID) } else { bookmarkedIDs.insert(articleID) }
                show(error: error)
            }
        }
    }

    func isFollowing(_ authorID: UUID) -> Bool { followingIDs.contains(authorID) }

    func toggleFollow(_ authorID: UUID) {
        guard let uid = userID, uid != authorID else { return }
        let on = !followingIDs.contains(authorID)
        if on { followingIDs.insert(authorID) } else { followingIDs.remove(authorID) }
        Haptics.tap()
        Task {
            do {
                try await backend.setFollow(on, authorID: authorID, userID: uid)
            } catch {
                if on { followingIDs.remove(authorID) } else { followingIDs.insert(authorID) }
                show(error: error)
            }
        }
    }

    // MARK: Banners

    func show(_ message: String, isError: Bool = false) {
        let b = Banner(message: message, isError: isError)
        withAnimation(.spring(duration: 0.35)) { banner = b }
        Task {
            try? await Task.sleep(for: .seconds(2.6))
            if banner?.id == b.id { withAnimation(.easeOut(duration: 0.25)) { banner = nil } }
        }
    }

    func show(error: Error) {
        show(error.localizedDescription, isError: true)
    }
}
