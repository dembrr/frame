# Frame development rules

Read SPEC.md, ROADMAP.md, AGENTS.md and relevant source before making changes. If SPEC.md is missing, obtain the original from the owner before proceeding to a new stage.

- Work on one approved stage at a time; never implement future stages in advance.
- Preserve product requirements, public macOS APIs, Swift 6 strict concurrency and the native modular-monolith architecture.
- Avoid unrelated refactoring, unnecessary abstractions, dependencies, hardcoded machine paths, private APIs and unnecessary permissions.
- Keep UI in English. Do not add nonfunctional controls.
- Run relevant build and test checks; report actual results and manual verification limitations.
- Update ROADMAP.md before final staged review. Review changed files, git diff, git diff --cached and whitespace checks; exclude artifacts and secrets.
- Commit only stage-related files once checks succeed. For direct ChatGPT/GitHub development, an unverified candidate commit may be published on the dedicated development branch for owner testing; never represent it as accepted.
- Do not push without the owner's authorization. Never begin the next stage before owner acceptance.
- Keep reports concise: task, status, changes, checks, manual verification, limitations, commit and next task.
