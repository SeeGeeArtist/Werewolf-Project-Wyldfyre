package zombie.iso.objects;

import java.util.ArrayList;
import java.util.List;
import zombie.iso.IsoCell;

/** TEST ONLY: captures spawned physics blood droplets for ShiftGoreTest. Never bundled. */
public class IsoZombieGiblets {
    public enum GibletType { A, B, Eye }
    public static final List<IsoZombieGiblets> SPAWNED = new ArrayList<>();

    public static class Def { public float alpha = 0.2f; }
    public static class Sprite { public final Def def = new Def(); }

    public final GibletType type;
    public final IsoCell cell;
    public final float x, y, z, vx, vy;
    public final Def def = new Def();
    public final Sprite sprite = new Sprite();
    boolean invis = false;

    public IsoZombieGiblets(GibletType type, IsoCell cell, float x, float y, float z, float vx, float vy) {
        this.type = type;
        this.cell = cell;
        this.x = x;
        this.y = y;
        this.z = z;
        this.vx = vx;
        this.vy = vy;
        this.sprite.def.alpha = 0.4f;
        SPAWNED.add(this);
    }

    public boolean isInvisible() { return invis; }
}
