import SwiftUI
import PhotosUI

@Observable
@MainActor
final class EditorViewModel {
    var articleID: UUID?
    var title = ""
    var subtitle = ""
    var body = ""
    var coverURL: String?
    var coverPreview: UIImage?
    var pendingCoverData: Data?
    var topic: Topic?
    var tagsText = ""
    var status: ArticleStatus = .draft
    var publishedAt: Date?
    var isSaving = false
    var lastSaved: Date?
    var errorMessage: String?
    private var savedSnapshot: String

    init(article: Article?) {
        if let a = article {
            articleID = a.id
            title = a.title
            subtitle = a.subtitle
            body = a.body
            coverURL = a.coverURL
            topic = a.topicInfo
            tagsText = a.tags.joined(separator: ", ")
            status = a.status
            publishedAt = a.publishedAt
            lastSaved = a.updatedAt
        }
        savedSnapshot = ""
        savedSnapshot = snapshot
    }

    private var snapshot: String {
        [title, subtitle, body, coverURL ?? "", topic?.slug ?? "", tagsText,
         pendingCoverData == nil ? "" : "new-cover"].joined(separator: "\u{1F}")
    }

    var hasUnsavedChanges: Bool { snapshot != savedSnapshot }
    var isEmpty: Bool { title.trimmed.isEmpty && body.trimmed.isEmpty && subtitle.trimmed.isEmpty }
    var wordCount: Int { ReadingTime.words(in: body) }
    var readingMinutes: Int { ReadingTime.minutes(for: body) }
    var canPublish: Bool { !title.trimmed.isEmpty && wordCount >= 10 }
    var isPublished: Bool { status == .published }

    var tags: [String] {
        var seen = Set<String>()
        return tagsText
            .split(separator: ",")
            .map { String($0).trimmed.lowercased() }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
            .prefix(5)
            .map { String($0.prefix(30)) }
    }

    func setCover(from data: Data) {
        guard let jpeg = ImageProcessor.jpegData(from: data) else {
            errorMessage = "That image couldn't be used."
            return
        }
        pendingCoverData = jpeg
        coverPreview = UIImage(data: jpeg)
    }

    func removeCover() {
        pendingCoverData = nil
        coverPreview = nil
        coverURL = nil
    }

    @discardableResult
    func save(as newStatus: ArticleStatus, app: AppState) async -> Article? {
        guard let uid = app.userID else { errorMessage = BackendError.notAuthenticated.localizedDescription; return nil }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            if let data = pendingCoverData {
                let path = "\(uid.uuidString.lowercased())/\(UUID().uuidString.lowercased()).jpg"
                coverURL = try await app.backend.uploadImage(data, bucket: "covers", path: path).absoluteString
                pendingCoverData = nil
            }
            let now = Date()
            let input = ArticleInput(
                authorID: uid,
                title: title.trimmed,
                subtitle: subtitle.trimmed,
                body: body,
                coverURL: coverURL,
                topic: topic?.slug,
                tags: tags,
                status: newStatus,
                readingMinutes: readingMinutes,
                publishedAt: newStatus == .published ? (publishedAt ?? now) : nil,
                updatedAt: now
            )
            let saved = try await app.backend.saveArticle(id: articleID, input: input)
            articleID = saved.id
            status = saved.status
            publishedAt = saved.publishedAt
            lastSaved = now
            savedSnapshot = snapshot
            app.articlesVersion += 1
            return saved
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }
}

// MARK: - Editor

