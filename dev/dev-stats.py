#!/usr/bin/env python3
# [rice-recovery] GitHub stats for the desktop dev card (DevStats.qml), via the gh CLI.
# One GraphQL query: contribution calendar (last 17 weeks), open PRs you wrote, PRs waiting on
# your review, and the CI state of the latest commit on your most recently pushed repos.
# Prints one JSON object and always exits 0.
# Source of truth: ~/.local/share/ii-overlay/dev/dev-stats.py
import json
import shutil
import subprocess
import sys
import time

WEEKS = 17
REPOS = 6

QUERY = """
query($repos: Int!) {
  viewer {
    login
    contributionsCollection {
      contributionCalendar {
        totalContributions
        weeks { contributionDays { contributionCount date weekday } }
      }
    }
    repositories(first: $repos, orderBy: {field: PUSHED_AT, direction: DESC}, ownerAffiliations: [OWNER, ORGANIZATION_MEMBER], isArchived: false) {
      nodes {
        nameWithOwner
        url
        pushedAt
        defaultBranchRef {
          target {
            ... on Commit {
              statusCheckRollup { state }
              checkSuites(last: 1) { nodes { url } }
            }
          }
        }
      }
    }
  }
  authored: search(query: "is:pr is:open author:@me archived:false", type: ISSUE, first: 5) {
    issueCount
    nodes { ... on PullRequest { title url repository { nameWithOwner } } }
  }
  reviews: search(query: "is:pr is:open review-requested:@me archived:false", type: ISSUE, first: 5) {
    issueCount
    nodes { ... on PullRequest { title url repository { nameWithOwner } } }
  }
}
"""


def out(obj):
    print(json.dumps(obj))
    sys.exit(0)


def main():
    gh = shutil.which("gh")
    if not gh:
        out({"ok": False, "error": "gh isn't installed"})
    try:
        proc = subprocess.run([gh, "api", "graphql", "-f", f"query={QUERY}", "-F", f"repos={REPOS}"],
                              capture_output=True, text=True, timeout=40)
    except subprocess.TimeoutExpired:
        out({"ok": False, "error": "GitHub didn't answer in time"})
    if proc.returncode != 0:
        out({"ok": False, "error": (proc.stderr or proc.stdout).strip().splitlines()[-1] if (proc.stderr or proc.stdout).strip() else "gh failed"})
    data = json.loads(proc.stdout).get("data") or {}
    viewer = data.get("viewer") or {}

    cal = (viewer.get("contributionsCollection") or {}).get("contributionCalendar") or {}
    weeks = [[d["contributionCount"] for d in w["contributionDays"]] for w in (cal.get("weeks") or [])][-WEEKS:]
    # the first week may start mid-week; pad it so rows line up with weekdays
    if weeks and len(weeks[0]) < 7:
        weeks[0] = [-1] * (7 - len(weeks[0])) + weeks[0]
    flat = [c for w in weeks for c in w if c >= 0]
    peak = max(flat) if flat else 0
    today = weeks[-1][-1] if weeks and weeks[-1] else 0

    # current streak: consecutive days with contributions, ending today (or yesterday)
    days = [c for w in (cal.get("weeks") or []) for c in [d["contributionCount"] for d in w["contributionDays"]]]
    streak = 0
    for i, c in enumerate(reversed(days)):
        if c > 0:
            streak += 1
        elif i == 0:
            continue  # nothing yet today doesn't break it
        else:
            break

    repos = []
    for r in (viewer.get("repositories") or {}).get("nodes") or []:
        target = ((r.get("defaultBranchRef") or {}).get("target")) or {}
        rollup = (target.get("statusCheckRollup") or {}).get("state")
        suites = ((target.get("checkSuites") or {}).get("nodes")) or []
        repos.append({
            "name": r["nameWithOwner"].split("/", 1)[-1],
            "full": r["nameWithOwner"],
            "url": r["url"],
            "ci": (rollup or "NONE").upper(),
            "ciUrl": (r["url"] + "/actions") if rollup else r["url"],
            "pushedAt": r.get("pushedAt"),
        })

    def prs(block):
        block = data.get(block) or {}
        return {
            "count": block.get("issueCount", 0),
            "items": [{"title": n.get("title", ""), "url": n.get("url", ""), "repo": (n.get("repository") or {}).get("nameWithOwner", "")}
                      for n in (block.get("nodes") or []) if n],
        }

    out({
        "ok": True,
        "login": viewer.get("login", ""),
        "total": cal.get("totalContributions", 0),
        "weeks": weeks,
        "peak": peak,
        "today": today,
        "streak": streak,
        "repos": repos,
        "authored": prs("authored"),
        "reviews": prs("reviews"),
        "at": int(time.time()),
    })


if __name__ == "__main__":
    main()
