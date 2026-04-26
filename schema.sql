-- ═══════════════════════════════════════════════════════
--  AnkiPro B2 – Supabase Database Schema
--  Project: mznwahrvpthcmljfbhxf
--  Run this in: Supabase Dashboard → SQL Editor → New Query
-- ═══════════════════════════════════════════════════════

-- 1. ENABLE UUID EXTENSION
create extension if not exists "uuid-ossp";

-- ═══════════════════════════════════════════════════════
-- TABLE: decks
-- ═══════════════════════════════════════════════════════
create table if not exists public.decks (
  id          text primary key,
  name        text not null,
  icon        text default '📚',
  color       text default 'rgba(45,212,191,.08)',
  description text default '',
  chapter     text default '',
  created_at  timestamptz default now()
);

insert into public.decks (id, name, icon, color, description, chapter) values
  ('job',      'Jobsuche & Bewerbung',         '💼', 'rgba(96,165,250,.08)',   'Kap. 2 · S.196–197', 'Kapitel 2'),
  ('buero',    'Erster Arbeitstag & Büro',     '🏢', 'rgba(45,212,191,.08)',   'Kap. 3 · S.212–213', 'Kapitel 3'),
  ('meeting',  'Meeting & Konflikte',          '🗣️', 'rgba(167,139,250,.08)', 'Kap. 4 · S.226–227', 'Kapitel 4'),
  ('messe',    'Messe & Produkt',              '🏭', 'rgba(251,146,60,.08)',   'Kap. 5 · S.242–243', 'Kapitel 5'),
  ('team',     'Teamarbeit & Kommunikation',   '🤝', 'rgba(244,114,182,.08)', 'Kap. 6 · S.256–257', 'Kapitel 6'),
  ('angebot',  'Angebote & Reklamation',       '📋', 'rgba(74,222,128,.08)',   'Kap. 7 · S.272–273', 'Kapitel 7'),
  ('gefuehl',  'Gefühle & Eigenschaften',      '😊', 'rgba(250,204,21,.08)',   'Kap. 8 · S.290',     'Kapitel 8')
on conflict (id) do nothing;

-- ═══════════════════════════════════════════════════════
-- TABLE: cards
-- ═══════════════════════════════════════════════════════
create table if not exists public.cards (
  id              uuid primary key default uuid_generate_v4(),
  deck_id         text references public.decks(id) on delete cascade,
  type            text default 'cloze' check (type in ('sentence','cloze','image')),
  front           text not null,
  back            text not null,
  grammar         text default '',
  image           text default '📝',
  tags            text[] default array[]::text[],
  word            text default '',
  translation     text default '',
  -- SM-2 fields
  interval        int default 1,
  ef              float default 2.5,
  reps            int default 0,
  lapses          int default 0,
  due             timestamptz default now(),
  status          text default 'new' check (status in ('new','learning','review','leech')),
  -- Stats
  total_reviews   int default 0,
  correct_reviews int default 0,
  last_review     timestamptz,
  created_at      timestamptz default now(),
  updated_at      timestamptz default now()
);

-- ═══════════════════════════════════════════════════════
-- TABLE: review_log  (تاریخچه واقعی مرورها)
-- ═══════════════════════════════════════════════════════
create table if not exists public.review_log (
  id          uuid primary key default uuid_generate_v4(),
  card_id     uuid references public.cards(id) on delete cascade,
  deck_id     text references public.decks(id) on delete cascade,
  rating      int not null check (rating between 0 and 3),  -- 0=Again,1=Hard,2=Good,3=Easy
  correct     boolean not null,
  interval_before int,
  interval_after  int,
  ef_before   float,
  ef_after    float,
  reviewed_at timestamptz default now()
);

-- ═══════════════════════════════════════════════════════
-- TABLE: settings
-- ═══════════════════════════════════════════════════════
create table if not exists public.settings (
  key   text primary key,
  value text not null,
  updated_at timestamptz default now()
);

insert into public.settings (key, value) values
  ('new_cards_per_day', '20'),
  ('max_reviews_per_day', '100'),
  ('streak', '0'),
  ('last_study_date', '')
on conflict (key) do nothing;

-- ═══════════════════════════════════════════════════════
-- FUNCTION: auto update updated_at on cards
-- ═══════════════════════════════════════════════════════
create or replace function public.handle_updated_at()
returns trigger as $$
begin
  new.updated_at = now();
  return new;
end;
$$ language plpgsql;

create trigger on_cards_updated
  before update on public.cards
  for each row execute procedure public.handle_updated_at();

-- ═══════════════════════════════════════════════════════
-- VIEWS: stats_per_deck
-- ═══════════════════════════════════════════════════════
create or replace view public.stats_per_deck as
select
  d.id,
  d.name,
  d.icon,
  count(c.id) as total,
  count(c.id) filter (where c.status = 'new') as new_count,
  count(c.id) filter (where c.status = 'learning') as learning_count,
  count(c.id) filter (where c.status = 'review') as review_count,
  count(c.id) filter (where c.status = 'leech') as leech_count,
  count(c.id) filter (where c.due <= now() and c.status != 'leech') as due_count,
  round(avg(c.ef)::numeric, 2) as avg_ef
from public.decks d
left join public.cards c on c.deck_id = d.id
group by d.id, d.name, d.icon;

-- ═══════════════════════════════════════════════════════
-- VIEW: daily_review_stats (برای نمودار ۳۰ روزه)
-- ═══════════════════════════════════════════════════════
create or replace view public.daily_review_stats as
select
  date_trunc('day', reviewed_at) as day,
  count(*) as total,
  count(*) filter (where correct = true) as correct,
  count(*) filter (where correct = false) as incorrect
from public.review_log
where reviewed_at >= now() - interval '30 days'
group by date_trunc('day', reviewed_at)
order by day;

-- ═══════════════════════════════════════════════════════
-- ROW LEVEL SECURITY (RLS) — غیرفعال برای دسترسی عمومی
-- ═══════════════════════════════════════════════════════
alter table public.cards disable row level security;
alter table public.decks disable row level security;
alter table public.review_log disable row level security;
alter table public.settings disable row level security;

-- اگر خواستی بعداً RLS فعال کنی:
-- alter table public.cards enable row level security;
-- create policy "Public access" on public.cards for all using (true);

-- ═══════════════════════════════════════════════════════
-- GRANT PUBLIC ACCESS
-- ═══════════════════════════════════════════════════════
grant usage on schema public to anon, authenticated;
grant all on all tables in schema public to anon, authenticated;
grant all on all sequences in schema public to anon, authenticated;
grant execute on all functions in schema public to anon, authenticated;
