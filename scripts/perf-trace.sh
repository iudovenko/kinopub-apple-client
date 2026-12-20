#!/bin/zsh
# Performance baseline, SwiftUI body-update counts (docs/specs/swiftui-review-round1.md, step 0.5).
# usage: scripts/perf-trace.sh <label> <scenario: testPushPop|testTabSwitch|testDownloadsIdle> [udid] [n]
# Reuses build/perf/dd from perf-run.sh. For each of n runs: starts the scenario test, attaches Instruments' SwiftUI
# template (+ os_signpost for downloads.regroup) to the app once the test says `ready`, creates `go`, stops the
# recording at `done`. Summaries go to build/perf/<label>/<scenario>-<i>.txt; counts to docs/perf/round1/.
set -uo pipefail
label=${1:?label}; scenario=${2:?scenario}
udid=${3:-60155754-FA11-4D7F-ACF9-F962AD4A55E8}
n=${4:-3}
root=${0:A:h:h}
out=$root/build/perf/$label
mkdir -p $out
cd $root

for i in $(seq 1 $n); do
  flags=$out/flags-$scenario-$i
  rm -rf $flags $out/$scenario-$i.trace $out/$scenario-$i.xcresult; mkdir -p $flags
  TEST_RUNNER_PERF_TRACE=$flags timeout -s KILL 900 xcodebuild test-without-building -project KinoPubAppleClient.xcodeproj \
    -scheme KinoPubAppleClient -destination id=$udid -derivedDataPath build/perf/dd -parallel-testing-enabled NO \
    -only-testing:KinoPubAppleClientUITests/PerfTraceScenarios/$scenario -resultBundlePath $out/$scenario-$i.xcresult \
    > $out/$scenario-$i.log 2>&1 &
  test_pid=$!
  for _ in $(seq 1 600); do [[ -e $flags/ready ]] && break; sleep 0.2; done
  [[ -e $flags/ready ]] || { echo "run $i: the test never got ready" >&2; kill $test_pid; continue; }
  pid=$(pgrep -f "$udid/data/Containers/Bundle/Application/.*/KinoPub.app/KinoPub" | head -1)
  xcrun xctrace record --template SwiftUI --instrument os_signpost --device $udid --attach $pid --no-prompt \
    --time-limit 180s --output $out/$scenario-$i.trace > $out/$scenario-$i.xctrace.log 2>&1 &
  trace_pid=$!
  sleep 6   # the recording starts a few seconds after attaching
  touch $flags/go
  for _ in $(seq 1 900); do [[ -e $flags/done ]] && break; sleep 0.2; done
  sleep 1
  kill -INT $trace_pid; wait $trace_pid
  wait $test_pid
  xcrun xctrace export --input $out/$scenario-$i.trace --toc > $out/$scenario-$i.toc.xml 2>/dev/null
  echo "run $i: $(ls -d $out/$scenario-$i.trace 2>/dev/null || echo 'no trace')"
done
echo "Read the counts with: xcrun xctrace export --input <trace> --toc (find the SwiftUI updates table), then"
echo "xcrun xctrace export --input <trace> --xpath '/trace-toc/run[1]/data/table[@schema=\"<schema>\"]'"
