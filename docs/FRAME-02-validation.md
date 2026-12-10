# FRAME-02 — Capture and Spaces feasibility

Candidate implementation; physical-device verification pending.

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
| Debug / Release build | Both succeed | Pending |
| First capture without permission | System permission request or explanatory alert; no crash | Pending |
| Allow permission, reopen if needed | Capture Screen opens preview | Pending |
| Denied permission | Helpful error, Frame stays running | Pending |
| Normal desktop | Preview on the current desktop above normal windows | Pending |
| Pixel dimensions | Preview label matches current display backing resolution | Pending |
| Own window exclusion | With Settings or an old preview visible, new image excludes both | Pending |
| Cursor | Not included in image | Pending |
| Second desktop | Capture from another Space does not jump back to first | Pending |
| Fullscreen third-party app | Preview appears on fullscreen Space when permitted; document actual behavior and any jump | Pending |
| Close preview | App remains in menu bar; subsequent capture works | Pending |
| Repeated capture | No overlapping in-flight captures; preview reused | Pending |
| Multiple displays (if available) | Capture and preview use cursor's display | Pending |

Check screenshot dimensions independently by making a normal macOS full-screen screenshot (Cmd+Shift+3) on the same display, then checking Finder Get Info. Alternatively check the current backing resolution via system_profiler SPDisplaysDataType (scaled modes may require the first method). Do not assume physical panel native resolution equals backing resolution in scaled modes.

## Public API references

- https://developer.apple.com/documentation/screencapturekit/scscreenshotmanager
- https://developer.apple.com/documentation/screencapturekit/sccontentfilter
- https://developer.apple.com/documentation/appkit/nswindow/collectionbehavior-swift.struct/canjoinallapplications
- https://developer.apple.com/documentation/appkit/nswindow/collectionbehavior-swift.struct/movetoactivespace

Do not proceed to FRAME-03 until capture and window feasibility are demonstrated and actual fullscreen behavior is documented.
