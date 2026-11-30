import { useEffect, useState } from 'react'
import { HashRouter, Routes, Route, NavLink } from 'react-router-dom'
import { supabase } from './lib/supabase'
import { flush, getQueue, onQueueChange } from './lib/offline'
import { todayStr } from './lib/constants'
import Home from './pages/Home.jsx'
import Morning from './pages/Morning.jsx'
import Evening from './pages/Evening.jsx'
import Settings from './pages/Settings.jsx'
export default function App() {
 const [pending, setPending] = useState(0)
 const [online, setOnline] = useState(navigator.onLine)
 const [ready, setReady] = useState(false)
 useEffect(() => {
  getQueue().then((q) => setPending(q.length))
  const off = onQueueChange(setPending)
  const up = () => { setOnline(true); flush() }
  const down = () => setOnline(false)
  window.addEventListener('online', up); window.addEventListener('offline', down)
  flush()
  // Daily routine auto-repeat on app open (same as the Airtable app), then show screens
  const p = navigator.onLine ? Promise.resolve(supabase.rpc('apply_daily_routine', { p_date: todayStr() })).catch(() => {}) : Promise.resolve()
  p.finally(() => setReady(true))
  return () => { off(); window.removeEventListener('online', up); window.removeEventListener('offline', down) }
 }, [])
 return (
  <HashRouter>
   {(!online || pending > 0) && (
    <div className="banner">{online ? `Syncing ${pending} change(s)…` : `Offline – ${pending} change(s) will sync automatically`}</div>
   )}
   <div className="page">
    {ready ? (
     <Routes>
      <Route path="/" element={<Home />} />
      <Route path="/morning" element={<Morning />} />
      <Route path="/evening" element={<Evening />} />
      <Route path="/settings" element={<Settings />} />
     </Routes>
    ) : <p className="center">Loading…</p>}
   </div>
   <nav className="nav">
    <NavLink to="/" end>Home</NavLink>
    <NavLink to="/morning">Morning</NavLink>
    <NavLink to="/evening">Evening</NavLink>
    <NavLink to="/settings">Settings</NavLink>
   </nav>
  </HashRouter>
 )
}
