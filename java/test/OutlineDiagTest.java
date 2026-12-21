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
    public static final class Inst { public Model model = new Model(); public Object tex = new Object(); public String parentBoneName = "Bip01_Head"; }
    public static final class Data { public Inst modelInstance; public Object xfrm; Data(Inst i) { modelInstance = i; } }
    public static final class M {
        final float[][] a = new float[4][4];   // a[column][row], like JOML's mCR fields
        public M() { for (int i = 0; i < 4; i++) a[i][i] = 1f; }
        public M set(M o) { for (int c = 0; c < 4; c++) a[c] = o.a[c].clone(); return this; }
        public M transpose() { for (int c = 0; c < 4; c++) for (int r = c + 1; r < 4; r++) { float t = a[c][r]; a[c][r] = a[r][c]; a[r][c] = t; } return this; }
        public M scaleLocal(float f) { for (int c = 0; c < 4; c++) for (int r = 0; r < 3; r++) a[c][r] *= f; return this; }
        public float m00() { return a[0][0]; }
        public float m13() { return a[1][3]; }
    }
    public static final class Slot { public Chr character = new Chr(); public float finalScale = 1.0f; }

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

            // The head is skipped inside an outline pass, nowhere else.
            call("resetForTest", new Class<?>[0]);
            set("registeredCount", (java.util.function.ToIntFunction<Object>) c -> 1);
            check(!OutlineDiag.skipHeadDraw(slot, new Data(head)), "no pass open: the head is drawn");
            set("skipHead", true);
            OutlineDiag.begin(slot);
            check(OutlineDiag.skipHeadDraw(slot, new Data(head)), "the head is skipped inside an outline pass");
            check(!OutlineDiag.skipHeadDraw(slot, new Data(human)), "other models are drawn");
            check(!OutlineDiag.skipHeadDraw(new Slot(), new Data(head)), "another character's draw is not touched");
            check(!OutlineDiag.skipHeadDraw(slot, null), "null render data is safe");
            check((int) call("headsSkipped", new Class<?>[0]) == 1, "one head skipped, counted");
            OutlineDiag.end();
            check(!OutlineDiag.skipHeadDraw(slot, new Data(head)), "after the pass the head is drawn again");
            set("skipHead", false);
            OutlineDiag.begin(slot);
            check(!OutlineDiag.skipHeadDraw(slot, new Data(head)), "the switch off draws the head");
            OutlineDiag.end();
            set("skipHead", true);
            // A pass beyond the logged ones still skips the head.
            for (int i = 0; i < 10; i++) { OutlineDiag.begin(slot); OutlineDiag.onDraw(slot, new Data(head)); OutlineDiag.end(); }
            OutlineDiag.begin(slot);
            check(OutlineDiag.skipHeadDraw(slot, new Data(head)), "the 11th pass still skips the head");
            OutlineDiag.end();

            // Outline pass: the head matrix is scaled by the slot's finalScale for that draw only.
            call("resetForTest", new Class<?>[0]);
            set("skipHead", false);
            set("registeredCount", (java.util.function.ToIntFunction<Object>) c -> 1);
            Slot big = new Slot(); big.finalScale = 1.65f;
            Data d = new Data(head);
            M x = new M(); d.xfrm = x;
            // Stored transposed: translation lives in m03, m13, m23.
            x.a[0][0] = 0.6f; x.a[1][1] = 0.6f; x.a[2][2] = 0.6f;
            x.a[0][3] = 1.0f; x.a[1][3] = 2.0f; x.a[2][3] = 3.0f;
            check(OutlineDiag.scaleHeadForOutline(big, d) == null, "no pass open: the head matrix is not touched");
            OutlineDiag.begin(big);
            Object fix = OutlineDiag.scaleHeadForOutline(big, d);
            check(fix != null, "inside an outline pass the head matrix is scaled");
            check(Math.abs(x.m00() - 0.99f) < 0.0001f, "size scaled by finalScale");
            check(Math.abs(x.m13() - 3.3f) < 0.0001f, "position scaled by finalScale");
            OutlineDiag.restoreHead(fix);
            check(Math.abs(x.m00() - 0.6f) < 0.0001f
                    && Math.abs(x.m13() - 2.0f) < 0.0001f, "matrix restored after the draw");
            check(OutlineDiag.scaleHeadForOutline(big, new Data(human)) == null, "other models are not scaled");
            check(OutlineDiag.scaleHeadForOutline(new Slot(), d) == null, "another character is not scaled");
            Slot plain = new Slot();
            OutlineDiag.end();
            OutlineDiag.begin(plain);
            check(OutlineDiag.scaleHeadForOutline(plain, d) == null, "finalScale 1 changes nothing");
            OutlineDiag.end();
            check(OutlineDiag.scaleHeadForOutline(null, null) == null, "null is safe");
            OutlineDiag.restoreHead(null);
            // Next update: a Glabro wearing the wolf head is a scaled form too (about 1.24). Same fix, its own factor.
            Slot glabro = new Slot(); glabro.finalScale = 1.24f;
            Data gd = new Data(head);
            M gx = new M(); gd.xfrm = gx;
            gx.a[0][0] = 0.8f; gx.a[1][1] = 0.8f; gx.a[2][2] = 0.8f;
            gx.a[0][3] = 1.0f; gx.a[1][3] = 2.0f; gx.a[2][3] = 3.0f;
            OutlineDiag.begin(glabro);
            Object gfix = OutlineDiag.scaleHeadForOutline(glabro, gd);
            check(gfix != null, "Glabro with the wolf head: the head matrix is scaled in the outline pass");
            check(Math.abs(gx.m00() - 0.8f * 1.24f) < 0.0001f && Math.abs(gx.m13() - 2.0f * 1.24f) < 0.0001f,
                    "Glabro head scaled by its own form scale 1.24");
            OutlineDiag.restoreHead(gfix);
            check(Math.abs(gx.m00() - 0.8f) < 0.0001f && Math.abs(gx.m13() - 2.0f) < 0.0001f, "Glabro head matrix restored");
            OutlineDiag.end();
            check((int) call("headsScaled", new Class<?>[0]) == 2, "two heads scaled (Crinos, Glabro), counted");
            set("skipHead", true);
            OutlineDiag.begin(big);
            check(OutlineDiag.scaleHeadForOutline(big, d) == null, "skip mode never scales");
            OutlineDiag.end();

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
