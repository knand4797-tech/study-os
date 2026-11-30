begin;
insert into auth.users(id, aud, role, email) values ('11111111-1111-1111-1111-111111111111','authenticated','authenticated','t@example.com');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}', true);
do $$
declare tid uuid; rid uuid; wid uuid;
begin
 insert into weekly_tests(test_name,test_date,test_type,subject) values ('t','2026-12-02','Major','Full DG') returning id into wid;
 insert into study_targets(target_date,zone,subject) values ('2026-12-01','Zone 2 – Test Syllabus','Full DG') returning id into tid;
 assert (select count(*) from daily_logs where log_date='2026-12-01') = 1, 'daily log auto-created';
 assert (select morning_planning_status from daily_logs where log_date='2026-12-01') = 'Saved', 'status Saved';
 assert (select title from study_targets where id=tid) = '2026-12-01 | Zone 2 | Full DG', 'title format';
 begin update study_targets set subject='X' where id=tid; raise exception 'FAIL: plan update allowed';
 exception when insufficient_privilege then null; end;
 begin delete from study_targets where id=tid; raise exception 'FAIL: delete allowed';
 exception when insufficient_privilege then null; end;
 assert (select count(*) from study_targets where id=tid) = 1, 'target survived delete (RLS/trigger)';
 insert into evening_reviews(review_date,title,actual_study_hours) values ('2026-12-01','r',7.5) returning id into rid;
 assert (select evening_review_status from daily_logs where log_date='2026-12-01') = 'Completed', 'evening status';
 insert into target_completions(study_target_id,review_date,entry_label,completion_status) values (tid,'2026-12-01','x','Done');
 assert (select completion_status from study_targets where id=tid) = 'Done', 'target marked Done';
 begin update target_completions set completion_status='Pending'; raise exception 'FAIL: completion update allowed';
 exception when insufficient_privilege then null; end;
 insert into test_results(weekly_test_id,result_title,test_date,marks,total_marks) values (wid,'r','2026-12-02',60,100);
 assert (select status from weekly_tests where id=wid) = 'Completed', 'weekly test completed';
 assert (select score_pct from test_results limit 1) = 60.0, 'score pct';
 raise notice 'ALL SMOKE TESTS PASSED';
end $$;
rollback;
