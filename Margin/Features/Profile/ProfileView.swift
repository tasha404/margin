import SwiftUI
import PhotosUI

struct MyProfileView: View {
    @Environment(AppState.self) private var app

    var body: some View {
        NavigationStack {
            Group {
                if let id = app.userID {
                    ProfileView(userID: id)
                } else {
                    ProgressView()
                }
            }
            .appDestinations()
        }
    }
}

struct ProfileView: View {
    let userID: UUID
    @Environment(AppState.self) private var app
    @State private var fetchedProfile: Profile?
    @State private var stories: [Article] = []
    @State private var counts = FollowCounts()
    @State private var isLoading = true
    @State private var loadError: String?
    @State private var showEdit = false
    @State private var showSettings = false

    private var isSelf: Bool { app.userID == userID }
    private var profile: Profile? { isSelf ? (app.currentUser ?? fetchedProfile) : fetchedProfile }
    private var totalViews: Int { stories.reduce(0) { $0 + $1.views } }

    private struct ReloadKey: Hashable { let articles: Int; let following: Bool }

    var body: some View {
        ScrollView {
            if let profile {
                VStack(alignment: .leading, spacing: 0) {
                    header(profile)
                    stats.padding(.vertical, 22)
                    Divider().overlay(Theme.hairline)
                    storiesSection
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 40)
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            } else if let loadError {
                EmptyStateView(symbol: "person.crop.circle.badge.exclamationmark", title: "Profile unavailable",
                               message: loadError, actionTitle: "Try again") { Task { await load() } }
            } else {
                ProgressView().padding(.top, 120).frame(maxWidth: .infinity)
            }
        }
        .background(Theme.paper)
        .navigationTitle(isSelf ? "Profile" : "")
        .navigationBarTitleDisplayMode(isSelf ? .large : .inline)
        .toolbar {
            if isSelf {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Settings")
                }
            }
        }
        .task(id: ReloadKey(articles: app.articlesVersion, following: app.isFollowing(userID))) { await load() }
        .refreshable { await load() }
        .sheet(isPresented: $showEdit) { if let profile { EditProfileView(profile: profile) } }
        .sheet(isPresented: $showSettings) { SettingsView() }
    }

    private func header(_ profile: Profile) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                AvatarView(profile: profile, size: 76)
                Spacer()
                if isSelf {
                    Button("Edit profile") { showEdit = true }
                        .buttonStyle(PillButtonStyle(filled: false, compact: true))
                } else {
                    FollowButton(authorID: profile.id, compact: false)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(profile.name)
                    .font(.system(.title, design: .serif, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Text("@\(profile.username)")
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkTertiary)
            }
            if !profile.bio.isEmpty {
                Text(profile.bio)
                    .font(.system(.body, design: .serif))
                    .foregroundStyle(Theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if isSelf {
                Button("Add a short bio") { showEdit = true }
                    .font(.subheadline)
            }
        }
    }

    private var stats: some View {
        HStack(spacing: 0) {
            stat(counts.followers.compact, counts.followers == 1 ? "Follower" : "Followers")
            stat(counts.following.compact, "Following")
            stat("\(stories.count)", stories.count == 1 ? "Story" : "Stories")
            if isSelf { stat(totalViews.compact, "Views") }
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(.title3, design: .serif, weight: .bold))
                .foregroundStyle(Theme.ink)
            Text(label).font(.caption).foregroundStyle(Theme.inkTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var storiesSection: some View {
        if isLoading && stories.isEmpty {
            ForEach(0..<2, id: \.self) { _ in ArticleRowSkeleton() }
        } else if stories.isEmpty {
            EmptyStateView(symbol: "text.book.closed",
                           title: isSelf ? "You haven't published yet" : "No stories yet",
                           message: isSelf ? "Head to Write to start your first story." : "Check back soon.")
        } else {
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader(title: "Stories").padding(.top, 22)
                ForEach(stories) { article in
                    NavigationLink(value: Route.article(article)) {
                        VStack(alignment: .leading, spacing: 0) {
                            ArticleRow(article: article, showsAuthor: false)
                            if isSelf {
                                Label("\(article.views.compact) views", systemImage: "eye")
                                    .font(.caption)
                                    .foregroundStyle(Theme.inkTertiary)
                                    .padding(.bottom, 12)
                                    .padding(.top, -6)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    Divider().overlay(Theme.hairline)
                }
            }
        }
    }

    private func load() async {
        do {
            if isSelf {
                await app.refreshCurrentUser()
                if app.currentUser == nil { fetchedProfile = try await app.backend.profile(id: userID) }
            } else {
                fetchedProfile = try await app.backend.profile(id: userID)
            }
            stories = try await app.backend.articles(byAuthor: userID, status: .published)
            counts = try await app.backend.followCounts(userID: userID)
            loadError = nil
        } catch is CancellationError {
        } catch {
            if profile == nil { loadError = error.localizedDescription }
        }
        isLoading = false
    }
}

// MARK: - Edit profile

struct EditProfileView: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    let profile: Profile

    @State private var displayName: String
    @State private var username: String
    @State private var bio: String
    @State private var avatarItem: PhotosPickerItem?
    @State private var avatarData: Data?
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(profile: Profile) {
        self.profile = profile
        _displayName = State(initialValue: profile.displayName)
        _username = State(initialValue: profile.username)
        _bio = State(initialValue: profile.bio)
    }

    private var isValid: Bool { !displayName.trimmed.isEmpty && UsernameRules.isValid(username) && bio.count <= 160 }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    PhotosPicker(selection: $avatarItem, matching: .images) {
                        HStack(spacing: 14) {
                            Group {
                                if let avatarData, let image = UIImage(data: avatarData) {
                                    Image(uiImage: image).resizable().scaledToFill()
                                        .frame(width: 72, height: 72).clipShape(Circle())
                                } else {
                                    AvatarView(profile: profile, size: 72)
                                }
                            }
                            Text("Change photo").font(.subheadline.weight(.medium)).foregroundStyle(Theme.accent)
                        }
                    }

                    MarginField(title: "Name", text: $displayName, contentType: .name, autocapitalize: true)
                    MarginField(title: "Username", text: $username, contentType: .username)
                        .onChange(of: username) { _, new in
                            let cleaned = UsernameRules.clean(new)
                            if cleaned != new { username = cleaned }
                        }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Bio").font(.footnote.weight(.medium)).foregroundStyle(Theme.inkSecondary)
                        TextField("A sentence or two about you", text: $bio, axis: .vertical)
                            .lineLimit(3...6)
                            .padding(14)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.surface))
                            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.hairline, lineWidth: 1))
                        Text("\(bio.count)/160").font(.caption)
                            .foregroundStyle(bio.count > 160 ? .red : Theme.inkTertiary)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    if let errorMessage { Text(errorMessage).font(.footnote).foregroundStyle(.red) }
                }
                .padding(22)
            }
            .background(Theme.paper)
            .navigationTitle("Edit profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving { ProgressView() } else {
                        Button("Save") { Task { await save() } }.disabled(!isValid)
                    }
                }
            }
            .onChange(of: avatarItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        avatarData = ImageProcessor.jpegData(from: data, maxDimension: 600)
                    }
                }
            }
        }
    }

    private func save() async {
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            var updated = profile
            if let data = avatarData {
                let path = "\(profile.id.uuidString.lowercased())/avatar-\(UUID().uuidString.lowercased()).jpg"
                updated.avatarURL = try await app.backend.uploadImage(data, bucket: "avatars", path: path).absoluteString
            }
            updated.displayName = displayName.trimmed
            updated.username = username
            updated.bio = bio.trimmed
            try await app.updateProfile(updated)
            app.articlesVersion += 1
            Haptics.success()
            dismiss()
        } catch {
            let message = error.localizedDescription
            errorMessage = message.localizedCaseInsensitiveContains("duplicate") ? "That username is taken." : message
        }
    }
}

