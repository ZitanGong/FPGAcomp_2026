package com.zitan.fpga.matrix;

/** Independent phase scales keep short envelopes editable without overlapping handles. */
final class EnvelopeGeometry {
    static final int MAX_MS=1200;
    private static final float[] START={.08f,.40f,.80f};
    static float x(int handle,int milliseconds){return START[handle]+.20f*clamp(milliseconds,MAX_MS)/MAX_MS;}
    static int milliseconds(int handle,float x){return clamp(Math.round((x-START[handle])*MAX_MS/.20f),MAX_MS);}
    static float sustainY(int percent){return 1-clamp(percent,100)/100f;}
    static int sustain(float y){return clamp(Math.round((1-y)*100),100);}
    private static int clamp(int value,int max){return Math.max(0,Math.min(max,value));}
}
