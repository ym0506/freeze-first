# Freeze First

**The first hour after a money scam, in South Korea.** You write what happened in your own
words. The app turns it into a few checked facts, then shows the official steps in order,
the number to call and the words to say. Phone numbers and deadlines are never written by a
model.

Built for #BuildHybridAI 2026 on **Firebase AI Logic hybrid inference** (iOS, Swift).

**Demo video (2:30):** https://youtu.be/FTPXoRPQxGw

![The account read on the device with the words behind each value highlighted, the hybrid rewrite answered on the device and, in an earlier recording, by the cloud, the masked text shown before a cloud draft, and what left the phone](docs/screenshots/flow.png)

*Recorded in the iOS 26.5 simulator against a real Firebase project, with Apple Intelligence
on. On the second screen the on-device rewrite named a different public body from the
official text, so the app withholds it. The third screen is from a recording made earlier
the same day with Apple Intelligence off: the on-device attempt failed and the cloud
answered.*

## What has been run, and what has not

| Part | State on 24 November 2026 |
|---|---|
| Pattern code, quote checks, masking, rule engine | 79 unit tests pass |
| Cloud model through Firebase AI Logic, App Check enforced | Run and measured (below) |
| Hybrid inference (`HybridModel`, on-device first, then cloud) | Run both ways: answered on the device, and, earlier the same day with Apple Intelligence off, the on-device attempt failed and the cloud answered |
| The whole flow in the app, in English and in Korean | A recorded UI test walks through it and fails if a model answer does not come back: `scripts/sim.sh demo` |
| Release configuration | Builds for the simulator. Not installed on a phone; App Attest not exercised. |
| On-device model (Apple Foundation Models through Firebase AI Logic) | Run and measured (below) in the iOS simulator, which uses the Mac's copy of Apple's model, with Apple Intelligence on. Not yet run on a phone. |

Before Apple Intelligence was switched on, the simulator reported the model as available
and every request failed. The app now asks the model for one word at launch and says on its
first screen whether it answered.

## The problem

Take one case. Someone posing as a prosecutor calls, and twenty minutes later you have sent
3,200,000 won to a stranger's account. Korean law lets you ask the bank to freeze that
account, and money that is still there can come back to you, but money already withdrawn
cannot. So the minutes after the transfer matter. That is also when people do not know which
number to call, what to say, or that a written form is due within three business days of
the phone request.

This app is for the time after you have paid, not for checking a message before you pay.

## What the app does

1. You write what happened, in Korean or English. A foreign resident can write in
   English and still get a Korean script to read to the bank.
2. The text is read into a small record: kind of fraud, amount, which bank the money
   left, which bank it went to, when, whether you installed something or gave out ID
   details. The on-device model is asked first. If it cannot answer, pattern code fills
   what it can (an amount, an account number, a time, and the banks your text names), and
   a cloud read is offered. Each value is shown with the words it was read
   from, highlighted in your own text, and you can correct it.
3. The app shows your steps, chosen by plain rules from a sourced rulebook: who to call
   first, what to say, the written application and its deadline, and what to lock down if
   you shared ID details. Goods you paid for that never arrived get a different path,
   because the payment-freeze law does not cover them.
4. You can draft the written statement in formal Korean, on the phone or, if you choose,
   with the cloud model after account and phone numbers have been hidden.

## How Firebase AI Logic hybrid inference is used

A fallback to the cloud means text leaves the phone. That is fine for official wording and
not for what you wrote, so the app splits its requests into two lanes and uses hybrid
inference differently in each.

| | Private lane | Public lane |
|---|---|---|
| What is in the request | What you wrote about what happened | Official wording only, no personal data |
| On device | Apple's model through `FirebaseAI.SystemLanguageModel` | First choice |
| Cloud | Only after you see the exact masked text and agree | Automatic fallback through `HybridModel` |
| Used for | Reading what you wrote; drafting your statement | Putting an official sentence in plain words |

- In the public lane each step can put its official sentence, which is in Korean, in plain
  words through `HybridModel(primary: on-device, secondary: cloud)`. In English the
  sentence behind the urgent call is rewritten without being asked for; elsewhere it is a
  button. The answer shows which model gave it (the app reads the model name from the
  response). In a new session the SDK always tries the on-device model first and passes the
  request to the cloud only when that fails (`HybridModelSession.swift` in firebase-ios-sdk
  12.19.3), and the app starts a new session for each rewrite, so a cloud answer means the
  phone was tried first.
- To read what you wrote, the on-device model is asked with structured output
  (`@Generable`). The app only offers a cloud read. Before anything is sent you see the text
  with numbers replaced by placeholders such as `[ACCOUNT-1]`, and what Google's terms allow
  Google to do with it.
