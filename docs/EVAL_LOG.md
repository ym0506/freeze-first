# Evaluation log

Every run is listed here with its date, what it measured and what it did not. Numbers are
never replaced; a later run gets a new entry.

The cases are in `App/Resources/eval_cases.json`: 40 fictional accounts (26 Korean, 14
English) with the answers a careful reader would give. They were written and labelled
separately from the app's prompt and code, under written instructions that are not kept in
this repository. 14 are marked `dev` and may be looked at while changing prompts or code.
26 are marked `held`: their text is not read while rules are written, but their totals are
looked at after every run listed below, and two decisions were taken from those totals (the
bank-side rule was written after one, and a change was dropped after another). So they are
unseen text, not an untouched score.

A field is **correct** when the record matches the label (or both are empty), **missed**
when the record is empty but the label is not, and **wrong** when the record holds a value
that is not the label. Missed costs the person a few seconds of typing. Wrong is the
failure that matters.

## 2026-11-20 — pattern code only, no model

`cd Core && swift test --filter CodeOnlyBaselineTests`, macOS, commit after `41d3bfc`.
This is the floor: what the app does on a phone with no model and no consent to use the cloud.

| Split | Cases | Correct | Missed | Wrong |
|---|---|---|---|---|
| dev | 14 | 75 / 112 | 37 | 0 |
| held | 26 | 131 / 208 | 74 | 3 |

By field, held cases: kind 2 correct / 24 missed, amount 16 / 8 missed / 2 wrong, own bank
14 / 12 missed, receiving bank 17 / 9 missed, account number 26 / 0, time 24 / 1 missed /
1 wrong, installed an app 16 / 10 missed, gave ID details 16 / 10 missed.

The three wrong values (two amounts in accounts with several payments, one time that
belonged to a different event) come from the rule "if the text holds exactly one amount or
one relative time, take it". The app marks such values "found by pattern" and asks the
person to confirm them. The rule has not been changed after seeing this result.

Pattern code cannot tell what kind of fraud it was or which bank played which part. That is
the work left for the model.

## 2026-11-20 (evening) — pattern code only, after an independent code review

An outside review of the code (not of these cases) found that the amount parser misread
compound Korean amounts ("3천5백만원"), crashed on very long digit runs, accepted a part of
a number as a quote, took the first of several relative times, and took any account-shaped
number as the receiving account. Those were fixed and every reported input became a test.
The held cases were not looked at for these changes. Same command, 53 tests.

| Split | Cases | Correct | Missed | Wrong |
|---|---|---|---|---|
| dev | 14 | 75 / 112 | 37 | 0 |
| held | 26 | 129 / 208 | 76 | 3 |

Two fewer held fields are filled than before (account numbers the stricter rule now leaves
empty). The same three held values are wrong as in the first run: K22 and E07 (amount) and
K19 (time). The cause has not changed: with no model, when the text holds exactly one
amount or one relative time, code takes it, and in these accounts that one value is not the
answer. They are left as they are, as an honest floor.

## 2026-11-20 (night) — first runs with a cloud model

Firebase project created, App Check enforced, debug provider in the iOS 26.5 simulator
(iPhone 17 Pro). Cloud model `gemini-3.5-flash-lite` through Firebase AI Logic, no-cost
tier. The text sent was masked first, as in the app. Raw results are in `docs/eval-runs/`.

What happened before any model answered:

- `gemini-3.8-flash`, the first default, answered nothing. Its no-cost limit was 20
  requests a day and failed requests counted. The default is now the model measured here.
- The first cloud request after each launch was refused with "Firebase App Check token is
  invalid"; the next one passed. The app now sends the same request once more after a
  short wait.

A first dev run (commit 49c4135 plus the retry) scored 108 / 112 with 2 wrong. One wrong
value was an amount: the account described two transfers and the model quoted one of
them, which the check accepted because the text does state that amount. The model may
now quote each further amount and code adds them up (three new tests, 56 in all). That
change was made from the dev cases only, before the held cases were run with a model.

Commit fe33eeb, `-runEval cloud -evalSplit dev` then `-runEval cloud,phones -evalSplit held`:

| Split | Cases | Correct | Missed | Wrong | Errors | Median time |
|---|---|---|---|---|---|---|
| dev | 14 | 109 / 112 | 0 | 3 | 0 | 1.7 s |
| held | 26 | 193 / 208 | 9 | 6 | 1 | 6.9 s |

Against pattern code alone on the same held cases (129 / 208, 3 wrong), the model fills 64
more fields. The kind of fraud goes from 2 of 26 to 25 of 26.

The wrong values, which is what matters most:

- Bank side, 4 of the 6 held and all 3 dev. The model quotes a bank that is in the text
  and assigns it to the sending or the receiving side where the answer key says the text
  does not settle it ("케이뱅크인데 돌려받을수 있나요"). The check confirms the bank is
  named; it cannot confirm the side. Not fixed. The review screen shows the quote and the
  person can change the side.
- K19 (time) and E07 (amount) are wrong with and without a model.

One held request failed with a 503 after 180 seconds and was scored as the app would
then behave (pattern code only). Times on the no-cost tier varied from about 1 second to
that timeout.

### Phone numbers from memory: not usable as it stands

Asked for each bank's fraud-report number, the cloud model gave the number in the app's
table for 13 of 19 banks and a different number for 6. A different number is not
necessarily a wrong one: several of the six look like the same bank's general customer
line rather than its fraud line, and that has not been checked. Until each of the six is
checked against the bank's own page, no claim is made from this comparison.

