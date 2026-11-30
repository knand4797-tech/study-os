-- helpers
create or replace function public.touch_updated_at() returns trigger language plpgsql as $$
begin new.updated_at := now(); return new; end $$;
create or replace function public.zone_num(p_zone zone_t) returns int language sql stable as
$$ select substring(p_zone::text from 6 for 1)::int $$;
create or replace function public.zone_from_text(p text) returns zone_t language sql stable as $$
 select case substring(p from '^\s*Zone\s*([123])') when '1' then 'Zone 1 – Old Syllabus'::zone_t
  when '2' then 'Zone 2 – Test Syllabus'::zone_t when '3' then 'Zone 3 – Live Classes'::zone_t end $$;
-- same format as Airtable app: 2026-11-30 | Zone 3 | (cid:0)(cid:0)(cid:0) - (cid:0)(cid:0). - 6
create or replace function public.make_target_title(p_date date, p_zone zone_t, p_subject text, p_sthana text, p_chapter text)
returns text language sql stable as $$
 select p_date::text || ' | Zone ' || public.zone_num(p_zone) || ' | ' ||
  coalesce(nullif(concat_ws(' - ', nullif(btrim(p_subject),''), nullif(btrim(p_sthana),''), nullif(btrim(p_chapter),'')), ''), 'Target') $$;
create or replace function public.ensure_daily_log_for(p_user uuid, p_date date, p_patch jsonb default '{}'::jsonb)
returns uuid language plpgsql as $$
declare v uuid;
begin
 insert into public.daily_logs(user_id, log_date) values (p_user, p_date)
 on conflict (user_id, log_date) do update set updated_at = now() returning id into v;
 if p_patch <> '{}'::jsonb then
  update public.daily_logs set
   available_study_hours = case when p_patch ? 'available_study_hours' then (p_patch->>'available_study_hours')::numeric else available_study_hours end,
   last_night_sleep_hours = case when p_patch ? 'last_night_sleep_hours' then (p_patch->>'last_night_sleep_hours')::numeric else last_night_sleep_hours end,
   morning_saved = case when p_patch ? 'morning_saved' then (p_patch->>'morning_saved')::boolean else morning_saved end
  where id = v;
 end if;
 return v;
end $$;
create or replace function public.ensure_daily_log(p_date date, p_patch jsonb default '{}'::jsonb)
returns uuid language sql as $$ select public.ensure_daily_log_for(auth.uid(), p_date, p_patch) $$;
-- a user can never point a FK at another user's row
create or replace function public.assert_same_owner() returns trigger language plpgsql as $$
declare v_id uuid; v_owner uuid;
begin
 v_id := nullif(to_jsonb(new)->>tg_argv[1], '')::uuid;
 if v_id is null then return new; end if;
 execute format('select user_id from public.%I where id = $1', tg_argv[0]) into v_owner using v_id;
 if v_owner is distinct from new.user_id then
  raise exception 'column % references a row that is not yours', tg_argv[1] using errcode = '42501';
 end if;
 return new;
