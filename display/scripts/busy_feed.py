#!/usr/bin/env python3
"""The demo feed, as full as a real account: 35 symbols, 118 projects with long
names, busy days that overlap, a week of briefs, 14 stories, a wordy ask. All
made up, and the same every run. For judging layouts (screenshots.sh --busy).

    display/scripts/busy_feed.py out.json
"""
import json
import pathlib
import random
import sys

DEMO = pathlib.Path(__file__).parent.parent / "resources/demo/feed.json"
rnd = random.Random(85)
feed = json.loads(DEMO.read_text())

# ---- 35 symbols: the demo's six, then more; every third one held.
template = feed["quotes"][0]
names = {
    "MSFT": "Microsoft", "GOOGL": "Alphabet Class A", "AMZN": "Amazon", "META": "Meta Platforms", "AVGO": "Broadcom",
    "COST": "Costco Wholesale", "NFLX": "Netflix", "PLTR": "Palantir Technologies", "COIN": "Coinbase Global", "SHOP": "Shopify",
    "UBER": "Uber Technologies", "DIS": "Walt Disney", "JPM": "JPMorgan Chase", "V": "Visa", "WMT": "Walmart", "HD": "Home Depot",
    "LLY": "Eli Lilly", "UNH": "UnitedHealth Group", "XOM": "Exxon Mobil", "CRWD": "CrowdStrike Holdings", "SNOW": "Snowflake",
    "RBLX": "Roblox", "SQ": "Block", "ABNB": "Airbnb", "SOFI": "SoFi Technologies", "HOOD": "Robinhood Markets",
    "VTI": "Vanguard Total Stock Market ETF", "ADBE": "Adobe", "GLD": "SPDR Gold Shares", "ETH": "Ethereum",
}
open_at = template["data"]["intraday"]["open"]
for i, (symbol, name) in enumerate(names.items()):
    if len(feed["quotes"]) >= 35:
        break
    if any(q["symbol"] == symbol for q in feed["quotes"]):
        continue
    price = round(rnd.uniform(8, 900), 2)
    pct = round(rnd.gauss(0, 1.9), 2)
    before = price / (1 + pct / 100)
    walk = [before]
    for _ in range(11):
        walk.append(walk[-1] * (1 + rnd.gauss(0, 0.012)))
    bars, level = [], before
    for k in range(39):
        level += (price - level) / (39 - k) + rnd.gauss(0, price * 0.0016)
        bars.append([open_at + 600 * k, round(level, 2)])
    quote = {
        "symbol": symbol, "name": name, "price": price, "change": round(price - before, 2), "change_pct": pct, "agent_id": "a-market",
        "history": [round(v, 2) for v in reversed(walk)],
        "data": {
            "stats": {"open": round(before * 1.001, 2), "high": round(price * 1.012, 2), "low": round(price * 0.985, 2), "prev_close": round(before, 2),
                      "volume": rnd.randrange(2_000_000, 90_000_000), "avg_volume": 40_000_000, "low_52w": round(price * 0.61, 2), "high_52w": round(price * 1.24, 2)},
            "intraday": {**template["data"]["intraday"], "points": bars},
        },
    }
    if i % 3 == 0:
        shares = rnd.randrange(2, 60)
        quote["data"]["position"] = {"shares": shares, "avg_cost": round(price * rnd.uniform(0.6, 1.2), 2), "day_change": round(shares * (price - before), 2)}
    feed["quotes"].append(quote)

# ---- 118 projects: mostly active, names half over 32 characters, next steps that run on.
brands = ["Lantern Goods", "Northline", "Harbor Coffee", "Fieldnote", "Oak & Ember", "Pinewood Supply", "Vault", "Radiobook"]
work = ["Holiday landing page and checkout test", "Batch 142: founder story, three hooks", "Migrate the queue workers", "App Store screenshots",
        "Email flow: win-back after 60 days", "Creator whitelisting round two", "Pricing page rewrite", "Onboarding, shorter by two screens",
        "Weekly numbers for the Monday call with the growth team", "Fix the flaky upload test", "UGC edit pass", "Subscription save offer"]
steps = ["Waiting on final copy", "Send the second cut to the client for notes, then lock picture and export the vertical and square versions for launch",
         "Merge once CI is green", "Ask for the brand kit again: the logo files in the folder are the old ones, and the packaging changed in October",
         "Record two more hooks", "Review the draft and leave comments before Thursday, so there's a day left to fix what comes back"]
