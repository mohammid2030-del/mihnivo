#!/usr/bin/env python3
"""
ينزّل مواقيت الصلاة الرسمية للإمارات من الهيئة العامة للشؤون الإسلامية والأوقاف والزكاة
(نفس الخدمة التي يعرض منها موقع awqaf.gov.ae المواقيت للزوار)، ويحفظها في assets/prayer/ae.json
ليعرضها التطبيق كما هي دون أي حساب. يُشغَّل يدويًا من GitHub Actions مرة في السنة.

الاستخدام: python3 ci/fetch_awqaf.py 2026 2027
"""
import json
import re
import subprocess
import sys
import time
from collections import defaultdict
from datetime import date, datetime, timezone

API = "https://mobileappapi.awqaf.gov.ae/APIS/v3"
OUT = "assets/prayer/ae.json"

# مدن التطبيق ← رقم المنطقة في بيانات الهيئة (ويُتحقق من الاسم العربي)
CITIES = {
    "أبوظبي": (1, "أبوظبي"),
    "العين": (2, "العين"),
    "دبي": (32, "دبي"),
    "الشارقة": (33, "الشارقة"),
    "عجمان": (41, "عجمان"),
    "أم القيوين": (44, "أم القيوين"),
    "رأس الخيمة": (45, "رأس الخيمة"),
    "الفجيرة": (52, "الفجيرة"),
}


def token():
    from playwright.sync_api import sync_playwright
    with sync_playwright() as p:
        b = p.chromium.launch(headless=True)
        ctx = b.new_context()
        page = ctx.new_page()
        got = []

        def on_req(req):
            if "mobileappapi" in req.url:
                a = req.headers.get("authorization")
                if a:
                    got.append(a.replace("Bearer ", ""))

        page.on("request", on_req)
        for url in ["https://www.awqaf.gov.ae/prayer-times?lang=ar", "https://www.awqaf.gov.ae/en/Pages/PrayerTimes.aspx"]:
            try:
                page.goto(url, timeout=45000)
            except Exception as e:
                print("goto failed", url, e)
                continue
            for _ in range(40):
                if got:
                    b.close()
                    return got[0]
                time.sleep(1)
        b.close()
    raise SystemExit("لم يُستخرج رمز الوصول من موقع الهيئة")


def get(url, tok):
    r = subprocess.run(["curl", "-s", "--max-time", "90", url,
                        "-H", f"Authorization: Bearer {tok}",
                        "-H", "Referer: https://www.awqaf.gov.ae/",
                        "-H", "Origin: https://www.awqaf.gov.ae"], capture_output=True, text=True)
    if r.returncode != 0 or not r.stdout:
        raise SystemExit(f"فشل الطلب: {url}")
    return json.loads(r.stdout)


def hm(s):
    m = re.search(r"T(\d{2}):(\d{2})", s)
    return m.group(1) + m.group(2)


def main():
    years = sys.argv[1:] or [str(date.today().year)]
    tok = token()
    records = []
    for y in years:
        d = get(f"{API}/prayer-time/prayertimes/{y}-01-01/{y}-12-31", tok)
        rows = d.get("prayerData", [])
        print(f"{y}: {len(rows)} records")
        if rows and y == years[0]:
            print("sample keys:", sorted(rows[0].keys()))
        records += rows
    if not records:
        raise SystemExit("لا توجد بيانات")

    areas = {}
    for r in records:
        areas.setdefault(r["areaID"], {"en": r.get("areaNameEn", ""), "ar": r.get("areaNameAr", ""), "emirate": r.get("emirateNameEn", "")})
    print("areas:")
    for k in sorted(areas):
        print(" ", k, areas[k])

    pick = {}
    for ar, (aid, name) in CITIES.items():
        if aid not in areas or areas[aid]["ar"].strip() != name:
            raise SystemExit(f"تغيّر ترقيم المناطق: {ar} {aid} {areas.get(aid)}")
        pick[ar] = aid
    print("mapping:", pick)

    by = defaultdict(dict)
    for r in records:
        if r["areaID"] not in pick.values():
            continue
        t = [hm(r[k]) for k in ("fajr", "shurooq", "zuhr", "asr", "maghrib", "isha")]
        if t != sorted(t):
            raise SystemExit(f"ترتيب غير صحيح {r['areaID']} {r['gDate']}")
        by[r["areaID"]][r["gDate"][:10]] = "".join(t)

    out = {
        "source": "الهيئة العامة للشؤون الإسلامية والأوقاف والزكاة",
        "url": "https://www.awqaf.gov.ae/prayer-times",
        "fetchedAt": datetime.now(timezone.utc).strftime("%Y-%m-%d"),
        "cities": {},
    }
    for ar, aid in pick.items():
        days = by[aid]
        ds = sorted(days)
        start = date.fromisoformat(ds[0])
        n = (date.fromisoformat(ds[-1]) - start).days + 1
        if len(ds) != n:
            raise SystemExit(f"أيام ناقصة في {ar}: {len(ds)} من {n}")
        out["cities"][ar] = {"area": areas[aid]["ar"] or areas[aid]["en"], "areaId": aid, "start": ds[0], "days": n,
                             "t": "".join(days[d] for d in ds)}
        print(ar, aid, ds[0], "->", ds[-1])
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, separators=(",", ":"))
    print("written", OUT)


if __name__ == "__main__":
    main()
