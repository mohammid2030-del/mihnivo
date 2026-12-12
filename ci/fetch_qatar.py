#!/usr/bin/env python3
"""
ينزّل مواقيت الصلاة الرسمية لدولة قطر من وزارة الأوقاف والشؤون الإسلامية (islam.gov.qa)
— جدول وطني واحد بتوقيت الدوحة — ويحفظها في assets/prayer/qa.json ليعرضها التطبيق كما هي.

الاستخدام: python3 ci/fetch_qatar.py 2026 2027
"""
import calendar
import json
import sys
import time
from datetime import date, datetime, timezone
from urllib.request import Request, urlopen

API = "https://meiaservicesext.islam.gov.qa/ServicesBrokerGatewayAPI/api/PrayerTimes?date={d:02d}-{m:02d}-{y}"
OUT = "assets/prayer/qa.json"
# الجمعة: يُذكر وقت الجمعة مكان الظهر
NAMES = {"Fajr": 0, "Sunrise": 1, "Dhuhr": 2, "Jummah": 2, "Asr": 3, "Maghrib": 4, "Isha": 5}


def day(y, m, d):
    for attempt in range(5):
        try:
            req = Request(API.format(y=y, m=m, d=d), headers={"User-Agent": "Mihnivo-timetable"})
            with urlopen(req, timeout=30) as r:
                data = json.loads(r.read())
            break
        except Exception as e:
            if attempt == 4:
                raise
            time.sleep(2 * (attempt + 1))
    g = data["gregorianDate"]
    if (g["year"], g["month"], g["day"]) != (y, m, d):
        raise SystemExit(f"تاريخ مختلف: طلبنا {y}-{m}-{d}")
    t = [None] * 6
    for x in data["times"]:
        k = NAMES.get(x["prayerTimeName"])
        if k is not None:
            t[k] = f"{x['time']['hour']:02d}{x['time']['minutes']:02d}"
    if None in t or t != sorted(t):
        raise SystemExit(f"بيانات غير مكتملة أو غير مرتبة {y}-{m}-{d}: {t}")
    return "".join(t)


def main():
    years = [int(a) for a in sys.argv[1:]] or [date.today().year]
    s = ""
    first = None
    n = 0
    for y in years:
        for m in range(1, 13):
            for d in range(1, calendar.monthrange(y, m)[1] + 1):
                s += day(y, m, d)
                first = first or f"{y}-{m:02d}-{d:02d}"
                n += 1
                time.sleep(0.15)
            print(f"{y}-{m:02d} done")
    out = {
        "source": "وزارة الأوقاف والشؤون الإسلامية",
        "url": "https://www.islam.gov.qa",
        "fetchedAt": datetime.now(timezone.utc).strftime("%Y-%m-%d"),
        "cities": {"الدوحة": {"area": "الدوحة", "areaId": 1, "start": first, "days": n, "t": s}},
    }
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, separators=(",", ":"))
    print("written", OUT, n, "days")


if __name__ == "__main__":
    main()
