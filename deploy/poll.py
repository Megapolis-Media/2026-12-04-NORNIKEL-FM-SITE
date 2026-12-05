#!/usr/bin/env python3
"""Read the public GitHub run state and deploy only after production approval."""

import json
from pathlib import Path
import re
import subprocess
import sys
from urllib.request import Request, urlopen

REPOSITORY = "Megapolis-Media/2026-12-04-NORNIKEL-FM-SITE"
API = f"https://api.github.com/repos/{REPOSITORY}"
WORKFLOW = ".github/workflows/deploy-production.yml"
JOB = "Publish Nornickel FM"
APPROVAL_STEP = "Authorize server deployment"
RELEASE_MARKER = Path("/srv/nornickel-fm/.release")


def api(path):
    request = Request(API + path, headers={"Accept": "application/vnd.github+json"})
    with urlopen(request, timeout=12) as response:
        return json.load(response)


def matches(run):
    return (
        run.get("status") == "in_progress"
        and run.get("head_branch") == "master"
        and run.get("event") in {"push", "workflow_dispatch"}
        and run.get("path", "").split("@", 1)[0] == WORKFLOW
        and (run.get("head_repository") or {}).get("full_name") == REPOSITORY
        and re.fullmatch(r"[a-f0-9]{40}", run.get("head_sha") or "") is not None
        and isinstance(run.get("id"), int)
        and run["id"] > 0
        and isinstance(run.get("run_attempt"), int)
        and run["run_attempt"] > 0
    )


def approved(run):
    jobs = api(f"/actions/runs/{run['id']}/attempts/{run['run_attempt']}/jobs")["jobs"]
    return any(
        job["name"] == JOB
        and job["status"] == "in_progress"
        and any(
            step["name"] == APPROVAL_STEP
            and step["status"] == "completed"
            and step["conclusion"] == "success"
            for step in (job.get("steps") or [])
        )
        for job in jobs
    )


def verify(revision, run_id, attempt):
    if not run_id.isascii() or not run_id.isdigit() or not attempt.isascii() or not attempt.isdigit():
        return False
    run = api(f"/actions/runs/{run_id}")
    return (
        matches(run)
        and run["head_sha"] == revision
        and run["id"] == int(run_id)
        and run["run_attempt"] == int(attempt)
        and approved(run)
    )


def poll():
    runs = api("/actions/workflows/deploy-production.yml/runs?branch=master&status=in_progress&per_page=5")
    current = RELEASE_MARKER.read_text().strip() if RELEASE_MARKER.exists() else None
    for run in runs["workflow_runs"]:
        if not matches(run) or run["head_sha"] == current or not approved(run):
            continue
        revision, run_id, attempt = run["head_sha"], run["id"], run["run_attempt"]
        print(f"GitHub approved {revision} in run {run_id}, attempt {attempt}.", flush=True)
        subprocess.run(["/usr/local/sbin/nornickel-fm-deploy", revision, str(run_id), str(attempt)], check=True)
        return


if __name__ == "__main__":
    if len(sys.argv) == 1:
        poll()
    elif len(sys.argv) == 5 and sys.argv[1] == "--check":
        if not verify(*sys.argv[2:]):
            raise SystemExit("The approved production job is no longer active.")
    else:
        raise SystemExit("Unexpected deployment poll arguments.")
