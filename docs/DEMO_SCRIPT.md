# ATG demo script

For the presenter. Five scenes, about three minutes each. Everything is simulated (location, SMS, payment, fuel delivery). In the Demo profile the app never dials a real number, including 112 and 108.

Status: the scenes are tested with in-memory fakes (widget tests) and with a local SQL engine. The database side has been checked on the hosted project (two complete jobs with a reset between, reset in milliseconds). The scenes have **not yet been run on a phone**. Do the rehearsal in section 2 before the real demo and note what differs.

## 1. One-time setup (about 10 minutes)

1. Apply migrations `0012_crash.sql` and `0013_demo.sql` to the Supabase project (SQL editor, in order). Then run `supabase/seed/places_seed.sql` if the places are not loaded yet.
2. In `env/dev.json` set `DEMO_PASSWORD` (8 or more characters, your choice, never committed) and, only if you want a different mail domain, `DEMO_EMAIL_DOMAIN` (default `example.com`). `SIM_PROFILE` must be `demo`.
3. Install the build (`flutter run --dart-define-from-file=env/dev.json` or the release APK).
4. Long-press the ATG logo, or Profile → Demo menu, to open the **Demo Director**.
5. Under **Demo accounts** tap **Sign in** for each of the four accounts, one after another: Demo Client, Demo Mechanic, Demo Admin, Demo Presenter. The first sign-in creates the account.
6. In the Supabase SQL editor run `supabase/seed/demo_accounts.sql`. It verifies the phones, sets the roles, registers the accounts so Reset can find them, and gives Demo Client two vehicles and a trusted contact, and Demo Mechanic an approved workshop in Baner. It is safe to run twice.
7. Sign in as **Demo Admin**, then in the Director tap **Set up demo mechanics** once. It brings the simulated mechanics online and records their starting ratings.
8. Sign in as **Demo Presenter** (a client and an admin). This is the account you present with.

Demo accounts (all fictional):

| Account | Roles at rest | Used for |
|---|---|---|
| demo_client | client | the driver on a second phone |
| demo_mechanic | client, mechanic | the mechanic on a second phone |
| demo_admin | client, admin | approvals on a second phone |
| demo_presenter | client, admin | the one-phone presenter (gains the mechanic role in scene 5; Reset removes it) |

## 2. Before every demo (2 minutes)

Open **Presenter checklist** (Director, top). The items with a lock tick themselves. Tick the rest by hand: mechanics set up, data reset just now, brightness up, Do Not Disturb on, battery saver off. Then tap **Check connection**.

Then **Prepare** the scene you start with. Prepare resets the demo data (the target is under 10 seconds; on the local SQL engine it takes a few milliseconds, and on the hosted project the database part took 2 to 7 milliseconds; the whole tap on a phone is not yet timed), sets the position, the time warp, the search-widening timer and the bot, all in one tap. You can prepare the same scene as often as you like: it always starts from the same state.

## 3. The scenes

Open a scene card in the Director for its steps. Prepare it, go to Home, and start.

### Scene 1: Flat tyre on Baner Road (core job)

Prepare: Baner, time x5, bot on, Normal speed.

Say: "A driver on Baner Road has a flat tyre. One tap on SOS, and the three nearest verified mechanics are offered the job. One accepts, we watch the mechanic drive over, share a start code, approve the bill, pay and rate."

Tap:
1. Home: hold SOS for 1.5 seconds (confirm the problem if asked).
2. The radar shows. The bot accepts after a few seconds. Say "a verified mechanic accepted".
3. Open the job. The map shows the mechanic driving over, with the ETA.
4. When "Arrived" shows, read out the 4-digit start code from the Job screen.
5. The mechanic starts the job and sends a quote. Open it and **Accept**.
6. When it says Completed, pay by UPI, then rate five stars.

### Scene 2: Nobody accepts

Prepare: escalation timer 10 s, bot holds back (it never accepts).

Say: "Sometimes nobody answers. ATG widens the search twice on its own, then offers other options instead of leaving the driver waiting."

Tap:
1. Hold SOS.
2. Watch the search widen (about 10 seconds a step).
3. After the second widening, show the options on the screen.
4. Tap Cancel request, or open Emergency to show the helplines.

### Scene 3: Crash on the road

Prepare: Drive mode on, crash detection on with the Demo preset, time x10.

Say: "The phone feels a hard hit, then nothing moves. The app counts down so the driver can say they are OK. If they do not, an SOS goes out, the trusted contact gets a text with a map link, and a mechanic is on the way."

