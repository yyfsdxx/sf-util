#!/usr/bin/env bash
# 件数測定用の Apex スクリプトを「REMAINING=0」が出るまで繰り返し実行する
#   bash scripts/juj-csv/tools/vol_loop.sh <alias> scripts/juj-csv/apex/vol/juj_csv_vol_setup.apex
set -u
ORG="$1"; FILE="$2"; MAX="${3:-100}"
for i in $(seq 1 "$MAX"); do
  OUT=$(sf apex run --file "$FILE" --target-org "$ORG" 2>&1)
  LINE=$(echo "$OUT" | grep -o 'USER_DEBUG.*REMAINING=.*' | tail -1)
  echo "[$i] ${LINE:-$OUT}"
  if ! echo "$OUT" | grep -q 'REMAINING='; then echo "エラーのため中断"; exit 1; fi
  if echo "$OUT" | grep -q 'REMAINING=0'; then echo "完了"; exit 0; fi
done
echo "上限 $MAX 回に達しました"; exit 1
