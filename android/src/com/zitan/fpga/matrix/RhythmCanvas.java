package com.zitan.fpga.matrix;

import android.graphics.*;

/** Android Canvas adapter; the stage renderer itself is also used for PNG visual review. */
final class RhythmCanvas implements RhythmStage.Ink {
    private Canvas canvas;private final Paint p=new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Typeface regular=Typeface.create("sans-serif",0),bold=Typeface.create("sans-serif-medium",0);
    void attach(Canvas value){canvas=value;}
    private void color(int value){p.setShader(null);p.setColor(value);p.setStyle(Paint.Style.FILL);}
    public void box(float x,float y,float w,float h,float radius,int color){color(color);canvas.drawRoundRect(x,y,x+w,y+h,radius,radius,p);}
    public void fade(float x,float y,float w,float h,int top,int bottom){if(h<=0)return;color(-1);p.setShader(new LinearGradient(x,y,x,y+h,top,bottom,Shader.TileMode.CLAMP));canvas.drawRect(x,y,x+w,y+h,p);p.setShader(null);}
    public void line(float x,float y,float xx,float yy,float width,int color){color(color);p.setStrokeWidth(width);canvas.drawLine(x,y,xx,yy,p);}
    public void text(String text,float x,float baseline,float size,int color,boolean strong){color(color);p.setTextSize(size);p.setTypeface(strong?bold:regular);p.setTextAlign(Paint.Align.CENTER);canvas.drawText(text,x,baseline,p);}
    public void circle(float x,float y,float radius,int color){color(color);canvas.drawCircle(x,y,radius,p);}
}