struct EditorView: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var vm: EditorViewModel
    @State private var controller = EditorController()
    @State private var pickerItem: PhotosPickerItem?
    @State private var showPublish = false
    @State private var isPreviewing = false
    @State private var confirmClose = false
    @FocusState private var focus: Field?

    private enum Field { case title, subtitle }

    init(session: EditorSession) {
        _vm = State(initialValue: EditorViewModel(article: session.article))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    coverSection
                    if isPreviewing { preview } else { fields }
                }
                .padding(.horizontal, 22)
                .padding(.top, 8)
                .padding(.bottom, 80)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
            .background(Theme.paper)
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                if controller.isBodyFocused && !isPreviewing {
                    FormatBar(controller: controller) { hideKeyboard() }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.easeOut(duration: 0.2), value: controller.isBodyFocused)
            .toolbar { toolbar }
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: pickerItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self) { vm.setCover(from: data) }
                    pickerItem = nil
                }
            }
            .sheet(isPresented: $showPublish) {
                PublishSheet(vm: vm) {
                    let wasPublished = vm.isPublished
                    if await vm.save(as: .published, app: app) != nil {
                        Haptics.success()
                        app.show(wasPublished ? "Story updated" : "Your story is live")
                        showPublish = false
                        dismiss()
                    }
                }
            }
            .confirmationDialog("You have unsaved changes", isPresented: $confirmClose, titleVisibility: .visible) {
                Button("Update published story") {
                    Task { if await vm.save(as: .published, app: app) != nil { dismiss() } }
                }
                Button("Discard changes", role: .destructive) { dismiss() }
            }
            .alert("Something went wrong", isPresented: Binding(
                get: { vm.errorMessage != nil }, set: { if !$0 { vm.errorMessage = nil } })
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(vm.errorMessage ?? "")
            }
        }
        .interactiveDismissDisabled(vm.hasUnsavedChanges)
    }

    // MARK: Sections

    @ViewBuilder
    private var coverSection: some View {
        if let image = vm.coverPreview {
            coverFrame { Image(uiImage: image).resizable().scaledToFill() }
        } else if let url = vm.coverURL {
            coverFrame { CoverImage(urlString: url) }
        } else if !isPreviewing {
            PhotosPicker(selection: $pickerItem, matching: .images) {
                Label("Add a cover image", systemImage: "photo.on.rectangle.angled")
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 22)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(Theme.hairline, style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                    )
            }
        }
    }

    private func coverFrame<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        let image = content()
        return Color.clear
            .aspectRatio(16 / 10, contentMode: .fit)
            .overlay { image }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(alignment: .topTrailing) {
                if !isPreviewing {
                    Menu {
                        PhotosPicker(selection: $pickerItem, matching: .images) {
                            Label("Replace image", systemImage: "photo")
                        }
                        Button(role: .destructive) { vm.removeCover() } label: {
                            Label("Remove image", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 32, height: 32)
                            .background(.black.opacity(0.45), in: Circle())
                    }
                    .padding(10)
                }
            }
    }

    private var fields: some View {
        VStack(alignment: .leading, spacing: 14) {
            TextField("Title", text: $vm.title, axis: .vertical)
                .font(Typo.articleTitle)
                .foregroundStyle(Theme.ink)
                .focused($focus, equals: .title)
                .submitLabel(.next)
                .onSubmit { focus = .subtitle }

            TextField("Add a subtitle…", text: $vm.subtitle, axis: .vertical)
                .font(Typo.subtitle)
                .foregroundStyle(Theme.inkSecondary)
                .focused($focus, equals: .subtitle)

            Divider().overlay(Theme.hairline).padding(.vertical, 4)

            ZStack(alignment: .topLeading) {
                if vm.body.isEmpty {
                    Text("Tell your story…")
                        .font(Typo.body)
                        .foregroundStyle(Theme.inkTertiary)
                        .allowsHitTesting(false)
                }
                MarkdownTextEditor(text: $vm.body, controller: controller)
            }
        }
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let topic = vm.topic {
                Text(topic.name.uppercased()).font(Typo.eyebrow).tracking(1.4).foregroundStyle(Theme.accent)
            }
            Text(vm.title.isEmpty ? "Untitled story" : vm.title)
                .font(Typo.articleTitle).foregroundStyle(Theme.ink)
            if !vm.subtitle.isEmpty {
                Text(vm.subtitle).font(Typo.subtitle).foregroundStyle(Theme.inkSecondary)
            }
            HStack(spacing: 10) {
                AvatarView(profile: app.currentUser, size: 32)
                Text(app.currentUser?.name ?? "").font(.subheadline.weight(.semibold))
                Text("· \(vm.readingMinutes) min read").font(.footnote).foregroundStyle(Theme.inkTertiary)
            }
            .padding(.vertical, 10)
            MarkdownView(markdown: vm.body)
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button { Task { await close() } } label: {
                Image(systemName: "xmark").font(.system(size: 15, weight: .semibold))
            }
            .accessibilityLabel("Close")
            .disabled(vm.isSaving)
        }
        ToolbarItem(placement: .principal) {
            VStack(spacing: 1) {
                Text(vm.isPublished ? "Published" : "Draft").font(.subheadline.weight(.semibold))
                Text(statusLine).font(.caption2).foregroundStyle(Theme.inkTertiary)
            }
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            Menu {
                Button { withAnimation { isPreviewing.toggle() }; hideKeyboard() } label: {
                    Label(isPreviewing ? "Back to editing" : "Preview", systemImage: isPreviewing ? "pencil" : "eye")
                }
                if !vm.isPublished {
                    Button { Task { await saveDraft(showBanner: true) } } label: {
                        Label("Save draft", systemImage: "tray.and.arrow.down")
                    }
                } else {
                    Button { Task { await unpublish() } } label: {
                        Label("Unpublish (move to drafts)", systemImage: "arrow.uturn.backward")
                    }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            Button(vm.isPublished ? "Update" : "Publish") {
                hideKeyboard()
                showPublish = true
            }
            .buttonStyle(PillButtonStyle(compact: true))
            .disabled(!vm.canPublish || vm.isSaving)
        }
    }

    private var statusLine: String {
        if vm.isSaving { return "Saving…" }
        if vm.hasUnsavedChanges { return "\(vm.wordCount) words · unsaved" }
        if let saved = vm.lastSaved { return "\(vm.wordCount) words · saved \(saved.formatted(date: .omitted, time: .shortened))" }
        return "\(vm.wordCount) words"
    }

    // MARK: Actions

    private func close() async {
        hideKeyboard()
        guard vm.hasUnsavedChanges, !vm.isEmpty else { dismiss(); return }
        if vm.isPublished {
            confirmClose = true
        } else {
            await saveDraft(showBanner: true)
            if vm.errorMessage == nil { dismiss() }
        }
    }

    private func saveDraft(showBanner: Bool) async {
        if await vm.save(as: .draft, app: app) != nil, showBanner {
            app.show("Draft saved")
        }
    }

    private func unpublish() async {
        if await vm.save(as: .draft, app: app) != nil {
            app.show("Moved to drafts")
        }
    }

    private func hideKeyboard() {
        focus = nil
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

// MARK: - Publish sheet

struct PublishSheet: View {
    @Bindable var vm: EditorViewModel
    var onPublish: () async -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    // Card preview
                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader(title: "Story preview")
                        HStack(alignment: .top, spacing: 14) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(vm.title.isEmpty ? "Untitled story" : vm.title)
                                    .font(Typo.cardTitle).foregroundStyle(Theme.ink).lineLimit(3)
                                if !vm.subtitle.isEmpty {
                                    Text(vm.subtitle).font(.subheadline).foregroundStyle(Theme.inkSecondary).lineLimit(2)
                                }
                                Text("\(vm.readingMinutes) min read").font(.footnote).foregroundStyle(Theme.inkTertiary)
                            }
                            Spacer(minLength: 0)
                            Group {
                                if let image = vm.coverPreview {
                                    Image(uiImage: image).resizable().scaledToFill()
                                } else if let url = vm.coverURL {
                                    CoverImage(urlString: url)
                                }
                            }
                            .frame(width: 80, height: 80)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                        .padding(16)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.surface))
                        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.hairline, lineWidth: 1))
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeader(title: "Topic")
                        Text("Readers who follow this topic will see your story.")
                            .font(.footnote).foregroundStyle(Theme.inkSecondary)
                        FlowLayout(spacing: 8) {
                            ForEach(Topic.all) { topic in
                                Button {
                                    Haptics.tap()
                                    vm.topic = topic
                                } label: {
                                    TopicChip(title: topic.name, symbol: topic.symbol, isSelected: vm.topic == topic)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader(title: "Tags")
                        MarginField(title: "Up to 5, separated by commas", text: $vm.tagsText)
                        if !vm.tags.isEmpty {
                            FlowLayout(spacing: 6) {
                                ForEach(vm.tags, id: \.self) { tag in
                                    Text(tag).font(.footnote).foregroundStyle(Theme.inkSecondary)
                                        .padding(.horizontal, 10).padding(.vertical, 6)
                                        .background(Capsule().fill(Theme.placeholder))
                                }
                            }
                        }
                    }
                }
                .padding(22)
            }
            .background(Theme.paper)
            .navigationTitle(vm.isPublished ? "Update story" : "Ready to publish?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .safeAreaInset(edge: .bottom) {
                Button { Task { await onPublish() } } label: {
                    ZStack {
                        Text(vm.isPublished ? "Update now" : "Publish now").opacity(vm.isSaving ? 0 : 1)
                        if vm.isSaving { ProgressView().tint(Theme.paper) }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(PillButtonStyle())
                .disabled(vm.topic == nil || vm.isSaving)
                .padding(.horizontal, 22)
                .padding(.vertical, 12)
                .background(Theme.paper)
            }
        }
        .presentationDetents([.large])
    }
}
