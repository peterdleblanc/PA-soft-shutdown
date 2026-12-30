---
name: fleet-session-handoff
description: Close a /github fleet work session by verifying changes, updating the established handoff records, and preparing a user-approved commit and push.
---

# Fleet session handoff

Use when the user asks to end, wrap up, or hand off a session.

First inspect the working tree and run the repository test gate. Update only the established records: keep `HANDOFF.md` a concise rolling three-session window, move durable session detail to `HANDOFF_HISTORY.md`, and record explicitly delegated work in `AGENT_RUNS.md`. Keep roadmap and PCC tickets in agreement when the completed work corresponds to a checkbox.

Do not commit, push, complete a PCC task, or change remote state unless the user has authorized that action. Report verification performed and anything left unverified.
