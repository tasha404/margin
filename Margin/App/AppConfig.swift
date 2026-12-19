import Foundation

/// Paste your Supabase project values here (Project Settings → API).
/// While these are left as placeholders the app runs in **Demo mode**:
/// everything works, but data is stored on-device instead of in Supabase.
enum AppConfig {
    static let supabaseURLString = "https://YOUR-PROJECT-REF.supabase.co"
    static let supabaseAnonKey = "YOUR-ANON-KEY"

    static var isSupabaseConfigured: Bool {
        !supabaseURLString.contains("YOUR-PROJECT") && !supabaseAnonKey.hasPrefix("YOUR-")
    }

    static var supabaseURL: URL { URL(string: supabaseURLString)! }

    static let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
}