end $$;
create trigger a_owner_log before insert or update on public.study_targets for each row execute function public.assert_same_owner('daily_logs','daily_log_id');
create trigger a_owner_carry before insert or update on public.study_targets for each row execute function public.assert_same_owner('study_targets','carried_from_target_id');
create trigger a_owner_wt before insert or update on public.test_results for each row execute function public.assert_same_owner('weekly_tests','weekly_test_id');
create trigger a_owner_log before insert or update on public.test_results for each row execute function public.assert_same_owner('daily_logs','daily_log_id');
create trigger a_owner_wt before insert or update on public.mistake_bank for each row execute function public.assert_same_owner('weekly_tests','weekly_test_id');
create trigger a_owner_log before insert or update on public.evening_reviews for each row execute function public.assert_same_owner('daily_logs','daily_log_id');
create trigger a_owner_target before insert on public.target_completions for each row execute function public.assert_same_owner('study_targets','study_target_id');
create trigger a_owner_review before insert on public.target_completions for each row execute function public.assert_same_owner('evening_reviews','evening_review_id');
-- updated_at
create trigger z_touch before update on public.daily_logs for each row execute function public.touch_updated_at();
create trigger z_touch before update on public.study_targets for each row execute function public.touch_updated_at();
create trigger z_touch before update on public.weekly_tests for each row execute function public.touch_updated_at();
create trigger z_touch before update on public.test_results for each row execute function public.touch_updated_at();
create trigger z_touch before update on public.mistake_bank for each row execute function public.touch_updated_at();
create trigger z_touch before update on public.evening_reviews for each row execute function public.touch_updated_at();
create trigger z_touch before update on public.daily_routine for each row execute function public.touch_updated_at();
create trigger z_touch before update on public.app_options for each row execute function public.touch_updated_at();
create trigger z_touch before update on public.user_settings for each row execute function public.touch_updated_at();
-- ===== IMMUTABILITY: morning targets =====
create or replace function public.study_targets_guard() returns trigger language plpgsql as $$
begin
 if tg_op = 'DELETE' then
  raise exception 'Morning targets are immutable: delete is not allowed (void the target instead)' using errcode = '42501';
 end if;
 if (old.user_id, old.target_date, old.title, old.zone, old.live_class_slot, old.category, old.subject, old.sthana,
   old.chapter, old.revision, old.dpp, old.extra_activity, old.manual_note, old.target_type,
   old.carried_from_target_id, old.airtable_id, old.created_at)
   is distinct from
   (new.user_id, new.target_date, new.title, new.zone, new.live_class_slot, new.category, new.subject, new.sthana,
   new.chapter, new.revision, new.dpp, new.extra_activity, new.manual_note, new.target_type,
   new.carried_from_target_id, new.airtable_id, new.created_at) then
  raise exception 'Morning target plan is immutable: void it and create a new target' using errcode = '42501';
 end if;
 if old.daily_log_id is not null and new.daily_log_id is distinct from old.daily_log_id then
  raise exception 'daily_log_id cannot be changed' using errcode = '42501';
 end if;
 if old.is_void and not new.is_void then raise exception 'A voided target cannot be restored' using errcode = '42501'; end if;
 if new.is_void and not old.is_void then new.voided_at := coalesce(new.voided_at, now()); end if;
 return new;
end $$;
create or replace function public.block_mutation() returns trigger language plpgsql as $$
begin raise exception '% on % is not allowed (append-only table)', tg_op, tg_table_name using errcode = '42501'; end $$;
create trigger b_guard before update or delete on public.study_targets for each row execute function public.study_targets_guard();
create trigger b_no_trunc before truncate on public.study_targets for each statement execute function public.block_mutation();
create trigger b_append before update or delete on public.target_completions for each row execute function public.block_mutation();
create trigger b_no_trunc before truncate on public.target_completions for each statement execute function public.block_mutation();
-- ===== Morning save: auto-link Daily Log (Airtable automation 2) =====
create or replace function public.study_targets_before_insert() returns trigger language plpgsql as $$
declare v_date date;
begin
 if new.title is null or btrim(new.title) = '' then
  new.title := public.make_target_title(new.target_date, new.zone, new.subject, new.sthana, new.chapter);
 end if;
 if new.daily_log_id is null then
  new.daily_log_id := public.ensure_daily_log_for(new.user_id, new.target_date);
 else
  select log_date into v_date from public.daily_logs where id = new.daily_log_id;
  if v_date is distinct from new.target_date then raise exception 'target_date must equal the Daily Log date'; end if;
 end if;
 return new;
end $$;
create trigger b_before_insert before insert on public.study_targets for each row execute function public.study_targets_before_insert();
create or replace function public.study_targets_after_insert() returns trigger language plpgsql as $$
begin
 update public.daily_logs set morning_planning_status = 'Saved', morning_saved = true
 where id = new.daily_log_id and (morning_planning_status is distinct from 'Saved' or not morning_saved);
 return null;
end $$;
create trigger c_after_insert after insert on public.study_targets for each row execute function public.study_targets_after_insert();
-- ===== Test result -> link log, mark Weekly Test Completed (automation 1) =====
create or replace function public.test_results_before_insert() returns trigger language plpgsql as $$
begin
 if new.daily_log_id is null then new.daily_log_id := public.ensure_daily_log_for(new.user_id, new.test_date); end if;
 return new;
end $$;
create trigger b_before_insert before insert on public.test_results for each row execute function public.test_results_before_insert();
create or replace function public.test_results_complete_test() returns trigger language plpgsql as $$
begin
 if new.weekly_test_id is not null then
  update public.weekly_tests set status = 'Completed' where id = new.weekly_test_id and status <> 'Completed';
 end if;
 return null;
end $$;
create trigger c_complete_test after insert or update of weekly_test_id on public.test_results
 for each row execute function public.test_results_complete_test();
