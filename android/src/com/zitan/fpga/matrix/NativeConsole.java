package com.zitan.fpga.matrix;

import android.app.*;
import android.content.*;
import android.content.res.ColorStateList;
import android.graphics.*;
import android.graphics.drawable.*;
import android.os.*;
import android.view.*;
import android.widget.*;
import org.json.*;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.util.*;

/** Phone-first Android Views UI. No WebView, web assets or phone audio engine. */
public final class NativeConsole {
    interface Transport { void scan(); void disconnect(); void send(byte[] packet); }
    static final int BG=0xfff4f5fa, INK=0xff24243c, MUTED=0xff656579, PURPLE=0xff6654c0,
        LILAC=0xffe9e4fb, STAGE=0xff292b46, WHITE=0xffffffff, TEAL=0xff267568, LINE=0xffdedeea, RED=0xffa6384f;
    static final String[] TIMBRES={"正弦","风琴","拨弦","钢琴"};
    static final String[] DESCRIPTIONS={"纯净的基音，细腻的音高变化","延续的和声，指尖轻揉的起伏","拨动琴弦，让每一次起音清晰","轻触与和弦，自然展开的余韵"};
    final Activity activity; final Transport transport; final LinearLayout root;
    private final Handler handler=new Handler(Looper.getMainLooper());
    private final android.content.SharedPreferences prefs;
    private InstrumentProtocol.State state=new InstrumentProtocol.State();
    private final InstrumentProtocol.Parser parser=new InstrumentProtocol.Parser(this::received);
    private LinearLayout content, navigation; private ScrollView scroll;
    private TextView connection, subtitle, liveLine, pendingText, voiceCount, activeNotes, fxReadback, rvReadback, envReadback, recordText, deviceSummary;
    private final ArrayList<Runnable> updates=new ArrayList<>();
    private final ArrayList<Button> pads=new ArrayList<>();
    private final Map<Integer,Integer> fingers=new HashMap<>();
    private final ArrayList<String> logs=new ArrayList<>();
    private final ArrayList<long[]> recording=new ArrayList<>();
    private boolean linked, foreground=true, destroyed, recordingOn, customKeys;
    private long requested, lastGate, lastRx, connectedAt, rxBytes, txBytes, recordStart, lastRecorded=-1, lastQuery;
    private boolean scoreTools,playbackLooping,melodyPlayback;private int melodyCutoff=17;
    private int page, soundTab, previewTimbre=3, shownLayout=1; private String deviceName="", message="选择板卡，开始你的演奏", pending="";
    private long pendingAt; private java.util.function.BooleanSupplier confirmation;
    private final int[] keyMap=new int[35];
    private int envA=5,envD=100,envS=65,envR=240,delayMs=100,delayFeedback=25,delayWet=20,rvWet=25,rvDecay=2,rvDamping=1;
    private boolean delayEnabled,rvEnabled,envDirty,fxDirty,rvDirty;
    private ArtView art, spectrumView;
    private EnvelopeEditor envelopeView;
    private Slider attackSlider,decaySlider,sustainSlider,releaseSlider;
    private JSONObject score; private String exportPayload, exportName;
    private RhythmScreen game;
    private List<RhythmEngine.Chart> rhythmCharts=new ArrayList<>();
    private String rhythmLoadError="";
    private final List<RhythmEngine.Chart> importedCharts=new ArrayList<>();
    private String rhythmImportTitle="";
    private ScorePlayer player;
    private final OfflinePracticeScreen offline;
    private final LiveToolsState liveTools=new LiveToolsState();
    private final RecordingScreen audioRecording;
    private LiveToolsPanel livePanel,liveDialogPanel;private AlertDialog liveDialog;private long lastLiveQuery,lastLiveSubscription;
    private boolean playbackWaiting,playbackResuming;
    private long playbackWaitAt,playbackSentAt,playbackMask=-1;
    private String playbackMessage="";
    private final Runnable playbackLoop=new Runnable(){public void run(){if(!destroyed&&foreground){advancePlayback();if(playbackWaiting||player!=null&&player.state==ScorePlayer.PLAYING)handler.postDelayed(this,20);}}};
    private final Runnable ticker=new Runnable(){public void run(){if(destroyed)return;tick();handler.postDelayed(this,100);}};
    NativeConsole(Activity a,Transport t){
        activity=a;transport=t;audioRecording=new RecordingScreen(a,this::send,()->linked);offline=new OfflinePracticeScreen(a,this::send,()->linked);prefs=a.getSharedPreferences("native-console",0);
        for(int n=0;n<35;n++)keyMap[n]=Math.max(0,Math.min(34,prefs.getInt("key"+n,n)));
        customKeys=prefs.getBoolean("customKeys",false);
        try{String saved=prefs.getString("score",null);if(saved!=null)score=validateScore(new JSONObject(saved));}catch(Exception ignored){}
        try{rhythmCharts=RhythmLibrary.load(a);}catch(Exception e){rhythmLoadError=e.getMessage()==null?"曲库读取失败":e.getMessage();}
        try{JSONArray saved=new JSONArray(prefs.getString("rhythm-charts","[]"));for(int i=0;i<saved.length();i++)importedCharts.add(RhythmLibrary.decode(saved.getJSONObject(i)));}catch(Exception e){rhythmLoadError="导入曲库缓存损坏，请重新导入曲谱";}
        root=column();root.setBackgroundColor(BG);
        root.setOnApplyWindowInsetsListener((v,in)->{
            int l=in.getSystemWindowInsetLeft(),topInset=in.getSystemWindowInsetTop(),r=in.getSystemWindowInsetRight(),b=in.getSystemWindowInsetBottom();
            if(Build.VERSION.SDK_INT>=28&&in.getDisplayCutout()!=null){DisplayCutout c=in.getDisplayCutout();l=Math.max(l,c.getSafeInsetLeft());topInset=Math.max(topInset,c.getSafeInsetTop());r=Math.max(r,c.getSafeInsetRight());b=Math.max(b,c.getSafeInsetBottom());}
            if(game!=null){v.setPadding(0,0,0,0);}else v.setPadding(l,topInset,r,b);return in;});
        a.getWindow().setStatusBarColor(BG);a.getWindow().setNavigationBarColor(WHITE);
        a.getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR|View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR);
        build();handler.post(ticker);
    }
    private int dp(float n){return Math.round(n*activity.getResources().getDisplayMetrics().density);}
    private long now(){return SystemClock.elapsedRealtime();}
    private boolean fresh(long stamp){return InstrumentProtocol.State.fresh(stamp,now());}
    private boolean usable(){return linked&&state.matrix&&(state.flags&1)!=0&&fresh(state.matrixAt);}
    private boolean fxUsable(){return usable()&&fresh(state.delayAt);}
    private boolean rvUsable(){return usable()&&fresh(state.reverbAt);}
    private int timbre(){return usable()?state.timbre:previewTimbre;}
    private LinearLayout column(){LinearLayout l=new LinearLayout(activity);l.setOrientation(LinearLayout.VERTICAL);return l;}
    private LinearLayout row(){LinearLayout l=new LinearLayout(activity);l.setOrientation(LinearLayout.HORIZONTAL);l.setGravity(Gravity.CENTER_VERTICAL);return l;}
    private GradientDrawable shape(int color,int radius){GradientDrawable d=new GradientDrawable();d.setColor(color);d.setCornerRadius(dp(radius));return d;}
    private TextView text(String value,int size,int color,boolean bold){if(page==2){if(color==INK)color=RhythmStage.WHITE;else if(color==MUTED)color=RhythmStage.MUTED;else if(color==PURPLE)color=RhythmStage.CYAN;}TextView v=new TextView(activity);v.setText(value);v.setTextSize(size);v.setTextColor(color);v.setFontFeatureSettings("tnum");v.setTypeface(Typeface.create(bold?"sans-serif-medium":"sans-serif",Typeface.NORMAL));v.setIncludeFontPadding(false);v.setLineSpacing(dp(3),1);return v;}
    private TextView label(String value){return text(value,13,MUTED,false);}
    private void add(LinearLayout parent,View child){parent.addView(child,new LinearLayout.LayoutParams(-1,-2));}
    private void space(LinearLayout l,int h){View v=new View(activity);l.addView(v,new LinearLayout.LayoutParams(1,dp(h)));}
    private void weighted(LinearLayout l,View v){l.addView(v,new LinearLayout.LayoutParams(0,-2,1));}
    private Button button(String title,boolean primary,Runnable action){
        Button b=new Button(activity);b.setText(title);b.setAllCaps(false);b.setTextSize(14);b.setTypeface(Typeface.create("sans-serif-medium",0));b.setTextColor(page==2?(primary?RhythmStage.NIGHT:RhythmStage.CYAN):primary?WHITE:PURPLE);
        b.setMinWidth(0);b.setMinimumWidth(0);b.setMinHeight(dp(50));b.setMinimumHeight(dp(50));b.setPadding(dp(14),dp(10),dp(14),dp(10));b.setStateListAnimator(null);
        b.setBackground(new RippleDrawable(ColorStateList.valueOf(0x227465c8),shape(page==2?(primary?RhythmStage.CYAN:0xff20314b):primary?PURPLE:LILAC,16),null));
        b.setOnClickListener(v->action.run());return b;
    }
    private void gated(Button b,java.util.function.BooleanSupplier enabled){updates.add(()->{boolean ok=enabled.getAsBoolean();b.setEnabled(ok);b.setAlpha(ok?1:.43f);});}
    private LinearLayout card(){LinearLayout l=column();l.setPadding(dp(20),dp(20),dp(20),dp(20));l.setBackground(shape(page==2?RhythmStage.PANEL:WHITE,24));return l;}
    private void cardToPage(LinearLayout c){add(content,c);space(content,16);}
    private void heading(LinearLayout c,String title,String hint){add(c,text(title,19,INK,true));if(!hint.isEmpty()){space(c,7);add(c,label(hint));}space(c,16);}
    private void section(String title,String hint){space(content,12);add(content,text(title,21,INK,true));space(content,6);add(content,label(hint));space(content,16);}
    private void changePage(int p){if(p!=page){if(player==null||player.state!=ScorePlayer.PLAYING)release();page=p;build();}}
    private void build(){
        if(liveDialog!=null)liveDialog.dismiss();
        updates.clear();pads.clear();connection=subtitle=pendingText=liveLine=voiceCount=activeNotes=fxReadback=rvReadback=envReadback=recordText=deviceSummary=null;art=spectrumView=null;envelopeView=null;livePanel=null;
        attackSlider=decaySlider=sustainSlider=releaseSlider=null;
        root.removeAllViews();root.setOrientation(LinearLayout.VERTICAL);root.setBackgroundColor(page==2||game!=null?RhythmStage.NIGHT:BG);
        if(game!=null){systemBars(true);root.addView(game.view(),new LinearLayout.LayoutParams(-1,-1));return;}
        boolean landscape=page==0&&activity.getResources().getConfiguration().orientation==android.content.res.Configuration.ORIENTATION_LANDSCAPE;
        systemBars(landscape);
        if(landscape){landscapePerformance();refresh();return;}
        LinearLayout header=row();header.setPadding(dp(20),dp(page==0?8:18),dp(18),dp(page==0?8:14));
        LinearLayout titles=column();add(titles,text(page==2?"音乐空间":"弦域",26,INK,true));space(titles,4);subtitle=label("高云 FPGA 交互乐器");add(titles,subtitle);weighted(header,titles);
        connection=label("");connection.setPadding(dp(13),dp(12),dp(13),dp(12));connection.setMinHeight(dp(48));connection.setGravity(Gravity.CENTER);connection.setBackground(new RippleDrawable(ColorStateList.valueOf(0x226654c0),shape(page==2?RhythmStage.PANEL:LILAC,24),null));connection.setOnClickListener(v->connectionDialog());header.addView(connection);add(root,header);
        scroll=new ScrollView(activity);scroll.setFillViewport(true);scroll.setClipToPadding(false);scroll.setVerticalScrollBarEnabled(false);
        content=column();content.setPadding(dp(20),dp(4),dp(20),dp(24));scroll.addView(content);root.addView(scroll,new LinearLayout.LayoutParams(-1,0,1));
        pendingText=label("");pendingText.setPadding(dp(12),dp(10),dp(12),dp(10));pendingText.setBackground(shape(LILAC,12));add(content,pendingText);
        if(page==0)performance();else if(page==1)sound();else if(page==2)scores();else device();
        if(page!=2&&player!=null){LinearLayout mini=row();mini.setPadding(dp(12),0,dp(12),0);weighted(mini,label(player.chart.title));Button stop=button("停止播放",false,this::stopPlayback);mini.addView(stop);add(root,mini);}
        navigation=row();navigation.setPadding(dp(10),dp(7),dp(10),dp(7));navigation.setBackgroundColor(page==2?RhythmStage.NIGHT:WHITE);
        String[] tabs={"演奏","音色","曲谱","设备"};
        for(int i=0;i<4;i++){
            final int target=i;LinearLayout tab=column();tab.setGravity(Gravity.CENTER);tab.setPadding(dp(4),dp(5),dp(4),dp(5));tab.setMinimumHeight(dp(58));
            Icon icon=new Icon(i,page==2?(page==i?RhythmStage.CYAN:RhythmStage.MUTED):page==i?PURPLE:MUTED);tab.addView(icon,new LinearLayout.LayoutParams(dp(25),dp(25)));space(tab,4);tab.addView(text(tabs[i],12,page==i?PURPLE:MUTED,page==i));
            tab.setBackground(new RippleDrawable(ColorStateList.valueOf(0x226654c0),shape(page==2?(page==i?RhythmStage.PANEL:RhythmStage.NIGHT):page==i?LILAC:WHITE,18),null));tab.setSelected(page==i);tab.setContentDescription(tabs[i]+(page==i?"，已选中":""));tab.setFocusable(true);tab.setOnClickListener(v->changePage(target));navigation.addView(tab,new LinearLayout.LayoutParams(0,-2,1));
        }add(root,navigation);refresh();
    }
    private void systemBars(boolean immersive){
        if(Build.VERSION.SDK_INT>=28){WindowManager.LayoutParams attrs=activity.getWindow().getAttributes();attrs.layoutInDisplayCutoutMode=immersive?(Build.VERSION.SDK_INT>=30?3:1):0;activity.getWindow().setAttributes(attrs);}

        boolean dark=page==2||game!=null;
        activity.getWindow().setStatusBarColor(dark?RhythmStage.NIGHT:BG);activity.getWindow().setNavigationBarColor(dark?RhythmStage.NIGHT:WHITE);
        int light=dark?0:View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR|View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR;
        activity.getWindow().getDecorView().setSystemUiVisibility(light|(immersive?View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY|View.SYSTEM_UI_FLAG_FULLSCREEN|View.SYSTEM_UI_FLAG_HIDE_NAVIGATION|View.SYSTEM_UI_FLAG_LAYOUT_STABLE|View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN|View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION:0));
        if(Build.VERSION.SDK_INT>=30){WindowInsetsController c=activity.getWindow().getInsetsController();if(c!=null){if(immersive){c.setSystemBarsBehavior(WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE);c.hide(WindowInsets.Type.systemBars());}else c.show(WindowInsets.Type.systemBars());}}
        root.requestApplyInsets();
    }
    private Button compactButton(String title,Runnable action){Button b=button(title,false,action);b.setTextSize(13);b.setPadding(dp(10),0,dp(10),0);b.setMinHeight(dp(48));b.setMinimumHeight(dp(48));b.setSingleLine(true);return b;}
    private void chooseLayout(){
        new AlertDialog.Builder(activity).setTitle("演奏矩阵").setSingleChoiceItems(new String[]{"5 × 7 · C2–B6","4 × 7 · C3–B6","3 × 7 · C3–B5"},shownLayout-1,(dialog,n)->{
            dialog.dismiss();release();final int layout=n+1;
            if(usable()){send(0x20,layout);await("切换键盘布局",()->state.layout==layout);}else{shownLayout=layout;build();}
        }).setNegativeButton("取消",null).show();
    }
    private void landscapePerformance(){
        root.setOrientation(LinearLayout.HORIZONTAL);
        navigation=column();navigation.setGravity(Gravity.CENTER);navigation.setPadding(dp(4),dp(4),dp(4),dp(4));navigation.setBackgroundColor(page==2?RhythmStage.NIGHT:WHITE);
        String[] names={"演奏","音色","曲谱","设备"};
        for(int i=0;i<4;i++){final int target=i;LinearLayout tab=column();tab.setGravity(Gravity.CENTER);tab.addView(new Icon(i,i==0?PURPLE:MUTED),new LinearLayout.LayoutParams(dp(23),dp(23)));space(tab,4);tab.addView(text(names[i],12,i==0?PURPLE:MUTED,i==0));tab.setBackground(new RippleDrawable(ColorStateList.valueOf(0x226654c0),shape(i==0?LILAC:WHITE,14),null));tab.setContentDescription(names[i]);tab.setFocusable(true);tab.setOnClickListener(v->changePage(target));navigation.addView(tab,new LinearLayout.LayoutParams(-1,0,1));}
        root.addView(navigation,new LinearLayout.LayoutParams(dp(60),-1));
        content=column();content.setPadding(dp(8),dp(4),dp(8),dp(4));root.addView(content,new LinearLayout.LayoutParams(0,-1,1));
        LinearLayout bar=row();Button instrument=compactButton(TIMBRES[timbre()]+" ▾",()->changePage(1));weighted(bar,instrument);updates.add(()->instrument.setText(TIMBRES[timbre()]+" ▾"));
        shownLayout=usable()?state.layout:shownLayout;
        bar.addView(compactButton((shownLayout==1?5:shownLayout==2?4:3)+" × 7 ▾",this::chooseLayout));
        bar.addView(compactButton("实时李萨如",this::showLiveTools));
        connection=label("");connection.setMinHeight(dp(48));connection.setGravity(Gravity.CENTER);connection.setPadding(dp(10),0,dp(10),0);connection.setOnClickListener(v->connectionDialog());bar.addView(connection);
        bar.addView(compactButton(player!=null?"停止播放":"松开",()->{stopPlayback();release();if(linked)send(5);}));
        Button more=compactButton("更多",()->new AlertDialog.Builder(activity).setTitle("演奏工具").setItems(new String[]{"全键测试与实时图形","演奏录音","键位设置",recordingOn?"结束记录":"开始记录","导出演奏记录"},(d,n)->{if(n==0)showLiveTools();else if(n==1)showRecording();else if(n==2)keySettings();else if(n==3)toggleRecording();else exportRecording();}).setNegativeButton("关闭",null).show());bar.addView(more);add(content,bar);
        LinearLayout status=row();liveLine=label("");liveLine.setSingleLine(true);weighted(status,liveLine);voiceCount=text("—",14,PURPLE,true);status.addView(voiceCount);status.addView(label(" / 35"));content.addView(status,new LinearLayout.LayoutParams(-1,dp(24)));
        pendingText=label("");pendingText.setSingleLine(true);pendingText.setEllipsize(android.text.TextUtils.TruncateAt.END);add(content,pendingText);
        content.addView(keyboard(true),new LinearLayout.LayoutParams(-1,0,1));
    }
    private void performance(){
        LinearLayout stage=row();stage.setPadding(dp(14),dp(10),dp(12),dp(10));stage.setBackground(shape(STAGE,20));
        ArtView image=new ArtView("instrument");stage.addView(image,new LinearLayout.LayoutParams(dp(52),dp(48)));
        TextView instrument=text("  "+TIMBRES[timbre()],22,WHITE,true);weighted(stage,instrument);Button edit=button("换音色",false,()->changePage(1));stage.addView(edit);cardToPage(stage);
        updates.add(()->{instrument.setText("  "+TIMBRES[timbre()]);image.invalidate();});
        add(content,button("实时李萨如",false,this::showLiveTools));space(content,12);
        LinearLayout countRow=row();LinearLayout left=column();add(left,text("演奏矩阵",22,INK,true));space(left,5);liveLine=label("");add(left,liveLine);weighted(countRow,left);
        voiceCount=text("—",27,PURPLE,true);countRow.addView(voiceCount);TextView max=label(" / 35");countRow.addView(max);add(content,countRow);space(content,15);
        LinearLayout layouts=row();String[] layoutsText={"5 × 7","4 × 7","3 × 7"};
        shownLayout=usable()?state.layout:shownLayout;
        for(int i=0;i<3;i++){final int layout=i+1;Button b=button(layoutsText[i],shownLayout==layout,()->{release();if(usable()){send(0x20,layout);await("切换键盘布局",()->state.layout==layout);}else{shownLayout=layout;build();}});LinearLayout.LayoutParams lp=new LinearLayout.LayoutParams(0,-2,1);if(i>0)lp.leftMargin=dp(8);layouts.addView(b,lp);}add(content,layouts);space(content,12);
        add(content,keyboard(false));space(content,10);
        performanceDetails();
    }
    /** Width is owned by the parent, never the display; all seven columns stay visible. */
    private LinearLayout keyboard(boolean stretch){
        LinearLayout keyboard=column();keyboard.setPadding(dp(4),dp(4),dp(4),dp(4));keyboard.setBackground(shape(0xffe5e5ef,20));
        int low=shownLayout==1?0:1,high=shownLayout==3?3:4;
        for(int r=high;r>=low;r--){LinearLayout kr=row();for(int col=0;col<7;col++){
            final int position=r*7+col;final int note=customKeys?keyMap[position]:position;
            Button pad=button(InstrumentProtocol.note(note),false,()->{});pad.setTextSize(13);pad.setMinHeight(0);pad.setMinimumHeight(0);pad.setPadding(0,0,0,0);pad.setSingleLine(true);pad.setTag(note);pad.setContentDescription(InstrumentProtocol.note(note)+" 音符，按住演奏，长按编辑映射需进入键位设置");
            pad.setOnTouchListener((v,event)->{
                if(event.getActionMasked()==MotionEvent.ACTION_DOWN){if(!usable()){toast("连接板卡后可演奏；当前仅查看布局");return true;}v.getParent().requestDisallowInterceptTouchEvent(true);fingers.put(position,note);publish();v.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP);return true;}
                if(event.getActionMasked()==MotionEvent.ACTION_UP||event.getActionMasked()==MotionEvent.ACTION_CANCEL){fingers.remove(position);publish();v.getParent().requestDisallowInterceptTouchEvent(false);return true;}return true;});
            pad.setOnKeyListener((v,key,e)->{if(key!=KeyEvent.KEYCODE_ENTER&&key!=KeyEvent.KEYCODE_DPAD_CENTER&&key!=KeyEvent.KEYCODE_SPACE)return false;if(e.getAction()==KeyEvent.ACTION_DOWN&&usable()){fingers.put(position,note);publish();}else{fingers.remove(position);publish();}return true;});
            // Accessibility click gives a bounded note, never a latched gate.
            pad.setOnClickListener(v->{if(usable()){fingers.put(position,note);publish();handler.postDelayed(()->{fingers.remove(position);publish();},250);}else toast("请先连接板卡");});
            LinearLayout.LayoutParams lp=new LinearLayout.LayoutParams(0,stretch?-1:dp(52),1);kr.addView(pad,lp);pads.add(pad);
        }keyboard.addView(kr,stretch?new LinearLayout.LayoutParams(-1,0,1):new LinearLayout.LayoutParams(-1,-2));}return keyboard;
    }
    private void showRecording(){ScrollView v=new ScrollView(activity);v.addView(audioRecording.view());new AlertDialog.Builder(activity).setTitle("演奏录音").setView(v).setPositiveButton("关闭",null).show();}
    private void showLiveTools(){
        if(liveDialog!=null&&liveDialog.isShowing())return;
        liveDialogPanel=new LiveToolsPanel(activity,liveTools,()->linked,this::now,this::startFullKeys,this::stopFullKeys);
        ScrollView scroll=new ScrollView(activity);scroll.addView(liveDialogPanel);
        AlertDialog dialog=new AlertDialog.Builder(activity).setTitle("演奏工具").setView(scroll).setPositiveButton("关闭",null).create();
        liveDialog=dialog;
        dialog.setOnDismissListener(d->{stopFullKeys();liveDialogPanel=null;liveDialog=null;});dialog.show();
    }
    private void startFullKeys(int mode){
        if(!linked||!liveTools.capable(now())){toast("请连接44版固件并等待能力确认");return;}
        stopPlayback();release();send(5);send(0x50,0);send(0x57,mode);
        await("全键测试",()->liveTools.mode==mode);
    }
    private void stopFullKeys(){if(linked){send(0x57,0);send(5);}release();}
    private void performanceDetails(){
        activeNotes=label("未收到板卡按键数据");add(content,activeNotes);space(content,14);
        LinearLayout actions=row();Button stop=button("全部松开",true,()->{release();if(linked)send(5);});weighted(actions,stop);Button map=button("键位设置",false,this::keySettings);LinearLayout.LayoutParams p=new LinearLayout.LayoutParams(0,-2,1);p.leftMargin=dp(10);actions.addView(map,p);add(content,actions);space(content,12);
        add(content,label("低音在下，高音在上。紫色为板卡确认，淡紫为等待回读。屏幕音垫发送离散音符；滑音与力度由实体触摸板完成。"));
        livePanel=new LiveToolsPanel(activity,liveTools,()->linked,this::now,this::startFullKeys,this::stopFullKeys);
        add(content,livePanel);space(content,16);add(content,audioRecording.view());space(content,16);
        section("演奏动态","来自板卡的实时回读");
        LinearLayout monitor=card();LinearLayout monitorTop=row();weighted(monitorTop,text("音高活动",18,INK,true));TextView specStatus=label("等待数据");monitorTop.addView(specStatus);add(monitor,monitorTop);space(monitor,12);
        spectrumView=new ArtView("spectrum");monitor.addView(spectrumView,new LinearLayout.LayoutParams(-1,dp(112)));space(monitor,8);add(monitor,label("C3–B5 的 21 个音高活动柱，非 FFT 频谱。空图表示尚无有效数据。"));
        updates.add(()->specStatus.setText(linked&&fresh(state.spectrumAt)?"实时回传":"等待数据"));cardToPage(monitor);
        LinearLayout rec=card();recordText=text("记录本次演奏",18,INK,true);add(rec,recordText);space(rec,8);add(rec,label("记录板卡确认的按键与时间，不录制音频。"));space(rec,14);
        LinearLayout rr=row();Button capture=button(recordingOn?"结束记录":"开始记录",false,this::toggleRecording);weighted(rr,capture);Button export=button("导出记录",false,()->exportRecording());LinearLayout.LayoutParams ep=new LinearLayout.LayoutParams(0,-2,1);ep.leftMargin=dp(8);rr.addView(export,ep);add(rec,rr);gated(capture,()->usable()||recordingOn);gated(export,()->!recording.isEmpty());updates.add(()->capture.setText(recordingOn?"结束记录":"开始记录"));cardToPage(rec);
    }
    private void sound(){
        add(content,text("塑造你的声音",27,INK,true));space(content,7);add(content,label("从一颗纯净的音符，到完整的空间。"));space(content,20);
        LinearLayout choices=row();String[] tabs={"乐器","包络","空间"};for(int i=0;i<3;i++){final int n=i;Button b=button(tabs[i],soundTab==i,()->{release();soundTab=n;if(n==2&&!fxDirty&&!rvDirty)copyEffects();build();});LinearLayout.LayoutParams lp=new LinearLayout.LayoutParams(0,-2,1);if(i>0)lp.leftMargin=dp(8);choices.addView(b,lp);}add(content,choices);space(content,18);
        if(soundTab==0)instruments();else if(soundTab==1)envelope();else effects();
    }
    private void instruments(){
        LinearLayout feature=card();art=new ArtView("instrument");feature.addView(art,new LinearLayout.LayoutParams(-1,dp(150)));TextView name=text(TIMBRES[timbre()],27,INK,true);add(feature,name);space(feature,8);TextView desc=label(DESCRIPTIONS[timbre()]);add(feature,desc);cardToPage(feature);
        updates.add(()->{name.setText(TIMBRES[timbre()]);desc.setText(DESCRIPTIONS[timbre()]);art.invalidate();});
        int[] order={3,2,1,0};for(int r=0;r<2;r++){LinearLayout row=row();for(int c=0;c<2;c++){
            final int t=order[r*2+c];Button b=button(TIMBRES[t]+"\n"+new String[]{"纯净基音","持续和声","清晰起音","自然余韵"}[t],false,()->{previewTimbre=t;if(usable()){release();send(1,t);await("切换为"+TIMBRES[t],()->state.timbre==t);}refresh();});
            b.setGravity(Gravity.LEFT|Gravity.CENTER_VERTICAL);b.setMinHeight(dp(78));LinearLayout.LayoutParams lp=new LinearLayout.LayoutParams(0,dp(82),1);if(c>0)lp.leftMargin=dp(12);row.addView(b,lp);
            updates.add(()->{boolean selected=timbre()==t;b.setTextColor(selected?WHITE:INK);b.setBackground(new RippleDrawable(ColorStateList.valueOf(0x227465c8),shape(selected?PURPLE:WHITE,20),null));b.setSelected(selected);});
        }add(content,row);space(content,12);}
        LinearLayout vol=card();heading(vol,"主音量","板卡输出音量，8 个档位");Slider volume=slider(vol,"输出",0,7,state.volume,"",v->{});
        volume.seek.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener(){public void onStartTrackingTouch(SeekBar s){}public void onProgressChanged(SeekBar s,int p,boolean user){volume.value.setText(p+" / 7");}public void onStopTrackingTouch(SeekBar s){if(usable()){final int p=s.getProgress();send(2,p);await("设置音量",()->state.volume==p);}else toast("音量将在连接后设置");}});
        updates.add(()->{volume.seek.setEnabled(usable());if(!volume.seek.isPressed())volume.seek.setProgress(state.volume);});cardToPage(vol);
        LinearLayout exp=card();heading(exp,"指尖表情","实体触摸板上的演奏方式");Button expression=button("",false,()->{if(usable()){final boolean enable=!state.expression;release();send(15,enable?1:0);await("切换表情模式",()->state.expression==enable);}});add(exp,expression);gated(expression,()->usable()&&(state.timbre<2||state.physicalSemitones));
        updates.add(()->expression.setText(state.expression?"已开启 · 点击关闭":"开启滑音 / 半音模式"));space(exp,12);add(exp,label("正弦、风琴支持连续滑音；钢琴、拨弦需固件支持逐半音换音。音高与触摸强度由实体板检测；App 不模拟压力数据。"));cardToPage(exp);
        Button save=button("保存当前声音为预设",false,this::savePreset);add(content,save);space(content,10);Button load=button("载入我的预设",false,this::loadPreset);add(content,load);
    }
    private interface IntChange{void change(int value);}
    private final class Slider{SeekBar seek;TextView value;}
    private Slider slider(LinearLayout parent,String name,int min,int max,int value,String unit,IntChange change){
        Slider s=new Slider();LinearLayout labels=row();weighted(labels,text(name,14,INK,true));s.value=text(value+unit,14,PURPLE,true);labels.addView(s.value);add(parent,labels);
        s.seek=new SeekBar(activity);s.seek.setMax(max-min);s.seek.setProgress(Math.max(0,Math.min(max-min,value-min)));s.seek.setProgressTintList(ColorStateList.valueOf(PURPLE));s.seek.setThumbTintList(ColorStateList.valueOf(PURPLE));s.seek.setProgressBackgroundTintList(ColorStateList.valueOf(LINE));s.seek.setContentDescription(name);s.seek.setPadding(dp(4),0,dp(4),0);parent.addView(s.seek,new LinearLayout.LayoutParams(-1,dp(48)));
        s.seek.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener(){public void onStartTrackingTouch(SeekBar b){}public void onStopTrackingTouch(SeekBar b){}public void onProgressChanged(SeekBar b,int p,boolean user){s.value.setText((p+min)+unit);if(user)change.change(p+min);}});space(parent,6);return s;
    }
    private void envelope(){
        LinearLayout c=card();heading(c,"声音的起落","拖动圆点塑造包络，点击应用发送到板卡");envelopeView=new EnvelopeEditor();c.addView(envelopeView,new LinearLayout.LayoutParams(-1,dp(190)));space(c,8);
        add(c,label("A 左右调起音；D/S 左右调衰减、上下调持续；R 左右调释放。各阶段独立时间刻度。"));space(c,14);
        attackSlider=slider(c,"起音 A",0,1200,envA," ms",v->{envA=v;editEnvelope();});decaySlider=slider(c,"衰减 D",0,1200,envD," ms",v->{envD=v;editEnvelope();});sustainSlider=slider(c,"持续 S",0,100,envS,"%",v->{envS=v;editEnvelope();});releaseSlider=slider(c,"释放 R",0,1200,envR," ms",v->{envR=v;editEnvelope();});
        Button apply=button("应用包络",true,this::applyEnvelope);add(c,apply);gated(apply,()->usable()&&state.version>=4);space(c,10);Button reset=button("恢复音色默认包络",false,()->{release();send(0x22,0);send(0x43);await("恢复默认包络",()->!state.envelope);});add(c,reset);gated(reset,()->usable()&&state.version>=4);space(c,12);envReadback=label("");add(c,envReadback);cardToPage(c);
        add(content,label("曲线是参数示意，不是实测波形。钢琴、拨弦保留琴弦自然衰减，释放时间不能恢复已经消失的声音。"));
        space(content,16);LinearLayout expression=card();heading(expression,"音高表情试听","正弦 / 风琴 · 自定义包络开启后可用");
        Slider bend=slider(expression,"变调",-200,200,0," 音分",v->{});
        final long[] lastBend={0};
        bend.seek.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener(){
            public void onStartTrackingTouch(SeekBar b){b.getParent().requestDisallowInterceptTouchEvent(true);}
            public void onProgressChanged(SeekBar b,int p,boolean user){bend.value.setText((p-200)+" 音分");if(user&&usable()&&state.envelope&&state.timbre<2&&!state.expression&&now()-lastBend[0]>=60){lastBend[0]=now();send(0x23,InstrumentProtocol.word(InstrumentProtocol.bend(p-200)));}}
            public void onStopTrackingTouch(SeekBar b){if(linked)send(0x23,0,0);b.setProgress(200);b.getParent().requestDisallowInterceptTouchEvent(false);}
        });
        updates.add(()->bend.seek.setEnabled(usable()&&state.envelope&&state.timbre<2&&!state.expression));
        Button audition=button("按住试听 C4",false,()->{if(usable()){fingers.put(101,14);publish();handler.postDelayed(()->{fingers.remove(101);publish();},250);}});
        audition.setOnTouchListener((v,e)->{if(e.getActionMasked()==MotionEvent.ACTION_DOWN){if(!usable())return true;v.getParent().requestDisallowInterceptTouchEvent(true);fingers.put(101,14);publish();v.setPressed(true);return true;}if(e.getActionMasked()==MotionEvent.ACTION_UP||e.getActionMasked()==MotionEvent.ACTION_CANCEL){fingers.remove(101);publish();v.setPressed(false);v.getParent().requestDisallowInterceptTouchEvent(false);return true;}return true;});add(expression,audition);gated(audition,this::usable);space(expression,12);add(expression,label("一指按住 C4，另一指拖动变调。松开滑杆自动归零；启用实体板表情模式时，此滑杆停用。"));cardToPage(expression);
    }
    private void editEnvelope(){
        envDirty=true;
        if(attackSlider!=null)attackSlider.seek.setProgress(envA);
        if(decaySlider!=null)decaySlider.seek.setProgress(envD);
        if(sustainSlider!=null)sustainSlider.seek.setProgress(envS);
        if(releaseSlider!=null)releaseSlider.seek.setProgress(envR);
        if(envelopeView!=null)envelopeView.invalidate();
        refresh();
    }
    private final class EnvelopeEditor extends View {
        private final Paint paint=new Paint(Paint.ANTI_ALIAS_FLAG);
        private int handle=-1,pointer=-1;private float offsetX,offsetY;
        EnvelopeEditor(){super(activity);setBackground(shape(BG,16));setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);}
        private float left(){return dp(24);}private float top(){return dp(30);}
        private float width(){return Math.max(1,getWidth()-dp(48));}private float height(){return Math.max(1,getHeight()-dp(68));}
        private float hx(int i){return left()+width()*EnvelopeGeometry.x(i,i==0?envA:i==1?envD:envR);}
        private float hy(int i){return top()+height()*(i==0?0:i==1?EnvelopeGeometry.sustainY(envS):1);}
        protected void onDraw(Canvas c){
            super.onDraw(c);float x=left(),y=top(),w=width(),h=height();
            paint.setColor(LINE);paint.setStrokeWidth(dp(1));for(int n=0;n<=4;n++)c.drawLine(x,y+h*n/4,x+w,y+h*n/4,paint);
            Path line=new Path();line.moveTo(x,y+h);line.lineTo(hx(0),hy(0));line.lineTo(hx(1),hy(1));line.lineTo(x+w*.70f,hy(1));line.lineTo(hx(2),hy(2));
            paint.setStyle(Paint.Style.STROKE);paint.setStrokeWidth(dp(3));paint.setStrokeJoin(Paint.Join.ROUND);paint.setColor(PURPLE);c.drawPath(line,paint);paint.setStyle(Paint.Style.FILL);
            String[] labels={"A","D/S","R"};paint.setTextSize(dp(12));paint.setTypeface(Typeface.create("sans-serif-medium",0));paint.setTextAlign(Paint.Align.CENTER);
            for(int i=0;i<3;i++){
                paint.setColor(i==handle?0x446654c0:LILAC);c.drawCircle(hx(i),hy(i),dp(i==handle?19:15),paint);
                paint.setColor(PURPLE);c.drawCircle(hx(i),hy(i),dp(8),paint);paint.setColor(WHITE);c.drawCircle(hx(i),hy(i),dp(3),paint);
                paint.setColor(PURPLE);c.drawText(labels[i],hx(i),y+h+dp(25),paint);
            }
        }
        public boolean onTouchEvent(MotionEvent e){
            int action=e.getActionMasked();
            if(action==MotionEvent.ACTION_DOWN){
                float distance=dp(32)*dp(32);handle=-1;
                for(int i=0;i<3;i++){float dx=e.getX()-hx(i),dy=e.getY()-hy(i),d=dx*dx+dy*dy;if(d<distance){distance=d;handle=i;}}
                if(handle<0)return false;
                pointer=e.getPointerId(0);offsetX=e.getX()-hx(handle);offsetY=e.getY()-hy(handle);
                getParent().requestDisallowInterceptTouchEvent(true);performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP);invalidate();return true;
            }
            if(handle<0)return false;
            if(action==MotionEvent.ACTION_MOVE){int index=e.findPointerIndex(pointer);if(index>=0){
                int ms=EnvelopeGeometry.milliseconds(handle,(e.getX(index)-offsetX-left())/width());
                if(handle==0)envA=ms;else if(handle==2)envR=ms;else{envD=ms;envS=EnvelopeGeometry.sustain((e.getY(index)-offsetY-top())/height());}editEnvelope();
            }return true;}
            if(action==MotionEvent.ACTION_UP||action==MotionEvent.ACTION_CANCEL||(action==MotionEvent.ACTION_POINTER_UP&&e.getPointerId(e.getActionIndex())==pointer)){
                handle=-1;pointer=-1;getParent().requestDisallowInterceptTouchEvent(false);invalidate();if(action==MotionEvent.ACTION_UP)performClick();
            }return true;
        }
        public boolean performClick(){super.performClick();return true;}
    }
    private void applyEnvelope(){if(!usable()||state.version<4)return;release();final int a=InstrumentProtocol.samples(envA),d=InstrumentProtocol.samples(envD),s=(int)Math.round(envS*65535.0/100),r=InstrumentProtocol.samples(envR);
        send(0x22,0);send(0x24,InstrumentProtocol.word(a));send(0x25,InstrumentProtocol.word(d));send(0x26,InstrumentProtocol.word(s));send(0x27,InstrumentProtocol.word(r));send(0x23,0,0);send(0x22,1);send(0x43);
        await("应用包络",()->state.envelope&&state.attack==a&&state.decay==d&&state.sustain==s&&state.release==r);envDirty=false;
    }
    private void effects(){
        LinearLayout flow=row();for(String title:new String[]{"原声","短延迟","房间混响","输出"}){TextView node=text(title,12,PURPLE,true);node.setGravity(Gravity.CENTER);node.setPadding(0,dp(12),0,dp(12));weighted(flow,node);}flow.setBackground(shape(LILAC,16));add(content,flow);space(content,18);
        LinearLayout reverb=card();heading(reverb,"房间混响","为每个音符留一点空间");
        Switch rs=new Switch(activity);rs.setText("开启混响");rs.setTextColor(INK);rs.setTextSize(15);rs.setMinHeight(dp(48));rs.setChecked(rvEnabled);rs.setThumbTintList(ColorStateList.valueOf(PURPLE));rs.setOnCheckedChangeListener((b,on)->{rvEnabled=on;rvDirty=true;});add(reverb,rs);space(reverb,10);
        slider(reverb,"空间量",0,100,rvWet,"%",v->{rvWet=v;rvDirty=true;});
        select(reverb,"余韵",new String[]{"短 · 约 0.5 秒","中 · 约 1.2 秒","长 · 约 1.6 秒","很长 · 约 2.5 秒"},()->rvDecay,v->{rvDecay=v;rvDirty=true;});
        select(reverb,"明暗",new String[]{"明亮","均衡","柔和"},()->rvDamping,v->{rvDamping=v;rvDirty=true;});space(reverb,12);
        Button apply=button("应用混响",true,this::applyReverb);add(reverb,apply);gated(apply,this::rvUsable);space(reverb,12);rvReadback=label("");add(reverb,rvReadback);cardToPage(reverb);
        LinearLayout delay=card();heading(delay,"短延迟","让回声与旋律轻轻交叠");Switch ds=new Switch(activity);ds.setText("开启延迟");ds.setTextColor(INK);ds.setMinHeight(dp(48));ds.setChecked(delayEnabled);ds.setThumbTintList(ColorStateList.valueOf(PURPLE));ds.setOnCheckedChangeListener((b,on)->{delayEnabled=on;fxDirty=true;});add(delay,ds);space(delay,10);
        slider(delay,"间隔",1,250,delayMs," ms",v->{delayMs=v;fxDirty=true;});slider(delay,"反馈",0,75,delayFeedback,"%",v->{delayFeedback=v;fxDirty=true;});slider(delay,"回声量",0,100,delayWet,"%",v->{delayWet=v;fxDirty=true;});Button da=button("应用延迟",true,this::applyDelay);add(delay,da);gated(da,this::fxUsable);space(delay,12);fxReadback=label("");add(delay,fxReadback);cardToPage(delay);
        Button sync=button("从板卡读取设置",false,()->{if(!usable())return;fxDirty=rvDirty=false;copyEffects();send(0x44);send(0x45);send(0x46);build();});add(content,sync);gated(sync,this::usable);space(content,12);add(content,label("拖动只修改草稿，点击应用后发送。延迟与混响由 FPGA 处理，可同时开启；干声持续保留。"));
    }
    private void select(LinearLayout parent,String label,String[] values,java.util.function.IntSupplier selected,IntChange change){
        Button b=button(label+"    "+values[selected.getAsInt()],false,()->new AlertDialog.Builder(activity).setTitle(label).setSingleChoiceItems(values,selected.getAsInt(),(dialog,n)->{change.change(n);dialog.dismiss();refresh();}).setNegativeButton("取消",null).show());add(parent,b);space(parent,8);updates.add(()->b.setText(label+"    "+values[selected.getAsInt()]));
    }
    private void applyReverb(){if(!rvUsable())return;final int enabled=rvEnabled?1:0,wet=(int)Math.round(rvWet*32768.0/100),decay=rvDecay,damping=rvDamping;final boolean extra=fresh(state.extraAt);
        if(extra){send(0x2e,decay);send(0x2f,damping);send(0x46);}send(0x2d,InstrumentProtocol.word(wet));send(0x2c,enabled);send(0x45);
        await("应用混响",()->state.reverbEnabled==enabled&&state.reverbWet==wet&&(!extra||state.actualRoomDecay==decay&&state.actualDamping==damping));rvDirty=false;
        if(!extra)toast("此固件只支持混响开关与空间量，余韵和明暗未发送");
    }
    private void applyDelay(){if(!fxUsable())return;final int mode=delayEnabled?1:0,delay=Math.max(1,Math.min(12817,InstrumentProtocol.samples(delayMs))),feedback=(int)Math.round(delayFeedback*32768.0/100),wet=(int)Math.round(delayWet*32768.0/100);
        send(0x29,InstrumentProtocol.word(delay));send(0x2a,InstrumentProtocol.word(feedback));send(0x2b,InstrumentProtocol.word(wet));send(0x28,mode);send(0x44);
        await("应用延迟",()->state.delayMode==mode&&state.delaySamples==delay&&state.feedback==feedback&&state.delayWet==wet);fxDirty=false;
    }
    private void copyEffects(){if(fresh(state.delayAt)){delayEnabled=state.delayMode==1;delayMs=(int)Math.round(state.delaySamples*1000/InstrumentProtocol.SAMPLE_RATE);delayFeedback=(int)Math.round(state.feedback*100.0/32768);delayWet=(int)Math.round(state.delayWet*100.0/32768);}if(fresh(state.reverbAt)){rvEnabled=state.reverbEnabled==1;rvWet=(int)Math.round(state.reverbWet*100.0/32768);}if(fresh(state.extraAt)){rvDecay=state.roomDecay;rvDamping=state.damping;}}
    private void scores(){
        add(content,button("在线曲库 / 脱机练习",true,()->{stopPlayback();release();List<RhythmEngine.Chart> all=new ArrayList<>(rhythmCharts);all.addAll(importedCharts);offline.open(all);}));space(content,12);
        LinearLayout heading=row();weighted(heading,text(scoreTools?"曲谱管理":"曲库",23,INK,true));heading.addView(button(scoreTools?"返回曲库":"管理",false,()->{scoreTools=!scoreTools;build();}));add(content,heading);space(content,14);
        LinearLayout playbackOptions=row();Switch loop=new Switch(activity);loop.setText("单曲循环");loop.setTextColor(RhythmStage.WHITE);loop.setChecked(playbackLooping);loop.setOnCheckedChangeListener((v,on)->playbackLooping=on);playbackOptions.addView(loop);Switch melody=new Switch(activity);melody.setText("仅主旋律");melody.setTextColor(RhythmStage.WHITE);melody.setChecked(melodyPlayback);melody.setOnCheckedChangeListener((v,on)->melodyPlayback=on);playbackOptions.addView(melody);add(content,playbackOptions);
        add(content,button("旋律分界：第 "+(melodyCutoff+1)+" 键 "+InstrumentProtocol.note(melodyCutoff),false,()->{String[] values=new String[35];for(int i=0;i<35;i++)values[i]="第 "+(i+1)+" 键 "+InstrumentProtocol.note(i);new AlertDialog.Builder(activity).setTitle("该键及以上作为主旋律候选，下次播放生效").setSingleChoiceItems(values,melodyCutoff,(d,n)->{melodyCutoff=n;d.dismiss();build();}).show();}));space(content,8);
        playbackCard();
        ArrayList<RhythmEngine.Chart> allCharts=new ArrayList<>(importedCharts);allCharts.addAll(rhythmCharts);
        if(!scoreTools){
            if(!rhythmLoadError.isEmpty())add(content,label("曲库暂不可用："+rhythmLoadError));
            for(RhythmEngine.Chart chart:allCharts){
                LinearLayout songRow=row();songRow.setPadding(dp(10),dp(12),dp(8),dp(12));songRow.setMinimumHeight(dp(88));songRow.setBackground(new RippleDrawable(ColorStateList.valueOf(0x2270e6ff),shape(RhythmStage.PANEL,14),null));songRow.setFocusable(true);songRow.setOnClickListener(v->openGame(chart));songRow.setContentDescription(chart.title+"，"+RhythmArtwork.artist(chart.title)+"，点击进入音游练习");
                songRow.addView(new RhythmArtwork(activity,chart.title),new LinearLayout.LayoutParams(dp(60),dp(60)));
                LinearLayout names=column();names.setPadding(dp(12),0,dp(6),0);TextView title=text(chart.title,16,INK,true);title.setMaxLines(2);title.setEllipsize(android.text.TextUtils.TruncateAt.END);add(names,title);space(names,6);add(names,text(RhythmArtwork.artist(chart.title)+"  /  "+durationText(chart.end),11,MUTED,false));weighted(songRow,names);
                Button listen=button("播放",false,()->startPlayback(chart));listen.setTextSize(12);listen.setPadding(0,0,0,0);listen.setContentDescription("播放 "+chart.title+"，由 FPGA 合成");songRow.addView(listen,new LinearLayout.LayoutParams(dp(48),dp(48)));
            if(importedCharts.contains(chart))songRow.setOnLongClickListener(v->{new AlertDialog.Builder(activity).setTitle(chart.title).setItems(new String[]{"重新导入曲谱","从手机曲库移除"},(d,n)->{if(n==0)importRhythm(chart.title);else new AlertDialog.Builder(activity).setTitle("移除这首导入曲谱？").setNegativeButton("取消",null).setPositiveButton("移除",(dialog,which)->{try{importedCharts.remove(chart);JSONArray saved=new JSONArray();for(RhythmEngine.Chart c:importedCharts)saved.put(RhythmLibrary.encode(c));prefs.edit().putString("rhythm-charts",saved.toString()).apply();build();}catch(Exception e){toast("未能保存曲库");}}).show();}).show();return true;});
                add(content,songRow);space(content,10);
            }
            space(content,6);add(content,button("导入 MIDI / JSON",false,()->importRhythm("")));space(content,12);add(content,label("点选曲目进入舞台。播放需连接乐器。"));return;
        }
        add(content,button("导入更多 MIDI / JSON",true,()->importRhythm("")));space(content,12);
        for(String requestedTitle:new String[]{"One Last Kiss","Towards the Light","DAMIDAMI"}){
            boolean loaded=false;for(RhythmEngine.Chart chart:allCharts)if(chart.title.equals(requestedTitle))loaded=true;
            if(!loaded){add(content,button(requestedTitle+" · 导入曲谱",false,()->importRhythm(requestedTitle)));space(content,8);}
        }
        add(content,label("长按导入曲目可重新导入或移除。"));space(content,16);
        add(content,button("曲谱适配与评分说明",false,()->{StringBuilder info=new StringBuilder("35 键模式与实体琴按完整音高判定；可选七轨模式折叠八度。长条只提示音长，按起音评分。实体琴按蓝牙回读到达时间评分，可设置延迟补偿。\n\n");for(RhythmEngine.Chart chart:allCharts)info.append(chart.title).append("\n").append(chart.subtitle).append("\n\n");new AlertDialog.Builder(activity).setTitle("曲谱与判定").setMessage(info.toString()).setPositiveButton("关闭",null).show();}));space(content,16);
        LinearLayout built=card();heading(built,"Normal No More","板卡内置完整曲谱 · 原调");ArtView roll=new ArtView("score");built.addView(roll,new LinearLayout.LayoutParams(-1,dp(90)));space(built,12);
        TextView playState=label("等待板卡");add(built,playState);space(built,12);LinearLayout transportRow=row();
        Button play=button("板卡播放",true,()->{stopPlayback();release();send(6,1);send(3);await("启动板卡曲谱",()->state.playing&&!state.paused);});weighted(transportRow,play);Button pause=button("暂停",false,()->{send(4);await("暂停曲谱",()->state.paused);});LinearLayout.LayoutParams pp=new LinearLayout.LayoutParams(0,-2,1);pp.leftMargin=dp(8);transportRow.addView(pause,pp);add(built,transportRow);space(built,8);
        Button stop=button("停止",false,()->{stopPlayback();release();send(5);await("停止曲谱",()->!state.playing);});add(built,stop);gated(play,this::usable);gated(pause,()->usable()&&state.playing&&!state.paused);gated(stop,this::usable);
        updates.add(()->playState.setText(!linked||!fresh(state.statusAt)?"等待板卡播放状态":state.playing?(state.paused?"已暂停":"正在由 FPGA 合成")+"  ·  "+String.format(Locale.ROOT,"%02d:%02d",state.elapsed/60000,(state.elapsed/1000)%60):"已停止"));cardToPage(built);
        section("我的曲谱","JSON 数字音符文件，可导入、编辑信息与导出");
        LinearLayout library=card();if(score==null){heading(library,"第一段属于你的旋律","导入曲谱，或创建一段 C 大调练习。");}else{
            heading(library,score.optString("title"),score.optInt("bpm")+" BPM  ·  "+score.optJSONArray("notes").length()+" 个音符");ArtView v=new ArtView("local-score");library.addView(v,new LinearLayout.LayoutParams(-1,dp(100)));space(library,12);
            add(library,button("用这首曲谱练习",true,()->{try{openGame(RhythmLibrary.imported(score));}catch(Exception e){new AlertDialog.Builder(activity).setTitle("曲谱需要调整").setMessage(e.getMessage()).setPositiveButton("知道了",null).show();}}));space(library,10);
            LinearLayout edit=row();weighted(edit,button("编辑信息",false,this::editScore));Button ex=button("导出曲谱",false,()->exportDocument(score.toString(),"score.json"));LinearLayout.LayoutParams ep=new LinearLayout.LayoutParams(0,-2,1);ep.leftMargin=dp(8);edit.addView(ex,ep);add(library,edit);space(library,12);
        }
        LinearLayout importRow=row();weighted(importRow,button("导入曲谱",true,this::importScore));Button create=button("新建练习",false,()->{if(score!=null)new AlertDialog.Builder(activity).setTitle("替换当前曲谱？").setMessage("可先导出当前曲谱保存。新建会替换 App 内的曲谱草稿。").setNegativeButton("取消",null).setPositiveButton("新建",(d,w)->createScore()).show();else createScore();});LinearLayout.LayoutParams cp=new LinearLayout.LayoutParams(0,-2,1);cp.leftMargin=dp(8);importRow.addView(create,cp);add(library,importRow);space(library,14);
        Button transfer=button("检查音域并传入板卡",false,()->{try{List<RhythmEngine.Chart> all=new ArrayList<>(rhythmCharts);all.addAll(importedCharts);if(score!=null)all.add(RhythmLibrary.imported(score));stopPlayback();release();offline.open(all);}catch(Exception e){toast(e.getMessage());}});add(library,transfer);space(library,10);add(library,label("在在线／脱机练习中选择本地曲谱，检查 C3–B5 适配结果后传入。板卡校验完整后才显示可用；需支持练习能力的新固件。"));cardToPage(library);
        LinearLayout practice=card();heading(practice,"两种练习方式","App 音游与板卡脱机练习");capability(practice,"触屏 / 实体琴音游","App 显示谱面、连击和成绩",true);capability(practice,"LED 脱机跟弹","新固件：左灯目标、右灯实按",true);capability(practice,"FPGA 本地节拍与判定","新固件：偏早、偏晚和漏音",true);space(practice,8);add(practice,label("进入在线／脱机练习使用板卡指引。曲谱经校验后保存在板卡 RAM，断开手机仍可继续；断电需重新传入。三首内置练习无需下载。"));cardToPage(practice);
    }
    private String durationText(long ms){return String.format(Locale.ROOT,"%d:%02d",ms/60000,ms/1000%60);}
    private boolean playbackReady(long after){return usable()&&fresh(state.statusAt)&&state.statusAt>=after&&state.matrixAt>=after&&!state.playing&&!state.expression&&!state.expressionActive&&state.layout==1;}
    private void playbackCard(){
        if(player==null)return;
        LinearLayout c=card();heading(c,player.chart.title,"蓝牙合成播放 · FPGA 发声");
        TextView status=text("",14,PURPLE,true);add(c,status);space(c,8);TextView time=label("");add(c,time);
        ProgressBar progress=new ProgressBar(activity,null,android.R.attr.progressBarStyleHorizontal);progress.setMax(1000);progress.setProgressTintList(ColorStateList.valueOf(PURPLE));c.addView(progress,new LinearLayout.LayoutParams(-1,dp(12)));space(c,12);
        LinearLayout actions=row();Button toggle=button("",true,()->{if(playbackWaiting||player.state==ScorePlayer.PLAYING)pausePlayback("已暂停");else if(!linked)connectionDialog();else queuePlayback(player.state==ScorePlayer.PAUSED);});weighted(actions,toggle);
        Button stop=button("停止播放",false,this::stopPlayback);LinearLayout.LayoutParams lp=new LinearLayout.LayoutParams(0,-2,1);lp.leftMargin=dp(8);actions.addView(stop,lp);add(c,actions);space(c,10);
        add(c,label("保持 App 前台与蓝牙连接。手机发送音符，板卡实时合成；切后台、断连或进入音游会停止发声。"));
        updates.add(()->{status.setText(playbackWaiting?"等待板卡就绪…":playbackMessage);long position=player.position(now());time.setText(durationText(position)+" / "+durationText(player.chart.end));progress.setProgress((int)(position*1000/Math.max(1,player.chart.end)));toggle.setText(playbackWaiting?"取消":player.state==ScorePlayer.PLAYING?"暂停播放":player.state==ScorePlayer.PAUSED?"继续播放":"重新播放");});cardToPage(c);
    }
    private void startPlayback(RhythmEngine.Chart chart){
        if(!linked){connectionDialog();return;}
        RhythmEngine.Chart selected=chart;try{if(melodyPlayback)selected=chart.melody(melodyCutoff,false);}catch(IllegalArgumentException e){toast(e.getMessage());return;}
        stopPlayback();recordingOn=false;player=new ScorePlayer(selected);page=2;queuePlayback(false);build();
    }
    private void queuePlayback(boolean resume){
        if(player==null||!linked)return;handler.removeCallbacks(playbackLoop);release();playbackWaiting=true;playbackResuming=resume;playbackWaitAt=now();playbackMask=-1;
        send(5);send(15,0);send(0x20,1);send(0x41);send(0x43);root.setKeepScreenOn(true);handler.post(playbackLoop);refresh();
    }
    private void advancePlayback(){
        if(player==null)return;long time=now();
        if(playbackWaiting){
            if(playbackReady(playbackWaitAt)&&state.keys==0){playbackWaiting=false;if(playbackResuming)player.resume(time);else player.start(time);playbackMessage="播放中";}
            else{if(time-playbackWaitAt>5000)pausePlayback("板卡未就绪 · 请检查连接并松开琴键");return;}
        }
        if(player.state!=ScorePlayer.PLAYING)return;
        if(!playbackReady(0)){pausePlayback("连接或演奏状态变化 · 已暂停");return;}
        long mask=player.mask(time);
        if(player.state==ScorePlayer.FINISHED&&playbackLooping){release();player.start(time);playbackMask=-1;return;}
        if(player.state==ScorePlayer.FINISHED){handler.removeCallbacks(playbackLoop);release();root.setKeepScreenOn(false);playbackMessage="播放结束";refresh();return;}
        if(mask!=playbackMask||time-playbackSentAt>=100){requested=mask;send(0x21,InstrumentProtocol.mask(mask));playbackMask=mask;playbackSentAt=lastGate=time;}
    }
    private void pausePlayback(String reason){
        if(player==null||!playbackWaiting&&player.state!=ScorePlayer.PLAYING)return;
        handler.removeCallbacks(playbackLoop);playbackWaiting=false;player.pause(now());playbackMessage=reason;release();root.setKeepScreenOn(false);
    }
    private void stopPlayback(){
        if(player==null)return;handler.removeCallbacks(playbackLoop);playbackWaiting=false;player.stop();playbackMessage="已停止";release();root.setKeepScreenOn(false);
    }
    private void openGame(RhythmEngine.Chart chart){
        stopPlayback();release();game=new RhythmScreen(activity,new RhythmScreen.Host(){
            public boolean connected(){return linked;}
            public boolean ready(long after){return usable()&&fresh(state.statusAt)&&state.statusAt>=after&&state.matrixAt>=after&&!state.playing&&!state.expression&&!state.expressionActive&&state.layout==1;}
            public long keys(){return usable()?state.keys:0;}
            public void prepare(){release();send(5);send(15,0);send(0x20,1);send(0x41);send(0x43);}
            public void connect(){transport.scan();}
            public void gate(long mask){requested=mask;if(linked&&(mask==0||usable())){send(0x21,InstrumentProtocol.mask(mask));lastGate=now();}}
            public void exit(){if(game!=null){game.close();game=null;}release();page=2;build();}
        },chart);build();
    }
    private void importRhythm(String title){rhythmImportTitle=title;Intent i=new Intent(Intent.ACTION_OPEN_DOCUMENT);i.setType("*/*");i.addCategory(Intent.CATEGORY_OPENABLE);activity.startActivityForResult(i,93);}
    private void confirmRhythmImport(RhythmEngine.Chart chart){
        new AlertDialog.Builder(activity).setTitle("导入 "+chart.title).setMessage(chart.subtitle+"\n"+chart.notes.size()+" 个音符 · "+Math.round(chart.end/1000.0)+" 秒\n\nMIDI 适配可能改变原调与部分音高。确认后保存在手机，不会上传到板卡。")
            .setNegativeButton("取消",null).setPositiveButton("保存到曲库",(d,w)->{try{
                ArrayList<RhythmEngine.Chart> updated=new ArrayList<>(importedCharts);updated.removeIf(c->c.id.equals(chart.id));if(updated.size()>=20)throw new IOException("最多保存 20 首导入曲谱");updated.add(chart);
                JSONArray data=new JSONArray();for(RhythmEngine.Chart c:updated)data.put(RhythmLibrary.encode(c));prefs.edit().putString("rhythm-charts",data.toString()).apply();importedCharts.clear();importedCharts.addAll(updated);page=2;build();toast("曲谱已加入音游曲库");
            }catch(Exception e){toast("保存失败："+e.getMessage());}}).show();
    }
    private void readRhythmImport(Intent data,String requestedTitle)throws Exception{
        byte[] bytes;try(InputStream in=activity.getContentResolver().openInputStream(data.getData());ByteArrayOutputStream out=new ByteArrayOutputStream()){byte[] b=new byte[4096];int count;while((count=in.read(b))!=-1){if(out.size()+count>2097152)throw new IOException("曲谱最大 2 MB");out.write(b,0,count);}bytes=out.toByteArray();}
        String title=requestedTitle;
        if(title.isEmpty()){try(android.database.Cursor cursor=activity.getContentResolver().query(data.getData(),new String[]{android.provider.OpenableColumns.DISPLAY_NAME},null,null,null)){if(cursor!=null&&cursor.moveToFirst())title=cursor.getString(0).replaceFirst("(?i)\\.(mid|midi|json)$","");}if(title.isEmpty())title="我的导入曲谱";}
        final String name=title.length()>80?title.substring(0,80):title;final String id="import-"+Integer.toHexString(name.hashCode());
        if(bytes.length>=4&&bytes[0]=='M'&&bytes[1]=='T'&&bytes[2]=='h'&&bytes[3]=='d'){
            MidiScore midi=new MidiScore(bytes);ArrayList<Integer> tracks=new ArrayList<>();ArrayList<String> labels=new ArrayList<>();for(int i=0;i<midi.names.size();i++)if(midi.count(i)>0){tracks.add(i);labels.add(midi.names.get(i)+" · "+midi.count(i)+" 音符");}
            handler.post(()->{if(!destroyed)new AlertDialog.Builder(activity).setTitle("选择主旋律音轨").setItems(labels.toArray(new String[0]),(d,n)->{try{confirmRhythmImport(midi.chart(id,name,tracks.get(n)));}catch(Exception e){toast(e.getMessage());}}).setNegativeButton("取消",null).show();});
        }else{JSONObject score=new JSONObject(new String(bytes,StandardCharsets.UTF_8));RhythmEngine.Chart chart=RhythmLibrary.imported(score);RhythmEngine.Chart imported=new RhythmEngine.Chart(id,requestedTitle.isEmpty()?chart.title:name,"导入 JSON · 自然音谱面",chart.bpm,chart.notes);handler.post(()->{if(!destroyed)confirmRhythmImport(imported);});}
    }
    private void device(){
        add(content,text("你的乐器",27,INK,true));space(content,8);add(content,label("连接、状态与能力，一目了然。"));space(content,20);
        LinearLayout dev=card();LinearLayout top=row();Icon icon=new Icon(3,PURPLE);top.addView(icon,new LinearLayout.LayoutParams(dp(38),dp(38)));TextView name=text("  高云 FPGA",22,INK,true);top.addView(name);add(dev,top);space(dev,16);deviceSummary=label("");add(dev,deviceSummary);space(dev,16);
        Button connect=button(linked?"断开蓝牙":"查找蓝牙乐器",true,()->{if(linked)transport.disconnect();else transport.scan();});add(dev,connect);updates.add(()->connect.setText(linked?"断开蓝牙":"查找蓝牙乐器"));space(dev,12);add(dev,label("ATK-BLE02 透传连接。切到后台自动松键并断开，返回后请重新连接。"));cardToPage(dev);
        LinearLayout capabilities=card();heading(capabilities,"硬件能力","按当前固件的实际接口显示");
        TextView cap=label("");add(capabilities,cap);updates.add(()->cap.setText("35 声部演奏     "+(usable()?"已确认":"等待回读")+"\n\n延迟效果           "+(fxUsable()?"已确认":"等待回读")+"\n\n房间混响           "+(rvUsable()?"已确认":"等待回读")+"\n\n连续 / 半音模式  "+(usable()?(state.physicalSemitones?"四种音色":"正弦与风琴"):"等待回读")+"\n\n音频合成           FPGA → I²S → 外接 DAC"));cardToPage(capabilities);
        LinearLayout sensors=card();heading(sensors,"触摸与可视化","108 通道电容阵列");capability(sensors,"触摸热力图 / 触点","HDMI 本地显示；App 暂无回传",false);capability(sensors,"波形","HDMI 本地显示；App 暂无回传",false);capability(sensors,"音高活动","App 可接收 C3–B5 活动柱",true);capability(sensors,"FFT 频谱","待板卡频谱分析与回传",false);space(sensors,8);add(sensors,label("位置和触摸强度是独立演奏维度。App 不把按键数量当作触点数，也不把屏幕按压力当作传感器强度。"));cardToPage(sensors);
        LinearLayout latency=card();heading(latency,"低延迟目标","触摸至发声 < 10 ms");add(latency,label("这是系统设计目标，尚需在实板上测量确认。蓝牙通信往返时间不等同于触摸至音频输出延迟。"));cardToPage(latency);
        LinearLayout diagnostics=card();heading(diagnostics,"连接诊断","本次会话，不包含设备地址");TextView detail=label("");add(diagnostics,detail);updates.add(()->detail.setText("接收 "+rxBytes+" B    发送 "+txBytes+" B\n校验失败 "+parser.badCrc+" 次\n"+(lastRx>0?"上次接收 "+Math.max(0,(now()-lastRx)/1000)+" 秒前":"尚未收到数据")+"\n"+message));space(diagnostics,16);add(diagnostics,button("导出诊断记录",false,this::exportDiagnostics));cardToPage(diagnostics);
        add(content,label("弦域 1.12 · 原生 Android\n全部声音由 FPGA 根据演奏指令生成。乐器发声由 FPGA 实时合成，已回传的演奏录音可在手机试听。"));
    }
    private void capability(LinearLayout parent,String title,String value,boolean available){LinearLayout r=row();TextView dot=text(available?"●":"○",14,available?TEAL:MUTED,true);r.addView(dot);TextView t=text("  "+title,14,INK,true);r.addView(t);add(parent,r);space(parent,6);add(parent,label(value));space(parent,16);}
    private void keySettings(){
        release();
        KeyMapEditor editor=new KeyMapEditor(activity,keyMap,customKeys);
        ScrollView scroller=new ScrollView(activity);scroller.addView(editor);
        new AlertDialog.Builder(activity).setTitle("键位设置 · 拖动互换").setView(scroller)
            .setNegativeButton("取消",null).setPositiveButton("保存",(d,w)->{
                release();int[] next=editor.draft.snapshot();System.arraycopy(next,0,keyMap,0,35);
                customKeys=editor.enabled.isChecked();saveKeys();build();
            }).show();
    }
    private void saveKeys(){android.content.SharedPreferences.Editor e=prefs.edit().putBoolean("customKeys",customKeys);for(int i=0;i<35;i++)e.putInt("key"+i,keyMap[i]);e.apply();}
    private void savePreset(){try{JSONObject p=new JSONObject();p.put("timbre",timbre());p.put("a",envA);p.put("d",envD);p.put("s",envS);p.put("r",envR);p.put("delay",delayMs);p.put("feedback",delayFeedback);p.put("delayWet",delayWet);p.put("delayEnabled",delayEnabled);p.put("rvWet",rvWet);p.put("rvEnabled",rvEnabled);p.put("rvDecay",rvDecay);p.put("rvDamping",rvDamping);prefs.edit().putString("preset",p.toString()).apply();toast("声音草稿已保存到手机");}catch(Exception e){toast("保存失败");}}
    private void loadPreset(){try{String saved=prefs.getString("preset",null);if(saved==null){toast("先保存一个声音预设");return;}JSONObject p=new JSONObject(saved);previewTimbre=p.getInt("timbre");envA=p.getInt("a");envD=p.getInt("d");envS=p.getInt("s");envR=p.getInt("r");delayMs=p.getInt("delay");delayFeedback=p.getInt("feedback");delayWet=p.getInt("delayWet");delayEnabled=p.getBoolean("delayEnabled");rvWet=p.getInt("rvWet");rvEnabled=p.getBoolean("rvEnabled");rvDecay=p.getInt("rvDecay");rvDamping=p.getInt("rvDamping");envDirty=fxDirty=rvDirty=true;if(usable()){release();int selected=previewTimbre;send(1,selected);await("载入音色",()->state.timbre==selected);}build();toast("预设已载入草稿；包络和效果请分别应用");}catch(Exception e){toast("预设数据无法读取");}}
    private void connectionDialog(){new AlertDialog.Builder(activity).setTitle(linked?deviceName:"连接你的乐器").setMessage(linked?"蓝牙已连接。参数以板卡回读为准。":"打开乐器电源，确保 ATK-BLE02 没有被其他手机或电脑占用。").setPositiveButton(linked?"查看设备":"扫描设备",(d,w)->{if(linked)changePage(3);else transport.scan();}).setNegativeButton("返回",null).show();}
    private void send(int cmd,int...payload){if(!linked)return;byte[] packet=InstrumentProtocol.packet(cmd,payload);txBytes+=packet.length;transport.send(packet);}
    private void await(String action,java.util.function.BooleanSupplier check){pending=action;pendingAt=now();confirmation=check;refresh();}
    private void publish(){requested=0;for(int n:fingers.values())requested|=1L<<n;if(usable()){send(0x21,InstrumentProtocol.mask(requested));lastGate=now();}refresh();}
    private void release(){fingers.clear();requested=0;if(linked){send(0x21,0,0,0,0,0);if(state.bend!=0)send(0x23,0,0);lastGate=now();}refresh();}
    private void received(int cmd,byte[] data){if(cmd==0x8e||cmd==0x8f){audioRecording.receive(cmd,data);return;}if(cmd==0x8c||cmd==0x8d){if(liveTools.accept(cmd,data,now())&&confirmation!=null&&now()>=pendingAt&&confirmation.getAsBoolean()){pending+=" · 板卡已确认";confirmation=null;pendingAt=now();}refresh();return;}if(cmd==0x8b){offline.frame(data);return;}int oldLayout=state.layout;boolean had=state.matrix;
        if(!state.accept(cmd,data,now())){if(cmd==0x86){fingers.clear();requested=0;message="固件矩阵协议不兼容，演奏已禁用";}return;}
        if(cmd==0x86){previewTimbre=state.timbre;if(recordingOn&&state.keys!=lastRecorded){recording.add(new long[]{now()-recordStart,state.keys});lastRecorded=state.keys;if(recording.size()>=10000){recordingOn=false;toast("已达到一万条记录，自动结束");}}if(oldLayout!=state.layout||!had){fingers.clear();requested=0;shownLayout=state.layout;if(page==0&&game==null)build();}if(game!=null)game.boardFrame();}
        if(confirmation!=null&&now()>=pendingAt&&confirmation.getAsBoolean()){pending+=" · 板卡已确认";confirmation=null;pendingAt=now();}
        refresh();
    }
    void event(String type,String value){
        if(type.equals("connected")){linked=true;deviceName=value;liveTools.reset();lastLiveQuery=lastLiveSubscription=0;state=new InstrumentProtocol.State();parser.reset();connectedAt=now();lastRx=0;rxBytes=txBytes=0;message="已连接，等待能力回读";send(0x43);send(0x41);send(0x44);send(0x45);send(0x46);send(0x42);send(0x48);build();}
        else if(type.equals("data")&&linked){try{byte[] bytes=new byte[value.length()/2];for(int i=0;i<bytes.length;i++)bytes[i]=(byte)Integer.parseInt(value.substring(i*2,i*2+2),16);lastRx=now();rxBytes+=bytes.length;parser.feed(bytes);}catch(Exception e){message="收到无法解析的数据";}}
        else if(type.equals("disconnected")){linked=false;audioRecording.disconnected();offline.disconnected();liveTools.reset();lastLiveQuery=lastLiveSubscription=0;pausePlayback("蓝牙已断开 · 播放暂停");if(game!=null)game.unavailable();fingers.clear();requested=0;recordingOn=false;state=new InstrumentProtocol.State();parser.reset();confirmation=null;pending="";message=value;build();}
        else if(type.equals("log")){message=value;toast(value);}
        if(!type.equals("data")){logs.add((now()-connectedAt)+"ms "+type+": "+value.replaceAll("(?i)([0-9a-f]{2}:){5}[0-9a-f]{2}","[设备地址已隐藏]"));if(logs.size()>200)logs.remove(0);}refresh();
    }
    private void tick(){audioRecording.tick(foreground);offline.tick();if(!foreground)return;
        if(linked){
            if(lastLiveQuery==0||now()-lastLiveQuery>=2000){send(0x58);lastLiveQuery=now();}
            boolean showLive=page==0&&game==null&&(livePanel!=null||liveDialogPanel!=null)&&!audioRecording.transfer.downloading;
            if(showLive&&liveTools.capable(now())&&(lastLiveSubscription==0||now()-lastLiveSubscription>=1000)){send(0x59,1);lastLiveSubscription=now();}
            if(!showLive&&lastLiveSubscription!=0){send(0x59,0);lastLiveSubscription=0;}
        }
        if(linked&&usable()&&requested!=0&&now()-lastGate>=100){send(0x21,InstrumentProtocol.mask(requested));lastGate=now();}
        if(linked&&!usable()&&requested!=0)release();
        if(linked&&now()-lastQuery>1200){lastQuery=now();send(0x42);}
        refresh();
    }
    private void refresh(){if(connection==null)return;
        connection.setText(usable()?"● 已连接":linked?"等待板卡":"连接乐器");connection.setTextColor(page==2?RhythmStage.CYAN:usable()?TEAL:PURPLE);
        if(subtitle!=null)subtitle.setText(linked?(usable()?"高云 FPGA 交互乐器":"已连接蓝牙 · 等待有效回读"):"离线浏览 · 不发声");
        boolean hasPending=!pending.isEmpty()&&(confirmation!=null||now()-pendingAt<3500);pendingText.setVisibility(hasPending?View.VISIBLE:View.GONE);
        if(hasPending)pendingText.setText(pending+(confirmation!=null?(now()-pendingAt>3500?" · 尚未确认，请检查连接":" · 等待板卡确认"):""));
        for(Runnable r:updates)r.run();
        if(liveLine!=null)liveLine.setText(customKeys?"自定义手机键位":"自然音阶 · "+(shownLayout==1?"C2–B6":shownLayout==2?"C3–B6":"C3–B5"));
        if(voiceCount!=null)voiceCount.setText(usable()?String.valueOf(state.voices):"—");
        if(activeNotes!=null){StringBuilder n=new StringBuilder();if(usable())for(int i=0;i<35;i++)if((state.keys&(1L<<i))!=0){if(n.length()>0)n.append("  ");n.append(InstrumentProtocol.note(i));}activeNotes.setText(!usable()?"连接后显示真实按键状态":n.length()==0?"已连接 · 等待落指":n.toString());}
        for(Button b:pads){int note=(Integer)b.getTag();boolean on=usable()&&(state.keys&(1L<<note))!=0,want=(requested&(1L<<note))!=0;int color=on?PURPLE:want?LILAC:WHITE;if(!Integer.valueOf(color).equals(b.getTag(0x7f0f0001))){b.setBackground(new RippleDrawable(ColorStateList.valueOf(0x337465c8),new InsetDrawable(shape(color,10),dp(2)),null));b.setTextColor(on?WHITE:INK);b.setTag(0x7f0f0001,color);}b.setSelected(on);}
        if(spectrumView!=null)spectrumView.invalidate();if(livePanel!=null)livePanel.refresh();if(liveDialogPanel!=null)liveDialogPanel.refresh();
        if(recordText!=null)recordText.setText(recordingOn?"记录中  "+((now()-recordStart)/1000)+" 秒":"演奏记录  "+recording.size()+" 次变化");
        if(fxReadback!=null)fxReadback.setText(!fxUsable()?"等待板卡延迟能力回读":String.format(Locale.ROOT,"板卡：%s · %.0f ms · 实际回声 %.0f%%%s",state.delayMode==1?"已启用":"关闭",state.delaySamples*1000/InstrumentProtocol.SAMPLE_RATE,state.actualDelayWet*100.0/32768,(state.delayFlags&2)!=0?"\n处理超时，请检查固件":""));
        if(rvReadback!=null)rvReadback.setText(!rvUsable()?"等待板卡混响能力回读":"板卡："+(state.reverbEnabled==1?"已启用":"关闭")+" · 实际空间量 "+Math.round(state.actualReverbWet*100.0/32768)+"%"+(!fresh(state.extraAt)?"\n余韵与明暗：等待扩展能力回读":"")+((state.reverbFlags&2)!=0?"\n处理超时，请检查固件":""));
        if(envReadback!=null)envReadback.setText((envDirty?"草稿已修改 · 点击应用包络\n":"")+(!usable()?"等待板卡包络能力回读":state.envelope?"板卡：自定义包络已启用":"板卡：使用音色默认包络"));
        if(deviceSummary!=null)deviceSummary.setText(linked?deviceName+"\n"+(usable()?"矩阵协议 v"+state.version+" · "+state.voices+" / 35 声部":"等待板卡回复，请检查 UART 和固件"):"尚未连接\n通过蓝牙管理音色、效果和演奏");
    }
    void pause(){foreground=false;audioRecording.background();if(linked)send(0x59,0);lastLiveSubscription=0;pausePlayback("应用切到后台 · 播放暂停");if(game!=null)game.pause("应用切到后台 · 本轮已暂停");release();recordingOn=false;}
    void resume(){foreground=true;}
    void relayout(){if(game!=null)game.pause("屏幕方向已改变 · 点击继续");if(player==null||player.state!=ScorePlayer.PLAYING)release();build();}
    boolean back(){if(game!=null){game.exit();return true;}if(page!=0){changePage(0);return true;}return false;}
    void destroy(){destroyed=true;audioRecording.destroy();offline.destroy();stopPlayback();if(game!=null)game.close();handler.removeCallbacksAndMessages(null);}
    private void toast(String s){Toast.makeText(activity,s,Toast.LENGTH_SHORT).show();}
    private void toggleRecording(){if(recordingOn){recordingOn=false;toast("记录已结束");}else if(usable()){recording.clear();recordStart=now();lastRecorded=state.keys;recording.add(new long[]{0,state.keys});recordingOn=true;}refresh();}
    private void exportRecording(){try{JSONObject o=new JSONObject();o.put("format","xy-performance-1");o.put("source","FPGA confirmed key masks");o.put("audioIncluded",false);JSONArray events=new JSONArray();for(long[] p:recording){JSONObject e=new JSONObject();e.put("ms",p[0]);e.put("mask35",Long.toString(p[1]));events.put(e);}o.put("events",events);exportDocument(o.toString(2),"performance.json");}catch(Exception e){toast("无法导出记录");}}
    private void exportDiagnostics(){try{JSONObject o=new JSONObject();o.put("app","弦域 1.11");o.put("rxBytes",rxBytes);o.put("txBytes",txBytes);o.put("badCrc",parser.badCrc);o.put("events",new JSONArray(logs));exportDocument(o.toString(2),"connection-diagnostics.json");}catch(Exception e){toast("无法导出诊断");}}
    private void exportDocument(String body,String filename){exportPayload=body;exportName=filename;Intent i=new Intent(Intent.ACTION_CREATE_DOCUMENT);i.setType("application/json");i.addCategory(Intent.CATEGORY_OPENABLE);i.putExtra(Intent.EXTRA_TITLE,filename);activity.startActivityForResult(i,92);}
    private void importScore(){Intent i=new Intent(Intent.ACTION_OPEN_DOCUMENT);i.setType("*/*");i.putExtra(Intent.EXTRA_MIME_TYPES,new String[]{"application/json","text/plain","application/octet-stream"});i.addCategory(Intent.CATEGORY_OPENABLE);activity.startActivityForResult(i,91);}
    void activityResult(int request,int result,Intent data){if(result!=Activity.RESULT_OK||data==null||data.getData()==null)return;if(request==94){audioRecording.exportResult(data);return;}
        try{if(request==93){final String title=rhythmImportTitle;toast("正在读取曲谱…");new Thread(()->{try{readRhythmImport(data,title);}catch(Exception e){handler.post(()->{if(!destroyed)new AlertDialog.Builder(activity).setTitle("曲谱未导入").setMessage(e.getMessage()==null?"请检查 MIDI / JSON 文件":e.getMessage()).setPositiveButton("知道了",null).show();});}},"rhythm-import").start();}
            else if(request==91){String input;try(InputStream stream=activity.getContentResolver().openInputStream(data.getData())){ByteArrayOutputStream out=new ByteArrayOutputStream();byte[] b=new byte[4096];int count;while((count=stream.read(b))!=-1){if(out.size()+count>262144)throw new IOException("曲谱最大为 256 KB");out.write(b,0,count);}input=new String(out.toByteArray(),StandardCharsets.UTF_8);}JSONObject loaded=validateScore(new JSONObject(input));if(score!=null)new AlertDialog.Builder(activity).setTitle("替换当前曲谱？").setMessage("导入 "+loaded.optString("title")+"，替换手机中的当前草稿。").setNegativeButton("取消",null).setPositiveButton("导入",(d,w)->setScore(loaded)).show();else setScore(loaded);}
            else if(request==92&&exportPayload!=null){try(OutputStream stream=activity.getContentResolver().openOutputStream(data.getData())){stream.write(exportPayload.getBytes(StandardCharsets.UTF_8));}toast("已保存 "+exportName);exportPayload=null;}
        }catch(Exception e){new AlertDialog.Builder(activity).setTitle("文件未处理").setMessage(e.getMessage()==null?"请检查文件格式后重试。":e.getMessage()).setPositiveButton("知道了",null).show();}
    }
    static JSONObject validateScore(JSONObject o)throws Exception{
        if(o.optInt("version",0)!=1)throw new IOException("需要 version: 1 的数字曲谱 JSON");String title=o.optString("title","").trim();if(title.isEmpty()||title.length()>80)throw new IOException("曲名应为 1–80 个字符");int bpm=o.getInt("bpm");if(bpm<30||bpm>240)throw new IOException("BPM 应在 30–240 之间");JSONArray notes=o.getJSONArray("notes");if(notes.length()<1||notes.length()>2048)throw new IOException("曲谱应包含 1–2048 个音符");
        double last=-1;for(int i=0;i<notes.length();i++){JSONObject n=notes.getJSONObject(i);double beat=n.getDouble("beat"),duration=n.getDouble("duration");int midi=n.getInt("midi"),velocity=n.optInt("velocity",100);if(!Double.isFinite(beat)||!Double.isFinite(duration)||beat<0||beat>65535||beat<last||duration<=0||duration>128||midi<0||midi>127||velocity<1||velocity>127)throw new IOException("第 "+(i+1)+" 个音符无效：beat 必须按序，duration > 0，MIDI 0–127，velocity 1–127");last=beat;}return o;
    }
    private void setScore(JSONObject s){score=s;prefs.edit().putString("score",s.toString()).apply();build();toast("曲谱已保存在手机");}
    private void createScore(){try{JSONObject o=new JSONObject();o.put("version",1);o.put("title","C 大调 · 指尖练习");o.put("bpm",90);JSONArray notes=new JSONArray();int[] midi={60,62,64,65,67,69,71,72,71,69,67,65,64,62,60};for(int i=0;i<midi.length;i++){JSONObject n=new JSONObject();n.put("beat",i);n.put("duration",.8);n.put("midi",midi[i]);n.put("velocity",96);notes.put(n);}o.put("notes",notes);setScore(o);}catch(Exception ignored){}}
    private void editScore(){if(score==null)return;LinearLayout c=column();c.setPadding(dp(24),0,dp(24),0);EditText title=new EditText(activity);title.setText(score.optString("title"));title.setSingleLine(true);title.setHint("曲名");add(c,title);EditText tempo=new EditText(activity);tempo.setInputType(2);tempo.setText(String.valueOf(score.optInt("bpm")));tempo.setHint("BPM 30–240");add(c,tempo);AlertDialog dialog=new AlertDialog.Builder(activity).setTitle("曲谱信息").setView(c).setNegativeButton("取消",null).setPositiveButton("保存",null).create();dialog.setOnShowListener(v->dialog.getButton(-1).setOnClickListener(b->{try{JSONObject candidate=new JSONObject(score.toString());candidate.put("title",title.getText().toString().trim());candidate.put("bpm",Integer.parseInt(tempo.getText().toString()));setScore(validateScore(candidate));dialog.dismiss();}catch(Exception e){tempo.setError("曲名不能为空，BPM 需为 30–240");}}));dialog.show();}
    private final class Icon extends View{
        final int type,color;final Paint p=new Paint(3);Icon(int t,int c){super(activity);type=t;color=c;setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);}
        protected void onDraw(Canvas c){float s=getWidth()/24f;c.save();c.scale(s,s);p.setColor(color);p.setStrokeWidth(1.8f);p.setStrokeCap(Paint.Cap.ROUND);p.setStrokeJoin(Paint.Join.ROUND);p.setStyle(Paint.Style.STROKE);
            if(type==0){for(int x=3;x<20;x+=7)for(int y=3;y<20;y+=7)c.drawRoundRect(x,y,x+4,y+4,1,1,p);}
            else if(type==1){for(int i=0;i<3;i++){int x=5+i*7;c.drawLine(x,3,x,21,p);c.drawCircle(x,7+i*4,2.4f,p);}}
            else if(type==2){Path path=new Path();path.moveTo(9,18);path.lineTo(9,5);path.lineTo(20,3);path.lineTo(20,16);c.drawPath(path,p);c.drawOval(3,16,9,21,p);c.drawOval(14,14,20,19,p);}
            else{c.drawRoundRect(4,5,20,19,4,4,p);c.drawLine(8,2,8,5,p);c.drawLine(16,2,16,5,p);c.drawLine(8,19,8,22,p);c.drawLine(16,19,16,22,p);c.drawCircle(12,12,3,p);}c.restore();}
    }
    private final class ArtView extends View{
        final String kind;final Paint p=new Paint(3);ArtView(String k){super(activity);kind=k;setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);}
        void fill(Canvas c,int color,float l,float t,float r,float b,float radius){p.setColor(color);p.setStyle(Paint.Style.FILL);c.drawRoundRect(l,t,r,b,radius,radius,p);}
        protected void onDraw(Canvas canvas){super.onDraw(canvas);float w=getWidth(),h=getHeight();p.setStrokeWidth(dp(2));
            if(kind.equals("instrument")){Canvas c=canvas;float x=w*.12f,y=h*.12f,ww=w*.76f,hh=h*.73f;boolean small=w<dp(150);int color=small?0xffcfc6fa:PURPLE;
                if(timbre()==3){fill(c,small?0xff464966:LILAC,x,y,x+ww,y+hh,dp(14));for(int i=0;i<7;i++){float kx=x+ww*(.06f+i*.127f);fill(c,WHITE,kx,y+hh*.2f,kx+ww*.105f,y+hh*.9f,dp(3));}for(int i:new int[]{0,1,3,4,5}){float kx=x+ww*(.14f+i*.127f);fill(c,STAGE,kx,y+hh*.2f,kx+ww*.066f,y+hh*.62f,dp(2));}}
                else if(timbre()==2){p.setColor(color);p.setStyle(Paint.Style.STROKE);for(int i=0;i<6;i++){float xx=x+ww*(.14f+i*.14f);c.drawLine(xx,y,xx,y+hh,p);}fill(c,color,x,y+hh*.7f,x+ww,y+hh*.8f,dp(4));}
                else if(timbre()==1){for(int i=0;i<7;i++){float xx=x+i*ww/7;fill(c,color,xx,y+hh*(i%3)*.1f,xx+ww*.09f,y+hh,dp(5));}}
                else{p.setColor(color);p.setStyle(Paint.Style.STROKE);p.setStrokeWidth(dp(3));Path path=new Path();for(int i=0;i<=100;i++){float xx=x+i*ww/100,yy=y+hh*.5f+(float)Math.sin(i*Math.PI*4/100)*hh*.32f;if(i==0)path.moveTo(xx,yy);else path.lineTo(xx,yy);}c.drawPath(path,p);}p.setStyle(Paint.Style.FILL);
            }else if(kind.equals("spectrum")){for(int i=0;i<21;i++){float bw=w/21,bar=linked&&fresh(state.spectrumAt)?(state.spectrum[i]&255)/255f:0;fill(canvas,bar>0?PURPLE:LINE,i*bw+2,h*(1-bar)*.87f,i*bw+bw-2,h*.9f,dp(3));}p.setColor(MUTED);p.setTextSize(dp(10));canvas.drawText("C3",0,h-1,p);canvas.drawText("B5",w-dp(25),h-1,p);
            }else{for(int j=0;j<5;j++){p.setColor(LINE);p.setStrokeWidth(1);canvas.drawLine(0,h*j/5,w,h*j/5,p);}if(kind.equals("local-score")&&score!=null){JSONArray n=score.optJSONArray("notes");double end=1;for(int i=0;i<n.length();i++){JSONObject e=n.optJSONObject(i);end=Math.max(end,e.optDouble("beat")+e.optDouble("duration"));}for(int i=0;i<n.length();i++){JSONObject e=n.optJSONObject(i);float x=(float)(w*e.optDouble("beat")/end),len=Math.max(dp(3),(float)(w*e.optDouble("duration")/end));float y=h*.1f+h*.7f*(1-(e.optInt("midi")%24)/24f);fill(canvas,PURPLE,x,y,x+len,y+dp(6),dp(2));}}else{p.setTextSize(dp(14));p.setColor(MUTED);canvas.drawText("板卡内置曲谱",dp(12),h*.58f,p);}}
        }
    }
}
