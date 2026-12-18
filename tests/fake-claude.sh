#!/usr/bin/env bash
# Fake `claude` CLI used by tests/smoke.sh. Mimics `claude -p ... <prompt>`.
set -euo pipefail
prompt="${!#}"

if [[ "$prompt" == *"ORCHESTRATOR CYCLE"* ]]; then
  n="$(jq -r '.cycles // 0' .hack/orchestrator.json)"
  if (( n >= 1 )); then
    jq -n '{phase:"demo", summary:"fake: demo ready", stop:true, actions:[]}' >.hack/next.json
    echo "CYCLE fake stop=true"
    exit 0
  fi
  jq -n '{phase:"discover", summary:"fake lead plan", stop:false, actions:[
    {role:"builder", prompt:"FAKE_BUILD: create built.txt and commit"},
    {role:"qa", prompt:"FAKE_QA: create qa.txt"}
  ]}' >.hack/next.json
  echo "CYCLE fake actions=2 stop=false"
elif [[ "$prompt" == *"FAKE_BUILD"* ]]; then
  echo "built by fake builder" >built.txt
  git add built.txt >/dev/null 2>&1 || true
  git commit -qm "feat: fake builder output" >/dev/null 2>&1 || true
  echo "STATUS: done"
elif [[ "$prompt" == *"FAKE_QA"* ]]; then
  echo "qa ok" >qa.txt
  echo "STATUS: done"
else
  echo "fake claude acknowledged"
fi