states = ["blocked"] + ["active"] * 79 + ["paused"] * 4 + ["done"] * 28
for i, status in enumerate(states):
    stages = ["Brief", "Draft", "Review", "Live"]
    hours = rnd.expovariate(1 / 90) + 0.3
    feed["projects"].append({
        "key": f"busy-{i}", "name": f"{brands[i % len(brands)]}: {work[(i * 7) % len(work)]}", "kind": rnd.choice(["task", "launch", "code"]),
        "status": status, "progress": 100 if status == "done" else rnd.randrange(5, 95), "sort_order": 10 + i,
        "agent_id": rnd.choice(["a-github", "a-grok", "a-ops"]), "hoursAgo": round(hours, 1), "summary": "", "next_step": rnd.choice(steps),
        **({"stages": stages, "stage": rnd.choice(stages), "stageHoursAgo": round(hours * 2, 1)} if i % 2 else {}),
        "updates": [{"kind": "note", "text": rnd.choice(steps), "hoursAgo": round(hours + 5 * k, 1)} for k in range(rnd.randrange(1, 6))],
    })

# ---- Two weeks of busy days, some of it at the same time.
titles = ["Weekly growth review", "1:1 with Sam", "Creative review: holiday batch", "School pickup", "Dentist", "Client call: Harbor Coffee", "Focus time", "Soccer practice", "Budget check-in"]
for day in range(14):
    for k in range(rnd.randrange(3, 7)):
        start = rnd.choice([8, 9, 10, 11, 13, 14, 15, 16, 17])
        hours = rnd.choice([0.5, 0.5, 1, 1, 1.5])
        work_event = k % 3 != 2
        feed["events"].append({"calendar": "Work" if work_event else "Home", "title": titles[(day * 5 + k) % len(titles)], "dayOffset": day,
                               "start": f"{start:02d}:{rnd.choice(['00', '30'])}", "hours": hours, "color": "#5B7CF5" if work_event else "#F07F5A",
                               **({"location": "Zoom"} if work_event and k % 2 else {})})

# ---- A week of briefs, about 1,100 characters each.
points = ["**Paid social** held steady: spend is flat on last week while return is up a little, helped by the two founder clips.",
          "**Search** is quieter than usual for a Thursday; nothing is broken, demand is simply lower after the sale.",
          "**Support** answered everything within four hours. The one theme is shipping dates, and the banner covers it.",
          "**Next**: approve the second cut, move the launch email to Friday, and look at the return rate on the new size."]
for i in range(27):
    feed["briefs"].append({"id": f"b-busy-{i}", "agent_id": ["a-grok", "a-market", "a-ops"][i % 3], "kind": "hourly" if i % 2 else "daily", "hoursAgo": round(7 + i * 5.7, 1),
                           "title": ["Midday check-in: what moved and what didn't", "Creative performance, week 51", "Ops: overnight jobs and backups", "Evening wrap"][i % 4],
                           "body": "Everything important is on track; two things want a look today.\n\n" + "\n".join(f"- {p}" for p in points) + "\n\n" + " ".join(points).replace("**", "")})

# ---- 14 stories in six sections.
for key, name in [("e", "Commerce"), ("d", "Design"), ("p", "Policy")]:
    feed["news"]["sections"].append({"key": key, "name": name, "items": [
        {"id": f"{key}{n}", "h": h, "t": "What it means here: check the plan for January before the change reaches every account.", "url": "https://example.com/story"}
        for n, h in enumerate(["Marketplaces raise seller fees for the first time in three years", "Retailers pull their January sales forward by a week",
                               "The new checkout rules take effect on the first, with one month of grace"])]})

# ---- An ask that takes all the room it's allowed.
feed["asks"].insert(0, {"agent_id": "a-ops", "question": "The holiday batch is over its budget with six days left. What should I do with the rest of the spend?",
                        "detail": "It has spent $4,120 of $4,000. The two founder clips are the only ones earning their keep; the other five are at half the target return.",
                        "choices": ["Pause the weak five", "Move it all to the clips", "Raise the budget $500", "Leave it as it is"], "minutesAgo": 4, "expiresInHours": 20})

pathlib.Path(sys.argv[1]).write_text(json.dumps(feed))
print(f"{len(feed['quotes'])} symbols, {len(feed['projects'])} projects, {len(feed['events'])} events, {len(feed['briefs'])} briefs", file=sys.stderr)
