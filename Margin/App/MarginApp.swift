import SwiftUI
import UIKit

@main
struct MarginApp: App {
    @State private var app = AppState()
    @AppStorage("appearance") private var appearance: Appearance = .system

    init() {
        MarginApp.configureNavigationBar()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(app)
                .preferredColorScheme(appearance.colorScheme)
                .tint(Theme.accent)
        }
    }

    private static func configureNavigationBar() {
        let base = UIFontDescriptor.preferredFontDescriptor(withTextStyle: .largeTitle)
        if let serif = base.withDesign(.serif)?.withSymbolicTraits(.traitBold) {
            UINavigationBar.appearance().largeTitleTextAttributes = [.font: UIFont(descriptor: serif, size: 34)]
        }
        let inline = UIFontDescriptor.preferredFontDescriptor(withTextStyle: .headline)
        if let serif = inline.withDesign(.serif)?.withSymbolicTraits(.traitBold) {
            UINavigationBar.appearance().titleTextAttributes = [.font: UIFont(descriptor: serif, size: 17)]
        }
    }
}

struct RootView: View {
    @Environment(AppState.self) private var app

    var body: some View {
        ZStack {
            switch app.phase {
            case .loading: SplashView()
            case .signedOut: WelcomeView()
            case .onboarding: TopicOnboardingView()
            case .ready: MainTabView()
            }
        }
        .animation(.easeInOut(duration: 0.35), value: app.phase)
        .overlay(alignment: .top) { BannerOverlay() }
        .task { await app.bootstrap() }
    }
}

enum AppTab: Hashable { case home, explore, write, library, profile }

struct MainTabView: View {
    @State private var tab: AppTab = .home

    var body: some View {
        TabView(selection: $tab) {
            HomeView(selectedTab: $tab)
                .tabItem { Label("Home", systemImage: "house") }
                .tag(AppTab.home)
            ExploreView()
                .tabItem { Label("Explore", systemImage: "magnifyingglass") }
                .tag(AppTab.explore)
            WriteHomeView()
                .tabItem { Label("Write", systemImage: "square.and.pencil") }
                .tag(AppTab.write)
            LibraryView()
                .tabItem { Label("Library", systemImage: "books.vertical") }
                .tag(AppTab.library)
            MyProfileView()
                .tabItem { Label("Profile", systemImage: "person.crop.circle") }
                .tag(AppTab.profile)
        }
    }
}

struct SplashView: View {
    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()
            Wordmark(size: 40)
        }
    }
}

struct BannerOverlay: View {
    @Environment(AppState.self) private var app

    var body: some View {
        if let banner = app.banner {
            HStack(spacing: 10) {
                Image(systemName: banner.isError ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                    .foregroundStyle(banner.isError ? Color.red : Theme.accent)
                Text(banner.message)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(.regularMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 0.5))
            .shadow(color: .black.opacity(0.08), radius: 16, y: 6)
            .padding(.top, 8)
            .padding(.horizontal, 24)
            .transition(.move(edge: .top).combined(with: .opacity))
            .onTapGesture { withAnimation { app.banner = nil } }
        }
    }
}
