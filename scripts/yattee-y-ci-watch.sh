#!/bin/bash
# Yattee Y: watch a TestFlight workflow run until every platform is uploaded.
#   scripts/yattee-y-ci-watch.sh [run id]      (default: the newest run)
# A job cancelled without ever getting a runner (no xcode-27 machine within 15 min) is rerun
# once; the second time, that platform and the ones after it build on this Mac instead
# (scripts/yattee-y-local-testflight.sh), with the same build number CI would use.
set -uo pipefail
R=yuwei-liang/yattee
DIR=$(cd "$(dirname "$0")" && pwd)
ID=${1:-$(gh run list -R $R --workflow yattee-y-testflight.yml -L 1 --json databaseId -q '.[0].databaseId')}
read -r NUM SHA < <(gh run view "$ID" -R $R --json number,headSha -q '"\(.number) \(.headSha)"')
BUILD=$((1000 + NUM))
echo "run $ID = build $BUILD"

wait_run() { until [ "$(gh run view "$ID" -R $R --json status -q .status)" = completed ]; do sleep 60; done; }
# job name -> how many attempts ended without a runner
starved() {
  local a n=$(gh run view "$ID" -R $R --json attempt -q .attempt)
  for a in $(seq 1 "$n"); do
    gh api "repos/$R/actions/runs/$ID/attempts/$a/jobs" \
      -q '.jobs[]|select(.conclusion=="cancelled" and .runner_name==null)|.name'
  done | sort | uniq -c
}

while :; do
  wait_run
  jobs=$(gh run view "$ID" -R $R --json jobs -q '.jobs[]|"\(.name) \(.conclusion)"')
  echo "$jobs"
  pending=$(echo "$jobs" | awk '$2!="success" && $2!="skipped"{print $1}')
  # skipped downstream of a cancelled job also still needs building
  if echo "$jobs" | grep -q cancelled; then
    pending=$(echo "$jobs" | awk '$2!="success"{print $1}')
  fi
  [ -z "$pending" ] && { echo "all uploaded"; exit 0; }
  if echo "$jobs" | grep -q failure; then echo "a job failed (not a runner problem); stopping"; exit 1; fi
  if starved | awk '$1>=2{f=1} END{exit !f}'; then
    for p in ios macos tvos; do
      echo "$pending" | grep -qx "$p" || continue
      echo "== local $p"
      "$DIR/yattee-y-local-testflight.sh" "$p" "$BUILD" "$SHA" || exit 1
    done
    echo "all uploaded (local fallback)"
    exit 0
  fi
  echo "rerunning"
  gh run rerun "$ID" -R $R --failed
  sleep 30
done