Tap:
1. Director → Triggers → **Simulate impact** (or shake the phone firmly: the Demo preset reacts at 2 g).
2. Hold still. The countdown screen opens. Point out the big "I'm OK" button.
3. Let it run to zero. "SOS sent".
4. Open the SMS inbox: the contact alert with the map link.
5. Open the request: the bot accepts as in scene 1.

To show cancelling: run it again and tap "I'm OK" during the countdown. The request is not created.

### Scene 4: Out of fuel

Prepare: Baner, time x10, bot on.

Say: "Out of petrol: pick the fuel and litres, see the price up front, and a mechanic who carries fuel brings it. The price was fixed when ordered."

Tap:
1. Emergency (or Home) → Out of fuel → Fuel delivery.
2. Petrol, 5 litres. The amount shows before you confirm.
3. Confirm. The bot accepts and drives over.
4. Read out the start code on arrival.
5. Pay the posted amount. There is no quote step for fuel.

### Scene 5: Mechanic onboarding

Prepare: bot off, time x1. Sign in as Demo Presenter.

Say: "Trust starts here. A workshop applies with an ID, a trade certificate and a selfie. An admin checks each document. Only then can the mechanic go online and receive jobs."

Tap:
1. Profile → Become a mechanic. Fill the workshop details.
2. Add the three documents (the demo picker supplies sample images).
3. Switch role to Admin → Mechanic approvals. Approve each document, then the mechanic.
4. Switch role to Mechanic and go Online.

Prepare again afterwards: Reset removes the presenter's mechanic role and profile, so scene 5 can be run again from the start.

## 4. Two phones

Use this when you want a real second device (a person plays the mechanic or the driver).

1. Phone A: sign in as **Demo Client** (or Demo Presenter). Phone B: sign in as **Demo Mechanic**. Both on Wi-Fi.
2. On Phone A open the Director and turn **Bot mode off**, so the bot does not accept first.
3. Phone B: Profile → switch role to Mechanic → go **Online** (Demo Mechanic is already approved and sits in Baner).
4. Phone A: prepare a scene (Prepare resets the data; do it first), then send the SOS. Phone B receives the offer: drag the knob across the whole pill to accept, then **Start driving**, **I've arrived**, enter the start code Phone A reads out (**Start job**), **Send a quote**, **Mark job done**.
5. Phone A answers the quote (**Accept quote**), pays and rates. Rehearsed with two emulators on 2026-12-21; the vehicle and registration read "—" when the client has no vehicle in the garage.

The bot and the human mechanic do not conflict: the bot only acts on simulated mechanics.

## 5. If something goes wrong

| What you see | Likely cause | What to do |
|---|---|---|
| "Only an admin can reset" on Prepare | Signed in as a plain client | Sign in as Demo Presenter or Demo Admin. The scene is still set up; the data was not reset |
| Request stays "Searching" | Bot mode is off, "Force no-accept" is on, or the simulated mechanics are offline | Director → Bot: turn Bot mode on, turn Force no-accept off, tap **Set up demo mechanics** (as admin) |
| Bot says "Stopped: a step failed" | The request moved out of order (for example it was cancelled) | Cancel the request, Prepare the scene again |
| The bot waits at "Quote sent" | It waits for you to accept the quote | Open the job and accept the quote |
| Countdown never opens in scene 3 | Drive mode off, crash detection off, or the screen was locked | Prepare scene 3 again; keep the app in the foreground |
| Real shake does nothing | The Demo preset needs about 2 g plus stillness | Use **Simulate impact**, or shake harder and then hold still |
| "DEMO_PASSWORD is not set" | Missing in `env/dev.json` | Add it, rebuild |
| A demo account says it exists with a different password | Created earlier with another password | Use the old password, or reset that user in the Supabase dashboard |
| Map has no tiles | No internet, or the tile server is slow | The scene still works; say the map is offline. Switch to a phone hotspot |
| Phone number not verified message | `demo_accounts.sql` was not run | Run it, sign in again |
| Everything is slow | Bot speed Slow, or time warp x1 | Director → Bot: Fast. Environment: time x10 |
| Call to 112 shows a sheet | By design | In Demo profile a call never dials. Say so |
| App feels stuck | Unknown | Prepare the scene again; if that fails, restart the app. Prepare always starts clean |

## 6. Honest limits to say out loud if asked

- Location, SMS, payment and fuel delivery are simulated. The mechanics you see in the demo are simulated accounts, played by a bot.
- Crash detection uses the phone's accelerometer while the app is open. It is a heuristic, not a certified crash detector, and it does not run in the background.
- Reset clears the requests, texts and crash events of the demo accounts and restores the mechanics' ratings and fuel prices. Photos and voice notes uploaded during a scene stay in storage (not shown anywhere).
