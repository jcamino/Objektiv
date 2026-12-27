#!/bin/bash
# usage: requeue-all.sh <run id> <max requeues>
# Like requeue.sh, but a failed test does not stop it. Requeues the run while
# GitHub drops jobs for lack of a machine, and returns once every job has really
# run, with the result each one had.
run=$1; left=$2
declare -A ran
jobs() { gh run view "$run" --repo jcamino/Objektiv --json status,jobs --jq '.status, (.jobs[] | "\(.name)|\(.databaseId)|\(.conclusion)")' 2>/dev/null; }
while :; do
  now=$(jobs) || { sleep 60; continue; }
  missing=
  while IFS='|' read -r name id conclusion; do
    case $conclusion in success|failure) ran[$name]="$conclusion (job $id)";; esac
    [ -n "${ran[$name]:-}" ] || missing="$missing $name;"
  done < <(tail -n +2 <<<"$now")
  if [ -z "$missing" ]; then
    echo "every job has run"
    for name in "${!ran[@]}"; do echo "$name: ${ran[$name]}"; done
    exit 0
  fi
  if [ "$(head -1 <<<"$now")" = completed ]; then
    [ "$left" -gt 0 ] || { echo "no requeues left, never ran:$missing"; exit 2; }
    left=$((left - 1))
    echo "$(date -u +%H:%M) requeue, $left left, still to run:$missing"
    gh run rerun "$run" --repo jcamino/Objektiv --failed 2>&1
    sleep 30
  fi
  sleep 30
done
