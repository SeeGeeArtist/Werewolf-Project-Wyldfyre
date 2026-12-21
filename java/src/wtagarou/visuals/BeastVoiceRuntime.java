package wtagarou.visuals;

/**
 * Players in a beast form (Lupus, Hispo, Crinos) make beast sounds for the
 * involuntary noises the game voices as a human: pain, coughs, sneezes,
 * effort, death. Glabro and Homid have no voice profile and are untouched.
 *
 * Uses the same Profile the Q shout uses (StealthRuntime): hasVoice() is true
 * exactly for the beast forms. See kind(): subtle noises are a sniff or soft
 * growl, loud ones a bark, effort grunts a growl. Crinos always growls (its
 * standing roar is the Q shout).
 */
public final class BeastVoiceRuntime {
    public static final long PAIN_GAP_NANOS = 1_200_000_000L;
    public static final long GROWL_GAP_NANOS = 1_500_000_000L;
    /** Crinos attack grunts: at most one every 4 s (0.5.9 follow-up; they were every 1.5 s and droned on). */
    public static final long CRINOS_ATTACK_GAP_NANOS = 4_000_000_000L;
    /** Crinos voice groups (wtagarou_sounds.txt): the engine rolls one clip per play. */
    public static final String CRINOS_PAIN_SOUND = "WTAGarou_CrinosPain";
    public static final String CRINOS_ATTACK_SOUND = "WTAGarou_CrinosAttack";
    /** Next update: Crinos effort and subtle noises (the fence-vault grunt,
     * climbing, low effort) roll the Crinos growl, the Crinos shift roar or the
     * Hispo growl instead of always the growl (Nov 28 test: the same growl on
     * every vault). The Q whisper keeps the plain growl (shoutCrouched). */
    public static final String CRINOS_GRUNT_SOUND = "WTAGarou_CrinosGrunt";
    public static volatile long pains, growls, suppressed;

    static String painSound(StealthRuntime.Profile p) {
        if (isCrinos(p)) return CRINOS_PAIN_SOUND;
        String s = p.shoutStanding;
        if (s == null || "WTAGarou_CrinosRoar".equals(s)) s = p.shoutCrouched;
        return s != null ? s : p.shoutStanding;
    }
    static String growlSound(StealthRuntime.Profile p) {
        return p.shoutCrouched != null ? p.shoutCrouched : p.shoutStanding;
    }

    /** Pain gate shared with the Lua pain bark (WTAGarouWolfVoice): true when
     * a pain sound may play now. Players outside the beast forms get true. */
    public static boolean claimPain(Object character) {
        StealthRuntime.Profile p = StealthRuntime.profile(character);
        if (p == null || !p.hasVoice()) return true;
        long now = StealthRuntime.voiceClock.getAsLong();
        if (now - p.nextPainNanos < 0) return false;
        p.nextPainNanos = now + PAIN_GAP_NANOS;
        return true;
    }

    /** How loud a human voice line is, and so which beast sound replaces it. */
    public enum Kind { SNIFF, SOFT_GROWL, LOUD_GROWL, BARK }
    public static final String SNIFF_SOUND = "WTAGarou_WolfSniff";

    /** Subtle noises (breathing, sighs, light sneezes, low effort, the pain
     * moodle's groan) become a sniff or a growl; loud, urgent ones (pain from a
     * wound or fall, death, heavy sneeze, a shouted lure) a bark; effort and
     * attack grunts a growl. Names from the B42 voice list
     * (pzwiki Events: PlayerVoiceSound); unknown names are soft growls. */
    public static Kind kind(String name) {
        String n = name == null ? "" : name.trim().toLowerCase();
        if (n.startsWith("painfrom") || n.contains("death") || n.contains("dying") || n.contains("scream")
                || n.contains("sneezeheavy") || n.contains("lurecmon") || n.contains("jumphigh")
                || n.contains("yell") || n.contains("shout")) return Kind.BARK;
        if (n.contains("breath") || n.contains("pant") || n.contains("exhaust") || n.contains("tired")
                || n.contains("sigh") || n.contains("smoke") || n.contains("sneezelight") || n.contains("muffled")
                || n.contains("shiver") || n.contains("tsk") || n.contains("exercise") || n.contains("bandage")
                || n.contains("climb") || n.contains("jumplow") || n.contains("sniff")) return Kind.SNIFF;
        if (n.contains("melee") || n.contains("higheffort") || n.equals("cough") || n.contains("heavy")
                || n.contains("attack") || n.contains("stomp") || n.contains("shove")) return Kind.LOUD_GROWL;
        return Kind.SOFT_GROWL;   // PainMoodle, CorpseLowEffort, CorpseDragging, anything new
    }
    static boolean isCrinos(StealthRuntime.Profile p) {
        return "WTAGarou_CrinosRoar".equals(p.shoutStanding);
    }
    /** The sound for a kind. Crinos never barks or sniffs like a wolf: pain and
     * shouts roll the Crinos pain group, attack grunts the Crinos attack group,
     * everything else the growl. (Q stays the separate manual roar.) */
    static String soundFor(StealthRuntime.Profile p, Kind k) {
        if (isCrinos(p)) {
            if (k == Kind.BARK) return CRINOS_PAIN_SOUND;
            if (k == Kind.LOUD_GROWL) return CRINOS_ATTACK_SOUND;
            return CRINOS_GRUNT_SOUND;
        }
        switch (k) {
            case BARK: return painSound(p);
            case SNIFF: return SNIFF_SOUND;
            default: return growlSound(p);
        }
    }
    private static final java.util.Set<String> LOGGED = java.util.concurrent.ConcurrentHashMap.newKeySet();

    /** IsoPlayer.playerVoiceSound(name): true when a beast sound replaced the
     * human voice (the engine call is skipped). Barks share the pain gate;
     * everything else shares the growl gate. */
    public static boolean voice(Object character, String name) {
        StealthRuntime.Profile p = StealthRuntime.profile(character);
        if (p == null || !p.hasVoice()) return false;
        Kind k = kind(name);
        String sound = soundFor(p, k);
        if (LOGGED.size() < 48 && LOGGED.add((isCrinos(p) ? "C:" : "W:") + name))
            System.out.println("[WTAGarou Java][BeastVoice] '" + name + "' (" + k.name().toLowerCase().replace('_', ' ')
                    + ") -> " + sound);
        if (k == Kind.BARK) {
            if (claimPain(character)) { pains++; StealthRuntime.playSound(character, sound); }
            else suppressed++;
            return true;
        }
        long now = StealthRuntime.voiceClock.getAsLong();
        if (now - p.nextGrowlNanos >= 0) {
            p.nextGrowlNanos = now + (isCrinos(p) && k == Kind.LOUD_GROWL ? CRINOS_ATTACK_GAP_NANOS : GROWL_GAP_NANOS);
            growls++;
            StealthRuntime.playSound(character, sound);
        } else suppressed++;
        return true;
    }

    /** IsoGameCharacter.playHurtSound for a player or savage. */
    public static boolean hurt(Object character) {
        if (SavageRuntime.hurt(character)) return true;
        StealthRuntime.Profile p = StealthRuntime.profile(character);
        if (p == null || !p.hasVoice()) return false;
        if (claimPain(character)) { pains++; StealthRuntime.playSound(character, painSound(p)); }
        else suppressed++;
        return true;
    }

    public static String status() {
        return "beast voice: pains=" + pains + "; growls=" + growls + "; dropped=" + suppressed;
    }
}
