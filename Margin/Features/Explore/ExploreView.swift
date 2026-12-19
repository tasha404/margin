import SwiftUI

struct ExploreView: View {
    @Environment(AppState.self) private var app
    @State private var query = ""
    @State private var results = SearchResults()
    @State private var isSearching = false
    @State private var trending: [Article] = []
    @State private var latest: [Article] = []

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        NavigationStack {
            ScrollView {
                Group {
                    if query.trimmed.isEmpty { discover } else { searchResults }
                }
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            }
            .background(Theme.paper)
            .navigationTitle("Explore")
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "Search stories, writers, topics")
            .task(id: query) { await search() }
            .task(id: app.articlesVersion) { await loadDiscover() }
            .refreshable { await loadDiscover() }
            .appDestinations()
        }
    }

    // MARK: Discover

    private var discover: some View {
        VStack(alignment: .leading, spacing: 28) {
            VStack(alignment: .leading, spacing: 14) {
                SectionHeader(title: "Topics")
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(Topic.all) { topic in
                        NavigationLink(value: Route.topic(topic)) { TopicTile(topic: topic) }
                            .buttonStyle(.plain)
                    }
                }
            }

            if !trending.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    SectionHeader(title: "Trending now")
                    ForEach(Array(trending.enumerated()), id: \.element.id) { index, article in
                        NavigationLink(value: Route.article(article)) {
                            TrendingCard(rank: index + 1, article: article)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 12)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if index < trending.count - 1 { Divider().overlay(Theme.hairline) }
                    }
                }
            }

            if !latest.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    SectionHeader(title: "Fresh stories")
                    ForEach(latest) { article in
                        NavigationLink(value: Route.article(article)) { ArticleRow(article: article) }
                            .buttonStyle(.plain)
                        Divider().overlay(Theme.hairline)
                    }
                }
            }
        }
        .padding(20)
    }

    // MARK: Results

    @ViewBuilder
    private var searchResults: some View {
        if isSearching && results.isEmpty {
            ProgressView().padding(.top, 80)
        } else if results.isEmpty {
            EmptyStateView(symbol: "magnifyingglass", title: "No results",
                           message: "Try a different word, a writer's name, or a topic.")
        } else {
            VStack(alignment: .leading, spacing: 24) {
                if !results.topics.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeader(title: "Topics")
                        FlowLayout(spacing: 8) {
                            ForEach(results.topics) { topic in
                                NavigationLink(value: Route.topic(topic)) {
                                    TopicChip(title: topic.name, symbol: topic.symbol)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                if !results.writers.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        SectionHeader(title: "Writers")
                        ForEach(results.writers) { writer in
                            NavigationLink(value: Route.profile(writer.id)) { WriterRow(profile: writer) }
                                .buttonStyle(.plain)
                        }
                    }
                }
                if !results.articles.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        SectionHeader(title: "Stories")
                        ForEach(results.articles) { article in
                            NavigationLink(value: Route.article(article)) { ArticleRow(article: article) }
                                .buttonStyle(.plain)
                            Divider().overlay(Theme.hairline)
                        }
                    }
                }
            }
            .padding(20)
        }
    }

    private func loadDiscover() async {
        trending = (try? await app.backend.trending(limit: 5)) ?? trending
        latest = (try? await app.backend.feed(.latest, for: app.currentUser)) ?? latest
    }

    private func search() async {
        let q = query.trimmed
        guard !q.isEmpty else { results = SearchResults(); return }
        try? await Task.sleep(for: .milliseconds(300))   // debounce
        guard !Task.isCancelled else { return }
        isSearching = true
        defer { isSearching = false }
        if let r = try? await app.backend.search(q), !Task.isCancelled { results = r }
    }
}

struct TopicTile: View {
    let topic: Topic
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: topic.symbol)
                .font(.system(size: 15))
                .foregroundStyle(Theme.accent)
                .frame(width: 22)
            Text(topic.name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.ink)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 16)
        .background(RoundedRectangle(cornerRadius: 10).fill(Theme.surface))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.hairline, lineWidth: 1))
    }
}

// MARK: - Topic page

struct TopicView: View {
    let topic: Topic
    @Environment(AppState.self) private var app
    @State private var articles: [Article] = []
    @State private var isLoading = true

    private var isFollowed: Bool { app.currentUser?.interests.contains(topic.slug) ?? false }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 14) {
                    Image(systemName: topic.symbol)
                        .font(.system(size: 26, weight: .light))
                        .foregroundStyle(Theme.accent)
                    Text(topic.name).font(Typo.display).foregroundStyle(Theme.ink)
                    Text("\(articles.count) \(articles.count == 1 ? "story" : "stories")")
                        .font(.subheadline).foregroundStyle(Theme.inkSecondary)
                    Button { Task { await toggleInterest() } } label: {
                        Label(isFollowed ? "Following topic" : "Follow topic",
                              systemImage: isFollowed ? "checkmark" : "plus")
                    }
                    .buttonStyle(PillButtonStyle(filled: !isFollowed, compact: true))
                }
                .padding(.bottom, 20)

                Divider().overlay(Theme.hairline)

                if isLoading && articles.isEmpty {
                    ForEach(0..<3, id: \.self) { _ in ArticleRowSkeleton() }
                } else if articles.isEmpty {
                    EmptyStateView(symbol: topic.symbol, title: "No \(topic.name.lowercased()) stories yet",
                                   message: "Check back soon, or write the first one.")
                } else {
                    ForEach(articles) { article in
                        NavigationLink(value: Route.article(article)) { ArticleRow(article: article) }
                            .buttonStyle(.plain)
                        Divider().overlay(Theme.hairline)
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.paper)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: app.articlesVersion) {
            articles = (try? await app.backend.articles(topic: topic.slug)) ?? articles
            isLoading = false
        }
    }

    private func toggleInterest() async {
        guard let user = app.currentUser else { return }
        var interests = user.interests
        if isFollowed { interests.removeAll { $0 == topic.slug } } else { interests.append(topic.slug) }
        guard !interests.isEmpty else {
            app.show("Keep at least one topic you follow.", isError: true)
            return
        }
        Haptics.tap()
        do { try await app.updateInterests(interests) } catch { app.show(error: error) }
    }
}
