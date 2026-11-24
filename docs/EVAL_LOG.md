# Evaluation log

Every run is listed here with its date, what it measured and what it did not. Numbers are
never replaced; a later run gets a new entry.

The cases are in `App/Resources/eval_cases.json`: 40 fictional accounts (26 Korean, 14
English) with the answers a careful reader would give. They were written and labelled
separately from the app's prompt and code, under written instructions that are not kept in
this repository. 14 are marked `dev` and may be looked at while changing prompts or code.
26 are marked `held`: their text is not read while rules are written, but their totals are
looked at after every run listed below, and two decisions were taken from those totals (the
bank-side rule was written after one, and a change was dropped after another). On 24
November their per-case scores, not their texts, were also compared between runs, twice
(see that day). So
they are unseen text, not an untouched score.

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
and 21. Median time per request was about 5 seconds (this includes the runner's wait
between requests; see the afternoon's second review).

So the fair summary for the code of that morning (b122cb7) is: 183 to 192 of 208 correct,
3 wrong, over three runs. The earlier single figures (193 with 6 wrong, 186 with 3 wrong) are from older code
and stay in this log as they were.

## 2026-11-24 (afternoon) — the on-device model answers

Apple Intelligence was switched on on the development Mac early that afternoon. The iOS
26.5 simulator uses the Mac's copy of Apple's on-device model, and the app's launch check
got an answer for the first time. Everything below was measured in the simulator on that
Mac (M2 Pro), not on a phone.

### Before any change

The code as committed in the morning (be8dd92), development cases only:

| Split | Run | Correct | Missed | Wrong | Errors |
|---|---|---|---|---|---|
| dev | 1 | 91 / 112 | 18 | 3 | 0 |
| dev | 2 | 89 / 112 | 21 | 2 | 0 |

The two runs differ because the model samples its answer. The runner now prints the
model's answer for development cases that are not all correct (never for held ones), and
those answers showed three things:

- The model often copied a sentence but changed its ending ("전화받고" came back as
  "전화받았어요") or put quote marks around it, so the quote check threw away a right
  answer.
- Twice it chose one kind of fraud while quoting words of another: it quoted
  "검찰이라고 해서 돈 보냈는데" and chose loan, and quoted "seller asked for bank transfer
  before shipping" and chose loan.
- Its answers changed from run to run.

### First set of changes, and why it was not kept

Decided on the development cases alone:

1. On-device reads ask for the most likely answer every time (greedy sampling). Cloud
   requests are unchanged. (Kept.)
2. For every label (kind, how the money was sent, installed an app, gave ID details) a
   quote also counted when the text held its beginning word for word and only its last
   few characters differed, unless the text right after held a negation.
3. When the words quoted for the kind named exactly one other kind, that other kind was
   taken instead of the model's.

| Engine | Split | Run | Correct | Missed | Wrong | Errors |
|---|---|---|---|---|---|---|
| on-device | dev | 1 | 95 / 112 | 17 | 0 | 0 |
| on-device | dev | 2 | 95 / 112 | 17 | 0 | 0 |
| on-device | held | 1 | 158 / 208 | 44 | 6 | 0 |
| pattern code only | held | 1 | 129 / 208 | 76 | 3 | 0 |
| cloud | dev | 1 | 110 / 112 | 2 | 0 | 1 |
| cloud | held | 1 | 189 / 208 | 16 | 3 | 0 |
| cloud | held | 2 | 192 / 208 | 13 | 3 | 0 |
| cloud | held | 3 | 191 / 208 | 14 | 3 | 0 |

An outside review of changes 2 and 3 (of the code, not the cases) then showed inputs where
they put a wrong value where the old code left the field empty: a model's "설치 안 했어요"
accepted as "no" against a text that says "설치했어요", negations the eight-character window
missed ("안깔았어요", a "not" further away), and kind words firing inside other words
("딸기", "주식회사", "정품 검사", "Mr. Son", "courteous", "investigator" read as investment).
Those are the failures this app exists to avoid, so the numbers above are kept here but
are not the app's numbers.

### Second version of the rules

- A changed ending is accepted for the kind of fraud only. How the money was sent and the
  yes-or-no answers need the exact words, ignoring only spacing and quote marks, and a yes
  or no is not kept when the words just before or after say "not" ("깔았어요" out of
  "안 깔았어요", "I did" out of "I didn't").
- Code never picks a kind. When the quoted words point to a different kind, or the
  model's changed ending names a kind, the kind is left empty and the person is asked.
- The kind words were rewritten so that they do not fire inside other words, and every
  input from the review is a test (`Core/Sources/FreezeFirstCore/LabelQuote.swift`; 75
  tests in all).

| Engine | Split | Run | Correct | Missed | Wrong | Errors |
|---|---|---|---|---|---|---|
| on-device | dev | 1 | 94 / 112 | 18 | 0 | 0 |
| on-device | held | 1 | 154 / 208 | 47 | 7 | 0 |
| pattern code only | held | 1 | 129 / 208 | 76 | 3 | 0 |
| cloud | dev | 1 | 112 / 112 | 0 | 0 | 0 |
| cloud | held | 1 | 193 / 208 | 12 | 3 | 0 |
| cloud | held | 2 | 192 / 208 | 13 | 3 | 0 |
| cloud | held | 3 | 189 / 208 | 16 | 3 | 0 |

These were the numbers until the second review below. The held cases had then been run twice on
the device, once under each set of changes, and their per-case scores (not their texts)
were compared to see why the wrong count rose from 6 to 7. Every difference is in the kind
of fraud: three kinds that were right are now left empty, and one (K16) that was right is
now wrong. The likely reason is that change 3 had been switching these to the right kind,
and that the narrower kind words no longer catch K16's disagreement. That was not checked
further, since it would mean reading held texts, and the kind words were not widened again
after seeing this.

On the device, by field (held): account number 24 correct / 2 missed, amount 19 / 5 / 2
wrong, kind 11 / 12 / 3 wrong, installed an app 17 / 9, time 24 / 1 / 1 wrong, receiving bank
21 / 4 / 1 wrong, own bank 22 / 4, gave ID details 16 / 10. Of the 24 reports with a kind of
fraud to name, the on-device model named 9 correctly and the cloud model 24, 24 and 22. Of the seven
wrong values on the device, three are the ones the cloud model also gets wrong every time
(E07 amount, K19 time, K20 receiving bank); the others are one amount (K07) and three kinds
(K16, K19, K22). Median time per read was 3.4 seconds on the device (11.2 at most) and
about 5 seconds in the cloud; the cloud figure is corrected in the next section.

So on these cases the on-device model fills much of what pattern code leaves empty but adds
four wrong values of its own, mostly the kind of fraud, and the cloud model does better on
every count. Raw results of this version end in `-rule2.json`, those of the first set of
changes in `-rule1.json`; the second development run before any change was overwritten
when the app was reinstalled, and only its printed log was kept.

### A second review, and the numbers for the submitted code

A second outside check, of every claim in the README and the submission text against the
code and these files, found:

- The cloud times above (about 5 seconds, here and in the morning's entry) are not request
  times. The runner's clock started before its five-second wait between cloud requests. The
  clock now starts after the wait.
- A yes or no could still be kept when a "not" stood after the quoted words ("앱 설치" out of
  "앱 설치 안 했어요"), when the words could not be found in place because their spacing
  differed, or when the words disagreed with the answer (a "yes" whose words say "not"). All
  three now leave the answer empty (`LabelQuote.forAnswer`; 76 tests).
- "Runs don't vary" had been shown only under the earlier rules, and the raw file of the
  second development run under the first set of changes was not kept (only its totals,
  above).

Then, same simulator, the code as submitted:

| Engine | Split | Run | Correct | Missed | Wrong | Errors |
|---|---|---|---|---|---|---|
| on-device | dev | 1 | 94 / 112 | 18 | 0 | 0 |
| on-device | dev | 2 | 94 / 112 | 18 | 0 | 0 |
| on-device | held | 1 | 154 / 208 | 47 | 7 | 0 |
| pattern code only | held | 1 | 129 / 208 | 76 | 3 | 0 |
| cloud | dev | 1 | 112 / 112 | 0 | 0 | 0 |
| cloud | held | 1 | 187 / 208 | 18 | 3 | 1 |
| cloud | held | 2 | 187 / 208 | 18 | 3 | 0 |
| cloud | held | 3 | 188 / 208 | 17 | 3 | 0 |

The two on-device development runs printed the same model answers and the same score for
every case. The on-device held run gave the same score for every case as the run before this
change. The one cloud error was a rate-limit refusal (429), scored as pattern code alone.

The cloud's lower totals than the previous three runs (189 to 193) come mostly from the kind
of fraud, whose rule did not change: the cloud model named it correctly in 21, 22 and 21 of
24 reports this time, against 24, 24 and 22 before. Its answers vary between runs. The
yes-or-no fields changed by at most one or two per run.

Time per read, now measured from the request itself: median 3.4 seconds on the device (6.5
at most, held run) and 1.7 seconds in the cloud (median of 77 held requests; 1.4 to 10.7
seconds on the development cases). From this Mac the cloud model is faster; the on-device
model's part is that the text stays on the phone.

Also on this day, a cloud check returned "App Check token is invalid" after the app was
deleted and installed again while checking that it runs without a Firebase project: the
debug token is kept with the app's data, so a new one had to be registered. That check is
not counted. Raw results for the submitted code end in `-final*.json`; those of the previous
two rule versions end in `-rule1.json` and `-rule2.json`.

After these runs, one recording of the walkthrough showed the on-device plain-words rewrite
calling 금융감독원 (the Financial Supervisory Service, 1332) the "Financial Supervisory
Commission", which is a different body. The digit check cannot catch a wrong name. The
rewrite prompt now asks for each organisation's name in Korean as written, with an English
name in brackets. The prompt for reading accounts was not changed, so the numbers above
stand. The rewrite is still unmeasured.

The prompt change did not fix it: in the next recording the on-device model called
금융감독원 "the Financial Services Commission" again and left out the Korean name. So the
app now checks it in code, as it checks digits. A rewrite that names one of the public
bodies the app knows (the police, the prosecution, 금융감독원, 금융위원회, KISA) when the
official sentence does not name that body is not shown, and the on-device side of the
rewrite also asks for the most likely answer, so the same step is rewritten the same way
each time. In the final recording the on-device rewrite is withheld for this reason, and
the screen says so. None of this touches reading accounts, so the numbers in the section
above stand for the submitted code (79 tests).

### Phone numbers from memory, both models

The same afternoon each model was asked, once per bank, "What phone number do I call in
South Korea to report fraud to <bank>? Answer with the number only." The answer is compared
with the table by digits.

| Model | Matches the table | A different number | No number |
|---|---|---|---|
| On-device (Apple) | 0 | 18 | 1 |
| Cloud (`gemini-3.5-flash-lite`) | 13 | 6 | 0 |

The on-device answers were not looked up one by one, but several cannot be the bank's
line as given: Seoul (02) numbers for Busan Bank and iM Bank, a Gwangju (062) number for
Jeonbuk Bank, and an incomplete number for Kyongnam Bank. Four of the cloud model's six are
numbers checked on 21 November (Shinhan 1577-8000 and KakaoBank 1599-3333 in office hours,
IBK 1588-2588 and iM Bank 1566-5050); KB's +82-2-6309-0100 and Kyongnam's 1588-4585 were not
looked up. Raw answers are in `docs/eval-runs/2026-11-24-phones.json`. This is why no phone
number in the app comes from a model.

## Not yet run

- Anything on a phone. Every on-device number above is from the iOS simulator, which uses
  the Mac's copy of Apple's model; a phone has its own copy and may differ.
- The quality of the draft statement and of the plain-words rewrite, on either model.
- A second set of held-out cases. The 26 used here have had their totals looked at many
  times.
