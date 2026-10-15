package android.util;

/** JVM-only logging double for repository recovery tests; Android APIs remain strict stubs. */
public final class Log {
    private Log() {}
    public static int i(String tag, String message) { return 0; }
    public static int w(String tag, String message, Throwable error) { return 0; }
}
