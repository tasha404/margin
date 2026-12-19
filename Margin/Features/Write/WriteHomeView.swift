import SwiftUI

struct WriteHomeView: View {
    @Environment(AppState.self) private var app
    @State private var drafts: [Article] = []
    @State private var published: [Article] = []
    @State private var section: Section = .drafts
    @State private var editing: EditorSession?
    @State private var pendingDelete: Article?
    @State private var isLoading = true

    enum Section: String, CaseIterable { case drafts = "Drafts", published = "Published" }

    private var items: [Article] { section == .drafts ? drafts : published }

    var body: some View {
        NavigationStack {
            List {
                newStoryCard
                    .listRowInsets(EdgeInsets(top: 8, leading: 20, bottom: 16, trailing: 20))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Theme.paper)

                Picker("Section", selection: $section) {
                    ForEach(Section.allCases, id: \.self) { s in
                        Text("\(s.rawValue) (\(s == .drafts ? drafts.count : published.count))").tag(s)
                    }
                }
                .pickerStyle(.segmented)
                .listRowSeparator(.hidden)
                .listRowBackground(Theme.paper)

                if isLoading && items.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).listRowBackground(Theme.paper)
                } else if items.isEmpty {
                    EmptyStateView(
                        symbol: section == .drafts ? "doc.text" : "paperplane",
                        title: section == .drafts ? "No drafts" : "Nothing published yet",
                        message: section == .drafts
                            ? "Unfinished stories are saved here automatically when you close the editor."
                            : "When you publish a story, it'll live here."
                    )
                    .listRowSeparator(.hidden)
                    .listRowBackground(Theme.paper)
                } else {
                    ForEach(items) { article in
                        Button { editing = EditorSession(article: article) } label: {
                            MyStoryRow(article: article)
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(Theme.paper)
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) { pendingDelete = article } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                        .contextMenu {
                            Button { editing = EditorSession(article: article) } label: { Label("Edit", systemImage: "pencil") }
                            if article.status == .published {
                                NavigationLink(value: Route.article(article)) { Label("View story", systemImage: "eye") }
                            }
                            Button(role: .destructive) { pendingDelete = article } label: { Label("Delete", systemImage: "trash") }
                        }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Theme.paper)
            .navigationTitle("Write")
            .task(id: app.articlesVersion) { await load() }
            .refreshable { await load() }
            .fullScreenCover(item: $editing) { session in EditorView(session: session) }
            .confirmationDialog("Delete “\(pendingDelete?.displayTitle ?? "")”?",
                                isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                                titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    if let a = pendingDelete { Task { await delete(a) } }
                }
            } message: {
                Text("This can't be undone.")
            }
            .appDestinations()
        }
    }

    private var newStoryCard: some View {
        Button { editing = EditorSession(article: nil) } label: {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 22, weight: .light))
                    .foregroundStyle(Theme.accent)
                Text("Start a new story")
                    .font(.system(.title2, design: .serif, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Text("A quiet page, a formatting bar when you need it, and nothing else.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSecondary)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .background(RoundedRectangle(cornerRadius: 14).fill(Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.hairline, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func load() async {
        guard let uid = app.userID else { return }
        do {
            drafts = try await app.backend.articles(byAuthor: uid, status: .draft)
            published = try await app.backend.articles(byAuthor: uid, status: .published)
        } catch is CancellationError {
        } catch {
            app.show(error: error)
        }
        isLoading = false
    }

    private func delete(_ article: Article) async {
        do {
            try await app.backend.deleteArticle(id: article.id)
            app.articlesVersion += 1
            app.show("Story deleted")
        } catch {
            app.show(error: error)
        }
        pendingDelete = nil
    }
}

struct MyStoryRow: View {
    let article: Article

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(article.displayTitle)
                    .font(Typo.cardTitle)
                    .foregroundStyle(article.title.isEmpty ? Theme.inkTertiary : Theme.ink)
                    .lineLimit(2)
                if !article.excerpt.isEmpty {
                    Text(article.excerpt).font(.subheadline).foregroundStyle(Theme.inkSecondary).lineLimit(2)
                }
                HStack(spacing: 5) {
                    if article.status == .published {
                        Text("Published \(article.displayDate.editorialShort)")
                        Text("·")
                        Label(article.views.compact, systemImage: "eye").labelStyle(.titleAndIcon)
                    } else {
                        Text("Edited \(article.updatedAt.relativeShort)")
                        Text("·")
                        Text("\(article.readingMinutes) min read")
                    }
                }
                .font(.footnote)
                .foregroundStyle(Theme.inkTertiary)
            }
            Spacer(minLength: 0)
            if let cover = article.coverURL {
                CoverImage(urlString: cover)
                    .frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }
}
