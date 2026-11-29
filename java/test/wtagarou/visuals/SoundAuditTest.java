package wtagarou.visuals;

import java.io.ByteArrayOutputStream;
import java.io.PrintStream;
import java.lang.instrument.Instrumentation;
import net.bytebuddy.ByteBuddy;
import net.bytebuddy.agent.ByteBuddyAgent;
import net.bytebuddy.asm.Advice;
import net.bytebuddy.dynamic.loading.ClassReloadingStrategy;
import static net.bytebuddy.matcher.ElementMatchers.named;

/** The sound audit with the real advice classes on a fixture shaped like
 *  zombie.characters.CharacterSoundEmitter. Not a game test: it proves the
 *  grouping, the verdicts, the caps and that a broken emitter never throws. */
public final class SoundAuditTest {
    static int checks;
    static void check(boolean ok, String why) { checks++; if (!ok) throw new AssertionError("FAIL: " + why); }

    public static class Chr {
        public final String state, action; public final boolean local;
        public Chr(String state, String action, boolean local) { this.state = state; this.action = action; this.local = local; }
        public String getCurrentStateName() { return state; }
        public String getCurrentActionContextStateName() { return action; }
        public boolean isLocalPlayer() { return local; }
    }
    public static class Emitter {
        public Object character;
        public long next = 7L, forced = -1L;
        public Emitter(Object c) { character = c; }
        long h() { return forced >= 0 ? forced : next++; }
        public long playVocals(String f) { return h(); }
        public void playFootsteps(String f, float v) { }
        public long playSound(String f) { return h(); }
        public long playSound(String f, boolean w) { return h(); }
        public long playSound(String f, Object proxy) { return h(); }
        public long playSoundImpl(String f, Object proxy) { return h(); }
    }

    static void install(Instrumentation inst, Class<?> target, Class<?>[] patches, String[] methods) throws Exception {
        Class<?> transformer = Class.forName("me.zed_0xff.zombie_buddy.PatchTransformer");
        var transform = transformer.getDeclaredMethod("transformPatchClass", Class.class, Instrumentation.class, int.class, boolean.class);
        transform.setAccessible(true);
        var builder = new ByteBuddy().redefine(target);
        for (int i = 0; i < patches.length; i++) {
            Class<?> advice = (Class<?>) transform.invoke(null, patches[i], inst, 0, false);
            builder = builder.visit(Advice.to(advice).on(named(methods[i])));
        }
        builder.make().load(target.getClassLoader(), ClassReloadingStrategy.of(inst));
    }

    static ByteArrayOutputStream cap;
    static PrintStream real;
    static void capture() { real = System.out; cap = new ByteArrayOutputStream(); System.setOut(new PrintStream(cap, true)); }
    static String release() { System.setOut(real); String s = cap.toString(); cap.reset(); return s; }
    static int count(String text, String part) { int n = 0, i = 0; while ((i = text.indexOf(part, i)) >= 0) { n++; i += part.length(); } return n; }

