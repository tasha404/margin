-- Margin — Supabase schema (Phase 1 MVP)
-- Run once in Supabase Dashboard → SQL Editor → New query → Run.

-- ─────────────────────────────────────────────────────────────
-- Profiles (1:1 with auth.users, created automatically on sign-up)
-- ─────────────────────────────────────────────────────────────
create table if not exists public.profiles (
  id            uuid primary key references auth.users(id) on delete cascade,
  username      text not null unique check (username ~ '^[a-z0-9_]{3,30}$'),
  display_name  text not null default '',
  bio           text not null default '' check (char_length(bio) <= 160),
  avatar_url    text,
  interests     text[] not null default '{}',
  created_at    timestamptz not null default now()
);

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, username, display_name)
  values (
    new.id,
    coalesce(nullif(new.raw_user_meta_data->>'username', ''), 'user_' || substr(replace(new.id::text, '-', ''), 1, 10)),
    coalesce(new.raw_user_meta_data->>'display_name', '')
  );
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ─────────────────────────────────────────────────────────────
-- Articles (drafts + published)
-- ─────────────────────────────────────────────────────────────
create table if not exists public.articles (
  id               uuid primary key default gen_random_uuid(),
  author_id        uuid not null references public.profiles(id) on delete cascade,
  title            text not null default '',
  subtitle         text not null default '',
  body             text not null default '',
  cover_url        text,
  topic            text,
  tags             text[] not null default '{}',
  status           text not null default 'draft' check (status in ('draft', 'published')),
  reading_minutes  int  not null default 1,
  views            int  not null default 0,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  published_at     timestamptz
);

create index if not exists articles_feed_idx   on public.articles (status, published_at desc);
create index if not exists articles_author_idx on public.articles (author_id, status);
create index if not exists articles_topic_idx  on public.articles (topic) where status = 'published';
create index if not exists articles_views_idx  on public.articles (views desc) where status = 'published';

-- Views are counted server-side; anyone signed in can bump a published article.
create or replace function public.increment_views(article_id uuid)
returns void language sql security definer set search_path = public as $$
  update public.articles a
     set views = a.views + 1
   where a.id = increment_views.article_id
     and a.status = 'published'
     and a.author_id <> auth.uid();
$$;
grant execute on function public.increment_views(uuid) to authenticated;

-- Authors can't edit the view counter (or ids/timestamps) directly:
-- only these columns are updatable from the app.
revoke update on public.articles from authenticated, anon;
grant update (author_id, title, subtitle, body, cover_url, topic, tags, status,
              reading_minutes, updated_at, published_at)
  on public.articles to authenticated;

-- ─────────────────────────────────────────────────────────────
-- Follows, bookmarks, collections, reading history
-- ─────────────────────────────────────────────────────────────
create table if not exists public.follows (
  follower_id   uuid not null references public.profiles(id) on delete cascade,
  following_id  uuid not null references public.profiles(id) on delete cascade,
  created_at    timestamptz not null default now(),
  primary key (follower_id, following_id),
  check (follower_id <> following_id)
);
create index if not exists follows_following_idx on public.follows (following_id);

create table if not exists public.bookmarks (
  user_id     uuid not null references auth.users(id) on delete cascade,
  article_id  uuid not null references public.articles(id) on delete cascade,
  created_at  timestamptz not null default now(),
  primary key (user_id, article_id)
);

create table if not exists public.collections (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references auth.users(id) on delete cascade,
  name        text not null check (char_length(name) between 1 and 60),
  created_at  timestamptz not null default now()
);

create table if not exists public.collection_items (
  collection_id  uuid not null references public.collections(id) on delete cascade,
  article_id     uuid not null references public.articles(id) on delete cascade,
  added_at       timestamptz not null default now(),
  primary key (collection_id, article_id)
);

create table if not exists public.reading_history (
  user_id     uuid not null references auth.users(id) on delete cascade,
  article_id  uuid not null references public.articles(id) on delete cascade,
  read_at     timestamptz not null default now(),
  primary key (user_id, article_id)
);

-- ─────────────────────────────────────────────────────────────
-- Row Level Security
-- ─────────────────────────────────────────────────────────────
alter table public.profiles         enable row level security;
alter table public.articles         enable row level security;
alter table public.follows          enable row level security;
alter table public.bookmarks        enable row level security;
alter table public.collections      enable row level security;
alter table public.collection_items enable row level security;
alter table public.reading_history  enable row level security;

-- Profiles: public read, owner write
create policy "profiles are public"      on public.profiles for select using (true);
create policy "users update own profile" on public.profiles for update using (auth.uid() = id) with check (auth.uid() = id);

-- Articles: published are public; drafts visible to their author only
create policy "read published or own"   on public.articles for select using (status = 'published' or author_id = auth.uid());
create policy "authors insert"          on public.articles for insert with check (author_id = auth.uid());
create policy "authors update own"      on public.articles for update using (author_id = auth.uid()) with check (author_id = auth.uid());
create policy "authors delete own"      on public.articles for delete using (author_id = auth.uid());

-- Follows: public read, users manage their own
create policy "follows are public"      on public.follows for select using (true);
create policy "users follow"            on public.follows for insert with check (follower_id = auth.uid());
create policy "users unfollow"          on public.follows for delete using (follower_id = auth.uid());

-- Bookmarks / history: private to the owner
create policy "own bookmarks"           on public.bookmarks       for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own history"             on public.reading_history for all using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Collections: private to the owner
create policy "own collections"         on public.collections for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own collection items"    on public.collection_items for all
  using (exists (select 1 from public.collections c where c.id = collection_id and c.user_id = auth.uid()))
  with check (exists (select 1 from public.collections c where c.id = collection_id and c.user_id = auth.uid()));

-- ─────────────────────────────────────────────────────────────
-- Storage: public image buckets, users write into their own folder
-- (path format: <user-id>/<file>.jpg)
-- ─────────────────────────────────────────────────────────────
insert into storage.buckets (id, name, public)
values ('covers', 'covers', true), ('avatars', 'avatars', true)
on conflict (id) do nothing;

create policy "images are public" on storage.objects for select
  using (bucket_id in ('covers', 'avatars'));

create policy "users upload own images" on storage.objects for insert to authenticated
  with check (bucket_id in ('covers', 'avatars') and (storage.foldername(name))[1] = auth.uid()::text);

create policy "users update own images" on storage.objects for update to authenticated
  using (bucket_id in ('covers', 'avatars') and (storage.foldername(name))[1] = auth.uid()::text);

create policy "users delete own images" on storage.objects for delete to authenticated
  using (bucket_id in ('covers', 'avatars') and (storage.foldername(name))[1] = auth.uid()::text);
