import SwiftUI

struct HomeView: View {
    @Binding var selectedTab: AppTab
    @Environment(AppState.self) private var app

    @State private var kind: FeedKind = .forYou
    @State private var articles: [Article] = []
    @State private var trending: [Article] = []
    @State private var isLoading = true
    @State private var errorMessage: String?

    private struct LoadKey: Hashable { let kind: FeedKind; let version: Int }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                    header
                    Section {
                        content
                    } header: {
                        FeedTabs(selection: $kind)
                    }
                }
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            }
            .background(Theme.paper)
            .refreshable { await load() }
            .task(id: LoadKey(kind: kind, version: app.articlesVersion)) { await load() }
            .toolbar(.hidden, for: .navigationBar)
            .appDestinations()
        }
    }

    // MARK: Sections

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Wordmark(size: 26)
                Spacer()
                Button { selectedTab = .explore } label: {
                    Image(systemName: "magnifyingglass").font(.system(size: 17)).foregroundStyle(Theme.ink)
                        .frame(width: 36, height: 36)
                }
                .accessibilityLabel("Search")
                Button { selectedTab = .write } label: {
                    Image(systemName: "square.and.pencil").font(.system(size: 17)).foregroundStyle(Theme.ink)
                        .frame(width: 36, height: 36)
                }
                .accessibilityLabel("Write a story")
            }
            .padding(.bottom, 18)

            Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide)).uppercased())
                .font(Typo.eyebrow).tracking(1.4)
                .foregroundStyle(Theme.inkTertiary)
            Text("\(greeting), \(app.currentUser?.firstName ?? "reader").")
                .font(.system(.title, design: .serif, weight: .semibold))
                .foregroundStyle(Theme.ink)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 16)
    }

    @ViewBuilder
    private var content: some View {
        if isLoading && articles.isEmpty {
            ForEach(0..<4, id: \.self) { _ in ArticleRowSkeleton().padding(.horizontal, 20) }
        } else if let errorMessage, articles.isEmpty {
            EmptyStateView(symbol: "wifi.exclamationmark", title: "Couldn't load stories",
                           message: errorMessage, actionTitle: "Try again") { Task { await load() } }
        } else if articles.isEmpty {
            emptyState
        } else {
            if let first = articles.first {
                NavigationLink(value: Route.article(first)) { FeaturedArticleCard(article: first) }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 20)
                    .padding(.top, 20)
            }
            if kind == .forYou, !trending.isEmpty {
                TrendingStrip(articles: trending).padding(.vertical, 8)
            }
            ForEach(articles.dropFirst()) { article in
                VStack(spacing: 0) {
                    NavigationLink(value: Route.article(article)) { ArticleRow(article: article) }
                        .buttonStyle(.plain)
                    Divider().overlay(Theme.hairline)
                }
                .padding(.horizontal, 20)
            }
            Text("You're all caught up.")
                .font(.system(.footnote, design: .serif).italic())
                .foregroundStyle(Theme.inkTertiary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 32)
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        switch kind {
        case .following:
            EmptyStateView(symbol: "person.2", title: "No stories yet",
                           message: "Follow writers you enjoy and their new stories will appear here.",
                           actionTitle: "Find writers") { selectedTab = .explore }
        default:
            EmptyStateView(symbol: "text.book.closed", title: "Nothing here yet",
                           message: "Be the first — publish a story and it'll show up here.",
                           actionTitle: "Write a story") { selectedTab = .write }
        }
    }

    private var greeting: String {
        switch Calendar.current.component(.hour, from: .now) {
        case 5..<12: "Good morning"
        case 12..<18: "Good afternoon"
        default: "Good evening"
        }
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            articles = try await app.backend.feed(kind, for: app.currentUser)
            if kind == .forYou {
                trending = try await app.backend.trending(limit: 6)
            }
            errorMessage = nil
        } catch is CancellationError {
            return
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct FeedTabs: View {
    @Binding var selection: FeedKind
    @Namespace private var underline

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 26) {
                ForEach(FeedKind.allCases) { kind in
                    Button {
                        withAnimation(.snappy) { selection = kind }
                    } label: {
                        VStack(spacing: 9) {
                            Text(kind.rawValue)
                                .font(.subheadline.weight(selection == kind ? .semibold : .regular))
                                .foregroundStyle(selection == kind ? Theme.ink : Theme.inkSecondary)
                            ZStack {
                                Color.clear.frame(height: 2)
                                if selection == kind {
                                    Capsule().fill(Theme.ink).frame(height: 2)
                                        .matchedGeometryEffect(id: "underline", in: underline)
                                }
                            }
                        }
                        .fixedSize()
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            Divider().overlay(Theme.hairline)
        }
        .background(Theme.paper)
    }
}
