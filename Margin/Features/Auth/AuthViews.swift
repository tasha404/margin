import SwiftUI

// MARK: - Welcome

struct WelcomeView: View {
    @Environment(AppState.self) private var app
    @State private var appeared = false

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.paper.ignoresSafeArea()
                VStack(alignment: .leading, spacing: 0) {
                    Spacer()
                    Wordmark(size: 54)
                        .padding(.bottom, 18)
                    Text("Read deeply.\nWrite freely.")
                        .font(.system(.title, design: .serif))
                        .foregroundStyle(Theme.inkSecondary)
                        .lineSpacing(4)
                        .padding(.bottom, 36)

                    VStack(alignment: .leading, spacing: 16) {
                        feature("book.pages", "Stories chosen around what you care about")
                        feature("square.and.pencil", "A calm, distraction-free place to write")
                        feature("bookmark", "A personal library for everything worth keeping")
                    }
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 12)

                    Spacer()

                    VStack(spacing: 12) {
                        NavigationLink { SignUpView() } label: {
                            Text("Get started").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(PillButtonStyle())

                        NavigationLink { SignInView() } label: {
                            Text("I already have an account").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(PillButtonStyle(filled: false))

                        if app.isDemoMode {
                            Text("Demo mode · data is stored on this device")
                                .font(.caption)
                                .foregroundStyle(Theme.inkTertiary)
                                .padding(.top, 6)
                        }
                    }
                }
                .padding(28)
                .frame(maxWidth: 520)
            }
            .onAppear { withAnimation(.easeOut(duration: 0.6).delay(0.15)) { appeared = true } }
        }
    }

    private func feature(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 16))
                .foregroundStyle(Theme.accent)
                .frame(width: 24)
            Text(text).font(.subheadline).foregroundStyle(Theme.ink)
        }
    }
}

// MARK: - Sign in

struct SignInView: View {
    @Environment(AppState.self) private var app
    @State private var email = ""
    @State private var password = ""
    @State private var isLoading = false
    @State private var errorMessage: String?

    private var isValid: Bool { email.contains("@") && password.count >= 6 }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Welcome back.").font(Typo.display).foregroundStyle(Theme.ink)
                    Text("Sign in to pick up where you left off.").foregroundStyle(Theme.inkSecondary)
                }
                .padding(.bottom, 8)

                if app.isDemoMode {
                    Button {
                        email = MockBackend.demoEmail
                        password = MockBackend.demoPassword
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "sparkles")
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Use the demo account").font(.subheadline.weight(.semibold))
                                Text("\(MockBackend.demoEmail) · \(MockBackend.demoPassword)").font(.caption)
                            }
                            Spacer()
                        }
                        .foregroundStyle(Theme.accent)
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Theme.accentSoft))
                    }
                    .buttonStyle(.plain)
                }

                MarginField(title: "Email", text: $email, keyboard: .emailAddress, contentType: .emailAddress)
                MarginField(title: "Password", text: $password, isSecure: true, contentType: .password)

                if let errorMessage {
                    Text(errorMessage).font(.footnote).foregroundStyle(.red)
                }

                Button { Task { await submit() } } label: {
                    ZStack {
                        Text("Sign in").opacity(isLoading ? 0 : 1)
                        if isLoading { ProgressView().tint(Theme.paper) }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(PillButtonStyle())
                .disabled(!isValid || isLoading)
                .padding(.top, 8)
            }
            .padding(24)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.paper)
        .scrollDismissesKeyboard(.interactively)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func submit() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            try await app.signIn(email: email.trimmed, password: password)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Sign up

struct SignUpView: View {
    @Environment(AppState.self) private var app
    @State private var displayName = ""
    @State private var username = ""
    @State private var email = ""
    @State private var password = ""
    @State private var isLoading = false
    @State private var errorMessage: String?

    private var usernameIsValid: Bool { UsernameRules.isValid(username) }
    private var isValid: Bool {
        !displayName.trimmed.isEmpty && usernameIsValid && email.contains("@") && password.count >= 8
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Join Margin.").font(Typo.display).foregroundStyle(Theme.ink)
                    Text("Create an account to read, save and write.").foregroundStyle(Theme.inkSecondary)
                }
                .padding(.bottom, 8)

                MarginField(title: "Your name", text: $displayName, contentType: .name, autocapitalize: true)
                VStack(alignment: .leading, spacing: 6) {
                    MarginField(title: "Username", text: $username, contentType: .username)
                        .onChange(of: username) { _, new in
                            let cleaned = UsernameRules.clean(new)
                            if cleaned != new { username = cleaned }
                        }
                    Text("3–30 characters: letters, numbers and underscores.")
                        .font(.caption)
                        .foregroundStyle(username.isEmpty || usernameIsValid ? Theme.inkTertiary : .red)
                }
                MarginField(title: "Email", text: $email, keyboard: .emailAddress, contentType: .emailAddress)
                MarginField(title: "Password (8+ characters)", text: $password, isSecure: true, contentType: .newPassword)

                if let errorMessage {
                    Text(errorMessage).font(.footnote).foregroundStyle(.red)
                }

                Button { Task { await submit() } } label: {
                    ZStack {
                        Text("Create account").opacity(isLoading ? 0 : 1)
                        if isLoading { ProgressView().tint(Theme.paper) }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(PillButtonStyle())
                .disabled(!isValid || isLoading)
                .padding(.top, 8)
            }
            .padding(24)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.paper)
        .scrollDismissesKeyboard(.interactively)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func submit() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            try await app.signUp(email: email.trimmed, password: password,
                                 username: username, displayName: displayName.trimmed)
        } catch {
            let message = error.localizedDescription
            errorMessage = message.localizedCaseInsensitiveContains("database error")
                ? "That username is already taken." : message
        }
    }
}

enum UsernameRules {
    static func clean(_ s: String) -> String {
        String(s.lowercased().filter { $0.isLetter || $0.isNumber || $0 == "_" }.prefix(30))
    }
    static func isValid(_ s: String) -> Bool {
        (3...30).contains(s.count) && s == clean(s)
    }
}

// MARK: - Onboarding

struct TopicOnboardingView: View {
    @Environment(AppState.self) private var app
    @State private var selection: Set<String> = []
    @State private var isSaving = false

    var body: some View {
        ZStack(alignment: .bottom) {
            Theme.paper.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Welcome, \(app.currentUser?.firstName ?? "reader").")
                        .font(Typo.display)
                        .foregroundStyle(Theme.ink)
                    Text("What would you like to read about? Pick at least three topics — you can change these any time.")
                        .foregroundStyle(Theme.inkSecondary)
                        .padding(.bottom, 16)
                    TopicPickerGrid(selection: $selection)
                }
                .padding(24)
                .padding(.top, 40)
                .padding(.bottom, 120)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }

            VStack {
                Button { Task { await save() } } label: {
                    ZStack {
                        Text(selection.count < 3 ? "Pick \(3 - selection.count) more" : "Continue")
                            .opacity(isSaving ? 0 : 1)
                        if isSaving { ProgressView().tint(Theme.paper) }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(PillButtonStyle())
                .disabled(selection.count < 3 || isSaving)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
            .frame(maxWidth: 560)
            .background(Theme.paper.opacity(0.95))
        }
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        do {
            try await app.updateInterests(Topic.all.map(\.slug).filter(selection.contains))
            Haptics.success()
        } catch {
            app.show(error: error)
        }
    }
}
