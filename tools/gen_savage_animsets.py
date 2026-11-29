#!/usr/bin/env python3
"""Writes the Savage Werewolf animation nodes to 42/media/AnimSets/zombie/.

Run from the WTAGarou folder:  python3 tools/gen_savage_animsets.py

Every node is gated by a variable that only a savage has, so vanilla zombies
and every other mod keep their own nodes:
  local nodes     zombieWalkType = WTASavageRun   (set by the brain)
  network nodes   bWTASavage = true               (set by the brain and by the
                                                   client scan, so a client that
                                                   does not own the zombie sees
                                                   the right animation too)

Clips are the human (NPC) set: Bob_Run, Bob_Attack1Hand01_Hit, Bob_HitReact_01,
Bob_VaultOver_*, Bob_ClimbWindow*. The Java wolf swap maps those clip names to
the Wolf_* clips for the two quadruped variants, so one node set serves all
three variants.

The set of nodes the engine needs for a zombie that runs, attacks, climbs and
reacts is the engine's own (one node per state it asks for). The idea of a
variable-gated custom node set on a zombie was seen in JayLu's Boss Zombie
(Workshop 3802964456) and in Project A-Life NPCs. The clips, names, numbers
and conditions here are our own.

Moving nodes read their speed from the variable WTASavagePace (set per form by
shared/WTAGarouSavageBrain.lua) and take forward motion from the clip root.
"""
import os
from xml.sax.saxutils import escape

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "42", "media", "AnimSets", "zombie")

WALK = ("zombieWalkType", "STRING", "WTASavageRun")
NET = ("bWTASavage", "BOOL", "true")
CLAW = "Bob_Attack1Hand01_Hit"
HIT_FRAME = "0.25"
# Movement speed is a variable name, set per form by the brain (S.VARIANTS pace).
PACE = "WTASavagePace"
# Moving nodes take their forward motion from the clip root bone (Y axis) and loop,
# the way the A-Life human movement nodes do.
MOVE = ("<m_deferredBoneAxis>Y</m_deferredBoneAxis>",)


def node(directory, name, anim, conds, events=(), speed="1.00", blend="0.20", looped=None,
         priority=None, extra=()):
    lines = ['<?xml version="1.0" encoding="utf-8"?>', "<animNode>",
             "\t<m_Name>%s</m_Name>" % name, "\t<m_AnimName>%s</m_AnimName>" % anim]
    if looped is not None:
        lines.append("\t<m_Looped>%s</m_Looped>" % looped)
    lines.append("\t<m_BlendTime>%s</m_BlendTime>" % blend)
    lines.append("\t<m_SpeedScale>%s</m_SpeedScale>" % speed)
    for e in extra:
        lines.append("\t" + e)
    if priority is not None:
        lines.append("\t<m_ConditionPriority>%s</m_ConditionPriority>" % priority)
    for n, t, v in conds:
        lines += ["\t<m_Conditions>", "\t\t<m_Name>%s</m_Name>" % n, "\t\t<m_Type>%s</m_Type>" % t,
                  "\t\t<m_Value>%s</m_Value>" % v, "\t</m_Conditions>"]
    for ev in events:
        lines.append("\t<m_Events>")
        lines.append("\t\t<m_EventName>%s</m_EventName>" % ev[0])
        if ev[1] == "Start" or ev[1] == "End":
            lines.append("\t\t<m_Time>%s</m_Time>" % ev[1])
        else:
            lines.append("\t\t<m_TimePc>%s</m_TimePc>" % ev[1])
        lines.append("\t\t<m_ParameterValue>%s</m_ParameterValue>" % escape(ev[2]))
        lines.append("\t</m_Events>")
    lines.append("</animNode>")
    path = os.path.join(ROOT, directory)
    os.makedirs(path, exist_ok=True)
    with open(os.path.join(path, name + ".xml"), "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")


def cond_bool(n, v):
    return (n, "BOOL", "true" if v else "false")


steps = [("Footstep", "0.2", "run"), ("Footstep", "0.65", "run")]
STEPS_RUN = [("Footstep", "0.15", "run"), ("Footstep", "0.6", "run")]

# Moving. The savage runs whether or not it has a target (during travel it has
# none), so there is no walk-only node.
node("walktoward", "WTASavageRun", "Bob_Run", [WALK], STEPS_RUN, speed=PACE, blend="0.35", looped="true", extra=MOVE)
node("walktoward-network", "WTASavageNetRun", "Bob_Run", [NET], STEPS_RUN, speed=PACE, blend="0.35", looped="true", extra=MOVE, priority=10)
node("pathfind", "WTASavagePathRun", "Bob_Run", [WALK, cond_bool("bMoving", True)], steps, speed=PACE, blend="0.35", looped="true", extra=MOVE)
node("lunge", "WTASavageLunge", "Bob_Run", [WALK], STEPS_RUN, speed=PACE, blend="0.35", looped="true", extra=MOVE)
node("lunge-network", "WTASavageNetLunge", "Bob_Run", [NET], STEPS_RUN, speed=PACE, blend="0.35", looped="true", extra=MOVE, priority=10)

