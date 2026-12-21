package wtagarou.visuals;

import java.lang.ref.WeakReference;
import java.util.*;
import java.util.concurrent.ConcurrentHashMap;

/** 0.5.9: Animated dark-red blotchy noise-erosion metamorphosis coating.
 *
 *  Covers all character body & beast surfaces consistently across Homid,
 *  Glabro (human-head & wolf-head), Crinos (body, wolf head, digitigrade legs,
 *  tail), Hispo, and Lupus:
 *    - Humanoid bodies composite via ModelInstanceTextureCreator.init as a 3rd
 *      body layer (above vanilla skin and Glabro/Crinos fur, below bandages and
 *      worn clothing, unmasking clothing holes while hiding the Dress tube).
 *    - Standalone 3D beast meshes (quadruped wolf body, static wolf head,
 *      skinned digitigrade legs, skinned tail) composite via cached per-(baseTex,
 *      step) SmartTexture overlays on per-frame ModelInstanceRenderData.tex,
 *      preserving baseTex alpha via glBlendFuncSeparate(SRC_ALPHA, 1-SRC_ALPHA, 0, 1). */
public final class ShiftGoreRuntime {
    public static final int STEPS = 12;
    public static final String BODY_PREFIX = "media/textures/Body/WTAGarou_ShiftGore_";
    public static final String WOLF_PREFIX = "media/textures/Body/WTAGarou_ShiftGoreWolf_";

    private static final Map<Object, Integer> STEPS_BY_CHAR =
            Collections.synchronizedMap(new WeakHashMap<>());
    private static final Map<CacheKey, Object> MESH_CACHE =
            Collections.synchronizedMap(new LinkedHashMap<>(64, 0.75f, true) {
                @Override
                protected boolean removeEldestEntry(Map.Entry<CacheKey, Object> eldest) {
                    return size() > 256;
                }
            });
    private static final Set<String> WARNED = ConcurrentHashMap.newKeySet();

    private static final class CacheKey {
        final WeakReference<Object> baseRef;
        final int baseHash;
        final int step;
        final boolean wolfAtlas;

        CacheKey(Object base, int step, boolean wolfAtlas) {
            this.baseRef = new WeakReference<>(base);
            this.baseHash = System.identityHashCode(base);
            this.step = step;
            this.wolfAtlas = wolfAtlas;
        }

        @Override
        public int hashCode() {
            return (baseHash * 31 + step) * 31 + (wolfAtlas ? 1 : 0);
        }

        @Override
        public boolean equals(Object obj) {
            if (this == obj) return true;
            if (!(obj instanceof CacheKey other)) return false;
            if (step != other.step || wolfAtlas != other.wolfAtlas || baseHash != other.baseHash) {
                return false;
            }
            Object a = baseRef.get();
            Object b = other.baseRef.get();
            return a != null && a == b;
        }
    }

    private ShiftGoreRuntime() {}

    public static int quantize(double amount) {
        if (!Double.isFinite(amount) || amount <= 0.0) return 0;
        if (amount >= 0.999) return STEPS;
        return Math.max(1, Math.min(STEPS, (int) Math.ceil(amount * STEPS)));
    }

    public static int stepFor(Object chr) {
        if (chr == null || STEPS_BY_CHAR.isEmpty()) return 0;
        Integer s = STEPS_BY_CHAR.get(chr);
        return s == null ? 0 : s;
    }

    public static String pathFor(int step, boolean wolfAtlas) {
        int clamped = Math.max(1, Math.min(STEPS, step));
        return String.format(Locale.ROOT, "%s%02d.png", wolfAtlas ? WOLF_PREFIX : BODY_PREFIX, clamped);
    }

    /** Sets shift gore coating progress in [0..1]; triggers humanoid texture
     *  re-bake only when the quantized step (0..12) actually changes. */
    public static boolean set(Object chr, double amount) {
        if (chr == null) return false;
        int next = quantize(amount);
        int prev;
        synchronized (STEPS_BY_CHAR) {
            Integer old = STEPS_BY_CHAR.get(chr);
            prev = old == null ? 0 : old;
            if (prev == next) return false;
            if (next <= 0) STEPS_BY_CHAR.remove(chr);
            else STEPS_BY_CHAR.put(chr, next);
        }
        if (!WolfRuntime.active(chr)) {
            try { Reflect.call(chr, "postUpdateModelTextures"); }
            catch (ReflectiveOperationException | RuntimeException e) { warn("refresh", e); }
        }
        return true;
    }

    public static void clear(Object chr) {
        set(chr, 0.0);
    }

