#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.14"
# dependencies = []
# ///
# ABOUTME: Encoder and format bake-off: renders the same clips with every available tool.
# ABOUTME: Writes sizes, encode times and a side-by-side HTML page to .llm/bakeoff/.

import html
import json
import shutil
import subprocess
import sys
import time
from dataclasses import dataclass
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
SAMPLES = REPO / "samples"
OUT = REPO / ".llm" / "bakeoff"
FRAMES_TOOL = Path("/tmp/muto-build/tools/frames")
MUTO = Path("/tmp/muto-build/spm/release/muto")
SECONDS = 4.0


@dataclass(frozen=True)
class Clip:
    name: str
    source: str
    start: float
    fps: int
    max_dimension: int
    fps_comparison: bool = False


CLIPS = [
    Clip("film-25", "huge.mp4", 1800, 25, 640),
    Clip("meme1-25", "meme1.mp4", 10, 25, 640),
    Clip("meme2-30", "meme2.mp4", 30, 30, 640),
    Clip("iphone-30", "iphone.mov", 2, 30, 640, fps_comparison=True),
    Clip("screen-30", "screen-recording.mp4", 2, 30, 960, fps_comparison=True),
    Clip("talk-30", "talking-head 432-439.mp4", 275.5, 30, 640),
    Clip("dark-24", "dark 911-917.mp4", 551.5, 24, 640),
]
COMPARISON_RATES = [25, 20]


def run(command: list[str]) -> float:
    """Runs a command and returns its wall time in seconds."""
    started = time.perf_counter()
    result = subprocess.run(command, capture_output=True, text=True)
    if result.returncode != 0:
        sys.exit(f"failed: {' '.join(command)}\n{result.stderr[-2000:]}")
    return time.perf_counter() - started


def have(tool: str) -> bool:
    return shutil.which(tool) is not None


def build_frames_tool() -> None:
    source = Path(__file__).with_name("frames.swift")
    if FRAMES_TOOL.exists() and FRAMES_TOOL.stat().st_mtime > source.stat().st_mtime:
        return
    FRAMES_TOOL.parent.mkdir(parents=True, exist_ok=True)
    run(["swiftc", "-O", str(source), "-o", str(FRAMES_TOOL)])


def extract(clip: Clip, fps: int) -> Path:
    frame_dir = OUT / "frames" / f"{clip.name}-{fps}fps"
    if frame_dir.exists():
        shutil.rmtree(frame_dir)
    frame_dir.mkdir(parents=True)
    count = round(SECONDS * fps)
    run([str(FRAMES_TOOL), "extract", str(SAMPLES / clip.source), str(clip.start), str(count),
         str(fps), str(clip.max_dimension), str(frame_dir)])
    return frame_dir


def ffmpeg_frames(frame_dir: Path, fps: int) -> list[str]:
    return ["ffmpeg", "-y", "-v", "error", "-framerate", str(fps), "-i", str(frame_dir / "f_%04d.png")]


def encoders(frame_dir: Path, fps: int) -> dict[str, tuple[str, list[str]]]:
    """Maps a label to (file extension, command with OUTPUT as a placeholder)."""
    pngs = [str(p) for p in sorted(frame_dir.glob("*.png"))]
    global_palette = "split[a][b];[a]palettegen=stats_mode=diff[p];[b][p]paletteuse=dither=sierra2_4a:diff_mode=rectangle"
    frame_palette = "split[a][b];[a]palettegen=stats_mode=single[p];[b][p]paletteuse=new=1:dither=sierra2_4a"
    found = {
        "gif imageio": ("gif", [str(FRAMES_TOOL), "gif", str(frame_dir), str(1 / fps), "OUTPUT"]),
        "gif ffmpeg one palette": ("gif", ffmpeg_frames(frame_dir, fps) + ["-vf", global_palette, "-loop", "0", "OUTPUT"]),
        "gif ffmpeg palette per frame": ("gif", ffmpeg_frames(frame_dir, fps) + ["-vf", frame_palette, "-loop", "0", "OUTPUT"]),
        "apng": ("png",ffmpeg_frames(frame_dir, fps) + ["-plays", "0", "-f", "apng", "OUTPUT"]),
        "avif svt-av1 crf 30": ("avif", ffmpeg_frames(frame_dir, fps)
                                + ["-c:v", "libsvtav1", "-crf", "30", "-pix_fmt", "yuv420p", "OUTPUT"]),
    }
    if have("gifski"):
        found["gif gifski q90"] = ("gif", ["gifski", "--quiet", "--fps", str(fps), "--quality", "90", "-o", "OUTPUT"] + pngs)
        found["gif gifski q100"] = ("gif", ["gifski", "--quiet", "--fps", str(fps), "--quality", "100", "-o", "OUTPUT"] + pngs)
    if MUTO.exists():
        for quality in (90, 100):
            found[f"gif muto q{quality}"] = ("gif", [str(MUTO), "encode-frames", str(frame_dir), "--fps", str(fps),
                                                     "--quality", str(quality), "--encoder", "muto", "-o", "OUTPUT"])
    if have("img2webp"):
        delay = str(round(1000 / fps))
        found["webp lossy q75"] = ("webp", ["img2webp", "-loop", "0", "-lossy", "-q", "75", "-m", "4", "-d", delay] + pngs + ["-o", "OUTPUT"])
        found["webp lossless"] = ("webp", ["img2webp", "-loop", "0", "-lossless", "-m", "4", "-d", delay] + pngs + ["-o", "OUTPUT"])
    return found


