"""Weekly Apple Ads optimizer: report the last 14 days and tune keywords toward the CPA goal.

Dry run by default; pass --apply to make the changes. Only touches enabled campaigns whose name
starts with --prefix (default "US - "). It changes keyword bids, pauses keywords, adds exact
keywords and negatives. It never changes budgets, campaign status or creates campaigns: those
stay a person's decision.

Rules, per keyword, over the lookback window (CPA goal = the ad group's cpaCap, else DEFAULT_CPA_GOAL):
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
from asa import Client, equals  # noqa: E402

BID_FLOOR = 0.40
BID_CAP = 2.00
LOW_VOLUME_CAP = 1.60
DEFAULT_CPA_GOAL = 4.00  # about $4.50, for ad groups without a cpaCap of their own


def money(value):
    return float(value["amount"]) if value else 0.0


def eur(amount, currency):
    return {"amount": f"{amount:.2f}", "currency": currency}


def cpa_goal(adgroup):
    # cpaCap is the ad group's CPA goal. Apple marks it deprecated but still returns it.
    return money((adgroup.get("cpaCap") or {}).get("value")) or DEFAULT_CPA_GOAL


def report(client, campaign_id, kind, start, end):
    body = {"filters": [equals("campaignId", campaign_id)],
            "timeRange": {"start": str(start), "end": str(end), "timeZone": "ORTZ"},
            "sorting": [{"field": "localSpend", "order": "DESC"}]}
    if kind == "keywords":
        body["options"] = {"includeRows": ["EMPTY_METRICS"]}  # keywords never shown need a higher bid
    return client.query(f"/reports/apps/{kind}", **body)


def metrics(total):
    # A keyword with no activity has no counts at all.
    return {"impressions": total.get("impressions") or 0, "taps": total.get("taps") or 0,
            "installs": total.get("totalInstalls") or 0, "spend": money(total.get("localSpend"))}


def send(client, path, items, what):
    done, errors = client.bulk(path, items)
    print(f"   {what}: {done} of {len(items)} done")
    for error in errors:
        print(f"     failed: {error}")
    return done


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
    for campaign in client.query("/campaigns"):
        if not campaign["name"].startswith(args.prefix):
            continue
        cid = campaign["id"]
        budget = campaign["dailyBudget"]["value"]
        currency = budget["currency"]
        adgroups = {ag["id"]: ag for ag in client.query("/adgroups", filters=[equals("campaignId", cid)])}
        keyword_rows = report(client, cid, "keywords", start, end)
        totals = {"impressions": 0, "taps": 0, "installs": 0, "spend": 0.0}
        for row in keyword_rows:
            for key, value in metrics(row["totalMetrics"]).items():
                totals[key] += value
        print(f"== {campaign['name']} ({campaign['status']}, daily cap "
              f"{budget['amount']} {currency})")
        print("   " + line("keywords total", totals))
        if campaign["status"] != "ENABLED" and not args.include_paused:
            print("   paused: report only, no changes\n")
            continue

        bid_updates = []
        for row in keyword_rows:
            meta, m = row["metadata"], metrics(row["totalMetrics"])
            if meta.get("status") != "ENABLED" or meta.get("deleted"):
                continue
            adgroup = adgroups.get(meta["adGroupId"])
            if not adgroup:
                continue
            goal = cpa_goal(adgroup)
            bid = money(meta.get("bid") or adgroup["bidStrategy"]["bid"])  # no bid of its own: the ad group's
            name = f"{meta['text']} [{meta['matchType'].lower()}]"
            print("   " + line(name, m) + f"  bid {bid:.2f}")
            update = None
            if not m["installs"] and m["spend"] >= 3 * goal:
                update, why = {"id": meta["id"], "status": "PAUSED"}, "pause: no installs, spend >= 3x goal"
            elif m["installs"] and m["spend"] / m["installs"] > 1.5 * goal and bid > BID_FLOOR:
                new = max(BID_FLOOR, bid * 0.85)
                update, why = {"id": meta["id"], "bid": eur(new, currency)}, f"bid {bid:.2f} -> {new:.2f}: CPA over goal"
            elif m["installs"] and m["spend"] / m["installs"] <= goal and bid < BID_CAP:
                new = min(BID_CAP, bid * 1.10)
                update, why = {"id": meta["id"], "bid": eur(new, currency)}, f"bid {bid:.2f} -> {new:.2f}: CPA under goal"
            elif not m["taps"] and m["impressions"] < 20 and bid < LOW_VOLUME_CAP:
                new = min(LOW_VOLUME_CAP, bid * 1.10)
                update, why = {"id": meta["id"], "bid": eur(new, currency)}, f"bid {bid:.2f} -> {new:.2f}: barely shown"
            if update:
                print(f"     -> {why}")
                bid_updates.append(update)

        discovery = [ag for ag in adgroups.values() if ag.get("automatedKeywordsOptIn")]
        exact_groups = [ag for ag in adgroups.values() if not ag.get("automatedKeywordsOptIn")]
        new_exact, new_negatives = [], []
        if discovery and exact_groups:
            exact_group = exact_groups[0]
            targeted = {k["text"].lower() for k in client.query(
                "/keywords", filters=[equals("adGroupId", exact_group["id"])])}
            for row in report(client, cid, "searchterms", start, end):
                meta, m = row["metadata"], metrics(row["totalMetrics"])
                term = (meta.get("searchTermText") or "").strip().lower()
                group = adgroups.get(meta.get("adGroupId"))
                if not term or not group or not group.get("automatedKeywordsOptIn"):
                    continue
                goal = cpa_goal(group)
                if m["installs"] and term not in targeted:
                    print("   " + line(f"term '{term}'", m) + "  -> add as exact keyword")
                    new_exact.append({"adGroupId": exact_group["id"], "text": term, "matchType": "EXACT",
                                      "bid": exact_group["bidStrategy"]["bid"]})
                    new_negatives.append({"adGroupId": group["id"], "text": term, "matchType": "EXACT"})
                elif not m["installs"] and m["spend"] >= 2 * goal:
                    print("   " + line(f"term '{term}'", m) + "  -> exact negative")
                    new_negatives.append({"adGroupId": group["id"], "text": term, "matchType": "EXACT"})

        for path, items, what in (("/keywords/bulk-update", bid_updates, "update keywords"),
                                  ("/keywords/bulk-create", new_exact, "add exact keywords"),
                                  ("/negative-keywords/bulk-create", new_negatives, "add negatives")):
            if args.apply and items:
                changes += send(client, path, items, what)
            else:
                changes += len(items)
        print()

    print(f"{changes} change(s) {'made' if args.apply else 'proposed (dry run)'}.")


if __name__ == "__main__":
    main()
