# TravelSyncDev Supabase setup

TravelSyncDev uses its **own** tables and storage bucket so development never
touches the production TravelSync data:

| Purpose | Production (TravelSync) | Dev (this repo) |
| --- | --- | --- |
| Active trip config | `app_config` | `dev_app_config` |
| Trip data | `private_trip_data` | `dev_private_trip_data` |
| Image uploads | `uploads` bucket | `dev-uploads` bucket |

The dev app deliberately does **not** fall back to the production tables.
Until the SQL below has been run, it shows a "setup needed" message.

## 1. Create the dev tables (run once)

Open the Supabase Dashboard for the existing project → **SQL Editor** →
**New query**, paste this, and press **Run**:

```sql
-- TravelSyncDev-only tables (separate from production TravelSync)
create table if not exists public.dev_app_config (
  id integer primary key,
  active_trip_id text not null
);

insert into public.dev_app_config (id, active_trip_id)
values (1, 'dev-trip-1')
on conflict (id) do nothing;

create table if not exists public.dev_private_trip_data (
  id text primary key,
  content jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

alter table public.dev_app_config enable row level security;
alter table public.dev_private_trip_data enable row level security;

-- Policies matching the current app model (anon key from the frontend).
-- SECURITY NOTE: these allow anyone with the public anon key to read/write
-- the dev tables. That matches how the app works today, but it is not real
-- access control. Before putting anything sensitive in here, move to
-- Supabase Auth and restrict these policies to authenticated users.
drop policy if exists "dev_app_config anon read" on public.dev_app_config;
create policy "dev_app_config anon read"
  on public.dev_app_config for select to anon using (true);

drop policy if exists "dev_app_config anon update" on public.dev_app_config;
create policy "dev_app_config anon update"
  on public.dev_app_config for update to anon using (true) with check (true);

drop policy if exists "dev_private_trip_data anon read" on public.dev_private_trip_data;
create policy "dev_private_trip_data anon read"
  on public.dev_private_trip_data for select to anon using (true);

drop policy if exists "dev_private_trip_data anon insert" on public.dev_private_trip_data;
create policy "dev_private_trip_data anon insert"
  on public.dev_private_trip_data for insert to anon with check (true);

drop policy if exists "dev_private_trip_data anon update" on public.dev_private_trip_data;
create policy "dev_private_trip_data anon update"
  on public.dev_private_trip_data for update to anon using (true) with check (true);
```

## 2. Create the dev uploads bucket

Either in the Dashboard (**Storage → New bucket**, name `dev-uploads`,
public bucket **on**), or run this SQL as well:

```sql
insert into storage.buckets (id, name, public)
values ('dev-uploads', 'dev-uploads', true)
on conflict (id) do nothing;

-- Same security note as above: public read, anon write/delete for dev only.
drop policy if exists "dev-uploads public read" on storage.objects;
create policy "dev-uploads public read"
  on storage.objects for select to public
  using (bucket_id = 'dev-uploads');

drop policy if exists "dev-uploads anon insert" on storage.objects;
create policy "dev-uploads anon insert"
  on storage.objects for insert to anon
  with check (bucket_id = 'dev-uploads');

drop policy if exists "dev-uploads anon delete" on storage.objects;
create policy "dev-uploads anon delete"
  on storage.objects for delete to anon
  using (bucket_id = 'dev-uploads');
```

## 3. Check it works

Open the TravelSyncDev page. The sync status should show 已同步 / Synced
instead of 未建表 / Setup needed. The first save creates the `dev-trip-1`
row in `dev_private_trip_data` automatically.

## AI feature (reserved, not enabled)

The AI buttons are placeholders: they show "AI 功能預留，尚未啟用" and do
not call any AI API, so nothing is charged. The code has an `aiProvider`
stub in `index.html` with notes on how to connect it later through a
Supabase Edge Function (API key stays server-side, never in the frontend).
