-- RLS on everything
do $$ declare t text; begin
 foreach t in array array['daily_logs','study_targets','weekly_tests','test_results','mistake_bank','evening_reviews',
  'target_completions','daily_routine','app_options','user_settings','audit_log','syllabus_subjects','syllabus_sthanas','syllabus_chapters'] loop
  execute format('alter table public.%I enable row level security', t);
 end loop;
 -- full CRUD on own rows
 foreach t in array array['daily_logs','weekly_tests','test_results','mistake_bank','evening_reviews','daily_routine','app_options','user_settings'] loop
  execute format('create policy own_all on public.%I for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()))', t);
 end loop;
end $$;
-- study_targets: no DELETE policy at all. target_completions: insert + select only.
create policy own_select on public.study_targets for select to authenticated using (user_id = (select auth.uid()));
create policy own_insert on public.study_targets for insert to authenticated with check (user_id = (select auth.uid()));
create policy own_update on public.study_targets for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy own_select on public.target_completions for select to authenticated using (user_id = (select auth.uid()));
create policy own_insert on public.target_completions for insert to authenticated with check (user_id = (select auth.uid()));
create policy own_select on public.audit_log for select to authenticated using (user_id = (select auth.uid()));
create policy read_verified on public.syllabus_subjects for select to authenticated using (verified);
create policy read_verified on public.syllabus_sthanas for select to authenticated using (verified);
create policy read_verified on public.syllabus_chapters for select to authenticated using (verified);
-- grants: anon gets nothing; authenticated gets only what the design allows
alter default privileges in schema public revoke all on tables from anon;
revoke all on all tables in schema public from anon;
revoke truncate, references, trigger on all tables in schema public from authenticated;
revoke delete on public.study_targets, public.target_completions from authenticated;
revoke update on public.target_completions from authenticated;
revoke insert, update, delete on public.audit_log, public.syllabus_subjects, public.syllabus_sthanas, public.syllabus_chapters from authenticated;
revoke execute on all functions in schema public from public, anon;
grant execute on all functions in schema public to authenticated;
revoke execute on function public.apply_daily_routine_for(uuid, date), public.apply_daily_routine_all(date) from authenticated;
-- apply_daily_routine() (own user only) needs the definer fn, so let it run as definer:
alter function public.apply_daily_routine(date) security definer;
alter function public.apply_daily_routine(date) set search_path = public;
-- views (RLS applies because security_invoker)
create view public.v_target_latest_completion with (security_invoker = true) as
 select distinct on (study_target_id) * from public.target_completions order by study_target_id, recorded_at desc, id desc;
create view public.v_daily_log_summary with (security_invoker = true) as
 select dl.*, coalesce(t.planned, 0) as planned_targets_count, coalesce(t.done, 0) as targets_done
 from public.daily_logs dl
 left join lateral (select count(*) filter (where not is_void) planned,
              count(*) filter (where not is_void and completion_status = 'Done') done
           from public.study_targets where daily_log_id = dl.id) t on true;
create view public.v_weekly_tests with (security_invoker = true) as
 select wt.*, (wt.test_date - current_date) as days_until_test from public.weekly_tests wt;
create view public.v_stats_overview with (security_invoker = true) as
 select (select count(*) from public.daily_logs) as days_logged,
     (select coalesce(sum(available_study_hours), 0) from public.daily_logs) as total_planned_hours,
     (select coalesce(sum(actual_study_hours), 0) from public.daily_logs) as total_actual_hours,
     (select count(*) from public.study_targets where not is_void) as targets_planned,
     (select count(*) from public.study_targets where not is_void and completion_status = 'Done') as targets_done,
     (select count(*) from public.study_targets where not is_void and completion_status = 'Pending') as targets_pending,
     (select round(avg(marks), 1) from public.test_results) as avg_marks,
     (select round(avg(score_pct), 1) from public.test_results) as avg_score_pct,
     (select min(rank) from public.test_results where rank > 0) as best_rank,
     (select count(*) from public.mistake_bank) as logged_weak_topics;
grant select on public.v_target_latest_completion, public.v_daily_log_summary, public.v_weekly_tests, public.v_stats_overview to authenticated;
