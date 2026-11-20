#!/usr/bin/env python3
"""Lay English captions beside a recording made by `scripts/sim.sh demo`.

    python3 scripts/make_video.py <raw.mp4> <out.mp4>

Reads build/record_start.txt and build/marks.txt (written by sim.sh demo), so
each caption appears when that part of the walkthrough starts. The captions say
what is on screen; nothing here claims more than the recording shows.
"""
import subprocess, sys, textwrap, pathlib, tempfile
from PIL import Image, ImageDraw, ImageFont

ROOT = pathlib.Path(__file__).resolve().parent.parent
W, H = 1920, 1080
PAPER, INK, SOFT, RED, GREEN, BLUE = "#F4F1EC", "#151B26", "#5E6672", "#B93214", "#1F6B4F", "#1F52BF"

CAPTIONS = {
    "home": ("Freeze First", "The first hour after a money scam, in South Korea.", INK),
    "write": ("1  Write what happened", "In your own words, in English or Korean. Nothing you write leaves the phone unless you say so.", INK),
    "noDevice": ("No on-device answer here", "In this recording the on-device model does not answer, and the app says so. Amounts, account numbers and times are still found by pattern.", RED),
    "consent": ("2  The cloud is a choice", "Falling back to the cloud is a privacy decision. You see the exact text, with the account number hidden, before anything is sent.", BLUE),
    "review": ("3  The model quotes, the app decides", "Every value is shown with the words it was read from. The model never supplies a number: code reads it from your own words.", GREEN),
    "reviewDevice": ("2  Read on this iPhone", "Apple's on-device model, through Firebase AI Logic, reads the text. Every value is shown with the words it came from. Nothing left the phone.", GREEN),
    "plan": ("4  Who to call, in order", "Steps and deadlines come from a sourced rulebook. Phone numbers come from a table checked against each bank's own page, never from a model.", RED),
    "script": ("What to say", "A script in Korean, built from a fixed template and the facts you confirmed, to read out or show to the bank.", INK),
    "hybrid": ("5  Hybrid inference, where it is safe", "Official wording holds no personal data, so Firebase AI Logic's HybridModel may answer on the iPhone or fall back to the cloud. The badge says which one answered.", BLUE),
    "deadline": ("The written form is due in 3 business days", "Counted in Korean time, with the law's own sentence one tap away.", RED),
    "statement": ("6  The written statement", "Drafted from the confirmed facts. With the cloud option, numbers are hidden first and put back on the phone.", INK),
    "ledger": ("7  What left this phone", "Every model call and how much was sent, including attempts that failed.", INK),
    "end": ("Measured, with the misses", "26 held-out accounts, 208 fields. Pattern code alone: 129 correct, 3 wrong. With the cloud model: 186 correct, 3 wrong. Code, rulebook and sources are in the repository.", INK),
}


def font(size, bold=False):
    return ImageFont.truetype("/System/Library/Fonts/Helvetica.ttc", size, index=1 if bold else 0)


def panel(path, title, body, color):
    img = Image.new("RGB", (W, H), PAPER)
    d = ImageDraw.Draw(img)
    x = 740
    title_lines = textwrap.wrap(title, 22)
    body_lines = textwrap.wrap(body, 36)
    height = len(title_lines) * 100 + 36 + len(body_lines) * 70
    y = max(190, (H - height) // 2)
    d.text((x, y - 80), "FREEZE FIRST", font=font(30, True), fill=SOFT)
    for line in title_lines:
        d.text((x, y), line, font=font(82, True), fill=color)
        y += 100
    y += 36
    for line in body_lines:
        d.text((x, y), line, font=font(50), fill=INK)
        y += 70
    d.text((x, H - 110), "Built with Firebase AI Logic hybrid inference  ·  #BuildHybridAI", font=font(28), fill=SOFT)
    img.save(path)


def main():
    raw, out = sys.argv[1], sys.argv[2]
    start = float((ROOT / "build/record_start.txt").read_text())
    marks = []
    for line in (ROOT / "build/marks.txt").read_text().splitlines():
        _, t, key = line.split()
        marks.append((float(t) - start, key))
    marks.sort()
    stop = next(t for t, k in marks if k == "stop")
    begin = max(0.0, marks[0][0] - 0.5)
    shown = [(t, k) for t, k in marks if k in CAPTIONS]
    tmp = pathlib.Path(tempfile.mkdtemp())
    inputs, filters = ["-ss", f"{begin:.2f}", "-to", f"{stop:.2f}", "-i", raw], []
    last = "bg0"
    for i, (t, key) in enumerate(shown):
        p = tmp / f"p{i}.png"
        panel(p, *CAPTIONS[key])
        inputs += ["-loop", "1", "-t", f"{stop - begin:.2f}", "-i", str(p)]
        a = t - begin
        b = (shown[i + 1][0] - begin) if i + 1 < len(shown) else stop - begin
        if i == 0:
            filters.append(f"[1:v]format=yuv420p[bg0]")
        else:
            filters.append(f"[{last}][{i + 1}:v]overlay=enable='between(t,{a:.2f},{b:.2f})'[bg{i}]")
            last = f"bg{i}"
    filters.append("[0:v]scale=-2:980,setsar=1[phone]")
    filters.append(f"[{last}][phone]overlay=x=150:y=50:shortest=1[v]")
    cmd = ["ffmpeg", "-v", "error", "-y", *inputs, "-filter_complex", ";".join(filters),
           "-map", "[v]", "-r", "30", "-c:v", "libx264", "-crf", "22", "-preset", "medium",
           "-pix_fmt", "yuv420p", "-movflags", "+faststart", out]
    subprocess.run(cmd, check=True)
    print(f"{out}: {stop - begin:.0f} s, {len(shown)} captions")


if __name__ == "__main__":
    main()