# Attack: windup, hit, miss, interrupted.
node("attack", "WTASavageAttackStart", "Bob_Idle2H_Heavy",
     [("AttackOutcome", "STRING", "start"), NET],
     [("SetState", "Start", ""), ("SetAttackOutcome", "Start", ""), ("SetAttackOutcome", "End", "")],
     blend="0.25", looped="false", priority=10)
node("attack", "WTASavageAttackSuccess", CLAW,
     [("AttackOutcome", "STRING", "success"), NET],
     [("SetVariable", "End", "ZombieBiteDone=true"), ("SetVariable", HIT_FRAME, "WTASavageHit=true")],
     speed="1.15", blend="0.10", looped="false", priority=10)
node("attack", "WTASavageAttackFail", CLAW,
     [("AttackOutcome", "STRING", "fail"), NET],
     [("SetVariable", "End", "ZombieBiteDone=true")],
     speed="1.05", blend="0.10", looped="false", priority=10)
node("attack", "WTASavageAttackInterrupted", CLAW,
     [("AttackOutcome", "STRING", "interrupted"), NET],
     [("SetVariable", "End", "ZombieBiteDone=true")],
     speed="1.05", blend="0.10", looped="false", priority=10)

# Doors, barricades, vehicles.
node("thump", "WTASavageThump", CLAW, [NET],
     [("ThumpFrame", HIT_FRAME, "")], speed="1.00", priority=10)
node("attackvehicle", "WTASavageThumpVehicle", CLAW, [NET, cond_bool("bPassengerExposed", False)],
     [("ThumpFrame", HIT_FRAME, "")], speed="1.00", priority=10)
node("attackvehicle", "WTASavageThumpVehicleExposed", CLAW, [NET, cond_bool("bPassengerExposed", True)],
     [("ThumpFrame", HIT_FRAME, "")], speed="1.00", priority=10)

# Being hit. NPC reaction, short, never a knockdown.
node("hitreaction", "WTASavageHitReact", "Bob_HitReact_01",
     [NET, cond_bool("useRagdollVehicleCollision", False), cond_bool("bKnockedDown", False)],
     [("FallOnFront", "Start", "false"), ("CancelKnockDown", "Start", "true"), ("SetState", "Start", "")],
     speed="1.40", looped="false", priority=20)
node("bumped", "WTASavageBumped", "Bob_HitReact_01", [NET],
     [("SetVariable", "Start", "BumpAnimFinished=true"), ("SetVariable", "End", "BumpAnimFinished=true")],
     speed="2.50", blend="0.00", looped="false", priority=10)
node("staggerback", "WTASavageStaggerBack", "Bob_HitReact_01",
     [NET, cond_bool("useRagdollVehicleCollision", False)],
     [("SetState", "Start", "")], speed="1.40", blend="0.10", looped="false", priority=20)

# Fences and windows. Same engine variables the vanilla nodes use.
def climb(kind, started, outcome, name, anim, speed, events, blend="0.05", early=False):
    conds = [cond_bool("Climb%sStarted" % kind, started)]
    if outcome:
        conds.append(("Climb%sOutcome" % kind, "STRING", outcome))
    conds.append(NET)
    extra = ["<m_EarlyTransitionOut>true</m_EarlyTransitionOut>"] if early else []
    node("climb" + kind.lower(), name, anim, conds, events, speed=speed, blend=blend, looped="false",
         priority=10, extra=extra)

F = "Fence"
climb(F, False, None, "WTASavageClimbFenceStart", "Bob_VaultOver_Start", "1.04",
      [("SetVariable", "End", "ClimbFenceStarted=true")], early=True)
climb(F, True, "success", "WTASavageClimbFenceEnd", "Bob_VaultOver_End", "1.04",
      [("SetVariable", "End", "ClimbFenceFinished=true")])
climb(F, True, "lunge", "WTASavageClimbFenceLunge", "Bob_VaultOver_End", "1.04",
      [("SetVariable", "End", "ClimbFenceFinished=true")])
climb(F, True, "obstacle", "WTASavageClimbFenceObstacle", "Bob_VaultOver_Fail", "1.20",
      [("SetVariable", "End", "ClimbFenceFinished=true")], blend="0.20")
W = "Window"
climb(W, False, None, "WTASavageClimbWindowStart", "Bob_ClimbWindowStart", "0.96",
      [("SetVariable", "End", "ClimbWindowStarted=true"), ("SetVariable", "0.5", "BlockWindow=true")],
      blend="0.20", early=True)
climb(W, True, "success", "WTASavageClimbWindowEnd", "Bob_ClimbWindowEnd", "0.96",
      [("SetVariable", "End", "ClimbWindowFinished=true"), ("SetVariable", "0.1", "BlockWindow=false")], blend="0.20")
climb(W, True, "lunge", "WTASavageClimbWindowLunge", "Bob_ClimbWindowEnd", "0.96",
      [("SetVariable", "End", "ClimbWindowFinished=true")], blend="0.20")
climb(W, True, "obstacle", "WTASavageClimbWindowObstacle", "Bob_ClimbWindowObs_End", "0.80",
      [("SetVariable", "End", "ClimbWindowFinished=true"), ("SetVariable", "0.25", "BlockWindow=false")], blend="0.20")
