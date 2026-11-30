export const ZONES = [
 { key: 'Zone 1 – Old Syllabus', short: 'Zone 1', bg: '#DBEAFE', fg: '#1E40AF', accent: '#60A5FA' },
 { key: 'Zone 2 – Test Syllabus', short: 'Zone 2', bg: '#EDE4FB', fg: '#5B21B6', accent: '#A78BFA' },
 { key: 'Zone 3 – Live Classes', short: 'Zone 3', bg: '#CCF3EE', fg: '#0F766E', accent: '#2DD4BF' }
]
export const zoneOf = (key) => ZONES.find((z) => z.key === key) || ZONES[0]
export const CATEGORIES = ['Manual Entry', 'Old Syllabus', 'Extra', 'Test Syllabus', 'Live Class',
 'Self', 'Revision', 'Test Series', 'Mock Test', 'PYQ', 'Minor', 'Major']
export const YNP = ['Yes', 'Partial', 'No']
export const todayStr = () => new Date().toLocaleDateString('en-CA') // local YYYY-MM-DD
export const addDays = (s, n) => {
 const d = new Date(s + 'T00:00:00'); d.setDate(d.getDate() + n); return d.toLocaleDateString('en-CA')
}
export const num = (v) => { const n = parseFloat(v); return Number.isFinite(n) ? n : null } // invalid/empty -> ignored
