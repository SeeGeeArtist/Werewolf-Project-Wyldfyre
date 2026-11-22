import wtagarou.visuals.*;
import zombie.core.skinnedmodel.ModelManager;
import zombie.core.skinnedmodel.model.*;
import zombie.core.textures.SmartTexture;
import zombie.core.textures.Texture;
import zombie.iso.IsoCell;
import zombie.iso.objects.IsoZombieGiblets;
import java.util.*;
import net.bytebuddy.agent.ByteBuddyAgent;

public class ShiftGoreTest {
    static int checks;
    static void check(boolean b, String why) {
        checks++;
        if (!b) throw new AssertionError(why);
    }

    public static class Chunk {
        public final List<int[]> splats = new ArrayList<>();
        public void addBloodSplat(float x, float y, float z, int kind) {
            splats.add(new int[]{Math.round(x * 100), Math.round(y * 100), Math.round(z * 100), kind});
        }
    }

    public static class Square {
        public final Chunk chunk = new Chunk();
        public Chunk getChunk() { return chunk; }
    }

    public static class BloodChar extends CrinosCosmeticsTest.Character {
        public Object vehicle;
        public Square square = new Square();
        public IsoCell cell = new IsoCell();
        public float x = 100.5f, y = 200.5f, z = 0f;
        public final List<float[]> wallSplats = new ArrayList<>();

        public Object getVehicle() { return vehicle; }
        public Square getCurrentSquare() { return square; }
        public IsoCell getCell() { return cell; }
        public float getX() { return x; }
        public float getY() { return y; }
        public float getZ() { return z; }
        public void splatBlood(int dist, float alpha) { wallSplats.add(new float[]{dist, alpha}); }
    }

    public static class RenderDatum {
        public ModelInstance modelInstance;
        public Object model;
        public Object tex;
    }

