package com.comfyplacebo.pzmemorytool;

/** Runs when ZombieBuddy loads this mod's Java part: logs what it sees (console.txt). */
public class Main {
    public static void main(String[] args) {
        Api.log("Java part loaded. os=" + Api.osName() + " heap=" + (long) Api.heapMb() + " MB (" + Api.heapSource()
                + ") launchFile=" + (long) Api.jsonXmxMb() + " MB override=" + Api.override()
                + " installed=" + (long) Api.ramMb() + " MB maxSafe=" + (long) Api.maxSafeGb() + " GB json=" + Api.jsonPath());
    }
}
