
create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text,
  created_at timestamptz not null default now()
);

create table if not exists public.invoices (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  client_name text not null,
  description text not null,
  amount numeric(12,2) not null check (amount > 0),
  status text not null default 'pending'
    check (status in ('pending','paid','cancelled')),
  created_at timestamptz not null default now()
);

create table if not exists public.payments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  provider text not null check (provider in ('mtn','orange')),
  phone text not null,
  plan text not null check (plan in ('starter','business','pro')),
  amount integer not null check (amount > 0),
  status text not null default 'pending'
    check (status in ('pending','successful','failed')),
  provider_reference text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.subscriptions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references auth.users(id) on delete cascade,
  plan text not null check (plan in ('starter','business','pro')),
  status text not null default 'active',
  starts_at timestamptz not null default now(),
  ends_at timestamptz
);

alter table public.profiles enable row level security;
alter table public.invoices enable row level security;
alter table public.payments enable row level security;
alter table public.subscriptions enable row level security;

drop policy if exists "profile own read" on public.profiles;
create policy "profile own read" on public.profiles
for select to authenticated using (id = auth.uid());

drop policy if exists "profile own insert" on public.profiles;
create policy "profile own insert" on public.profiles
for insert to authenticated with check (id = auth.uid());

drop policy if exists "invoice own access" on public.invoices;
create policy "invoice own access" on public.invoices
for all to authenticated
using (user_id = auth.uid())
with check (user_id = auth.uid());

drop policy if exists "payment own read" on public.payments;
create policy "payment own read" on public.payments
for select to authenticated using (user_id = auth.uid());

drop policy if exists "subscription own read" on public.subscriptions;
create policy "subscription own read" on public.subscriptions
for select to authenticated using (user_id = auth.uid());

create or replace function public.create_profile_for_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles(id,email)
  values(new.id,new.email)
  on conflict (id) do update set email = excluded.email;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute procedure public.create_profile_for_new_user();
