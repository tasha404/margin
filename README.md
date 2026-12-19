# Margin

A minimalist reading & publishing app for iOS, built with SwiftUI, with Supabase as the backend.

## Run it in Xcode

1. Double-click **`Margin.xcodeproj`**.
2. Wait for Xcode to download the Supabase package (bottom-left of the window shows progress).
3. At the top of the window, pick an iPhone simulator, e.g. **iPhone 17**.
4. Press **▶** (or **⌘R**).

The app starts in **Demo mode**, which stores data on the device and comes with sample stories.
Sign in with **demo@margin.app** / **margin123**, or tap "Use the demo account".

## Connect Supabase

1. In Supabase, run `supabase/schema.sql` in **SQL Editor** (only needed once per project).
2. **Authentication → Sign In / Providers → Email**: turn **Confirm email** off while developing.
3. **Project Settings → API Keys**: copy the **Publishable key** (`sb_publishable_…`).
   The **Project URL** is under **Project Settings → Data API** or the **Connect** button.
4. Paste both into `Margin/App/AppConfig.swift`, then run the app again.
5. Create an account in the app, then **Profile → ⚙︎ → Publish sample stories** to fill the feeds.

Never put the secret key (`sb_secret_…`) or `service_role` key in the app.

## Run on your own iPhone

1. **Xcode → Settings → Accounts → +** and sign in with your Apple ID.
2. Click the blue **Margin** project at the top of the left sidebar → **Margin** target → **Signing & Capabilities** → choose your **Team**.
   If Xcode says the bundle ID is taken, change it to something unique, e.g. `com.yourname.margin`.
3. Plug in your iPhone, unlock it, tap **Trust**, then pick it as the run destination and press **▶**.
4. On the iPhone: **Settings → Privacy & Security → Developer Mode** → turn on (it restarts), and
   **Settings → General → VPN & Device Management** → trust your developer profile.

The app needs iOS 17 or later.

## Project structure

```
Margin/
├─ App/            MarginApp (root, tabs, banners), AppState (session), AppConfig, Routes
├─ Models/         Profile, Article, ArticleInput, ReadingCollection, Topic…
├─ Services/       Backend protocol, SupabaseBackend, MockBackend (demo), SampleData
├─ DesignSystem/   Theme, reusable components, article cards, Markdown renderer
├─ Features/       Auth, Home, Explore, Article, Write, Library, Profile
└─ Resources/      Assets (app icon, accent colour)
supabase/schema.sql   Tables, row-level security, storage buckets
```

Every screen talks to one `Backend` protocol through `AppState`. `SupabaseBackend` and `MockBackend` both implement it,
so screens don't know which one is active. The app picks Supabase automatically once `AppConfig.swift` has real values.

New files you add inside the `Margin` folder are picked up by Xcode automatically.
