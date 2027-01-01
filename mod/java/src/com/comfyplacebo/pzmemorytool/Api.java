package com.comfyplacebo.pzmemorytool;

import java.io.File;
import java.lang.management.ManagementFactory;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.util.List;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

import se.krka.kahlua.integration.annotations.LuaMethod;

/**
 * PZ Memory Tool - server memory check (ZombieBuddy Java part, client only).
 *
 * Gives the mod's Lua the facts Lua cannot get by itself: the memory limit the game really
 * started with, where that setting came from, the PC's installed memory, and a safe way to
 * change -Xmx in the game's launch file (ProjectZomboid64.json) for the next start.
 * It never changes anything unless the player presses the button that asks for it.
 */
public final class Api {
    private Api() {}

    static final String TAG = "[PZMemoryTool] ";
    static final Pattern XMX = Pattern.compile("-Xmx(\\d+)([kKmMgG]?)");
    static final Pattern XMS = Pattern.compile("-Xms(\\d+)([kKmMgG]?)");

    static void log(String s) { System.out.println(TAG + s); }

    static long toMb(String num, String unit) {
        long n = Long.parseLong(num);
        switch (unit.toLowerCase()) {
            case "g": return n * 1024L;
            case "k": return n / 1024L;
            case "":  return n / (1024L * 1024L);
            default:  return n; // m
        }
    }

    /** Last -Xmx among the JVM's real startup arguments (the last one wins), or -1. */
    static long argsXmxMb() {
        try {
            List<String> args = ManagementFactory.getRuntimeMXBean().getInputArguments();
            long found = -1;
            for (String a : args) {
                Matcher m = XMX.matcher(a);
                if (m.matches()) found = toMb(m.group(1), m.group(2));
            }
            return found;
        } catch (Throwable t) {
            log("could not read JVM arguments: " + t);
            return -1;
        }
    }

    /** The memory limit the game is running with right now, in MB. */
    @LuaMethod(name = "pzmtHeapMb", global = true)
    public static double heapMb() {
        long a = argsXmxMb();
        if (a > 0) return a;
        // Fallback: Java reports a little less than -Xmx, so round to the nearest 256 MB
        long mm = Runtime.getRuntime().maxMemory() / (1024L * 1024L);
        return Math.round(mm / 256.0) * 256L;
    }

    /** "args" when the value came from the real startup arguments, "estimate" otherwise. */
    @LuaMethod(name = "pzmtHeapSource", global = true)
    public static String heapSource() {
        return argsXmxMb() > 0 ? "args" : "estimate";
    }

    /** Installed memory in MB (0 if unknown). */
    @LuaMethod(name = "pzmtRamMb", global = true)
    public static double ramMb() {
        try {
            java.lang.management.OperatingSystemMXBean os = ManagementFactory.getOperatingSystemMXBean();
            if (os instanceof com.sun.management.OperatingSystemMXBean) {
                return ((com.sun.management.OperatingSystemMXBean) os).getTotalMemorySize() / (1024L * 1024L);
            }
        } catch (Throwable t) {
            log("could not read installed memory: " + t);
        }
        return 0;
    }

    static boolean isMac() { return System.getProperty("os.name", "").toLowerCase().contains("mac"); }
    static boolean isWindows() { return System.getProperty("os.name", "").toLowerCase().contains("win"); }

    /** Highest -Xmx in GB the PC may use, with the same rules as the PZ Memory Tool (0 = none). */
    @LuaMethod(name = "pzmtMaxSafeGb", global = true)
    public static double maxSafeGb() {
        long installedGb = Math.round(ramMb() / 1024.0);
        if (installedGb >= 16) {
            long reserve = isWindows() ? 7 : 6;      // tool: 6 on Windows 10, 7 on Windows 11 (we can't tell them apart reliably)
            return Math.max(5, installedGb - reserve);
        }
        if (installedGb >= 12) return 8 <= installedGb - 2 ? 8 : 6;
        if (installedGb >= 8)  return 6 <= installedGb - 2 ? 6 : 5;
        return 0;
    }

