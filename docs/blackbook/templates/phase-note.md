---
phase: 1
name: Foundation, auth and roles
status: draft          # draft or final
dates: YYYY-MM-DD to YYYY-MM-DD
maps_to_chapters: [3, 4, 5]
---

# Phase N — Name

## 1. Objective
One paragraph: what this phase set out to deliver and why it matters to the core job.

## 2. What was built
| Module | Purpose | Main files |
|---|---|---|
| | | `lib/features/...` |

## 3. How it works
Key flows in plain steps. Link diagrams (`diagrams/<file>.mmd`). For each algorithm: inputs, steps, outputs, and a short pseudocode block.

## 4. Data changes
- Migrations: `supabase/migrations/00NN_*.sql`
- Tables and columns added or changed:
- RLS policies added (who can read, who can write):
- RPC functions added (name, purpose, rules enforced):
- Storage buckets and policies:

## 5. Screens
| Route | Purpose | Screenshot IDs |
|---|---|---|

## 6. Design decisions
List decision IDs from `decisions.md` made in this phase, with one line each.

## 7. Tests
| Test ID | What it proves | Result (run / not run / failed) |
|---|---|---|
Summary: how many unit, widget, SQL and integration tests exist and their status when this note was written.

## 8. Issues and fixes
| Symptom | Cause | Fix |
|---|---|---|

## 9. References used
List reference IDs from `references.md` added in this phase.

## 10. Simulated parts and limitations
List limitation IDs from `limitations.md` added in this phase, and what a real version would need.

## 11. Code excerpts worth quoting
| File and lines | Why it is worth showing |
|---|---|

## 12. Open items for the human
Screenshots to capture, manual tests to run, information needed.
