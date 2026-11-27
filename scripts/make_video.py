#!/usr/bin/env python3
"""Turn a recording made by `scripts/sim.sh demo` into the demo video.

    python3 scripts/make_video.py <raw.mp4> <out.mp4> [--fallback <raw2.mp4> <marks2.txt> <start2.txt>] [--srt <out.srt>]

Reads build/record_start.txt and build/marks.txt (written by sim.sh demo). Each
caption appears when that part of the walkthrough starts, stretches of waiting
that the test marked with "cut:" are left out, and title cards are added at the
start and the end. The captions say what is on screen; nothing here claims more
than the recording shows.

With --fallback, the plain-words part of an earlier recording, made while the
on-device model did not answer, is put after the same part of this one, so the
video shows both ways HybridModel can go. Its caption says when it was recorded.

With --srt, the same words are also written as an English subtitle file, timed
to the video, for uploading next to it.
"""
import pathlib, subprocess, sys, tempfile, textwrap
from PIL import Image, ImageDraw, ImageFont

ROOT = pathlib.Path(__file__).resolve().parent.parent
W, H = 1920, 1080
PAPER, CARD, INK, SOFT = "#F4F1EC", "#FFFFFF", "#151B26", "#5E6672"
RED, GREEN, BLUE, LINE = "#B93214", "#1F6B4F", "#1F52BF", "#D9D4CB"
FOOT = "Built with Firebase AI Logic hybrid inference  ·  #BuildHybridAI"

# key: (title, body, colour). The body is read in the time the part is on screen.
CAPTIONS = {
    "home": ("Freeze First", "An iOS app for the hour after the transfer. At launch it asks the on-device model for one word and says whether it answered.", INK),
    "write": ("Write what happened", "In your own words, in English or Korean. Nothing you write leaves the phone unless you say so.", INK),
    "noDevice": ("The app tests the model before trusting it", "At launch it asks the on-device model one word. In this recording that model does not answer, so the app says so and reads by pattern.", INK),
    "consent": ("The cloud is a choice", "You see the exact text, with the account number hidden, and what Google may do with it, before anything is sent.", BLUE),
    "review": ("The model quotes, code reads", "Every value shows the words it came from, highlighted in your own text. The model never supplies a number.", GREEN),
    "reviewDevice": ("Read on this iPhone", "Apple's on-device model, through Firebase AI Logic. The model quotes your words, code reads the numbers from them, and each value is highlighted in your text. Nothing left the phone.", GREEN),
    "plan": ("Who to call, in order", "Phone numbers come from a table checked against each bank's own website, never from a model.", RED),
    "hybrid": ("Hybrid inference, where it is safe", "The law's sentence holds no personal data, so HybridModel tries the iPhone first and falls back to the cloud. Here the iPhone answered but named a different public body than the original, so the app does not show it.", BLUE),
    "hybridFallback": ("The same request, without the on-device model", "Recorded earlier the same day, before Apple Intelligence was switched on: the iPhone was tried first and did not answer, so HybridModel passed the sentence to Gemini.", BLUE),
    "script": ("What to say", "A script in Korean, built from a fixed template and the facts you confirmed, to read out or show to the bank.", INK),
    "deadline": ("The written form: 3 business days", "Counted in Korean time from when you mark the phone request done. Until then the app counts from today.", RED),
    "statement": ("The written statement", "It can be written on the phone. Here the cloud option is switched on: you see the exact text first, with numbers hidden, and they are put back on the phone.", INK),
    "draft": ("The draft, in formal Korean", "Written by the cloud model from the confirmed facts, and yours to correct.", INK),
    "ledger": ("What left this phone", "Each model request is written down before it is sent, failed ones too: on the iPhone, with nothing sent, or in the cloud, with the number of characters sent.", INK),
    "goodsWrite": ("A different fraud", "Goods paid for that never arrived.", INK),
    "goods": ("A different path", "The freeze law does not cover a sale that never arrived. The app knows the difference and gives the police route instead.", RED),
}

