-- Prestação de Contas - Paróquia da Torre
-- Cole este script inteiro no Supabase: SQL Editor > New query > Run
-- Pode rodar mais de uma vez sem apagar dados.

-- 1) Tabela de perfis
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text not null,
  role text not null default 'user' check (role in ('admin','user')),
  created_at timestamptz not null default now()
);

-- 2) Tabela de prestações
create table if not exists public.expenses (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  username text,
  pastoral text not null,
  expense_date date not null,
  amount numeric(12,2) not null check (amount > 0),
  description text,
  file_url text,
  file_name text,
  status text not null default 'pendente' check (status in ('pendente','aprovada','rejeitada','paga')),
  review_note text,
  created_at timestamptz not null default now()
);

-- Se a tabela já existia sem as colunas novas:
alter table public.expenses add column if not exists status text not null default 'pendente';
alter table public.expenses add column if not exists review_note text;

-- 3) Segurança (RLS): cada um vê as suas; gestor vê e decide todas
alter table public.profiles enable row level security;
alter table public.expenses enable row level security;

create or replace function public.is_admin()
returns boolean language sql security definer stable as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'admin');
$$;

drop policy if exists "profiles_select" on public.profiles;
create policy "profiles_select" on public.profiles for select to authenticated
  using (id = auth.uid() or public.is_admin());

drop policy if exists "profiles_insert" on public.profiles;
create policy "profiles_insert" on public.profiles for insert to authenticated
  with check (id = auth.uid() or public.is_admin());

drop policy if exists "profiles_update" on public.profiles;
create policy "profiles_update" on public.profiles for update to authenticated
  using (public.is_admin()) with check (public.is_admin());

drop policy if exists "expenses_select" on public.expenses;
create policy "expenses_select" on public.expenses for select to authenticated
  using (user_id = auth.uid() or public.is_admin());

drop policy if exists "expenses_insert" on public.expenses;
create policy "expenses_insert" on public.expenses for insert to authenticated
  with check (user_id = auth.uid());

drop policy if exists "expenses_update" on public.expenses;
create policy "expenses_update" on public.expenses for update to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- 4) Bucket de comprovantes (público para leitura do link, envio só logado)
insert into storage.buckets (id, name, public)
values ('comprovantes','comprovantes', true)
on conflict (id) do update set public = true;

drop policy if exists "comprovantes_upload" on storage.objects;
create policy "comprovantes_upload" on storage.objects for insert to authenticated
  with check (bucket_id = 'comprovantes');

drop policy if exists "comprovantes_read" on storage.objects;
create policy "comprovantes_read" on storage.objects for select to public
  using (bucket_id = 'comprovantes');