-- ===== Evening Review (automation 3) + lock once completed =====
create or replace function public.evening_reviews_before() returns trigger language plpgsql as $$
begin
 if tg_op = 'INSERT' then
  if new.daily_log_id is null then new.daily_log_id := public.ensure_daily_log_for(new.user_id, new.review_date); end if;
  return new;
 elsif tg_op = 'UPDATE' then
  if old.completion_status is distinct from 'In Progress' then
   raise exception 'A completed Evening Review is locked' using errcode = '42501'; end if;
  if new.review_date <> old.review_date then raise exception 'review_date cannot change'; end if;
  return new;
 else
  if old.completion_status is distinct from 'In Progress' then
   raise exception 'A completed Evening Review cannot be deleted' using errcode = '42501'; end if;
  return old;
 end if;
end $$;
create trigger b_guard before insert or update or delete on public.evening_reviews for each row execute function public.evening_reviews_before();
create or replace function public.evening_reviews_sync_log() returns trigger language plpgsql as $$
declare v_done boolean := new.completion_status is distinct from 'In Progress';
begin
 update public.daily_logs set
  evening_review_status = case when v_done then 'Completed' else 'Partial' end,
  evening_reviewed = v_done, -- design decision: Airtable never set this
  actual_study_hours = coalesce(new.actual_study_hours, actual_study_hours),
  revision_completed = coalesce(new.revision_completion, revision_completed),
  dpp_completed = coalesce(new.dpp_completion, dpp_completed),
  pending_reason = coalesce(new.pending_reasons, pending_reason),
  carry_forward_tasks = coalesce(new.carry_forward_tasks, carry_forward_tasks),
  daily_remarks = coalesce(new.daily_remarks, daily_remarks)
 where id = new.daily_log_id;
 return null;
end $$;
create trigger c_sync after insert or update on public.evening_reviews for each row execute function public.evening_reviews_sync_log();
-- ===== Evening completion rows (append-only); latest row wins =====
create or replace function public.target_completions_before_insert() returns trigger language plpgsql as $$
declare st public.study_targets;
begin
 select * into st from public.study_targets where id = new.study_target_id;
 if not found then raise exception 'Unknown study target'; end if;
 if st.is_void then raise exception 'Cannot complete a voided target'; end if;
 if new.entry_label is null or btrim(new.entry_label) = '' then new.entry_label := st.title; end if;
 if new.evening_review_id is null then
  select id into new.evening_review_id from public.evening_reviews where user_id = new.user_id and review_date = new.review_date;
 end if;
 if new.completion_status = 'Done' then new.carry_forward := false; end if;
 return new;
end $$;
create trigger b_before_insert before insert on public.target_completions for each row execute function public.target_completions_before_insert();
create or replace function public.target_completions_after_insert() returns trigger language plpgsql as $$
begin
 update public.study_targets set completion_status = new.completion_status, reviewed_at = new.recorded_at
 where id = new.study_target_id;
 return null;
end $$;
create trigger c_after_insert after insert on public.target_completions for each row execute function public.target_completions_after_insert();
-- ===== Carry forward (new; Airtable only stored the flag) =====
create or replace function public.carry_forward_to(p_from date, p_to date default null) returns int
language plpgsql as $$
declare n int; v_to date := coalesce(p_to, p_from + 1);
begin
 insert into public.study_targets (user_id, target_date, title, zone, live_class_slot, category, subject, sthana, chapter,
   revision, dpp, extra_activity, manual_note, target_type, carried_from_target_id, target_order)
 select t.user_id, v_to, public.make_target_title(v_to, t.zone, t.subject, t.sthana, t.chapter), t.zone, t.live_class_slot,
     t.category, t.subject, t.sthana, t.chapter, t.revision, t.dpp, t.extra_activity,
     concat_ws(' | ', t.manual_note, 'Carried from ' || p_from), t.target_type, t.id, t.target_order
 from public.study_targets t
 join (select distinct on (study_target_id) * from public.target_completions
    order by study_target_id, recorded_at desc, id desc) c on c.study_target_id = t.id
 where t.user_id = auth.uid() and t.target_date = p_from and not t.is_void
  and c.completion_status = 'Pending' and c.carry_forward
 on conflict (carried_from_target_id) do nothing;
 get diagnostics n = row_count; return n;
