#!/usr/bin/env python3
"""Render the README demo. Requires Python 3.9+, Pillow, Bash, and FFmpeg."""

from dataclasses import dataclass
from functools import lru_cache
import math
from pathlib import Path
import subprocess
import tempfile

from PIL import Image, ImageColor, ImageDraw, ImageFilter, ImageFont


ROOT = Path(__file__).resolve().parents[1]
SIZE = (960, 540)
FPS = 24
DURATION = 17
PROFILE = "#17212b"
PAPER = "#f4f1e8"
INK = "#233733"
MACHINES = ("macbook", "threadripper", "dgx-spark-1")
COLORS = ("green", "magenta", "cyan")


@lru_cache(None)
def font(size, style="regular"):
    faces = {
        "regular": [("/System/Library/Fonts/Avenir Next.ttc", 5), ("DejaVuSans.ttf", 0)],
        "bold": [("/System/Library/Fonts/Avenir Next.ttc", 2), ("DejaVuSans-Bold.ttf", 0)],
        "mono": [("/System/Library/Fonts/Menlo.ttc", 0), ("DejaVuSansMono.ttf", 0)],
    }
    for path, index in faces[style]:
        try:
            return ImageFont.truetype(path, size, index=index)
        except OSError:
            continue
    raise RuntimeError(f"Install the DejaVu fonts to render {style} text")


def shell_samples(home):
    """Use the actual CLI output and OSC colors, in three isolated sessions."""
    samples = []
    for i, (name, color) in enumerate(zip(MACHINES, COLORS)):
        env = dict(HOME=home, PATH="/usr/bin:/bin", TERM="xterm-256color",
                   WHEREAMI_NAME=name, WHEREAMI_COLOR=color)
        if i:
            env["SSH_CONNECTION"] = "192.0.2.1 5000 192.0.2.2 22"
        output = subprocess.check_output(
            ["bash", "-c", '. ./whereami.sh || exit 1; [ -n "$SSH_CONNECTION" ] || WHEREAMI_SESSION=local; whereami name && whereami_tint'], env=env, cwd=ROOT
        )
        label, osc = output.split(b"\n", 1)
        if i == 0 and osc == b"\x1b]111\x07":
            background = PROFILE
        elif osc.startswith(b"\x1b]11;#") and osc.endswith(b"\x07"):
            background = osc[5:-1].decode()
        else:
            raise ValueError(f"Unexpected tint emitted for {name}: {osc!r}")
        samples.append((label.decode(), ImageColor.getrgb(background)))
    return samples


def mix(left, right, amount):
    return tuple(round(a + (b - a) * amount) for a, b in zip(left, right))


def desktop():
    # A stationary contour-map wallpaper makes the terminal's color change easy to see.
    small = Image.new("RGB", (120, 68))
    for y in range(small.height):
        for x in range(small.width):
            u, v = x / small.width, y / small.height
            teal = math.exp(-((u + .09) ** 2 * 4 + (v - .65) ** 2 * 2))
            peach = math.exp(-((u - 1.04) ** 2 * 5 + (v - .22) ** 2 * 3))
            color = mix(ImageColor.getrgb(PAPER), (171, 205, 195), teal * .94)
            small.putpixel((x, y), mix(color, (232, 181, 157), peach * .84))
    base = small.resize(SIZE, Image.Resampling.BICUBIC)
    lines = Image.new("RGBA", SIZE)
    pen = ImageDraw.Draw(lines)
    for cx, cy, color in [(-105, 306, (66, 112, 105, 32)), (1040, 108, (138, 91, 79, 33))]:
        for radius in range(44, 500, 24):
            points = []
            for degree in range(361):
                angle = math.radians(degree)
                r = radius * (1 + .07 * math.sin(3 * angle + radius / 260)
                              + .055 * math.cos(5 * angle - radius / 330))
                points.append((cx + r * math.cos(angle), cy + .72 * r * math.sin(angle)))
            pen.line(points, fill=color, width=1)
    base.paste(lines, mask=lines.getchannel("A"))
    shadow = Image.new("L", SIZE)
    ImageDraw.Draw(shadow).rounded_rectangle((82, 60, 878, 378), 16, fill=96)
    base.paste("#263833", mask=shadow.filter(ImageFilter.GaussianBlur(15)))
    d = ImageDraw.Draw(base)
    d.rectangle((0, 0, 960, 28), fill="#f1f1e9")
    d.line((0, 28, 960, 28), fill="#c6cec4")
    d.rounded_rectangle((18, 6, 36, 22), 4, fill=INK)
    d.line([(22, 10), (25, 13), (22, 16)], fill=PAPER, width=1)
    d.line((27, 16, 31, 16), fill=PAPER)
    d.text((47, 14), "Terminal", font=font(15, "bold"), fill=INK, anchor="lm")
    d.text((124, 14), "Shell     Edit     View     Window     Help", font=font(14), fill=INK, anchor="lm")
    d.text((939, 14), "10:24 AM", font=font(14), fill=INK, anchor="rm")
    return base


@dataclass(frozen=True)
class Step:
    start: float
    submit: float
    command: str
    host: int
    caption: str = ""


LOCAL_CAPTION = "Each SSH host has its own terminal color."
STEPS = [
    Step(1.05, 2.45, "ssh threadripper", 1, "SSH into threadripper. The window turns magenta."),
    Step(3.05, 4.10, "whereami name", 1),
    Step(5.50, 6.85, "ssh dgx-spark-1", 2, "A second SSH hop turns the same window cyan."),
    Step(7.60, 8.65, "whereami name", 2),
    Step(10.00, 10.70, "exit", 1, "Exit to threadripper. Its magenta tint returns."),
    Step(12.35, 13.05, "exit", 0, "Back on your Mac, the original background returns."),
    Step(14.45, 15.50, "whereami name", 0),
]


