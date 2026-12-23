#!/bin/zsh
# Measures what an idle Tide costs: average CPU over a minute, and memory at the end.
# Usage: scripts/measure.sh [settings-folder]. Uses a throwaway folder when none is given.
set -e
app=${0:A:h:h}/build/Tide.app/Contents/MacOS/Tide
export TIDE_HOME=${1:-$(mktemp -d)}
"$app" & pid=$!
trap 'kill $pid 2>/dev/null' EXIT
cpu() { ps -o cputime= -p $pid | awk -F'[:.]' '{ print $1 * 60 + $2 + $3 / 100 }' }
sleep 5
start=$(cpu)
sleep 60
end=$(cpu)
echo "CPU: $(( (end - start) / 60 * 100 ))% of one core"
footprint $pid 2>/dev/null | grep -m1 -i footprint
