import SwiftUI

struct LibraryView: View {
    @Environment(AppState.self) private var app
    @State private var section: Section = .saved
    @State private var saved: [Article] = []
    @State private var collections: [ReadingCollection] = []
    @State private var history: [Article] = []
    @State private var isLoading = true
    @State private var showNewCollection = false
    @State private var newCollectionName = ""

    enum Section: String, CaseIterable { case saved = "Saved", collections = "Collections", history = "History" }

    var body: some View {
        NavigationStack {
            List {
                Picker("Section", selection: $section) {
                    ForEach(Section.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .listRowSeparator(.hidden)
                .listRowBackground(Theme.paper)

                switch section {
                case .saved: savedSection
                case .collections: collectionsSection
                case .history: historySection
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Theme.paper)
            .navigationTitle("Library")
            .toolbar {
                if section == .collections {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { showNewCollection = true } label: { Image(systemName: "plus") }
                            .accessibilityLabel("New collection")
                    }
                }
            }
            .alert("New collection", isPresented: $showNewCollection) {
                TextField("Name", text: $newCollectionName)
                Button("Cancel", role: .cancel) { newCollectionName = "" }
                Button("Create") { Task { await createCollection() } }
            }
            .task(id: app.libraryVersion) { await load() }
            .refreshable { await load() }
            .appDestinations()
        }
    }

    // MARK: Sections

    @ViewBuilder
    private var savedSection: some View {
        if isLoading && saved.isEmpty {
            loadingRow
        } else if saved.isEmpty {
            empty("bookmark", "Nothing saved yet", "Tap the bookmark on any story to keep it here for later.")
        } else {
            ForEach(saved) { article in
                NavigationLink(value: Route.article(article)) { ArticleRow(article: article) }
                    .listRowBackground(Theme.paper)
                    .swipeActions {
                        Button(role: .destructive) {
                            withAnimation { saved.removeAll { $0.id == article.id } }
                            app.toggleBookmark(article.id)
                        } label: { Label("Remove", systemImage: "bookmark.slash") }
                    }
            }
        }
    }

    @ViewBuilder
    private var collectionsSection: some View {
        if isLoading && collections.isEmpty {
            loadingRow
        } else if collections.isEmpty {
            empty("folder", "No collections", "Group stories into reading lists — tap + to create your first.")
        } else {
            ForEach(collections) { collection in
                NavigationLink(value: Route.collection(collection)) {
                    HStack(spacing: 14) {
                        Image(systemName: "folder")
                            .font(.system(size: 18, weight: .light))
                            .foregroundStyle(Theme.accent)
                            .frame(width: 44, height: 44)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.accentSoft))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(collection.name)
                                .font(.system(.headline, design: .serif))
                                .foregroundStyle(Theme.ink)
                            Text("\(collection.itemCount) \(collection.itemCount == 1 ? "story" : "stories")")
                                .font(.footnote).foregroundStyle(Theme.inkTertiary)
                        }
                    }
                    .padding(.vertical, 6)
                }
                .listRowBackground(Theme.paper)
                .swipeActions {
                    Button(role: .destructive) { Task { await deleteCollection(collection) } } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var historySection: some View {
        if isLoading && history.isEmpty {
            loadingRow
        } else if history.isEmpty {
            empty("clock", "No reading history", "Stories you open will appear here.")
        } else {
            ForEach(history) { article in
                NavigationLink(value: Route.article(article)) { ArticleRow(article: article) }
                    .listRowBackground(Theme.paper)
            }
        }
    }

    private var loadingRow: some View {
        ProgressView().frame(maxWidth: .infinity).padding(.top, 40).listRowBackground(Theme.paper).listRowSeparator(.hidden)
    }

    private func empty(_ symbol: String, _ title: String, _ message: String) -> some View {
        EmptyStateView(symbol: symbol, title: title, message: message)
            .listRowSeparator(.hidden)
            .listRowBackground(Theme.paper)
    }

    // MARK: Data

    private func load() async {
        guard let uid = app.userID else { return }
        if let s = try? await app.backend.bookmarks(userID: uid) { saved = s }
        if let c = try? await app.backend.collections(userID: uid) { collections = c }
        if let h = try? await app.backend.history(userID: uid) { history = h }
        isLoading = false
    }

    private func createCollection() async {
        let name = newCollectionName.trimmed
        newCollectionName = ""
        guard let uid = app.userID, !name.isEmpty else { return }
        do {
            _ = try await app.backend.createCollection(name: name, userID: uid)
            Haptics.success()
            app.libraryVersion += 1
        } catch {
            app.show(error: error)
        }
    }

    private func deleteCollection(_ collection: ReadingCollection) async {
        withAnimation { collections.removeAll { $0.id == collection.id } }
        do {
            try await app.backend.deleteCollection(id: collection.id)
            app.libraryVersion += 1
        } catch {
            app.show(error: error)
            await load()
        }
    }
}

struct CollectionDetailView: View {
    let collection: ReadingCollection
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var articles: [Article] = []
    @State private var isLoading = true
    @State private var confirmDelete = false

    var body: some View {
        List {
            if isLoading && articles.isEmpty {
                ProgressView().frame(maxWidth: .infinity).listRowBackground(Theme.paper)
            } else if articles.isEmpty {
                EmptyStateView(symbol: "folder", title: "This collection is empty",
                               message: "Open a story and choose “Add to collection” to save it here.")
                    .listRowSeparator(.hidden)
                    .listRowBackground(Theme.paper)
            } else {
                ForEach(articles) { article in
                    NavigationLink(value: Route.article(article)) { ArticleRow(article: article) }
                        .listRowBackground(Theme.paper)
                        .swipeActions {
                            Button(role: .destructive) { Task { await remove(article) } } label: {
                                Label("Remove", systemImage: "minus.circle")
                            }
                        }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Theme.paper)
        .navigationTitle(collection.name)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button(role: .destructive) { confirmDelete = true } label: {
                        Label("Delete collection", systemImage: "trash")
                    }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
        .confirmationDialog("Delete “\(collection.name)”?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete collection", role: .destructive) { Task { await deleteCollection() } }
        } message: {
            Text("The stories themselves won't be affected.")
        }
        .task(id: app.libraryVersion) {
            articles = (try? await app.backend.articles(inCollection: collection.id)) ?? articles
            isLoading = false
        }
    }

    private func remove(_ article: Article) async {
        withAnimation { articles.removeAll { $0.id == article.id } }
        do {
            try await app.backend.setArticle(article.id, inCollection: collection.id, included: false)
            app.libraryVersion += 1
        } catch {
            app.show(error: error)
        }
    }

    private func deleteCollection() async {
        do {
            try await app.backend.deleteCollection(id: collection.id)
            app.libraryVersion += 1
            dismiss()
        } catch {
            app.show(error: error)
        }
    }
}
