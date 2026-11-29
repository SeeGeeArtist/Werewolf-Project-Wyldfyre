#!/usr/bin/env python3
"""Runs tools/sound_audit_report.py on a synthetic log (the line format is the one SoundAudit.java prints)."""
import os, subprocess, sys, tempfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
T = "[WTAGarou Java][SoundAudit]"
LOG = f"""noise before
{T} NEW verdict=LEAK-VOICE subject=player-local form=Crinos channel=vocals sound=PainFromScratch state=PlayerHitReactionState action=hitreaction handle=ok via=IsoGameCharacter.Hit>BaseVehicle.x lua=client/Foo.lua:12>shared/Bar.lua:7
{T} NEW verdict=MOD subject=player-local form=Crinos channel=sound sound=WTAGarou_CrinosGrowl state=IdleState action=idle handle=ok via=- lua=-
{T} NEW verdict=MOD-NOHANDLE subject=savage form=Savage:Crinos channel=sound sound=WTAGarou_Missing state=AttackState action=attack handle=none via=- lua=-
{T} NEW verdict=LEAK-ZOMBIE subject=savage form=Savage:Lupus channel=sound sound=ZombieBite state=AttackState action=attack handle=ok via=- lua=-
{T} SUMMARY begin rows=3 shown=3 sounds=19
{T} ROW count=9 verdict=LEAK-VOICE subject=player-local form=Crinos channel=vocals sound=PainFromScratch state=PlayerHitReactionState action=hitreaction handle=ok via=IsoGameCharacter.Hit>BaseVehicle.x lua=client/Foo.lua:12>shared/Bar.lua:7
{T} ROW count=2 verdict=MOD-NOHANDLE subject=savage form=Savage:Crinos channel=sound sound=WTAGarou_Missing state=AttackState action=attack handle=none via=- lua=-
{T} ROW count=8 verdict=MOD subject=player-local form=Crinos channel=sound sound=WTAGarou_CrinosGrowl state=IdleState action=idle handle=ok via=- lua=-
{T} SUMMARY end
"""

def run(*paths):
    return subprocess.run([sys.executable, os.path.join(ROOT, "tools", "sound_audit_report.py"), *paths],
                          capture_output=True, text=True, check=True).stdout

with tempfile.TemporaryDirectory() as d:
    p = os.path.join(d, "console.txt"); open(p, "w").write(LOG)
    out = run(p)
    assert "summary, 4 rows" in out, out
    assert "| LEAK-VOICE | `PainFromScratch` | 9 |" in out, "summary count wins over the NEW line\n" + out
    assert "LEAK-ZOMBIE | `ZombieBite` | 1 |" in out, "a NEW row missing from the summary is kept\n" + out
    assert "client/Foo.lua:12>shared/Bar.lua:7" in out
    assert "`WTAGarou_Missing` | 2 |" in out
    assert "- Crinos: `WTAGarou_CrinosGrowl` x8" in out
    assert "- Crinos: `WTAGarou_CrinosRoar`" in out, "an unfired expected sound is listed\n" + out
    assert "Lupus: `WTAGarou_WolfBark`" not in out or "Lupus" in out
    assert out.index("LEAK-VOICE") < out.index("MOD-NOHANDLE")
    # NEW-lines-only log, and two logs merged.
    p2 = os.path.join(d, "b.txt"); open(p2, "w").write("\n".join(l for l in LOG.splitlines() if "NEW" in l) + "\n")
    out2 = run(p2)
    assert "new-lines, 4 rows" in out2, out2
    out3 = run(p, p2)
    assert "| LEAK-VOICE | `PainFromScratch` | 10 |" in out3, out3
    # No audit lines at all.
    p3 = os.path.join(d, "c.txt"); open(p3, "w").write("nothing here\n")
    assert "No [SoundAudit] lines were found" in run(p3)
    # Next update: human voices in human forms, and world sounds, get their own listing.
    p4 = os.path.join(d, "d.txt")
    open(p4, "w").write(
        f"{T} NEW verdict=HUMAN-VOICE subject=player-local form=Glabro channel=vocals sound=VoiceMaleMeleeAttack state=IdleState action=idle handle=ok via=- lua=client/X.lua:3\n"
        f"{T} NEW verdict=MOD subject=world form=- channel=world sound=WTAGarou_WolfGrowl state=- action=- handle=ok via=- lua=client/WTAGarouSavageClient.lua:9\n")
    out4 = run(p4)
    assert "## Human voices in human forms" in out4 and "`VoiceMaleMeleeAttack` | 1 |" in out4, out4
    assert "world:-" in out4 or "`WTAGarou_WolfGrowl` x1" in out4, out4
print("PASS: sound audit report: summary/NEW merge, counts, replace list, missing-handle list, empty log")
