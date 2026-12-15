-- TravelSyncDev co-edit prototype (test.html only)
-- Run once in Supabase SQL Editor. Safe to re-run: existing data/links are kept.
-- Only SHA-256 hashes of invite tokens are stored here, never the tokens.
create extension if not exists pgcrypto with schema extensions;

create table if not exists public.dev_coedit_trips (
  id text primary key,
  content jsonb not null default '{}'::jsonb,
  version bigint not null default 1,
  updated_at timestamptz not null default now(),
  updated_by text
);
create table if not exists public.dev_coedit_links (
  id uuid primary key default gen_random_uuid(),
  trip_id text not null references public.dev_coedit_trips(id) on delete cascade,
  role text not null check (role in ('owner','editor','viewer')),
  display_name text not null,
  token_hash text not null unique check (token_hash ~ '^[0-9a-f]{64}$'),
  revoked boolean not null default false,
  created_at timestamptz not null default now(),
  last_used_at timestamptz
);
create table if not exists public.dev_coedit_audit (
  id bigint generated always as identity primary key,
  trip_id text not null references public.dev_coedit_trips(id) on delete cascade,
  actor_name text not null,
  actor_role text not null,
  action text not null,
  version bigint,
  created_at timestamptz not null default now()
);
alter table public.dev_coedit_trips enable row level security;
alter table public.dev_coedit_links enable row level security;
alter table public.dev_coedit_audit enable row level security;
revoke all on public.dev_coedit_trips, public.dev_coedit_links, public.dev_coedit_audit from anon, authenticated;

insert into public.dev_coedit_trips(id, content, version)
values ('coedit-test-1', '{}'::jsonb, 1)
on conflict (id) do nothing;

-- Seed the three test links (hashes only). Re-running will not un-revoke a link.
insert into public.dev_coedit_links(trip_id, role, display_name, token_hash) values
 ('coedit-test-1','owner','Suki (owner)','be26a0a0f81e5bfe007601e69395009c68977cd67ad788bfc0c2c889d6f6e260'),
 ('coedit-test-1','editor','測試朋友 (editor)','7c64e53115683b9b5b1fc6cb10aa01f652b67db91ee64ee7407bc849fb8e7a20'),
 ('coedit-test-1','viewer','只睇 (viewer)','e8d4bd15d1e300059924e64c4c7861a3c9fcaf77922b3b531ca89ba2c1a91776')
on conflict (token_hash) do nothing;

create or replace function public.dev_coedit_actor(p_token text)
returns public.dev_coedit_links language plpgsql security definer set search_path = public, extensions as $$
declare a public.dev_coedit_links;
begin
  if p_token is null or length(p_token) < 20 then raise exception 'invalid_link'; end if;
  select * into a from public.dev_coedit_links
   where token_hash = encode(extensions.digest(convert_to(p_token, 'UTF8'), 'sha256'), 'hex') and not revoked;
  if not found then raise exception 'invalid_link'; end if;
  update public.dev_coedit_links set last_used_at = now() where id = a.id;
  return a;
end $$;

