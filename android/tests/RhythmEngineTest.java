package com.zitan.fpga.matrix;

import java.util.*;

public final class RhythmEngineTest {
    private static int assertions;
    private static void check(boolean value,String message){assertions++;if(!value)throw new AssertionError(message);}
    private static RhythmEngine.Note note(long at,int pitch){return new RhythmEngine.Note(at,200,pitch);}
    private static RhythmEngine.Chart chart(RhythmEngine.Note...notes){return new RhythmEngine.Chart("test","Test","",120,Arrays.asList(notes));}
    private static RhythmEngine engine(RhythmEngine.Chart c,double speed,int offset){RhythmEngine e=new RhythmEngine(c,speed,offset);e.start(1000,0);return e;}
    public static void main(String[] args){
        RhythmEngine e=engine(chart(note(500,14),note(1000,14),note(1500,16)),1,0);
        e.input(1L<<14,4500);check(e.perfect==1&&e.combo==1,"first edge");e.input(1L<<14,5000);check(e.perfect==1,"held note must not retrigger");e.advance(5181);check(e.miss==1&&e.combo==0,"held repeated pitch should miss");e.input(0,5300);e.input(1L<<16,5560);check(e.perfect==2,"inclusive perfect boundary");
        for(int difference:new int[]{-180,-120,-60,0,60,120,180}){e=engine(chart(note(1000,14)),1,0);e.input(1L<<14,5000+difference);check(e.miss==0&&e.points==(Math.abs(difference)<=60?100:Math.abs(difference)<=120?70:40),"timing grade "+difference);}
        e=engine(chart(note(1000,14)),1,0);e.input(1L<<14,5181);check(e.miss==1&&e.wrong==1,"late key cannot resurrect miss");
        e=engine(chart(note(1000,14),note(1000,18)),1,0);e.input((1L<<14)|(1L<<18),5000);check(e.perfect==2&&e.best==2&&e.accuracy()==100,"simultaneous chord");e.input((1L<<14)|(1L<<18)|(1L<<20),5010);check(e.wrong==1&&e.combo==0&&e.accuracy()==67,"wrong notes penalize score");
        e=engine(chart(note(1000,14)),1,100);e.advance(5250);check(e.miss==0,"offset must delay miss deadline");e.input(1L<<14,5100);check(e.perfect==1,"compensated event");
        e=engine(chart(note(1000,14)),.5,0);check(e.noteAt(0)==2000,"speed scales schedule");e.input(1L<<14,6000);check(e.perfect==1,"slow practice judgement");
        e=engine(chart(note(1000,14)),1,0);e.pause(4500);e.advance(100000);check(e.miss==0&&e.time(100000)==500,"pause freezes misses and time");e.resume(10000,0);e.input(1L<<14,10500);check(e.perfect==1,"resume preserves song position");
        e=engine(chart(note(0,14)),1,0);e.input(1L<<14,3000);e.input(1L<<14,4000);check(e.perfect==0&&e.wrong==0,"countdown held key must not score");e.input(0,4010);e.input(1L<<14,4020);check(e.perfect==1,"new edge after countdown scores");
        e=engine(chart(note(1000,14),note(1100,14)),1,0);e.input(1L<<14,5090);check(e.state[1]==RhythmEngine.HIT&&e.state[0]==RhythmEngine.PENDING,"choose nearest pending repeated note");
        e=engine(chart(note(1000,21)),1,0);check(e.pitchForLane(0,5000)==21,"phone lane maps to chart octave");
        RhythmEngine.Chart full=chart(note(0,7),note(0,14),note(0,18),note(100,16),note(400,17));check(full.arrange(true,false).notes.size()==2,"easy mode density and monophony");check(full.arrange(false,true).notes.size()==4,"phone cannot require two octaves in same lane simultaneously");check(full.arrange(false,false).notes.size()==5,"physical mode preserves complete chords");
        e=engine(chart(note(1000,14)),1,0);e.advance(10000);check(e.miss==1&&e.finished(10000)&&e.score()==0,"unplayed chart finishes without free points");e.advance(11000);check(e.miss==1,"misses count once");
        Random random=new Random(1);ArrayList<RhythmEngine.Note> notes=new ArrayList<>();for(int i=0;i<500;i++)notes.add(note(i*400+500,random.nextInt(35)));RhythmEngine.Chart longChart=new RhythmEngine.Chart("long","Long","",120,notes);e=engine(longChart,1,80);for(RhythmEngine.Note n:notes){e.input(0,4000+n.at+79);e.input(1L<<n.pitch,4000+n.at+80);}check(e.perfect==500&&e.score()==10000,"500-note exact schedule");
        RhythmEngine.Chart melody=full.melody(17,false);check(melody.notes.size()==2&&melody.notes.get(0).pitch==18,"melody keeps upper note and cutoff boundary");
        check(full.melody(17,true).notes.size()==1,"super easy spaces notes by 450ms");
        boolean empty=false;try{full.melody(34,true);}catch(IllegalArgumentException ex){empty=true;}check(empty,"empty melody gives actionable error");
        check(full.notes.size()==5,"melody extraction preserves original chart");
        System.out.println("PASS: "+assertions+" rhythm checks: edges, chords, windows, compensation, speed, pause, countdown, arrangement, score");
    }
}