- The statement is drafted on the device by default. With your consent the cloud model
  writes it from the masked text and the real numbers are put back on the phone. If the
  cloud fails, the app says the text had already been sent and tries the on-device model
  when there is one.
- `HybridModel` is deliberately kept out of the private lane. Its fallback is silent, so
  after a failed cloud attempt the app could not say truthfully whether your text had left
  the phone. In the private lane the app calls one model, records the attempt before
  sending, and tells you if it falls back.
- The screen called "What left this phone" lists each model request, on the device or in
  the cloud, and how many characters were sent. A request is written down before it goes
  out, so one that fails stays listed. When an empty answer is asked for again, the second
  sending gets its own line. The one repeat that is not listed separately is a request
  refused for a just-issued App Check token and sent again.
- At launch the app sends the on-device model a one-word test with a fixed prompt. If the
  system reports the model as available and it does not answer, the first screen says that
  instead of "ready".

All inference goes through Firebase AI Logic (`App/AI/FirebaseAIService.swift`;
`FoundationModels` is imported only for the `@Generable` macro). App Check is installed
before Firebase starts. Development builds use the debug provider, which is the only one
exercised so far; release builds are set to use App Attest. Cloud requests give up after 25
to 45 seconds, and a request that was refused for a just-issued App Check token, or that
came back with every field empty, is sent once more. The cloud model name has a default in
code. A Remote Config value replaces it if one is set; none has been set, so that path is
written and not exercised. Remote Config is contacted before a cloud or hybrid request,
for three seconds at most, and never at launch.
There is no account, no database and no Analytics SDK. The incident is stored only on the
phone, with iOS complete file protection, and is excluded from backups.

## Where the numbers come from

A wrong phone number or deadline is worse than a missing one, so the app works like this:

- For the record, the model never supplies a number. It quotes the words that state the
  amount and code parses them. The quote must be in your text, must hold exactly one amount,
  and that amount must be one your text states, so a model cannot pick "20만 원" out of
  "320만 원". When money was sent more than once, the model quotes each amount and code adds
  them. A quote that fails these checks is not used. If the model's quote is not in your
  text at all and your text states exactly one amount, pattern code fills it in and marks it
  "found by pattern".
- A bank the model points at must be named in your text, and it is put on the sending or
  the receiving side only when the words next to its name say which ("from my … account",
  "sent … to …"). If they do not, the app says it saw the bank and asks you where it
  belongs. Its number is still offered in the steps, after the police number and labelled
  "named in your text", because the freeze request may go to either bank. Code alone never
  puts a bank on a side: that was tried and dropped when it added wrong values.
- The kind of fraud, how the money was sent and the yes-or-no answers need a quote too. The
  small on-device model often changes the ending of a sentence it copies, so for the kind
  only, a quote also counts when its beginning is in your text word for word and only the
  last few characters differ; what is highlighted is your own words. A yes or no needs the
  exact words, found in place in your text, and is not kept when a "not" stands just before
  or after them ("깔았어요" out of "안 깔았어요", "앱 설치" out of "앱 설치 안 했어요") or
  when the words disagree with the answer (a "yes" whose words say "not"). If the words
  quoted for the kind point to a different kind from the one the
  model chose, the kind is left empty and you are asked; code never picks a kind. All of
  these can be corrected on the review screen.
- Bank numbers come only from a table. Each of the 19 was found on the bank's own website
  on 21 November 2026 (for a few banks it is the general incident line, not a line named for
  fraud), and the table keeps that page and date; a bank without them is shown as "no
  verified number". Asked from memory for each of the 19, the on-device model gave no
  number that matches the app's table and the cloud model gave 13 that do. The police numbers 112 and 1394 are fixed in the rulebook with their
  sources.
- Steps and deadlines come from a rulebook in which every step cites a source and the
  sentence relied on, and a test fails if a step has none or states a number its sources do
  not. The sentences of the Act and its decree were read on the national law site. The
  quotes from press releases and the bank pages were each read once on the page. Nothing
  re-checks any of them automatically.
- The call script is a fixed template filled with the facts you confirmed.
- A model writes prose in two places: the plain-words rewrite of official text, and the
  draft statement. A rewrite is not shown if it contains a number that is not in the
  original, or names one of the public bodies the app knows (the police, the prosecution,
  금융감독원, 금융위원회, KISA) that the original does not; the on-device model once called
  금융감독원 "the Financial Services Commission", which is 금융위원회. A draft containing a
  number that is not in what you wrote gets a warning, and you can edit the text. A number
  spelled out in words, or a body not on that list, would pass.

