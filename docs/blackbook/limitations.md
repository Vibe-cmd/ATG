# Limitations and simulated parts

Add a row the moment something is simulated, cut or fragile. The Limitations and Future scope chapter is built from this file.

| ID | Phase | Item | Type | What is real | What is simulated or missing | What a real version would need |
|---|---|---|---|---|---|---|
| L-001 | 1 | Device location | Simulated | Live GPS code path exists | Demo uses a set position in Pune | Real GPS permission flow and background handling |
| L-002 | 1 | Phone OTP | Simulated | Code generation and check | Code appears in an in-app inbox, not by SMS | Firebase Phone Auth or an SMS gateway |
| L-003 | 4 | Payment | Simulated | Quote, receipt, invoice | No money moves | Payment gateway in test then live mode |
| L-004 | 1 | Phone verification flag | Fragile | OTP code is generated, expires after 5 minutes and locks after 5 wrong tries | The check runs in the app, and users can edit their own `phone_verified` column | Server-side OTP check by RPC, or a real SMS provider |
| L-005 | 1 | SMS | Simulated | Rows in `sms_outbox`, delivered to the app by Realtime | Nothing is sent to a phone | SMS gateway behind `SmsService` |
| L-006 | 1 | Live service implementations | Cut | Interfaces and simulated versions for location, routing, places, OTP, SMS, payment, realtime, crash sensor | Live versions are stubs that throw `UnimplementedError`; `SimMover` arrives in Phase 4 | Build each live implementation |
| L-007 | 1 | Map tiles | Fragile | OpenStreetMap tiles with attribution | The public tile server has a fair-use policy and is not for heavy production use | A commercial tile provider or self-hosted tiles |
| L-008 | 1 | App logo | Cut | In-code ATG mark | Supplied logo PNG not bundled | Final brand asset |

Types: Simulated, Cut, Fragile, Heuristic.
