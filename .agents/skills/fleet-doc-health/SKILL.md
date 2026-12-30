---
name: fleet-doc-health
description: Review the documentation health of a /github fleet project using its framework records, PCC, and existing ProjectAssessment results without triggering a new assessment.
---

# Fleet documentation health

Use when the user asks to review documentation health or framework completeness.

Resolve the project, then read `project_docs_health` and the latest assessment when available. Compare those live signals with the repository's framework documents and `HANDOFF.md`; presence and content quality are different checks. Do not run a new ProjectAssessment review without explicit approval because it consumes quota.

Report missing documents, stale or contradictory records, and the smallest useful next documentation action. Make no documentation edits unless the user asks for them.
