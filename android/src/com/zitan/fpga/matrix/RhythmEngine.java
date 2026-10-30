package com.zitan.fpga.matrix;

import java.util.*;

/** Deterministic rhythm judging. All times are monotonic milliseconds, not wall time. */
final class RhythmEngine {
    static final int PENDING=0,HIT=1,MISS=2;
    static final int WINDOW=180;
    static final class Note {
        final long at,duration;final int pitch;
        Note(long at,long duration,int pitch){if(at<0||duration<=0||pitch<0||pitch>=35)throw new IllegalArgumentException("Invalid note");this.at=at;this.duration=duration;this.pitch=pitch;}
    }
    static final class Chart {
        final String id,title,subtitle;final int bpm;final List<Note> notes;final long end;
        Chart(String id,String title,String subtitle,int bpm,List<Note> input){
            if(input.isEmpty()||input.size()>8192||bpm<30||bpm>240)throw new IllegalArgumentException("Invalid chart");
            this.id=id;this.title=title;this.subtitle=subtitle;this.bpm=bpm;
            ArrayList<Note> copy=new ArrayList<>(input);copy.sort(Comparator.comparingLong((Note n)->n.at).thenComparingInt(n->n.pitch));
            long end=0;for(Note n:copy)end=Math.max(end,n.at+n.duration);if(end>1800000)throw new IllegalArgumentException("Chart exceeds 30 minutes");
            notes=Collections.unmodifiableList(copy);this.end=end;
        }
        Chart melody(int cutoff,boolean sparse){
            ArrayList<Note> selected=new ArrayList<>();long last=-1000;
            for(int i=0;i<notes.size();){int j=i+1;Note best=notes.get(i);while(j<notes.size()&&notes.get(j).at-notes.get(i).at<=35){if(notes.get(j).pitch>best.pitch)best=notes.get(j);j++;}
                if(best.pitch>=cutoff&&(!sparse||best.at-last>=450)){selected.add(best);last=best.at;}i=j;}
            if(selected.isEmpty())throw new IllegalArgumentException("此分界以上没有音符，请降低分界键");
            return new Chart(id+"-melody-"+cutoff,title,subtitle+" · 按音高筛选主旋律",bpm,selected);
        }
        Chart arrange(boolean easy,boolean phone){
            ArrayList<Note> result=new ArrayList<>();long last=-1000;Set<Integer> pitches=new HashSet<>();
            for(int i=0;i<notes.size();){int j=i+1;while(j<notes.size()&&notes.get(j).at-notes.get(i).at<=35)j++;
                if(easy){Note best=notes.get(i);for(int k=i+1;k<j;k++)if(notes.get(k).pitch>best.pitch)best=notes.get(k);
                    if(best.at-last>=250){result.add(best);last=best.at;}
                }else{pitches.clear();for(int k=j-1;k>=i;k--){Note n=notes.get(k);int key=phone?n.pitch%7:n.pitch;if(pitches.add(key))result.add(n);}}
                i=j;
            }
            return new Chart(id,title,subtitle,bpm,result);
        }
    }
    final Chart chart;final double speed;final int offset;final int[] state;final long[] delta;
    int combo,best,perfect,good,ok,miss,wrong,points;String judgement="准备";long judgedAt=-10000;
    private long origin,pauseAt,mask,lastInput=-1;private boolean started,paused;private int missCursor;
    RhythmEngine(Chart c,double speed,int offset){
        if(speed<.5||speed>1.25||offset< -250||offset>500)throw new IllegalArgumentException("Invalid timing settings");
        chart=c;this.speed=speed;this.offset=offset;state=new int[c.notes.size()];delta=new long[state.length];
    }
    void start(long now,long initialMask){origin=now+3000;mask=initialMask;lastInput=now;started=true;paused=false;}
    boolean started(){return started;}boolean paused(){return paused;}
    long time(long now){return !started?-3000:(paused?pauseAt:now)-origin;}
    long noteAt(int i){return Math.round(chart.notes.get(i).at/speed);}
    long end(){return Math.round(chart.end/speed);}
    void pause(long now){if(started&&!paused){pauseAt=now;paused=true;}}
    void resume(long now,long initialMask){if(paused){origin+=now-pauseAt;paused=false;mask=initialMask;lastInput=now;}}
    void baseline(long initialMask){mask=initialMask;}
    void advance(long now){if(!started||paused)return;long t=time(now)-offset;
        while(missCursor<state.length&&t>noteAt(missCursor)+WINDOW){
            if(state[missCursor]==PENDING){state[missCursor]=MISS;miss++;combo=0;judgement="MISS";judgedAt=time(now);}missCursor++;
        }
    }
    void input(long newMask,long now){
        if(!started||paused)return;if(now<lastInput)return;lastInput=now;
        long edges=(newMask&~mask)&InstrumentProtocol.MASK35;mask=newMask;advance(now);
        // Countdown establishes a fresh edge baseline without awarding or penalising taps.
        if(time(now)<0)return;
        for(int p=0;p<35;p++)if((edges&(1L<<p))!=0)hit(p,now);
    }
    private void hit(int pitch,long now){long t=time(now)-offset,bestDistance=WINDOW+1;int candidate=-1;
        for(int i=missCursor;i<state.length;i++){long at=noteAt(i);if(at>t+WINDOW)break;
            long distance=Math.abs(t-at);if(state[i]==PENDING&&chart.notes.get(i).pitch==pitch&&distance<bestDistance){candidate=i;bestDistance=distance;}}
        judgedAt=time(now);
        if(candidate<0){wrong++;combo=0;judgement="错音";return;}
        state[candidate]=HIT;delta[candidate]=t-noteAt(candidate);combo++;best=Math.max(best,combo);
        if(bestDistance<=60){perfect++;points+=100;judgement="PERFECT";}else if(bestDistance<=120){good++;points+=70;judgement="GOOD";}else{ok++;points+=40;judgement="OK";}
    }
    int pitchForLane(int lane,long now){long t=time(now)-offset,distance=Long.MAX_VALUE;int chosen=14+lane;
        for(int i=missCursor;i<state.length;i++){long at=noteAt(i);if(at>t+WINDOW)break;Note n=chart.notes.get(i);
            if(state[i]==PENDING&&n.pitch%7==lane&&Math.abs(t-at)<=WINDOW&&Math.abs(t-at)<distance){chosen=n.pitch;distance=Math.abs(t-at);}}
        if(distance==Long.MAX_VALUE)for(int i=missCursor;i<state.length;i++){Note n=chart.notes.get(i);long at=noteAt(i);if(at>t+2200)break;if(state[i]==PENDING&&n.pitch%7==lane&&at>=t){chosen=n.pitch;break;}}
        return chosen;
    }
    // Independent, exact-pitch approach light; never changes judgement state.
    float[] guidance(long now){
        float[] levels=new float[35];long t=time(now)-offset;
        for(int i=missCursor;i<state.length;i++){long dt=noteAt(i)-t;if(dt>1200)break;
            if(state[i]==PENDING&&dt>=-WINDOW)levels[chart.notes.get(i).pitch]=Math.max(levels[chart.notes.get(i).pitch],(float)(1-Math.max(0,dt)/1200.0));}
        return levels;
    }
    int accuracy(){return (int)Math.round(points*100.0/(100*(state.length+wrong)));}
    int score(){return (int)Math.round(points*10000.0/(100*(state.length+wrong)));}
    boolean finished(long now){return started&&!paused&&time(now)>end()+WINDOW+Math.max(0,offset)+350;}
    String rank(){int a=accuracy();return a>=98?"S":a>=90?"A":a>=80?"B":a>=65?"C":"D";}
}
