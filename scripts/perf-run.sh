#!/bin/zsh
# Performance baseline, XCTest metrics (docs/specs/swiftui-review-round1.md, step 0.5).
# usage: scripts/perf-run.sh <label> [simulator udid] [runs]
# Erases and boots the simulator, builds Debug with -O into build/perf/dd, runs PerformanceTests <runs> times and
# writes docs/perf/round1/<label>.json. Needs an unlocked Mac (UI tests hang while the screen is locked).
set -euo pipefail
label=${1:?label}
udid=${2:-60155754-FA11-4D7F-ACF9-F962AD4A55E8}   # iPad Pro 11-inch (M5), iPadOS 27.2
runs=${3:-3}
root=${0:A:h:h}
out=$root/build/perf/$label
mkdir -p $out $root/docs/perf/round1
cd $root

xcrun simctl shutdown $udid 2>/dev/null || true
xcrun simctl erase $udid
xcrun simctl boot $udid
xcrun simctl bootstatus $udid -b >/dev/null
xcrun simctl status_bar $udid override --time 9:41 --batteryState charged --batteryLevel 100

timeout -s KILL 1800 xcodebuild build-for-testing -project KinoPubAppleClient.xcodeproj -scheme KinoPubAppleClient \
  -destination id=$udid -derivedDataPath build/perf/dd SWIFT_OPTIMIZATION_LEVEL=-O > $out/build.log 2>&1
if grep -E -- '-module-name (KinoPubUI|KinoPubKit|KinoPubBackend|KinoPubLogging) .*-Onone' $out/build.log >/dev/null; then
  echo "a package was built with -Onone: see $out/build.log" >&2; exit 1
fi

for r in $(seq 1 $runs); do
  rm -rf $out/run$r.xcresult
  TEST_RUNNER_PERF_RUN=1 timeout -s KILL 3600 xcodebuild test-without-building -project KinoPubAppleClient.xcodeproj \
    -scheme KinoPubAppleClient -destination id=$udid -derivedDataPath build/perf/dd -parallel-testing-enabled NO \
    -only-testing:KinoPubAppleClientUITests/PerformanceTests -resultBundlePath $out/run$r.xcresult > $out/run$r.log 2>&1 || true
  xcrun xcresulttool get test-results summary --path $out/run$r.xcresult > $out/run$r-summary.json
  xcrun xcresulttool get test-results metrics --path $out/run$r.xcresult > $out/run$r-metrics.json
  python3 -c "import json,sys; d=json.load(open('$out/run$r-summary.json')); print('run $r:', d['result'], d['passedTests'], '/', d['totalTestCount'], 'skipped', d['skippedTests'])"
done

python3 - $out $runs $root/docs/perf/round1/$label.json <<'PY'
import json, sys
out, runs, dest = sys.argv[1], int(sys.argv[2]), sys.argv[3]
json.dump({"runs": [json.load(open(f"{out}/run{r}-metrics.json")) for r in range(1, runs + 1)]}, open(dest, "w"), indent=1)
print("wrote", dest)
PY
