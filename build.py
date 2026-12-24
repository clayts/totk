"""Runs TotK Recomp's installer without its own window, showing its progress in
a dialog: build.py <folder to build in> [--base FILE --update FILE --keys FILE]

Run by the installer's Python, which has the installer's modules on its path.
"""

import argparse
import json
import subprocess
import sys
from pathlib import Path
from threading import Thread

import installer
from installer.recomplauncher import Translator, setup_command

TITLE = "--title=Tears of the Kingdom"

parser = argparse.ArgumentParser()
parser.add_argument("game")
for name in ("--base", "--update", "--keys"):
    parser.add_argument(name)
parser.set_defaults(firmware=None, dlss=False, fsr=False)
args = parser.parse_args()

root = Path(installer.__file__).parents[1]
setup = subprocess.Popen(
    setup_command(args, root, args.game),
    stdin=subprocess.DEVNULL,
    stdout=subprocess.PIPE,
    encoding="utf-8",
)
dialog = subprocess.Popen(
    ["zenity", "--progress", TITLE, "--text=Starting", "--width=450", "--auto-close"],
    stdin=subprocess.PIPE,
    encoding="utf-8",
)
cancelled = False
messages = []


def watch():
    """Stops the installer if the dialog is cancelled. It carries on from there
    the next time."""
    global cancelled
    if dialog.wait() == 1:
        cancelled = True
        setup.terminate()


def show(line):
    """Takes a line made for RecompLauncher: "progress <0..1> <step>", a repeat of
    an error about a file, or a warning or an error."""
    if line.startswith("progress "):
        _, share, step = line.split(" ", 2)
        try:
            dialog.stdin.write(f"{float(share) * 100:.0f}\n# {step}\n")
            dialog.stdin.flush()
        except BrokenPipeError:
            pass
    elif not line.startswith("wrong-input "):
        print(line, file=sys.stderr)
        messages.append(line)


Thread(target=watch, daemon=True).start()
translator = Translator(show)
for line in setup.stdout:
    try:
        event = json.loads(line)
    except ValueError:
        print(line, end="", file=sys.stderr)
    else:
        translator.event(event)
status = setup.wait()
if status and not cancelled:
    dialog.terminate()
    text = "\n\n".join(messages) or "The build stopped unexpectedly."
    subprocess.run(["zenity", "--error", "--no-markup", TITLE, "--width=450", f"--text={text}"])
sys.exit(1 if status else 0)
