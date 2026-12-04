package wtagarou.visuals;

import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.WeakHashMap;
import java.util.function.LongSupplier;

/** Next update: log-only sound audit. Changes no sound, no timing, no state.
 *
 *  Every sound a player or a savage werewolf starts goes through one of five
 *  CharacterSoundEmitter methods (playVocals, playFootsteps, playSound,
 *  playSoundImpl; see SoundAuditPatch). For each one this records WHO made it
 *  (local player, remote player, savage), their CURRENT FORM, the channel
 *  (vocals / footsteps / sound), the sound name, what the character was doing
 *  (engine state and action state), and who asked for it (the first few Java
 *  frames and Lua file:line frames). Rows are counted, never repeated: one
 *  NEW line the first time a combination is seen, then a counted summary every
 *  few minutes and on /garou audio.
 *
 *  Verdicts: MOD (a WTAGarou_* sound), MOD-NOHANDLE (a mod sound the engine
 *  refused to start: unknown name or no emitter), LEAK-VOICE and LEAK-ZOMBIE
 *  (a vanilla voice or zombie sound reached a beast form or savage),
 *  VANILLA (any other vanilla sound in a beast form: footsteps, impacts),
 *  HUMAN-VOICE (a human voice in Homid or Glabro: by design, but it is what
 *  the player hears as the character yelling), HUMAN-BASELINE (any other human
 *  sound in Homid or Glabro), and
 *  UNKNOWN-FORM (the form was not reported yet). tools/sound_audit_report.py
 *  turns the console lines into a list of sounds to replace. */
public final class SoundAudit {
    public static final String TAG = "[WTAGarou Java][SoundAudit]";
    public static final int MAX_ROWS = 600;
    public static final int MAX_NEW_LINES = 600;
    public static final int SUMMARY_ROWS = 80;
    public static final long SUMMARY_GAP_NANOS = 180_000_000_000L;

    static final class Row {
        String verdict, subject, form, channel, sound, state, action, handle, via, lua;
        long count;
    }

    private static final Map<String, Row> ROWS = new LinkedHashMap<>();
    private static final Map<Object, String> FORMS = Collections.synchronizedMap(new WeakHashMap<>());
    static LongSupplier clock = System::nanoTime;
    /** Off by default since Dec 2 night (its job, finding stray human sounds in beast forms, is done).
     *  Lua turns it on from WTAGarou.Diagnostics.SOUND_AUDIT or /garou audio on. */
    static volatile boolean enabled = false;
    static boolean captureStacks = true;
    private static long ordinaryZombieSkipped, dropped, newLines, lastSummary, countAtSummary, total;
    private static boolean started;

    /** Lua reports the form (Homid, Glabro, Crinos, Hispo, Lupus, or Savage:<variant>). */
    public static void setForm(Object character, String form) {
        if (character == null) return;
        if (form == null || form.isEmpty()) FORMS.remove(character);
        else FORMS.put(character, form);
    }
    public static void clear(Object character) { if (character != null) FORMS.remove(character); }
    public static void clearAll() { FORMS.clear(); }
    public static void setEnabled(boolean on) { enabled = on; }

    // ------------------------------------------------------------ record --
    /** Called from the emitter patches after the engine call. Never throws. */
    public static void record(Object emitter, String channel, String sound, long handle) {
        if (!enabled || emitter == null || sound == null || sound.isEmpty()) return;
        try { recordUnchecked(emitter, channel, sound, handle); }
        catch (Throwable ignored) { /* a logger must never break a sound */ }
    }

    private static void recordUnchecked(Object emitter, String channel, String sound, long handle) throws ReflectiveOperationException {
        Object chr = Reflect.get(emitter, "character");
        if (chr == null) return;
        String subject = subjectOf(chr);
        if (subject == null) return;
        String form = FORMS.get(chr);
        if (form == null) form = subject.equals("savage") ? "Savage" : "?";
        String name = clean(sound);
        boolean mod = name.regionMatches(true, 0, "WTAGarou", 0, 8);
        String handleText = handle == 0L && !"footsteps".equals(channel) ? "none" : "ok";
        String state = clean(callString(chr, "getCurrentStateName"));
        String action = clean(callString(chr, "getCurrentActionContextStateName"));
        String verdict = verdict(form, channel, name, mod, handleText);
        String key = subject + "|" + form + "|" + channel + "|" + name + "|" + state + "|" + action + "|" + handleText;
        boolean fresh;
        Row row;
        synchronized (ROWS) {
            total++;
            row = ROWS.get(key);
            if (row == null) {
                if (ROWS.size() >= MAX_ROWS) { dropped++; return; }
                row = new Row();
                row.verdict = verdict; row.subject = subject; row.form = form; row.channel = channel;
                row.sound = name; row.state = state; row.action = action; row.handle = handleText;
                row.via = "-"; row.lua = "-";
                ROWS.put(key, row);
                fresh = true;
            } else fresh = false;
            row.count++;
        }
        if (fresh) {
            if (captureStacks) { row.via = javaCaller(); row.lua = luaCaller(); }
            if (newLines++ < MAX_NEW_LINES) System.out.println(TAG + " NEW " + format(row, false));
        }
        maybeSummary();
    }

