"""The version lives in one place: VERSION at the repository root (e.g. 0.4.0).

    python3 tools/version.py sync    # copy it into project.godot and export_presets.cfg
    python3 tools/version.py check   # fail if either file disagrees (run by tests/run_all.sh)
    python3 tools/version.py show    # print version and Android versionCode

Android versionCode is derived: major*10000 + minor*100 + patch (0.4.0 -> 400), so it always
grows with the version. The game reads the version at runtime from
ProjectSettings "application/config/version" (kept in sync here).
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))  # godot/
VERSION_FILE = os.path.join(ROOT, "..", "VERSION")
PROJECT = os.path.join(ROOT, "project.godot")
PRESETS = os.path.join(ROOT, "export_presets.cfg")


def read_version():
    v = open(VERSION_FILE).read().strip()
    m = re.fullmatch(r"(\d+)\.(\d+)\.(\d+)", v)
    if not m:
        sys.exit(f"VERSION must look like 1.2.3, got {v!r}")
    major, minor, patch = (int(x) for x in m.groups())
    if minor > 99 or patch > 99:
        sys.exit("minor and patch must be < 100 (versionCode = major*10000 + minor*100 + patch)")
    return v, major * 10000 + minor * 100 + patch


def targets(v, code):
    """(file, regex, replacement) for every place that carries the version."""
    return [
        (PROJECT, r'^config/version=".*"$', f'config/version="{v}"'),
        (PRESETS, r'^version/name=".*"$', f'version/name="{v}"'),
        (PRESETS, r"^version/code=\d+$", f"version/code={code}"),
    ]


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else "show"
    v, code = read_version()
    if cmd == "show":
        print(f"{v} (versionCode {code})")
        return
    bad = []
    for path, pattern, repl in targets(v, code):
        text = open(path).read()
        if not re.search(pattern, text, flags=re.M):
            sys.exit(f"{os.path.basename(path)}: no line matching {pattern}")
        if cmd == "sync":
            open(path, "w").write(re.sub(pattern, repl, text, flags=re.M))
        elif any(line != repl for line in re.findall(pattern, text, flags=re.M)):
            # every match must agree: export_presets.cfg has one block per preset
            bad.append(f"{os.path.basename(path)} is not {repl}")
    if cmd == "sync":
        print(f"synced {v} (versionCode {code})")
    elif bad:
        sys.exit("version mismatch with VERSION file:\n  " + "\n  ".join(bad) + "\nrun: python3 tools/version.py sync")
    else:
        print(f"version {v} consistent")


if __name__ == "__main__":
    main()
