import { useCallback, useEffect, useState } from 'react'
import { supabase } from '../lib/supabase'
import { cached, enqueue, getQueue, onQueueChange, unwrap } from '../lib/offline'
import { YNP, todayStr, addDays, num, zoneOf } from '../lib/constants'
export default function Evening() {
 const [date, setDate] = useState(todayStr())
 const [targets, setTargets] = useState([])
 const [review, setReview] = useState(null)
 const [rows, setRows] = useState({})
 const [f, setF] = useState({ hours: '', rev: '', dpp: '', pending: '', carry: '', remarks: '' })
 const [msg, setMsg] = useState('')
 const [submitted, setSubmitted] = useState(false)
 const load = useCallback(async () => {
  const t = await cached('evening-t:' + date, async () =>
   unwrap(await supabase.from('study_targets').select('id,title,zone,completion_status')
    .eq('target_date', date).eq('is_void', false)
    .order('target_order', { ascending: true, nullsFirst: false }).order('created_at')))
  const r = await cached('evening-r:' + date, async () =>
   unwrap(await supabase.from('evening_reviews').select('id,completion_status').eq('review_date', date).maybeSingle()))
  setTargets(t.data || []); setReview(r.data)
  setRows(Object.fromEntries((t.data || []).map((x) => [x.id, { status: x.completion_status, reason: '', carry: false }])))
 }, [date])
 useEffect(() => { setSubmitted(false); load(); return onQueueChange((n) => { if (n === 0) load() }) }, [load])
 const locked = review && review.completion_status !== 'In Progress'
 const setRow = (id, p) => setRows((s) => ({ ...s, [id]: { ...s[id], ...p } }))
 const save = async () => {
  setMsg('')
  const hours = num(f.hours)
  if (hours === null) { setMsg('Actual Study Hours (cid:0)(cid:0)(cid:0)(cid:0)(cid:0)(cid:0) (cid:0)(cid:0)(cid:0)'); return }
  const rid = crypto.randomUUID()
  // 1) review first, 2) then one immutable completion row per target (links to the review)
  await enqueue({ type: 'insert', table: 'evening_reviews', row: {
   id: rid, review_date: date, title: `Evening Review | ${date}`, actual_study_hours: hours,
   revision_completion: f.rev || null, dpp_completion: f.dpp || null,
   pending_reasons: f.pending.trim() || null, carry_forward_tasks: f.carry.trim() || null,
   daily_remarks: f.remarks.trim() || null, completion_status: 'Completed' } })
  for (const t of targets) {
   const r = rows[t.id]
   await enqueue({ type: 'insert', table: 'target_completions', row: {
    id: crypto.randomUUID(), study_target_id: t.id, evening_review_id: rid, review_date: date,
    entry_label: t.title, completion_status: r.status, pending_reason: r.reason.trim() || null,
    carry_forward: r.status === 'Pending' && r.carry } })
  }
  setSubmitted(true)
  setMsg(navigator.onLine ? 'Evening Review (cid:0)(cid:0)(cid:0)(cid:0)(cid:0) (cid:0)(cid:0)(cid:0)(cid:0)' : 'Offline (cid:0)(cid:0)(cid:0)(cid:0)(cid:0) (cid:0)(cid:0)(cid:0) – network (cid:0)(cid:0)(cid:0) (cid:0)(cid:0) sync (cid:0)(cid:0)(cid:0)(cid:0)(cid:0)')
 }
 const carryForward = async () => {
  if ((await getQueue()).length) { setMsg('(cid:0)(cid:0)(cid:0)(cid:0) sync (cid:0)(cid:0)(cid:0)(cid:0) (cid:0)(cid:0)(cid:0)(cid:0) (cid:0)(cid:0)(cid:0), (cid:0)(cid:0)(cid:0) carry forward (cid:0)(cid:0)(cid:0)(cid:0)(cid:0)'); return }
  const { data, error } = await supabase.rpc('carry_forward_to', { p_from: date, p_to: addDays(date, 1) })
  setMsg(error ? error.message : `${data} target(s) (cid:0)(cid:0)(cid:0)(cid:0) (cid:0)(cid:0)(cid:0) carry forward (cid:0)(cid:0)(cid:0)(cid:0)`)
 }
 return (
  <section>
   <h1>Evening Review</h1>
   <div className="card"><label>(cid:0)(cid:0)(cid:0)(cid:0)(cid:0)(cid:0)<input type="date" value={date} onChange={(e) => setDate(e.target.value)} /></label></div>
   {locked && <p className="card msg">(cid:0)(cid:0) (cid:0)(cid:0)(cid:0)(cid:0)(cid:0)(cid:0) (cid:0)(cid:0) Evening Review (cid:0)(cid:0)(cid:0)(cid:0) (cid:0)(cid:0) (cid:0)(cid:0)(cid:0)(cid:0) (cid:0)(cid:0) (cid:0)(cid:0) lock (cid:0)(cid:0)(cid:0) ((cid:0)(cid:0) (cid:0)(cid:0)(cid:0)(cid:0)(cid:0)(cid:0) (cid:0)(cid:0) (cid:0)(cid:0) (cid:0)(cid:0) review)</p>}
   {!locked && (
    <>
     {targets.length === 0 && <p className="muted">(cid:0)(cid:0) (cid:0)(cid:0)(cid:0)(cid:0)(cid:0)(cid:0) (cid:0)(cid:0) (cid:0)(cid:0)(cid:0) (cid:0)(cid:0)(cid:0) target (cid:0)(cid:0)(cid:0)(cid:0) (cid:0)(cid:0)(cid:0)</p>}
     {targets.map((t) => {
      const z = zoneOf(t.zone); const r = rows[t.id] || { status: 'Pending', reason: '', carry: false }
      return (
       <div key={t.id} className="card target" style={{ background: z.bg, color: z.fg, borderLeft: `6px solid ${z.accent}` }}>
        <b>{t.title}</b>
        <div className="row">
         <button className={r.status === 'Done' ? 'done on' : 'done'} onClick={() => setRow(t.id, { status: 'Done', carry: false })}>Done</button>
         <button className={r.status === 'Pending' ? 'pend on' : 'pend'} onClick={() => setRow(t.id, { status: 'Pending' })}>Pending</button>
        </div>
        {r.status === 'Pending' && (
         <>
          <label>Pending reason<input value={r.reason} onChange={(e) => setRow(t.id, { reason: e.target.value })} /></label>
          <label className="check"><input type="checkbox" checked={r.carry} onChange={(e) => setRow(t.id, { carry: e.target.checked })} /> (cid:0)(cid:0) carry forward</label>
         </>
        )}
       </div>
      )
     })}
     <div className="card">
      <label>Actual Study Hours *<input inputMode="decimal" value={f.hours} onChange={(e) => setF({ ...f, hours: e.target.value })} /></label>
      <div className="row">
       <label>Revision<select value={f.rev} onChange={(e) => setF({ ...f, rev: e.target.value })}><option value="">–</option>{YNP.map((y) => <option key={y}>{y}</option>)}</select></label>
       <label>DPP<select value={f.dpp} onChange={(e) => setF({ ...f, dpp: e.target.value })}><option value="">–</option>{YNP.map((y) => <option key={y}>{y}</option>)}</select></label>
      </div>
      <label>Pending reasons<textarea value={f.pending} onChange={(e) => setF({ ...f, pending: e.target.value })} /></label>
      <label>Carry-forward tasks<textarea value={f.carry} onChange={(e) => setF({ ...f, carry: e.target.value })} /></label>
      <label>Daily remarks<textarea value={f.remarks} onChange={(e) => setF({ ...f, remarks: e.target.value })} /></label>
     </div>
     <button className="primary big" disabled={submitted} onClick={save}>Save Evening Review</button>
    </>
   )}
   {(locked || submitted) && <button onClick={carryForward}>Pending carry-forward targets (cid:0)(cid:0) (cid:0)(cid:0)(cid:0) (cid:0)(cid:0)(cid:0)(cid:0)(cid:0)(cid:0)</button>}
   {msg && <p className="msg">{msg}</p>}
  </section>
 )
}