    public static void clearAll() {
        Object[] chars;
        synchronized (STEPS_BY_CHAR) {
            chars = STEPS_BY_CHAR.keySet().toArray();
            STEPS_BY_CHAR.clear();
        }
        MESH_CACHE.clear();
        for (Object chr : chars) {
            if (chr != null && !WolfRuntime.active(chr)) {
                try { Reflect.call(chr, "postUpdateModelTextures"); }
                catch (ReflectiveOperationException | RuntimeException ignored) {}
            }
        }
    }

    /** Warm all 12 body and 12 wolf gore step PNGs asynchronously. */
    public static String preload() {
        try {
            boolean allReady = true;
            for (int s = 1; s <= STEPS; s++) {
                Object b = textureWithFlags(pathFor(s, false));
                Object w = textureWithFlags(pathFor(s, true));
                if (b == null || !Boolean.TRUE.equals(Reflect.call(b, "isReady"))) allReady = false;
                if (w == null || !Boolean.TRUE.equals(Reflect.call(w, "isReady"))) allReady = false;
            }
            return allReady ? "ready" : "pending";
        } catch (ReflectiveOperationException | RuntimeException e) {
            warn("preload", e);
            return "pending";
        }
    }

    /** Humanoid body compositor hook (ModelInstanceTextureCreator.init OnExit).
     *  Runs after CrinosCosmetics.texture(creator); idempotent across nested init calls. */
    public static void texture(Object creator) {
        if (STEPS_BY_CHAR.isEmpty() || creator == null) return;
        try {
            Object chrData = Reflect.get(creator, "chrData");
            if (chrData == null) return;
            Object body = Reflect.get(chrData, "modelInstance");
            if (body == null) return;
            Object chr = Reflect.get(body, "character");
            if (chr == null) chr = CrinosCosmetics.bodyCharacter(body);
            int step = stepFor(chr);
            if (step <= 0 || WolfRuntime.active(chr)) return;

            String path = pathFor(step, false);
            Object chrMask = Reflect.get(chrData, "mask");
            String folder = (String) Reflect.get(chrData, "maskFolder");
            Class<?> partClass = Class.forName("zombie.core.skinnedmodel.model.CharacterMask$Part");
            Object dress = partClass.getField("Dress").get(null);

            @SuppressWarnings("unchecked")
            List<Object> items = (List<Object>) Reflect.get(creator, "itemData");
            Object goreMask;
            synchronized (items) {
                Object gore = null;
                int furIndex = -1;
                for (int i = items.size() - 1; i >= 0; i--) {
                    Object entry = items.get(i);
                    if (Reflect.get(entry, "modelInstance") == null) {
                        String tex = String.valueOf(Reflect.get(entry, "baseTexture"));
                        if (gore == null && tex.startsWith(BODY_PREFIX)) {
                            gore = entry;
                        } else if (furIndex < 0 && tex.startsWith("media/textures/Body/WTAGarou_CrinosBody_")) {
                            furIndex = i;
                        }
                    }
                }
                if (gore == null) {
                    Class<?> itemType = Class.forName(
                            creator.getClass().getName() + "$ItemData",
                            true, creator.getClass().getClassLoader());
                    Object pool = Reflect.field(itemType, "pool").get(null);
                    gore = Reflect.call(pool, "alloc");
                    // render() iterates itemData in reverse (size-1 down to 0):
                    // placing gore immediately before fur (or at size() when no fur
                    // itemData exists) renders skin -> fur -> gore -> bandages/clothes.
                    if (furIndex >= 0) items.add(furIndex, gore);
                    else items.add(gore);
                }
                Reflect.set(gore, "modelInstance", null);
                Reflect.set(gore, "category", 0);
                goreMask = Reflect.get(gore, "mask");
                Reflect.call(goreMask, "copyFrom", chrMask.getClass(), chrMask);
                // Always hide the invisible skirt/dress geometry tube, including in Homid.
                Reflect.call(goreMask, "setPartVisible", new Class<?>[]{partClass, boolean.class}, dress, false);
                Reflect.set(gore, "maskFolder", folder);
                Reflect.set(gore, "baseTexture", path);
                Object white = Class.forName("zombie.core.ImmutableColor").getField("white").get(null);
                Reflect.set(gore, "tint", white);
                Reflect.set(gore, "hue", 0f);
                Reflect.set(gore, "decalTexture", null);
                zeroFloats(gore, "basicPatches");
                zeroFloats(gore, "denimPatches");
                zeroFloats(gore, "leatherPatches");
                zeroFloats(gore, "blood");
                zeroFloats(gore, "dirt");
                float[] goreHole = zeroFloats(gore, "hole");
                boolean[] holes = (boolean[]) Reflect.get(creator, "holeMask");
                if (holes != null && goreHole != null) {
                    int n = Math.min(holes.length, goreHole.length);
                    for (int i = 0; i < n; i++) goreHole[i] = holes[i] ? -1f : 0f;
                }
            }

            @SuppressWarnings("unchecked")
            List<Object> pending = (List<Object>) Reflect.get(creator, "texturesNotReady");
            Object tex = textureWithFlags(path);
            if (tex != null && !Boolean.TRUE.equals(Reflect.call(tex, "isReady")) && !pending.contains(tex)) {
                pending.add(tex);
            }
            for (Object value : (Object[]) partClass.getMethod("leaves").invoke(null)) {
                if (Boolean.TRUE.equals(Reflect.call(goreMask, "isPartVisible", partClass, value))) {
                    Object mtex = textureWithFlags(folder + "/" + value + ".png");
                    if (mtex != null && !Boolean.TRUE.equals(Reflect.call(mtex, "isReady")) && !pending.contains(mtex)) {
                        pending.add(mtex);
                    }
                }
            }
        } catch (ReflectiveOperationException | RuntimeException e) {
            warn("body gore", e);
        }
    }

