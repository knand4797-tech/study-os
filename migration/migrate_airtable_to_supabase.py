#!/usr/bin/env python3
"""One-way, READ-ONLY Airtable -> Supabase migration (stdlib only). Dry-run by default.
env: AIRTABLE_TOKEN (scope data.records:read only), SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY
Run locally only. Never put the service-role key in the frontend or in git."""
import argparse, json, os, re, sys, urllib.parse, urllib.request
from datetime import datetime
BASE = "appjZxXFSM6feJrY4"
T = dict(daily_logs="tblE8usD1mvUVDnUt", study_targets="tbldO7fqz24JruBgX", weekly_tests="tblKyN5yxfrG45hH2",
     test_results="tblQrqspNyEEkc1ka", mistake_bank="tbl9msDLTkx0OHGlQ", evening_reviews="tblOaHfdHV4EgQu93",
     target_completions="tblC1W16112fMGR9M", daily_routine="tbl7CkrifclBBT0Pr", app_options="tblDnScsY3PpItpqj")
ZONES = {"1": "Zone 1 – Old Syllabus", "2": "Zone 2 – Test Syllabus", "3": "Zone 3 – Live Classes"}
def txt(v): return v if isinstance(v, str) and v != "" else None
def num(v): return v if isinstance(v, (int, float)) and not isinstance(v, bool) else None
def boo(v): return bool(v)
def day(v): return v[:10] if isinstance(v, str) and re.match(r"\d{4}-\d{2}-\d{2}", v) else None
def iso(v):
  try: datetime.fromisoformat(v.replace("Z", "+00:00")); return v
  except Exception: return None
def zone(v):
  m = re.match(r"\s*Zone\s*([123])", v or ""); return ZONES[m.group(1)] if m else None
def lst(v): return v if isinstance(v, list) else []
def jlist(v):
  try: x = json.loads(v); return x if isinstance(x, list) else []
  except Exception: return []
