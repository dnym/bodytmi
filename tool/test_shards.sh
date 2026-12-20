#!/bin/sh
# Runs test/all_tests.dart as N parallel shards; prints each failing shard's
# output and exits non-zero when any shard fails.
set -u
shards="${1:-8}"
dart="${DART:-dart}"
logs="$(mktemp -d)"
i=0
while [ "$i" -lt "$shards" ]; do
  (
    BODYTMI_TEST_SHARD="$i" "$dart" --suppress-analytics test \
      test/all_tests.dart --total-shards "$shards" --shard-index "$i" \
      > "$logs/$i.log" 2>&1
    echo "$?" > "$logs/$i.rc"
  ) &
  i=$((i + 1))
done
wait
failed=0
passed=0
i=0
while [ "$i" -lt "$shards" ]; do
  if [ "$(cat "$logs/$i.rc" 2>/dev/null)" = "0" ]; then
    n="$(grep -a -o '+[0-9]*: All tests passed' "$logs/$i.log" | tail -1 | tr -dc '0-9')"
    passed=$((passed + ${n:-0}))
  else
    failed=1
    echo "---- shard $i failed ----"
    grep -a -A12 '\[E\]' "$logs/$i.log" || tail -30 "$logs/$i.log"
  fi
  i=$((i + 1))
done
rm -rf "$logs"
if [ "$failed" = "0" ]; then
  echo "All $passed tests passed in $shards shards."
fi
exit "$failed"
