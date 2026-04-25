package com.ywh.skip;

import android.content.ContentResolver;
import android.provider.Settings;

import de.robv.android.xposed.IXposedHookLoadPackage;
import de.robv.android.xposed.XC_MethodHook;
import de.robv.android.xposed.XposedBridge;
import de.robv.android.xposed.XposedHelpers;
import de.robv.android.xposed.callbacks.XC_LoadPackage.LoadPackageParam;

public class HookEntry implements IXposedHookLoadPackage {

    private static final String TAG = "xiam";
    private static final String TARGET = "com.VCB";

    @Override
    public void handleLoadPackage(LoadPackageParam lpp) {
        if (!TARGET.equals(lpp.packageName)) return;

        XposedBridge.log("[" + TAG + "] loaded into " + lpp.packageName);

        // hook android.provider.Settings$Global.getInt(ContentResolver, String)
        // 还有一个 3 参重载 (ContentResolver, String, int default),都挂上
        try {
            XposedHelpers.findAndHookMethod(
                Settings.Global.class,
                "getInt",
                ContentResolver.class, String.class,
                new LogHook(/*has default*/ false));

            XposedHelpers.findAndHookMethod(
                Settings.Global.class,
                "getInt",
                ContentResolver.class, String.class, int.class,
                new LogHook(/*has default*/ true));

            XposedBridge.log("[" + TAG + "] Settings$Global.getInt hooks installed");
        } catch (Throwable t) {
            XposedBridge.log("[" + TAG + "] hook install failed: " + t);
        }
    }

    private static final class LogHook extends XC_MethodHook {
        private final boolean hasDefault;
        LogHook(boolean hasDefault) { this.hasDefault = hasDefault; }

        @Override
        protected void afterHookedMethod(MethodHookParam param) {
            String key = (String) param.args[1];
            String def = hasDefault ? String.valueOf(param.args[2]) : "—";
            Object ret = param.getResult();
            Throwable thr = param.getThrowable();

            String caller = pickCaller();
            XposedBridge.log("[" + TAG + "] Settings.Global.getInt"
                + "  key=\"" + key + "\""
                + "  default=" + def
                + "  return=" + (thr != null ? ("THROW " + thr.getClass().getSimpleName()) : ret)
                + "  caller=" + caller);
        }

        // 跳过 Xposed/系统帧,找出业务调用点
        private String pickCaller() {
            StackTraceElement[] st = Thread.currentThread().getStackTrace();
            for (StackTraceElement e : st) {
                String cn = e.getClassName();
                if (cn.startsWith("java.lang.Thread")) continue;
                if (cn.startsWith("de.robv.android.xposed")) continue;
                if (cn.startsWith("com.ywh.skip")) continue;
                if (cn.startsWith("android.provider.Settings")) continue;
                return cn + "." + e.getMethodName() + "(" + e.getFileName() + ":" + e.getLineNumber() + ")";
            }
            return "?";
        }
    }
}