    /** The game's launch file, or null. */
    static File findJson() {
        if (isMac()) return null;
        String[] dirs = new String[3];
        dirs[0] = System.getProperty("user.dir");
        try {
            File jar = new File(Class.forName("zombie.GameWindow").getProtectionDomain().getCodeSource().getLocation().toURI());
            dirs[1] = jar.isFile() ? jar.getParent() : jar.getPath();
        } catch (Throwable ignored) {}
        if (dirs[0] != null) dirs[2] = new File(dirs[0]).getParent();
        for (String d : dirs) {
            if (d == null) continue;
            File f = new File(d, "ProjectZomboid64.json");
            if (f.isFile()) return f;
            f = new File(new File(d, "projectzomboid"), "ProjectZomboid64.json");
            if (f.isFile()) return f;
        }
        return null;
    }

    @LuaMethod(name = "pzmtJsonPath", global = true)
    public static String jsonPath() {
        File f = findJson();
        return f == null ? "" : f.getAbsolutePath();
    }

    /** -Xmx written in the launch file, in MB (-1 if missing or unreadable). */
    @LuaMethod(name = "pzmtJsonXmxMb", global = true)
    public static double jsonXmxMb() {
        File f = findJson();
        if (f == null) return -1;
        try {
            String text = new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8);
            Matcher m = XMX.matcher(text);
            long found = -1;
            while (m.find()) found = toMb(m.group(1), m.group(2));
            return found;
        } catch (Throwable t) {
            log("could not read " + f + ": " + t);
            return -1;
        }
    }

    /**
     * What sets the memory limit besides the launch file:
     * "" = the launch file (nothing overrides it), "java_options" = _JAVA_OPTIONS (e.g. the
     * Alternate Launch .bat), "steam" = most likely Steam's launch options, "unknown" = can't tell.
     */
    @LuaMethod(name = "pzmtOverride", global = true)
    public static String override() {
        String jo = System.getenv("_JAVA_OPTIONS");
        if (jo != null && XMX.matcher(jo).find()) return "java_options";
        long run = argsXmxMb();
        long json = (long) jsonXmxMb();
        if (run <= 0 || json <= 0) return "unknown";
        return run == json ? "" : "steam";
    }

    @LuaMethod(name = "pzmtOsName", global = true)
    public static String osName() { return System.getProperty("os.name", "?"); }

    /**
     * Sets -Xmx to gb in the launch file for the next start. Keeps every other setting
     * (ZombieBuddy's entry included), lowers -Xms if it would be above the new -Xmx, backs the
     * file up first (ProjectZomboid64.json.bak, the same backup the PZ Memory Tool uses, kept
     * if it already exists) and reads the file back to check. Returns "ok" or a short reason.
     */
    @LuaMethod(name = "pzmtSetXmxGb", global = true)
    public static String setXmxGb(double gbD) {
        int gb = (int) Math.round(gbD);
        File f = findJson();
        if (f == null) return isMac() ? "mac_unsupported" : "json_not_found";
        if (gb < 5 || gb > Math.max(5, maxSafeGb())) return "unsafe_value";
        try {
            Path p = f.toPath();
            String text = new String(Files.readAllBytes(p), StandardCharsets.UTF_8);
            Matcher m = XMX.matcher(text);
            if (!m.find()) return "xmx_not_found";
            String out = XMX.matcher(text).replaceAll("-Xmx" + gb + "g");
            Matcher s = XMS.matcher(out);
            if (s.find() && toMb(s.group(1), s.group(2)) >= gb * 1024L) {
                out = XMS.matcher(out).replaceAll("-Xms" + Math.max(1, gb - 1) + "g");
            }
            File bak = new File(f.getPath() + ".bak");
            if (!bak.exists()) Files.copy(p, bak.toPath());
            Path tmp = new File(f.getPath() + ".pzmt-tmp").toPath();
            Files.write(tmp, out.getBytes(StandardCharsets.UTF_8));
            try {
                Files.move(tmp, p, StandardCopyOption.REPLACE_EXISTING, StandardCopyOption.ATOMIC_MOVE);
            } catch (Throwable atomicFailed) {
                Files.move(tmp, p, StandardCopyOption.REPLACE_EXISTING);
            }
            long check = (long) jsonXmxMb();
            if (check != gb * 1024L) return "verify_failed";
            log("set -Xmx" + gb + "g in " + f);
            return "ok";
        } catch (java.nio.file.AccessDeniedException e) {
            log("no permission to write " + f + ": " + e);
            return "no_permission";
        } catch (Throwable t) {
            log("could not write " + f + ": " + t);
            return "write_failed";
        }
    }

    /** Loaded marker so Lua can tell ZombieBuddy ran this mod's Java part. */
    @LuaMethod(name = "pzmtJavaVersion", global = true)
    public static String javaVersion() { return "1"; }
}
