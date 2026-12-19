import SwiftUI

private struct ContentFrameKey: PreferenceKey {
    static let defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) { value = nextValue() }
}

struct ArticleDetailView: View {
    let articleID: UUID
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss

    @State private var article: Article?
    @State private var moreFromAuthor: [Article] = []
    @State private var loadError: String?
    @State private var progress: CGFloat = 0
    @State private var showCollections = false
    @State private var editing: EditorSession?
    @State private var confirmDelete = false
    @State private var didRecordView = false

    init(articleID: UUID, preview: Article? = nil) {
        self.articleID = articleID
        _article = State(initialValue: preview)
    }

    private var isOwn: Bool { article?.authorID == app.userID }

    var body: some View {
        GeometryReader { outer in
            ScrollView {
                if let article {
                    reader(article)
                        .background(
                            GeometryReader { g in
                                Color.clear.preference(key: ContentFrameKey.self, value: g.frame(in: .named("reader")))
                            }
                        )
                } else if let loadError {
                    EmptyStateView(symbol: "doc.text.magnifyingglass", title: "Story unavailable", message: loadError)
                } else {
                    ProgressView().padding(.top, 140).frame(maxWidth: .infinity)
                }
            }
            .coordinateSpace(name: "reader")
            .onPreferenceChange(ContentFrameKey.self) { frame in
                let scrollable = max(frame.height - outer.size.height, 1)
                progress = min(max(-frame.minY / scrollable, 0), 1)
            }
        }
        .background(Theme.paper)
        .overlay(alignment: .top) {
            GeometryReader { g in
                Rectangle().fill(Theme.accent).frame(width: g.size.width * progress, height: 2)
            }
            .frame(height: 2)
            .opacity(progress > 0.01 ? 1 : 0)
            .animation(.linear(duration: 0.1), value: progress)
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbarContent }
        .task { await load() }
        .onChange(of: app.articlesVersion) { _, _ in Task { await load() } }
        .sheet(isPresented: $showCollections) { AddToCollectionSheet(articleID: articleID) }
        .fullScreenCover(item: $editing) { session in EditorView(session: session) }
        .confirmationDialog("Delete this story?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete story", role: .destructive) { Task { await delete() } }
        } message: {
            Text("This can't be undone.")
        }
    }

    // MARK: Reader

    private func reader(_ article: Article) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let topic = article.topicInfo {
                NavigationLink(value: Route.topic(topic)) {
                    Text(topic.name.uppercased()).font(Typo.eyebrow).tracking(1.4).foregroundStyle(Theme.accent)
                }
                .buttonStyle(.plain)
                .padding(.bottom, 14)
            }

            Text(article.displayTitle)
                .font(Typo.articleTitle)
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)

            if !article.subtitle.isEmpty {
                Text(article.subtitle)
                    .font(Typo.subtitle)
                    .foregroundStyle(Theme.inkSecondary)
                    .padding(.top, 12)
                    .fixedSize(horizontal: false, vertical: true)
            }

            authorRow(article).padding(.vertical, 22)

            if let cover = article.coverURL {
                CoverImage(urlString: cover)
                    .aspectRatio(3 / 2, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .padding(.bottom, 30)
            }

            if article.status == .draft {
                Label("Draft — only you can see this", systemImage: "lock")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Theme.inkSecondary)
                    .padding(.bottom, 20)
            }

            MarkdownView(markdown: article.body)

            if !article.tags.isEmpty {
                FlowLayout(spacing: 8) {
                    ForEach(article.tags, id: \.self) { tag in
                        Text(tag)
                            .font(.footnote)
                            .foregroundStyle(Theme.inkSecondary)
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(Capsule().fill(Theme.placeholder))
                    }
                }
                .padding(.top, 36)
            }

            actionBar(article).padding(.vertical, 28)

            if let author = article.author {
                authorCard(author).padding(.top, 8)
            }

            if !moreFromAuthor.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    SectionHeader(title: "More from \(article.author?.firstName ?? "this writer")")
                        .padding(.bottom, 4)
                    ForEach(moreFromAuthor) { other in
                        NavigationLink(value: Route.article(other)) { ArticleRow(article: other, showsAuthor: false) }
                            .buttonStyle(.plain)
                        Divider().overlay(Theme.hairline)
                    }
                }
                .padding(.top, 36)
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 12)
        .padding(.bottom, 56)
        .frame(maxWidth: 680)
        .frame(maxWidth: .infinity)
    }

    private func authorRow(_ article: Article) -> some View {
        HStack(spacing: 12) {
            NavigationLink(value: Route.profile(article.authorID)) {
                HStack(spacing: 12) {
                    AvatarView(profile: article.author, size: 42)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(article.author?.name ?? "Unknown writer")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.ink)
                        ArticleMetaText(article: article)
                    }
                }
            }
            .buttonStyle(.plain)
            Spacer()
            FollowButton(authorID: article.authorID)
        }
    }

    private func actionBar(_ article: Article) -> some View {
        HStack(spacing: 4) {
            BookmarkButton(articleID: article.id)
            Button { showCollections = true } label: {
                Image(systemName: "folder.badge.plus").frame(width: 34, height: 34)
            }
            .accessibilityLabel("Add to collection")
            ShareLink(item: shareText(article)) {
                Image(systemName: "square.and.arrow.up").frame(width: 34, height: 34)
            }
            Spacer()
            if article.status == .published {
                Label(article.views.compact, systemImage: "eye")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkTertiary)
            }
        }
        .foregroundStyle(Theme.inkSecondary)
        .padding(.vertical, 6)
        .overlay(alignment: .top) { Divider().overlay(Theme.hairline) }
        .overlay(alignment: .bottom) { Divider().overlay(Theme.hairline) }
    }

    private func authorCard(_ author: Profile) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                NavigationLink(value: Route.profile(author.id)) { AvatarView(profile: author, size: 56) }
                    .buttonStyle(.plain)
                Spacer()
                FollowButton(authorID: author.id, compact: false)
            }
            Text("Written by \(author.name)")
                .font(.system(.title3, design: .serif, weight: .bold))
                .foregroundStyle(Theme.ink)
            if !author.bio.isEmpty {
                Text(author.bio).font(.subheadline).foregroundStyle(Theme.inkSecondary)
            }
        }
        .padding(20)
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.surface))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.hairline, lineWidth: 1))
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            if let article {
                BookmarkButton(articleID: article.id)
                Menu {
                    Button { showCollections = true } label: { Label("Add to collection", systemImage: "folder.badge.plus") }
                    ShareLink(item: shareText(article)) { Label("Share", systemImage: "square.and.arrow.up") }
                    if isOwn {
                        Divider()
                        Button { editing = EditorSession(article: article) } label: { Label("Edit story", systemImage: "pencil") }
                        Button(role: .destructive) { confirmDelete = true } label: { Label("Delete story", systemImage: "trash") }
                    }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 34, height: 34)
                }
                .accessibilityLabel("More")
            }
        }
    }

    // MARK: Actions

    private func shareText(_ article: Article) -> String {
        "“\(article.displayTitle)” by \(article.author?.name ?? "a writer") — on Margin"
    }

    private func load() async {
        do {
            let fresh = try await app.backend.article(id: articleID)
            article = fresh
            loadError = nil
            if !didRecordView, let uid = app.userID, fresh.status == .published {
                didRecordView = true
                await app.backend.recordView(articleID: articleID, userID: uid)
                app.libraryVersion += 1
            }
            let others = (try? await app.backend.articles(byAuthor: fresh.authorID, status: .published)) ?? []
            moreFromAuthor = Array(others.filter { $0.id != fresh.id }.prefix(3))
        } catch is CancellationError {
            return
        } catch {
            if article == nil { loadError = error.localizedDescription }
        }
    }

    private func delete() async {
        do {
            try await app.backend.deleteArticle(id: articleID)
            app.articlesVersion += 1
            app.libraryVersion += 1
            app.show("Story deleted")
            dismiss()
        } catch {
            app.show(error: error)
        }
    }
}

