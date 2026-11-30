create extension if not exists pgcrypto;
create type zone_t as enum ('Zone 1 – Old Syllabus','Zone 2 – Test Syllabus','Zone 3 – Live Classes');
create type completion_t as enum ('Pending','Done');
create type ynp_t as enum ('Yes','Partial','No');
create type test_type_t as enum ('Minor','Major','Semi Major','Micro');
create type test_status_t as enum ('Upcoming','Completed');
create type mistake_t as enum ('Concept','Silly','Confusion','Backlog');
create table public.daily_logs (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null default auth.uid() references auth.users(id),
 log_date date not null,
 available_study_hours numeric(4,1) check (available_study_hours >= 0),
 actual_study_hours numeric(4,1) check (actual_study_hours >= 0),
 morning_saved boolean not null default false,
 evening_reviewed boolean not null default false,
 revision_completed ynp_t, dpp_completed ynp_t,
 pending_reason text, carry_forward_tasks text, daily_remarks text,
 morning_planning_status text not null default 'Not Started' check (morning_planning_status in ('Not Started','Draft','Saved')),
 evening_review_status text not null default 'Pending' check (evening_review_status in ('Pending','Partial','Completed')),
 last_night_sleep_hours numeric(4,1) check (last_night_sleep_hours between 0 and 24),
 airtable_id text, created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 unique (user_id, log_date), unique (user_id, airtable_id)
);
create table public.study_targets ( -- MORNING plan: immutable (see 002)
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null default auth.uid() references auth.users(id),
 daily_log_id uuid references public.daily_logs(id) on delete restrict,
 target_date date not null,
 title text not null,
 zone zone_t not null,
 live_class_slot text not null default 'N/A' check (live_class_slot in ('Class 1','Class 2','N/A')),
 category text, subject text, sthana text, chapter text,
 revision boolean not null default false, dpp boolean not null default false,
 extra_activity text[] not null default '{}', manual_note text,
 target_type text, -- Target 1/2/3, Self Study, tests (app draft field)
 completion_status completion_t not null default 'Pending',
 reviewed_at timestamptz, revision_details text, dpp_details text, target_order int,
 carried_from_target_id uuid unique references public.study_targets(id),
 is_void boolean not null default false, void_reason text, voided_at timestamptz,
 airtable_id text, created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 unique (user_id, airtable_id)
);
create table public.weekly_tests (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null default auth.uid() references auth.users(id),
 test_name text not null, test_date date not null, test_type test_type_t not null,
 subject text, sthana text, chapter text, syllabus_notes text,
 status test_status_t not null default 'Upcoming',
 airtable_id text, created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 unique (user_id, airtable_id)
);
create table public.test_results (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null default auth.uid() references auth.users(id),
 weekly_test_id uuid references public.weekly_tests(id) on delete set null,
 daily_log_id uuid references public.daily_logs(id) on delete set null,
 result_title text not null, test_date date not null,
 marks numeric(6,1), total_marks numeric(6,1), rank int, total_mistakes int,
 concept_mistakes text, silly_mistakes text, confusion_mistakes text, analysis_notes text,
 score_pct numeric generated always as (case when marks is not null and total_marks > 0 then round(marks / total_marks * 100, 1) end) stored,
 airtable_id text, created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 unique (user_id, airtable_id)
);
-- Airtable had no such validation; NOT VALID = applies to new rows only, old data still migrates
alter table public.test_results add constraint marks_le_total check (marks is null or total_marks is null or marks <= total_marks) not valid;
alter table public.test_results add constraint rank_positive check (rank is null or rank > 0) not valid;
create table public.mistake_bank ( -- Weak Topics & Mistake Bank
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null default auth.uid() references auth.users(id),
 weekly_test_id uuid references public.weekly_tests(id) on delete set null,
 topic text not null, date_logged date default current_date,
 subject text, sthana text, chapter text, mistake_type mistake_t, question_numbers text,
 repeat_count int not null default 1 check (repeat_count >= 0),
 status text not null default 'Active' check (status in ('Active','Resolved')),
 corrective_action text, reason_for_mistake text,
 revision_status text check (revision_status in ('Needs Revision','In Revision','Revised')),
 last_revised_at timestamptz,
 repeat_indicator text generated always as (case when repeat_count >= 2 then 'RepeatMistake' else 'SingleOccurrence' end) stored,
 airtable_id text, created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 unique (user_id, airtable_id)
);
create table public.evening_reviews (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null default auth.uid() references auth.users(id),
 daily_log_id uuid references public.daily_logs(id) on delete restrict,
 review_date date not null, title text not null,
 actual_study_hours numeric(4,1) check (actual_study_hours >= 0),
 pending_reasons text, carry_forward_tasks text,
 revision_completion ynp_t, dpp_completion ynp_t, daily_remarks text,
 completion_status text check (completion_status in ('In Progress','Completed')),
 airtable_id text, created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 unique (user_id, review_date), unique (user_id, airtable_id)
);
create table public.target_completions ( -- EVENING result: append-only, immutable
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null default auth.uid() references auth.users(id),
 study_target_id uuid not null references public.study_targets(id) on delete restrict,
 evening_review_id uuid references public.evening_reviews(id) on delete restrict,
 review_date date not null, entry_label text not null,
 completion_status completion_t not null, pending_reason text,
 carry_forward boolean not null default false,
 recorded_at timestamptz not null default now(),
 airtable_id text, created_at timestamptz not null default now(),
 unique (user_id, airtable_id)
);
create table public.daily_routine (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
 zone zone_t not null, enabled boolean not null default false,
 targets jsonb not null default '[]',
 days smallint[] check (days <@ array[0,1,2,3,4,5,6]::smallint[]), -- 0=Sun..6=Sat; null/empty = every day
 skip_date date, last_applied date, available_hours numeric(4,1),
 updated_at timestamptz not null default now(), unique (user_id, zone)
);
create table public.app_options (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
 list_key text not null check (list_key in ('subject','category','sthana','chapter')),
 added text[] not null default '{}', removed text[] not null default '{}',
 updated_at timestamptz not null default now(), unique (user_id, list_key)
);
create table public.user_settings ( -- replaces browser localStorage (cross-device)
 user_id uuid primary key references auth.users(id) on delete cascade,
 settings jsonb not null default '{}', notes jsonb not null default '[]',
 updated_at timestamptz not null default now()
);
create table public.audit_log (
 id bigint generated always as identity primary key, at timestamptz not null default now(),
 user_id uuid, table_name text not null, row_id uuid, action text not null,
 old_row jsonb, new_row jsonb, actor uuid
);
-- Syllabus reference: EMPTY on purpose. Fill only from verified (NCISM) sources.
create table public.syllabus_subjects (
 id uuid primary key default gen_random_uuid(), name text not null unique, sort int,
 verified boolean not null default false, source_url text, verified_at date,
 check (not verified or source_url is not null));
