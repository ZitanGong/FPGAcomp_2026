package com.zitan.fpga.matrix;

import java.io.*;
import java.nio.file.*;

public final class MidiScoreTest {
    private static void check(boolean valid,String message){if(!valid)throw new AssertionError(message);}
    private static byte[] midi(int...track)throws Exception{ByteArrayOutputStream out=new ByteArrayOutputStream();DataOutputStream data=new DataOutputStream(out);data.writeBytes("MThd");data.writeInt(6);data.writeShort(0);data.writeShort(1);data.writeShort(480);data.writeBytes("MTrk");data.writeInt(track.length);for(int b:track)data.writeByte(b);return out.toByteArray();}
    public static void main(String[] args)throws Exception{
        byte[] valid=midi(0,0xff,0x51,3,7,0xa1,0x20,0,0x90,60,100,0x83,0x60,0x80,60,0,0,0xff,0x51,3,15,0x42,0x40,0,0x90,62,100,0x83,0x60,62,0,0,0xff,0x2f,0);
        MidiScore m=new MidiScore(valid);check(m.notes.size()==2,"note pairing including running status");check(m.notes.get(0).start==0&&m.notes.get(0).end==500,"default tempo");check(m.notes.get(1).start==500&&m.notes.get(1).end==1500,"tempo change");check(m.chart("t","Test",0).notes.get(0).pitch==14,"MIDI C4 maps to matrix 14");
        m=new MidiScore(midi(0,0x90,60,100,0,0x91,60,100,0x81,0x70,0x80,60,0,0x81,0x70,0x81,60,0,0,0x99,38,100,0x81,0x70,0x89,38,0,0,0xff,0x2f,0));check(m.notes.size()==2&&m.notes.get(0).end==250&&m.notes.get(1).end==500,"channels pair separately, drums excluded");
        m=new MidiScore(midi(0,0x90,61,100,0x83,0x60,0x80,61,0,0,0xff,0x2f,0));check(m.transpose(0)==-1,"prefer smallest exact white-key transposition");
        boolean rejected=false;try{new MidiScore(new byte[]{1,2,3});}catch(IOException e){rejected=true;}check(rejected,"truncated header rejected");
        for(int length=0;length<valid.length-4;length++){rejected=false;try{new MidiScore(java.util.Arrays.copyOf(valid,length));}catch(IOException e){rejected=true;}check(rejected,"truncation accepted at "+length);}
        if(args.length>0){m=new MidiScore(Files.readAllBytes(Paths.get(args[0])));check(m.notes.size()>100,"project MIDI parsed");System.out.println("Project MIDI: "+m.notes.size()+" notes across "+m.names.size()+" tracks");}
        System.out.println("PASS: MIDI tempo map, running status, channel pairing, drums, transposition, truncated input");
    }
}
