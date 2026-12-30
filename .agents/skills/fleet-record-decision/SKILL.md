---
name: fleet-record-decision
description: Record an architectural decision consistently in a /github fleet project's DECISIONS.md and PCC decision log.
---

# Fleet decision record

Use when the user asks to record, formalize, or add an architectural decision.

Check existing local and PCC decisions first to avoid duplicates. Capture the context, decision, alternatives or trade-offs, and consequences in `DECISIONS.md`; accepted decisions are append-only and must not be deleted. Mirror the decision to PCC only when the user has authorized the write, using the project's canonical name and a dry run first unless the requested result is already unambiguous.

Report whether the local record and PCC were both updated or why one was not.
