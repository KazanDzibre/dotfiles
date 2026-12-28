#!/usr/bin/env python3
"""Does what a drop of the island was asked to do with some files.

  file_action.py ACTION PATH...     ACTION: shrink jpg png gif zip trash

One JSON object per line:

  {"progress": 0.42}                              while it works
  {"done": {"paths", "name", "note", "thumb"}}    once finished
  {"error": "..."}                                when it can't

The originals are never changed: results are new files next to them (or in the
download folder where that can't be written), under a name that is free. A file
only gets its real name once it is complete. `trash` is the desktop's own trash.
SIGTERM stops the work and leaves nothing behind.
"""

import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import zipfile

VIDEO = {".mp4", ".mkv", ".webm", ".mov", ".avi", ".m4v"}
# Under the 10 MB a chat takes, when the video is short enough for that.
FITS_BYTES = 9.2e6
GIF_SECONDS = 15

parts = []
child = None


class Failed(Exception):
    pass


def say(**data):
    print(json.dumps(data), flush=True)


def progress(done):
    say(progress=round(max(0.0, min(1.0, done)), 3))


def clean_up():
    for part in parts:
        try:
            os.unlink(part)
        except OSError:
            pass


def stop(*_):
    if child and child.poll() is None:
        child.kill()
        child.wait()
    clean_up()
    os._exit(1)


def size_text(count):
    if count >= 1e9:
        return f"{count / 1e9:.1f} GB"
    if count >= 1e6:
        return f"{count / 1e6:.1f} MB"
    return f"{max(1, round(count / 1e3))} KB"


def run(command, **kwargs):
    global child
    child = subprocess.Popen(command, stderr=subprocess.DEVNULL, **kwargs)
    return child


def folder_for(path):
    folder = os.path.dirname(path)
    if os.access(folder, os.W_OK):
        return folder
    try:
        out = subprocess.run(["xdg-user-dir", "DOWNLOAD"], capture_output=True, text=True, timeout=3).stdout.strip()
    except (OSError, subprocess.SubprocessError):
        out = ""
    return out if out and os.access(out, os.W_OK) else os.path.expanduser("~")


def part_in(folder, ending):
    handle, part = tempfile.mkstemp(prefix=".drop-", suffix=ending, dir=folder)
    os.close(handle)
    parts.append(part)
    return part


def keep(part, folder, stem, ending):
    """Gives a finished file its real name, never one that is taken."""
    umask = os.umask(0)
    os.umask(umask)
    os.chmod(part, 0o666 & ~umask)
    count = 1
    while True:
        name = f"{stem}{ending}" if count == 1 else f"{stem}-{count}{ending}"
        target = os.path.join(folder, name)
        try:
            os.link(part, target)  # fails if the name is taken, even just now
            os.unlink(part)
        except FileExistsError:
            count += 1
            continue
        except OSError:  # no hard links here (a USB stick)
            if os.path.exists(target):
                count += 1
                continue
            os.rename(part, target)
        parts.remove(part)
        return target


# ------------------------------------------------------------------- pictures
def magick(source, arguments, kind):
    tool = shutil.which("magick") or shutil.which("convert")
    if not tool:
        raise Failed("ImageMagick is missing")
    folder = folder_for(source)
    part = part_in(folder, "." + kind)
    # Through stdin and stdout: ImageMagick reads % and [ in a name as its own.
    with open(source, "rb") as inp, open(part, "wb") as out:
        job = run([tool, "-[0]", "-auto-orient", *arguments, f"{kind}:-"], stdin=inp, stdout=out)
        if job.wait() != 0:
            raise Failed("Couldn't read the picture")
    return part, folder


def see_through(source):
    tool = shutil.which("magick") or shutil.which("convert")
    with open(source, "rb") as inp:
        out = subprocess.run([tool, "-[0]", "-format", "%[opaque]", "info:-"], stdin=inp, capture_output=True, text=True) if tool else None
    return bool(out) and out.stdout.strip().lower() == "false"


PRIVATE = ["+profile", "!icc,*"]  # where it was taken goes, its colours stay