def slug(label: str) -> str:
    return label.replace(" ", "-")


def encode_all(clip: Clip, fps: int, wanted=lambda label: True, squeeze: bool = True) -> list[dict]:
    frame_dir = extract(clip, fps)
    rows = []
    for label, (extension, command) in encoders(frame_dir, fps).items():
        if not wanted(label):
            continue
        output = OUT / f"{clip.name}-{fps}fps--{slug(label)}.{extension}"
        seconds = run([str(output) if part == "OUTPUT" else part for part in command])
        row = {"clip": clip.name, "fps": fps, "encoder": label, "file": output.name,
               "bytes": output.stat().st_size, "seconds": round(seconds, 2)}
        if extension == "gif":
            measured = subprocess.run([str(FRAMES_TOOL), "measure", str(frame_dir), str(output)], capture_output=True, text=True)
            row |= json.loads(measured.stdout) if measured.returncode == 0 else {}
        rows.append(row)
        if squeeze and extension == "gif" and have("gifsicle"):
            for suffix, flags in (("gifsicle O3", ["-O3"]), ("gifsicle O3 lossy 80", ["-O3", "--lossy=80"])):
                squeezed = OUT / f"{clip.name}-{fps}fps--{slug(label)}--{slug(suffix)}.gif"
                extra = run(["gifsicle", *flags, str(output), "-o", str(squeezed)])
                rows.append({"clip": clip.name, "fps": fps, "encoder": f"{label} + {suffix}", "file": squeezed.name,
                             "bytes": squeezed.stat().st_size, "seconds": round(seconds + extra, 2)})
    return rows


def best_gif_encoder() -> str:
    return "gif gifski q90" if have("gifski") else "gif ffmpeg one palette"


def kilobytes(count: int) -> str:
    return f"{count / 1000:,.0f} kB"


def write_report(rows: list[dict]) -> None:
    (OUT / "results.json").write_text(json.dumps(rows, indent=2))
    lines = ["# Bake-off results", "", f"Each clip is {SECONDS:g} seconds.", ""]
    page = ["<!doctype html><meta charset='utf-8'><title>Muto bake-off</title>",
            "<style>body{font:14px -apple-system;background:#1c1c1e;color:#eee;margin:24px}"
            "section{margin-bottom:48px}.grid{display:flex;flex-wrap:wrap;gap:16px}"
            "figure{margin:0}figcaption{padding:4px 0;max-width:320px}img{max-width:480px;display:block}</style>",
            "<h1>Muto bake-off</h1>"]
    groups: dict[tuple[str, int], list[dict]] = {}
    for row in rows:
        groups.setdefault((row["clip"], row["fps"]), []).append(row)
    for (clip, fps), group in groups.items():
        lines += [f"## {clip} at {fps} fps", "", "| Encoder | Size | Encode time |", "|---|---:|---:|"]
        page += [f"<section><h2>{html.escape(clip)} at {fps} fps</h2><div class='grid'>"]
        for row in sorted(group, key=lambda r: r["bytes"]):
            lines.append(f"| {row['encoder']} | {kilobytes(row['bytes'])} | {row['seconds']:.2f} s |")
            page.append(f"<figure><img src='{html.escape(row['file'])}'><figcaption>{html.escape(row['encoder'])}<br>"
                        f"{kilobytes(row['bytes'])}, {row['seconds']:.2f} s</figcaption></figure>")
        lines.append("")
        page.append("</div></section>")
    (OUT / "report.md").write_text("\n".join(lines))
    (OUT / "index.html").write_text("\n".join(page))