// MARK: - Add to collection

struct AddToCollectionSheet: View {
    let articleID: UUID
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var collections: [ReadingCollection] = []
    @State private var memberships: Set<UUID> = []
    @State private var newName = ""
    @State private var isLoading = true

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        TextField("New collection", text: $newName)
                            .submitLabel(.done)
                            .onSubmit { Task { await create() } }
                        Button("Create") { Task { await create() } }
                            .disabled(newName.trimmed.isEmpty)
                    }
                }
                Section {
                    if isLoading {
                        ProgressView()
                    } else if collections.isEmpty {
                        Text("No collections yet. Create one above.").foregroundStyle(Theme.inkSecondary)
                    }
                    ForEach(collections) { collection in
                        Button { Task { await toggle(collection) } } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(collection.name).foregroundStyle(Theme.ink)
                                    Text("\(collection.itemCount) \(collection.itemCount == 1 ? "story" : "stories")")
                                        .font(.caption).foregroundStyle(Theme.inkTertiary)
                                }
                                Spacer()
                                Image(systemName: memberships.contains(collection.id) ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(memberships.contains(collection.id) ? Theme.accent : Theme.inkTertiary)
                                    .font(.title3)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Save to collection")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .task { await load() }
        }
        .presentationDetents([.medium, .large])
    }

    private func load() async {
        guard let uid = app.userID else { return }
        collections = (try? await app.backend.collections(userID: uid)) ?? []
        memberships = (try? await app.backend.collectionIDs(containing: articleID, userID: uid)) ?? []
        isLoading = false
    }

    private func create() async {
        guard let uid = app.userID, !newName.trimmed.isEmpty else { return }
        do {
            let c = try await app.backend.createCollection(name: newName.trimmed, userID: uid)
            newName = ""
            try await app.backend.setArticle(articleID, inCollection: c.id, included: true)
            Haptics.success()
            app.libraryVersion += 1
            await load()
        } catch {
            app.show(error: error)
        }
    }

    private func toggle(_ collection: ReadingCollection) async {
        let include = !memberships.contains(collection.id)
        if include { memberships.insert(collection.id) } else { memberships.remove(collection.id) }
        Haptics.tap()
        do {
            try await app.backend.setArticle(articleID, inCollection: collection.id, included: include)
            app.libraryVersion += 1
            await load()
        } catch {
            app.show(error: error)
            await load()
        }
    }
}
