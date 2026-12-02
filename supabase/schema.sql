-- 작은 이사회 — Supabase schema (v1)
-- 앱(iOS)과 데스크탑 웹이 같은 DB를 쓴다. 모든 테이블은 RLS로 "같은 이사회(board) 멤버만" 접근.
-- Supabase SQL Editor에 통째로 붙여넣고 실행하면 된다.

create extension if not exists "pgcrypto";

-- ───────────── 사람과 이사회 ─────────────
create table if not exists profiles (
  id uuid primary key references auth.users on delete cascade,
  name text not null default '',
  color text not null default 'blue',          -- 멤버 고유 색
  tz text not null default 'Asia/Seoul',
  status text not null default 'idle',         -- idle | working | checkedin | resting
  status_note text,                            -- 지금 하는 약속
  status_since timestamptz,
  updated_at timestamptz not null default now()
);

create table if not exists boards (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  invite_code text unique not null default encode(gen_random_bytes(6), 'hex'),
  cadence_days int not null default 14,        -- 이사회 주기
  created_by uuid references profiles(id),
  created_at timestamptz not null default now()
);

create table if not exists board_members (
  board_id uuid references boards on delete cascade,
  user_id uuid references profiles on delete cascade,
  role text not null default 'member',
  joined_at timestamptz not null default now(),
  primary key (board_id, user_id)
);

create or replace function is_member(b uuid) returns boolean
language sql security definer stable as $$
  select exists(select 1 from board_members where board_id = b and user_id = auth.uid())
$$;

-- ───────────── 다섯 블록 ─────────────
create table if not exists tracks (
  id uuid primary key default gen_random_uuid(),
  board_id uuid not null references boards on delete cascade,
  title text not null,
  emoji text not null default '📌',
  kind text not null default 'personal',       -- personal | exam | shared | discussion | writing
  owner_ids uuid[] not null default '{}',
  decider_id uuid,
  resting boolean not null default false,      -- 쉼 모드
  archived boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists cycles (
  id uuid primary key default gen_random_uuid(),
  track_id uuid not null references tracks on delete cascade,
  title text not null,
  starts_on date not null,
  ends_on date not null,
  ritual text,                                 -- "매주 금요일 시연"
  updated_at timestamptz not null default now()
);

create table if not exists goals (
  id uuid primary key default gen_random_uuid(),
  track_id uuid not null references tracks on delete cascade,
  title text not null,
  metric text,
  health text not null default 'onTrack',      -- onTrack | atRisk | offTrack
  health_note text,
  due_on date,
  updated_at timestamptz not null default now()
);

create table if not exists milestones (
  id uuid primary key default gen_random_uuid(),
  goal_id uuid references goals on delete cascade,
  track_id uuid not null references tracks on delete cascade,
  title text not null,
  done_when text,
  due_on date not null,
  done boolean not null default false,
  updated_at timestamptz not null default now()
);

create table if not exists pledges (                -- 약속
  id uuid primary key default gen_random_uuid(),
  track_id uuid not null references tracks on delete cascade,
  cycle_id uuid references cycles on delete set null,
  owner_id uuid not null references profiles,
  title text not null,
  due_on date,
  state text not null default 'todo',          -- todo | doing | review | done | dropped
  artifact_kind text,                          -- link | photo | file | note
  artifact text,
  postpone_count int not null default 0,
  postpone_reason text,
  drop_reason text,
  repeat_rule text,                            -- "weekly:1" 등
  done_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists review_requests (
  id uuid primary key default gen_random_uuid(),
  board_id uuid not null references boards on delete cascade,
  from_id uuid not null references profiles,
  to_id uuid not null references profiles,
  subject_kind text not null,                  -- pledge | record
  subject_id uuid not null,
  title text not null,
  questions text[] not null default '{}',
  due_at timestamptz not null,
  verdict text,                                -- good | revise
  summary text,
  answered_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists records (                -- 기록 (글·링크·회의록·결정·로그)
  id uuid primary key default gen_random_uuid(),
  board_id uuid not null references boards on delete cascade,
  track_id uuid references tracks on delete cascade,
  author_id uuid not null references profiles,
  kind text not null,                          -- note | link | writing | meeting | decision | daily | weekly | discussion
  title text not null default '',
  body text not null default '',
  url text,
  why text,                                    -- 공유 이유 한 줄
  reveal_at timestamptz,                       -- 토론: 이 시각 전엔 남의 메모 숨김
  meta jsonb not null default '{}',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists comments (            -- 모든 기록은 스레드
  id uuid primary key default gen_random_uuid(),
  record_id uuid not null references records on delete cascade,
  author_id uuid not null references profiles,
  body text not null,
  anchor text,                                 -- 문장 인덱스 / 타임스탬프(초)
  created_at timestamptz not null default now()
);

create table if not exists nudges (              -- 응원·찌르기 (하루 1회)
  id uuid primary key default gen_random_uuid(),
  board_id uuid not null references boards on delete cascade,
  from_id uuid not null references profiles,
  to_id uuid not null references profiles,
  kind text not null,                          -- cheer | poke
  day date not null default current_date,
  unique (from_id, to_id, day)
);

-- ───────────── RLS ─────────────
alter table profiles enable row level security;
alter table boards enable row level security;
alter table board_members enable row level security;
alter table tracks enable row level security;
alter table cycles enable row level security;
alter table goals enable row level security;
alter table milestones enable row level security;
alter table pledges enable row level security;
alter table review_requests enable row level security;
alter table records enable row level security;
alter table comments enable row level security;
alter table nudges enable row level security;

create policy "own profile" on profiles for all using (id = auth.uid()) with check (id = auth.uid());
create policy "see boardmates" on profiles for select using (
  exists(select 1 from board_members a join board_members b on a.board_id = b.board_id
         where a.user_id = auth.uid() and b.user_id = profiles.id));

create policy "members read board" on boards for select using (is_member(id));
create policy "create board" on boards for insert with check (created_by = auth.uid());
create policy "members" on board_members for select using (is_member(board_id));
create policy "join self" on board_members for insert with check (user_id = auth.uid());

create policy "board rw" on tracks for all using (is_member(board_id)) with check (is_member(board_id));
create policy "board rw" on cycles for all using (is_member((select board_id from tracks t where t.id = track_id)));
create policy "board rw" on goals for all using (is_member((select board_id from tracks t where t.id = track_id)));
create policy "board rw" on milestones for all using (is_member((select board_id from tracks t where t.id = track_id)));
create policy "board rw" on pledges for all using (is_member((select board_id from tracks t where t.id = track_id)));
create policy "board rw" on review_requests for all using (is_member(board_id)) with check (is_member(board_id));
create policy "board rw" on records for all using (is_member(board_id)) with check (is_member(board_id));
create policy "board rw" on comments for all using (is_member((select board_id from records r where r.id = record_id)));
create policy "board rw" on nudges for all using (is_member(board_id)) with check (from_id = auth.uid());

-- 초대 코드로 합류 (링크: https://taeahn1.github.io/small-board/join.html?c=CODE)
create or replace function join_board(code text) returns uuid
language plpgsql security definer as $$
declare b uuid;
begin
  select id into b from boards where invite_code = code;
  if b is null then raise exception 'invalid code'; end if;
  insert into board_members(board_id, user_id) values (b, auth.uid()) on conflict do nothing;
  return b;
end $$;

-- 실시간: 현황 줄·리뷰함이 즉시 갱신되도록
alter publication supabase_realtime add table profiles, pledges, review_requests, records, comments;
