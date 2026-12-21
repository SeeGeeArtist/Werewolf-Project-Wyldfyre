package wtagarou.visuals;

import java.lang.reflect.Constructor;
import java.lang.reflect.Field;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ThreadLocalRandom;

/** 0.5.9: Client-side physics blood spatter burst on completed shifts.
 *
 *  Combines three native world-blood mechanisms without touching BodyDamage:
 *    1. Invisible-sprite IsoZombieGiblets physics droplets flung radially from
 *       waist/chest height so they arc under gravity and trail addBloodSplat
 *       drops across surrounding floor tiles (invis=true suppresses meat chunks).
 *    2. Immediate IsoChunk.addBloodSplat floor puddles under/around the shifter.
 *    3. IsoGameCharacter.splatBlood wall/fence decals (matching CrinosAttack). */
public final class ShiftBloodRuntime {
    private static final Set<String> WARNED = ConcurrentHashMap.newKeySet();

    private ShiftBloodRuntime() {}

    public static int spawn(Object character, int droplets, double minVel, double maxVel,
                            int floorBig, int floorSmall, int wallSplats, int wallDist, double wallAlpha) {
        if (character == null) return 0;
        int made = 0;
        try {
            Object vehicle = Reflect.call(character, "getVehicle");
            if (vehicle != null) return 0;
            Object square = Reflect.call(character, "getCurrentSquare");
            Object cell = Reflect.call(character, "getCell");
            if (square == null || cell == null) return 0;

            float x = ((Number) Reflect.call(character, "getX")).floatValue();
            float y = ((Number) Reflect.call(character, "getY")).floatValue();
            float z = ((Number) Reflect.call(character, "getZ")).floatValue();
            ThreadLocalRandom rng = ThreadLocalRandom.current();

            Object chunk = Reflect.call(square, "getChunk");
            if (chunk != null && (floorBig > 0 || floorSmall > 0)) {
                Class<?>[] splatSig = {float.class, float.class, float.class, int.class};
                int bigCount = Math.max(0, Math.min(24, floorBig));
                for (int i = 0; i < bigCount; i++) {
                    float jx = (rng.nextFloat() - 0.5f) * 0.65f;
                    float jy = (rng.nextFloat() - 0.5f) * 0.65f;
                    int kind = 8 + rng.nextInt(12); // medium-to-large floor puddles (8..19)
                    Reflect.call(chunk, "addBloodSplat", splatSig, x + jx, y + jy, z, kind);
                    made++;
                }
                int smallCount = Math.max(0, Math.min(32, floorSmall));
                for (int i = 0; i < smallCount; i++) {
                    float angle = (float) (rng.nextDouble() * Math.PI * 2.0);
                    float radius = 0.20f + rng.nextFloat() * 0.85f;
                    float sx = x + (float) Math.cos(angle) * radius;
                    float sy = y + (float) Math.sin(angle) * radius;
                    Reflect.call(chunk, "addBloodSplat", splatSig, sx, sy, z, rng.nextInt(8));
                    made++;
                }
            }

            int dropCount = Math.max(0, Math.min(36, droplets));
            if (dropCount > 0) {
                float lo = (float) Math.max(0.05, Math.min(6.0, Double.isFinite(minVel) ? minVel : 0.4));
                float hi = (float) Math.max(lo, Math.min(8.0, Double.isFinite(maxVel) ? maxVel : lo));
                made += spawnInvisibleDroplets(cell, x, y, z, dropCount, lo, hi, rng);
            }

            int walls = Math.max(0, Math.min(12, wallSplats));
            int dist = Math.max(1, Math.min(5, wallDist));
            float alpha = (float) Math.max(0.05, Math.min(1.0, Double.isFinite(wallAlpha) ? wallAlpha : 0.25));
            for (int i = 0; i < walls; i++) {
                Reflect.call(character, "splatBlood", new Class<?>[]{int.class, float.class}, dist, alpha);
                made++;
            }
        } catch (ReflectiveOperationException | RuntimeException e) {
            warn("spawn", e);
        }
        return made;
    }

    private static int spawnInvisibleDroplets(Object cell, float x, float y, float z,
                                              int count, float minVel, float maxVel,
                                              ThreadLocalRandom rng) {
        try {
            Class<?> gibletClass = Class.forName("zombie.iso.objects.IsoZombieGiblets");
            Class<?> typeClass = Class.forName("zombie.iso.objects.IsoZombieGiblets$GibletType");
            Class<?> cellClass = Class.forName("zombie.iso.IsoCell");
            Object typeA = typeClass.getField("A").get(null);
            Constructor<?> ctor = gibletClass.getConstructor(
                    typeClass, cellClass, float.class, float.class, float.class, float.class, float.class);
            Field invisField = Reflect.field(gibletClass, "invis");

            int spawned = 0;
            double baseAngle = rng.nextDouble() * Math.PI * 2.0;
            double stepAngle = (Math.PI * 2.0) / count;
            for (int i = 0; i < count; i++) {
                double angle = baseAngle + i * stepAngle + (rng.nextDouble() - 0.5) * stepAngle * 0.75;
                float speed = minVel + rng.nextFloat() * (maxVel - minVel);
                float vx = (float) Math.cos(angle) * speed;
                float vy = (float) Math.sin(angle) * speed;
                float dz = 0.35f + rng.nextFloat() * 0.42f;
                Object giblet = ctor.newInstance(typeA, cell, x, y, z + dz, vx, vy);
                invisField.setBoolean(giblet, true);
                Object def = Reflect.get(giblet, "def");
                if (def != null) Reflect.set(def, "alpha", 0f);
                Object sprite = Reflect.get(giblet, "sprite");
                Object sdef = sprite == null ? null : Reflect.get(sprite, "def");
                if (sdef != null) Reflect.set(sdef, "alpha", 0f);
                spawned++;
            }
            return spawned;
        } catch (ReflectiveOperationException | RuntimeException e) {
            warn("droplets", e);
            return 0;
        }
    }

    private static void warn(String stage, Exception e) {
        if (WARNED.add(stage)) {
            System.out.println("[WTAGarou Java][ShiftBlood] " + stage + ": " + e);
        }
    }
}
