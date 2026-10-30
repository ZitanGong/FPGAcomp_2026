package com.zitan.fpga.matrix;

import java.util.*;
import java.nio.file.*;

public final class ScorePlayerTest {
    private static int checks;
    private static void check(boolean valid,String reason){checks++;if(!valid)throw new AssertionError(reason);}
    private static RhythmEngine.Note n(long at,long duration,int pitch){return new RhythmEngine.Note(at,duration,pitch);}
    private static ScorePlayer player(RhythmEngine.Note...notes){return new ScorePlayer(new RhythmEngine.Chart("test","Test","",120,Arrays.asList(notes)));}
    public static void main(String[] args)throws Exception{
        ScorePlayer p=player(n(100,400,14),n(100,800,18),n(500,200,14));p.start(1000);
        check(p.mask(1099)==0,"must respect leading rest");check(p.mask(1100)==((1L<<14)|(1L<<18)),"chord onset");
        check(p.mask(1449)==((1L<<14)|(1L<<18)),"repeat early gate");check(p.mask(1450)==(1L<<18),"same-pitch retrigger gap preserves chord");check(p.mask(1500)==((1L<<14)|(1L<<18)),"repeat restarts");
        check(p.mask(1700)==(1L<<18),"off note does not release other chord note");check(p.mask(1900)==0&&p.state==ScorePlayer.FINISHED,"completion releases all notes");
        p=player(n(0,2000,14));p.start(1000);p.pause(1500);check(p.mask(2500)==0&&p.position(2500)==500,"pause freezes and silences");p.resume(10000);check(p.mask(10000)==(1L<<14)&&p.position(10000)==500,"resume sounding note from saved position");p.stop();check(p.mask(10001)==0&&p.position(10001)==0,"stop resets and releases");
        p=player(n(0,100,14),n(200,100,18));p.start(0);check(p.mask(250)==(1L<<18),"late UI tick skips expired notes rather than bursting catch-up events");
        p=player(n(0,300,14),n(0,600,14));p.start(0);check(p.mask(400)==(1L<<14),"duplicate pitches merge using longest duration");
        p=player(n(0,100,14));p.start(0);check(p.position(500)==100&&p.state==ScorePlayer.PLAYING,"UI progress read cannot steal completion from gate scheduler");check(p.mask(500)==0&&p.state==ScorePlayer.FINISHED,"scheduler observes completion after progress read");p.start(600);check(p.mask(600)==(1L<<14)&&p.state==ScorePlayer.PLAYING,"completed timeline restarts for loop");
        for(String path:args){MidiScore midi=new MidiScore(Files.readAllBytes(Paths.get(path)));RhythmEngine.Chart chart=midi.chart(path,path,-1);p=new ScorePlayer(chart);p.start(0);int sounding=0;
            for(long time=0;time<=chart.end+100;time+=20){long mask=p.mask(time);check(mask>=0&&mask<=InstrumentProtocol.MASK35,"35-bit mask boundary");if(mask!=0)sounding++;}
            check(sounding>100&&p.mask(chart.end+100)==0&&p.state==ScorePlayer.FINISHED,"full MIDI timeline completes");check(midi.transpose(-1)==1,"supplied MIDI transposition");
            System.out.println("Verified full playback schedule: "+Paths.get(path).getFileName()+", "+chart.notes.size()+" notes, "+p.times.length+" gate events");
        }
        System.out.println("PASS: "+checks+" score playback checks");
    }
}
