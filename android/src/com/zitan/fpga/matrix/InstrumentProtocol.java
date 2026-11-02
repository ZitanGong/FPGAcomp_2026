package com.zitan.fpga.matrix;

import java.util.Arrays;

/** Wire protocol shared with natural35_ble_link.v. No Android dependency. */
public final class InstrumentProtocol {
    public static final double SAMPLE_RATE = 52500000.0 / 1024;
    public static final long MASK35 = (1L << 35) - 1;
    public interface Receiver { void frame(int command, byte[] payload); }
    public static int crc(byte[] bytes, int from, int until) {
        int c = 0;
        for (int i = from; i < until; i++) {
            c ^= bytes[i] & 255;
            for (int j = 0; j < 8; j++) c = ((c & 128) != 0 ? (c << 1) ^ 7 : c << 1) & 255;
        }
        return c;
    }
    public static byte[] packet(int command, int... payload) {
        if (payload.length > 64) throw new IllegalArgumentException("payload too long");
        byte[] p = new byte[payload.length + 4];
        p[0] = (byte) 0xa5; p[1] = (byte) command; p[2] = (byte) payload.length;
        for (int i = 0; i < payload.length; i++) p[i + 3] = (byte) payload[i];
        p[p.length - 1] = (byte) crc(p, 1, p.length - 1);
        return p;
    }
    public static int[] word(int v) { return new int[]{v & 255, (v >>> 8) & 255}; }
    public static int u(byte[] d, int i) { return d[i] & 255; }
    public static int word(byte[] d, int i) { return u(d, i) | (u(d, i + 1) << 8); }
    public static int samples(int milliseconds) { return Math.max(0, Math.min(65535, (int) Math.round(milliseconds * SAMPLE_RATE / 1000))); }
    public static int bend(int cents) { return (int) Math.round((Math.pow(2, Math.max(-200, Math.min(200, cents)) / 1200.0) - 1) * 32768); }
    public static int[] mask(long v) {
        if (v < 0 || v > MASK35) throw new IllegalArgumentException("35-bit mask required");
        int[] a = new int[5]; for (int i = 0; i < 5; i++) a[i] = (int) ((v >>> (8 * i)) & 255); return a;
    }
    public static String note(int n) { return new String[]{"C", "D", "E", "F", "G", "A", "B"}[n % 7] + (2 + n / 7); }
    public static final class Parser {
        private final byte[] buffer = new byte[75]; private int size;
        private final Receiver receiver;
        public int badCrc;
        public Parser(Receiver r) { receiver = r; }
        public void reset() { size = 0; badCrc = 0; }
        private void drop(int count) { System.arraycopy(buffer, count, buffer, 0, size - count); size -= count; }
        public void feed(byte[] input) {
            for (byte b : input) {
                buffer[size++] = b;
                while (size > 0) {
                    if (u(buffer, 0) != 165) { drop(1); continue; }
                    if (size < 3) break;
                    int len = u(buffer, 2);
                    if (len > 64 && !(u(buffer,1)==0x8f && len<=71)) { drop(1); continue; }
                    if (size < len + 4) break;
                    if (crc(buffer, 1, len + 3) != u(buffer, len + 3)) { badCrc++; drop(1); continue; }
                    int command = u(buffer, 1); byte[] data = Arrays.copyOfRange(buffer, 3, len + 3);
                    drop(len + 4); receiver.frame(command, data);
                }
            }
        }
    }
    public static final class State {
        public int version, layout = 1, timbre = 3, volume = 3, voices, waiting, flags;
        public boolean matrix, physicalSemitones, expression, expressionActive, envelope, playing, paused;
        public long keys, matrixAt, statusAt, delayAt, reverbAt, extraAt, spectrumAt;
        public int attack, decay, sustain, release, bend, song, elapsed;
        public int delayMode, delaySamples, feedback, delayWet, actualDelayWet, delayFlags;
        public int reverbEnabled, reverbWet, actualReverbWet, reverbFlags, roomDecay, damping;
        public int actualRoomDecay, actualDamping;
        public byte[] spectrum = new byte[21];
        public boolean accept(int cmd, byte[] d, long now) {
            if (cmd == 0x86) {
                boolean valid = (d.length == 11 && u(d,0) == 3 || d.length == 22 && (u(d,0) == 4 || u(d,0) == 5))
                    && u(d,1) >= 1 && u(d,1) <= 3 && u(d,3) < 4 && u(d,4) <= 35 && (u(d,10) & 248) == 0;
                if (!valid) { matrix = false; matrixAt = 0; keys = 0; return false; }
                matrix = true; matrixAt = now; version = u(d,0); layout = u(d,1); flags = u(d,2);
                physicalSemitones = (flags & 4) != 0; expressionActive = (flags & 2) != 0;
                if (statusAt == 0) expression = expressionActive;
                timbre = u(d,3); voices = u(d,4); waiting = u(d,5); keys = 0;
                for (int i = 0; i < 5; i++) keys |= (long) u(d,6 + i) << (8 * i);
                if (d.length == 22) { envelope = u(d,11) != 0; bend = (short) word(d,12); attack = word(d,14); decay = word(d,16); sustain = word(d,18); release = word(d,20); }
                return true;
            }
            if (cmd == 0x81 && d.length == 8 && u(d,0) < 4 && u(d,1) <= 7) {
                statusAt = now; volume = u(d,1); song = u(d,4); playing = (u(d,5) & 1) != 0; paused = (u(d,5) & 2) != 0; expression = (u(d,5) & 4) != 0; if (!playing) elapsed = 0; return true;
            }
            if (cmd == 0x87 && d.length == 14 && u(d,0) == 1 && (u(d,1) & 3) == 3 && u(d,2) <= 1
                && word(d,4) >= 1 && word(d,4) <= 12817 && word(d,6) <= 24576 && word(d,8) <= 32768 && word(d,12) <= 32768) {
                delayAt = now; delayMode = u(d,2); delayFlags = u(d,3); delaySamples = word(d,4); feedback = word(d,6); delayWet = word(d,8); actualDelayWet = word(d,12); return true;
            }
            if (cmd == 0x88 && d.length == 8 && u(d,0) == 1 && u(d,1) == 1 && u(d,2) <= 1 && u(d,3) <= 3 && word(d,4) <= 32768 && word(d,6) <= 32768) {
                reverbAt = now; reverbEnabled = u(d,2); reverbFlags = u(d,3); reverbWet = word(d,4); actualReverbWet = word(d,6); return true;
            }
            if (cmd == 0x89 && d.length == 8 && u(d,0) == 1 && u(d,1) == 1 && u(d,2) < 4 && u(d,3) < 3 && u(d,4) < 4 && u(d,5) < 3 && u(d,6) == 4 && u(d,7) == 0) {
                extraAt = now; roomDecay = u(d,2); damping = u(d,3); actualRoomDecay = u(d,4); actualDamping = u(d,5); return true;
            }
            if (cmd == 0x84 && d.length == 21) { spectrumAt = now; spectrum = d.clone(); return true; }
            if (cmd == 0x83 && d.length == 3) { elapsed = word(d,0) | u(d,2) << 16; return true; }
            return false;
        }
        public static boolean fresh(long stamp, long now) { return stamp > 0 && now - stamp <= 3000; }
    }
}