# Captions that start a step get a number, counted in the order they appear,
# so the cloud-only and the on-device recordings are both numbered 1, 2, 3...
NUMBERED = {"write", "consent", "review", "reviewDevice", "plan", "hybrid", "statement", "ledger"}

INTRO = [
    (6.5, "A caller says he is a prosecutor.", "Twenty minutes later you have sent 3,200,000 won to a stranger's account."),
    (8.0, "In Korea the bank can freeze that account.", "Money still in it can come back. But which number do you call, what do you say, and what is due three business days later?"),
]


def font(size, bold=False):
    return ImageFont.truetype("/System/Library/Fonts/Helvetica.ttc", size, index=1 if bold else 0)


def panel(path, title, body, color):
    img = Image.new("RGB", (W, H), PAPER)
    d = ImageDraw.Draw(img)
    x = 700
    title_lines = textwrap.wrap(title, 24)
    body_lines = textwrap.wrap(body, 38)
    height = len(title_lines) * 96 + 36 + len(body_lines) * 68
    y = max(190, (H - height) // 2)
    d.text((x, y - 80), "FREEZE FIRST", font=font(30, True), fill=SOFT)
    for line in title_lines:
        d.text((x, y), line, font=font(78, True), fill=color)
        y += 96
    y += 36
    for line in body_lines:
        d.text((x, y), line, font=font(48), fill=INK)
        y += 68
    d.text((x, H - 100), FOOT, font=font(28), fill=SOFT)
    img.save(path)


def title_card(path, title, body):
    img = Image.new("RGB", (W, H), PAPER)
    d = ImageDraw.Draw(img)
    x, y = 200, 300
    for line in textwrap.wrap(title, 34):
        d.text((x, y), line, font=font(92, True), fill=INK)
        y += 112
    y += 40
    for line in textwrap.wrap(body, 52):
        d.text((x, y), line, font=font(56), fill=SOFT)
        y += 78
    img.save(path)


def lanes_card(path):
    img = Image.new("RGB", (W, H), PAPER)
    d = ImageDraw.Draw(img)
    d.text((140, 110), "Falling back to the cloud means text leaves the phone.", font=font(60, True), fill=INK)
    d.text((140, 190), "So Freeze First uses Firebase AI Logic hybrid inference in two lanes.", font=font(44), fill=SOFT)
    boxes = [
        (140, GREEN, "What you wrote", ["Apple's on-device model first.", "The cloud only after you see the", "masked text and agree.", "No silent fallback."]),
        (1000, BLUE, "Official wording", ["No personal data, so HybridModel:", "on-device first, Gemini in the", "cloud if the phone cannot.", "The label says which answered."]),
    ]
    for x, color, head, lines in boxes:
        d.rounded_rectangle((x, 320, x + 780, 900), radius=36, fill=CARD, outline=LINE, width=3)
        d.text((x + 50, 370), head, font=font(64, True), fill=color)
        y = 480
        for line in lines:
            d.text((x + 50, y), line, font=font(44), fill=INK)
            y += 70
    d.text((140, H - 100), FOOT, font=font(28), fill=SOFT)
    img.save(path)


def end_card(path):
    img = Image.new("RGB", (W, H), PAPER)
    d = ImageDraw.Draw(img)
    d.text((140, 90), "Measured, with the misses", font=font(72, True), fill=INK)
    d.text((140, 185), "26 fictional reports kept apart from rule-writing, 208 fields. Wrong values counted apart from missing ones.", font=font(36), fill=SOFT)
    rows = [("", "Correct", "Missing", "Wrong")] + [tuple(r) for r in RESULTS]
    y = 290
    for i, row in enumerate(rows):
        if i:
            d.line((140, y - 16, 1780, y - 16), fill=LINE, width=3)
        d.text((140, y), row[0], font=font(46, i == 0), fill=INK)
        for j, cell in enumerate(row[1:]):
            d.text((1060 + j * 260, y), cell, font=font(46, True), fill=SOFT if i == 0 else INK)
        y += 96
    notes = [
        "The on-device model always takes its most likely answer, so it was run once; the cloud varies, so three times.",
        "This video leaves out the waiting. A read took about 3.4 seconds on the device and 1.7 in the cloud.",
        "79 unit tests. Rulebook with sources. 19 bank numbers checked on each bank's own website.",
        "Code, rules, sources and the evaluation log are in the repository linked on this page.",
    ]
    y += 30
    for n in notes:
        d.text((140, y), n, font=font(34), fill=SOFT if n is not notes[-1] else INK)
        y += 58
    d.text((140, H - 100), FOOT, font=font(28), fill=SOFT)
    img.save(path)


# Filled from docs/EVAL_LOG.md; one line per configuration that was run.
RESULTS = [
    ["Pattern code only, no model", "129", "76", "3"],
    ["On-device model (Apple), 1 run", "154", "47", "7"],
    ["Cloud model, masked text, 3 runs", "187–188", "17–18", "3"],
]


def run(cmd):
    subprocess.run(cmd, check=True)


def read_marks(marks_file, start_file):
    start = float(start_file.read_text())
    marks = []
    for line in marks_file.read_text().splitlines():
        _, t, key = line.split()
        marks.append((float(t) - start, key))
    return sorted(marks)


def steady(raw, out):
    # A screen recording holds no frames while the screen is still, so a clip cut
    # from it would start empty. Fill it to a constant 30 frames a second first.
    run(["ffmpeg", "-v", "error", "-y", "-i", raw, "-vf",
         "fps=30,tpad=stop_mode=clone:stop_duration=60,scale=-2:1040,setsar=1",
         "-c:v", "libx264", "-crf", "18", "-preset", "veryfast", "-pix_fmt", "yuv420p", str(out)])
    return str(out)


def still(png, seconds, out):
    run(["ffmpeg", "-v", "error", "-y", "-loop", "1", "-t", f"{seconds:.2f}", "-i", str(png),
         "-r", "30", "-c:v", "libx264", "-crf", "20", "-pix_fmt", "yuv420p", str(out)])


def main():
    args = sys.argv[1:]
    raw, out = args[0], args[1]
    marks = read_marks(ROOT / "build/marks.txt", ROOT / "build/record_start.txt")
    if not marks or marks[-1][1] != "stop":
        sys.exit("the walkthrough did not reach its end (no 'stop' mark); record it again")
    tmp = pathlib.Path(tempfile.mkdtemp())
    clips = []
    raw = steady(raw, tmp / "steady.mp4")
    fallback = None
    if "--fallback" in args:
        k = args.index("--fallback")
        fb_raw, fb_marks, fb_start = args[k + 1:k + 4]
        fb = read_marks(pathlib.Path(fb_marks), pathlib.Path(fb_start))
        at = [n for n, (_, key) in enumerate(fb) if key == "hybrid"]
        if not at:
            sys.exit("the --fallback recording has no 'hybrid' mark")
        n = at[0]
        fallback = (steady(fb_raw, tmp / "steady_fb.mp4"), fb[n][0], min(fb[n + 1][0], fb[n][0] + 11.0))

    subs = {}  # clip -> the words shown on it, for --srt
    for i, (seconds, title, body) in enumerate(INTRO):
        png = tmp / f"intro{i}.png"
        title_card(png, title, body)
        clips.append(tmp / f"a{i}.mp4")
        still(png, seconds, clips[-1])
        subs[clips[-1]] = f"{title}\n{body}"
    lanes_card(tmp / "lanes.png")
    clips.append(tmp / "a_lanes.mp4")
    still(tmp / "lanes.png", 9.0, clips[-1])
    subs[clips[-1]] = LANES_TEXT

    caption, shown, number = None, 0, 0
    shown_titles = {}

    def captioned(source, t, end, key, clip):
        nonlocal shown, number
        png = tmp / f"p_{key}.png"
        if not png.exists():
            title, body, color = CAPTIONS[key]
            if key in NUMBERED:
                number += 1
                title = f"{number}  {title}"
            panel(png, title, body, color)
            shown_titles[key] = title
            shown += 1
        subs[clip] = f"{shown_titles[key]}\n{CAPTIONS[key][1]}"
        run(["ffmpeg", "-v", "error", "-y", "-ss", f"{t:.2f}", "-to", f"{end:.2f}", "-i", source,
             "-loop", "1", "-t", f"{end - t:.2f}", "-i", str(png), "-filter_complex",
             "[1:v][0:v]overlay=x=110:y=20:shortest=1[v]",
             "-map", "[v]", "-r", "30", "-c:v", "libx264", "-crf", "20", "-pix_fmt", "yuv420p", str(clip)])
        clips.append(clip)

    for i, (t, key) in enumerate(marks[:-1]):
        if key in CAPTIONS:
            caption = key
        end = marks[i + 1][0]
        if key.startswith("cut:") or key in ("end", "stop") or caption is None or end - t < 0.3:
            continue
        captioned(raw, t, end, caption, tmp / f"c{i:02d}.mp4")
        if key == "hybrid" and fallback:
            captioned(fallback[0], fallback[1], fallback[2], "hybridFallback", tmp / f"c{i:02d}fb.mp4")

    end_card(tmp / "end.png")
    clips.append(tmp / "z_end.mp4")
    still(tmp / "end.png", 10.0, clips[-1])
    subs[clips[-1]] = end_text()

    listing = tmp / "list.txt"
    listing.write_text("".join(f"file '{c}'\n" for c in clips))
    run(["ffmpeg", "-v", "error", "-y", "-f", "concat", "-safe", "0", "-i", str(listing),
         "-c:v", "libx264", "-crf", "22", "-preset", "medium", "-pix_fmt", "yuv420p",
         "-movflags", "+faststart", out])
    length = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", out],
                            capture_output=True, text=True).stdout.strip()
    print(f"{out}: {float(length):.0f} s, {shown} captions, {len(clips)} clips")
    if "--srt" in args:
        write_srt(args[args.index("--srt") + 1], clips, subs)


