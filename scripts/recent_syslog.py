"""Print entries in a rolling 24-hour window from syslog text files (Python 3.7+)."""
import gzip
import re
import sys
from datetime import datetime, timedelta, timezone
from pathlib import Path

LEGACY = re.compile(r"^([A-Z][a-z]{2}\s+\d{1,2}\s+\d{2}:\d{2}:\d{2})\s")


def timestamp(line, now):
    match = LEGACY.match(line)
    if match:
        local_now = now.astimezone()
        for year in (local_now.year, local_now.year - 1):
            try:
                stamp = datetime.strptime(f"{year} {match[1]}", "%Y %b %d %H:%M:%S")
            except ValueError:
                continue
            if stamp.astimezone() <= now:
                return stamp.astimezone()
        raise ValueError("invalid syslog timestamp")
    token = line.split(maxsplit=1)[0]
    if token.endswith("Z"):
        token = token[:-1] + "+00:00"
    return datetime.fromisoformat(token).astimezone()


def read_recent(base, now):
    cutoff = now - timedelta(hours=24)
    # Include numbered rotations so a rotation during the window does not hide logins.
    rotations = []
    for path in base.parent.glob(base.name + ".*"):
        suffix = path.name[len(base.name) + 1:].split(".")
        if suffix[0].isdigit() and suffix[1:] in ([], ["gz"]):
            if path.stat().st_mtime >= cutoff.timestamp():
                rotations.append((int(suffix[0]), path))
    for path in [p for _, p in sorted(rotations, reverse=True)] + [base]:
        opener = gzip.open if path.suffix == ".gz" else open
        with opener(path, "rt", encoding="utf-8", errors="replace") as stream:
            for line in stream:
                if not line.strip():
                    continue
                if cutoff <= timestamp(line, now) <= now:
                    sys.stdout.write(line)


if __name__ == "__main__":
    try:
        read_recent(Path(sys.argv[1]), datetime.now(timezone.utc))
    except (OSError, EOFError, ValueError) as error:
        sys.exit(f"Unable to read a complete time window from {sys.argv[1]}: {error}")
