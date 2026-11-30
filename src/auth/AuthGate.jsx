import { useEffect, useState } from 'react'
import { supabase } from '../lib/supabase'
function Login() {
 const [email, setEmail] = useState('')
 const [password, setPassword] = useState('')
 const [msg, setMsg] = useState('')
 const [busy, setBusy] = useState(false)
 const go = async (mode) => {
  setBusy(true); setMsg('')
  const fn = mode === 'in' ? supabase.auth.signInWithPassword : supabase.auth.signUp
  const { data, error } = await fn.call(supabase.auth, { email, password })
  setBusy(false)
  if (error) setMsg(error.message)
  else if (mode === 'up' && !data.session) setMsg('Account created. Confirm the email Supabase sent you, then sign in.')
 }
 return (
  <main className="login card">
   <h1>AIAPGET 2027 Study OS</h1>
   <label>Email<input type="email" value={email} onChange={(e) => setEmail(e.target.value)} autoComplete="email" /></label>
   <label>Password<input type="password" value={password} onChange={(e) => setPassword(e.target.value)} autoComplete="current-password" /></label>
   <div className="row">
    <button className="primary" disabled={busy || !email || password.length < 6} onClick={() => go('in')}>Sign in</button>
    <button disabled={busy || !email || password.length < 6} onClick={() => go('up')}>Create account</button>
   </div>
   {msg && <p className="msg">{msg}</p>}
  </main>
 )
}
export default function AuthGate({ children }) {
 const [session, setSession] = useState(undefined)
 useEffect(() => {
  supabase.auth.getSession().then(({ data }) => setSession(data.session)) // works offline (stored session)
  const { data: sub } = supabase.auth.onAuthStateChange((_e, s) => setSession(s))
  return () => sub.subscription.unsubscribe()
 }, [])
 if (session === undefined) return <p className="center">Loading…</p>
 if (!session) return <Login />
 return children
}
