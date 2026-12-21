# Screenshot log

List each screenshot when its screen is built. The human captures it (see `BLACKBOOK_PLAN.md` section 5). Status values: To capture, Captured, Retake.

| ID | Phase | Screen and state | Caption | Blackbook chapter | File | Status |
|---|---|---|---|---|---|---|
| S-P1-01 | 1 | Component gallery | Glass Haven widget kit | 4 (UI design) | `screenshots/S-P1-01.png` | Captured (adb, 2026-12-15) |
| S-P1-02 | 1 | Map of Pune with glass pill | Map base with OpenStreetMap | 5 | `screenshots/S-P1-02.png` | Captured (adb, 2026-12-15) |
| S-P1-03 | 1 | Sign-up screen (filled in with a fake address) | Create account form | 5 | `screenshots/S-P1-03.png` | Captured (adb, 2026-12-15) |
| S-P1-04 | 1 | OTP toast over the OTP screen | Simulated SMS arriving in-app | 5 | `screenshots/S-P1-04.png` | Captured (adb, 2026-12-15) |
| S-P1-05 | 1 | SMS inbox with the code | Simulated SMS inbox | 5 | `screenshots/S-P1-05.png` | Captured (adb, 2026-12-15) |
| S-P1-06 | 1 | Role switch sheet (over Home, as a client) | Role switch (Client, Admin when held) | 5 | `screenshots/S-P1-06.png` | Captured (adb, 2026-12-15) |
| S-P2-01 | 2 | Home (client): greeting, default-vehicle chip with area and Live badge, SOS, dock, chatbot bubble | Client home screen | 5 | `screenshots/S-P2-01.png` | To capture |
| S-P2-02 | 2 | Garage with expiry chips ("Expires in N days") | Garage and glovebox dates | 5 | `screenshots/S-P2-02.png` | To capture |
| S-P2-03 | 2 | Live map with marker, recenter and address pill | Live location map | 5 | `screenshots/S-P2-03.png` | To capture |
| S-P2-04 | 2 | Mechanic onboarding wizard (documents step) | Mechanic registration | 5 | `screenshots/S-P2-04.png` | To capture |
| S-P2-05 | 2 | Admin verification queue with a pending application | Admin queue | 5 | `screenshots/S-P2-05.png` | To capture |
| S-P2-06 | 2 | Approved mechanic dashboard with the online switch | Approved mechanic | 5 | `screenshots/S-P2-06.png` | To capture |
| S-P3-01 | 3 | Nearby mechanics map with avatar pins, "N verified nearby" pill and speciality chips | Nearby mechanics | 5 | `screenshots/S-P3-01.png` | To capture |
| S-P3-02 | 3 | Popup card of the selected mechanic (Arrives, Rating, Experience, masked phone, Send request) | Mechanic card | 5 | `screenshots/S-P3-02.png` | To capture |
| S-P3-03 | 3 | Request builder with the estimate | Request builder | 5 | `screenshots/S-P3-03.png` | To capture |
| S-P3-04 | 3 | Searching screen with radar and the widening countdown | SOS searching | 5 | `screenshots/S-P3-04.png` | To capture |
| S-P3-05 | 3 | Mechanic dashboard with the incoming request card (mockup C) | Mechanic incoming request | 5 | `screenshots/S-P3-05.png` | To capture |
| S-P3-06 | 3 | Client screen after accept (mechanic details, timeline) | Request accepted | 5 | `screenshots/S-P3-06.png` | To capture |
| S-P4-01 | 4 | Client live view: map with route, ETA pill, mechanic card (the marker is static: taken with the demo bot, not a moving mechanic) | Client live job | 5 | `screenshots/S-P4-01.png` | Captured 2026-12-16 with `adb`; retake with a real mover for the falling ETA |
| S-P4-02 | 4 | Client start-code card with four big digits | Start code | 5 | `screenshots/S-P4-02.png` | To capture |
| S-P4-03 | 4 | Chat with a glass bubble and one tick (sent, not yet read) | Chat | 5 | `screenshots/S-P4-03.png` | Captured 2026-12-16 with `adb`; retake with two parties for the double tick |
| S-P4-04 | 4 | Mechanic job screen (client pin, status buttons, code entry) | Mechanic job | 5 | `screenshots/S-P4-04.png` | To capture |
| S-P4-05 | 4 | Quote: the mechanic's quote builder, or the client's quote with Accept and Decline | Quote | 5 | `screenshots/S-P4-05.png` | To capture |
| S-P4-06 | 4 | Simulated payment: method choice and the receipt | Payment | 5 | `screenshots/S-P4-06.png` | To capture |
| S-P4-07 | 4 | Invoice PDF preview | Invoice | 5 | `screenshots/S-P4-07.png` | To capture |
| S-P4-08 | 4 | History list (client or mechanic) with a paid job | History | 5 | `screenshots/S-P4-08.png` | To capture |
| S-P5-01 | 5 | Chatbot mid-conversation: a bot question and the user's choice (Won’t start, then Clicks, no crank) | Rule-based chatbot | 5 | `screenshots/S-P5-01.png` | To capture |
| S-P5-02 | 5 | Chatbot end of a triage: "WHAT MECHANICS WILL SEE" with Likely dead battery and Find a mechanic | Triage note for the mechanic | 5 | `screenshots/S-P5-02.png` | To capture |
| S-P5-03 | 5 | Emergency screen with the five numbers and the nearest hospital | Emergency numbers | 5 | `screenshots/S-P5-03.png` | To capture |
| S-P5-04 | 5 | Fuel stations: filter chips, map with pins and a drawn route, list with distances | Fuel stations | 5 | `screenshots/S-P5-04.png` | To capture |
| S-P5-05 | 5 | Fuel delivery: the price breakdown with the Demo rates label | Fuel delivery order | 5 | `screenshots/S-P5-05.png` | To capture |
| S-P5-06 | 5 | The mechanic's job screen after accept with the client's photo and the voice-note button | Photo and voice note | 5 | `screenshots/S-P5-06.png` | To capture |
| S-P6-01 | 6 | Crash settings: the presets, the sliders and the switches | Crash detection settings | 5 | `screenshots/S-P6-01.png` | Captured 2026-12-21 on the S25+ over adb (demo profile) |
| S-P6-02 | 6 | Crash test mode: the live g-force graph with a spike and the "ignored" or "would trigger" line | Live graph and test mode | 5 | `screenshots/S-P6-02.png` | Captured 2026-12-21 on the S25+ over adb: Simulate impact spikes the live graph past the 4 g line while the real accelerometer rests at 1.00 g |
| S-P6-03 | 6 | The crash countdown screen with the big "I'm OK" button | Crash countdown | 5 | `screenshots/S-P6-03.png` | Captured 2026-12-21 on the S25+ over adb: the real countdown ("Sending an SOS and alerting your contact in 5") with the I'm OK button |
| S-P6-04 | 6 | The simulated SMS inbox showing the contact alert with the map link | Trusted-contact SMS | 5 | `screenshots/S-P6-04.png` | Captured 2026-12-21 on the S25+ over adb as Demo Presenter: the contact alert with the map link |
| S-P6-05 | 6 | The Demo Director: Scenes, Bot, Triggers, Data, Demo accounts | Demo Director | 5 | `screenshots/S-P6-05.png` | Captured 2026-12-21 on the S25+ over adb: Bot mode and Triggers (the Scenes list is S-P6-06; Data and Demo accounts are below the fold) |
| S-P6-06 | 6 | A scene card opened (SAY and TAP) with a Prepare result message, or the Presenter checklist | Demo scenes | 5 | `screenshots/S-P6-06.png` | Captured 2026-12-21 on the S25+ over adb: scene 3 opened with SAY and TAP and its Prepare button |
