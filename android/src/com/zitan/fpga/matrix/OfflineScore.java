package com.zitan.fpga.matrix;

import java.io.IOException;
import java.util.*;

/** Uses MidiScore's existing bounded MIDI parser; sends note events, never audio. */
final class OfflineScore {
    static final int[] WHITE={0,-1,1,-1,2,3,-1,4,-1,5,-1,6};
    static final class Note {final long at,duration;final int midi,track;Note(long a,long d,int m,int t){at=a;duration=d;midi=m;track=t;}}
    final int bpm;final List<Note> notes;final List<String> tracks;
    OfflineScore(MidiScore midi){bpm=midi.bpm;tracks=midi.names;notes=new ArrayList<>();for(MidiScore.MidiNote n:midi.notes)notes.add(new Note(n.start,n.end-n.start,n.pitch,n.track));}
    OfflineScore(RhythmEngine.Chart chart){bpm=chart.bpm;tracks=Collections.singletonList("全部音符");notes=new ArrayList<>();int[] scale={0,2,4,5,7,9,11};for(RhythmEngine.Note n:chart.notes)notes.add(new Note(n.at,n.duration,36+n.pitch/7*12+scale[n.pitch%7],0));}
    static final class Change {int[] delta=new int[21];int on;}
    static final class Adapted {
        final long[] events;final byte[] bytes;final int bpm,crc,source,kept,dropped,black,octaves,peak;
        Adapted(long[] ev,int b,int source,int kept,int dropped,int black,int octaves,int peak){events=ev;bpm=b;this.source=source;this.kept=kept;this.dropped=dropped;this.black=black;this.octaves=octaves;this.peak=peak;bytes=new byte[ev.length*8];for(int i=0;i<ev.length;i++)for(int j=0;j<8;j++)bytes[i*8+j]=(byte)(ev[i]>>>(j*8));crc=crc16(bytes);}
        String summary(){return "保留 "+kept+"/"+source+" 个音符\n跳过 "+dropped+" · 黑键近似 "+black+" · 移八度 "+octaves+"\n最大 "+peak+" 音同时 · "+events.length+"/1024 事件";}
    }
    static int crc16(byte[] bytes){int c=65535;for(byte b:bytes){c^=(b&255)<<8;for(int i=0;i<8;i++)c=((c&32768)!=0?(c<<1)^0x1021:c<<1)&65535;}return c;}
    Adapted adapt(int track,boolean fit,long start,long end)throws IOException{
        if(start<0||end<0||(end!=0&&end<=start))throw new IOException("片段时间无效");
        List<long[]> selected=new ArrayList<>();int source=0,dropped=0,black=0,octaves=0;long first=Long.MAX_VALUE;
        for(Note n:notes){if(track>=0&&n.track!=track||n.at<start||end!=0&&n.at>=end)continue;source++;int m=n.midi;
            if(!fit&&(m<48||m>83||WHITE[m%12]<0)){dropped++;continue;}
            if(fit){if(m<48||m>83){octaves++;while(m<48)m+=12;while(m>83)m-=12;}if(WHITE[m%12]<0){m--;black++;}}
            int pitch=(m/12-4)*7+WHITE[m%12];long duration=Math.min(n.duration,end==0?n.duration:end-n.at);
            selected.add(new long[]{n.at,duration,pitch});first=Math.min(first,n.at);
        }
        if(selected.isEmpty())throw new IOException("此片段没有 C3–B5 白键音符，可选择适配或更换音轨");
        TreeMap<Long,Change> changes=new TreeMap<>();
        for(long[] n:selected){long at=n[0]-first,last=at+n[1];if(last>1048454)throw new IOException("板卡曲谱最长约 17 分钟，请选择片段");int pitch=(int)n[2];
            Change on=changes.computeIfAbsent(at,k->new Change()),off=changes.computeIfAbsent(last,k->new Change());on.delta[pitch]++;on.on|=1<<pitch;off.delta[pitch]--;}
        if(changes.size()>1024)throw new IOException("需要 "+changes.size()+" 个事件，板卡可存 1024 个；请缩短片段或选择音轨");
        long[] events=new long[changes.size()];int[] counts=new int[21];int index=0,peak=0;
        for(Map.Entry<Long,Change> e:changes.entrySet()){int mask=0;Change c=e.getValue();for(int i=0;i<21;i++){counts[i]+=c.delta[i];if(counts[i]>0)mask|=1<<i;}peak=Math.max(peak,Integer.bitCount(mask));events[index++]=e.getKey()|((long)mask<<20)|((long)c.on<<41);}
        return new Adapted(events,bpm,source,selected.size(),dropped,black,octaves,peak);
    }
}