create or replace function public.dev_coedit_get(p_token text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare a public.dev_coedit_links; t public.dev_coedit_trips; links jsonb; audit jsonb;
begin
  a := public.dev_coedit_actor(p_token);
  select * into t from public.dev_coedit_trips where id = a.trip_id;
  if a.role = 'owner' then
    select coalesce(jsonb_agg(jsonb_build_object('id',id,'role',role,'name',display_name,'revoked',revoked,'created_at',created_at,'last_used_at',last_used_at,'is_self',id=a.id) order by created_at), '[]'::jsonb)
      into links from public.dev_coedit_links where trip_id = a.trip_id;
  else links := '[]'::jsonb; end if;
  select coalesce(jsonb_agg(x order by x.created_at desc), '[]'::jsonb) into audit from (
    select actor_name, actor_role, action, version, created_at
    from public.dev_coedit_audit where trip_id = a.trip_id order by created_at desc limit 20) x;
  return jsonb_build_object('role',a.role,'name',a.display_name,'trip_id',t.id,
    'content',t.content,'version',t.version,'updated_at',t.updated_at,'updated_by',t.updated_by,
    'links',links,'audit',audit);
end $$;

create or replace function public.dev_coedit_save(p_token text, p_expected_version bigint, p_content jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare a public.dev_coedit_links; t public.dev_coedit_trips;
begin
  a := public.dev_coedit_actor(p_token);
  if a.role = 'viewer' then raise exception 'read_only'; end if;
  if p_content is null or jsonb_typeof(p_content) <> 'object' then raise exception 'invalid_content'; end if;
  update public.dev_coedit_trips
     set content = p_content, version = version + 1, updated_at = now(), updated_by = a.display_name
   where id = a.trip_id and version = p_expected_version
   returning * into t;
  if not found then
    select * into t from public.dev_coedit_trips where id = a.trip_id;
    return jsonb_build_object('ok',false,'conflict',true,'version',t.version,
      'updated_by',t.updated_by,'updated_at',t.updated_at,'content',t.content);
  end if;
  insert into public.dev_coedit_audit(trip_id,actor_name,actor_role,action,version)
  values (a.trip_id,a.display_name,a.role,'save',t.version);
  return jsonb_build_object('ok',true,'conflict',false,'version',t.version,'updated_by',t.updated_by);
end $$;

create or replace function public.dev_coedit_create_link(p_token text, p_role text, p_name text, p_new_token_hash text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare a public.dev_coedit_links; n public.dev_coedit_links;
begin
  a := public.dev_coedit_actor(p_token);
  if a.role <> 'owner' then raise exception 'owner_only'; end if;
  if p_role not in ('owner','editor','viewer') then raise exception 'invalid_role'; end if;
  if coalesce(trim(p_name),'') = '' then raise exception 'name_required'; end if;
  if p_new_token_hash !~ '^[0-9a-f]{64}$' then raise exception 'invalid_hash'; end if;
  insert into public.dev_coedit_links(trip_id,role,display_name,token_hash)
  values (a.trip_id,p_role,trim(p_name),p_new_token_hash) returning * into n;
  insert into public.dev_coedit_audit(trip_id,actor_name,actor_role,action)
  values (a.trip_id,a.display_name,a.role,'create_'||p_role||':'||trim(p_name));
  return jsonb_build_object('id',n.id,'role',n.role,'name',n.display_name,'revoked',n.revoked);
end $$;

create or replace function public.dev_coedit_revoke_link(p_token text, p_link_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare a public.dev_coedit_links; n public.dev_coedit_links; target public.dev_coedit_links;
begin
  a := public.dev_coedit_actor(p_token);
  if a.role <> 'owner' then raise exception 'owner_only'; end if;
  select * into target from public.dev_coedit_links where id = p_link_id and trip_id = a.trip_id and not revoked;
  if not found then raise exception 'link_not_found'; end if;
  if target.id = a.id then raise exception 'cannot_revoke_self'; end if;
  if target.role = 'owner' and (select count(*) from public.dev_coedit_links where trip_id = a.trip_id and role='owner' and not revoked) <= 1 then
    raise exception 'cannot_revoke_last_owner';
  end if;
  update public.dev_coedit_links set revoked = true
   where id = p_link_id and trip_id = a.trip_id returning * into n;
  if not found then raise exception 'link_not_found'; end if;
  insert into public.dev_coedit_audit(trip_id,actor_name,actor_role,action)
  values (a.trip_id,a.display_name,a.role,'revoke:'||n.display_name);
  return jsonb_build_object('ok',true,'id',n.id,'revoked',true);
end $$;

revoke all on function public.dev_coedit_actor(text) from public, anon, authenticated;
grant execute on function public.dev_coedit_get(text) to anon, authenticated;
grant execute on function public.dev_coedit_save(text,bigint,jsonb) to anon, authenticated;
grant execute on function public.dev_coedit_create_link(text,text,text,text) to anon, authenticated;
grant execute on function public.dev_coedit_revoke_link(text,uuid) to anon, authenticated;
