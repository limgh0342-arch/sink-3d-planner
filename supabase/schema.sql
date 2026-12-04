-- 싱크대 3D 도면 · 업체용 데이터베이스
-- Supabase 대시보드 → SQL Editor 에 이 파일 전체를 붙여 넣고 Run 을 누르면 됩니다.
-- 여러 번 실행해도 안전하도록 작성했습니다.

create extension if not exists pgcrypto;

-- 업체 (가입한 싱크대 업체 하나당 한 줄)
create table if not exists public.companies (
  id            uuid primary key default gen_random_uuid(),
  name          text not null,
  info          jsonb not null default '{}'::jsonb,   -- 대표자, 사업자번호, 주소, 연락처, 계좌, 로고, 도장
  prices        jsonb not null default '{}'::jsonb,   -- 업체 단가표
  plan          text not null default 'trial',         -- trial / basic / team (결제 붙일 때 사용)
  trial_ends_at timestamptz not null default (now() + interval '14 days'),
  created_at    timestamptz not null default now()
);

-- 업체 구성원 (사장, 직원)
create table if not exists public.members (
  company_id uuid not null references public.companies(id) on delete cascade,
  user_id    uuid not null references auth.users(id) on delete cascade,
  role       text not null default 'owner',            -- owner / staff
  created_at timestamptz not null default now(),
  primary key (company_id, user_id)
);
create index if not exists members_user_idx on public.members(user_id);

-- 고객 현장 (도면 + 견적 한 건)
create table if not exists public.projects (
  id          uuid primary key default gen_random_uuid(),
  company_id  uuid not null references public.companies(id) on delete cascade,
  created_by  uuid default auth.uid() references auth.users(id) on delete set null,
  site        text not null default '',
  customer    text not null default '',
  status      text not null default 'consult',         -- consult / sent / contract / done / lost
  data        jsonb not null default '{}'::jsonb,       -- 실측값, 스타일, 견적 당시 단가
  share_token text unique,                              -- 고객용 링크 열쇠 (없으면 공유 안 됨)
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
create index if not exists projects_company_idx on public.projects(company_id, updated_at desc);

-- 지금 로그인한 사람이 그 업체 구성원인지
create or replace function public.is_member(cid uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.members m where m.company_id = cid and m.user_id = auth.uid());
$$;

alter table public.companies enable row level security;
alter table public.members   enable row level security;
alter table public.projects  enable row level security;

drop policy if exists companies_read   on public.companies;
drop policy if exists companies_update on public.companies;
create policy companies_read   on public.companies for select to authenticated using (public.is_member(id));
create policy companies_update on public.companies for update to authenticated using (public.is_member(id)) with check (public.is_member(id));

drop policy if exists members_read on public.members;
create policy members_read on public.members for select to authenticated
  using (user_id = auth.uid() or public.is_member(company_id));

drop policy if exists projects_all on public.projects;
create policy projects_all on public.projects for all to authenticated
  using (public.is_member(company_id)) with check (public.is_member(company_id));

-- 가입 직후 업체 만들기: 업체 한 줄 + 만든 사람을 사장(owner)으로 등록
create or replace function public.create_company(p_name text)
returns public.companies language plpgsql security definer set search_path = public as $$
declare c public.companies;
begin
  if auth.uid() is null then raise exception '로그인이 필요합니다'; end if;
  select co.* into c from public.companies co join public.members m on m.company_id = co.id
   where m.user_id = auth.uid() limit 1;
  if found then return c; end if;
  insert into public.companies(name) values (coalesce(nullif(trim(p_name), ''), '우리 업체')) returning * into c;
  insert into public.members(company_id, user_id, role) values (c.id, auth.uid(), 'owner');
  return c;
end;
$$;

-- 고객용 링크: 로그인 없이 열쇠(token)로 도면 한 건과 업체 연락처만 읽기
create or replace function public.get_shared(p_token text)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
           'data', p.data,
           'status', p.status,
           'company', jsonb_build_object('name', c.name, 'info', c.info))
    from public.projects p join public.companies c on c.id = p.company_id
   where p_token is not null and length(p_token) >= 16 and p.share_token = p_token
   limit 1;
$$;

revoke all on function public.create_company(text) from public, anon;
grant execute on function public.create_company(text) to authenticated;
revoke all on function public.get_shared(text) from public;
grant execute on function public.get_shared(text) to anon, authenticated;
grant select, insert, update, delete on public.projects to authenticated;
grant select, update on public.companies to authenticated;
grant select on public.members to authenticated;
