#!/bin/bash
# TP5 part C: send 200 requests to /scoreboard and count the errors
ok=0; err=0
for i in $(seq 200); do
  if [ "$(curl -s -o /dev/null -w '%{http_code}' localhost:8080/scoreboard)" = 200 ]
  then ok=$((ok+1)); else err=$((err+1)); fi
done
echo "ok=$ok err=$err"
