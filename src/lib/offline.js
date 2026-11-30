import { get, set } from 'idb-keyval'
import { supabase } from './supabase'
const QKEY = 'queue_v1'
const DEAD = 'dead_v1'
const listeners = new Set()
export const onQueueChange = (fn) => { listeners.add(fn); return () => listeners.delete(fn) }
export const getQueue = async () => (await get(QKEY)) || []
export const getDead = async () => (await get(DEAD)) || []
export const clearDead = async () => { await set(DEAD, []) }
const notify = async () => { const n = (await getQueue()).length; listeners.forEach((f) => f(n)) }
// serialise all queue mutations so concurrent enqueue/flush cannot lose items
let chain = Promise.resolve()
const locked = (fn) => { const r = chain.then(fn); chain = r.catch(() => {}); return r }
export const unwrap = ({ data, error }) => { if (error) throw error; return data }
export function enqueue(op) {
 return locked(async () => {
  const q = await getQueue()
  q.push({ ...op, qid: crypto.randomUUID(), at: new Date().toISOString() })
  await set(QKEY, q)
 }).then(async () => { await notify(); flush() })
}
async function run(op) {
 try {
  if (op.type === 'rpc') return await supabase.rpc(op.fn, op.args)
  // client-generated id + ignore-duplicates => replaying an insert never duplicates a row
  if (op.type === 'insert') return await supabase.from(op.table).upsert(op.row, { onConflict: 'id', ignoreDuplicates: true })
  return { error: { code: 'X', message: 'unknown op' } }
 } catch (e) { return { error: { message: String(e) } } }
}
// no Postgres code = network problem; expired JWT = refresh and retry
const retryable = (e) => !e.code || e.code === 'PGRST301' || /JWT/i.test(e.message || '')
let flushing = false
export async function flush() {
 if (flushing || !navigator.onLine) return
 flushing = true
 try {
  for (;;) {
   const q = await getQueue()
   if (!q.length) break
   const op = q[0]
   const { error } = await run(op)
   if (error && retryable(error)) break
   await locked(async () => {
    if (error) { const d = await getDead(); d.push({ ...op, error: error.message }); await set(DEAD, d) }
    const cur = await getQueue(); await set(QKEY, cur.slice(1))
   })
   await notify()
  }
 } finally { flushing = false; await notify() }
}
// stale-while-revalidate for reads: online -> fresh + cached; offline -> last cached copy
export async function cached(key, fetcher) {
 try { const data = await fetcher(); await set('c:' + key, data); return { data, stale: false } }
 catch { return { data: (await get('c:' + key)) ?? null, stale: true } }
}
