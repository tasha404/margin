import Foundation

/// Realistic sample content used by Demo mode, previews, and the
/// "Publish sample stories" developer action when connected to Supabase.
enum SampleData {
    struct Story {
        let author: Profile
        let topic: String
        let title: String
        let subtitle: String
        let tags: [String]
        let coverSeed: String
        let daysAgo: Int
        let views: Int
        let body: String

        var coverURL: String { "https://picsum.photos/seed/\(coverSeed)/1400/900" }
    }

    private static func author(_ n: Int, _ username: String, _ name: String, _ bio: String, _ interests: [String]) -> Profile {
        Profile(id: UUID(uuidString: String(format: "A1000000-0000-0000-0000-%012ld", n))!,
                username: username, displayName: name, bio: bio, avatarURL: nil,
                interests: interests, createdAt: .now.addingTimeInterval(-86_400 * 400))
    }

    static let amara = author(1, "amara", "Amara Okafor", "Product designer writing about craft, tools and taste.", ["design", "technology"])
    static let daniel = author(2, "dreyes", "Daniel Reyes", "Engineer. Distributed systems by day, sourdough by night.", ["programming", "technology"])
    static let hana = author(3, "hanalim", "Hana Lim", "Science writer in Kuala Lumpur. Curious about everything small.", ["science", "health"])
    static let theo = author(4, "theomarsh", "Theo Marsh", "Essays on attention, work and the quiet life.", ["writing", "productivity", "self"])
    static let priya = author(5, "priyan", "Priya Natarajan", "Travel & food. Collecting recipes one city at a time.", ["food", "travel", "culture"])

    static let authors = [amara, daniel, hana, theo, priya]

    static func articles() -> [Article] {
        stories.enumerated().map { index, s in
            let date = Date.now.addingTimeInterval(-86_400 * Double(s.daysAgo))
            return Article(
                id: UUID(uuidString: String(format: "B2000000-0000-0000-0000-%012ld", index + 1))!,
                authorID: s.author.id, title: s.title, subtitle: s.subtitle, body: s.body,
                coverURL: s.coverURL, topic: s.topic, tags: s.tags, status: .published,
                readingMinutes: ReadingTime.minutes(for: s.body), views: s.views,
                createdAt: date, updatedAt: date, publishedAt: date, author: s.author
            )
        }
    }