def shrink_picture(source):
    # Photos and screenshots become a JPG; one you can see through stays a PNG.
    if see_through(source):
        kind, extra = "png", ["-colors", "256"]
    else:
        kind, extra = "jpg", ["-quality", "82"]
    part, folder = magick(source, ["-resize", "2560x2560>", *PRIVATE, *extra], kind)
    if os.path.getsize(part) >= os.path.getsize(source) * 0.95:
        raise Failed("Already as small as it gets")
    return keep(part, folder, stem_of(source) + "-small", "." + kind)


def convert_picture(source, kind):
    extra = ["-background", "white", "-alpha", "remove", "-quality", "92"] if kind == "jpg" else []
    part, folder = magick(source, extra, kind)
    return keep(part, folder, stem_of(source), "." + kind)


# --------------------------------------------------------------------- videos
def probe(source):
    try:
        out = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "json", source], capture_output=True, text=True, timeout=20)
        return float(json.loads(out.stdout)["format"]["duration"])
    except (OSError, subprocess.SubprocessError, ValueError, KeyError):
        raise Failed("Couldn't read the video")


def ffmpeg(arguments, part, seconds, report):
    job = run(["ffmpeg", "-v", "error", "-nostdin", "-y", *arguments, "-progress", "pipe:1", part], stdout=subprocess.PIPE, text=True)
    for line in job.stdout:
        key, _, value = line.strip().partition("=")
        if key == "out_time_us" and value.lstrip("-").isdigit():
            report(int(value) / 1e6 / max(0.1, seconds))
    if job.wait() != 0:
        raise Failed("Couldn't convert the video")


def shrink_video(source, report):
    seconds = probe(source)
    before = os.path.getsize(source)
    folder = folder_for(source)
    part = part_in(folder, ".mp4")
    # What fits in a chat, if that still looks like something; else just smaller.
    rate = FITS_BYTES * 8 / max(1.0, seconds) / 1000 - 96
    if rate >= 600:
        rate = min(rate, 5000, max(300, before * 8 / max(1.0, seconds) / 1000 * 0.7))
        quality = ["-b:v", f"{rate:.0f}k", "-maxrate", f"{rate * 1.3:.0f}k", "-bufsize", f"{rate * 2:.0f}k"]
    else:
        quality = ["-crf", "29"]
    scale = "scale='if(gt(iw,ih),min(1280,iw),-2)':'if(gt(iw,ih),-2,min(1280,ih))',scale=trunc(iw/2)*2:trunc(ih/2)*2"
    ffmpeg(["-i", source, "-map", "0:v:0", "-map", "0:a:0?", "-vf", scale, "-c:v", "libx264", "-preset", "medium", "-pix_fmt", "yuv420p", *quality,
            "-c:a", "aac", "-b:a", "96k", "-movflags", "+faststart"], part, seconds, report)
    if os.path.getsize(part) >= before * 0.95:
        raise Failed("Already as small as it gets")
    return keep(part, folder, stem_of(source) + "-small", ".mp4")


def make_gif(source, report):
    seconds = min(GIF_SECONDS, probe(source))
    folder = folder_for(source)
    part = part_in(folder, ".gif")
    ffmpeg(["-t", str(GIF_SECONDS), "-i", source, "-filter_complex",
            "[0:v:0]fps=12,scale='min(480,iw)':-1:flags=lanczos,split[a][b];[a]palettegen=stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4"],
           part, seconds, report)
    return keep(part, folder, stem_of(source), ".gif")


