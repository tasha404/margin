import SwiftUI

enum Route: Hashable {
    case article(Article)
    case articleID(UUID)
    case profile(UUID)
    case topic(Topic)
    case collection(ReadingCollection)
}

/// Opens the editor full-screen, either blank or with an existing article.
struct EditorSession: Identifiable {
    let id = UUID()
    var article: Article?
}

extension View {
    /// Attach once per NavigationStack root.
    func appDestinations() -> some View {
        navigationDestination(for: Route.self) { route in
            switch route {
            case .article(let article): ArticleDetailView(articleID: article.id, preview: article)
            case .articleID(let id): ArticleDetailView(articleID: id)
            case .profile(let id): ProfileView(userID: id)
            case .topic(let topic): TopicView(topic: topic)
            case .collection(let collection): CollectionDetailView(collection: collection)
            }
        }
    }
}
