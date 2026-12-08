"""
Adversarial checks for the session API: double answers, foreign questions, repeat /end, races.

Not collected by pytest (it needs a running API and a scratch database). To run it, start the API
with ENVIRONMENT=development against a local database, then:
    python backend/tests/check_session_integrity.py
Do not point it at a shared or production database: it plays sessions and reads/writes player stats.
"""
import os
import requests, concurrent.futures as cf
import psycopg2
B="http://127.0.0.1:8081"; H={"Authorization":"Bearer DEV_TOKEN_123"}
def post(p, **kw): return requests.post(B+p, headers=H, timeout=30, **kw)
def start(mode="AGE_GUESS"): return post("/v1/sessions/start", json={"mode":mode}).json()
def ans(sid,q,i,a=None): return post(f"/v1/sessions/{sid}/answer", json={"question_template_id":q["id"],"question_index":i,"user_answer":a or {"age":40},"response_time_ms":3000})
def stats():
    conn = psycopg2.connect(host=os.environ["OFTA_DB_HOST"], port=os.environ.get("OFTA_DB_PORT", 5432),
                            dbname=os.environ["OFTA_DB_NAME"], user=os.environ["OFTA_DB_USERNAME"],
                            password=os.environ["OFTA_DB_PASSWORD"], sslmode=os.environ.get("OFTA_DB_SSLMODE", "prefer"))
    try:
        cur = conn.cursor()
        cur.execute("select games_played, lifetime_score, total_questions from ofta_prod.ofta_user_stats")
        return "|".join(str(v) for v in cur.fetchone())
    finally:
        conn.close()
ok=True
def check(name, cond, extra=""):
    global ok; ok &= bool(cond); print(("PASS " if cond else "FAIL "), name, extra)

s=start(); qs=s["questions"]; sid=s["id"]
r=ans(sid,qs[0],0); check("first answer accepted", r.status_code==200, r.status_code)
r=ans(sid,qs[0],0); check("same question answered again is refused", r.status_code==409, r.status_code)
other=start()
r=ans(sid,other["questions"][0],1); check("question dealt to another session is refused", r.status_code==409, r.status_code)
r=ans(sid,qs[1],5); check("right question, wrong index is refused", r.status_code==409, r.status_code)
for i in range(1,len(qs)): ans(sid,qs[i],i)
e1=post(f"/v1/sessions/{sid}/end").json(); s1=stats()
e2=post(f"/v1/sessions/{sid}/end").json(); s2=stats()
e3=post(f"/v1/sessions/{sid}/end").json(); s3=stats()
print("   end #1:",{k:e1[k] for k in("total_score","questions_count","lifetime_score")}, "| stats games|score|questions:", s1)
check("ending twice returns same summary", e1["total_score"]==e2["total_score"]==e3["total_score"] and e2["questions_count"]==e1["questions_count"])
check("ending again does not change player stats", s1==s2==s3, f"{s1} / {s2} / {s3}")
games=int(s1.split("|")[0]); score=int(s1.split("|")[1])
check("one game counted once (no trigger+app double count)", games==1, f"games_played={games}")
check("lifetime score equals the one session's score", score==e1["total_score"], f"{score} vs {e1['total_score']}")
r=ans(sid,qs[0],0); check("answering after the session ended is refused", r.status_code==409, r.status_code)
# race: two simultaneous answers to one question
t=start(); tq=t["questions"][0]
with cf.ThreadPoolExecutor(2) as ex:
    codes=sorted(f.result().status_code for f in [ex.submit(ans,t["id"],tq,0,{"age":a}) for a in (30,31)])
check("two simultaneous answers: exactly one accepted", codes==[200,409], codes)
# a session with unanswered questions ends with only the answered ones counted
u=start(); ans(u["id"],u["questions"][0],0)
eu=post(f"/v1/sessions/{u['id']}/end").json()
check("unanswered questions are not counted", eu["questions_count"]==1, eu["questions_count"])
print("\nALL PASS" if ok else "\nSOME FAILED")
