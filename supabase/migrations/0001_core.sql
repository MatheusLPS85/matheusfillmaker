-- Cinefolio core schema: multi-tenant portfolios with RLS (Supabase/PostgreSQL)
create extension if not exists pgcrypto;

create type member_role as enum ('owner','editor','viewer');
create type publish_status as enum ('draft','published','archived');

create table profiles (
  id uuid primary key references auth.users on delete cascade,
  full_name text, is_super_admin boolean not null default false,
  created_at timestamptz not null default now());

create table portfolios (
  id uuid primary key default gen_random_uuid(),
  slug text unique not null check (slug ~ '^[a-z0-9-]{3,40}$'),
  name text not null, locale text not null default 'pt-BR',
  is_public boolean not null default false, suspended boolean not null default false,
  storage_limit_mb int not null default 5120,
  created_at timestamptz not null default now());

create table memberships (
  portfolio_id uuid references portfolios on delete cascade,
  user_id uuid references profiles on delete cascade,
  role member_role not null, primary key (portfolio_id, user_id));

create table custom_domains (
  id uuid primary key default gen_random_uuid(),
  portfolio_id uuid not null references portfolios on delete cascade,
  hostname text unique not null, verification_token text not null default encode(gen_random_bytes(16),'hex'),
  dns_verified boolean not null default false, https_ready boolean not null default false,
  created_at timestamptz not null default now());

create table media_assets (
  id uuid primary key default gen_random_uuid(),
  portfolio_id uuid not null references portfolios on delete cascade,
  folder text, path text not null, filename text not null, mime text not null,
  size_bytes bigint not null, alt text, width int, height int, duration_s numeric,
  created_at timestamptz not null default now());

create table categories (
  id uuid primary key default gen_random_uuid(),
  portfolio_id uuid not null references portfolios on delete cascade,
  label text not null, slug text not null, position int not null default 0,
  unique (portfolio_id, slug));

create table projects (
  id uuid primary key default gen_random_uuid(),
  portfolio_id uuid not null references portfolios on delete cascade,
  slug text not null, title text not null, client text, year int,
  category_id uuid references categories on delete set null,
  cover_asset uuid references media_assets on delete set null,
  preview_asset uuid references media_assets on delete set null,
  video_kind text check (video_kind in ('mp4','vimeo','youtube')), video_ref text,
  featured boolean not null default false, position int not null default 0,
  status publish_status not null default 'draft',
  draft jsonb not null default '{}', published jsonb,   -- draft vs published content
  seo jsonb not null default '{}', preview_token text,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  unique (portfolio_id, slug));

create table collaborators (
  id uuid primary key default gen_random_uuid(),
  portfolio_id uuid not null references portfolios on delete cascade,
  name text not null, url text);

create table project_credits (
  id uuid primary key default gen_random_uuid(),
  portfolio_id uuid not null references portfolios on delete cascade,
  project_id uuid not null references projects on delete cascade,
  role_label text not null, collaborator_id uuid references collaborators on delete set null,
  position int not null default 0);

create table project_blocks (
  id uuid primary key default gen_random_uuid(),
  portfolio_id uuid not null references portfolios on delete cascade,
  project_id uuid not null references projects on delete cascade,
  kind text not null, content jsonb not null default '{}', position int not null default 0);

create table photo_albums (
  id uuid primary key default gen_random_uuid(),
  portfolio_id uuid not null references portfolios on delete cascade,
  title text not null, cover_asset uuid references media_assets, position int default 0);
create table photos (
  id uuid primary key default gen_random_uuid(),
  portfolio_id uuid not null references portfolios on delete cascade,
  album_id uuid not null references photo_albums on delete cascade,
  asset_id uuid not null references media_assets, caption text, position int default 0);

create table showreels (
  id uuid primary key default gen_random_uuid(),
  portfolio_id uuid not null references portfolios on delete cascade,
  title text, kind text check (kind in ('mp4','vimeo','youtube')), ref text not null,
  mobile_ref text, poster_asset uuid references media_assets, is_primary boolean default false);

create table site_sections (
  id uuid primary key default gen_random_uuid(),
  portfolio_id uuid not null references portfolios on delete cascade,
  key text not null, visible boolean not null default true, position int not null default 0,
  draft jsonb not null default '{}', published jsonb, unique (portfolio_id, key));

create table appearance (
  portfolio_id uuid primary key references portfolios on delete cascade,
  draft jsonb not null default '{"accent":"#FF4D00","bg":"#080808","grain":0.06,"loader":true}',
  published jsonb);

create table nav_items (
  id uuid primary key default gen_random_uuid(),
  portfolio_id uuid not null references portfolios on delete cascade,
  label text not null, href text not null, visible boolean default true, position int default 0);