create table public.syllabus_sthanas (
 id uuid primary key default gen_random_uuid(), subject_id uuid not null references public.syllabus_subjects(id),
 name text not null, abbr text, sort int, verified boolean not null default false, source_url text, verified_at date,
 unique (subject_id, name), check (not verified or source_url is not null));
create table public.syllabus_chapters (
 id uuid primary key default gen_random_uuid(), sthana_id uuid not null references public.syllabus_sthanas(id),
 number int not null, name text not null, verified boolean not null default false, source_url text, verified_at date,
 unique (sthana_id, number), check (not verified or source_url is not null));
-- indexes (FKs + hot queries)
create index on public.daily_logs (user_id, log_date desc);
create index on public.study_targets (user_id, target_date);
create index on public.study_targets (daily_log_id);
create index on public.study_targets (user_id, zone, target_date);
create index on public.target_completions (study_target_id, recorded_at desc);
create index on public.target_completions (user_id, review_date);
create index on public.target_completions (evening_review_id);
create index on public.weekly_tests (user_id, test_date) where status = 'Upcoming';
create index on public.test_results (user_id, test_date);
create index on public.test_results (weekly_test_id);
create index on public.test_results (daily_log_id);
create index on public.mistake_bank (user_id, status);
create index on public.mistake_bank (user_id, subject);
create index on public.mistake_bank (weekly_test_id);
create index on public.evening_reviews (daily_log_id);
create index on public.audit_log (user_id, at desc);
create index on public.syllabus_sthanas (subject_id);
create index on public.syllabus_chapters (sthana_id);