def days(v): d = sorted({int(x) for x in re.findall(r"[0-6]", v or "")}); return d or None
def first(v): return v[0] if isinstance(v, list) and v else None
# (supabase column, airtable field, converter, default-when-empty)
SPEC = {
 "daily_logs": [("log_date","Date",day,None),("available_study_hours","Available Study Hours",num,None),
 ("actual_study_hours","Actual Study Hours",num,None),("morning_saved","Morning Saved",boo,False),
 ("evening_reviewed","Evening Reviewed",boo,False),("revision_completed","Revision Completed",txt,None),
 ("dpp_completed","DPP Completed",txt,None),("pending_reason","Pending Reason",txt,None),
 ("carry_forward_tasks","Carry-Forward Tasks",txt,None),("daily_remarks","Daily Remarks",txt,None),
 ("morning_planning_status","Morning Planning Status",txt,"Not Started"),
 ("evening_review_status","Evening Review Status",txt,"Pending"),
 ("last_night_sleep_hours","Last Night Sleep Hours",num,None)],
 "study_targets": [("target_date","Date",day,None),("title","Target Title",txt,""),("zone","Zone",zone,None),
 ("live_class_slot","Live Class Slot",txt,"N/A"),("category","Category",txt,None),("subject","Subject",txt,None),
 ("sthana","Sthana",txt,None),("chapter","Chapter / Part",txt,None),("revision","Revision",boo,False),
 ("dpp","DPP",boo,False),("extra_activity","Extra Activity",lst,[]),("manual_note","Manual Note",txt,None),
 ("completion_status","Completion Status",txt,"Pending"),("reviewed_at","Reviewed At",iso,None),
 ("revision_details","Revision Details",txt,None),("dpp_details","DPP Details",txt,None),
 ("target_order","Target Order",num,None)],
 "weekly_tests": [("test_name","Test Name",txt,""),("test_date","Test Date",day,None),("test_type","Test Type",txt,None),
 ("subject","Subject",txt,None),("sthana","Sthana",txt,None),("chapter","Chapter / Part",txt,None),
 ("syllabus_notes","Syllabus Notes",txt,None),("status","Status",txt,"Upcoming")],
 "test_results": [("result_title","Result Title",txt,""),("test_date","Test Date",day,None),("marks","Marks",num,None),
 ("total_marks","Total Marks",num,None),("rank","Rank",num,None),("total_mistakes","Total Mistakes",num,None),
 ("concept_mistakes","Concept Mistakes",txt,None),("silly_mistakes","Silly Mistakes",txt,None),
 ("confusion_mistakes","Confusion Mistakes",txt,None),("analysis_notes","Analysis Notes",txt,None)],
 "mistake_bank": [("topic","Topic",txt,""),("date_logged","Date Logged",day,None),("subject","Subject",txt,None),
 ("sthana","Sthana",txt,None),("chapter","Chapter / Part",txt,None),("mistake_type","Mistake Type",txt,None),
 ("question_numbers","Question Numbers",txt,None),("repeat_count","Repeat Count",num,1),("status","Status",txt,"Active"),
 ("corrective_action","Corrective Action",txt,None),("reason_for_mistake","Reason for Mistake",txt,None),
 ("revision_status","Revision Status",txt,None)],
 "evening_reviews": [("title","Review Title",txt,""),("review_date","Review Date",day,None),
 ("actual_study_hours","Actual Study Hours",num,None),("pending_reasons","Pending Reasons",txt,None),
 ("carry_forward_tasks","Carry-Forward Tasks",txt,None),("revision_completion","Revision Completion",txt,None),
 ("dpp_completion","DPP Completion",txt,None),("daily_remarks","Daily Remarks",txt,None),
 ("completion_status","Review Completion Status",txt,None)],
 "target_completions": [("entry_label","Completion Entry",txt,""),("review_date","Review Date",day,None),
 ("completion_status","Completion Status",txt,None),("pending_reason","Pending Reason",txt,None),
 ("carry_forward","Carry Forward",boo,False)],
}
# (child table, fk column, airtable link field, parent table)
LINKS = [("study_targets","daily_log_id","Daily Log","daily_logs"),
 ("test_results","weekly_test_id","Weekly Test","weekly_tests"),("test_results","daily_log_id","Daily Log","daily_logs"),
 ("mistake_bank","weekly_test_id","Weekly Test","weekly_tests"),
 ("evening_reviews","daily_log_id","Linked Daily Log","daily_logs"),
 ("target_completions","study_target_id","Linked Morning Target","study_targets"),
 ("target_completions","evening_review_id","Linked Evening Review","evening_reviews")]
REQUIRED = {"daily_logs":["log_date"],"study_targets":["target_date","zone"],"weekly_tests":["test_date","test_type"],
 "test_results":["test_date"],"mistake_bank":["topic"],"evening_reviews":["review_date"],
 "target_completions":["review_date","completion_status","study_target_id"]}
UNIQUE = {"daily_logs":"log_date","evening_reviews":"review_date"}
def http(method, url, headers, body=None):
  req = urllib.request.Request(url, method=method, headers=headers, data=json.dumps(body).encode() if body is not None else None)
  with urllib.request.urlopen(req, timeout=120) as r: return r.read()
def at_fetch(tid, token):
  out, off = [], None
  while True: # GET only: this script can never modify Airtable
    q = "pageSize=100" + (f"&offset={urllib.parse.quote(off)}" if off else "")
    d = json.loads(http("GET", f"https://api.airtable.com/v0/{BASE}/{tid}?{q}", {"Authorization": f"Bearer {token}"}))
    out += d["records"]; off = d.get("offset")
    if not off: return out
