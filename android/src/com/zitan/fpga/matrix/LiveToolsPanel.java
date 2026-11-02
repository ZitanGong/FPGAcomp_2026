package com.zitan.fpga.matrix;
import android.app.Activity;
import android.app.Dialog;
import android.graphics.*;
import android.graphics.drawable.GradientDrawable;
import android.view.*;
import android.widget.*;
import java.util.function.*;
/** Native controls and real PCM phase portrait, sharing the console's state. */
public final class LiveToolsPanel extends LinearLayout {
 private final Activity activity;private final LiveToolsState state;private final BooleanSupplier connected;private final LongSupplier clock;
 private Portrait largePlot;private Dialog largeDialog;private Spinner gain;private int displaySize;
 private final TextView status,audioStatus;private final Button[] starts=new Button[3];private final Button stop;private final Portrait plot;
 private int dp(float n){return Math.round(n*getResources().getDisplayMetrics().density);}
 private TextView label(String text,int size,int color){TextView v=new TextView(activity);v.setText(text);v.setTextSize(size);v.setTextColor(color);v.setPadding(0,dp(5),0,dp(5));return v;}
 public LiveToolsPanel(Activity a,LiveToolsState s,BooleanSupplier online,LongSupplier time,IntConsumer start,Runnable end){
  super(a);activity=a;state=s;connected=online;clock=time;setOrientation(VERTICAL);setPadding(dp(16),dp(14),dp(16),dp(16));
  GradientDrawable bg=new GradientDrawable();bg.setColor(0xfff6f8fc);bg.setCornerRadius(dp(16));setBackground(bg);
  addView(label("实时李萨如",26,0xff283858));
  LinearLayout tools=new LinearLayout(a);tools.setGravity(Gravity.CENTER_VERTICAL);gain=new Spinner(a);
  gain.setAdapter(new ArrayAdapter<String>(a,android.R.layout.simple_spinner_dropdown_item,new String[]{"自动铺满","原始大小","2 倍显示","4 倍显示","8 倍显示"}));
  gain.setContentDescription("李萨如显示大小");gain.setMinimumHeight(dp(48));gain.setOnItemSelectedListener(new AdapterView.OnItemSelectedListener(){public void onNothingSelected(AdapterView<?> p){}public void onItemSelected(AdapterView<?> p,View v,int n,long id){displaySize=n;invalidatePlots();}});
  tools.addView(gain,new LinearLayout.LayoutParams(0,dp(48),1));Button expand=new Button(a);expand.setText("放大观看");expand.setAllCaps(false);expand.setOnClickListener(v->showLarge());tools.addView(expand);addView(tools);
  plot=new Portrait(a);int height=Math.max(300,Math.min(480,(int)(getResources().getDisplayMetrics().heightPixels/getResources().getDisplayMetrics().density*.52)));
  addView(plot,new LinearLayout.LayoutParams(-1,dp(height)));audioStatus=label("等待板卡音频",13,0xff536580);addView(audioStatus);
  addView(label("显示缩放不改变声音",12,0xff536580));
  addView(label("全键测试",18,0xff283858));addView(label("所有键同时发声 5 秒，音量最高设为 2，测试后不自动恢复。",12,0xff536580));
  LinearLayout row=new LinearLayout(a);row.setOrientation(HORIZONTAL);
  String[] names={"3×7 · 21键","4×7 · 28键","5×7 · 35键"};int[] modes={3,2,1};
  for(int i=0;i<3;i++){final int mode=modes[i];Button b=new Button(a);b.setText(names[i]);b.setTextSize(12);b.setAllCaps(false);b.setMinHeight(dp(48));b.setOnClickListener(v->start.accept(mode));starts[i]=b;
   LinearLayout.LayoutParams lp=new LinearLayout.LayoutParams(0,-2,1);if(i>0)lp.leftMargin=dp(6);row.addView(b,lp);}
  addView(row);stop=new Button(a);stop.setText("停止全键测试");stop.setAllCaps(false);stop.setOnClickListener(v->end.run());addView(stop);
  status=label("连接 44 版板卡后使用",13,0xff536580);status.setAccessibilityLiveRegion(View.ACCESSIBILITY_LIVE_REGION_POLITE);addView(status);
  refresh();
 }
 public void refresh(){long now=clock.getAsLong();boolean online=connected.getAsBoolean(),cap=online&&state.capable(now);for(Button b:starts)b.setEnabled(cap);stop.setEnabled(online);
  status.setText(!online?"连接 44 版板卡后使用":!cap?"等待新版固件能力回读":state.mode==0?"全键测试就绪":state.count+" 键同时发声 · 剩余约 "+((state.remaining+999)/1000)+" 秒");
  audioStatus.setText(online&&state.xyAt>0&&now-state.xyAt<=1500?"实时音频 · 8 Hz":state.xyAt>0?"音频数据已过期":"等待板卡音频");invalidatePlots();
 }
 private void invalidatePlots(){if(plot!=null)plot.invalidate();if(largePlot!=null)largePlot.invalidate();}
 @Override protected void onDetachedFromWindow(){if(largeDialog!=null)largeDialog.dismiss();super.onDetachedFromWindow();}
 private void showLarge(){if(largeDialog!=null&&largeDialog.isShowing())return;Dialog dialog=new Dialog(activity,android.R.style.Theme_Material_Light_NoActionBar);largeDialog=dialog;LinearLayout box=new LinearLayout(activity);box.setOrientation(VERTICAL);box.setPadding(dp(18),dp(18),dp(18),dp(12));box.setBackgroundColor(0xff242e65);
  LinearLayout bar=new LinearLayout(activity);bar.setGravity(Gravity.CENTER_VERTICAL);TextView title=label("实时李萨如",22,0xffeef4ff);bar.addView(title,new LinearLayout.LayoutParams(0,-2,1));Button close=new Button(activity);close.setText("返回演奏");close.setAllCaps(false);close.setOnClickListener(v->dialog.dismiss());bar.addView(close);box.addView(bar);
  Spinner select=new Spinner(activity);select.setAdapter(new ArrayAdapter<String>(activity,android.R.layout.simple_spinner_dropdown_item,new String[]{"自动铺满","原始大小","2 倍显示","4 倍显示","8 倍显示"}));select.setBackgroundColor(0xfff6f8fc);select.setMinimumHeight(dp(48));select.setSelection(displaySize);select.setContentDescription("放大视图显示大小");select.setOnItemSelectedListener(new AdapterView.OnItemSelectedListener(){public void onNothingSelected(AdapterView<?> p){}public void onItemSelected(AdapterView<?> p,View v,int n,long id){displaySize=n;gain.setSelection(n);invalidatePlots();}});box.addView(select);
  largePlot=new Portrait(activity);box.addView(largePlot,new LinearLayout.LayoutParams(-1,0,1));box.addView(label("板卡实际音频 · 显示缩放不改变声音",12,0xffc5d0ed));dialog.setContentView(box);dialog.setOnDismissListener(d->{largePlot=null;largeDialog=null;});dialog.show();dialog.getWindow().setLayout(-1,-1);
 }
 private final class Portrait extends View{
  final Paint p=new Paint(Paint.ANTI_ALIAS_FLAG);final Path path=new Path();Portrait(Activity a){super(a);setContentDescription("板卡实际音频的实时李萨如轨迹");}
  protected void onDraw(Canvas c){float w=getWidth(),h=getHeight();c.drawColor(0xff242e65);p.setStyle(Paint.Style.STROKE);p.setStrokeWidth(dp(1));p.setColor(0xff3a477c);c.drawLine(w/2,12,w/2,h-12,p);c.drawLine(12,h/2,w-12,h/2,p);
   if(!connected.getAsBoolean()||state.points==null||clock.getAsLong()-state.xyAt>1500){p.setStyle(Paint.Style.FILL);p.setColor(0xffccd7f1);p.setTextSize(dp(14));p.setTextAlign(Paint.Align.CENTER);c.drawText("等待板卡音频",w/2,h/2+dp(5),p);return;}
   float peak=0;for(byte value:state.points)peak=Math.max(peak,Math.abs((value&255)-128));
   float factor=displaySize==0?(peak<2?1:Math.max(1,Math.min(8,112/peak))):new float[]{1,1,2,4,8}[displaySize];
   c.save();c.clipRect(dp(8),dp(8),w-dp(8),h-dp(8));path.reset();float x=0,y=0;for(int i=0;i<64;i++){x=w/2+((state.points[i*2]&255)-128)*factor/128f*(w*.46f);y=h/2+((state.points[i*2+1]&255)-128)*factor/128f*(h*.44f);if(i==0)path.moveTo(x,y);else path.lineTo(x,y);}
   p.setColor(0xff80e4db);p.setStrokeWidth(dp(1.4f));c.drawPath(path,p);p.setStyle(Paint.Style.FILL);c.drawCircle(x,y,dp(2),p);c.restore();
  }
 }
}
