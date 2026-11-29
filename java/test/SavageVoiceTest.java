import java.lang.instrument.Instrumentation;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.atomic.AtomicLong;
import net.bytebuddy.agent.ByteBuddyAgent;
import wtagarou.visuals.*;

/** Real ZombieBuddy advice on fixtures shaped like the engine funnels: savage
 * turn/moan/bite/hurt handling and beast-form player voices. */
public final class SavageVoiceTest {
    static int checks;
    static void check(boolean ok, String why) { checks++; if (!ok) throw new AssertionError("FAIL: " + why); }

    public static class Emitter {
        public final List<Long> stopped = new ArrayList<>();
        public void stopSoundLocal(long handle) { stopped.add(handle); }
    }
    public static class Zombie {
        public int turns, moans; public long vocalEvent;
        public final List<String> sounds = new ArrayList<>();
        public final Emitter emitter = new Emitter();
        public void setTurnAlertedValues(int x, int y) { turns++; }
        public void updateVocalProperties() { moans++; }
        public String getBiteSoundName() { return "ZombieBite"; }
        public void playHurtSound() { sounds.add("zombie groan"); }
        public Emitter getEmitter() { return emitter; }
        public long playSound(String s) { sounds.add(s); return 1L; }
    }
    public static class Player {
        public final List<String> sounds = new ArrayList<>(), human = new ArrayList<>();
        public void playHurtSound() { human.add("hurt"); }
        public long playerVoiceSound(String name) { human.add(name); return 1L; }
        public long playSound(String s) { sounds.add(s); return 1L; }
    }

