# Freeze First

**The first hour after a money scam, in South Korea.** You write what happened in your own
words. A model on your iPhone turns it into a few checked facts. The app then shows the
official steps in order, the number to call, and the words to say, with nothing invented.

Built for #BuildHybridAI 2026 with **Firebase AI Logic hybrid inference**: Apple's on-device
model first, Gemini in the cloud only when you allow it.

<!-- SCREENSHOTS -->

## The problem

Someone posing as a prosecutor calls. Twenty minutes later you have sent 3,200,000 won to a
stranger's account. Korean law lets you ask the bank to freeze that account, and money that is
still there can come back to you. Money that has already been withdrawn cannot. So the minutes
after the transfer matter, and they are the minutes in which people do not know which number
to call, what to say, or that a written form is due a few days later.

<!-- STATS -->

Most tools in this space check a suspicious message *before* you pay. This one is for
*after*.

## What the app does

1. **You write what happened**, in Korean or English. A foreign resident can write in
   English and still get a Korean script to read to the bank.
2. **The on-device model reads it** into a small record: kind of fraud, amount, which bank
   the money left, which bank it went to, when, whether you installed something or gave out
   ID details. Each value is shown with the words it was read from, and you can correct it.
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

- **Reading the account** runs on the device with structured output (`@Generable`). If the
  device has no model, the app still finds one amount, one account number and one time with
  plain code and asks you for the rest. A cloud read is offered, never taken silently: you
  see the text with numbers replaced by placeholders such as `[ACCOUNT-1]` before anything
  is sent.
- **Drafting the statement** is on the device by default. With your consent the cloud model
  writes it instead, from the masked text, and the real numbers are put back on the phone.
  If the cloud fails, the phone writes the draft and the screen says the text had already
  been sent.
- **Plain-words explanations** of official text use
  `HybridModel(primary: on-device, secondary: cloud)`. The request contains nothing you
  wrote, so automatic fallback is safe here.
- `HybridModel` is deliberately kept out of the private lane. Its fallback is silent, so
  after a failed cloud attempt the app could not say truthfully whether your text had left
  the phone. There the app calls one model, records the attempt before sending, and falls
  back in the open.
- Every result carries a badge saying which model produced it, and **What left this phone**
  lists every model call and how much was sent, including attempts that failed.

All inference goes through Firebase AI Logic (`App/AI/FirebaseAIService.swift`). App Check is
installed before Firebase starts (debug provider in development, App Attest in release).
Remote Config can change the cloud model name without an app update, and is fetched only on
the way to a cloud request. There is no account, no database and no Analytics SDK. The
incident is stored only on the phone, encrypted at rest and excluded from backups.

## The model quotes, the app decides

A phone number or a deadline that is wrong is worse than none. So:

- For the record, the model never supplies a number. It quotes the words that state the
  amount; code parses them. The quote must be in your text, must hold exactly one amount,
  and that amount must be one your text states, so a model cannot pick "20만 원" out of
  "320만 원". Otherwise the value is dropped and you are asked. The kind of fraud and how
  the money was sent need a quote too, and both can be corrected on the review screen.
- A bank the model points at must be named in your text, and it is put on the sending or
  the receiving side only when the words next to its name say which ("from my … account",
  "to …"). If they do not, the app says it saw the bank and asks you where it belongs.
- The statement is the one place a model writes prose. Any number in it that is not in your
  account raises a warning, and the text is yours to edit.
- Phone numbers come only from a table of bank fraud lines. A number is shown only if it has
  a source page and the date it was checked. Otherwise the app says it has no verified number.
- Steps and deadlines come from a rulebook in which every step cites an official source,
  with the sentence it relies on. A test fails if a step has no official source.
- The call script is a fixed template filled with the facts you confirmed.
- When a model rewrites official text, any number in the rewrite that is not in the original
  causes the rewrite to be rejected.

This also fits Apple's acceptable-use terms for the on-device model, which do not allow
unsupervised decisions in legal or financial matters: the model reads and rewrites, and a
person confirms.

## Measured so far

26 fictional accounts the code was not tuned on, 8 fields each (208 fields). A wrong value
is counted apart from a missing one, because a wrong value is the worse outcome.

| | Correct | Missing | Wrong |
|---|---|---|---|
| Pattern code only, no model | 129 | 76 | 3 |
| Cloud model (`gemini-3.5-flash-lite`, masked text) | 186 | 19 | 3 |
| On-device model | not yet run | | |

An earlier run of the cloud model scored 193 correct with 6 wrong. Four of those six were
a bank placed on the wrong side (sent from or sent to) where the text does not settle it.
The app now keeps the side only when the words next to the bank's name show it, and asks
otherwise, which is why fewer fields are filled and fewer are wrong. Each configuration
was run once; answers varied between runs, and one request in each run timed out. Method,
raw results and what went wrong along the way are in [docs/EVAL_LOG.md](docs/EVAL_LOG.md).


## Run it

See [docs/SETUP.md](docs/SETUP.md). In short: add your own `GoogleService-Info.plist`, run
`xcodegen generate`, open the project in Xcode 26.2 or later, and register the App Check
debug token printed in the console.

```bash
cd Core && swift test    # parsing, masking, quote checks, rule engine, shipped data
```

## Limits

- South Korea only. The rulebook is data (`App/Resources/rulebook.json`), so another
  country is another file, but none has been written.
- It gives information from official sources. It is not legal advice, and the bank or the
  police decide what happens to a request.
- The test accounts are fictional. They were written to resemble common fraud types, not
  collected from victims.
- Names and places in your text are not masked before a cloud request. That is why the app
  shows the exact text and asks.
- The default setup uses the no-cost Gemini Developer API tier. Google's terms for unpaid
  use apply to text sent to the cloud and differ from the paid terms; the consent screen
  links to them. A real release should use a billing-enabled project.
- Pattern code can still be wrong: with no model, an account that states one amount is read
  as having sent that amount, even if it was only an offer. Such values are marked "found by
  pattern" for you to confirm. See `docs/EVAL_LOG.md`.
- iOS 26 only. On-device inference needs Apple Intelligence; phones without it use the
  code-only path and the consented cloud path.

## What was built during the submission period

This is a new project. The first commit is dated 20 November 2026 and no earlier code was
reused.

## License

Apache-2.0. See [LICENSE](LICENSE).
