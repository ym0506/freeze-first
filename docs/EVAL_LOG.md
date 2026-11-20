# Evaluation log

Every run is listed here with its date, what it measured and what it did not. Numbers are
never replaced; a later run gets a new entry.

The cases are in `App/Resources/eval_cases.json`: 40 fictional accounts (26 Korean, 14
English) with the answers a careful reader would give. They were written and labelled
separately from the app's prompt and code, from a written labelling guide. 14 are marked
`dev` and may be looked at while changing prompts or code. 26 are marked `held`.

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

## Not yet run

- On-device model (Apple Foundation Models through Firebase AI Logic).
- Cloud model (Gemini through Firebase AI Logic).
- Phone numbers stated from memory by each model, compared with the bank table.

These need a device with Apple Intelligence switched on and a Firebase project. The runner
is in the app (`App/Eval/EvalView.swift`).
