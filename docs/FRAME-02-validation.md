# FRAME-02 — Capture and Spaces feasibility

Accepted on 2026-12-11 for the tested environment (owner MacBook Air M4). Implementation commit f17cae8.

Owner confirmed all ten requested manual checks, including fullscreen browser capture on the same Space and no unwanted ordinary Space switching. Runtime confirms build viability; separate Release, independent numerical pixel comparison, permission-denial and multi-display tests were not explicitly reported.

## Design

- One-shot ScreenCaptureKit capture via SCScreenshotManager.captureImage; no SCStream is created.
- Display selected from the cursor position at the menu action, then resolved by display ID.
- Own application excluded by process ID via SCContentFilter; fallback excludes enumerated own windows.
- Pixel dimensions derived from SCContentFilter.contentRect and pointPixelScale, not an assumed Retina factor. Verify image size against requested dimensions and independently against the display's current backing dimensions on the Mac.
- Cursor and audio disabled; no clipboard or disk writes.
- Screen recording permission requested only on capture; no Accessibility or notification permissions.
- Temporary single reusable nonactivating floating NSPanel, moveToActiveSpace + canJoinAllApplications. No application-wide activation on the success path. Fullscreen eligibility is controlled by macOS and must be verified.
- Closing the preview releases its retained image. Independent editing sessions and full editor design are intentionally deferred to FRAME-04.

## Owner test matrix

Before rebuilding, quit existing Frame instances via Quit Frame. Build and launch the same app path throughout permission testing; local ad-hoc signatures can cause macOS to request permission again after rebuilds.

| Test | Expected | Result |
| --- | --- | --- |
| Debug / Release build | Both succeed | Runtime verified; separate Release result not reported |
| First capture without permission | System permission request or explanatory alert; no crash | Pending |
| Allow permission, reopen if needed | Capture Screen opens preview | Pass (owner) |
| Denied permission | Helpful error, Frame stays running | Pending |
| Normal desktop | Preview on the current desktop above normal windows | Pass (owner) |
| Pixel dimensions | Preview label matches current display backing resolution | Image clarity confirmed; independent numerical comparison pending |
| Own window exclusion | With Settings or an old preview visible, new image excludes both | Pass (owner) |
| Cursor | Not included in image | Pass (owner) |
| Second desktop | Capture from another Space does not jump back to first | Pass (owner) |
| Fullscreen third-party app | Preview appears on fullscreen Space when permitted; document actual behavior and any jump | Pass (owner): same fullscreen Space |
| Close preview | App remains in menu bar; subsequent capture works | Pass (owner) |
| Repeated capture | No overlapping in-flight captures; preview reused | Repeat capture passed; simultaneous requests not separately reported |
| Multiple displays (if available) | Capture and preview use cursor's display | Pending |

Check screenshot dimensions independently by making a normal macOS full-screen screenshot (Cmd+Shift+3) on the same display, then checking Finder Get Info. Alternatively check the current backing resolution via system_profiler SPDisplaysDataType (scaled modes may require the first method). Do not assume physical panel native resolution equals backing resolution in scaled modes.

## Public API references

- https://developer.apple.com/documentation/screencapturekit/scscreenshotmanager
- https://developer.apple.com/documentation/screencapturekit/sccontentfilter
- https://developer.apple.com/documentation/appkit/nswindow/collectionbehavior-swift.struct/canjoinallapplications
- https://developer.apple.com/documentation/appkit/nswindow/collectionbehavior-swift.struct/movetoactivespace

Core capture and window feasibility accepted by owner. Retain unreported auxiliary cases for regression testing.