    public static void main(String[] args) throws Exception {
        Instrumentation inst = ByteBuddyAgent.install();
        install(inst, Emitter.class,
                new Class<?>[]{SoundAuditPatch.class, SoundAuditImplPatch.class, SoundAuditVocalsPatch.class, SoundAuditStepPatch.class},
                new String[]{"playSound", "playSoundImpl", "playVocals", "playFootsteps"});

        Chr crinos = new Chr("PlayerHitReactionState", "hitreaction", true);
        Chr homid = new Chr("IdleState", "idle", true);
        Chr lupus = new Chr("IdleState", "idle", false);
        Chr savage = new Chr("AttackState", "attack", false);
        Chr zombie = new Chr("IdleState", "idle", false);
        Chr unknown = new Chr("IdleState", "idle", true);
        SoundAudit.resetForTest();
        SoundAudit.subjectOverride = c -> c == zombie ? null : c == savage ? "savage" : ((Chr) c).local ? "player-local" : "player-remote";
        SoundAudit.setForm(crinos, "Crinos");
        SoundAudit.setForm(homid, "Homid");
        SoundAudit.setForm(lupus, "Lupus");
        SoundAudit.setForm(savage, "Savage:Crinos");

        capture();
        Emitter e = new Emitter(crinos);
        // a human voice reaching a Crinos, a mod sound, repeated sounds
        e.playVocals("PainFromScratch");
        e.playVocals("PainFromScratch");
        e.playVocals("PainFromScratch");
        e.playSound("WTAGarou_CrinosPain");
        e.playSound("WTAGarou_CrinosPain", true);
        e.playSoundImpl("WTAGarou_CrinosGrowl", null);
        new Emitter(homid).playVocals("PainFromScratch");
        new Emitter(lupus).playFootsteps("HumanFootstepsWood", 1f);
        new Emitter(lupus).playSound("ZombieScratch");
        Emitter s = new Emitter(savage);
        s.playSound("ZombieBite");
        s.forced = 0L;
        s.playSound("WTAGarou_Nonexistent");
        new Emitter(zombie).playVocals("ZombieMoan");
        new Emitter(unknown).playSound("Cough");
        SoundAudit.subjectOverride = c -> c == unknown ? "player-local" : null;
        new Emitter(unknown).playSound("Cough");   // no form reported
        String out = release();

        check(count(out, "NEW verdict=LEAK-VOICE subject=player-local form=Crinos channel=vocals sound=PainFromScratch") == 1,
                "the human voice is flagged once, not three times");
        check(out.contains("state=PlayerHitReactionState action=hitreaction"), "the action the character was in is logged");
        check(out.contains("NEW verdict=MOD subject=player-local form=Crinos channel=sound sound=WTAGarou_CrinosPain"),
                "a mod sound is not a leak");
        check(out.contains("channel=soundImpl sound=WTAGarou_CrinosGrowl"), "the networked half is its own channel");
        check(out.contains("NEW verdict=HUMAN-VOICE subject=player-local form=Homid"), "Homid keeps its human voice and it is listed as a human voice");
        check(out.contains("NEW verdict=VANILLA subject=player-remote form=Lupus channel=footsteps sound=HumanFootstepsWood"),
                "vanilla footsteps in a wolf form are listed");
        check(out.contains("NEW verdict=LEAK-ZOMBIE subject=player-remote form=Lupus channel=sound sound=ZombieScratch"),
                "a zombie sound in a wolf form is a leak");
        check(out.contains("NEW verdict=LEAK-ZOMBIE subject=savage form=Savage:Crinos channel=sound sound=ZombieBite"),
                "a savage making a zombie sound is a leak");
        check(out.contains("NEW verdict=MOD-NOHANDLE subject=savage form=Savage:Crinos channel=sound sound=WTAGarou_Nonexistent") && out.contains("handle=none"),
                "a mod sound the engine would not start is called out");
        check(!out.contains("ZombieMoan"), "ordinary zombies are not recorded");
        check(out.contains("verdict=UNKNOWN-FORM") && out.contains("sound=Cough"), "no reported form is its own verdict");
        check(!out.contains("via=-"), "the caller is recorded: " + out);

        // The counted table: worst first, repeats counted.
        capture();
        String table = SoundAudit.printReport(true);
        release();
        check(table.contains("SUMMARY begin rows=") && table.contains("ROW count=3 verdict=LEAK-VOICE subject=player-local form=Crinos channel=vocals sound=PainFromScratch"),
                "the table counts repeats");
        check(table.indexOf("LEAK-VOICE") < table.indexOf("verdict=MOD "), "leaks are listed before mod sounds");
        check(SoundAudit.status().contains("leak rows=3"), "status counts leak rows: " + SoundAudit.status());

        // Summary prints on its own after the gap, only when something new happened.
        SoundAudit.resetForTest();
        long[] now = {1_000L};
        SoundAudit.clock = () -> now[0];
        SoundAudit.subjectOverride = c -> "player-local";
        SoundAudit.setForm(crinos, "Crinos");
        capture();
        Emitter t = new Emitter(crinos);
        t.playVocals("Cough");
        now[0] += SoundAudit.SUMMARY_GAP_NANOS + 1;
        t.playVocals("Cough");
        String timed = release();
        check(count(timed, "SUMMARY begin") == 1 && timed.contains("ROW count=2"), "summary after the gap");
        capture();
        now[0] += SoundAudit.SUMMARY_GAP_NANOS + 1;
        t.playVocals("Cough");
        now[0] += SoundAudit.SUMMARY_GAP_NANOS + 1;
        String again = release();
        check(count(again, "SUMMARY begin") == 1, "one more summary");

        // Next update: world sounds (savage barks) are logged, and a bandage is not a voice.
        SoundAudit.resetForTest();
        capture();
        SoundAudit.recordWorld("WTAGarou_WolfGrowl");
        SoundAudit.recordWorld("WTAGarou_WolfGrowl");
        SoundAudit.recordWorld("SomeVanillaSound");
        String world = release();
        check(count(world, "NEW verdict=MOD subject=world form=- channel=world sound=WTAGarou_WolfGrowl") == 1, "a world sound is logged once: " + world);
        check(world.contains("NEW verdict=VANILLA subject=world"), "a vanilla world sound is listed");
        check(SoundAudit.printReport(true).contains("ROW count=2 verdict=MOD subject=world"), "world sounds are counted");
        check(SoundAudit.verdict("Crinos", "sound", "FirstAidApplyBandage", false, "ok").equals("VANILLA"), "applying a bandage is not a voice leak");
        check(SoundAudit.verdict("Glabro", "vocals", "VoiceMaleMeleeAttack", false, "ok").equals("HUMAN-VOICE"), "a Glabro yell is a human voice");
        check(SoundAudit.verdict("Glabro", "footsteps", "HumanFootstepsWood", false, "ok").equals("HUMAN-BASELINE"), "Glabro steps stay baseline");

        // Row cap, and the logger is silent when disabled.
        SoundAudit.resetForTest();
        SoundAudit.subjectOverride = c -> "player-local";
        SoundAudit.setForm(crinos, "Crinos");
        capture();
        for (int i = 0; i < SoundAudit.MAX_ROWS + 50; i++) new Emitter(crinos).playSound("Sound" + i);
        String capped = release();
        check(count(capped, " NEW ") == SoundAudit.MAX_ROWS, "no more NEW lines than rows");
        SoundAudit.enabled = false;
        capture();
        new Emitter(crinos).playSound("AfterDisable");
        check(release().isEmpty(), "disabled means silent");

        // A broken emitter or character never throws into the engine.
        SoundAudit.resetForTest();
        SoundAudit.record(null, "sound", "X", 1L);
        SoundAudit.record(new Object(), "sound", "X", 1L);
        SoundAudit.record(new Emitter(null), "sound", "X", 1L);
        SoundAudit.record(new Emitter(crinos), "sound", null, 1L);
        SoundAudit.record(new Emitter(crinos), "sound", "", 1L);
        // The engine call still returns what it returned.
        Emitter plain = new Emitter(crinos);
        plain.next = 41L;
        check(plain.playSound("A") == 41L && plain.playVocals("B") == 42L, "return values are untouched");
        System.out.println("SoundAuditTest passed " + checks + " checks");
    }
}
