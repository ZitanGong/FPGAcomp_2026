package com.zitan.fpga.matrix;

import android.content.Context;
import android.graphics.*;
import android.view.View;

/** Original geometric song identifiers, not reproductions of commercial album covers. */
final class RhythmArtwork extends View {
    private final Paint p=new Paint(Paint.ANTI_ALIAS_FLAG);private final String title;
    RhythmArtwork(Context context,String name){super(context);title=name;setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO);}
    static String artist(String title){if(title.equals("Towards the Light"))return "Jacoo";if(title.equals("One Last Kiss"))return "宇多田光";if(title.equals("小星星")||title.equals("欢乐颂"))return "入门练习";return "数字曲谱";}
    protected void onDraw(Canvas c){
        float w=getWidth(),h=getHeight();boolean light=title.equals("Towards the Light");int color=light?RhythmStage.CYAN:RhythmStage.VIOLET;
        p.setShader(new LinearGradient(0,0,w,h,light?0xff153e54:0xff3c2858,RhythmStage.NIGHT,Shader.TileMode.CLAMP));c.drawRoundRect(0,0,w,h,10,10,p);p.setShader(null);
        c.save();c.clipRect(0,0,w,h);p.setStyle(Paint.Style.STROKE);p.setStrokeWidth(w*.012f);
        if(light){for(int i=0;i<6;i++){p.setColor(RhythmStage.alpha(color,180-i*23));c.drawCircle(w*.75f,h*.24f,w*(.12f+i*.13f),p);}p.setStrokeWidth(w*.018f);p.setColor(color);c.drawLine(w*.18f,h*.8f,w*.79f,h*.18f,p);}
        else{for(int i=0;i<5;i++){p.setColor(RhythmStage.alpha(color,185-i*24));c.drawOval(w*(.15f-i*.04f),h*(.13f+i*.08f),w*(.85f+i*.04f),h*(.7f+i*.08f),p);}p.setStyle(Paint.Style.FILL);p.setColor(RhythmStage.WHITE);c.drawCircle(w*.7f,h*.28f,w*.035f,p);}
        p.setStyle(Paint.Style.FILL);c.restore();
    }
}
