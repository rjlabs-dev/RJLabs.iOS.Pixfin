"""Weekly Apple Ads optimizer: report the last 14 days and tune keywords toward the CPA goal.

Dry run by default; pass --apply to make the changes. Only touches enabled campaigns whose name
starts with --prefix (default "US - "). It changes keyword bids, pauses keywords, adds exact
keywords and negatives. It never changes budgets, campaign status or creates campaigns: those
stay a person's decision.

Rules, per keyword, over the lookback window (CPA goal = the ad group's cpaGoal, else DEFAULT_CPA_GOAL):
  - no installs and spend >= 3x goal        -> pause the keyword
  - installs, CPA > 1.5x goal               -> bid -15% (floor BID_FLOOR)
  - installs, CPA <= goal                   -> bid +10% (cap BID_CAP)
  - no taps and fewer than 20 impressions   -> bid +10% (cap LOW_VOLUME_CAP), to get seen at all
Search terms found by a Search Match / broad ad group ("Discovery"):
  - an install                              -> add as exact keyword to the campaign's exact ad group,
                                               and as an exact negative in the discovery group
  - no installs and spend >= 2x goal        -> exact negative in the discovery group

Run: uv run --with pyjwt --with cryptography python marketing/ads/apple/optimize.py [--apply]
"""
import argparse
import datetime as dt
import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from asa import Client  # noqa: E402

BID_FLOOR = 0.40
BID_CAP = 2.00
LOW_VOLUME_CAP = 1.60
DEFAULT_CPA_GOAL = 4.00  # about $4.50, for ad groups without a cpaGoal of their own


def money(value):
    return float(value["amount"]) if value else 0.0


def eur(amount, currency):
    return {"amount": f"{amount:.2f}", "currency": currency}


def report(client, campaign_id, kind, start, end):
    body = {"startTime": str(start), "endTime": str(end), "timeZone": "ORTZ", "returnRowTotals": True,
            "returnRecordsWithNoMetrics": kind == "keywords",
            "selector": {"orderBy": [{"field": "localSpend", "sortOrder": "DESCENDING"}],
                         "pagination": {"offset": 0, "limit": 1000}}}
    status, result = client.call(f"/reports/campaigns/{campaign_id}/{kind}", body, "POST")
    if status != 200:
        raise RuntimeError(f"{kind} report for {campaign_id} failed ({status}): {result}")
    return result["data"]["reportingDataResponse"].get("row", [])


def metrics(total):
    return {"impressions": total.get("impressions", 0), "taps": total.get("taps", 0),
            "installs": total.get("totalInstalls", 0), "spend": money(total.get("localSpend"))}