    public static void main(String[] args) throws Exception {
        var agent = ByteBuddyAgent.install();
        WolfCombatTest.installAll(agent, CrinosCosmeticsTest.Population.class,
                new Class<?>[]{CrinosHeadPatch.class, CrinosHairPatch.class, CrinosFootwearPatch.class},
                new String[]{"populateCharacterModelSlot", "addHeadHair", "addClothingItem"});
        WolfCombatTest.installAll(agent, CrinosCosmeticsTest.Creator.class,
                new Class<?>[]{CrinosTexturePatch.class}, new String[]{"init"});
        WolfCombatTest.install(agent, ModelInstance.class, WolfAttachmentResetPatch.class, "reset");

        WTAGarouJava.clearAll();
        for (ModelManager.TestModel m : ModelManager.instance.skinned.values()) m.ready = true;
        ModelManager.instance.skinnedReady = true;
        ModelManager.instance.crinosHead.ready = true;
        ModelManager.instance.crinosHead.mesh.ready = true;
        Texture.mask.ready = true;
        Texture.crinos.ready = true;
        Texture.brown.ready = true;
        Texture.shiftGoreReady = true;

        // 1. Step quantization & step-change-only texture refresh
        check(ShiftGoreRuntime.quantize(0.0) == 0 && ShiftGoreRuntime.quantize(-0.5) == 0
                && ShiftGoreRuntime.quantize(Double.NaN) == 0, "zero/negative/NaN quantize to 0");
        check(ShiftGoreRuntime.quantize(0.01) == 1 && ShiftGoreRuntime.quantize(0.50) == 6
                && ShiftGoreRuntime.quantize(0.95) == 12 && ShiftGoreRuntime.quantize(1.0) == 12,
                "positive progress quantizes across 1..12");

        BloodChar homid = new BloodChar();
        check(WTAGarouJava.setShiftGore(homid, 0.50) && WTAGarouJava.shiftGoreStep(homid) == 6
                && homid.textureRefreshes == 1, "entering step 6 triggers one humanoid texture refresh");
        check(!WTAGarouJava.setShiftGore(homid, 0.48) && homid.textureRefreshes == 1,
                "staying inside step 6 does not spam postUpdateModelTextures");
        check(WTAGarouJava.setShiftGore(homid, 0.55) && WTAGarouJava.shiftGoreStep(homid) == 7
                && homid.textureRefreshes == 2, "advancing to step 7 triggers one refresh");

        // 2. Pure Homid (no CrinosCosmetics profile): gore layers over skin, hides Dress, keeps Head & legs, under clothes
        CrinosCosmeticsTest.Slot homidSlot = new CrinosCosmeticsTest.Slot();
        homidSlot.model.character = homid;
        CrinosCosmeticsTest.Creator homidCreator = new CrinosCosmeticsTest.Creator();
        homidCreator.chrData.modelInstance = homidSlot.model;
        CrinosCosmeticsTest.Creator.ItemData jacket = new CrinosCosmeticsTest.Creator.ItemData();
        jacket.baseTexture = "jacket";
        homidCreator.itemData.add(jacket);
        Texture.shiftGoreReady = false;
        homidCreator.init(homid);
        homidCreator.init(homid, null, null); // nested init idempotency
        Texture.shiftGoreReady = true;
        for (Texture t : Texture.shiftGore.values()) t.ready = true;

        check(homidCreator.itemData.size() == 2 && homidCreator.itemData.get(0) == jacket,
                "Homid gore layer appended once after clothes (renders over skin, under jacket)");
        CrinosCosmeticsTest.Creator.ItemData homidGore =
                (CrinosCosmeticsTest.Creator.ItemData) homidCreator.itemData.get(1);
        check("media/textures/Body/WTAGarou_ShiftGore_07.png".equals(homidGore.baseTexture),
                "Homid gore uses 256x256 body gore step 07");
        check(homidGore.mask.head && homidGore.mask.chest && !homidGore.mask.dress
                && homidGore.mask.isPartVisible(CharacterMask.Part.LeftLeg),
                "Homid gore masks Dress off while keeping Head, torso and legs visible");
        check(homidGore.hole[0] == -1f && homidGore.hole[1] == -1f
                && homidGore.blood[0] == 0f && homidGore.dirt[1] == 0f
                && homidGore.basicPatches[0] == 0f,
                "Homid gore unmasks clothing holes and zeroes pooled patches/blood/dirt");
        check(!homidCreator.texturesNotReady.isEmpty(),
                "unready gore texture is queued in creator.texturesNotReady");

        // 3. Human-head Glabro: [shirt, gore, fur] -> reverse render order is skin -> fur -> gore -> shirt
        BloodChar glabro = new BloodChar();
        String body = "WTAGarou_CrinosBody_Brown", head = "WTAGarou_Wolf_Brown";
        check("crinos".equals(WTAGarouJava.setCrinosCosmeticsScaled(glabro, true, body, "", "", "", 0.62)),
                "Human-head Glabro profile active");
        WTAGarouJava.setShiftGore(glabro, 0.25); // step 3
        CrinosCosmeticsTest.Population pop = new CrinosCosmeticsTest.Population();
        CrinosCosmeticsTest.Slot glabroSlot = new CrinosCosmeticsTest.Slot();
        glabroSlot.model.character = glabro;
        pop.populateCharacterModelSlot(glabro, glabroSlot);
        CrinosCosmeticsTest.Creator glabroCreator = new CrinosCosmeticsTest.Creator();
        glabroCreator.chrData.modelInstance = glabroSlot.model;
        CrinosCosmeticsTest.Creator.ItemData shirt = new CrinosCosmeticsTest.Creator.ItemData();
        shirt.baseTexture = "shirt";
        glabroCreator.itemData.add(shirt);
        glabroCreator.init(glabro);
        glabroCreator.init(glabro, null, null);

        check(glabroCreator.itemData.size() == 3
                && glabroCreator.itemData.get(0) == shirt,
                "Human-head Glabro keeps 3 itemData layers (shirt, gore, fur) idempotently");
        CrinosCosmeticsTest.Creator.ItemData glabroGore =
                (CrinosCosmeticsTest.Creator.ItemData) glabroCreator.itemData.get(1);
        CrinosCosmeticsTest.Creator.ItemData glabroFur =
                (CrinosCosmeticsTest.Creator.ItemData) glabroCreator.itemData.get(2);
        check("media/textures/Body/WTAGarou_ShiftGore_03.png".equals(glabroGore.baseTexture)
                && ("media/textures/Body/" + body + ".png").equals(glabroFur.baseTexture),
                "fur sits at end (renders 1st over skin) and gore sits right before fur (renders 2nd over fur, under shirt)");

        // 4. Crinos full anatomy: body + static wolf head + skinned legs + skinned tail + untouched worn hat
        BloodChar crinos = new BloodChar();
        check("crinos".equals(WTAGarouJava.setCrinosCosmeticsScaled(crinos, true, body, head, body, head, 0.60)),
                "Crinos full parts profile active");
        WTAGarouJava.setShiftGore(crinos, 1.0); // step 12
        CrinosCosmeticsTest.Slot crinosSlot = new CrinosCosmeticsTest.Slot();
        crinosSlot.model.character = crinos;
        pop.populateCharacterModelSlot(crinos, crinosSlot);
        ModelInstance headInst = null, legsInst = null, tailInst = null;
        for (Object o : crinosSlot.sub) {
            ModelInstance m = (ModelInstance) o;
            if ("Bip01_Head".equals(m.parentBoneName)) headInst = m;
            else if ("media/models_x/skinned/clothes/wtagarou_crinoslegs.glb".equals(m.meshName)) legsInst = m;
            else if ("media/models_x/skinned/clothes/wtagarou_crinostail.glb".equals(m.meshName)) tailInst = m;
        }
        check(headInst != null && legsInst != null && tailInst != null, "Crinos head, legs, tail mounted");
        legsInst.tex = Texture.crinos;
        tailInst.tex = Texture.brown;

        RenderDatum headRD = new RenderDatum(); headRD.modelInstance = headInst; headRD.tex = headInst.tex;
        RenderDatum legsRD = new RenderDatum(); legsRD.modelInstance = legsInst; legsRD.tex = legsInst.tex;
        RenderDatum tailRD = new RenderDatum(); tailRD.modelInstance = tailInst; tailRD.tex = tailInst.tex;
        ModelInstance wornHat = pop.addClothingItem(crinos, crinosSlot,
                new CrinosCosmeticsTest.ItemVisual("Base:Hat"), null);
        Texture hatTex = new Texture("hat");
        RenderDatum hatRD = new RenderDatum(); hatRD.modelInstance = wornHat; hatRD.tex = hatTex;

        ShiftGoreRuntime.applyMeshTexture(headRD);
        ShiftGoreRuntime.applyMeshTexture(legsRD);
        ShiftGoreRuntime.applyMeshTexture(tailRD);
        ShiftGoreRuntime.applyMeshTexture(hatRD);

        check(headRD.tex instanceof SmartTexture && tailRD.tex instanceof SmartTexture
                && legsRD.tex instanceof SmartTexture, "all 3 Crinos beast sub-parts receive SmartTexture gore");
        check(headRD.tex == tailRD.tex, "head and tail sharing base coat + step reuse the cached SmartTexture");
        SmartTexture wolfSmart = (SmartTexture) headRD.tex;
        SmartTexture legsSmart = (SmartTexture) legsRD.tex;
        check(wolfSmart.layers.size() == 2
                && wolfSmart.layers.get(0).tex() == Texture.brown
                && "media/textures/Body/WTAGarou_ShiftGoreWolf_12.png".equals(wolfSmart.layers.get(1).tex().path)
                && wolfSmart.layers.get(1).srcRGB() == 770 && wolfSmart.layers.get(1).dstRGB() == 771
                && wolfSmart.layers.get(1).srcA() == 0 && wolfSmart.layers.get(1).dstA() == 1,
                "wolf-atlas parts blend WTAGarou_ShiftGoreWolf_12 while preserving base alpha (0, 1)");
        check("media/textures/Body/WTAGarou_ShiftGore_12.png".equals(legsSmart.layers.get(1).tex().path),
                "digitigrade legs blend 256x256 body-atlas WTAGarou_ShiftGore_12");
        check(hatRD.tex == hatTex, "worn clothing sub-models are never coated by shift gore");

        // Clearing gore restores untouched base mesh textures
        WTAGarouJava.setShiftGore(crinos, 0.0);
        check(WTAGarouJava.shiftGoreStep(crinos) == 0, "clearing sets step back to 0");
        RenderDatum headClean = new RenderDatum(); headClean.modelInstance = headInst; headClean.tex = headInst.tex;
        ShiftGoreRuntime.applyMeshTexture(headClean);
        check(headClean.tex == headInst.tex, "step 0 leaves beast sub-part texture untouched");

        // 5. Physics blood spatters: heavier vs lighter presets, invisible giblets, vehicle suppression
        IsoZombieGiblets.SPAWNED.clear();
        BloodChar shifter = new BloodChar();
        int heavyCount = WTAGarouJava.spawnShiftBlood(shifter, 10, 0.7, 2.2, 3, 6, 3, 2, 0.35);
        check(heavyCount == 10 + 3 + 6 + 3, "heavy preset spawns droplets + big/small floor + wall splats");
        check(IsoZombieGiblets.SPAWNED.size() == 10, "10 physics droplets spawned");
        for (IsoZombieGiblets g : IsoZombieGiblets.SPAWNED) {
            check(g.isInvisible() && g.def.alpha == 0f && g.sprite.def.alpha == 0f,
                    "shift blood droplets suppress meat/eyeball sprites (invis=true, alpha=0)");
            double spd = Math.hypot(g.vx, g.vy);
            check(spd >= 0.69 && spd <= 2.21 && g.z >= 0.34f && g.z <= 0.78f,
                    "droplet velocity and waist/chest height stay within configured bounds: spd=" + spd);
        }
        check(shifter.square.chunk.splats.size() == 9 && shifter.wallSplats.size() == 3,
                "chunk floor puddles and wall splats recorded");

        IsoZombieGiblets.SPAWNED.clear();
        shifter.vehicle = new Object();
        check(WTAGarouJava.spawnShiftBlood(shifter, 10, 0.7, 2.2, 3, 6, 3, 2, 0.35) == 0
                && IsoZombieGiblets.SPAWNED.isEmpty(),
                "seated in a vehicle suppresses world floor giblets");

        WTAGarouJava.clearAll();
        System.out.println("ShiftGoreTest: " + checks + " checks: OK");
    }
}
