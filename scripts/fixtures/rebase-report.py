"""Moves every timestamp of a seat report so that its newest life sign is now; durations then read as in the report."""
import datetime as dt
import json
import sys

FORMAT = "%Y-%m-%dT%H:%M:%SZ"
report = json.load(open(sys.argv[1]))
newest = max(seat["lastSign"] for seat in report["seats"] if "lastSign" in seat)
shift = dt.datetime.now(dt.timezone.utc).replace(tzinfo=None) - dt.datetime.strptime(newest, FORMAT)


def rebase(value):
    for key, item in value.items():
        if isinstance(item, dict):
            rebase(item)
        elif key in ("since", "lastSign", "deadline", "waitingSince"):
            value[key] = (dt.datetime.strptime(item, FORMAT) + shift).strftime(FORMAT)


for seat in report["seats"]:
    rebase(seat)
json.dump(report, open(sys.argv[2], "w"), ensure_ascii=False)