    public static void main(String[] args) throws Exception {
        Instrumentation inst = ByteBuddyAgent.install();
        WolfCombatTest.installAll(inst, Zombie.class,
                new Class<?>[]{SavageTurnPatch.class, SavageVoicePatch.class, SavageBitePatch.class, HurtVoicePatch.class},
                new String[]{"setTurnAlertedValues", "updateVocalProperties", "getBiteSoundName", "playHurtSound"});
        WolfCombatTest.installAll(inst, Player.class,
                new Class<?>[]{HurtVoicePatch.class, BeastVoicePatch.class},
                new String[]{"playHurtSound", "playerVoiceSound"});
        AtomicLong time = new AtomicLong(0);
        var voiceClock = StealthRuntime.class.getDeclaredField("voiceClock");
        voiceClock.setAccessible(true);
        voiceClock.set(null, (java.util.function.LongSupplier) time::get);
        var savageClock = SavageRuntime.class.getDeclaredField("clock");
        savageClock.setAccessible(true);
        savageClock.set(null, (java.util.function.LongSupplier) time::get);

        // Ordinary zombies are untouched.
        Zombie plain = new Zombie();
        plain.setTurnAlertedValues(1, 2); plain.updateVocalProperties(); plain.playHurtSound();
        check(plain.turns == 1 && plain.moans == 1, "ordinary zombie still turns toward sounds and moans");
        check("ZombieBite".equals(plain.getBiteSoundName()), "ordinary zombie keeps the zombie bite");
        check(plain.sounds.equals(List.of("zombie groan")), "ordinary zombie keeps its groan");

        // Savage.
        Zombie wolf = new Zombie();
        check(WTAGarouJava.markSavage(wolf, "WTAGarou_HispoGrowl", "WTAGarou_HispoBark", "WTAGarou_HispoBark"), "markSavage accepted");
        check(!WTAGarouJava.markSavage(null, "", "", ""), "null zombie refused");
        wolf.setTurnAlertedValues(3, 4);
        check(wolf.turns == 0, "savage never starts the alerted turn");
        wolf.vocalEvent = 77L;
        wolf.updateVocalProperties();
        check(wolf.moans == 0, "savage registers no zombie moan");
        check(wolf.emitter.stopped.equals(List.of(77L)) && wolf.vocalEvent == 0L, "a running moan is stopped: " + wolf.emitter.stopped);
        wolf.updateVocalProperties();
        check(wolf.emitter.stopped.size() == 1, "nothing more to stop once the moan is gone");
        check("WTAGarou_HispoBark".equals(wolf.getBiteSoundName()), "savage bite is the form attack sound: " + wolf.getBiteSoundName());
        wolf.playHurtSound();
        check(wolf.sounds.equals(List.of("WTAGarou_HispoBark")), "savage hurt is the form hurt sound, no groan: " + wolf.sounds);
        wolf.playHurtSound();
        check(wolf.sounds.size() == 1, "hurt sound is rate limited");
        time.addAndGet(SavageRuntime.HURT_GAP_NANOS + 1);
        wolf.playHurtSound();
        check(wolf.sounds.size() == 2, "hurt sound plays again after the gap");
        // A savage without an attack sound keeps the zombie bite name.
        Zombie quiet = new Zombie();
        WTAGarouJava.markSavage(quiet, "", "", "");
        check("ZombieBite".equals(quiet.getBiteSoundName()), "empty attack sound leaves the bite name alone");
        // Unmark restores everything.
        WTAGarouJava.clearSavage(wolf);
        wolf.setTurnAlertedValues(1, 1); wolf.updateVocalProperties();
        check(wolf.turns == 1 && wolf.moans == 1 && "ZombieBite".equals(wolf.getBiteSoundName()), "clearSavage restores zombie behaviour");

        // Players.
        Player human = new Player();
        human.playerVoiceSound("Cough"); human.playHurtSound();
        check(human.human.equals(List.of("Cough", "hurt")) && human.sounds.isEmpty(), "player without a voice profile keeps human sounds");

        Player lupus = new Player();
        WTAGarouJava.setVoice(lupus, "WTAGarou_WolfBark", "WTAGarou_WolfGrowl", 20, 4);
        lupus.playerVoiceSound("PainFromScratch");
        check(lupus.human.isEmpty() && lupus.sounds.equals(List.of("WTAGarou_WolfBark")), "Lupus pain is a bark: " + lupus.sounds);
        lupus.playerVoiceSound("PainFromLacerate");
        lupus.playHurtSound();
        check(lupus.sounds.size() == 1 && lupus.human.isEmpty(), "pain sounds share one gate and never fall back to human");
        time.addAndGet(BeastVoiceRuntime.PAIN_GAP_NANOS + 1);
        lupus.playHurtSound();
        check(lupus.sounds.size() == 2 && lupus.human.isEmpty(), "pain plays again after the gap");
        lupus.playerVoiceSound("Cough");
        check(lupus.sounds.get(2).equals("WTAGarou_WolfGrowl"), "Lupus cough is a growl: " + lupus.sounds);
        lupus.playerVoiceSound("SneezeHeavy");
        check(lupus.sounds.size() == 3 && lupus.human.isEmpty(), "involuntary noises are rate limited");
        time.addAndGet(BeastVoiceRuntime.GROWL_GAP_NANOS + 1);
        lupus.playerVoiceSound("SneezeHeavy");
        check(lupus.sounds.size() == 4, "growl again after the gap");

        // The Lua pain bark claims the same gate.
        time.addAndGet(BeastVoiceRuntime.PAIN_GAP_NANOS + 1);
        check(WTAGarouJava.claimPain(lupus), "gate open: Lua may bark");
        lupus.playHurtSound();
        check(lupus.sounds.size() == 4, "Java pain stays quiet right after a Lua bark");
        check(WTAGarouJava.claimPain(human), "players without a profile are never gated");

        // Crinos: the standing roar is a Q shout, so pain is the growl.
        Player crinos = new Player();
        WTAGarouJava.setVoice(crinos, "WTAGarou_CrinosRoar", "WTAGarou_CrinosGrowl", 45, 9);
        crinos.playerVoiceSound("DeathAlone");
        check(crinos.sounds.equals(List.of("WTAGarou_CrinosPain")) && crinos.human.isEmpty(), "Crinos pain rolls the pain group: " + crinos.sounds);

        // Crinos attack grunts: the attack group, at most one every 4 s; hurt and shouts the pain group.
        Player swinger = new Player();
        WTAGarouJava.setVoice(swinger, "WTAGarou_CrinosRoar", "WTAGarou_CrinosGrowl", 45, 9);
        time.addAndGet(BeastVoiceRuntime.CRINOS_ATTACK_GAP_NANOS + 1);
        swinger.playerVoiceSound("MeleeAttack");
        time.addAndGet(BeastVoiceRuntime.GROWL_GAP_NANOS + 1);
        swinger.playerVoiceSound("MeleeShove");
        check(swinger.sounds.equals(List.of("WTAGarou_CrinosAttack")), "Crinos swing grunts are rate limited past the old 1.5 s gap: " + swinger.sounds);
        time.addAndGet(BeastVoiceRuntime.CRINOS_ATTACK_GAP_NANOS + 1);
        swinger.playerVoiceSound("MeleeStomp");
        check(swinger.sounds.equals(List.of("WTAGarou_CrinosAttack", "WTAGarou_CrinosAttack")), "Crinos attack grunt plays again after the long gap: " + swinger.sounds);
        time.addAndGet(BeastVoiceRuntime.PAIN_GAP_NANOS + 1);
        swinger.playHurtSound();
        check(swinger.sounds.get(2).equals("WTAGarou_CrinosPain"), "Crinos hurt rolls the pain group: " + swinger.sounds);
        time.addAndGet(BeastVoiceRuntime.PAIN_GAP_NANOS + 1);
        swinger.playerVoiceSound("PainFromScratch");
        check(swinger.sounds.get(3).equals("WTAGarou_CrinosPain"), "Crinos wounded yell rolls the pain group: " + swinger.sounds);
        time.addAndGet(BeastVoiceRuntime.CRINOS_ATTACK_GAP_NANOS + 1);
        swinger.playerVoiceSound("Exercise");
        check(swinger.sounds.get(4).equals("WTAGarou_CrinosGrunt"), "Crinos subtle noise rolls the grunt group (growl, shift roar, Hispo growl): " + swinger.sounds);

        // Subtle vs loud (0.5.9 follow-up): subtle noises sniff or growl, loud ones bark.
        for (String n : new String[]{"Exercise", "SighBored", "SighSad", "SighReliefed", "SneezeLight", "MuffledCough",
                "FreezeShiver", "Smoke", "LureTsk", "ApplyBandage", "ClimbWindow", "JumpLow", "HeavyBreathing", "BreathingExhausted"})
            check(BeastVoiceRuntime.kind(n) == BeastVoiceRuntime.Kind.SNIFF, n + " is a sniff: " + BeastVoiceRuntime.kind(n));
        for (String n : new String[]{"PainMoodle", "CorpseLowEffort", "CorpseDragging", "SomethingNew"})
            check(BeastVoiceRuntime.kind(n) == BeastVoiceRuntime.Kind.SOFT_GROWL, n + " is a soft growl: " + BeastVoiceRuntime.kind(n));
        for (String n : new String[]{"PainFromScratch", "PainFromBite", "PainFromFallHigh", "PainFromFallLow", "PainfromLacerate",
                "PainFromGlassCut", "PainFromRunIntoWall", "DeathAlone", "DeathEaten", "DeathFall", "SneezeHeavy", "LureCmon", "JumpHigh"})
            check(BeastVoiceRuntime.kind(n) == BeastVoiceRuntime.Kind.BARK, n + " is a bark: " + BeastVoiceRuntime.kind(n));
        for (String n : new String[]{"Cough", "MeleeAttack", "MeleeAttackHeavy", "MeleeShove", "MeleeStab", "MeleeStomp", "CorpseHighEffort"})
            check(BeastVoiceRuntime.kind(n) == BeastVoiceRuntime.Kind.LOUD_GROWL, n + " is a loud growl: " + BeastVoiceRuntime.kind(n));
        Player panting = new Player();
        WTAGarouJava.setVoice(panting, "WTAGarou_WolfBark", "WTAGarou_WolfGrowl", 20, 4);
        panting.playerVoiceSound("Exercise");
        time.addAndGet(BeastVoiceRuntime.GROWL_GAP_NANOS + 1);
        panting.playerVoiceSound("PainMoodle");
        check(panting.sounds.equals(List.of("WTAGarou_WolfSniff", "WTAGarou_WolfGrowl")) && panting.human.isEmpty(),
                "Lupus subtle noises sniff and growl, never bark: " + panting.sounds);
        Player crinosSoft = new Player();
        WTAGarouJava.setVoice(crinosSoft, "WTAGarou_CrinosRoar", "WTAGarou_CrinosGrowl", 45, 9);
        crinosSoft.playerVoiceSound("Exercise");
        check(crinosSoft.sounds.equals(List.of("WTAGarou_CrinosGrunt")), "Crinos subtle noise is the grunt group, no sniff: " + crinosSoft.sounds);
        Player hispoSoft = new Player();
        WTAGarouJava.setVoice(hispoSoft, "WTAGarou_HispoBark", "WTAGarou_HispoGrowl", 30, 6);
        hispoSoft.playerVoiceSound("SighBored");
        check(hispoSoft.sounds.equals(List.of("WTAGarou_WolfSniff")), "Hispo subtle noise is a sniff: " + hispoSoft.sounds);

        // Hispo.
        Player hispo = new Player();
        WTAGarouJava.setVoice(hispo, "WTAGarou_HispoBark", "WTAGarou_HispoGrowl", 30, 6);
        hispo.playerVoiceSound("PainFromScratch");
        hispo.playerVoiceSound("Cough");
        check(hispo.sounds.equals(List.of("WTAGarou_HispoBark", "WTAGarou_HispoGrowl")), "Hispo bark and growl: " + hispo.sounds);

        // Leaving the form (empty voice) returns the human sounds.
        WTAGarouJava.setVoice(hispo, "", "", 30, 6);
        hispo.playerVoiceSound("Cough");
        check(hispo.human.equals(List.of("Cough")), "back to Glabro/Homid: human voice returns");

        System.out.println("SavageVoiceTest passed (" + checks + " checks)");
    }
}
