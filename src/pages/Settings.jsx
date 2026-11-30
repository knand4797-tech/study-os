import { useEffect, useState } from 'react'
import { supabase } from '../lib/supabase'
import { clearDead, flush, getDead, getQueue } from '../lib/offline'
import { todayStr } from '../lib/constants'
export default function Settings() {
 const [info, setInfo] = useState({ queued: 0, dead: [] })
 const refresh = async () => setInfo({ queued: (await getQueue()).length, dead: await getDead() })
 useEffect(() => { refresh() }, [])
 const exportData = async () => { // full JSON backup of everything this user owns (RLS-scoped)
  const { data, error } = await supabase.rpc('export_my_data')
  if (error) { alert(error.message); return }
  const a = document.createElement('a')
  a.href = URL.createObjectURL(new Blob([JSON.stringify(data, null, 2)], { type: 'application/json' }))
  a.download = `study-os-backup-${todayStr()}.json`
  a.click(); URL.revokeObjectURL(a.href)
 }
 return (
  <section>
   <h1>Settings</h1>
   <div className="card">
    <h2>Backup</h2>
    <button className="primary" onClick={exportData}>(cid:0)(cid:0)(cid:0)(cid:0) data JSON (cid:0)(cid:0)(cid:0) download (cid:0)(cid:0)(cid:0)(cid:0)</button>
   </div>
   <div className="card">
    <h2>Sync</h2>
    <p>Sync (cid:0)(cid:0) (cid:0)(cid:0)(cid:0)(cid:0)(cid:0)(cid:0)(cid:0) (cid:0)(cid:0)(cid:0): <b>{info.queued}</b> · Server (cid:0)(cid:0) reject (cid:0)(cid:0)(cid:0): <b>{info.dead.length}</b></p>
    <div className="row">
     <button onClick={async () => { await flush(); refresh() }}>(cid:0)(cid:0)(cid:0) sync (cid:0)(cid:0)(cid:0)(cid:0)</button>
     {info.dead.length > 0 && <button onClick={async () => { await clearDead(); refresh() }}>Failed list (cid:0)(cid:0)(cid:0)(cid:0) (cid:0)(cid:0)(cid:0)(cid:0)</button>}
    </div>
    {info.dead.slice(0, 5).map((d) => <p key={d.qid} className="muted">{d.table || d.fn}: {d.error}</p>)}
   </div>
   <div className="card">
    <h2>Account</h2>
    <button onClick={() => supabase.auth.signOut()}>Sign out</button>
   </div>
   <p className="muted">Routine editor, themes, (cid:0)(cid:0)(cid:0)(cid:0) (cid:0)(cid:0) home layouts (cid:0)(cid:0)(cid:0)(cid:0) (cid:0)(cid:0)(cid:0) (cid:0)(cid:0)(cid:0) (cid:0)(cid:0)(cid:0)(cid:0)(cid:0)(cid:0)</p>
  </section>
 )
}