end $$;
-- ===== Daily routine auto-repeat (section 7.3 rules) =====
create or replace function public.apply_daily_routine_for(p_user uuid, p_date date) returns int
language plpgsql security definer set search_path = public as $$
declare r record; t jsonb; z zone_t; v_log uuid; n int := 0;
begin
 for r in select * from public.daily_routine
      where user_id = p_user and enabled
       and last_applied is distinct from p_date and skip_date is distinct from p_date
       and (days is null or cardinality(days) = 0 or extract(dow from p_date)::smallint = any(days))
 loop
  if not exists (select 1 from public.study_targets where user_id = p_user and target_date = p_date and zone = r.zone and not is_void) then
   for t in select * from jsonb_array_elements(r.targets) loop
    z := coalesce(public.zone_from_text(t->>'zone'), r.zone);
    insert into public.study_targets (user_id, target_date, title, zone, live_class_slot, category, subject, sthana, chapter,
      revision, dpp, extra_activity, manual_note, target_type)
    values (p_user, p_date, public.make_target_title(p_date, z, t->>'subject', t->>'sthana', t->>'chapter'), z,
      coalesce(nullif(t->>'liveClassSlot',''), 'N/A'), nullif(t->>'category',''), nullif(t->>'subject',''),
      nullif(t->>'sthana',''), nullif(t->>'chapter',''), coalesce((t->>'revision')::boolean, false),
      coalesce((t->>'dpp')::boolean, false),
      array(select jsonb_array_elements_text(coalesce(t->'extraActivity','[]'::jsonb))),
      nullif(t->>'manualNote',''), nullif(t->>'targetType',''));
    n := n + 1;
   end loop;
   if r.available_hours is not null then
    v_log := public.ensure_daily_log_for(p_user, p_date);
    update public.daily_logs set available_study_hours = r.available_hours where id = v_log and available_study_hours is null;
   end if;
  end if;
  update public.daily_routine set last_applied = p_date where id = r.id;
 end loop;
 return n;
end $$;
create or replace function public.apply_daily_routine(p_date date default current_date) returns int
language sql as $$ select public.apply_daily_routine_for(auth.uid(), p_date) $$;
-- NOTE: apply_daily_routine is made SECURITY DEFINER in 003 and only ever acts on auth.uid().
create or replace function public.apply_daily_routine_all(p_date date default (now() at time zone 'Asia/Kolkata')::date)
returns int language plpgsql security definer set search_path = public as $$
declare u uuid; total int := 0;
begin
 for u in select distinct user_id from public.daily_routine where enabled loop
  total := total + public.apply_daily_routine_for(u, p_date);
 end loop;
 return total;
end $$;
-- Optional free scheduler (enable pg_cron in Dashboard > Database > Extensions), 00:05 IST daily:
-- select cron.schedule('apply-daily-routine', '35 18 * * *', $$select public.apply_daily_routine_all()$$);
-- The app also calls apply_daily_routine() when it opens, so cron is only a bonus.
-- ===== Mentor alerts (rules from PDF section 11) =====
create or replace function public.mentor_alerts(p_date date default current_date)
returns table(alert_code text, severity text, message text, detail jsonb)
language plpgsql stable as $$
declare u uuid := auth.uid(); d0 date := p_date - 6;
 n_t int; n_rev int; n_dpp int; bad_rev int; bad_dpp int; avail numeric; n_today int; tst record; subj record;
begin
 select count(*), count(*) filter (where revision), count(*) filter (where dpp) into n_t, n_rev, n_dpp
  from public.study_targets where user_id = u and not is_void and target_date between d0 and p_date;
 select count(*) filter (where revision_completed in ('No','Partial')), count(*) filter (where dpp_completed in ('No','Partial'))
  into bad_rev, bad_dpp from public.daily_logs where user_id = u and log_date between d0 and p_date;
 if (n_t >= 3 and n_rev = 0) or bad_rev >= 2 then
  return query select 'revision_ignored'::text, 'high'::text, 'Revision is being ignored in the last 7 days'::text,
   jsonb_build_object('targets', n_t, 'revision_targets', n_rev, 'days_not_completed', bad_rev);
 end if;
 if (n_t >= 3 and n_dpp = 0) or bad_dpp >= 2 then
  return query select 'dpp_ignored'::text, 'high'::text, 'DPP is being ignored in the last 7 days'::text,
   jsonb_build_object('targets', n_t, 'dpp_targets', n_dpp, 'days_not_completed', bad_dpp);
 end if;
 select available_study_hours into avail from public.daily_logs where user_id = u and log_date = p_date;
 select count(*) into n_today from public.study_targets where user_id = u and not is_void and target_date = p_date;
 if avail is not null and n_today > ceil(avail * 1.3) then
  return query select 'overload'::text, 'medium'::text, 'Today has more targets than the available hours can handle'::text,
   jsonb_build_object('targets', n_today, 'limit', ceil(avail * 1.3), 'available_hours', avail);
 end if;
 return query select 'repeat_mistake'::text, 'medium'::text, (m.mistake_type::text || ': ' || m.topic)::text,
   jsonb_build_object('mistake_id', m.id, 'repeat_count', m.repeat_count)
  from public.mistake_bank m
  where m.user_id = u and m.status = 'Active' and m.repeat_count >= 2 and m.mistake_type in ('Silly','Concept');
 select subject, sum(greatest(repeat_count, 1)) as score into subj from public.mistake_bank
  where user_id = u and subject is not null group by subject order by 2 desc limit 1;
 if found then
  return query select 'weak_subject'::text, 'low'::text, ('Weakest subject: ' || subj.subject)::text, jsonb_build_object('score', subj.score);
 end if;
 select * into tst from public.weekly_tests where user_id = u and test_date >= p_date and status <> 'Completed'
  order by test_date, created_at limit 1;
 if found and not exists (
   select 1 from public.study_targets t
   where t.user_id = u and not t.is_void and t.target_date between d0 and p_date
    and (t.zone = 'Zone 2 – Test Syllabus'
       or (coalesce(tst.subject,'') <> '' and position(lower(tst.subject) in lower(coalesce(t.subject,''))) > 0
         and (coalesce(tst.sthana,'') = '' or position(lower(tst.sthana) in lower(coalesce(t.sthana,''))) > 0)))) then
  return query select 'test_gap'::text, 'high'::text, 'No preparation for the next upcoming test in the last 7 days'::text,
   jsonb_build_object('weekly_test_id', tst.id, 'test_date', tst.test_date, 'subject', tst.subject);
 end if;
 if not exists (select 1 from public.study_targets where user_id = u) and not exists (select 1 from public.weekly_tests where user_id = u) then
  return query select 'empty'::text, 'low'::text, 'Set your first morning target and weekly test'::text, '{}'::jsonb;
 end if;
