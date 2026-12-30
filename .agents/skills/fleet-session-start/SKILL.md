---
name: fleet-session-start
description: Orient a Codex session in a /github fleet project by reconciling HANDOFF, Git, PCC tasks and decisions, and latest assessment data.
---

# Fleet session start

Use when the user asks to start, resume, or orient work in a `/github` fleet project.

Read `HANDOFF.md`, then inspect `git status` and recent commits. Resolve the current repository with `toolset-mcp.resolve_project`; use its ID to read open PCC tasks and decisions, and read the latest assessment if available. Do not write to PCC or trigger an assessment during orientation.

Report any disagreement between live data and local records. If toolset-mcp is unavailable, continue from local documents and say live fleet state was not checked. End by asking what work the user wants to do.