LANES_TEXT = ("Falling back to the cloud means text leaves the phone. So Freeze First uses Firebase AI Logic "
              "hybrid inference in two lanes.\nWhat you wrote: Apple's on-device model first; the cloud only "
              "after you see the masked text and agree; no silent fallback. Official wording: no personal data, "
              "so HybridModel: on-device first, Gemini in the cloud if the phone cannot.")


def end_text():
    rows = "; ".join(f"{r[0]}: {r[1]} correct, {r[2] or '0'} missing, {r[3] or '0'} wrong" for r in RESULTS)
    return ("Measured, with the misses. 26 fictional reports kept apart from rule-writing, 208 fields.\n" + rows + ".")


def write_srt(path, clips, subs):
    """One cue per run of clips showing the same words, timed by each clip's real length."""
    def length(c):
        return float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0",
                                     str(c)], capture_output=True, text=True).stdout.strip())

    def stamp(x):
        ms = int(round(x * 1000))
        return f"{ms // 3600000:02d}:{ms // 60000 % 60:02d}:{ms // 1000 % 60:02d},{ms % 1000:03d}"

    cues, t = [], 0.0
    for c in clips:
        d = length(c)
        text = subs.get(c, "")
        if cues and cues[-1][2] == text:
            cues[-1][1] = t + d
        else:
            cues.append([t, t + d, text])
        t += d
    with open(path, "w") as f:
        for n, (a, b, text) in enumerate([c for c in cues if c[2]], 1):
            f.write(f"{n}\n{stamp(a)} --> {stamp(b)}\n{text}\n\n")
    print(f"{path}: {len(cues)} subtitles")


if __name__ == "__main__":
    main()
