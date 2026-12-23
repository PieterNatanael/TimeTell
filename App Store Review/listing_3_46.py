"""Time Tell 3.46 App Store listing (English: US, GB, CA, AU). The app itself is English only.

  python3 -I listing_3_46.py            check limits and print the draft
  python3 -I listing_3_46.py --apply    write it to App Store Connect and read it back

US measurements 2026-12-19 (demand = letters typed before the App Store suggests it;
competition = median ratings of the top 10 apps): "interval timer" 3 / 14,859 (Time Tell #181);
"adhd timer" 3 / 2; "time blindness" 6 / 1.5; "voice timer" 8 / 17 (#170); "talking clock" 11 / 18;
"speaking clock" 8 / 18.5; "talking timer" 11 / 44.5; "announce time" 6 / 16.5 (#56);
"time announcer" 8 / 61 (#18); "hourly chime" 6 / 40.5; "mindfulness bell" 6 / 48; "cooking timer" 11 / 2.
"""
import os, re, sys, json, time

APP_INFO = "574aae59-8129-4083-af23-1afbe6792429"   # editable app info
VERSION = "1878dfb6-2089-42c5-8672-1b8b364d1120"    # version 3.46
LOCALES = ["en-US", "en-GB", "en-CA", "en-AU"]
SECONDARY = "PRODUCTIVITY"                           # was NAVIGATION; primary stays HEALTH_AND_FITNESS

NAME = "Time Tell: Talking Timer"
SUBTITLE = "Voice clock for ADHD & focus"
KEYWORDS = "speaking,announce,hourly,chime,bell,mindfulness,blindness,interval,cooking,stopwatch,workout,study"
PROMO = ("Hear how much time has passed without looking at your phone. A calm voice and a soft chime "
         "help you stay on track while you study, work, cook or train.")
DESCRIPTION = """Time Tell says how much time has passed, out loud, so you don't have to look at your phone.

Start the timer and a calm voice tells you every 15 seconds, 30 seconds or minute. It helps when time slips away: while you study, work, cook, practise or work out, and for anyone with ADHD or time blindness who wants to notice time passing.

WHAT'S INSIDE
• Time Tell: speaks the time that has passed. Choose how often it speaks, and how fast.
• Chime: a soft bell at any interval from 5 seconds to an hour, with rounds and a Work & Rest mode.
• Notes: a quick place for goals and reminders, and to save a session.
• Tap the clock to pause, and tap again to carry on.
• Keeps running in the background and plays alongside your music.
• Sessions stop by themselves after 2 hours, so a forgotten timer doesn't run all night. You can change this in Settings.

INCLUDED
All timers, chimes and notes are included. No account, no ads.

SUPPORTER (OPTIONAL)
Become a Supporter with a yearly subscription or a one-time tip, and help Time Tell grow. As a thank-you, you get Supporter extras.

If you bought Time Tell when it was a paid app, you're already a Supporter for life.

The yearly subscription renews automatically unless you cancel at least 24 hours before the end of the current period. Payment is charged to your Apple ID at confirmation of purchase. You can manage or cancel it in Settings > [your name] > Subscriptions.

Privacy Policy: https://gogoodmood.com/apps/en/timetell/privacy/
Terms of Use: https://gogoodmood.com/apps/en/timetell/terms/"""
WHATS_NEW = """• Time Tell now also speaks and shows Indonesian, Spanish, German, French, Italian, Dutch, Portuguese, Japanese, Korean and Chinese.
• New screen styles for the display. Paper is free; the others are Supporter extras.
• Chime: a new Work & Rest mode for workouts and focus blocks.
• Sessions now stop by themselves after 2 hours, so a forgotten timer doesn't run all night. You can change this in Settings.
• The screen stays on during a session. You can turn this off in Settings.
• Small fixes and improvements."""

def check():
    probs = []
    for f, v, cap in (("name", NAME, 30), ("subtitle", SUBTITLE, 30), ("keywords", KEYWORDS, 100),
                      ("promo", PROMO, 170), ("description", DESCRIPTION, 4000), ("whatsNew", WHATS_NEW, 4000)):
        print(f"{f:12} {len(v):4} / {cap}")
        if len(v) > cap: probs.append(f)
    taken = set(re.split(r"[\s:&]+", (NAME + " " + SUBTITLE).lower()))
    dup = set(KEYWORDS.split(",")) & taken
    if dup: probs.append(f"keywords repeat {dup}")
    print("problems:", probs or "none")
    return not probs

def apply():
    sys.path.insert(0, os.path.expanduser("~/.appstoreconnect/tools")); import asc
    infos = {l["attributes"]["locale"]: l for l in asc.get(f"/v1/appInfos/{APP_INFO}/appInfoLocalizations?limit=50")["data"]}
    vers = {l["attributes"]["locale"]: l for l in asc.get(f"/v1/appStoreVersions/{VERSION}/appStoreVersionLocalizations?limit=50")["data"]}
    bp = os.path.join(os.path.dirname(os.path.abspath(__file__)), "asc-3.46-backup-before-listing.json")
    if not os.path.exists(bp):
        cat = asc.get(f"/v1/appInfos/{APP_INFO}/secondaryCategory")["data"]
        json.dump({"appInfo": {k: v["attributes"] for k, v in infos.items()},
                   "version": {k: v["attributes"] for k, v in vers.items()},
                   "secondaryCategory": cat and cat["id"]}, open(bp, "w"), ensure_ascii=False, indent=1)
    for loc in LOCALES:
        i = infos[loc]; v = vers[loc]
        asc.call("PATCH", f"/v1/appInfoLocalizations/{i['id']}", {"data": {"type": "appInfoLocalizations", "id": i["id"],
                 "attributes": {"name": NAME, "subtitle": SUBTITLE}}})
        asc.call("PATCH", f"/v1/appStoreVersionLocalizations/{v['id']}", {"data": {"type": "appStoreVersionLocalizations", "id": v["id"],
                 "attributes": {"keywords": KEYWORDS, "promotionalText": PROMO, "description": DESCRIPTION, "whatsNew": WHATS_NEW}}})
        print(loc, "written", flush=True); time.sleep(0.3)
    asc.call("PATCH", f"/v1/appInfos/{APP_INFO}", {"data": {"type": "appInfos", "id": APP_INFO, "relationships": {
        "secondaryCategory": {"data": {"type": "appCategories", "id": SECONDARY}}}}})
    infos = {l["attributes"]["locale"]: l["attributes"] for l in asc.get(f"/v1/appInfos/{APP_INFO}/appInfoLocalizations?limit=50")["data"]}
    vers = {l["attributes"]["locale"]: l["attributes"] for l in asc.get(f"/v1/appStoreVersions/{VERSION}/appStoreVersionLocalizations?limit=50")["data"]}
    bad = 0
    for loc in LOCALES:
        for got, want in ((infos[loc]["name"], NAME), (infos[loc]["subtitle"], SUBTITLE), (vers[loc]["keywords"], KEYWORDS),
                          (vers[loc]["promotionalText"], PROMO), (vers[loc]["description"], DESCRIPTION), (vers[loc]["whatsNew"], WHATS_NEW)):
            if got != want: bad += 1; print("MISMATCH", loc, repr(got)[:80])
    cat = asc.get(f"/v1/appInfos/{APP_INFO}/secondaryCategory")["data"]
    print("secondary category:", cat and cat["id"]); print("read back:", bad, "mismatches")

if __name__ == "__main__":
    if check() and "--apply" in sys.argv:
        apply()
