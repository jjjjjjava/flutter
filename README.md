# Windows pen sample test

This is a standalone Flutter app. It tests whichever Windows engine is used to build the app. It does not install an engine patch or require a physical pen. Use an interactive Windows 10 1809 or newer desktop, a recent Windows SDK, Visual Studio with the Flutter Windows build tools and Flutter with Dart 3.13.4 or newer.

1. Extract to a writable folder. Run **run.cmd** to build and open the app.
2. Click **Run both strokes** once and keep the app unobscured and in the foreground. Avoid moving the window or using another pen while capturing. The test uses the Windows synthetic pen API to trace two short curves inside the Flutter view. It checks the foreground window and target point before each injection.
3. The app shows the result directory. Its summary and CSVs stay local. Collect the engine revision separately using flutter --version. Repeat with a build of the candidate engine for a before/after comparison.

## Interpreting the output

The first stroke uses normal message handling. The second deliberately delays the test window by 45 ms every third in-contact update to encourage coalescing. Each stroke requests 120 moves with 4 ms sleeps. The scheduler determines actual timing. The test compares the contact positions returned by GetPointerPenInfoHistory with Dart Listener moves in client physical pixels. The history query runs in a subclass of the Flutter child window before Flutter handles the same message. Each batch contains the current point at index 0. Both CSVs record pressure for inspection. The automatic verdict compares positions and order. QPC ticks and Dart timestamps use different clocks.

| Output | Meaning |
|---|---|
| Only current points | All Dart positions match the latest points, with earlier samples absent. |
| All positions in order | The full history matches the Dart stream for this run. |
| No coalescing observed | The operating system provided no extra contact positions. Inconclusive. |
| Other mismatch | Inspect the two files. Do not attribute the result to history alone. |
| Incomplete stroke / No verdict | Capture or injection failed. |

## Recorded data

Open **report.html** locally to inspect the four recorded strokes. The two runs used Flutter 3.47.5 release on GitHub-hosted Windows Server 2025 runners. The CSVs in data/run-1 and data/run-2 retain only message and sample indices, counts, client positions and pressure. The source here uses the second workflow revision, which sorts example message indices numerically and adds a pressure check. Both runs used identical native and Dart input code.

For each stroke, compare the ordered triples (x_px, y_px, pressure) in the Dart CSV with the Win32 CSV filtered to newest_index = 0. All four reported Dart sequences match those latest samples exactly. The unfiltered Windows CSV is the expected stream, oldest first. A run with only single-sample messages is a control. The amount of coalescing depends on scheduling.

![Run 2, delayed stroke. Windows reported 120 samples and the Dart Listener received 32 moves.](pen-samples.png)

## GitHub Actions

To run this in your own repository, place the contents of this archive at the repository root and move [windows.yml](windows.yml) to `.github/workflows/windows.yml`. The workflow builds the probe with stock Flutter 3.47.5. It can be started via workflow_dispatch on the default branch, or by pushing to the codex/windows-pen-probe branch. For a local automatic run set PEN_PROBE_AUTORUN=1 before launching the release app. The app writes to probe-results in its working directory. A successful process exit means collection completed. Check the position comparisons separately.