def line(name, m):
    cpa = f"{m['spend'] / m['installs']:.2f}" if m["installs"] else "-"
    return (f"{name:28} impr {m['impressions']:>5}  taps {m['taps']:>3}  installs {m['installs']:>3}"
            f"  spend {m['spend']:>6.2f}  CPA {cpa}")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--apply", action="store_true", help="make the changes (default: dry run)")
    parser.add_argument("--prefix", default="US - ")
    parser.add_argument("--days", type=int, default=14)
    parser.add_argument("--include-paused", action="store_true",
                        help="also show what the rules would do to paused campaigns (dry run only)")
    args = parser.parse_args()
    if args.include_paused and args.apply:
        parser.error("--include-paused is for dry runs only")

    client = Client()
    end = dt.date.today()
    start = end - dt.timedelta(days=args.days - 1)
    mode = "APPLY" if args.apply else "DRY RUN"
    print(f"Apple Ads weekly optimizer - {mode} - {start} .. {end}\n")

    changes = 0
    for campaign in client.get("/campaigns?limit=1000"):
        if not campaign["name"].startswith(args.prefix):
            continue
        cid = campaign["id"]
        currency = campaign["dailyBudgetAmount"]["currency"]
        adgroups = {ag["id"]: ag for ag in client.get(f"/campaigns/{cid}/adgroups")}
        keyword_rows = report(client, cid, "keywords", start, end)
        totals = {"impressions": 0, "taps": 0, "installs": 0, "spend": 0.0}
        for row in keyword_rows:
            for key, value in metrics(row["total"]).items():
                totals[key] += value
        print(f"== {campaign['name']} ({campaign['status']}, daily cap "
              f"{campaign['dailyBudgetAmount']['amount']} {currency})")
        print("   " + line("keywords total", totals))
        if campaign["status"] != "ENABLED" and not args.include_paused:
            print("   paused: report only, no changes\n")
            continue

        bid_updates = {}  # adgroup id -> list of keyword updates
        for row in keyword_rows:
            meta, m = row["metadata"], metrics(row["total"])
            if meta.get("keywordStatus") != "ACTIVE" or meta.get("deleted"):
                continue
            adgroup = adgroups.get(meta["adGroupId"])
            if not adgroup:
                continue
            goal = money(adgroup.get("cpaGoal")) or DEFAULT_CPA_GOAL
            bid = money(meta["bidAmount"])
            name = f"{meta['keyword']} [{meta['matchType'].lower()}]"
            print("   " + line(name, m) + f"  bid {bid:.2f}")
            update = None
            if not m["installs"] and m["spend"] >= 3 * goal:
                update, why = {"id": meta["keywordId"], "status": "PAUSED"}, "pause: no installs, spend >= 3x goal"
            elif m["installs"] and m["spend"] / m["installs"] > 1.5 * goal and bid > BID_FLOOR:
                new = max(BID_FLOOR, bid * 0.85)
                update, why = {"id": meta["keywordId"], "bidAmount": eur(new, currency)}, f"bid {bid:.2f} -> {new:.2f}: CPA over goal"
            elif m["installs"] and m["spend"] / m["installs"] <= goal and bid < BID_CAP:
                new = min(BID_CAP, bid * 1.10)
                update, why = {"id": meta["keywordId"], "bidAmount": eur(new, currency)}, f"bid {bid:.2f} -> {new:.2f}: CPA under goal"
            elif not m["taps"] and m["impressions"] < 20 and bid < LOW_VOLUME_CAP:
                new = min(LOW_VOLUME_CAP, bid * 1.10)
                update, why = {"id": meta["keywordId"], "bidAmount": eur(new, currency)}, f"bid {bid:.2f} -> {new:.2f}: barely shown"
            if update:
                print(f"     -> {why}")
                bid_updates.setdefault(meta["adGroupId"], []).append(update)

        discovery = [ag for ag in adgroups.values() if ag.get("automatedKeywordsOptIn")]
        exact_groups = [ag for ag in adgroups.values() if not ag.get("automatedKeywordsOptIn")]
        new_exact, new_negatives = {}, {}
        if discovery and exact_groups:
            exact_group = exact_groups[0]
            targeted = {k["text"].lower() for k in client.get(
                f"/campaigns/{cid}/adgroups/{exact_group['id']}/targetingkeywords?limit=1000")}
            for row in report(client, cid, "searchterms", start, end):
                meta, m = row["metadata"], metrics(row["total"])
                term = (meta.get("searchTermText") or "").strip().lower()
                group = adgroups.get(meta.get("adGroupId"))
                if not term or not group or not group.get("automatedKeywordsOptIn"):
                    continue
                goal = money(group.get("cpaGoal")) or DEFAULT_CPA_GOAL
                if m["installs"] and term not in targeted:
                    print("   " + line(f"term '{term}'", m) + "  -> add as exact keyword")
                    new_exact.setdefault(exact_group["id"], []).append(
                        {"text": term, "matchType": "EXACT", "bidAmount": exact_group["defaultBidAmount"]})
                    new_negatives.setdefault(group["id"], []).append({"text": term, "matchType": "EXACT"})
                elif not m["installs"] and m["spend"] >= 2 * goal:
                    print("   " + line(f"term '{term}'", m) + "  -> exact negative")
                    new_negatives.setdefault(group["id"], []).append({"text": term, "matchType": "EXACT"})

        for agid, updates in bid_updates.items():
            changes += len(updates)
            if args.apply:
                status, result = client.call(f"/campaigns/{cid}/adgroups/{agid}/targetingkeywords/bulk", updates, "PUT")
                print(f"   updated {len(updates)} keyword(s): {status}" + ("" if status == 200 else f" {result}"))
        for agid, keywords in new_exact.items():
            changes += len(keywords)
            if args.apply:
                status, result = client.call(f"/campaigns/{cid}/adgroups/{agid}/targetingkeywords/bulk", keywords, "POST")
                print(f"   added {len(keywords)} exact keyword(s): {status}" + ("" if status == 200 else f" {result}"))
        for agid, negatives in new_negatives.items():
            changes += len(negatives)
            if args.apply:
                status, result = client.call(f"/campaigns/{cid}/adgroups/{agid}/negativekeywords/bulk", negatives, "POST")
                print(f"   added {len(negatives)} negative(s): {status}" + ("" if status == 200 else f" {result}"))
        print()

    print(f"{changes} change(s) {'made' if args.apply else 'proposed (dry run)'}.")


if __name__ == "__main__":
    main()