end $$;
-- ===== Backup / export (JSON of everything the user owns) =====
create or replace function public.export_my_data() returns jsonb language sql stable as $$
 select jsonb_build_object('exported_at', now(), 'version', 1,
  'daily_logs', coalesce((select jsonb_agg(to_jsonb(x)) from public.daily_logs x), '[]'),
  'study_targets', coalesce((select jsonb_agg(to_jsonb(x)) from public.study_targets x), '[]'),
  'target_completions',coalesce((select jsonb_agg(to_jsonb(x)) from public.target_completions x), '[]'),
  'evening_reviews', coalesce((select jsonb_agg(to_jsonb(x)) from public.evening_reviews x), '[]'),
  'weekly_tests', coalesce((select jsonb_agg(to_jsonb(x)) from public.weekly_tests x), '[]'),
  'test_results', coalesce((select jsonb_agg(to_jsonb(x)) from public.test_results x), '[]'),
  'mistake_bank', coalesce((select jsonb_agg(to_jsonb(x)) from public.mistake_bank x), '[]'),
  'daily_routine', coalesce((select jsonb_agg(to_jsonb(x)) from public.daily_routine x), '[]'),
  'app_options', coalesce((select jsonb_agg(to_jsonb(x)) from public.app_options x), '[]'),
  'user_settings', coalesce((select jsonb_agg(to_jsonb(x)) from public.user_settings x), '[]')) $$;
-- ===== Audit log (updates/deletes only, keeps free-tier storage small) =====
create or replace function public.audit_row() returns trigger language plpgsql security definer set search_path = public as $$
declare r jsonb := case when tg_op = 'DELETE' then to_jsonb(old) else to_jsonb(new) end;
begin
 insert into public.audit_log(user_id, table_name, row_id, action, old_row, new_row, actor)
 values (nullif(r->>'user_id','')::uuid, tg_table_name, nullif(coalesce(r->>'id', r->>'user_id'),'')::uuid, tg_op,
     to_jsonb(old), case when tg_op = 'UPDATE' then to_jsonb(new) end, auth.uid());
 return null;
end $$;
do $$ declare t text; begin
 foreach t in array array['daily_logs','study_targets','weekly_tests','test_results','mistake_bank','evening_reviews','daily_routine','app_options','user_settings'] loop
  execute format('create trigger zz_audit after update or delete on public.%I for each row execute function public.audit_row()', t);
 end loop; end $$;
-- ===== New user bootstrap =====
create or replace function public.handle_new_user() returns trigger language plpgsql security definer set search_path = public as $$
begin
 insert into public.user_settings(user_id) values (new.id) on conflict do nothing;
 insert into public.daily_routine(user_id, zone) select new.id, z from unnest(enum_range(null::zone_t)) z on conflict do nothing;
 insert into public.app_options(user_id, list_key) select new.id, k from unnest(array['subject','category','sthana','chapter']) k on conflict do nothing;
 return new;
end $$;
create trigger on_auth_user_created after insert on auth.users for each row execute function public.handle_new_user();