// MARK: - Settings

struct SettingsView: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @AppStorage("appearance") private var appearance: Appearance = .system
    @State private var confirmSignOut = false
    @State private var isSeeding = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Appearance") {
                    Picker("Theme", selection: $appearance) {
                        ForEach(Appearance.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Reading") {
                    NavigationLink("Topics you follow") { InterestsEditor() }
                }

                Section("Account") {
                    if let user = app.currentUser {
                        LabeledContent("Signed in as", value: "@\(user.username)")
                    }
                    Button("Sign out", role: .destructive) { confirmSignOut = true }
                }

                Section {
                    LabeledContent("Backend", value: app.isDemoMode ? "Demo (on-device)" : "Supabase")
                    if app.isDemoMode {
                        Button("Reset demo data", role: .destructive) {
                            (app.backend as? MockBackend)?.reset()
                            Task { await app.signOut() }
                            dismiss()
                        }
                    } else {
                        Button {
                            Task { await publishSamples() }
                        } label: {
                            HStack {
                                Text("Publish sample stories")
                                Spacer()
                                if isSeeding { ProgressView() }
                            }
                        }
                        .disabled(isSeeding)
                    }
                } header: {
                    Text("Developer")
                } footer: {
                    Text(app.isDemoMode
                         ? "Add your Supabase URL and anon key in AppConfig.swift to switch to the real backend."
                         : "Publishes the built-in sample stories under your account so feeds aren't empty during development.")
                }

                Section {
                    LabeledContent("Version", value: AppConfig.appVersion)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .confirmationDialog("Sign out of Margin?", isPresented: $confirmSignOut, titleVisibility: .visible) {
                Button("Sign out", role: .destructive) {
                    Task { await app.signOut() }
                    dismiss()
                }
            }
        }
    }

    private func publishSamples() async {
        guard let uid = app.userID else { return }
        isSeeding = true
        defer { isSeeding = false }
        do {
            for (index, story) in SampleData.stories.enumerated() {
                let date = Date.now.addingTimeInterval(-86_400 * Double(story.daysAgo) - Double(index))
                let input = ArticleInput(authorID: uid, title: story.title, subtitle: story.subtitle, body: story.body,
                                         coverURL: story.coverURL, topic: story.topic, tags: story.tags,
                                         status: .published, readingMinutes: ReadingTime.minutes(for: story.body),
                                         publishedAt: date, updatedAt: date)
                _ = try await app.backend.saveArticle(id: nil, input: input)
            }
            app.articlesVersion += 1
            app.show("Published \(SampleData.stories.count) sample stories")
        } catch {
            app.show(error: error)
        }
    }
}

struct InterestsEditor: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var selection: Set<String> = []
    @State private var isSaving = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Your Home feed is shaped by these topics. Pick at least one.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSecondary)
                TopicPickerGrid(selection: $selection)
            }
            .padding(20)
        }
        .background(Theme.paper)
        .navigationTitle("Topics")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                if isSaving { ProgressView() } else {
                    Button("Save") { Task { await save() } }.disabled(selection.isEmpty)
                }
            }
        }
        .onAppear { selection = Set(app.currentUser?.interests ?? []) }
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        do {
            try await app.updateInterests(Topic.all.map(\.slug).filter(selection.contains))
            app.show("Topics updated")
            dismiss()
        } catch {
            app.show(error: error)
        }
    }
}