## 2026-11-20 (late night) — a bank is placed only when the words say which side

The wrong values above were mostly a bank on the wrong side. From the three dev cases
only, a rule was added: the side the model gives is kept only when the words next to the
bank's name show it ("제 … 계좌에서", "…(으)로", "from my … account", "to …", or an
account number straight after the name). Otherwise the bank is recorded as named but
unplaced, and the review screen asks. Three new tests, 59 in all. The held cases were
not read for this change, and were then run once.

Commit c4b46e5, same model and simulator:

| Split | Cases | Correct | Missed | Wrong | Errors |
|---|---|---|---|---|---|
| dev | 14 | 108 / 112 | 4 | 0 | 0 |
| held | 26 | 186 / 208 | 19 | 3 | 1 |

On the held cases wrong values went from 6 to 3 and correct ones from 193 to 186. That
is the trade the rule makes: bank sides the text does not settle are now asked for
instead of guessed. Not all of the drop is the rule, though:

- One held request failed again with a 503 after 180 seconds (a different case from the
  earlier run), which costs the fields the model would have filled.
- In one dev case and one held case the model's answer filled almost nothing, with no
  error, where the earlier run had filled everything. The same prompt and text gave
  different answers on different runs; each split was run once per commit and no run
  was repeated to get a better number.

The three wrong held values left: K19 (time) and E07 (amount), wrong with and without a
model, and one receiving bank (K20) that passed the new rule. It has not been looked at,
so that the held cases stay unseen.

## 2026-11-21 — the phone-number comparison, checked against the banks' own pages

All 19 numbers in the app's table were looked up again on each bank's own website; all 19
match. The six numbers the cloud model had given that differ from the table were looked up
too:

- Three are other published numbers of the same bank that also take fraud reports (Woori
  1599-5000, IBK 1588-2588, iM Bank 1566-5050).
- Two are the same bank's general customer line, published with weekday office hours, where
  the table has the line the bank publishes for round-the-clock incident reports (Shinhan
  1577-8000, KakaoBank 1599-3333).
- One is not on any Toss Bank page and appears on another company's page as a card
  company's number (1599-9051).

So the fair reading of that run is: asked from memory for 19 banks, the model gave one
number that does not reach the bank and two that reach it only in office hours. The first
entry's "6 different" overstated it and is corrected here. This was one run of one model.

Also on this day, with no change to how values are checked: cloud requests now give up
after 25 seconds (the two 180-second failures above would have ended there), an answer
with nothing in it is asked for once more, and the hybrid plain-words rewrite was run in
the app for the first time: the on-device attempt failed, Firebase AI Logic fell back to
the cloud model, and the answer came back labelled as such. The measurements above were
not run again after these changes.

## 2026-11-24 — after a second code review, three paced runs

A second outside review of the code (not of the cases) found, among other things, that a
person's own account number could be taken as the receiving account, that "어제 " read as
"제 ", that a bare "…(으)로" or "to" counted as a transfer to that bank, and that a long
number next to an amount was left unmasked. Those were fixed and every reported input
became a test (68 in all). An attempt to let code alone put a bank on a side was dropped
the same day: on the held cases it raised pattern-only results from 129 to 142 correct and
from 3 to 5 wrong, and a wrong side is worse than a question. That decision used the held
totals, so it is written down here. Pattern code alone is unchanged at 129 / 208, 3 wrong.

Commit b122cb7 plus pacing in the runner, cloud model `gemini-3.5-flash-lite`, same
simulator. In the runner a cloud request is sent once (the app's second attempt after an
empty answer is not used here), and gives up after 25 seconds.

| Split | Run | Correct | Missed | Wrong | Errors |
|---|---|---|---|---|---|
| dev | 1 | 112 / 112 | 0 | 0 | 0 |
| held | not counted | 168 / 208 | 37 | 3 | 12 |
| held | 1 | 192 / 208 | 13 | 3 | 1 |
| held | 2 | 185 / 208 | 20 | 3 | 3 |
| held | 3 | 183 / 208 | 22 | 3 | 2 |

The run marked "not counted" was sent as fast as answers came back, and 12 of its 26
requests were refused for going over the no-cost limit of 15 requests a minute. It measures
the limit, not the model, and is kept only so that the log has no gaps. The runner now
starts cloud requests at least five seconds apart.

In the three counted runs the same three values are wrong each time: K19 (time) and E07
(amount), wrong with and without a model, and one receiving bank (K20), still not looked
at. What varies is how much is missed. Each run had one to three requests that failed (a
rate-limit refusal at about the same place in each run, one "model overloaded"), and a
failed request is scored as the app then behaves, on pattern code only, which costs up to
five fields. Of the 24 held reports with a kind of fraud to name, the model named 23, 21
and 21. Median time per request was about 5 seconds.

So the fair summary for the final code is: 183 to 192 of 208 correct, 3 wrong, over three
runs. The earlier single figures (193 with 6 wrong, 186 with 3 wrong) are from older code
and stay in this log as they were.

## Not yet run

- On-device model (Apple Foundation Models through Firebase AI Logic). In the simulator
  the model reported itself available while Apple Intelligence was off on the host Mac,
  and every request failed (`ModelManagerError` 1026). No on-device answer has been
  produced yet, so there are no on-device numbers.
- The on-device half of the phone-number comparison, for the same reason.

These need a Mac or an iPhone with Apple Intelligence switched on. The runner is in the
app (`App/Eval/EvalView.swift`).
