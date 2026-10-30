package com.zitan.fpga.matrix;

import android.app.*;
import android.content.*;
import android.graphics.*;
import android.graphics.drawable.GradientDrawable;
import android.os.*;
import android.view.*;
import android.widget.*;
import java.util.*;

/** Native full-screen practice controller. FPGA synthesizes notes; the phone judges arrival times. */
final class RhythmScreen {
    interface Host {
        boolean connected();boolean ready(long after);long keys();
        void prepare();void gate(long mask);void connect();void exit();
    }
    private final Activity activity;private final Host host;private final RhythmEngine.Chart song;
    private final android.content.SharedPreferences prefs;private final Handler handler=new Handler(Looper.getMainLooper());
    private LinearLayout root;private TextView stats;private Button play;private LaneView lanes;
    private FrameLayout field;private ScrollView overlay;private int overlayState=-1;private boolean landscape;
    private final ArrayList<Button> keys=new ArrayList<>();
    private RhythmEngine engine;private RhythmEngine.Chart preview;private boolean phone=true,easy=true,superEasy,waiting,finished,closed,boardSound;
    private boolean matrix=true;private final int[] keyLevels=new int[35];private int melodyCutoff=17;private double speed=1;private int offset;private long waitingAt,latestTime,lastKeepalive,lastLabels;
    private long phoneMask;private String interruption="";
    private Context dialogContext(){return new android.view.ContextThemeWrapper(activity,android.R.style.Theme_Material_Dialog_Alert);}
    private final Map<Integer,Integer> touches=new HashMap<>();
    private final Runnable frame=new Runnable(){public void run(){if(closed)return;update();handler.postDelayed(this,16);}};
    RhythmScreen(Activity a,Host h,RhythmEngine.Chart chart){activity=a;host=h;song=chart;prefs=a.getSharedPreferences("rhythm-practice",0);offset=prefs.getInt("offset",80);phone=!host.connected();preview=song.arrange(easy,phone&&!matrix);handler.post(frame);}
    private int dp(float n){return Math.round(n*activity.getResources().getDisplayMetrics().density);}
    private long now(){return SystemClock.elapsedRealtime();}
    private TextView text(String value,int size,int color){TextView t=new TextView(activity);t.setText(value);t.setTextSize(size);t.setTextColor(color);t.setIncludeFontPadding(false);return t;}
    private GradientDrawable background(int color,int radius){GradientDrawable d=new GradientDrawable();d.setColor(color);d.setCornerRadius(dp(radius));return d;}
    private Button button(String title,Runnable action){Button b=new Button(activity);b.setText(title);b.setTextSize(13);b.setAllCaps(false);b.setTypeface(Typeface.create("sans-serif-medium",0));b.setMinWidth(0);b.setMinimumWidth(0);b.setMinHeight(dp(48));b.setMinimumHeight(dp(48));b.setSingleLine();b.setPadding(dp(12),0,dp(12),0);b.setTextColor(RhythmStage.WHITE);b.setStateListAnimator(null);b.setBackground(new android.graphics.drawable.RippleDrawable(android.content.res.ColorStateList.valueOf(0x3370e6ff),background(RhythmStage.PANEL,10),null));b.setOnClickListener(v->action.run());return b;}
    View view(){
        landscape=activity.getResources().getConfiguration().orientation==android.content.res.Configuration.ORIENTATION_LANDSCAPE;
        if(root==null)root=new LinearLayout(activity);else root.removeAllViews();root.setOrientation(LinearLayout.VERTICAL);root.setPadding(0,0,0,0);root.setBackgroundColor(RhythmStage.NIGHT);
        LinearLayout bar=new LinearLayout(activity);bar.setGravity(Gravity.CENTER_VERTICAL);Button back=button("返回",this::exit);back.setMinHeight(dp(36));back.setMinimumHeight(dp(36));bar.addView(back);
        if(Build.VERSION.SDK_INT>=28&&activity.getWindow().getDecorView().getRootWindowInsets()!=null){DisplayCutout cut=activity.getWindow().getDecorView().getRootWindowInsets().getDisplayCutout();if(cut!=null)bar.setPadding(cut.getSafeInsetLeft(),0,cut.getSafeInsetRight(),0);}
        TextView title=text(song.title,16,RhythmStage.WHITE);title.setTypeface(Typeface.create("sans-serif-medium",0));title.setSingleLine();title.setEllipsize(android.text.TextUtils.TruncateAt.END);title.setPadding(dp(12),0,dp(8),0);bar.addView(title,new LinearLayout.LayoutParams(0,-2,1));
        stats=text("",14,RhythmStage.WHITE);stats.setFontFeatureSettings("tnum");stats.setGravity(Gravity.CENTER_VERTICAL);stats.setSingleLine();stats.setPadding(dp(8),0,dp(12),0);
        if(landscape)bar.addView(stats);play=button("开始",this::playPause);play.setMinHeight(dp(36));play.setMinimumHeight(dp(36));bar.addView(play);root.addView(bar,new LinearLayout.LayoutParams(-1,dp(36)));
        if(!landscape)root.addView(stats,new LinearLayout.LayoutParams(-1,dp(20)));
        LinearLayout body=new LinearLayout(activity);body.setOrientation(matrix&&landscape?LinearLayout.HORIZONTAL:LinearLayout.VERTICAL);root.addView(body,new LinearLayout.LayoutParams(-1,0,1));
        field=new FrameLayout(activity);lanes=new LaneView();field.addView(lanes,new FrameLayout.LayoutParams(-1,-1));body.addView(field,matrix&&landscape?new LinearLayout.LayoutParams(0,-1,1):new LinearLayout.LayoutParams(-1,0,1));overlay=null;overlayState=-1;
        LinearLayout keyboard=new LinearLayout(activity);keyboard.setOrientation(LinearLayout.VERTICAL);keyboard.setMotionEventSplittingEnabled(true);keys.clear();Arrays.fill(keyLevels,-1);
        int rows=matrix?5:1;String[] names={"C","D","E","F","G","A","B"};
        for(int row=0;row<rows;row++){LinearLayout keyRow=new LinearLayout(activity);keyRow.setMotionEventSplittingEnabled(true);
            for(int col=0;col<7;col++){final int keyIndex=matrix?(4-row)*7+col:col;
                Button key=button(matrix?InstrumentProtocol.note(keyIndex):names[col],()->{if(canTouch()){pressLane(keyIndex);handler.postDelayed(()->{if(!closed)releaseLane(keyIndex);},180);}});
                key.setTag(keyIndex);key.setPadding(0,0,0,0);key.setMinHeight(0);key.setMinimumHeight(0);key.setTextSize(matrix?13:16);key.setBackground(keyBackground(false));key.setContentDescription(matrix?InstrumentProtocol.note(keyIndex)+"，固定音高琴键":names[col]+" 音轨，自动八度");
                key.setOnTouchListener((v,e)->{if(!canTouch())return true;if(e.getActionMasked()==MotionEvent.ACTION_DOWN){pressLane(keyIndex);v.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP);return true;}if(e.getActionMasked()==MotionEvent.ACTION_UP||e.getActionMasked()==MotionEvent.ACTION_CANCEL){releaseLane(keyIndex);return true;}return true;});
                LinearLayout.LayoutParams lp=new LinearLayout.LayoutParams(0,-1,1);lp.setMargins(dp(2),dp(2),dp(2),dp(2));keyRow.addView(key,lp);keys.add(key);
            }keyboard.addView(keyRow,new LinearLayout.LayoutParams(-1,0,1));
        }
        if(matrix&&landscape)body.addView(keyboard,new LinearLayout.LayoutParams(0,-1,1.2f));
        else body.addView(keyboard,new LinearLayout.LayoutParams(-1,dp(matrix?260:landscape?48:64)));
        root.setKeepScreenOn(engine!=null&&!engine.paused()&&!finished);updateLabels();return root;
    }
    private static int blend(int a,int b,float f){return Color.rgb(Math.round(Color.red(a)+(Color.red(b)-Color.red(a))*f),Math.round(Color.green(a)+(Color.green(b)-Color.green(a))*f),Math.round(Color.blue(a)+(Color.blue(b)-Color.blue(a))*f));}
    private void keyLights(long held){
        float[] lights=engine==null||engine.paused()||finished?new float[35]:engine.guidance(latestTime);
        for(Button key:keys){int k=(Integer)key.getTag(),pitch=matrix?k:engine==null?14+k:engine.pitchForLane(k,latestTime);boolean down=matrix?(held&(1L<<pitch))!=0:false;
            if(!matrix)for(int o=0;o<5;o++)down|=(held&(1L<<(o*7+k)))!=0;
            int level=down?22:Math.round(lights[pitch]*20);if(keyLevels[k]!=level){keyLevels[k]=level;GradientDrawable bg=(GradientDrawable)key.getBackground();float f=Math.min(1,level/20f);bg.setColors(new int[]{blend(0xff1d304c,0xff70e6ff,f),blend(RhythmStage.PANEL,0xff388fa6,f)});bg.setStroke(dp(level>=19?2:1),level>0?blend(0xff2b405d,RhythmStage.WHITE,f):0xff2b405d);key.setTextColor(level>=12?RhythmStage.NIGHT:RhythmStage.WHITE);key.setSelected(down);}
            if(!matrix)key.setText(InstrumentProtocol.note(pitch));key.setEnabled(phone);
        }
    }
    private GradientDrawable keyBackground(boolean down){GradientDrawable d=new GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM,new int[]{down?0xff337b99:0xff1d304c,down?0xff194861:RhythmStage.PANEL});d.setCornerRadius(dp(7));d.setStroke(dp(1),down?RhythmStage.CYAN:0xff2b405d);return d;}
    private void panelText(LinearLayout panel,String value,int size,int color){TextView t=text(value,size,color);t.setGravity(Gravity.CENTER);t.setPadding(0,dp(4),0,dp(4));panel.addView(t,new LinearLayout.LayoutParams(-1,-2));}
    private void updateOverlay(){
        int state=waiting?1:finished?4:engine==null?0:engine.paused()?2:3;
        if(state==overlayState)return;overlayState=state;if(overlay!=null){field.removeView(overlay);overlay=null;}if(state==3)return;
        overlay=new ScrollView(activity){protected void onMeasure(int width,int height){super.onMeasure(View.MeasureSpec.makeMeasureSpec(Math.min(dp(340),View.MeasureSpec.getSize(width)),View.MeasureSpec.EXACTLY),height);}};overlay.setFillViewport(false);overlay.setVerticalScrollBarEnabled(false);overlay.setBackground(background(0xf5111d32,18));overlay.setClickable(true);
        LinearLayout panel=new LinearLayout(activity);panel.setOrientation(LinearLayout.VERTICAL);panel.setPadding(dp(20),dp(landscape?10:20),dp(20),dp(landscape?10:20));
        if(state==4){
            panelText(panel,engine.rank(),landscape?32:52,RhythmStage.CYAN);
            panelText(panel,String.format(Locale.ROOT,"%06d",engine.score()),28,RhythmStage.WHITE);
            panelText(panel,"准确率 "+engine.accuracy()+"%     最高连击 "+engine.best,13,RhythmStage.MUTED);
            if(!landscape)panelText(panel,"Perfect "+engine.perfect+"    Good "+engine.good+"    OK "+engine.ok+"\nMiss "+engine.miss+"    错音 "+engine.wrong,12,RhythmStage.MUTED);
        }else{
            panelText(panel,state==1?"连接舞台":state==2?"已暂停":song.title,landscape?20:24,RhythmStage.WHITE);
            panelText(panel,state==1?"等待乐器就绪，请松开全部琴键":state==2?interruption:RhythmArtwork.artist(song.title),13,RhythmStage.MUTED);
            if(!landscape)panelText(panel,song.bpm+" BPM     "+(superEasy?"超简":easy?"入门":"标准")+"     "+Math.round(speed*100)+"% 速度",13,RhythmStage.CYAN);
            panelText(panel,phone?(host.connected()?(matrix?"35 键固定音高  /  FPGA 发声":"七轨自动八度  /  FPGA 发声"):(matrix?"35 键固定音高  /  离线静音":"七轨自动八度  /  离线静音")):"实体琴  /  蓝牙回读评分",12,RhythmStage.MUTED);
        }
        LinearLayout actions=new LinearLayout(activity);actions.setPadding(0,dp(12),0,0);
        Button options=button(state==4?"返回曲库":"设置",state==4?()->host.exit():this::settings);actions.addView(options,new LinearLayout.LayoutParams(0,dp(48),1));
        Button start=button(state==4?"再来一次":state==2?"继续":state==1?"取消":"开始",this::playPause);start.setTextColor(RhythmStage.NIGHT);start.setBackground(background(RhythmStage.CYAN,10));LinearLayout.LayoutParams lp=new LinearLayout.LayoutParams(0,dp(48),1);lp.leftMargin=dp(10);actions.addView(start,lp);panel.addView(actions);
        if(state==0&&!landscape)panelText(panel,"音符到达亮线时，按下对应琴键",12,RhythmStage.MUTED);
        if(state==4){Button detail=button("判定详情",()->new AlertDialog.Builder(dialogContext()).setTitle("本轮判定").setMessage("Perfect "+engine.perfect+"\nGood "+engine.good+"\nOK "+engine.ok+"\nMiss "+engine.miss+"\n错音 "+engine.wrong+"\n\n"+(phone?(matrix?"35 键完整音高成绩":"手机七轨练习成绩"):"蓝牙到达时间评分，非 FPGA 本地判定")).setPositiveButton("关闭",null).show());panel.addView(detail);}
        overlay.addView(panel);FrameLayout.LayoutParams bounds=new FrameLayout.LayoutParams(-1,-2,Gravity.CENTER);bounds.leftMargin=dp(8);bounds.rightMargin=dp(8);field.addView(overlay,bounds);
    }
    private String profile(){return song.id+"/"+(phone?(matrix?"matrix35":"phone"):"board")+"/"+(superEasy?"melody"+melodyCutoff:easy?"easy":"full")+"/"+speed+"/"+(phone?0:offset);}
    private void updateLabels(){if(stats==null)return;
        if(engine==null)stats.setText(song.bpm+" BPM        最佳 "+String.format(Locale.ROOT,"%06d",prefs.getInt(profile(),0)));
        else stats.setText(String.format(Locale.ROOT,"%06d 分        %d%% 准确率",engine.score(),engine.accuracy()));
        play.setText(waiting?"取消":engine==null||finished?"开始":engine.paused()?"继续":"暂停");updateOverlay();
    }
    private void playPause(){
        if(waiting){waiting=false;release();updateLabels();return;}
        if(engine==null||finished){start();return;}
        if(!engine.paused()){pause("已暂停");return;}
        if((!phone||boardSound)&&!host.ready(0)){new AlertDialog.Builder(dialogContext()).setTitle("乐器尚未就绪").setMessage("恢复连接后可继续；如果板卡已切换到其他演奏模式，请重新开始本轮。").setNegativeButton("取消",null).setPositiveButton(host.connected()?"重新开始":"连接乐器",(d,w)->{if(host.connected())start();else host.connect();}).show();return;}
        if(!phone&&host.keys()!=0){toast("先松开实体琴键，再继续");return;}
        interruption="";engine.resume(now(),phone?0:host.keys());root.setKeepScreenOn(true);lanes.requestFocus();updateLabels();
    }
    private void start(){
        release();finished=false;interruption="";boardSound=host.connected();engine=null;
        if(!phone&&!boardSound){toast("实体琴模式需要连接乐器；可在设置切换手机练习");updateLabels();return;}
        if(boardSound){waiting=true;waitingAt=now();host.prepare();}else begin();updateLabels();
    }
    private void begin(){waiting=false;engine=new RhythmEngine(preview,speed,phone?0:offset);engine.start(now(),phone?0:host.keys());root.setKeepScreenOn(true);lanes.requestFocus();updateLabels();}
    private void update(){
        long time=now();latestTime=time;
        if(waiting){if(host.ready(waitingAt)&&host.keys()==0)begin();else if(time-waitingAt>5000){waiting=false;interruption="";toast("板卡未就绪：请检查连接并松开全部琴键");updateLabels();}}
        if(engine!=null&&!engine.paused()&&!finished){
            if((!phone||boardSound)&&!host.ready(0)){pause("连接或演奏状态变化 · 本轮已暂停");}
            else{engine.advance(time);if(engine.finished(time)){finish();}else if(phoneMask!=0&&boardSound&&time-lastKeepalive>=100){host.gate(phoneMask);lastKeepalive=time;}}
        }
        if(time-lastLabels>=100){lastLabels=time;updateLabels();}if(lanes!=null)lanes.invalidate();
    }
    void boardFrame(){if(!phone&&engine!=null&&!engine.paused()&&!finished&&host.ready(0))engine.input(host.keys(),now());}
    void unavailable(){waiting=false;pause("蓝牙连接中断 · 本轮已暂停");}
    void pause(String reason){if(engine!=null&&!finished){engine.pause(now());interruption=reason;}waiting=false;release();if(root!=null)root.setKeepScreenOn(false);updateLabels();}
    private void release(){touches.clear();phoneMask=0;if(boardSound)host.gate(0);if(engine!=null&&phone)engine.baseline(0);}
    private void touchMask(){long mask=0;for(int pitch:touches.values())mask|=1L<<pitch;phoneMask=mask;if(engine!=null)engine.input(mask,now());if(boardSound){host.gate(mask);lastKeepalive=now();}}
    private boolean canTouch(){return phone&&engine!=null&&!engine.paused()&&!waiting&&!finished;}
    private void pressLane(int lane){if(canTouch()){touches.put(200+lane,matrix?lane:engine.pitchForLane(lane,now()));touchMask();}}
    private void releaseLane(int lane){touches.remove(200+lane);touchMask();}
    private void finish(){finished=true;release();root.setKeepScreenOn(false);prefs.edit().putInt(profile(),Math.max(prefs.getInt(profile(),0),engine.score())).apply();updateLabels();}
    void exit(){if(engine!=null&&!finished||waiting){pause("已暂停");new AlertDialog.Builder(dialogContext()).setTitle("结束本轮练习？").setMessage("未完成的本轮不会计入最高分。").setNegativeButton("留下",null).setPositiveButton("返回曲库",(d,w)->host.exit()).show();}else host.exit();}
    private void settings(){pause("设置中 · 本轮已暂停");LinearLayout form=new LinearLayout(activity);form.setOrientation(LinearLayout.VERTICAL);form.setPadding(dp(22),dp(8),dp(22),dp(8));
        Spinner input=spinner(form,"演奏方式",new String[]{"手机触屏","实体琴 · 完整音高匹配"},phone?0:1);
        Spinner keyboardMode=spinner(form,"键盘",new String[]{"5 × 7 · 固定音高与渐亮指引","七轨 · 自动八度（原模式）"},matrix?0:1);
        Spinner difficulty=spinner(form,"谱面",new String[]{"入门 · 单音、减少密集音","标准 · 和弦与完整节奏","超简 · 仅高音主旋律"},superEasy?2:easy?0:1);
        String[] cutoffs=new String[35];for(int i=0;i<35;i++)cutoffs[i]="第 "+(i+1)+" 键 "+InstrumentProtocol.note(i)+" 及以上";Spinner cutoff=spinner(form,"主旋律音高分界（不是人声识别）",cutoffs,melodyCutoff);
        Spinner tempo=spinner(form,"练习速度",new String[]{"50%","75%","100%","125%"},speed==.5?0:speed==.75?1:speed==1?2:3);
        TextView offsetLabel=text("实体琴到达补偿："+offset+" ms",14,RhythmStage.WHITE);form.addView(offsetLabel);SeekBar seek=new SeekBar(dialogContext());seek.setMax(750);seek.setProgress(offset+250);form.addView(seek,new LinearLayout.LayoutParams(-1,dp(48)));
        seek.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener(){public void onStartTrackingTouch(SeekBar b){}public void onStopTrackingTouch(SeekBar b){}public void onProgressChanged(SeekBar b,int p,boolean user){offsetLabel.setText("实体琴到达补偿："+(p-250)+" ms");}});
        form.addView(text("固定延迟可补偿，无线抖动无法消除。长条仅提示音长，按起音评分；35 键模式按完整音高判定；越接近起音，键越亮，到亮线时按键。七轨为旧版自动八度。",12,RhythmStage.MUTED));
        ScrollView scroll=new ScrollView(activity);scroll.addView(form);
        new AlertDialog.Builder(dialogContext()).setTitle("练习设置").setView(scroll).setNegativeButton("取消",null).setPositiveButton("保存并重置",(d,w)->{
            boolean nextMatrix=keyboardMode.getSelectedItemPosition()==0,nextPhone=input.getSelectedItemPosition()==0,nextEasy=difficulty.getSelectedItemPosition()==0,nextSuper=difficulty.getSelectedItemPosition()==2;int nextCut=cutoff.getSelectedItemPosition();RhythmEngine.Chart selected;try{selected=nextSuper?song.melody(nextCut,true).arrange(false,nextPhone&&!nextMatrix):song.arrange(nextEasy,nextPhone&&!nextMatrix);}catch(IllegalArgumentException e){toast(e.getMessage());return;}
            phone=nextPhone;matrix=nextMatrix;easy=nextEasy;superEasy=nextSuper;melodyCutoff=nextCut;speed=new double[]{.5,.75,1,1.25}[tempo.getSelectedItemPosition()];offset=seek.getProgress()-250;prefs.edit().putInt("offset",offset).apply();release();engine=null;preview=selected;finished=false;boardSound=false;interruption="";overlayState=-1;view();
        }).show();
    }
    private Spinner spinner(LinearLayout parent,String label,String[] values,int index){TextView t=text(label,14,RhythmStage.WHITE);parent.addView(t);Spinner s=new Spinner(dialogContext());ArrayAdapter<String> adapter=new ArrayAdapter<>(dialogContext(),android.R.layout.simple_spinner_dropdown_item,values);s.setAdapter(adapter);s.setSelection(index);parent.addView(s,new LinearLayout.LayoutParams(-1,dp(48)));return s;}
    private void toast(String value){Toast.makeText(activity,value,Toast.LENGTH_SHORT).show();}
    void close(){closed=true;handler.removeCallbacksAndMessages(null);release();if(root!=null)root.setKeepScreenOn(false);}
    private final class LaneView extends View {
        private final RhythmCanvas ink=new RhythmCanvas();
        LaneView(){super(activity);setContentDescription("七轨下落谱面，音符到达底部亮线时按对应琴键；上方可暂停");setFocusable(true);}
        protected void onDraw(Canvas c){
            super.onDraw(c);float density=getResources().getDisplayMetrics().density;c.save();c.scale(density,density);ink.attach(c);
            long held=phone?phoneMask:host.keys();RhythmStage.draw(ink,getWidth()/density,getHeight()/density,engine==null?preview:engine.chart,engine,latestTime,speed,held,engine==null||waiting||finished||engine.paused());c.restore();
            keyLights(held);
        }
        public boolean onKeyDown(int key,KeyEvent e){int lane=keyLane(key);if(phone&&!matrix&&lane>=0&&engine!=null&&!engine.paused()&&!finished){if(e.getRepeatCount()==0){touches.put(100+lane,engine.pitchForLane(lane,now()));touchMask();}return true;}return super.onKeyDown(key,e);}
        public boolean onKeyUp(int key,KeyEvent e){int lane=keyLane(key);if(lane>=0){touches.remove(100+lane);touchMask();return true;}return super.onKeyUp(key,e);}
        private int keyLane(int key){int[] keys={KeyEvent.KEYCODE_A,KeyEvent.KEYCODE_S,KeyEvent.KEYCODE_D,KeyEvent.KEYCODE_F,KeyEvent.KEYCODE_G,KeyEvent.KEYCODE_H,KeyEvent.KEYCODE_J};for(int i=0;i<7;i++)if(keys[i]==key)return i;return -1;}
    }
}