    static let stories: [Story] = [
        Story(author: amara, topic: "design", title: "The Case for Boring Interfaces",
              subtitle: "Why the products we love most rarely try to surprise us.",
              tags: ["ux", "product design", "craft"], coverSeed: "margin-boring", daysAgo: 1, views: 4820, body: """
Every few years, a new visual trend sweeps through product design. Glass, gradients, brutalism, soft shadows. Each one arrives with a burst of excitement and leaves behind a trail of interfaces that are harder to use than the ones they replaced.

I've started to believe that the best interfaces are a little bit boring.

## Familiar is a feature

When someone opens your app, they bring years of habits with them. They know a back arrow goes back. They know a trash can deletes. Every time you reinvent one of these conventions, you spend some of their attention — and attention is the scarcest thing you have.

> Novelty is a tax your users pay so that you can feel creative.

## Where to spend your boldness

This doesn't mean everything should look the same. It means choosing carefully:

- Be bold in **content**: photography, typography, voice.
- Be boring in **controls**: navigation, forms, buttons.
- Be generous with **feedback**: motion that explains, not decorates.

The products I admire most feel almost invisible. You don't notice the interface; you notice that you got what you came for, faster than expected.

That's not boring. That's respect.
"""),
        Story(author: daniel, topic: "programming", title: "What a Year of On-Call Taught Me About Writing Code",
              subtitle: "Lessons from twelve months of 3 a.m. pages.",
              tags: ["engineering", "devops", "career"], coverSeed: "margin-oncall", daysAgo: 2, views: 7310, body: """
For twelve months I carried a pager. Not literally — it was an app that made a sound I still hear in my sleep — but the effect was the same. When something broke at 3 a.m., it was my job to fix it.

That year changed how I write code more than any book or course.

## Logs are letters to your future self

At 3 a.m. you are not clever. You are tired, a little scared, and reading logs written by someone who assumed you'd have context. Now I write every log line as if the reader has none:

```
payment_capture_failed order=8812 provider=card status=402 retry_in=30s
```

Not *something went wrong*. Never *something went wrong*.

## Boring code survives

The incidents were rarely caused by hard problems. They came from clever shortcuts: a cache nobody remembered, a retry loop without a limit, a feature flag that outlived its purpose.

> The code you write in a hurry is the code someone debugs in the dark.

## What I do differently now

1. Every alert links to a runbook.
2. Every retry has a ceiling.
3. Every shortcut gets a ticket to remove it.

I don't carry the pager anymore. But I still write code for the person who does.
"""),
        Story(author: hana, topic: "science", title: "The Secret Life of Mangroves",
              subtitle: "The quiet coastal engineers protecting our shores.",
              tags: ["nature", "climate", "malaysia"], coverSeed: "margin-mangrove", daysAgo: 3, views: 3150, body: """
Drive along the coast of Selangor at low tide and you'll see them: tangled roots rising out of the mud like the legs of some enormous, patient creature. Mangroves don't look like much from the road. Up close, they're one of the most remarkable ecosystems on Earth.

## Trees that drink the sea

Most plants die in salt water. Mangroves have evolved a toolkit to survive it. Some species filter salt out at their roots; others push it out through their leaves, where you can sometimes see tiny crystals glinting in the sun.

## Breathing through the mud

The soil beneath a mangrove forest is waterlogged and nearly airless. So the trees send up specialised roots called *pneumatophores* — pencil-thin snorkels that poke out of the mud and pull oxygen down to the rest of the root system.

> A hectare of mangrove can hold several times more carbon than the same area of inland tropical forest.

## Why they matter

- They shelter young fish, crabs and prawns.
- They soften storm surges and slow coastal erosion.
- They lock away carbon in their soils for centuries.

The next time you pass a mangrove, slow down. You're looking at one of the planet's quiet engineers.
"""),
        Story(author: theo, topic: "productivity", title: "Deep Work in a Shallow Week",
              subtitle: "What to do when your calendar belongs to everyone but you.",
              tags: ["focus", "work", "habits"], coverSeed: "margin-deepwork", daysAgo: 4, views: 5640, body: """
Some weeks are made of meetings. You look at your calendar on Monday and find it already full, every hour claimed by someone else's priorities. The advice to "block out four hours for deep work" feels like a joke.

Here's what I do when the week is shallow.

## Find the seams

Even the busiest calendar has seams: twenty minutes before a call, the half hour after lunch when nobody schedules anything. Deep work doesn't always need a long runway. Sometimes it just needs a clear starting point.

## Decide the next sentence in advance

The hardest part of focused work is beginning. So at the end of each session, I write down the very next thing to do — not "work on the report" but "rewrite the opening paragraph of section two." When the next seam appears, I don't have to think. I just start.

> Momentum is easier to keep than to create.

## Protect one morning

If I can protect only one block a week, it's a morning. Phone in another room, notifications off, one task on the desk. It rarely feels heroic. But by Friday, that one morning is usually the part of the week I'm proudest of.
"""),
        Story(author: priya, topic: "food", title: "Breakfast in Penang: A Field Guide",
              subtitle: "How to eat your way through George Town before noon.",
              tags: ["travel", "penang", "malaysia", "street food"], coverSeed: "margin-penang", daysAgo: 5, views: 6210, body: """
Penang wakes up hungry. By seven in the morning the kopitiams of George Town are already loud with the clatter of cups and the hiss of woks, and the question isn't whether you'll eat well but how many breakfasts you can fit in before noon.

## Start with something gentle

Order a **kopi** — thick, sweet, strong — and a plate of toast with kaya and butter. Crack two soft-boiled eggs into a saucer, add a dash of soy sauce and white pepper, and dip. It's the breakfast equivalent of a deep breath.

## Then go bolder

- **Char kway teow** — flat rice noodles fried over fierce heat with prawns, cockles and bean sprouts. Look for the stall with the smokiest wok.
- **Nasi lemak** — coconut rice wrapped in banana leaf with sambal, anchovies and peanuts.
- **Roti canai** — flaky, buttery flatbread torn and dragged through curry.

> In Penang, the best places often don't have names. They have queues.

## A small piece of advice

Don't plan too carefully. Walk, follow the smell of charcoal, and sit wherever there's an empty stool. The city will take care of the rest.
"""),
        Story(author: theo, topic: "writing", title: "Write the Sentence You'd Want to Read",
              subtitle: "A short guide to writing that respects the reader.",
              tags: ["writing", "editing", "craft"], coverSeed: "margin-sentence", daysAgo: 7, views: 2890, body: """
Most bad writing isn't bad because the writer lacks talent. It's bad because the writer forgot, somewhere along the way, that a real person would have to read it.

## Read it out loud

The simplest editing tool is your own voice. Read the paragraph aloud. Where you stumble, the reader will stumble. Where you get bored, the reader has already left.

## Cut the throat-clearing

Many drafts begin with a few sentences of warm-up: *In today's fast-paced world…* or *It's no secret that…* Delete them. Start where the interesting part starts.

> Write the sentence you'd want to read, then write the next one.

## Prefer the concrete

"The meeting was unproductive" tells me nothing. "We spent forty minutes choosing a font for a slide nobody presented" tells me everything.

Good writing isn't decoration. It's a kindness — a way of saying to the reader: *I value your time, and I did the hard work so you don't have to.*
"""),
        Story(author: daniel, topic: "technology", title: "Local-First Software Is Quietly Winning",
              subtitle: "Your data on your device, synced when it's convenient.",
              tags: ["software", "sync", "offline"], coverSeed: "margin-localfirst", daysAgo: 9, views: 4075, body: """
For two decades the default assumption was simple: your data lives on someone else's server, and your app is a window onto it. Lose the connection and the window goes dark.

A growing number of developers are flipping that assumption.

## What local-first means

In a local-first app, the primary copy of your data lives on *your* device. The app works instantly and offline. Syncing to the cloud happens in the background, as a convenience rather than a requirement.

## Why now

Three things changed:

1. Phones and laptops became powerful enough to run real databases.
2. Sync techniques like CRDTs matured from research papers into practical libraries.
3. Users got tired of spinners.

> The fastest network request is the one you never have to make.

## The trade-offs

Local-first isn't free. Conflict resolution is genuinely hard, and some features — global search, shared analytics — still want a server. But for notes, documents, task lists and creative tools, the experience is so much better that it's hard to go back.
"""),
        Story(author: amara, topic: "design", title: "Typography Is the Interface",
              subtitle: "Get the words right, then make them easy to read.",
              tags: ["typography", "ui", "readability"], coverSeed: "margin-type", daysAgo: 12, views: 3980, body: """
Strip away the colours, icons and illustrations from most apps and what remains is text. Labels, headings, paragraphs, buttons. Typography isn't a layer on top of the interface — for most products, it *is* the interface.

## Hierarchy before decoration

Before choosing a typeface, decide what matters on the screen. One thing should be the most important. A few things should be secondary. Everything else should step back. Size, weight and colour do this work far better than boxes and borders.

## Measure matters

A comfortable line length for reading is roughly 50 to 75 characters. Wider than that and the eye loses its place returning to the next line; narrower and the rhythm becomes choppy.

> Good typography is invisible. Bad typography is all you can see.

## A short checklist

- Use no more than two typefaces.
- Give body text room to breathe — generous line height pays for itself.
- Make sure your text holds up in dark mode, not just light.

Get the words right, then make them easy to read. Almost everything else is optional.
"""),
    ]
}
