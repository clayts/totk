"""Runs TotK Recomp's installer without its own window, showing its progress in
a dialog and asking for the game files if it needs them: build.py <folder to
build in>

Run by the installer's Python, which has the installer's modules on its path.
"""

import json
import subprocess
import sys
from argparse import Namespace
from pathlib import Path
from threading import Thread

import installer
from installer.recomplauncher import Translator, setup_command

TITLE = "--title=Tears of the Kingdom"
GAME_FILES = "Game files | *.nsp *.nsz *.xci *.xcz *.NSP *.NSZ *.XCI *.XCZ"


def choose_files():
    """Asks for the files to build from. Exits if a file picker is cancelled."""
    chosen = {}
    folder = Path.home()
    for name, title, kind in (
        ("base", "Choose the base game", GAME_FILES),
        ("update", "Choose the game update", GAME_FILES),
        ("keys", "Choose prod.keys", "Keys | *.keys"),
    ):
        picker = subprocess.run(
            [
                "zenity",
                "--file-selection",
                f"--title={title}",
                f"--file-filter={kind}",
                f"--filename={folder}/",
            ],
            stdout=subprocess.PIPE,
            encoding="utf-8",
        )
        if picker.returncode:
            sys.exit(1)
        chosen[name] = picker.stdout.removesuffix("\n")
        folder = Path(chosen[name]).parent
    return chosen


def build(game, base=None, update=None, keys=None):
    """Runs the installer. Returns whether it finished, the ids of its errors, and
    its warnings and errors. Exits if the dialog is cancelled."""
    files = Namespace(
        base=base, update=update, keys=keys, firmware=None, dlss=False, fsr=False
    )
    root = Path(installer.__file__).parents[1]
    setup = subprocess.Popen(
        setup_command(files, root, game),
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
    errors = []
    messages = []

    def watch():
        nonlocal cancelled
        if dialog.wait() == 1:
            cancelled = True
            setup.terminate()  # It carries on from there the next time

    def show(line):
        """Takes a line made for RecompLauncher: "progress <0..1> <step>", a repeat
        of an error about a file, or a warning or an error."""
        if line.startswith("progress "):
            _, share, step = line.split(" ", 2)
            try:
                dialog.stdin.write(f"{float(share) * 100:.0f}\n# {step}\n")
                dialog.stdin.flush()
            except BrokenPipeError:
                pass
        elif not line.startswith("wrong-input "):
            messages.append(line)

    Thread(target=watch, daemon=True).start()
    translator = Translator(show)
    for line in setup.stdout:
        try:
            event = json.loads(line)
        except ValueError:
            print(line, end="", file=sys.stderr)
            continue
        if event.get("type") == "error":
            errors.append(event["id"])
        translator.event(event)
    finished = setup.wait() == 0
    if cancelled:
        sys.exit(1)
    if not finished:
        dialog.terminate()
    return finished, errors, messages


game = sys.argv[1]
finished, errors, messages = build(game)
# A build that's only carrying on, or updating TotK Recomp, may not need them
if "check.inputs_needed" in errors:
    finished, errors, messages = build(game, **choose_files())
if not finished:
    text = "\n\n".join(messages) or "The build stopped unexpectedly."
    print(text, file=sys.stderr)
    subprocess.run(
        ["zenity", "--error", "--no-markup", TITLE, "--width=450", f"--text={text}"]
    )
    sys.exit(1)
