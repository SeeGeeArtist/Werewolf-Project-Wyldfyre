import wtagarou.visuals.*;
import java.io.*;
import java.lang.reflect.*;

/** The outline diagnostic is log-only: it must never throw, never leave a pass
 *  open, report whether mod sub-models were drawn, and stop after MAX_PASSES. */
public final class OutlineDiagTest {
    static int checks;
    static void check(boolean ok, String what) { if (!ok) throw new AssertionError(what); checks++; }

    public static final class Chr {}
    public static final class Model { public boolean isStatic = true; public String Name = "WTAGarou_CrinosHead"; public Object Effect = new Object(); }
    public static final class Inst { public Model model = new Model(); public Object tex = new Object(); }
    public static final class Data { public Inst modelInstance; Data(Inst i) { modelInstance = i; } }
    public static final class Slot { public Chr character = new Chr(); }

    static Object call(String name, Class<?>[] types, Object... args) throws Exception {
        Method m = Class.forName("wtagarou.visuals.OutlineDiag").getDeclaredMethod(name, types);
        m.setAccessible(true);
        return m.invoke(null, args);
    }
    static void set(String field, Object v) throws Exception {
        Field f = Class.forName("wtagarou.visuals.OutlineDiag").getDeclaredField(field);
        f.setAccessible(true); f.set(null, v);
    }
    static boolean active() throws Exception {
        Field f = Class.forName("wtagarou.visuals.OutlineDiag").getDeclaredField("active");
        f.setAccessible(true); return f.getBoolean(null);
    }

    public static void main(String[] args) throws Exception {
        PrintStream real = System.out;
        ByteArrayOutputStream cap = new ByteArrayOutputStream();
        System.setOut(new PrintStream(cap, true));
        try {
            call("resetForTest", new Class<?>[0]);
            Inst head = new Inst(), human = new Inst();
            set("oursTest", (java.util.function.Predicate<Object>) i -> i == head);
            set("registeredCount", (java.util.function.ToIntFunction<Object>) c -> 1);

            // Safe with garbage and with no pass open.
            OutlineDiag.onDraw(null, null);
            OutlineDiag.onDraw(new Object(), new Object());
            OutlineDiag.end();
            OutlineDiag.begin(null);
            check(!active(), "null slot opens nothing");

            // Pass where the head is drawn.
            Slot slot = new Slot();
            OutlineDiag.begin(slot);
            check(active(), "pass recorded for a character with mod sub-models");
            OutlineDiag.onDraw(slot, new Data(human));
            OutlineDiag.onDraw(slot, new Data(head));
            OutlineDiag.onDraw(new Slot(), new Data(head));   // other character: ignored
            OutlineDiag.end();
            check(!active() && (int) call("passes", new Class<?>[0]) == 1, "pass closed and counted");
            String out = cap.toString();
            check(out.contains("outline pass hook is live"), "hook line printed once");
            check(out.contains("drawn in this pass=1") && out.contains("all mod sub-models were drawn"), "head drawn: reported");
            check(out.contains("name=WTAGarou_CrinosHead static=true"), "model described");

            // Pass where the head is missing.
            cap.reset();
            OutlineDiag.begin(slot);
            OutlineDiag.onDraw(slot, new Data(human));
            OutlineDiag.end();
            out = cap.toString();
            check(out.contains("drawn in this pass=0") && out.contains("NOT drawn in the outline pass"), "head missing: reported");
            check(!out.contains("hook is live"), "hook line only once");

            // A character without mod sub-models is not recorded.
            set("registeredCount", (java.util.function.ToIntFunction<Object>) c -> 0);
            cap.reset();
            OutlineDiag.begin(slot);
            check(!active(), "plain characters are skipped");
            OutlineDiag.end();
            check(cap.toString().isEmpty(), "and print nothing");

            // Capped.
            set("registeredCount", (java.util.function.ToIntFunction<Object>) c -> 1);
            for (int i = 0; i < 20; i++) { OutlineDiag.begin(slot); OutlineDiag.onDraw(slot, new Data(head)); OutlineDiag.end(); }
            check((int) call("passes", new Class<?>[0]) == OutlineDiag.MAX_PASSES, "stops after MAX_PASSES");

            // An unreadable model never throws.
            call("resetForTest", new Class<?>[0]);
            OutlineDiag.begin(slot);
            Inst broken = new Inst(); broken.model = null;
            OutlineDiag.onDraw(slot, new Data(broken));
            OutlineDiag.end();
            check(!active(), "unreadable instance handled");
        } finally {
            System.setOut(real);
        }
        System.out.println("OutlineDiagTest: " + checks + " checks OK");
    }
}
