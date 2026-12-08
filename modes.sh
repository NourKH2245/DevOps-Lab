#!/bin/bash
# TP5 part D: ask /version 20 times, count decay vs static (canary)
for i in $(seq 20); do
  curl -s localhost:8080/version | python3 -c "import sys,json; print(json.load(sys.stdin)['scoring_mode'])"
done | sort | uniq -c
