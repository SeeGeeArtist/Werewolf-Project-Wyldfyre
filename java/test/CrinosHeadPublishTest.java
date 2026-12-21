import wtagarou.visuals.CrinosHeadwear;

/** The finished head matrix is published to the shader property block, for the
 *  mod's own Crinos head only. Stub classes; proves the call, not the engine. */
public class CrinosHeadPublishTest {
    static int checks;
    static void check(boolean ok, String why) { checks++; if (!ok) throw new AssertionError(why); }
    public static class Mat { public float m30 = 1; }
    public static class Props {
        public String key; public Object value; public int calls;
        public void SetMatrix4(String k, Mat m) { key = k; value = m; calls++; }
    }
    public static class Inst { public String parentBoneName = "Bip01_Head"; }
    public static class Data { public Inst modelInstance; public Props properties = new Props(); public Mat xfrm = new Mat(); }

    public static void main(String[] args) {
        Inst head = new Inst(), other = new Inst(), hat = new Inst();
        other.parentBoneName = "Bip01_Spine";
        CrinosHeadwear.ownHeadTest = i -> i == head || i == other;
        Data d = new Data(); d.modelInstance = head;
        CrinosHeadwear.publishOwnHead(d);
        check(d.properties.calls == 1 && "transform".equals(d.properties.key) && d.properties.value == d.xfrm,
              "the finished xfrm is published as the transform property");
        Data o = new Data(); o.modelInstance = other;
        CrinosHeadwear.publishOwnHead(o);
        check(o.properties.calls == 0, "a part on another bone is not touched");
        Data h = new Data(); h.modelInstance = hat;
        CrinosHeadwear.publishOwnHead(h);
        check(h.properties.calls == 0, "a model that is not the mod's head is not touched");
        Data np = new Data(); np.modelInstance = head; np.properties = null;
        CrinosHeadwear.publishOwnHead(np);
        check(true, "no property block: no error");
        CrinosHeadwear.publishOwnHead(null);
        check(true, "null data: no error");
        Data bad = new Data(); bad.modelInstance = head; bad.xfrm = null;
        CrinosHeadwear.publishOwnHead(bad);
        check(bad.properties.calls == 0, "no matrix: nothing published");
        System.out.println("CrinosHeadPublishTest: " + checks + " checks OK");
    }
}