create table contact_messages (
  id uuid primary key default gen_random_uuid(),
  portfolio_id uuid not null references portfolios on delete cascade,
  name text not null, company text, email text not null, whatsapp text,
  project_type text, budget text, message text not null, read boolean default false,
  created_at timestamptz not null default now());

create table analytics_events (
  id bigint generated always as identity primary key,
  portfolio_id uuid not null references portfolios on delete cascade,
  kind text not null, path text, created_at timestamptz not null default now());

create table audit_logs (
  id bigint generated always as identity primary key,
  portfolio_id uuid references portfolios on delete set null,
  user_id uuid, action text not null, entity text, entity_id text, meta jsonb,
  created_at timestamptz not null default now());

-- Authorization helpers
create function is_super() returns boolean language sql stable security definer set search_path=public as
$$ select coalesce((select is_super_admin from profiles where id = auth.uid()), false) $$;
create function has_role(p uuid, roles member_role[]) returns boolean language sql stable security definer set search_path=public as
$$ select is_super() or exists(select 1 from memberships m join portfolios po on po.id=m.portfolio_id
   where m.portfolio_id=p and m.user_id=auth.uid() and m.role = any(roles) and not po.suspended) $$;

-- RLS: viewers read, editors/owners write; same rule on every tenant table
do $$ declare t text; begin
 foreach t in array array['media_assets','categories','projects','collaborators','project_credits','project_blocks',
  'photo_albums','photos','showreels','site_sections','appearance','nav_items','contact_messages','custom_domains'] loop
  execute format('alter table %I enable row level security', t);
  execute format('create policy %I on %I for select using (has_role(portfolio_id, array[''owner'',''editor'',''viewer'']::member_role[]))', t||'_r', t);
  execute format('create policy %I on %I for all using (has_role(portfolio_id, array[''owner'',''editor'']::member_role[])) with check (has_role(portfolio_id, array[''owner'',''editor'']::member_role[]))', t||'_w', t);
 end loop;
end $$;

-- Public read of PUBLISHED content for public, unsuspended portfolios
create function portfolio_is_live(p uuid) returns boolean language sql stable security definer set search_path=public as
$$ select exists(select 1 from portfolios where id=p and is_public and not suspended) $$;
create policy projects_public on projects for select using (status='published' and portfolio_is_live(portfolio_id));
create policy categories_public on categories for select using (portfolio_is_live(portfolio_id));
create policy nav_public on nav_items for select using (visible and portfolio_is_live(portfolio_id));
create policy sections_public on site_sections for select using (visible and portfolio_is_live(portfolio_id));
create policy appearance_public on appearance for select using (published is not null and portfolio_is_live(portfolio_id));

alter table profiles enable row level security;
create policy profiles_self on profiles for select using (id=auth.uid() or is_super());
create policy profiles_upd on profiles for update using (id=auth.uid()) with check (id=auth.uid() and is_super_admin = (select is_super_admin from profiles where id=auth.uid()));

alter table portfolios enable row level security;
create policy portfolios_r on portfolios for select using (has_role(id, array['owner','editor','viewer']::member_role[]) or (is_public and not suspended));
create policy portfolios_u on portfolios for update using (has_role(id, array['owner']::member_role[])) with check (has_role(id, array['owner']::member_role[]));
create policy portfolios_super on portfolios for all using (is_super()) with check (is_super());

alter table memberships enable row level security;
create policy memberships_r on memberships for select using (user_id=auth.uid() or has_role(portfolio_id, array['owner']::member_role[]));
create policy memberships_w on memberships for all using (has_role(portfolio_id, array['owner']::member_role[])) with check (has_role(portfolio_id, array['owner']::member_role[]));

alter table analytics_events enable row level security;
create policy analytics_r on analytics_events for select using (has_role(portfolio_id, array['owner','editor','viewer']::member_role[]));
alter table audit_logs enable row level security;
create policy audit_r on audit_logs for select using (has_role(portfolio_id, array['owner']::member_role[]));
-- NOTE: inserts to contact_messages/analytics_events/audit_logs happen server-side (service role) after validation + rate limiting.

-- Auto-create profile on signup
create function handle_new_user() returns trigger language plpgsql security definer set search_path=public as
$$ begin insert into profiles(id, full_name) values (new.id, new.raw_user_meta_data->>'full_name'); return new; end $$;
create trigger on_auth_user_created after insert on auth.users for each row execute function handle_new_user();

-- Storage: private bucket, objects live under <portfolio_id>/...
insert into storage.buckets(id,name,public) values ('media','media',false) on conflict do nothing;
create policy media_read on storage.objects for select using (bucket_id='media' and has_role((split_part(name,'/',1))::uuid, array['owner','editor','viewer']::member_role[]));
create policy media_write on storage.objects for all using (bucket_id='media' and has_role((split_part(name,'/',1))::uuid, array['owner','editor']::member_role[]))
  with check (bucket_id='media' and has_role((split_part(name,'/',1))::uuid, array['owner','editor']::member_role[]));
