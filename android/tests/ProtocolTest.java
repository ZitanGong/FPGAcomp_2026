package com.zitan.fpga.matrix;

import java.util.*;

public final class ProtocolTest {
    private static void check(boolean ok,String message){if(!ok)throw new AssertionError(message);}
    public static void main(String[] args){
        ArrayList<Integer> commands=new ArrayList<>();ArrayList<byte[]> payloads=new ArrayList<>();
        InstrumentProtocol.Parser parser=new InstrumentProtocol.Parser((c,d)->{commands.add(c);payloads.add(d);});
        byte[] key=InstrumentProtocol.packet(0x21,InstrumentProtocol.mask(1L<<34));
        check(key.length==9&&key[7]==4,"highest voice LE encoding");
        for(byte b:key)parser.feed(new byte[]{b});
        check(commands.size()==1&&commands.get(0)==0x21,"fragmented notifications");
        byte[] corrupted=key.clone();corrupted[8]^=1;parser.feed(new byte[]{0,3,42});parser.feed(corrupted);parser.feed(key);
        check(commands.size()==2&&parser.badCrc==1,"CRC and noise recovery");
        byte[] combined=new byte[key.length*2];System.arraycopy(key,0,combined,0,key.length);System.arraycopy(key,0,combined,key.length,key.length);parser.feed(combined);
        check(commands.size()==4,"coalesced frames");
        parser.feed(new byte[]{(byte)165,1,(byte)255});parser.feed(key);check(commands.size()==5,"oversize resync");
        InstrumentProtocol.State s=new InstrumentProtocol.State();
        byte[] matrix={5,1,5,3,2,0,1,0,0,0,4,1,0,0,51,0,3,10,0,64,7,20};
        check(s.accept(0x86,matrix,1000)&&s.keys==((1L<<34)|1)&&s.physicalSemitones&&s.envelope,"35 voice snapshot");
        check(s.attack==51&&s.decay==2563&&s.sustain==16384&&s.release==5127,"ADSR LE decoding");
        check(s.accept(0x81,new byte[]{3,3,0,7,1,5,0,0},1100)&&s.expression,"expression setting from status");
        check(s.accept(0x86,matrix,1200)&&s.expression&&!s.expressionActive,"remote gates must not clear physical expression setting");
        s.accept(0x83,new byte[]{0x20,0x4e,0},1300);s.accept(0x81,new byte[]{3,3,0,7,1,5,0,0},1400);
        check(s.elapsed==20000,"truncated legacy status must not overwrite full score progress");
        byte[] invalid=matrix.clone();invalid[0]=99;check(!s.accept(0x86,invalid,2000)&&!s.matrix,"unknown version disables controls");
        invalid=matrix.clone();invalid[10]=(byte)128;check(!s.accept(0x86,invalid,2000),"invalid key bits");
        check(InstrumentProtocol.State.fresh(1000,4000)&&!InstrumentProtocol.State.fresh(1000,4001)&&!InstrumentProtocol.State.fresh(0,1),"freshness boundary");
        byte[] delay={1,3,1,1,0x09,0x10,0,32,0,32,0x09,0x10,0,16};
        check(s.accept(0x87,delay,3000)&&s.delaySamples==4105&&s.actualDelayWet==4096,"delay snapshot");
        byte[] rv={1,1,1,1,0,32,0,16};check(s.accept(0x88,rv,3000)&&s.reverbEnabled==1&&s.actualReverbWet==4096,"reverb snapshot");
        byte[] extra={1,1,2,1,2,1,4,0};check(s.accept(0x89,extra,3000)&&s.actualRoomDecay==2,"reverb extended snapshot");
        rv[5]=(byte)255;check(!s.accept(0x88,rv,4000)&&s.reverbAt==3000,"reject invalid wet without refreshing timestamp");
        check(InstrumentProtocol.samples(100)==5127&&InstrumentProtocol.samples(1200)==61523,"sample clock conversion");
        check(InstrumentProtocol.bend(-200)==-3575&&InstrumentProtocol.bend(200)==4013,"bend limits");
        check(InstrumentProtocol.note(0).equals("C2")&&InstrumentProtocol.note(34).equals("B6"),"note mapping");
        boolean threw=false;try{InstrumentProtocol.mask(1L<<35);}catch(IllegalArgumentException e){threw=true;}check(threw,"mask overflow rejected");
        // Random stream must stay bounded and recover on the next complete, unambiguous frame.
        Random random=new Random(7);byte[] noise=new byte[20000];random.nextBytes(noise);parser.feed(noise);parser.reset();parser.feed(key);check(commands.get(commands.size()-1)==0x21,"fuzz recovery");
        System.out.println("PASS: fragmented/coalesced BLE frames, CRC/resync, 35-bit gates, protocol capability guards, effects, ADSR, freshness, 20KB random stream.");
    }
}