def main():
  ap = argparse.ArgumentParser(); ap.add_argument("--user-id", required=True, help="auth.users id in Supabase")
  ap.add_argument("--apply", action="store_true", help="actually write (default: dry-run)"); a = ap.parse_args()
  tok, url, key = os.environ["AIRTABLE_TOKEN"], os.environ["SUPABASE_URL"].rstrip("/"), os.environ["SUPABASE_SERVICE_ROLE_KEY"]
  sh = {"apikey": key, "Authorization": f"Bearer {key}", "Content-Type": "application/json"}
  def sb_map(table):
    m, off = {}, 0
    while True:
      q = f"{url}/rest/v1/{table}?select=id,airtable_id&user_id=eq.{a.user_id}&airtable_id=not.is.null&limit=1000&offset={off}"
      rows = json.loads(http("GET", q, sh)); m.update({r["airtable_id"]: r["id"] for r in rows})
      if len(rows) < 1000: return m
      off += 1000
  raw = {t: at_fetch(tid, tok) for t, tid in T.items()}
  idmap, report = {}, []
  for t in ["daily_logs","weekly_tests","study_targets","test_results","mistake_bank","evening_reviews","target_completions"]:
    rows, skipped, seen_dates, mapped = [], 0, set(), {s[1] for s in SPEC[t]}
    unmapped = {k for r in raw[t] for k in r["fields"]} - mapped - {l[2] for l in LINKS if l[0]==t}
    for r in raw[t]:
      f = r["fields"]; row = {"airtable_id": r["id"], "user_id": a.user_id, "created_at": r["createdTime"]}
      for col, fld, conv, dflt in SPEC[t]:
        v = conv(f.get(fld)); row[col] = dflt if v is None else v
      if t == "target_completions": row["recorded_at"] = r["createdTime"]
      for ct, col, fld, parent in LINKS:
        if ct == t:
          pid = first(f.get(fld)); row[col] = idmap.get(parent, {}).get(pid) if pid else None
      if any(row.get(c) in (None, "") for c in REQUIRED.get(t, [])): skipped += 1; report.append(f"SKIP {t} {r['id']}: missing required"); continue
      u = UNIQUE.get(t)
      if u and row[u] in seen_dates: skipped += 1; report.append(f"SKIP {t} {r['id']}: duplicate {u}={row[u]}"); continue
      if u: seen_dates.add(row[u])
      rows.append(row)
    print(f"{t}: airtable={len(raw[t])} to_write={len(rows)} skipped={skipped} unmapped_fields={sorted(unmapped)}")
    if a.apply:
      for i in range(0, len(rows), 200):
        http("POST", f"{url}/rest/v1/{t}?on_conflict=user_id,airtable_id", {**sh, "Prefer": "resolution=ignore-duplicates,return=minimal"}, rows[i:i+200])
      idmap[t] = sb_map(t); print(f" supabase now has {len(idmap[t])} migrated rows")
    else: # dry-run: fake ids so link checks still work
      idmap[t] = {r["airtable_id"]: "dry" for r in rows}
  ups = []
  for r in raw["daily_routine"]:
    f = r["fields"]; z = zone(f.get("Zone"))
    if z: ups.append(dict(user_id=a.user_id, zone=z, enabled=boo(f.get("Enabled")), targets=jlist(f.get("Targets JSON")),
      days=days(f.get("Days")), skip_date=day(f.get("Skip Date")), last_applied=day(f.get("Last Applied")), available_hours=num(f.get("Available Hours"))))
  opts = [dict(user_id=a.user_id, list_key=r["fields"].get("List Key"), added=[str(x) for x in jlist(r["fields"].get("Added Options"))],
         removed=[str(x) for x in jlist(r["fields"].get("Removed Options"))]) for r in raw["app_options"] if r["fields"].get("List Key")]
  print(f"daily_routine: {len(ups)} rows, app_options: {len(opts)} rows (upsert)")
  if a.apply:
    for tbl, data, oc in (("daily_routine", ups, "user_id,zone"), ("app_options", opts, "user_id,list_key")):
      if data: http("POST", f"{url}/rest/v1/{tbl}?on_conflict={oc}", {**sh, "Prefer": "resolution=merge-duplicates,return=minimal"}, data)
  print("\n".join(report) or "no skipped rows"); print("MODE:", "APPLIED" if a.apply else "DRY-RUN (nothing written)")
  print("Table 1 (scratch table) intentionally not migrated.")
if __name__ == "__main__": main()
