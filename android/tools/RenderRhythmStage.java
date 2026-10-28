package com.zitan.fpga.matrix;

import java.awt.*;
import java.awt.geom.*;
import java.awt.image.BufferedImage;
import java.nio.file.*;
import javax.imageio.ImageIO;

/** Host rendering of the SAME stage drawing as Android. This is not an emulator screenshot. */
public final class RenderRhythmStage implements RhythmStage.Ink {
    private final Graphics2D g;
    RenderRhythmStage(Graphics2D graphics){g=graphics;g.setRenderingHint(RenderingHints.KEY_ANTIALIASING,RenderingHints.VALUE_ANTIALIAS_ON);g.setRenderingHint(RenderingHints.KEY_TEXT_ANTIALIASING,RenderingHints.VALUE_TEXT_ANTIALIAS_ON);}
    private Color color(int value){return new Color(value,true);}
    public void box(float x,float y,float w,float h,float radius,int color){g.setColor(color(color));g.fill(new RoundRectangle2D.Float(x,y,w,h,radius*2,radius*2));}
    public void fade(float x,float y,float w,float h,int top,int bottom){if(h<=0)return;g.setPaint(new GradientPaint(x,y,color(top),x,y+h,color(bottom)));g.fill(new Rectangle2D.Float(x,y,w,h));}
    public void line(float x,float y,float xx,float yy,float width,int color){g.setColor(color(color));g.setStroke(new BasicStroke(width));g.draw(new Line2D.Float(x,y,xx,yy));}
    public void text(String text,float x,float y,float size,int color,boolean bold){g.setColor(color(color));g.setFont(new Font("Microsoft YaHei UI",bold?Font.BOLD:Font.PLAIN,Math.round(size)));g.drawString(text,x-g.getFontMetrics().stringWidth(text)/2f,y);}
    public void circle(float x,float y,float r,int color){g.setColor(color(color));g.fill(new Ellipse2D.Float(x-r,y-r,r*2,r*2));}
    public static void main(String[] args)throws Exception{
        Path out=Paths.get(args[1]);Files.createDirectories(out);
        MidiScore midi=new MidiScore(Files.readAllBytes(Paths.get(args[0])));
        RhythmEngine.Chart chart=midi.chart("review","One Last Kiss",-1).arrange(false,true);
        RhythmEngine engine=new RhythmEngine(chart,1,0);engine.start(0,0);
        // Exercise real judging on the source MIDI, then freeze on an actual hit.
        long time=0;
        for(int i=0;i<Math.min(90,chart.notes.size());i++){
            RhythmEngine.Note note=chart.notes.get(i);time=3000+note.at;
            engine.input(0,time);engine.input(1L<<note.pitch,time);
        }
        for(int[] size:new int[][]{{344,600},{784,260},{304,420}}){
            BufferedImage image=new BufferedImage(size[0]*2,size[1]*2,BufferedImage.TYPE_INT_ARGB);Graphics2D g=image.createGraphics();g.scale(2,2);
            RhythmStage.draw(new RenderRhythmStage(g),size[0],size[1],chart,engine,time,1,1L<<chart.notes.get(89).pitch,false);g.dispose();
            ImageIO.write(image,"png",out.resolve("stage-"+size[0]+"x"+size[1]+".png").toFile());
        }
        System.out.println("Shared renderer previews written; Android widget layout/device rendering not covered.");
    }
}