def scene(time, samples):
    lines = [("command", "whereami name"), ("output", samples[0][0])]
    host = 0
    bg = samples[host][1]
    caption = LOCAL_CAPTION
    entry = ""
    typing = False
    for step in STEPS:
        # A local Ctrl-L before the last command makes the loop join naturally.
        if step is STEPS[-1] and time >= 14.28:
            lines.clear()
        if time < step.start:
            break
        if time < step.submit:
            progress = min(1, (time - step.start) / (step.submit - step.start - .17))
            entry = step.command[:int(len(step.command) * progress)]
            typing = True
            break
        lines.append(("command", step.command))
        if step.command == "whereami name":
            lines.append(("output", samples[host][0]))
        elif step.command == "exit":
            lines.append(("notice", f"Connection to {samples[host][0]} closed."))
        if step.caption:
            fade = min(1, (time - step.submit) / .18)
            bg = mix(samples[host][1], samples[step.host][1], fade)
            caption = step.caption
            host = step.host
    if time >= 16.30:
        caption = LOCAL_CAPTION
    return lines, entry, typing, bg, host, caption


def draw_route(d, active):
    centers = (254, 480, 706)
    colors = ("#394d5a", "#85416d", "#19646b")
    for x in (365, 591):
        d.line((x - 20, 481, x + 19, 481), fill="#697a70", width=1)
        d.line([(x + 15, 477), (x + 19, 481), (x + 15, 485)], fill="#697a70", width=1)
    for i, (center, name) in enumerate(zip(centers, MACHINES)):
        selected = i == active
        fill = colors[i] if selected else "#e8e9df"
        fg = "#ffffff" if selected else "#45554f"
        d.rounded_rectangle((center - 80, 463, center + 80, 499), 18, fill=fill,
                            outline=fill if selected else "#abb8ac")
        label_font = font(15, "mono")
        x = round(center - (25 + label_font.getlength(name)) / 2)
        if i == 0:
            d.rounded_rectangle((x, 474, x + 15, 484), 2, outline=fg, width=2)
            d.line((x - 2, 487, x + 17, 487), fill=fg, width=2)
        else:
            for y in (474, 482):
                d.rounded_rectangle((x, y, x + 15, y + 5), 1, outline=fg)
                d.point((x + 3, y + 2), fill=fg)
        d.text((x + 25, 481), name, font=label_font, fill=fg, anchor="lm")


def frame(base, samples, time):
    image = base.copy()
    d = ImageDraw.Draw(image)
    lines, entry, typing, bg, host, caption = scene(time, samples)
    d.rounded_rectangle((80, 51, 880, 369), 14, fill=bg, outline="#242e32", width=1)
    d.rounded_rectangle((80, 51, 880, 93), 14, fill="#30373f")
    d.rectangle((80, 74, 880, 93), fill="#30373f")
    d.line((80, 94, 880, 94), fill="#20272c")
    for x, color in zip((102, 122, 142), ("#fb766b", "#f3c163", "#72c48a")):
        d.ellipse((x - 5, 67, x + 5, 77), fill=color)
    d.text((480, 73), "Terminal — bash", font=font(16, "bold"), fill="#e1e5e8", anchor="mm")
    terminal = font(22, "mono")
    cell = terminal.getlength("0")
    rows = (lines + [("entry", entry)])[-7:]
    for row, (kind, value) in enumerate(rows):
        x, y = 111, 122 + row * 35
        if kind in ("command", "entry"):
            d.text((x, y), "~ $", font=terminal, fill="#b7c5ca", anchor="lm")
            x += 4 * cell
        fg = "#bdc6c9" if kind == "notice" else "#f1f3f1"
        d.text((x, y), value, font=terminal, fill=fg, anchor="lm")
        if kind == "entry" and (typing or time % 1 < .64):
            xx = round(x + terminal.getlength(value) + 1)
            d.rectangle((xx, y - 10, xx + 9, y + 10), fill="#e4e9df")
    d.text((480, 424), caption, font=font(24, "bold"), fill=INK, anchor="mm")
    draw_route(d, host)
    return image


def main():
    mp4 = ROOT / "docs" / "whereami-demo.mp4"
    gif = mp4.with_suffix(".gif")
    base = desktop()
    with tempfile.TemporaryDirectory() as work:
        samples = shell_samples(work)
        video = Path(work) / mp4.name
        loop = Path(work) / gif.name
        args = ["ffmpeg", "-hide_banner", "-loglevel", "error", "-f", "rawvideo",
                "-pixel_format", "rgb24", "-video_size", "960x540", "-framerate", str(FPS),
                "-i", "pipe:0", "-an", "-c:v", "libx264", "-preset", "slow", "-crf", "16",
                "-pix_fmt", "yuv420p", "-movflags", "+faststart", str(video)]
        with subprocess.Popen(args, stdin=subprocess.PIPE) as encoder:
            for index in range(FPS * DURATION):
                encoder.stdin.write(frame(base, samples, index / FPS).tobytes())
            encoder.stdin.close()
            if encoder.wait():
                raise RuntimeError("Could not encode MP4")
        filters = ("fps=12,scale=720:405:flags=lanczos,split[a][b];"
                   "[a]palettegen=max_colors=240[p];"
                   "[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle")
        subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-i", str(video),
                        "-filter_complex", filters, "-loop", "0", str(loop)], check=True)
        mp4.write_bytes(video.read_bytes())
        gif.write_bytes(loop.read_bytes())


if __name__ == "__main__":
    main()
