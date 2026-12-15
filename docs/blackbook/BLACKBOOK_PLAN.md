# ATG — Blackbook Plan

The blackbook is written from notes captured **while the app is built**, not reconstructed afterwards. Every build chat leaves facts behind in fixed files. In Phase 7b a final chat assembles those facts into the report. This keeps the report accurate, because nothing is remembered, guessed or invented.

## 1. What is recorded, where, and when
| What | File | Written | Format |
|---|---|---|---|
| Phase summary (what, how, why, tested, problems) | `phase-notes/PHASE-XX.md` | End of every phase | `templates/phase-note.md` |
| Every library, API, dataset or document used | `references.md` | The moment it is first used | Table, ID `R-001` |
| Every design choice with alternatives | `decisions.md` | When the choice is made | Table, ID `D-001` |
| Test cases and real results | `test-cases.md` | With each feature, results when run | Table, ID `TC-P5-001` |
| Screenshots to capture and their filenames | `screenshots-log.md` | When a screen is built | Table, ID `S-P5-01` |
| Simulated, cut or fragile parts | `limitations.md` | When discovered | Table, ID `L-001` |
| Diagram sources | `diagrams/*.mmd` | When the design changes | Mermaid text |
| Screenshot images | `screenshots/` | After each phase (human or `adb`) | PNG named by ID |
| Chapter status and source map | `_index.md` | Updated in Phase 7b | Checklist |

## 2. Rules for any Claude chat writing notes
1. **Facts only.** Write what was built, what was run, and what happened. If a test was not run, write "not run". Never invent a result, a number, a reference or a screenshot.
2. **Be specific.** Use file paths, table names, route names, function names and exact versions. Prefer "`accept_request` updates `service_requests` where `mechanic_id is null`" to "the system handles acceptance".
3. **Capture the why.** Every decision gets alternatives and a reason in one or two lines. Examiners ask why.
4. **Log problems honestly.** A bug found and fixed is good material for the Testing chapter. Record symptom, cause, fix.
5. **Mark simulated parts.** Anything simulated goes in `limitations.md` the moment it is built, with what a real version would need.
6. **No copying.** Notes are in your own words. Quote only short code excerpts, with their path.
7. **Cite as you go.** Every external source gets an `R-` entry with URL, access date and licence.
8. **Do not polish.** Notes should be complete and plain. Final wording happens in Phase 7b.

## 3. Default blackbook outline
Replace this with your college's format when you have it (confirm the exact format with your project guide). Chapters map to sources so Phase 7b knows where to look.

| Chapter | Content | Built from |
|---|---|---|
| Front matter | Title page, certificate, declaration, acknowledgement, abstract, contents, lists of figures and tables | Human provides names, guide, signatures. Abstract from Phase 1 note and `DESIGN.md` section 1 |
| 1. Introduction | Background, problem statement, objectives, scope, limitations of scope | `DESIGN.md` sections 1 and 3, `limitations.md` |
| 2. Literature survey | Existing roadside-assistance and mechanic-booking apps, gaps ATG fills | Researched in Phase 7b, flagged TO VERIFY. `references.md` |
| 3. Requirement analysis | Functional and non-functional requirements, hardware and software requirements, feasibility | `DESIGN.md` sections 3, 5 and 8, Phase 1 note |
| 4. System design | Architecture, use cases, DFD levels 0 to 2, ER diagram, data dictionary, sequence, activity and state diagrams, UI design | `diagrams/`, `DESIGN.md` section 6, phase notes sections 3 and 4 |
| 5. Implementation | Technology used, module by module description, key algorithms, simulation approach, code excerpts | Phase notes sections 2, 3 and 11, `decisions.md` |
| 6. Testing | Test plan, test cases with results, QA, failure drills, performance | `test-cases.md`, Phase 7a note, `docs/QA_CHECKLIST.md` |
| 7. Results | Screens with captions, demo scenes, `docs/DEMO_SCRIPT.md` summary | `screenshots-log.md`, `screenshots/`, Phase 6 note |
| 8. Limitations and future scope | Simulated parts, cut items, Later list | `limitations.md`, `DESIGN.md` sections 3 and 10 |
| 9. Conclusion | What was achieved against the objectives | Chapters 1 and 6 |
| References | Numbered, consistent style | `references.md` |
| Appendices | User manual, setup guide, extra code, glossary | Phase notes, `supabase/README.md` |

## 4. Diagrams to produce
Mermaid text is the source. Render to images in Phase 7b (or earlier with `mmdc`). Keep each file small and named as below.

| File | Diagram | First produced |
|---|---|---|
| `architecture.mmd` | Component architecture | Phase 1 |
| `use-case.mmd` | Use cases for Client, Mechanic, Admin (draw in draw.io if Mermaid is limiting) | Phase 1 |
| `er-diagram.mmd` | Entity relationship (starter included) | Phase 2, extended each phase |
| `seq-signup-otp.mmd` | Sign-up with simulated OTP | Phase 1 |
| `activity-verification.mmd` | Mechanic verification | Phase 2 |
| `seq-request-accept.mmd` | Request, accept, privacy unlock | Phase 3 |
| `state-request.mmd` | Request state machine | Phase 3 |
| `dfd-0.mmd`, `dfd-1-*.mmd`, `dfd-2-*.mmd` | Data flow diagrams, level 0, 1 per module, 2 for billing and analytics | Phases 3, 4, 6 |
| `seq-live-location.mmd` | Live tracking | Phase 4 |
| `activity-job-lifecycle.mmd` | Job lifecycle | Phase 4 |
| `flow-chatbot.mmd` | Chatbot decision tree | Phase 5 |
| `state-crash-detector.mmd` | Crash detector states | Phase 6 |

## 5. Screenshots
- Naming: `S-P<phase>-<nn>.png`, for example `S-P5-02.png`. Save in `screenshots/`.
- Capture from the phone or emulator: `adb exec-out screencap -p > docs/blackbook/screenshots/S-P5-02.png`.
- Every phase lists the shots to take in its `BUILD_PLAN.md` section. The chat adds each to `screenshots-log.md` with a caption and the chapter it belongs to.
- Use the demo account and the Pune seed data so screenshots look consistent. Avoid real personal data.

## 6. Assembly rules (Phase 7b)
1. Start by asking for your college format and the human-only items below.
2. Build one chapter at a time, in order, and show each before moving on.
3. Write only from `phase-notes/`, the registers, diagrams, `DESIGN.md`, the code, and test results. Anything else is marked `TO VERIFY`.
4. Every table, figure and code excerpt is numbered and referenced in the text.
5. The literature survey is researched fresh. Every claim about another product carries a numbered reference and a `TO VERIFY` flag for you to confirm.
6. Results and test chapters report real outcomes only, including failures and fixes.
7. Keep a running list of open items (missing screenshots, unverified claims, missing human inputs) and deliver it with the final document.
8. Output the format the college asks for (Word or PDF), using the document skills available in the chat.

## 7. Only the human can provide
College format or template, project title as registered, team names and roll numbers, guide and head of department names, certificate and declaration text, acknowledgement, signatures, college logo, and the final read-through. Also confirm the demo numbers (112, 108, 100, 101, 1033) for the region.

## 8. Before submission
- [ ] Every figure and table is referenced in the text.
- [ ] Every reference is cited at least once and every citation is in the list.
- [ ] Test chapter numbers match `test-cases.md`.
- [ ] Simulated parts are stated plainly in the Implementation and Limitations chapters.
- [ ] Screenshots are consistent and free of real personal data.
- [ ] The report was checked for similarity by the college's required method.
- [ ] Your guide has reviewed a draft.