    /** Next update: sounds the mod plays at a spot in the world (savage barks,
     *  growls, howls) never pass an emitter, so they were invisible to the audit.
     *  Lua reports them here; log only. */
    public static void recordWorld(String sound) {
        if (!enabled || sound == null || sound.isEmpty()) return;
        try {
            String name = clean(sound);
            boolean mod = name.regionMatches(true, 0, "WTAGarou", 0, 8);
            String key = "world|-|world|" + name;
            boolean fresh; Row row;
            synchronized (ROWS) {
                total++;
                row = ROWS.get(key);
                if (row == null) {
                    if (ROWS.size() >= MAX_ROWS) { dropped++; return; }
                    row = new Row();
                    row.verdict = mod ? "MOD" : "VANILLA"; row.subject = "world"; row.form = "-"; row.channel = "world";
                    row.sound = name; row.state = "-"; row.action = "-"; row.handle = "ok"; row.via = "-"; row.lua = "-";
                    ROWS.put(key, row);
                    fresh = true;
                } else fresh = false;
                row.count++;
            }
            if (fresh) {
                if (captureStacks) { row.via = javaCaller(); row.lua = luaCaller(); }
                if (newLines++ < MAX_NEW_LINES) System.out.println(TAG + " NEW " + format(row, false));
            }
            maybeSummary();
        } catch (Throwable ignored) { /* a logger must never break a sound */ }
    }

    /** Test seam: null in the game. */
    static java.util.function.Function<Object, String> subjectOverride;

    static String subjectOf(Object chr) {
        if (subjectOverride != null) return subjectOverride.apply(chr);
        for (Class<?> c = chr.getClass(); c != null; c = c.getSuperclass()) {
            String n = c.getName();
            if (n.equals("zombie.characters.IsoPlayer")) {
                String where = "player";
                try { where += Boolean.TRUE.equals(Reflect.call(chr, "isLocalPlayer")) ? "-local" : "-remote"; }
                catch (ReflectiveOperationException | RuntimeException e) { where += "-?"; }
                return where;
            }
            if (n.equals("zombie.characters.IsoZombie")) {
                if (SavageRuntime.isSavage(chr)) return "savage";
                ordinaryZombieSkipped++;
                return null;
            }
        }
        return null;
    }

    static boolean isBeast(String form) {
        return form.startsWith("Savage") || form.equals("Crinos") || form.equals("Hispo") || form.equals("Lupus");
    }

    static String verdict(String form, String channel, String sound, boolean mod, String handle) {
        if (mod) return "none".equals(handle) ? "MOD-NOHANDLE" : "MOD";
        if (form.equals("Homid") || form.equals("Glabro")) {
            // Next update: a human voice in a human form is by design, but it is what
            // the player hears as "my character yelled", so it gets its own verdict.
            return ("vocals".equals(channel) || voiceLike(sound.toLowerCase(Locale.ROOT))) ? "HUMAN-VOICE" : "HUMAN-BASELINE";
        }
        if (!isBeast(form)) return "UNKNOWN-FORM";
        String n = sound.toLowerCase(Locale.ROOT);
        if (n.contains("zombie")) return "LEAK-ZOMBIE";
        if ("vocals".equals(channel) || voiceLike(n)) return "LEAK-VOICE";
        return "VANILLA";
    }

    static boolean voiceLike(String n) {
        String[] words = {"pain", "scream", "yell", "shout", "cough", "sneeze", "moan", "groan", "hurt", "death",
                "dying", "gasp", "breath", "grunt", "voice", "callout", "effort", "sigh", "lure", "jump"};
        for (String w : words) if (n.contains(w)) return true;
        return false;
    }

    static String clean(String s) {
        if (s == null || s.isEmpty()) return "-";
        String t = s.trim().replaceAll("\\s+", "_");
        return t.length() > 80 ? t.substring(0, 80) : t;
    }

    private static String callString(Object chr, String method) {
        try { Object v = Reflect.call(chr, method); return v == null ? null : v.toString(); }
        catch (ReflectiveOperationException | RuntimeException e) { return null; }
    }

    // ----------------------------------------------------------- callers --
    /** First frames above the emitter: who asked for this sound. */
    static String javaCaller() {
        try {
            StackTraceElement[] frames = new Throwable().getStackTrace();
            List<String> out = new ArrayList<>();
            for (StackTraceElement f : frames) {
                String c = f.getClassName();
                if (c.equals("zombie.characters.CharacterSoundEmitter") || c.equals("wtagarou.visuals.SoundAudit")
                        || c.startsWith("net.bytebuddy") || c.startsWith("me.zed_0xff") || c.startsWith("java.")
                        || c.startsWith("jdk.")) continue;
                if (c.startsWith("se.krka.kahlua") || c.startsWith("zombie.Lua.")) { if (out.isEmpty() || !out.get(out.size() - 1).equals("Lua")) out.add("Lua"); continue; }
                out.add(simple(c) + "." + f.getMethodName());
                if (out.size() >= 4) break;
            }
            return out.isEmpty() ? "-" : String.join(">", out);
        } catch (Throwable t) { return "-"; }
    }

