-- رفيق الحافظ V5: schema baseline. Run in Supabase SQL Editor.
create extension if not exists pgcrypto;
create table if not exists public.profiles (
 id uuid primary key references auth.users(id) on delete cascade,
 username text unique not null check (username ~ '^[a-zA-Z0-9._-]{3,32}$'),
 display_name text not null default '',
 role text not null check (role in ('المدير العام','مدير مركز','موجه','معلم','مشرف')),
 center_id uuid,
 active boolean not null default true,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create table if not exists public.centers (id uuid primary key default gen_random_uuid(), name text not null, address text, active boolean not null default true, created_at timestamptz not null default now());
alter table public.profiles drop constraint if exists profiles_center_id_fkey;
alter table public.profiles add constraint profiles_center_id_fkey foreign key(center_id) references public.centers(id) on delete set null;
create table if not exists public.circles (id uuid primary key default gen_random_uuid(), center_id uuid not null references public.centers(id) on delete cascade, name text not null, teacher_id uuid references public.profiles(id) on delete set null, active boolean not null default true, created_at timestamptz not null default now());
create table if not exists public.students (id uuid primary key default gen_random_uuid(), center_id uuid not null references public.centers(id) on delete cascade, circle_id uuid references public.circles(id) on delete set null, full_name text not null, student_code text, active boolean not null default true, created_by uuid references public.profiles(id), created_at timestamptz not null default now());
create table if not exists public.learning_records (id uuid primary key default gen_random_uuid(), center_id uuid not null references public.centers(id) on delete cascade, student_id uuid not null references public.students(id) on delete cascade, record_type text not null check(record_type in ('حفظ جديد','مراجعة','تثبيت - سرد')), surah text not null, from_ayah integer, to_ayah integer, grade text, notes text, recorded_at timestamptz not null default now(), created_by uuid references public.profiles(id));
create table if not exists public.attendance (id uuid primary key default gen_random_uuid(), center_id uuid not null references public.centers(id) on delete cascade, student_id uuid not null references public.students(id) on delete cascade, status text not null check(status in ('حاضر','غائب','غائب بعذر','متأخر','مستأذن')), reason text, attended_at date not null default current_date, created_by uuid references public.profiles(id));
create table if not exists public.tasks (id uuid primary key default gen_random_uuid(), center_id uuid references public.centers(id) on delete cascade, title text not null, done boolean not null default false, due_at date, assigned_to uuid references public.profiles(id), created_by uuid references public.profiles(id), created_at timestamptz not null default now());
create table if not exists public.user_permissions (user_id uuid not null references public.profiles(id) on delete cascade, permission text not null, granted boolean not null default true, primary key(user_id,permission));
create table if not exists public.audit_logs (id bigint generated always as identity primary key, actor_id uuid references public.profiles(id), action text not null, entity text, entity_id text, details jsonb not null default '{}'::jsonb, created_at timestamptz not null default now());
create table if not exists public.app_settings (key text primary key, value jsonb not null default '{}'::jsonb, updated_by uuid references public.profiles(id), updated_at timestamptz not null default now());
create or replace function public.is_general_admin() returns boolean language sql stable security definer set search_path=public as $$ select exists(select 1 from public.profiles p where p.id=auth.uid() and p.role='المدير العام' and p.active) $$;
create or replace function public.current_center_id() returns uuid language sql stable security definer set search_path=public as $$ select center_id from public.profiles where id=auth.uid() and active $$;
create or replace function public.can_access_center(target uuid) returns boolean language sql stable security definer set search_path=public as $$ select public.is_general_admin() or exists(select 1 from public.profiles p where p.id=auth.uid() and p.active and p.center_id=target and p.role in ('مدير مركز','موجه','معلم','مشرف')) $$;
alter table public.profiles enable row level security; alter table public.centers enable row level security; alter table public.circles enable row level security; alter table public.students enable row level security; alter table public.learning_records enable row level security; alter table public.attendance enable row level security; alter table public.tasks enable row level security; alter table public.user_permissions enable row level security; alter table public.audit_logs enable row level security; alter table public.app_settings enable row level security;
create policy "profiles read self or admin" on public.profiles for select to authenticated using (id=auth.uid() or public.is_general_admin() or center_id=public.current_center_id());
create policy "admin manage profiles" on public.profiles for all to authenticated using(public.is_general_admin()) with check(public.is_general_admin());
create policy "centers read scope" on public.centers for select to authenticated using(public.is_general_admin() or id=public.current_center_id());
create policy "admin manage centers" on public.centers for all to authenticated using(public.is_general_admin()) with check(public.is_general_admin());
create policy "circles scoped" on public.circles for all to authenticated using(public.can_access_center(center_id)) with check(public.can_access_center(center_id));
create policy "students scoped" on public.students for all to authenticated using(public.can_access_center(center_id)) with check(public.can_access_center(center_id));
create policy "learning records scoped" on public.learning_records for all to authenticated using(public.can_access_center(center_id)) with check(public.can_access_center(center_id));
create policy "attendance scoped" on public.attendance for all to authenticated using(public.can_access_center(center_id)) with check(public.can_access_center(center_id));
create policy "tasks scoped" on public.tasks for all to authenticated using(center_id is null and public.is_general_admin() or public.can_access_center(center_id)) with check(center_id is null and public.is_general_admin() or public.can_access_center(center_id));
create policy "permissions own or admin" on public.user_permissions for select to authenticated using(user_id=auth.uid() or public.is_general_admin());
create policy "admin manage permissions" on public.user_permissions for all to authenticated using(public.is_general_admin()) with check(public.is_general_admin());
create policy "audit admin read" on public.audit_logs for select to authenticated using(public.is_general_admin());
create policy "audit authenticated insert" on public.audit_logs for insert to authenticated with check(actor_id=auth.uid());
create policy "settings read auth" on public.app_settings for select to authenticated using(true);
create policy "settings admin manage" on public.app_settings for all to authenticated using(public.is_general_admin()) with check(public.is_general_admin());
grant usage on schema public to authenticated;
grant select,insert,update,delete on public.profiles,public.centers,public.circles,public.students,public.learning_records,public.attendance,public.tasks,public.user_permissions,public.audit_logs,public.app_settings to authenticated;
