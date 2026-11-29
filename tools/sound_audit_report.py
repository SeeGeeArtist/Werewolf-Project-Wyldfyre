#!/usr/bin/env python3
"""Turn the [SoundAudit] lines in a Project Zomboid console.txt into a plain report.

Usage:  python3 tools/sound_audit_report.py console.txt [more_console.txt ...] > report.md

The game log holds two kinds of lines (written by SoundAudit.java, log-only):
  NEW     the first time a (who, form, channel, sound, state, action, handle) was seen
  SUMMARY a counted table every 180 seconds, or when you type /garou audio
The last SUMMARY block per log has the real counts. If a log has none, the NEW
lines are used and every count shows as 1 (a first sighting, not a total).
"""
import re
import sys
from collections import defaultdict

FIELD = re.compile(
    r"verdict=(?P<verdict>\S+) subject=(?P<subject>\S+) form=(?P<form>\S+) channel=(?P<channel>\S+) "
    r"sound=(?P<sound>\S*) state=(?P<state>\S+) action=(?P<action>\S+) handle=(?P<handle>\S+) "
    r"via=(?P<via>\S+) lua=(?P<lua>.*?)\s*$")
NEW = re.compile(r"\[SoundAudit\] NEW " + FIELD.pattern)
ROW = re.compile(r"\[SoundAudit\] ROW count=(?P<count>\d+) " + FIELD.pattern)
HEAD = re.compile(r"\[SoundAudit\] SUMMARY begin")
TAIL = re.compile(r"\[SoundAudit\] SUMMARY end")

LEAKS = ("LEAK-VOICE", "LEAK-ZOMBIE")
# Sounds the mod ships for the beast forms. Listed so an absence is visible.
EXPECTED = {
    "Crinos": ["WTAGarou_CrinosRoar", "WTAGarou_CrinosGrowl", "WTAGarou_CrinosPain", "WTAGarou_CrinosAttack",
               "WTAGarou_CrinosStep", "WTAGarou_CrinosShift", "WTAGarou_CrinosShiftStart", "WTAGarou_CrinosShiftTimer"],
    "Lupus": ["WTAGarou_WolfBark", "WTAGarou_WolfGrowl", "WTAGarou_WolfAttack", "WTAGarou_WolfStep"],
    "Hispo": ["WTAGarou_HispoBark", "WTAGarou_HispoGrowl", "WTAGarou_WolfStep"],
}


def read_log(path):
    """Return rows for one log: the last SUMMARY block if present, else NEW lines."""
    new_rows, blocks, cur = [], [], None
    with open(path, encoding="utf-8", errors="replace") as fh:
        for line in fh:
            if "[SoundAudit]" not in line:
                continue
            if HEAD.search(line):
                cur = []
            elif TAIL.search(line):
                if cur is not None:
                    blocks.append(cur)
                cur = None
            elif (m := ROW.search(line)) and cur is not None:
                d = m.groupdict(); d["count"] = int(d["count"]); cur.append(d)
            elif m := NEW.search(line):
                d = m.groupdict(); d["count"] = 1; new_rows.append(d)
    if blocks:
        # The summary only shows the worst rows. Add NEW rows it did not list.
        rows = list(blocks[-1])
        seen = {key(r) for r in rows}
        rows += [r for r in new_rows if key(r) not in seen]
        return rows, "summary"
    return new_rows, "new-lines"


def key(r):
    return (r["subject"], r["form"], r["channel"], r["sound"], r["state"], r["action"], r["handle"])


def form_base(form):
    return form.split(":")[-1]


def table(header, lines):
    out = ["| " + " | ".join(header) + " |", "|" + "|".join("---" for _ in header) + "|"]
    out += ["| " + " | ".join(str(c) for c in l) + " |" for l in lines]
    return out


def where(rows, limit=3):
    """Short 'state/action' and caller list for a group of rows."""
    seen = []
    for r in sorted(rows, key=lambda r: -r["count"]):
        t = f"{r['state']}/{r['action']}"
        if t not in seen:
            seen.append(t)
    return ", ".join(seen[:limit])


def callers(rows, field, limit=2):
    seen = []
    for r in sorted(rows, key=lambda r: -r["count"]):
        v = r[field]
        if v and v != "-" and v not in seen:
            seen.append(v)
    return "; ".join(seen[:limit]) or "-"