    private static String simple(String cls) {
        int i = cls.lastIndexOf('.');
        return i < 0 ? cls : cls.substring(i + 1);
    }

    /** Top Lua frames (file:line), read from the Kahlua call stack. Best effort. */
    static String luaCaller() {
        try {
            Class<?> lm = Class.forName("zombie.Lua.LuaManager");
            Object thread = lm.getField("thread").get(null);
            if (thread == null) return "-";
            Object co = Reflect.get(thread, "currentCoroutine");
            if (co == null) return "-";
            int top = (Integer) Reflect.call(co, "getCallframeTop");
            List<String> out = new ArrayList<>();
            for (int i = top - 1; i >= 0 && out.size() < 3; i--) {
                Object frame = Reflect.call(co, "getCallFrame", new Class<?>[]{int.class}, i);
                if (frame == null) continue;
                Object closure = Reflect.get(frame, "closure");
                if (closure == null) continue;
                Object proto = Reflect.get(closure, "prototype");
                String file = String.valueOf(Reflect.get(proto, "filename"));
                int slash = Math.max(file.lastIndexOf('/'), file.lastIndexOf('\\'));
                if (slash >= 0) file = file.substring(slash + 1);
                int line = -1;
                try {
                    int pc = (Integer) Reflect.get(frame, "pc");
                    int[] lines = (int[]) Reflect.get(proto, "lines");
                    if (lines != null && pc >= 0 && pc < lines.length) line = lines[pc];
                } catch (ReflectiveOperationException | RuntimeException ignored) {}
                out.add(file + ":" + line);
            }
            return out.isEmpty() ? "-" : String.join(">", out);
        } catch (Throwable t) { return "-"; }
    }

    // ------------------------------------------------------------ output --
    static String format(Row r, boolean withCount) {
        return (withCount ? "count=" + r.count + " " : "") + "verdict=" + r.verdict + " subject=" + r.subject
                + " form=" + r.form + " channel=" + r.channel + " sound=" + r.sound + " state=" + r.state
                + " action=" + r.action + " handle=" + r.handle + " via=" + r.via + " lua=" + r.lua;
    }

    private static int rank(String verdict) {
        switch (verdict) {
            case "LEAK-VOICE": return 0;
            case "LEAK-ZOMBIE": return 1;
            case "MOD-NOHANDLE": return 2;
            case "VANILLA": return 3;
            case "UNKNOWN-FORM": return 4;
            case "MOD": return 5;
            case "HUMAN-VOICE": return 6;
            default: return 7;
        }
    }

    private static void maybeSummary() {
        long now = clock.getAsLong();
        synchronized (ROWS) {
            if (!started) { started = true; lastSummary = now; return; }
            if (now - lastSummary < SUMMARY_GAP_NANOS || total == countAtSummary) return;
            lastSummary = now;
        }
        printReport(false);
    }

    /** Counted rows, worst first. `all` ignores the row cap. Also what /garou audio prints. */
    public static String printReport(boolean all) {
        List<Row> rows;
        long totalNow, skipped, drop;
        synchronized (ROWS) {
            rows = new ArrayList<>(ROWS.values());
            totalNow = total; skipped = ordinaryZombieSkipped; drop = dropped;
            countAtSummary = total;
        }
        rows.sort(Comparator.<Row>comparingInt(r -> rank(r.verdict)).thenComparingLong(r -> -r.count));
        int limit = all ? rows.size() : Math.min(rows.size(), SUMMARY_ROWS);
        StringBuilder sb = new StringBuilder();
        String head = TAG + " SUMMARY begin rows=" + rows.size() + " shown=" + limit + " sounds=" + totalNow
                + " ordinary_zombie_sounds_skipped=" + skipped + " rows_dropped=" + drop;
        System.out.println(head);
        sb.append(head);
        for (int i = 0; i < limit; i++) {
            String line = TAG + " ROW " + format(rows.get(i), true);
            System.out.println(line);
            sb.append('\n').append(line);
        }
        System.out.println(TAG + " SUMMARY end");
        return sb.toString();
    }

    public static String status() {
        synchronized (ROWS) {
            int leaks = 0;
            for (Row r : ROWS.values()) if (r.verdict.startsWith("LEAK")) leaks++;
            return "sound audit: rows=" + ROWS.size() + "; sounds=" + total + "; leak rows=" + leaks;
        }
    }

    static void resetForTest() {
        synchronized (ROWS) { ROWS.clear(); }
        FORMS.clear();
        ordinaryZombieSkipped = dropped = newLines = lastSummary = countAtSummary = total = 0;
        started = false; enabled = true; captureStacks = true; clock = System::nanoTime; subjectOverride = null;
    }
}
