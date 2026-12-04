import java.lang.reflect.Method;

/** Next update: halo/name lift for Glabro and Crinos. Pure checks with a fake Vector2. */
public final class HaloLiftTest {
    public static final class FakeVec { public float x, y; }
    static int checks;
    static void check(boolean ok, String msg) { checks++; if (!ok) throw new AssertionError(msg); }

    public static final class FakeBar {
        double y = 300;
        public Double getY() { return y; }
        public void setY(double v) { y = v; }
    }

    public static void main(String[] args) throws Exception {
        Class<?> rt = Class.forName("wtagarou.visuals.HaloLiftRuntime");
        Method set = rt.getMethod("set", Object.class, double.class);
        Method enter = rt.getMethod("enter", Object.class);
        Method exit = rt.getMethod("exit");
        Method adjust = rt.getMethod("adjust", float.class, Object.class);
        Object crinos = new Object(), homid = new Object();
        check((Boolean) set.invoke(null, crinos, 84.0), "lift accepted");
        check(!(Boolean) set.invoke(null, crinos, -5.0), "negative lift refused");
        check(!(Boolean) set.invoke(null, crinos, Double.NaN), "NaN refused");

        FakeVec v = new FakeVec(); v.y = 500f;
        enter.invoke(null, crinos); adjust.invoke(null, 1f, v); exit.invoke(null);
        check(Math.abs(v.y - 416f) < 0.01f, "Crinos text raised 84 px at zoom 1 (" + v.y + ")");
        v.y = 500f;
        enter.invoke(null, crinos); adjust.invoke(null, 2f, v); exit.invoke(null);
        check(Math.abs(v.y - 458f) < 0.01f, "zoomed out 2x: half the lift (" + v.y + ")");
        v.y = 500f;
        enter.invoke(null, homid); adjust.invoke(null, 1f, v); exit.invoke(null);
        check(v.y == 500f, "no lift for an unlisted character");
        v.y = 500f;
        adjust.invoke(null, 1f, v);
        check(v.y == 500f, "outside renderlast (no current character): untouched");
        set.invoke(null, crinos, 0.0);
        v.y = 500f;
        enter.invoke(null, crinos); adjust.invoke(null, 1f, v); exit.invoke(null);
        check(v.y == 500f, "lift 0 clears");

        // The action progress bar: same lift, same zoom rule.
        Method bar = rt.getDeclaredMethod("adjustBar", Object.class, Object.class, float.class);
        bar.setAccessible(true);
        Object big = new Object();
        set.invoke(null, big, 76.0);
        FakeBar b = new FakeBar();
        bar.invoke(null, b, big, 1f);
        check(Math.abs(b.y - 224.0) < 0.01, "bar raised 76 px at zoom 1 (" + b.y + ")");
        b.y = 300; bar.invoke(null, b, big, 2f);
        check(Math.abs(b.y - 262.0) < 0.01, "bar lift halves at zoom 2 (" + b.y + ")");
        b.y = 300; bar.invoke(null, b, new Object(), 1f);
        check(b.y == 300, "bar untouched for a player with no lift");
        Class<?> barPatch = Class.forName("wtagarou.visuals.HaloLiftBarPatch");
        check(barPatch.getAnnotations().length > 0, "bar patch is annotated");

        Class<?> coords = Class.forName("wtagarou.visuals.HaloLiftCoordsPatch");
        Class<?> render = Class.forName("wtagarou.visuals.HaloLiftRenderPatch");
        check(coords.getAnnotations().length > 0 && render.getAnnotations().length > 0, "patch classes are annotated");
        System.out.println("HaloLiftTest passed " + checks + " checks");
    }
}
