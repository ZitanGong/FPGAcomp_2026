package com.zitan.fpga.matrix;

import java.util.*;

/** Absolute-time BLE score scheduler; sound is synthesized by the existing FPGA gate interface. */
final class ScorePlayer {
    static final int READY=0,PLAYING=1,PAUSED=2,FINISHED=3,STOPPED=4;
    static final int RETRIGGER_GAP_MS=50;
    final RhythmEngine.Chart chart;
    final long[] times,masks;
    int state=READY;
    private long anchor,position;
    ScorePlayer(RhythmEngine.Chart chart){
        this.chart=chart;
        // Simultaneous duplicates merge, but repeated onsets get a real off interval.
        // Shorten only the preceding same-pitch note; unrelated chord notes keep sounding.
        TreeMap<Long,long[]> events=new TreeMap<>();
        for(int pitch=0;pitch<35;pitch++){
            TreeMap<Long,Long> notes=new TreeMap<>();
            for(RhythmEngine.Note n:chart.notes)if(n.pitch==pitch)notes.merge(n.at,n.at+n.duration,Math::max);
            for(Map.Entry<Long,Long> n:notes.entrySet()){
                long start=n.getKey(),end=n.getValue();Long next=notes.higherKey(start);
                if(next!=null)end=Math.min(end,Math.max(start+1,next-RETRIGGER_GAP_MS));
                events.computeIfAbsent(start,k->new long[2])[0]|=1L<<pitch;
                events.computeIfAbsent(end,k->new long[2])[1]|=1L<<pitch;
            }
        }
        times=new long[events.size()];masks=new long[times.length];int index=0;long mask=0;
        for(Map.Entry<Long,long[]> event:events.entrySet()){mask=(mask&~event.getValue()[1])|event.getValue()[0];times[index]=event.getKey();masks[index++]=mask;}
    }
    void start(long now){anchor=now;position=0;state=PLAYING;}
    void resume(long now){if(state==PAUSED){anchor=now-position;state=PLAYING;}}
    void pause(long now){if(state==PLAYING){position=Math.min(chart.end,Math.max(0,now-anchor));state=PAUSED;}}
    void stop(){state=STOPPED;position=0;}
    long position(long now){if(state==PLAYING)position=Math.min(chart.end,Math.max(0,now-anchor));return position;}
    long mask(long now){long at=position(now);if(state!=PLAYING)return 0;if(at>=chart.end){state=FINISHED;return 0;}
        int lo=0,hi=times.length-1,found=-1;while(lo<=hi){int mid=(lo+hi)>>>1;if(times[mid]<=at){found=mid;lo=mid+1;}else hi=mid-1;}
        return found<0?0:masks[found];
    }
}