def main(paths):
    rows, modes = [], []
    for p in paths:
        r, mode = read_log(p)
        rows += r; modes.append(f"{p}: {mode}, {len(r)} rows")
    # Merge identical keys across logs.
    merged = {}
    for r in rows:
        k = key(r)
        if k in merged:
            merged[k]["count"] += r["count"]
        else:
            merged[k] = dict(r)
    rows = list(merged.values())
    out = ["# Sound audit report", ""]
    out += [f"- {m}" for m in modes]
    if not rows:
        out += ["", "No [SoundAudit] lines were found. Either the Java part did not load, or no human, player or savage sound was requested.",
                "Check for `[WTAGarou Java][SoundAudit]` near the start of the log, and type `/garou audio` in game."]
        print("\n".join(out)); return
    out.append(f"- total sounds counted: {sum(r['count'] for r in rows)}, distinct rows: {len(rows)}")

    # 1. What to replace.
    leaks = [r for r in rows if r["verdict"] in LEAKS]
    vanilla = [r for r in rows if r["verdict"] == "VANILLA"]
    out += ["", "## Sounds to replace", ""]
    if leaks or vanilla:
        groups = defaultdict(list)
        for r in leaks + vanilla:
            groups[(r["verdict"], r["sound"])].append(r)
        lines = []
        for (verdict, sound), rs in sorted(groups.items(), key=lambda kv: (kv[0][0] != "LEAK-VOICE", kv[0][0] != "LEAK-ZOMBIE", -sum(x["count"] for x in kv[1]))):
            forms = defaultdict(int)
            for r in rs:
                forms[f"{r['subject']}:{r['form']}"] += r["count"]
            lines.append([verdict, f"`{sound}`", sum(x["count"] for x in rs),
                          ", ".join(f"{k} x{v}" for k, v in sorted(forms.items(), key=lambda kv: -kv[1])),
                          ", ".join(sorted({r["channel"] for r in rs})), where(rs), callers(rs, "via"), callers(rs, "lua")])
        out += table(["Verdict", "Sound", "Count", "Who and form", "Channel", "State/action", "Java caller", "Lua caller"], lines)
        out += ["", "LEAK-VOICE: a vanilla voice on the vocals channel (or a voice-like name) while in a beast form or as a savage.",
                "LEAK-ZOMBIE: a zombie sound on a beast form or savage.",
                "VANILLA: any other non-mod sound in a beast form (footsteps, cloth, items). Often fine; judge by name."]
    else:
        out.append("No leaks were recorded in these logs.")

    # 1b. Human voices in human forms (by design, but they are the "my character yelled" sounds).
    hv = [r for r in rows if r["verdict"] == "HUMAN-VOICE"]
    out += ["", "## Human voices in human forms", ""]
    if hv:
        groups = defaultdict(list)
        for r in hv:
            groups[r["sound"]].append(r)
        lines = []
        for sound, rs in sorted(groups.items(), key=lambda kv: -sum(x["count"] for x in kv[1])):
            forms = defaultdict(int)
            for r in rs:
                forms[f"{r['subject']}:{r['form']}"] += r["count"]
            lines.append([f"`{sound}`", sum(x["count"] for x in rs),
                          ", ".join(f"{k} x{v}" for k, v in sorted(forms.items(), key=lambda kv: -kv[1])),
                          where(rs), callers(rs, "lua")])
        out += table(["Sound", "Count", "Who and form", "State/action", "Lua caller"], lines)
        out += ["", "HUMAN-VOICE: a human voice while in Homid or Glabro. Not a leak; Glabro keeps human sounds by design."]
    else:
        out.append("None.")

    # 2. Mod sounds that never got a sound handle.
    nohandle = [r for r in rows if r["verdict"] == "MOD-NOHANDLE"]
    out += ["", "## Mod sounds requested but not started", ""]
    if nohandle:
        out += table(["Sound", "Count", "Who and form", "Channel", "Java caller", "Lua caller"],
                     [[f"`{r['sound']}`", r["count"], f"{r['subject']}:{r['form']}", r["channel"], r["via"], r["lua"]]
                      for r in sorted(nohandle, key=lambda r: -r["count"])])
        out += ["", "The engine returned no handle: the sound name is not defined, the file is missing, or it was rejected."]
    else:
        out.append("None. Every mod sound that was requested got a handle.")

    # 3. Which mod sounds fired, by form.
    mod = [r for r in rows if r["verdict"] in ("MOD", "MOD-NOHANDLE")]
    out += ["", "## Mod sounds that fired", ""]
    if mod:
        byform = defaultdict(lambda: defaultdict(int))
        for r in mod:
            byform[form_base(r["form"])][r["sound"]] += r["count"]
        for f, sounds in sorted(byform.items()):
            out.append(f"- {f}: " + ", ".join(f"`{s}` x{c}" for s, c in sorted(sounds.items(), key=lambda kv: -kv[1])))
    else:
        out.append("No WTAGarou sounds were requested through the character sound emitter.")
    out += ["", "## Expected beast sounds never requested", ""]
    miss_lines = []
    for f, names in EXPECTED.items():
        fired = {r["sound"] for r in mod if form_base(r["form"]) == f or r["form"].startswith("Savage") and f in r["form"]}
        # Sounds can be played while another form string is active (shift sounds). Count any form.
        anyform = {r["sound"] for r in mod}
        for n in names:
            if n not in fired:
                miss_lines.append(f"- {f}: `{n}`" + ("" if n not in anyform else " (seen, but under another form)"))
    seen_forms = {form_base(r["form"]) for r in rows}
    if miss_lines and (seen_forms & set(EXPECTED)):
        out += [l for l in miss_lines if l.split(":")[0][2:] in seen_forms]
        out += ["", "A sound missing here was either never requested through the character sound emitter or was played another way",
                "(a sound that bypasses the character emitter; savage barks and growls are listed as subject=world rows). The audit cannot tell those two cases apart."]
    else:
        out.append("No beast form appears in these logs, so nothing can be listed.")

    # 4. Forms and subjects in the logs.
    out += ["", "## All rows (worst first)", ""]
    order = {"LEAK-VOICE": 0, "LEAK-ZOMBIE": 1, "MOD-NOHANDLE": 2, "VANILLA": 3, "UNKNOWN-FORM": 4, "MOD": 5, "HUMAN-VOICE": 6}
    lines = [[r["count"], r["verdict"], r["subject"], r["form"], r["channel"], f"`{r['sound']}`", r["state"], r["action"], r["handle"]]
             for r in sorted(rows, key=lambda r: (order.get(r["verdict"], 7), -r["count"], r["sound"]))]
    out += table(["Count", "Verdict", "Subject", "Form", "Channel", "Sound", "State", "Action", "Handle"], lines)
    print("\n".join(out))


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    main(sys.argv[1:])
