# Round 1 performance: before vs after the SwiftUI review (20.12.2026)

- **before** — `d200d78`, the last commit before step H, with the perf tooling and the fixed `testTitleOpen` applied
  (test code only). **after** — `develop` with steps H, A, C, I, D, B, G.
- iPad Pro 11 (M5) simulator, iPadOS 27.2, erased before each label; Debug with `-O`; `scripts/perf-run.sh <label>`,
  3 runs × 5 iterations; `-fixtureScale 20`, offline fixtures. Table: `swift scripts/perf-compare.swift before.json
  after.json` — median [min–max]; a change counts when it is over 10 % and the ranges do not overlap.
- A simulator on a laptop: absolute numbers are not device numbers, only the comparison is meaningful.

| Test | Metric | Unit | before | after | Δ median | Verdict |
|---|---|---|---|---|---|---|
| testDownloadsIdle() | Absolute Memory Physical (kinopub) | kB | 116526 [100305–120212] | 100436 [99716–118459] | -13.8% | noise |
| testDownloadsIdle() | CPU Cycles (kinopub) | kC | 1559372 [1356266–1612010] | 1178066 [893788–1256156] | -24.5% | faster / less |
| testDownloadsIdle() | CPU Instructions Retired (kinopub) | kI | 1911587 [1890305–1949073] | 1005811 [904072–1114813] | -47.4% | faster / less |
| testDownloadsIdle() | CPU Time (kinopub) | s | 0.756 [0.556–0.812] | 0.602 [0.284–0.654] | -20.4% | noise |
| testDownloadsIdle() | Memory Peak Physical (kinopub) | kB | 116542 [100305–120245] | 100436 [99748–118492] | -13.8% | noise |
| testDownloadsIdle() | Memory Physical (kinopub) | kB | 32.8 [-65.5–16138] | 0 [-49.2–7455] | -100.0% | noise |
| testHomeScroll() | Duration (Scroll_DraggingAndDeceleration) | s | 1.12 [1.08–1.15] | 1.12 [1.1–1.15] | +0.0% | noise |
| testLaunch() | Duration (ApplicationFirstFramePresentationResponsive) | s | 2.93 [2.89–3.08] | 2.91 [2.89–3.03] | -0.4% | noise |
| testLaunch() | Duration (home.firstShelves) | s | 2.04 [1.99–2.15] | 2.02 [2–2.04] | -0.8% | noise |
| testTitleOpen() | CPU Cycles (kinopub) | kC | 2525384 [2483578–3018424] | 2476065 [2434662–2537175] | -2.0% | noise |
| testTitleOpen() | CPU Instructions Retired (kinopub) | kI | 5882156 [5841288–7032683] | 5760335 [5729713–5877261] | -2.1% | noise |
| testTitleOpen() | CPU Time (kinopub) | s | 0.694 [0.663–0.794] | 0.682 [0.659–0.705] | -1.7% | noise |
| testTitleOpen() | Duration (title.open) | s | 0.0567 [0.0526–0.0711] | 0.0568 [0.053–0.0713] | +0.2% | noise |

## Reading

- **Downloads with a moving download, 15 s idle (step G):** CPU instructions −47 %, cycles −25 %, ranges apart —
  the library is no longer regrouped on every progress tick. CPU time and memory also fell, but within noise.
- **Launch, first shelves, Home scroll, title open:** no change (within ±2 %). Steps H, A, C, I, D, B did not make
  them slower; they were not expected to make them faster.
- Not measured: scroll hitch ratio (the simulator reports only the scroll duration), traces of push / pop and tab
  switches (`scripts/perf-trace.sh`, optional).
