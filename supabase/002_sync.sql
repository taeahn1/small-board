-- Crew — v2: 여러 명 · 여러 기기 동기화
-- SQL Editor에 통째로 붙여넣고 Run. (001 schema.sql 다음에 실행. 여러 번 실행해도 안전)
--
-- 설계: 앱과 웹이 쓰는 객체(트랙·약속·리뷰·기록·회의)를 docs 테이블 하나에 JSON 문서로 저장한다.
--  · id는 클라이언트가 만든 UUID → 같은 변경을 여러 번 보내도 한 번만 반영 (outbox 재전송 안전)
--  · updated_at은 서버가 매긴다 → "마지막 동기화 이후 바뀐 것만" 내려받기
--  · 삭제는 deleted_at 표시 → 다른 기기에도 삭제가 전달됨
--  · 이사회 멤버만 읽고 쓸 수 있음 (RLS)

-- ───────── 프로필: 가입하면 자동 생성 ─────────
create or replace function handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into profiles(id, name) values (new.id, coalesce(new.raw_user_meta_data->>'name', split_part(new.email, '@', 1), ''))
  on conflict (id) do nothing;
  return new;
end $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users for each row execute function handle_new_user();
insert into profiles(id, name) select id, split_part(coalesce(email, ''), '@', 1) from auth.users on conflict do nothing;

alter table profiles add column if not exists now_doing text;
alter table profiles add column if not exists presence_since timestamptz;

-- ───────── 이사회 만들기 · 합류 · 나가기 ─────────
create or replace function create_board(board_name text) returns boards
language plpgsql security definer set search_path = public as $$
declare b boards;
begin
  insert into boards(name, created_by) values (board_name, auth.uid()) returning * into b;
  insert into board_members(board_id, user_id, role) values (b.id, auth.uid(), 'owner');
  return b;
end $$;

drop function if exists join_board(text);
create or replace function join_board(code text) returns boards
language plpgsql security definer set search_path = public as $$
declare b boards;
begin
  select * into b from boards where invite_code = lower(trim(code));
  if b.id is null then raise exception '초대 코드를 찾을 수 없어요'; end if;
  insert into board_members(board_id, user_id) values (b.id, auth.uid()) on conflict do nothing;
  return b;
end $$;

create or replace function leave_board(b uuid) returns void
language sql security definer set search_path = public as $$
  delete from board_members where board_id = b and user_id = auth.uid();
$$;

-- 이사회 이름 바꾸기 (멤버면 가능)
drop policy if exists "members update board" on boards;
create policy "members update board" on boards for update using (is_member(id));

-- ───────── 문서 저장소 ─────────
create table if not exists docs (
  id uuid primary key,
  board_id uuid not null references boards on delete cascade,
  kind text not null,                 -- track | pledge | review | record | meeting
  data jsonb not null,
  updated_at timestamptz not null default now(),
  updated_by uuid default auth.uid(),
  deleted_at timestamptz
);
create index if not exists docs_board_updated on docs(board_id, updated_at);

create or replace function touch_updated_at() returns trigger language plpgsql as $$
begin new.updated_at = clock_timestamp(); new.updated_by = auth.uid(); return new; end $$;
drop trigger if exists docs_touch on docs;
create trigger docs_touch before insert or update on docs for each row execute function touch_updated_at();

alter table docs enable row level security;
drop policy if exists "board rw" on docs;
create policy "board rw" on docs for all using (is_member(board_id)) with check (is_member(board_id));

-- 프로필(이름·색·출근 상태)도 updated_at 자동
drop trigger if exists profiles_touch on profiles;
create or replace function touch_profile() returns trigger language plpgsql as $$
begin new.updated_at = clock_timestamp(); return new; end $$;
create trigger profiles_touch before update on profiles for each row execute function touch_profile();

-- ───────── 계정 삭제 (App Store 필수) ─────────
create or replace function delete_account() returns void
language plpgsql security definer set search_path = public, auth as $$
begin
  delete from board_members where user_id = auth.uid();
  delete from profiles where id = auth.uid();
  delete from auth.users where id = auth.uid();
end $$;

-- ───────── 실시간 ─────────
do $$ begin
  begin alter publication supabase_realtime add table docs; exception when duplicate_object then null; end;
  begin alter publication supabase_realtime add table board_members; exception when duplicate_object then null; end;
end $$;
alter table docs replica identity full;
alter table profiles replica identity full;
