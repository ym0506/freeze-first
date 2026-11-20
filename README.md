# Freeze First

**The first hour after a money scam, in South Korea.** You write what happened in your own
words. The app turns it into a few checked facts, then shows the official steps in order,
the number to call and the words to say. Phone numbers and deadlines are never written by a
model.

Built for #BuildHybridAI 2026 on **Firebase AI Logic hybrid inference** (iOS, Swift).

![Consent before the cloud, the words each value was read from, the steps, the hybrid rewrite, and what left the phone](docs/screenshots/flow.png)

*Recorded in the iOS 26.5 simulator against a real Firebase project. In this recording the
on-device model did not answer, so the reading shown is the consented cloud read.*

## What has been run, and what has not

| Part | State on 21 November 2026 |
|---|---|
| Pattern code, quote checks, masking, rule engine | 60 unit tests pass |
| Cloud model through Firebase AI Logic, App Check enforced | Run and measured (below) |
| Hybrid fallback (`HybridModel`, on-device first, then cloud) | Run: the on-device attempt failed and the cloud answered |
| The whole flow in the app | A recorded UI test walks through it: `scripts/sim.sh demo` |
| On-device model (Apple Foundation Models through Firebase AI Logic) | **Code written, not yet answered once.** The development Mac has Apple Intelligence off; the simulator reports the model as available and every request fails. The app detects this and says so on its first screen. |

Everything below that describes the on-device model describes what the code does when the
model answers. Nothing about it has been measured.

## The problem

Someone posing as a prosecutor calls. Twenty minutes later you have sent 3,200,000 won to a
stranger's account. Korean law lets you ask the bank to freeze that account, and money that is
still there can come back to you. Money that has already been withdrawn cannot. So the minutes
after the transfer matter, and they are the minutes in which people do not know which number
to call, what to say, or that a written form is due a few days later.

Tools that check a suspicious message before you pay are common. This one is for after.

## What the app does

1. **You write what happened**, in Korean or English. A foreign resident can write in
   English and still get a Korean script to read to the bank.
2. **The text is read into a small record**: kind of fraud, amount, which bank the money
   left, which bank it went to, when, whether you installed something or gave out ID
   details. The on-device model is asked first. If it cannot answer, pattern code fills
   what it can, and a cloud read is offered. Each value is shown with the words it was read
   from, highlighted in your own text, and you can correct it.
3. **The app shows your steps**, chosen by plain rules from a sourced rulebook: who to call
   first, what to say, the written application and its deadline, and what to lock down if
   you shared ID details. A sale that never arrived gets a different path, because the
   payment-freeze law does not cover it.
4. **You can draft the written statement** in formal Korean, on the phone or, if you choose,
   with the cloud model after account and phone numbers have been hidden.

## How Firebase AI Logic hybrid inference is used

Falling back to the cloud is a privacy decision, so the app splits its requests into two
lanes and uses hybrid inference differently in each.

| | Private lane | Public lane |
|---|---|---|
| What is in the request | Your own account of what happened | Official wording only, no personal data |
| On device | Apple's model through `FirebaseAI.SystemLanguageModel` | First choice |
| Cloud | Only after you see the exact masked text and agree | Automatic fallback through `HybridModel` |
| Used for | Reading your account; drafting your statement | Putting an official sentence in plain words |

- **Public lane.** Each step has a button that puts its official sentence in plain words
  through `HybridModel(primary: on-device, secondary: cloud)`. The request holds nothing you
  wrote, so automatic fallback is safe. The answer is labelled with the model that gave it,
  read from the response, and says when the phone was tried first and the cloud answered.
- **Private lane, reading.** The on-device model is asked with structured output
  (`@Generable`). A cloud read is offered, never taken silently: you see the text with
  numbers replaced by placeholders such as `[ACCOUNT-1]`, and what Google's terms allow it to
  do with that text, before anything is sent.
- **Private lane, statement.** On the device by default. With your consent the cloud model
  writes it from the masked text and the real numbers are put back on the phone. If the
  cloud fails, the app says the text had already been sent and tries the on-device model
  when there is one.
- `HybridModel` is deliberately kept out of the private lane. Its fallback is silent, so
  after a failed cloud attempt the app could not say truthfully whether your text had left
  the phone. There the app calls one model, records the attempt before sending, and falls
  back in the open.
- **What left this phone** lists each model request and how many characters were sent. A
  request is written down before it goes out, so one that fails stays listed. A repeat of
  the same request (see below) is not listed twice.
- At launch the app sends the on-device model a one-word test with a fixed prompt. If the
  system reports the model as available and it does not answer, the first screen says that
  instead of "ready".