# ------------------------------------------------------------- everything else
def make_zip(paths):
    todo = []
    for path in paths:
        base = os.path.dirname(path)
        if os.path.isdir(path) and not os.path.islink(path):
            for top, dirs, names in os.walk(path):
                if not dirs and not names:
                    todo.append((top, os.path.relpath(top, base)))
                todo += [(os.path.join(top, n), os.path.relpath(os.path.join(top, n), base)) for n in names]
        else:
            todo.append((path, os.path.basename(path)))
    # Only real files: a pipe or a socket in there would hang it.
    todo = [(p, n) for p, n in todo if os.path.isfile(p) or os.path.isdir(p)]
    if not todo:
        raise Failed("Nothing in there to zip")
    total = sum(os.path.getsize(p) for p, _ in todo if os.path.isfile(p)) or 1
    folder = folder_for(paths[0])
    part = part_in(folder, ".zip")
    done, last = 0, 0.0
    with zipfile.ZipFile(part, "w", zipfile.ZIP_DEFLATED, strict_timestamps=False) as archive:
        for path, name in todo:
            if os.path.isdir(path):
                archive.write(path, name)
                continue
            entry = zipfile.ZipInfo.from_file(path, name, strict_timestamps=False)
            entry.compress_type = zipfile.ZIP_DEFLATED
            with open(path, "rb") as inp, archive.open(entry, "w", force_zip64=True) as out:
                while block := inp.read(1 << 20):
                    out.write(block)
                    done += len(block)
                    if time.monotonic() - last > 0.1:
                        last = time.monotonic()
                        progress(done / total)
    if len(paths) > 1:
        stem = os.path.basename(os.path.dirname(paths[0])) or "Archive"
    else:
        stem = os.path.basename(paths[0]) if os.path.isdir(paths[0]) else stem_of(paths[0])
    files = sum(1 for p, _ in todo if os.path.isfile(p))
    target = keep(part, folder, stem, ".zip")
    return target, f"{files} {'file' if files == 1 else 'files'}, {size_text(os.path.getsize(target))}"


def stem_of(path):
    return os.path.splitext(os.path.basename(path))[0]


def thumb_of(path):
    """A picture of the result, for the island's card."""
    ending = os.path.splitext(path)[1].lower()
    if ending in {".jpg", ".png", ".gif"}:
        return path
    if ending not in VIDEO:
        return ""
    folder = os.path.join(os.environ.get("XDG_RUNTIME_DIR") or tempfile.gettempdir(), "island-drops")
    os.makedirs(folder, exist_ok=True)
    for old in os.listdir(folder):
        os.unlink(os.path.join(folder, old))
    thumb = os.path.join(folder, f"{time.time_ns()}.jpg")
    subprocess.run(["ffmpeg", "-v", "error", "-nostdin", "-i", path, "-frames:v", "1", "-vf", "scale=240:-2", thumb], capture_output=True)
    return thumb if os.path.exists(thumb) else ""


def main():
    action, paths = sys.argv[1], [os.path.abspath(p) for p in sys.argv[2:]]
    paths = [p for p in paths if os.path.lexists(p)]
    if not paths:
        raise Failed("The file is gone")

    if action == "trash":
        if subprocess.run(["gio", "trash", "--", *paths], capture_output=True).returncode != 0:
            raise Failed("The trash didn't take it")
        say(done={"paths": [], "name": "", "note": "", "thumb": ""})
        return

    if action == "zip":
        target, note = make_zip(paths)
        say(done={"paths": [target], "name": os.path.basename(target), "note": note, "thumb": ""})
        return

    made, before = [], 0
    for index, path in enumerate(paths):
        def report(part, index=index):
            progress((index + max(0.0, min(1.0, part))) / len(paths))

        video = os.path.splitext(path)[1].lower() in VIDEO
        try:
            if action == "shrink":
                made.append(shrink_video(path, report) if video else shrink_picture(path))
            elif action == "gif":
                made.append(make_gif(path, report))
            else:
                made.append(convert_picture(path, action))
            before += os.path.getsize(path)
        except Failed:
            # One that can't be done doesn't cost you the others.
            if len(paths) == 1 or (index == len(paths) - 1 and not made):
                raise
        report(1)

    after = sum(os.path.getsize(p) for p in made)
    note = f"{size_text(before)}, now {size_text(after)}"
    if action == "gif":
        note = size_text(after)
        if len(paths) == 1 and probe(paths[0]) > GIF_SECONDS + 0.5:
            note = f"First {GIF_SECONDS} seconds, {note}"
    name = os.path.basename(made[0]) if len(made) == 1 else f"{len(made)} files"
    say(done={"paths": made, "name": name, "note": note, "thumb": thumb_of(made[0])})


if __name__ == "__main__":
    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)
    try:
        os.nice(10)
        main()
    except Failed as problem:
        say(error=str(problem))
    except Exception as problem:  # the island should always hear something
        say(error=type(problem).__name__ + ": " + str(problem)[:80])
    finally:
        clean_up()