    /** Standalone 3D beast mesh hook (DrawCharPatch.enter after WolfRuntime.applyTexture).
     *  Overlays gore onto active quadruped wolves and Crinos/Glabro head, legs, and tail. */
    public static void applyMeshTexture(Object renderData) {
        if (STEPS_BY_CHAR.isEmpty() || renderData == null) return;
        try {
            Object instance = Reflect.get(renderData, "modelInstance");
            if (instance == null) return;
            CrinosCosmetics.SubPart sub = CrinosCosmetics.subPart(instance);
            Object chr;
            boolean wolfAtlas;
            if (sub != null) {
                chr = sub.character().get();
                wolfAtlas = sub.wolfAtlas();
            } else {
                chr = WolfRuntime.wolfCharacterForInstance(instance);
                wolfAtlas = true;
            }
            int step = stepFor(chr);
            if (step <= 0) return;

            Object baseTex = Reflect.get(renderData, "tex");
            if (baseTex == null) {
                Object model = Reflect.get(renderData, "model");
                if (model != null) baseTex = Reflect.get(model, "tex");
            }
            if (baseTex == null || "zombie.core.textures.SmartTexture".equals(baseTex.getClass().getName())) {
                return;
            }
            Object composite = overlayTexture(baseTex, step, wolfAtlas);
            if (composite != null) {
                Reflect.set(renderData, "tex", composite);
            }
        } catch (ReflectiveOperationException | RuntimeException e) {
            warn("mesh gore", e);
        }
    }

    static Object overlayTexture(Object baseTex, int step, boolean wolfAtlas) throws ReflectiveOperationException {
        if (!Boolean.TRUE.equals(Reflect.call(baseTex, "isReady"))) return null;
        Object goreTex = textureWithFlags(pathFor(step, wolfAtlas));
        if (goreTex == null || !Boolean.TRUE.equals(Reflect.call(goreTex, "isReady"))) return null;

        CacheKey key = new CacheKey(baseTex, step, wolfAtlas);
        Object cached = MESH_CACHE.get(key);
        if (cached != null) return cached;

        Class<?> smartClass = Class.forName("zombie.core.textures.SmartTexture");
        Class<?> texClass = Class.forName("zombie.core.textures.Texture");
        Object smart = smartClass.getDeclaredConstructor().newInstance();
        Reflect.call(smart, "add", texClass, baseTex);
        Object blit = Reflect.field(smartClass, "blit").get(null);
        Class<?> shaderClass = Class.forName("zombie.core.opengl.SmartShader");
        // GL_SRC_ALPHA=770, GL_ONE_MINUS_SRC_ALPHA=771, GL_ZERO=0, GL_ONE=1:
        // blends gore RGB over base RGB while preserving baseTex's alpha channel intact.
        Reflect.call(smart, "addSeparate",
                new Class<?>[]{texClass, shaderClass, int.class, int.class, int.class, int.class},
                goreTex, blit, 770, 771, 0, 1);
        MESH_CACHE.put(key, smart);
        return smart;
    }

    private static Object textureWithFlags(String path) throws ReflectiveOperationException {
        Object manager = Class.forName("zombie.core.skinnedmodel.ModelManager").getField("instance").get(null);
        int flags = ((Number) Reflect.call(manager, "getTextureFlags")).intValue();
        return Class.forName("zombie.core.textures.Texture")
                .getMethod("getSharedTexture", String.class, int.class).invoke(null, path, flags);
    }

    private static float[] zeroFloats(Object target, String field) throws ReflectiveOperationException {
        Object raw = Reflect.get(target, field);
        if (raw instanceof float[] arr) {
            Arrays.fill(arr, 0f);
            return arr;
        }
        return null;
    }

    private static void warn(String stage, Exception e) {
        if (WARNED.add(stage)) {
            System.out.println("[WTAGarou Java][ShiftGore] " + stage + ": " + e);
        }
    }
}