def gif_width(path: Path) -> int:
    """Reads the canvas width from a GIF header."""
    with path.open("rb") as file:
        return int.from_bytes(file.read(8)[6:8], "little")


def rank_sections(rows: list[dict]) -> list[dict]:
    """Groups the GIF rows into one section per encoder comparison and per frame rate comparison."""
    def item(row: dict, name: str) -> dict:
        return {"name": name, "file": row["file"], "bytes": row["bytes"], "width": gif_width(OUT / row["file"]),
                "lossy": row["encoder"].endswith("lossy 80")}

    # A lossless gifsicle pass leaves every pixel as it was, so it is not a separate picture to rank.
    gifs = [row for row in rows if row["encoder"].startswith("gif") and not row["encoder"].endswith("gifsicle O3")]
    sections = []
    for clip in CLIPS:
        mine = [row for row in gifs if row["clip"] == clip.name]
        sections.append({
            "id": f"{clip.name}-encoders", "title": f"{clip.name}: encoders at {clip.fps} fps",
            "seconds": SECONDS, "fps": clip.fps, "kind": "encoders",
            "note": "Same frames, different encoders. Look at gradients, skin, fine texture and any flicker.",
            "items": [item(row, row["encoder"]) for row in mine if row["fps"] == clip.fps],
        })
    for clip in CLIPS:
        rates = [row for row in gifs if row["clip"] == clip.name and row["encoder"] == best_gif_encoder()]
        if len({row["fps"] for row in rates}) > 1:
            sections.append({
                "id": f"{clip.name}-rates", "title": f"{clip.name}: frame rates for a 60 fps source",
                "seconds": SECONDS, "fps": clip.fps, "kind": "rates",
                "note": "Same encoder, different frame rates. Look at how smooth the motion is.",
                "items": [item(row, f"{row['fps']} fps, {row['encoder']}") for row in rates],
            })
    return sections


def write_rank_page(rows: list[dict]) -> Path:
    template = Path(__file__).with_name("rank.template.html").read_text()
    page = OUT / "rank.html"
    page.write_text(template.replace("/*SECTIONS*/[]", json.dumps(rank_sections(rows), indent=1)))
    return page


def rerun_only(prefix: str, clip_name: str | None) -> None:
    """Encodes again with the encoders whose label starts with `prefix`, keeping every other saved result.

    With a clip name, only that clip is encoded; an empty prefix then means every encoder.
    """
    rows = json.loads((OUT / "results.json").read_text())
    clips = [clip for clip in CLIPS if clip_name in (None, clip.name)]
    if not clips:
        sys.exit(f"no clip named {clip_name}; the clips are {', '.join(clip.name for clip in CLIPS)}")
    for clip in clips:
        print(f"{clip.name}: {prefix} at {clip.fps} fps", file=sys.stderr)
        fresh = encode_all(clip, clip.fps, wanted=lambda label: label.startswith(prefix), squeeze=prefix == "")
        rows = [row for row in rows
                if not (row["clip"] == clip.name and row["fps"] == clip.fps and row["encoder"].startswith(prefix))] + fresh
        for row in fresh:
            quality = f", {row['psnr']:.2f} dB, temporal {row['temporal']:.3f}" if "psnr" in row else ""
            print(f"  {row['encoder']}: {kilobytes(row['bytes'])}, {row['seconds']:.2f} s{quality}", file=sys.stderr)
    write_report(rows)
    write_rank_page(rows)
    shutil.rmtree(OUT / "frames")


def main() -> None:
    if sys.argv[1:] == ["--rank-only"]:
        print(write_rank_page(json.loads((OUT / "results.json").read_text())))
        return
    OUT.mkdir(parents=True, exist_ok=True)
    build_frames_tool()
    if len(sys.argv) in (3, 4) and sys.argv[1] == "--only":
        rerun_only(sys.argv[2], sys.argv[3] if len(sys.argv) == 4 else None)
        return
    rows: list[dict] = []
    for clip in CLIPS:
        print(f"{clip.name}: all encoders at {clip.fps} fps", file=sys.stderr)
        rows += encode_all(clip, clip.fps)
        if clip.fps_comparison:
            for fps in COMPARISON_RATES:
                print(f"{clip.name}: frame rate comparison at {fps} fps", file=sys.stderr)
                rows += encode_all(clip, fps, wanted=lambda label: label == best_gif_encoder())
    write_report(rows)
    write_rank_page(rows)
    shutil.rmtree(OUT / "frames")
    print(OUT / "index.html")


if __name__ == "__main__":
    main()
