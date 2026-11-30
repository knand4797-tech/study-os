import { useCallback, useEffect, useState } from 'react'
import { supabase } from '../lib/supabase'
import { cached, enqueue, onQueueChange, unwrap } from '../lib/offline'
import { todayStr, zoneOf } from '../lib/constants'
export default function Home() {
 const date = todayStr()
 const [targets, setTargets] = useState([])
 const [log, setLog] = useState(null)
 const [alerts, setAlerts] = useState([])
 const [tests, setTests] = useState([])
 const [stale, setStale] = useState(false)
 const [local, setLocal] = useState({}) // optimistic Done/Pending shown before sync
 const load = useCallback(async () => {
  const t = await cached('home-targets:' + date, async () =>
   unwrap(await supabase.from('study_targets')
    .select('id,title,zone,revision,dpp,completion_status')
    .eq('target_date', date).eq('is_void', false)
    .order('target_order', { ascending: true, nullsFirst: false }).order('created_at')))
  const l = await cached('home-log:' + date, async () =>
   unwrap(await supabase.from('daily_logs').select('available_study_hours,actual_study_hours,morning_saved').eq('log_date', date).maybeSingle()))
  const a = await cached('home-alerts', async () => unwrap(await supabase.rpc('mentor_alerts', { p_date: date })))
  const w = await cached('home-tests', async () =>
   unwrap(await supabase.from('v_weekly_tests').select('id,test_name,test_date,test_type,days_until_test')
    .eq('status', 'Upcoming').gte('test_date', date).order('test_date').limit(3)))
  setTargets(t.data || []); setLog(l.data); setAlerts(a.data || []); setTests(w.data || [])
  setStale(t.stale || a.stale)
  setLocal({})
 }, [date])
 useEffect(() => { load(); return onQueueChange((n) => { if (n === 0) load() }) }, [load])
 // Evening result is a NEW immutable row; the morning target itself is never edited
 const mark = async (t, status) => {
  setLocal((s) => ({ ...s, [t.id]: status }))
  await enqueue({ type: 'insert', table: 'target_completions', row: {
   id: crypto.randomUUID(), study_target_id: t.id, review_date: date,
   entry_label: t.title, completion_status: status, carry_forward: false } })
 }
 const status = (t) => local[t.id] ?? t.completion_status
 const done = targets.filter((t) => status(t) === 'Done').length
 return (
  <section>
   <h1>(cid:0)(cid:0) – {date}</h1>
   {stale && <p className="muted">Offline: (cid:0)(cid:0)(cid:0)(cid:0)(cid:0)(cid:0) (cid:0)(cid:0)(cid:0)(cid:0)(cid:0) (cid:0)(cid:0)(cid:0) data (cid:0)(cid:0)(cid:0)(cid:0)(cid:0)(cid:0) (cid:0)(cid:0) (cid:0)(cid:0)(cid:0) (cid:0)(cid:0)(cid:0)</p>}
   <div className="card">
    <b>{done}/{targets.length}</b> targets Done
    <div className="bar"><div style={{ width: targets.length ? `${(done / targets.length) * 100}%` : 0 }} /></div>
    <p className="muted">
     Available hours: {log?.available_study_hours ?? '–'} · Actual: {log?.actual_study_hours ?? '–'} ·
     Morning: {log?.morning_saved ? 'Saved' : 'Not saved'}
    </p>
   </div>
   {alerts.length > 0 && (
    <div className="card">
     <h2>Mentor alerts</h2>
     {alerts.map((a, i) => <p key={i} className={'alert ' + a.severity}><b>{a.severity}</b> · {a.message}</p>)}
    </div>
   )}
   {tests.length > 0 && (
    <div className="card">
     <h2>(cid:0)(cid:0)(cid:0)(cid:0) tests</h2>
     {tests.map((t) => <p key={t.id}>{t.test_date} · {t.test_type} · {t.test_name} <span className="muted">({t.days_until_test} (cid:0)(cid:0)(cid:0))</span></p>)}
    </div>
   )}
   <h2>Targets</h2>
   {targets.length === 0 && <p className="muted">(cid:0)(cid:0) (cid:0)(cid:0)(cid:0) target (cid:0)(cid:0)(cid:0)(cid:0)(cid:0) Morning (cid:0)(cid:0) (cid:0)(cid:0)(cid:0)(cid:0)(cid:0)(cid:0)(cid:0)</p>}
   {targets.map((t) => {
    const z = zoneOf(t.zone); const s = status(t)
    return (
     <div key={t.id} className="card target" style={{ background: z.bg, color: z.fg, borderLeft: `6px solid ${z.accent}` }}>
      <div><b>{t.title}</b>{t.revision && ' · Revision'}{t.dpp && ' · DPP'}</div>
      <div className="row">
       <button className={s === 'Done' ? 'done on' : 'done'} onClick={() => mark(t, 'Done')}>Done</button>
       <button className={s === 'Pending' ? 'pend on' : 'pend'} onClick={() => mark(t, 'Pending')}>Pending</button>
      </div>
     </div>
    )
   })}
  </section>
 )
}