All inference goes through Firebase AI Logic (`App/AI/FirebaseAIService.swift`;
`FoundationModels` is imported only for the `@Generable` macro). App Check is installed
before Firebase starts. Development builds use the debug provider, which is the only one
exercised so far; release builds are set to use App Attest. Cloud requests give up after 25
to 45 seconds, and a request refused for a just-issued App Check token, or answered with an
empty shape, is sent once more. The cloud model name has a default in code and can be
overridden through Remote Config, which is contacted only on the way to a cloud request.
There is no account, no database and no Analytics SDK. The incident is stored only on the
phone, with iOS complete file protection, and is excluded from backups.

## The model quotes, the app decides

A phone number or a deadline that is wrong is worse than none. So:

- For the record, the model never supplies a number. It quotes the words that state the
  amount and code parses them. The quote must be in your text, must hold exactly one amount,
  and that amount must be one your text states, so a model cannot pick "20만 원" out of
  "320만 원". When money was sent more than once, the model quotes each amount and code adds
  them. A quote that fails these checks is not used. If the model's quote is not in your
  text at all and your text states exactly one amount, pattern code fills it in and marks it
  "found by pattern".
- A bank the model points at must be named in your text, and it is put on the sending or
  the receiving side only when the words next to its name say which ("from my … account",
  "to …"). If they do not, the app says it saw the bank and asks you where it belongs.
- The kind of fraud and how the money was sent need a quote too, and both can be corrected
  on the review screen.
- Bank numbers come only from a table. Each of the 19 was found on the bank's own website
  on 21 November 2026 (for a few banks it is the general incident line, not a line named for
  fraud), and the table keeps that page and date; a bank without them is shown as "no
  verified number". The police numbers 112 and 1394 are fixed in the rulebook with their
  sources.
- Steps and deadlines come from a rulebook in which every step cites a source and the
  sentence relied on, and a test fails if a step has none or states a number its sources do
  not. The quotes were compared with the pages by hand; nothing checks them automatically.
- The call script is a fixed template filled with the facts you confirmed.
- A model writes prose in two places: the plain-words rewrite of official text, and the
  draft statement. A rewrite containing a number that is not in the original is not shown.
  A draft containing a number that is not in your account gets a warning, and the text is
  yours to edit. Both checks look at digits; a number spelled out in words would pass.

## Measured so far

26 fictional accounts, 8 fields each (208 fields), kept apart from the 14 used while writing
the rules. They were not read when rules were written, and their totals were looked at
twice: after the first cloud run, and after the bank-side rule that the first run led to. A
wrong value is counted apart from a missing one, because a wrong value is the worse outcome.

| | Correct | Missing | Wrong |
|---|---|---|---|
| Pattern code only, no model | 129 | 76 | 3 |
| Cloud model (`gemini-3.5-flash-lite`, masked text) | 186 | 19 | 3 |
| On-device model | not yet run | | |

Of the 24 accounts where there is a kind of fraud to name, pattern code names none and the
cloud model names 22 correctly.

An earlier run of the cloud model scored 193 correct with 6 wrong. Four of those six were
a bank placed on the wrong side where the text does not settle it. The app now keeps the
side only when the words next to the bank's name show it, and asks otherwise, which is why
fewer fields are filled and fewer are wrong. Each configuration was run once; answers varied
between runs, and one request in each run timed out. The quality of the draft statement and
of the plain-words rewrite has not been measured. Method, raw results and what went wrong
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
  for Korean and for Korean banking, so another country means code as well as data.
- It gives information from official sources. It is not legal advice, and the bank or the
  police decide what happens to a request.
- The test accounts are fictional. They were written to resemble common fraud types, not
  collected from victims.
- Names and places in your text are not masked before a cloud request. That is why the app
  shows the exact text and asks.
- The default setup uses the no-cost Gemini Developer API tier. Under Google's terms for
  unpaid use, text sent to the cloud may be used to improve Google's products and may be
  read by human reviewers; both cloud screens say so and link to the terms. A real release
  should use a billing-enabled project, where the paid terms apply.
- Pattern code can still be wrong: with no model, an account that states one amount is read
  as having sent that amount, even if it was only an offer. Such values are marked "found by
  pattern" for you to confirm.
- iOS 26 only, and the SDK is pinned to firebase-ios-sdk 12.19.3: version 13 moved hybrid
  inference to an interface that needs Xcode 27. On-device inference needs Apple
  Intelligence; phones without it use the pattern path and the consented cloud path.

## What was built during the submission period

This is a new project. The first commit is dated 20 November 2026 and no earlier code was
reused.

## License

Apache-2.0. See [LICENSE](LICENSE).
