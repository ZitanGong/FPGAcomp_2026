package com.zitan.fpga.matrix;

import java.io.*;
import java.util.*;

/** Bounded SMF 0/1 reader. Keeps tempo changes, pairs note-offs per track/channel/pitch. */
final class MidiScore {
    static final class MidiNote {final long start,end;final int pitch,track;MidiNote(long s,long e,int p,int t){start=s;end=e;pitch=p;track=t;}}
    private static final class Tempo {final long tick;final int us;Tempo(long t,int u){tick=t;us=u;}}
    private static final class Raw {final long start,end;final int pitch,track;Raw(long s,long e,int p,int t){start=s;end=e;pitch=p;track=t;}}
    final List<MidiNote> notes=new ArrayList<>();final List<String> names=new ArrayList<>();final int bpm;
    private static final class Reader {
        final byte[] bytes;int pos,limit;Reader(byte[] b){bytes=b;limit=b.length;}
        int byteValue()throws IOException{if(pos>=limit)throw new IOException("MIDI 文件被截断");return bytes[pos++]&255;}
        int u16()throws IOException{return byteValue()<<8|byteValue();}
        long u32()throws IOException{return ((long)u16()<<16)|u16();}
        int vlq()throws IOException{int v=0;for(int i=0;i<4;i++){int b=byteValue();v=(v<<7)|(b&127);if((b&128)==0)return v;}throw new IOException("无效 MIDI 变长整数");}
        void skip(long size)throws IOException{if(size<0||size>limit-pos)throw new IOException("无效 MIDI 区块长度");pos+=(int)size;}
    }
    MidiScore(byte[] bytes)throws IOException{
        if(bytes.length>2097152)throw new IOException("MIDI 最大 2 MB");Reader r=new Reader(bytes);if(r.u32()!=0x4d546864L)throw new IOException("不是标准 MIDI 文件");long header=r.u32();if(header<6)throw new IOException("MIDI 头太短");
        int format=r.u16(),tracks=r.u16(),division=r.u16();if(format>1||tracks<1||tracks>128||division==0||(division&0x8000)!=0)throw new IOException("支持 PPQ 时间制 MIDI 0/1，最多 128 音轨");r.skip(header-6);
        ArrayList<Tempo> tempos=new ArrayList<>();tempos.add(new Tempo(0,500000));ArrayList<Raw> raw=new ArrayList<>();int events=0;
        for(int track=0;track<tracks;track++){
            if(r.u32()!=0x4d54726bL)throw new IOException("缺少 MIDI 音轨区块");long length=r.u32();if(length>r.limit-r.pos)throw new IOException("音轨区块被截断");int end=r.pos+(int)length;r.limit=end;
            long tick=0;int running=-1;String name="音轨 "+(track+1);Map<Integer,ArrayDeque<Long>> held=new HashMap<>();
            while(r.pos<end){if(++events>150000)throw new IOException("MIDI 事件过多");tick+=r.vlq();if(tick>division*240L*60)throw new IOException("MIDI 时间过长");int status=r.byteValue(),first=-1;
                if(status<128){if(running<0)throw new IOException("MIDI 缺少运行状态");first=status;status=running;}
                if(status==255){int type=r.byteValue(),len=r.vlq();int at=r.pos;r.skip(len);if(type==0x51&&len==3){int us=((bytes[at]&255)<<16)|((bytes[at+1]&255)<<8)|(bytes[at+2]&255);if(us==0)throw new IOException("无效速度");if(tempos.size()>=2048)throw new IOException("速度事件过多，请简化 MIDI 速度轨");tempos.add(new Tempo(tick,us));}
                    if(type==3&&len>0)name=new String(bytes,at,Math.min(80,len),java.nio.charset.StandardCharsets.UTF_8).replaceAll("[\\p{Cntrl}]","");if(type==0x2f)break;continue;}
                if(status==0xf0||status==0xf7){r.skip(r.vlq());running=-1;continue;}
                if(status>=0xf0)throw new IOException("不支持的 MIDI 系统事件");running=status;int kind=status&240,channel=status&15,a=first<0?r.byteValue():first,b=kind==0xc0||kind==0xd0?0:r.byteValue();if(a>=128||b>=128)throw new IOException("MIDI 数据字节越界");
                if(channel==9)continue;int key=channel*128+a;
                if(kind==0x90&&b>0)held.computeIfAbsent(key,k->new ArrayDeque<>()).add(tick);
                else if(kind==0x80||kind==0x90){ArrayDeque<Long> queue=held.get(key);if(queue!=null&&!queue.isEmpty()){long start=queue.removeFirst();if(tick>start)raw.add(new Raw(start,tick,a,track));}}
                if(raw.size()>20000)throw new IOException("音符过多，请先导出主旋律音轨");
            }
            for(Map.Entry<Integer,ArrayDeque<Long>> e:held.entrySet())for(long start:e.getValue())raw.add(new Raw(start,Math.max(start+division,tick),e.getKey()%128,track));
            if(raw.size()>20000)throw new IOException("音符过多，请先导出主旋律音轨");
            names.add(name);r.pos=end;r.limit=bytes.length;
        }
        tempos.sort(Comparator.comparingLong(t->t.tick));int initial=500000;for(Tempo t:tempos)if(t.tick==0)initial=t.us;bpm=Math.max(30,Math.min(240,(int)Math.round(60000000.0/initial)));
        for(Raw n:raw){long start=millis(n.start,division,tempos),end=millis(n.end,division,tempos);if(end>1800000)throw new IOException("曲谱最长 30 分钟");notes.add(new MidiNote(start,Math.max(start+1,end),n.pitch,n.track));}
        notes.sort(Comparator.comparingLong(n->n.start));if(notes.isEmpty())throw new IOException("未找到旋律音符（鼓轨已排除）");
    }
    private static long millis(long tick,int division,List<Tempo> tempos){double total=0;long last=0;int us=500000;for(Tempo tempo:tempos){if(tempo.tick>tick)break;total+=(tempo.tick-last)*(double)us/division/1000;last=tempo.tick;us=tempo.us;}return Math.round(total+(tick-last)*(double)us/division/1000);}
    int count(int track){int n=0;for(MidiNote note:notes)if(track<0||note.track==track)n++;return n;}
    private boolean white(int pitch){int p=Math.floorMod(pitch,12);return p==0||p==2||p==4||p==5||p==7||p==9||p==11;}
    int transpose(int track){int best=0,min=Integer.MAX_VALUE;for(int shift=-6;shift<=5;shift++){int count=0;for(MidiNote n:notes)if((track<0||n.track==track)&&!white(n.pitch+shift))count++;int cost=count*100+Math.abs(shift);if(cost<min){min=cost;best=shift;}}return best;}
    RhythmEngine.Chart chart(String id,String title,int track)throws IOException{
        int shift=transpose(track),folded=0,octaves=0;ArrayList<RhythmEngine.Note> out=new ArrayList<>();int[] degree={0,0,1,1,2,3,3,4,4,5,5,6};long first=Long.MAX_VALUE;
        for(MidiNote n:notes)if(track<0||n.track==track)first=Math.min(first,n.start);
        for(MidiNote n:notes)if(track<0||n.track==track){int midi=n.pitch+shift;if(!white(midi))folded++;if(midi<36||midi>95)octaves++;while(midi<36)midi+=12;while(midi>95)midi-=12;int pitch=(midi/12-3)*7+degree[midi%12];out.add(new RhythmEngine.Note(n.start-first,n.end-n.start,pitch));}
        if(out.isEmpty()||out.size()>8192)throw new IOException("所选旋律音轨需有 1–8192 个音符");
        return new RhythmEngine.Chart(id,title,"MIDI 适配 · 移调 "+shift+" 半音 · 近似黑键 "+folded+" · 移八度 "+octaves,bpm,out);
    }
}
