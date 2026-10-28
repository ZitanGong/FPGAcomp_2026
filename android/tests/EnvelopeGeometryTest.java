package com.zitan.fpga.matrix;

public final class EnvelopeGeometryTest {
    private static void check(boolean valid,String message){if(!valid)throw new AssertionError(message);}
    public static void main(String[] args){
        for(int h=0;h<3;h++){
            for(int ms=0;ms<=1200;ms++)check(EnvelopeGeometry.milliseconds(h,EnvelopeGeometry.x(h,ms))==ms,"time round trip");
            check(EnvelopeGeometry.milliseconds(h,-100)==0,"left clamp");
            check(EnvelopeGeometry.milliseconds(h,100)==1200,"right clamp");
        }
        for(int s=0;s<=100;s++)check(EnvelopeGeometry.sustain(EnvelopeGeometry.sustainY(s))==s,"sustain round trip");
        check(EnvelopeGeometry.sustain(-1)==100&&EnvelopeGeometry.sustain(2)==0,"vertical clamp");
        check(EnvelopeGeometry.x(0,1200)<EnvelopeGeometry.x(1,0),"attack and decay handles overlap");
        check(EnvelopeGeometry.x(1,1200)<.70f&&.70f<EnvelopeGeometry.x(2,0),"release precedes sustain");
        System.out.println("PASS: envelope drag mapping, every integer value, all boundary clamps, ordered handles");
    }
}