## Measured so far

26 fictional reports of fraud, 8 fields each (208 fields), kept apart from the 14 used while
writing the rules. Nobody read them while the rules were being written. Their totals were
looked at after every run in the log, and two decisions were taken from those totals: the
bank-side rule was written after one, and a change was dropped after another. Twice, their
per-case scores (not their texts) were compared between two runs.
So they are unseen text, not an untouched score. Wrong values are counted separately from missing ones,
since a wrong one does more harm.

| | Correct | Missing | Wrong |
|---|---|---|---|
| Pattern code only, no model | 129 | 76 | 3 |
| On-device model (Apple, in the simulator), one run | 154 | 47 | 7 |
| Cloud model (`gemini-3.5-flash-lite`, masked text), three runs | 187 to 188 | 17 to 18 | 3 each time |

The on-device model is asked for its most likely answer every time. Two runs on the
development cases gave the same model answers and the same score for every case, so the
held cases were run on it once. The cloud answers vary, so they were run three times; one
request in one run was refused by the free tier's rate limit and is scored as pattern code
alone.

Three of the on-device model's seven wrong values are the three the cloud model gets wrong
in every run, and two of those are wrong with and without a model. The other four are one
amount and three kinds of fraud. Of the 24 reports where there is a kind of fraud to name,
pattern code names none, the on-device model names 9 correctly (and 3 wrongly) and the
cloud model 21, 22 and 21 correctly. A read took about 3.4 seconds on the device (median)
and about 1.7 seconds in the cloud.

So on these cases the on-device model fills much of what pattern code leaves empty but adds
wrong values of its own, mostly the kind of fraud, and the cloud model does better on every
count, and is faster from this Mac. The on-device model's part is that your text stays on
the phone; it goes to the cloud only if you choose it. Every value is shown with your own
words highlighted for you to check, and the kind of fraud can be changed on the review
screen.

An earlier, looser version of the quote rules scored 158 / 44 / 6 on the device. Two
reviews showed that it, and then a first narrowed version, could accept a wrong yes or no,
so the rules were narrowed twice and everything was measured again each time; every run is
in the log.

The first cloud run, on older code, scored 193 correct with 6 wrong. Four of those six were
a bank placed on the wrong side where the text does not settle it. The app now keeps the
side only when the words next to the bank's name show it, and asks otherwise. The quality
of the draft statement and of the plain-words rewrite has not been measured. Method, raw results and what went wrong
along the way are in [docs/EVAL_LOG.md](docs/EVAL_LOG.md).

## Run it

```bash
brew install xcodegen
xcodegen generate
open FreezeFirst.xcodeproj        # Xcode 26.2 or later, iOS 26 simulator or device
```

Without a Firebase project the app still builds and runs on pattern code alone: amounts,
account numbers and times are found, and the steps, call script and sources all work. To use
the models, add your own `GoogleService-Info.plist` and register the App Check debug token
printed in the console; see [docs/SETUP.md](docs/SETUP.md).

```bash
cd Core && swift test                   # parsing, masking, quote checks, rule engine, shipped data
scripts/sim.sh demo demo.mp4 en         # the UI walkthrough, recorded
```

## Limits

- South Korea only. The rules are data (`App/Resources/rulebook.json`), but the parsing of
  amounts and times, the cues for which side a bank is on and the call script are written
  for Korean and for Korean banking, so supporting another country would need new code as
  well as new data.
- It gives information from official sources. It is not legal advice, and the bank or the
  police decide what happens to a request.
- The test reports are fictional. They were written to resemble common fraud types, not
  collected from victims.
- Names and places in your text are not masked before a cloud request, so the app shows you
  the exact text and asks first.
- The default setup uses the no-cost Gemini Developer API tier. Under Google's terms for
  unpaid use, text sent to the cloud may be used to improve Google's products and may be
  read by human reviewers; both cloud screens say so and link to the terms. A real release
  should use a billing-enabled project, where the paid terms apply.
- Pattern code can still be wrong: with no model, if your text states only one amount, the
  app takes it as the amount you sent, even if it was only an offer. Such values are marked "found by
  pattern" for you to confirm.
- iOS 26 only, and the SDK is pinned to firebase-ios-sdk 12.19.3: version 13 moved hybrid
  inference to an interface that needs Xcode 27. On-device inference needs Apple
  Intelligence; phones without it use the pattern path and the consented cloud path.

## What was built during the submission period

This is a new project. The first commit is dated 20 November 2026 and no earlier code was
reused.

## License

Apache-2.0. See [LICENSE](LICENSE).
