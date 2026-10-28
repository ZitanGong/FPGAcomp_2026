package com.zitan.fpga.matrix;

/** Shared stage drawing, in density-independent pixels. Android and desktop review use this renderer. */
final class RhythmStage {
    static final int NIGHT=0xff0a1020, PANEL=0xff121c32, WHITE=0xfff1f4ff,
        MUTED=0xffa5b3cc, CYAN=0xff70e6ff, VIOLET=0xffbba9ff;
    interface Ink {
        void box(float x,float y,float w,float h,float radius,int color);
        void fade(float x,float y,float w,float h,int top,int bottom);
        void line(float x,float y,float xx,float yy,float width,int color);
        void text(String text,float x,float baseline,float size,int color,boolean bold);
        void circle(float x,float y,float radius,int color);
    }
    private static final int[] TONES={0xff70e6ff,0xff91cfff,0xffbba9ff,0xffe5afff,0xffffc2df};
    static int alpha(int color,int opacity){return (color&0x00ffffff)|(opacity<<24);}
    static float hitY(float height){return height-14;}
    static void draw(Ink p,float width,float height,RhythmEngine.Chart chart,RhythmEngine engine,
                     long clock,double speed,long held,boolean idle){
        float hit=hitY(height),lane=width/7f,travel=Math.max(1,hit-8),look=2200;
        long t=engine==null?Math.max(0,chart.notes.get(0).at-1600):engine.time(clock);
        p.fade(0,0,width,height,NIGHT,0xff111e38);
        // Quiet lanes keep the note head and strike line as the strongest visual landmarks.
        for(int i=0;i<7;i++){
            if((i&1)==0)p.fade(i*lane,0,lane,height,0x00192947,0x441d3558);
            p.line(i*lane,0,i*lane,hit,0.7f,0x263d5779);
            boolean down=false;for(int octave=0;octave<5;octave++)down|=(held&(1L<<(octave*7+i)))!=0;
            if(down){p.fade(i*lane,Math.max(0,hit-160),lane,Math.min(hit,160),0x0070e6ff,0x4470e6ff);
                p.box(i*lane+2,hit-3,lane-4,6,3,WHITE);}
        }
        int beatMs=Math.max(1,(int)Math.round(60000/(chart.bpm*speed)));
        for(long beat=Math.floorDiv(t,beatMs);beat*beatMs<t+look;beat++){
            float y=hit-(beat*beatMs-t)*travel/look;
            if(y>=0&&y<=hit)p.line(0,y,width,y,.7f,beat%4==0?0x284b7398:0x102e4b70);
        }
        for(int i=0;i<chart.notes.size();i++){
            RhythmEngine.Note n=chart.notes.get(i);long at=engine==null?Math.round(n.at/speed):engine.noteAt(i);
            if(at>t+look)break;if(at<t-190)continue;
            int state=engine==null?0:engine.state[i];if(state==RhythmEngine.HIT)continue;
            float y=hit-(at-t)*travel/look;if(y<0||y>hit+9)continue;
            float x=n.pitch%7*lane+Math.max(4,lane*.09f),nw=lane-2*Math.max(4,lane*.09f);
            int color=state==RhythmEngine.MISS?MUTED:TONES[n.pitch/7];
            float tail=Math.min(110,Math.round(n.duration/speed)*travel/look);
            if(tail>15)p.fade(x+nw*.28f,Math.max(0,y-tail),nw*.44f,Math.min(y,tail),alpha(color,0),alpha(color,85));
            p.box(x-3,y-9,nw+6,18,6,alpha(color,16));
            p.box(x-1,y-7,nw+2,14,4,alpha(color,45));
            p.box(x,y-5,nw,10,3,color);
            p.box(x+2,y-4,nw-4,2,1,alpha(WHITE,225));
            // Full pitch names are necessary for matching the physical instrument's octaves.
            p.text(InstrumentProtocol.note(n.pitch),x+nw/2,y-12,10,alpha(color,230),true);
        }
        p.fade(0,0,width,Math.min(56,height*.16f),NIGHT,0x000a1020);
        p.fade(0,hit-26,width,26,0x0070e6ff,0x2270e6ff);
        p.line(0,hit,width,hit,8,0x1070e6ff);p.line(0,hit,width,hit,3,0x3870e6ff);
        p.line(0,hit,width,hit,1.3f,CYAN);
        for(int i=0;i<7;i++)p.box(i*lane+lane*.36f,hit-2,lane*.28f,4,2,WHITE);
        if(engine!=null&&!idle){
            if(t<0){p.circle(width/2,height*.42f,42,0x99121c32);p.text(String.valueOf(Math.max(1,(long)Math.ceil(-t/1000.0))),width/2,height*.42f+20,56,WHITE,true);}
            else{
                float cy=Math.min(96,height*.24f);
                if(engine.combo>1){p.text(String.valueOf(engine.combo),width/2,cy,42,WHITE,true);p.text("连击",width/2,cy+21,11,MUTED,false);}
                if(t-engine.judgedAt<550&&!engine.judgement.isEmpty())p.text(engine.judgement,width/2,cy+49,17,engine.judgement.equals("MISS")||engine.judgement.equals("错音")?0xffffa7c2:CYAN,true);
            }
        }
        if(engine!=null){p.box(0,0,width,2,0,0xff25334c);p.box(0,0,(float)(width*Math.max(0,Math.min(1,t/(double)engine.end()))),2,0,CYAN);}
    }
}
