package com.zitan.fpga.matrix;

import android.app.*;
import android.content.*;
import android.graphics.Bitmap;
import android.os.*;
import android.view.*;
import android.widget.*;
import org.json.*;
import java.io.*;
import java.lang.reflect.*;
import java.util.*;

/** Test APK only: substitutes the transport, never included in the delivered APK. */
public final class ConsoleSmokeInstrumentation extends Instrumentation {
    private MainActivity activity; private NativeConsole console;private int systemBootDialogs;
    private final List<byte[]> sent=new ArrayList<>();
    public void onCreate(Bundle b){super.onCreate(b);start();}
    private void check(boolean ok,String msg){if(!ok)throw new AssertionError(msg);}
    private void clearSystemBootDialog(){
        // Software-emulated first boot can leave an OS ANR dialog in front of
        // the test. Only acknowledge the observed System UI dialog; an App
        // ANR/crash is never dismissed or treated as a successful test.
        android.view.accessibility.AccessibilityNodeInfo root=getUiAutomation().getRootInActiveWindow();
        if(root==null)return;
        if(!root.findAccessibilityNodeInfosByText("System UI isn't responding").isEmpty()){
            boolean clicked=false;
            for(android.view.accessibility.AccessibilityNodeInfo node:root.findAccessibilityNodeInfosByText("Wait"))
                if("Wait".contentEquals(node.getText()==null?"":node.getText()))clicked|=node.performAction(android.view.accessibility.AccessibilityNodeInfo.ACTION_CLICK);
            check(clicked,"System UI boot dialog could not be acknowledged");systemBootDialogs++;
            waitForIdleSync();
        }
        root.recycle();
    }
    private View find(View v,String text){if(v instanceof TextView&&((TextView)v).getText().toString().equals(text))return v;if(v instanceof ViewGroup){ViewGroup g=(ViewGroup)v;for(int i=0;i<g.getChildCount();i++){View r=find(g.getChildAt(i),text);if(r!=null)return r;}}return null;}
    private void click(String title){runOnMainSync(()->{View v=find(console.root,title);check(v!=null,"missing "+title);if(!v.isClickable())v=(View)v.getParent();check(v.isEnabled(),"disabled "+title);v.performClick();});waitForIdleSync();}
    private void snapshot(String name)throws Exception{waitForIdleSync();SystemClock.sleep(450);Bitmap b=getUiAutomation().takeScreenshot();check(b!=null,"screenshot");File dir=new File(getTargetContext().getExternalFilesDir(null),"native-review");dir.mkdirs();try(FileOutputStream out=new FileOutputStream(new File(dir,name+".png"))){b.compress(Bitmap.CompressFormat.PNG,100,out);}b.recycle();}
    private void incoming(int cmd,int... data){byte[] p;if(data.length<=64)p=InstrumentProtocol.packet(cmd,data);else{p=new byte[data.length+4];p[0]=(byte)165;p[1]=(byte)cmd;p[2]=(byte)data.length;int crc=0;for(int i=0;i<data.length;i++)p[3+i]=(byte)data[i];for(int i=1;i<p.length-1;i++){crc^=p[i]&255;for(int j=0;j<8;j++)crc=((crc&128)!=0?(crc<<1)^7:crc<<1)&255;}p[p.length-1]=(byte)crc;}StringBuilder hex=new StringBuilder();for(byte b:p)hex.append(String.format(Locale.ROOT,"%02x",b&255));console.event("data",hex.toString());}
    private Object field(Object target,String name)throws Exception{Field f=target.getClass().getDeclaredField(name);f.setAccessible(true);return f.get(target);}
    private void value(String name,int value)throws Exception{Field f=NativeConsole.class.getDeclaredField(name);f.setAccessible(true);f.setInt(console,value);}
    private void rebuild()throws Exception{Method m=NativeConsole.class.getDeclaredMethod("build");m.setAccessible(true);m.invoke(console);}
    private int px(float value){return Math.round(value*activity.getResources().getDisplayMetrics().density);}
    @SuppressWarnings("unchecked") private void layoutRegression()throws Exception{
        android.content.res.Resources resources=activity.getResources();
        android.content.res.Configuration saved=new android.content.res.Configuration(resources.getConfiguration());
        try{for(boolean landscape:new boolean[]{false,true}){
            android.content.res.Configuration config=new android.content.res.Configuration(saved);config.orientation=landscape?2:1;resources.updateConfiguration(config,resources.getDisplayMetrics());
            for(int width:new int[]{320,360,412})for(int layout=1;layout<=3;layout++){
                value("page",0);value("shownLayout",layout);rebuild();int w=px(landscape?720:width),h=px(landscape?width:800);
                // These dimensions describe the available content viewport, not the old portrait window insets.
                console.root.setPadding(0,0,0,0);console.root.measure(View.MeasureSpec.makeMeasureSpec(w,View.MeasureSpec.EXACTLY),View.MeasureSpec.makeMeasureSpec(h,View.MeasureSpec.EXACTLY));console.root.layout(0,0,w,h);
                List<Button> pads=(List<Button>)field(console,"pads");check(pads.size()==(6-layout)*7,"layout note count");
                View liveEntry=find(console.root,"实时李萨如");check(liveEntry!=null&&liveEntry.isClickable(),"live entry missing in orientation");
                android.graphics.Rect entryRect=new android.graphics.Rect(0,0,liveEntry.getWidth(),liveEntry.getHeight());console.root.offsetDescendantRectToMyCoords(liveEntry,entryRect);
                check(entryRect.left>=0&&entryRect.right<=w&&entryRect.top>=0&&entryRect.bottom<=h,"live entry clipped");
                int firstWidth=pads.get(0).getWidth();for(Button pad:pads){android.graphics.Rect rect=new android.graphics.Rect(0,0,pad.getWidth(),pad.getHeight());console.root.offsetDescendantRectToMyCoords(pad,rect);
                    check(rect.left>=0&&rect.right<=w,"clipped note column "+pad.getText());check(Math.abs(pad.getWidth()-firstWidth)<=1,"unequal columns");
                    if(landscape){check(rect.top>=0&&rect.bottom<=h,"clipped landscape row");check(pad.getHeight()>=px(40),"landscape pads too short");}
                }
                if(landscape){View keyboard=(View)pads.get(0).getParent().getParent();check(keyboard.getHeight()>h*.65f,"keyboard must dominate landscape");}
            }
        }}finally{resources.updateConfiguration(saved,resources.getDisplayMetrics());value("shownLayout",1);rebuild();}
    }
    private void envelopeRegression()throws Exception{
        value("page",1);value("soundTab",1);rebuild();View editor=(View)field(console,"envelopeView");int w=px(300),h=px(190);
        editor.measure(View.MeasureSpec.makeMeasureSpec(w,View.MeasureSpec.EXACTLY),View.MeasureSpec.makeMeasureSpec(h,View.MeasureSpec.EXACTLY));editor.layout(0,0,w,h);
        int packets=sent.size();String[] parameters={"envA","envD","envR"};String[] sliders={"attackSlider","decaySlider","releaseSlider"};
        for(int handle=0;handle<3;handle++){
            float x=px(24)+(w-px(48))*EnvelopeGeometry.x(handle,(Integer)field(console,parameters[handle]));
            float y=px(30)+(h-px(68))*(handle==0?0:handle==1?EnvelopeGeometry.sustainY((Integer)field(console,"envS")):1);
            float targetX=px(24)+(w-px(48))*EnvelopeGeometry.x(handle,900),targetY=handle==1?px(30)+(h-px(68))*.7f:y;
            long now=SystemClock.uptimeMillis();MotionEvent down=MotionEvent.obtain(now,now,MotionEvent.ACTION_DOWN,x,y,0);check(editor.dispatchTouchEvent(down),"handle not touchable");down.recycle();
            MotionEvent move=MotionEvent.obtain(now,now+20,MotionEvent.ACTION_MOVE,targetX,targetY,0);editor.dispatchTouchEvent(move);move.recycle();
            MotionEvent up=MotionEvent.obtain(now,now+40,MotionEvent.ACTION_UP,targetX,targetY,0);editor.dispatchTouchEvent(up);up.recycle();
            check((Integer)field(console,parameters[handle])==900,"drag did not update time");check(((SeekBar)field(field(console,sliders[handle]),"seek")).getProgress()==900,"slider did not follow graph");
        }
        check((Integer)field(console,"envS")==30,"vertical drag did not update sustain");check(sent.size()==packets,"draft drag sent hardware commands");
        value("page",0);value("soundTab",0);rebuild();
    }
    private void rhythmRegression()throws Exception{
        List<RhythmEngine.Chart> library=RhythmLibrary.load(activity);check(library.size()>=3,"missing packaged charts");
        RhythmEngine.Chart chart=new RhythmEngine.Chart("ui-test","UI Test","",120,Arrays.asList(new RhythmEngine.Note(1000,300,14),new RhythmEngine.Note(2000,300,16)));
        RhythmScreen screen=new RhythmScreen(activity,new RhythmScreen.Host(){public boolean connected(){return false;}public boolean ready(long after){return false;}public long keys(){return 0;}public void prepare(){throw new AssertionError("offline prepare");}public void gate(long mask){throw new AssertionError("offline sent BLE");}public void connect(){}public void exit(){}},chart);
        try{
            android.content.res.Resources res=activity.getResources();android.content.res.Configuration saved=new android.content.res.Configuration(res.getConfiguration());
            View root=null;
            try{for(int[] size:new int[][]{{320,640},{360,800},{800,360},{640,320}}){
                android.content.res.Configuration config=new android.content.res.Configuration(saved);config.orientation=size[0]>size[1]?2:1;res.updateConfiguration(config,res.getDisplayMetrics());root=screen.view();
                int w=px(size[0]),h=px(size[1]);root.measure(View.MeasureSpec.makeMeasureSpec(w,View.MeasureSpec.EXACTLY),View.MeasureSpec.makeMeasureSpec(h,View.MeasureSpec.EXACTLY));root.layout(0,0,w,h);
                View lanes=(View)field(screen,"lanes");check(lanes.getHeight()>px(150),"game stage must dominate viewport");
                for(String name:new String[]{"C2","B2","C3","B3","C4","B4","C5","B5","C6","B6"}){View key=find(root,name);check(key!=null&&key.getWidth()>0,"game key missing");android.graphics.Rect rect=new android.graphics.Rect(0,0,key.getWidth(),key.getHeight());((ViewGroup)root).offsetDescendantRectToMyCoords(key,rect);check(rect.left>=0&&rect.right<=w&&rect.bottom<=h,"game key outside window");check(key.getHeight()>=px(48),"key touch height");}
                View overlay=(View)field(screen,"overlay");android.graphics.Rect rect=new android.graphics.Rect(0,0,overlay.getWidth(),overlay.getHeight());((ViewGroup)root).offsetDescendantRectToMyCoords(overlay,rect);check(rect.left>=0&&rect.right<=w&&rect.top>=0&&rect.bottom<=h,"ready panel outside viewport");
            }}finally{res.updateConfiguration(saved,res.getDisplayMetrics());}
            find(root,"开始").performClick();RhythmEngine engine=(RhythmEngine)field(screen,"engine");check(engine!=null,"offline game failed to start");
            Field origin=RhythmEngine.class.getDeclaredField("origin");origin.setAccessible(true);origin.setLong(engine,SystemClock.elapsedRealtime()-1000);
            View c=find(root,"C4");long now=SystemClock.uptimeMillis();MotionEvent down=MotionEvent.obtain(now,now,MotionEvent.ACTION_DOWN,px(8),px(8),0);c.dispatchTouchEvent(down);down.recycle();MotionEvent up=MotionEvent.obtain(now,now+10,MotionEvent.ACTION_UP,px(8),px(8),0);c.dispatchTouchEvent(up);up.recycle();
            check(engine.perfect==1,"native game touch did not judge");check((Long)field(screen,"phoneMask")==0,"touch release stuck");screen.pause("test");check(engine.paused(),"game pause failed");
        }finally{screen.close();}
    }
    private void playbackRegression()throws Exception{
        console.event("connected","播放器测试 · 无真实硬件");
        RhythmEngine.Chart chart=new RhythmEngine.Chart("play-test","Playback Test","",120,Arrays.asList(new RhythmEngine.Note(0,3000,14)));
        Method start=NativeConsole.class.getDeclaredMethod("startPlayback",RhythmEngine.Chart.class);start.setAccessible(true);start.invoke(console,chart);
        check((Boolean)field(console,"playbackWaiting"),"playback must wait for fresh board state");
        incoming(0x86,5,1,5,3,0,0,0,0,0,0,0,0,0,0,51,0,3,10,0,64,7,20);incoming(0x81,3,3,2,7,0,0,0,0);
        Method advance=NativeConsole.class.getDeclaredMethod("advancePlayback");advance.setAccessible(true);advance.invoke(console);
        ScorePlayer player=(ScorePlayer)field(console,"player");check(player.state==ScorePlayer.PLAYING&&(Long)field(console,"requested")==1L<<14,"playback did not publish note gate");
        Method page=NativeConsole.class.getDeclaredMethod("changePage",int.class);page.setAccessible(true);page.invoke(console,1);
        check(field(console,"player")==player&&player.state==ScorePlayer.PLAYING,"timbre page must preserve playback");
        Field looping=NativeConsole.class.getDeclaredField("playbackLooping");looping.setAccessible(true);looping.setBoolean(console,true);player.start(SystemClock.elapsedRealtime()-chart.end-1);advance.invoke(console);check(player.state==ScorePlayer.PLAYING,"loop must restart timeline");looping.setBoolean(console,false);
        console.pause();check(player.state==ScorePlayer.PAUSED&&(Long)field(console,"requested")==0,"background must pause and release playback");console.resume();
        Method queue=NativeConsole.class.getDeclaredMethod("queuePlayback",boolean.class);queue.setAccessible(true);queue.invoke(console,true);
        incoming(0x86,5,1,5,3,0,0,0,0,0,0,0,0,0,0,51,0,3,10,0,64,7,20);incoming(0x81,3,3,2,7,0,0,0,0);advance.invoke(console);
        check(player.state==ScorePlayer.PLAYING,"resume should wait then continue");
        console.event("disconnected","播放器断连测试");check(player.state==ScorePlayer.PAUSED&&(Long)field(console,"requested")==0,"disconnect must pause and release");
        Method stop=NativeConsole.class.getDeclaredMethod("stopPlayback");stop.setAccessible(true);stop.invoke(console);check(player.state==ScorePlayer.STOPPED,"stop must reset timeline");
    }
    private void keyMappingRegression()throws Exception{
        final KeyMapEditor[] holder=new KeyMapEditor[1];final int[] original=new int[35];for(int i=0;i<35;i++)original[i]=i;
        final int packets=sent.size();
        runOnMainSync(()->{holder[0]=new KeyMapEditor(activity,original,false);holder[0].setBackgroundColor(0xffeff3fa);activity.setContentView(holder[0]);});waitForIdleSync();SystemClock.sleep(300);
        clearSystemBootDialog();
        KeyMapEditor editor=holder[0];snapshot("00-keymap-before-drag");final int[] from=new int[2],to=new int[2];
        runOnMainSync(()->{editor.pads[28].getLocationOnScreen(from);editor.pads[7].getLocationOnScreen(to);from[0]+=editor.pads[28].getWidth()/2;from[1]+=editor.pads[28].getHeight()/2;to[0]+=editor.pads[7].getWidth()/2;to[1]+=editor.pads[7].getHeight()/2;});
        long down=SystemClock.uptimeMillis();MotionEvent event=MotionEvent.obtain(down,down,MotionEvent.ACTION_DOWN,from[0],from[1],0);event.setSource(InputDevice.SOURCE_TOUCHSCREEN);check(getUiAutomation().injectInputEvent(event,true),"pointer injection failed");event.recycle();
        final boolean[] dragStarted={false};long dragDeadline=SystemClock.uptimeMillis()+5000;
        while(!dragStarted[0]&&SystemClock.uptimeMillis()<dragDeadline){runOnMainSync(()->{try{dragStarted[0]=(Integer)field(editor,"dragging")==28;}catch(Exception e){throw new RuntimeException(e);}});if(!dragStarted[0])SystemClock.sleep(50);}
        check(dragStarted[0],"native long press did not begin drag at "+Arrays.toString(from));
        for(int step=1;step<=12;step++){event=MotionEvent.obtain(down,SystemClock.uptimeMillis(),MotionEvent.ACTION_MOVE,from[0]+(to[0]-from[0])*step/12f,from[1]+(to[1]-from[1])*step/12f,0);event.setSource(InputDevice.SOURCE_TOUCHSCREEN);check(getUiAutomation().injectInputEvent(event,true),"pointer injection failed");event.recycle();SystemClock.sleep(80);}
        event=MotionEvent.obtain(down,SystemClock.uptimeMillis(),MotionEvent.ACTION_UP,to[0],to[1],0);event.setSource(InputDevice.SOURCE_TOUCHSCREEN);check(getUiAutomation().injectInputEvent(event,true),"pointer injection failed");event.recycle();waitForIdleSync();
        long dropDeadline=SystemClock.uptimeMillis()+3000;
        while(editor.draft.note(7)!=28&&SystemClock.uptimeMillis()<dropDeadline)SystemClock.sleep(50);
        snapshot("00-keymap-after-drag");
        runOnMainSync(()->{check(editor.draft.note(7)==28&&editor.draft.note(28)==7,"native drag C6 to C3 failed");check(editor.enabled.isChecked(),"drag must enable custom mapping");check(original[7]==7&&original[28]==28,"draft modified live mapping");check(sent.size()==packets,"editing sent a note");});
        snapshot("09-key-swap");
        runOnMainSync(()->{editor.pads[7].performClick();editor.pads[28].performClick();check(editor.draft.note(7)==7&&editor.draft.note(28)==28,"accessible tap swap failed");activity.setContentView(console.root);});waitForIdleSync();
    }
    @SuppressWarnings("unchecked") private void offlineRegression()throws Exception{
        OfflinePracticeScreen screen=(OfflinePracticeScreen)field(console,"offline");
        runOnMainSync(()->{try{console.event("connected","练习测试 · 无实体板卡");screen.open((List<RhythmEngine.Chart>)field(console,"rhythmCharts"));}catch(Exception e){throw new RuntimeException(e);}});
        waitForIdleSync();snapshot("10-offline-library");
        OnlineScores source=(OnlineScores)field(screen,"catalog");
        byte[] midi=source.download(source.entries.get(0)); // real HTTPS or verified production cache
        OfflineScore parsed=new OfflineScore(new MidiScore(midi));
        Method show=OfflinePracticeScreen.class.getDeclaredMethod("showPreview",OfflineScore.class,String.class,String.class);show.setAccessible(true);
        runOnMainSync(()->{try{show.invoke(screen,parsed,"Menuet","Mutopia · Public Domain · 缓存已校验");check(!((Button)field(screen,"upload")).isEnabled(),"old firmware must not upload");Field q=OfflinePracticeScreen.class.getDeclaredField("queryStarted");q.setAccessible(true);q.setLong(screen,SystemClock.elapsedRealtime()-9000);screen.tick();check(((TextView)field(screen,"readiness")).getText().toString().contains("新版位流"),"missing capability timeout explanation");((Button)field(screen,"recheck")).performClick();check(((TextView)field(screen,"readiness")).getText().toString().contains("检测"),"capability retry feedback");incoming(0x8b,1,0,0,120,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0);}catch(Exception e){throw new RuntimeException(e);}});
        waitForIdleSync();snapshot("11-offline-adaptation");
        runOnMainSync(()->{try{
            Button upload=(Button)field(screen,"upload");check(upload.isEnabled(),"new firmware upload disabled");check(upload.getHeight()>=px(48),"upload touch target too short");
            int before=sent.size();upload.performClick();int received=0,total=0,token=0;boolean committed=false;
            for(int i=before;i<sent.size();i++){byte[] packet=sent.get(i);int c=packet[1]&255;
                if(c==0x53){total=(packet[4]&255)|((packet[5]&255)<<8);token=packet[10]&255;incoming(0x8b,1,8,0,120,0,0,0,total&255,total>>8,token,0,0,0,0,0,0,0,0,0,0);}
                else if(c==0x54){int index=(packet[4]&255)|((packet[5]&255)<<8);check(index==received,"UI upload sequence");received++;incoming(0x8b,1,8,0,120,0,received&255,received>>8,total&255,total>>8,token,0,0,0,0,0,0,0,0,0,0);}
                else if(c==0x55){check(received==total,"UI commit before complete");committed=true;incoming(0x8b,1,4,3,120,0,received&255,received>>8,total&255,total>>8,token,0,0,0,0,0,0,0,0,0,0);}
            }
            check(committed,"UI never committed");TextView confirmed=(TextView)field(screen,"transferText");check(confirmed.getText().toString().contains("已校验"),"UI success before board validation");
            confirmed.requestRectangleOnScreen(new android.graphics.Rect(0,0,confirmed.getWidth(),confirmed.getHeight()),true);
        }catch(Exception e){throw new RuntimeException(e);}});
        waitForIdleSync();snapshot("12-offline-upload-confirmed");
        runOnMainSync(()->{try{((Dialog)field(screen,"dialog")).dismiss();console.event("disconnected","测试结束");}catch(Exception e){throw new RuntimeException(e);}});
    }
    private void confirmTestDraftReplacement(){
        android.view.accessibility.AccessibilityNodeInfo root=getUiAutomation().getRootInActiveWindow();
        if(root!=null){if(!root.findAccessibilityNodeInfosByText("替换当前曲谱").isEmpty()){
            boolean clicked=false;for(android.view.accessibility.AccessibilityNodeInfo node:root.findAccessibilityNodeInfosByText("新建"))
                if("新建".contentEquals(node.getText()))clicked|=node.performAction(android.view.accessibility.AccessibilityNodeInfo.ACTION_CLICK);
            check(clicked,"test draft confirmation unavailable");
        }root.recycle();}waitForIdleSync();
    }
    private void liveToolsRegression()throws Exception{
        runOnMainSync(()->{try{
            value("page",0);rebuild();console.event("connected","实时工具测试 · 注入测试采样");
            check(!find(console.root,"3×7 · 21键").isEnabled(),"old firmware test enabled");
            incoming(0x8c,1,3,0,0,0,0,0,0);
            for(int mode=3;mode>=1;mode--){
                String label=mode==3?"3×7 · 21键":mode==2?"4×7 · 28键":"5×7 · 35键";
                int before=sent.size();find(console.root,label).performClick();boolean found=false;
                for(int i=before;i<sent.size();i++){byte[] p=sent.get(i);if((p[1]&255)==0x57&&(p[3]&255)==mode)found=true;}
                check(found,"simultaneous test command missing");
                incoming(0x8c,1,3,mode,136,19,mode==1?35:mode==2?28:21,1,0);
                check(field(console,"confirmation")==null,"test acknowledgement not resolved");
            }
            find(console.root,"停止全键测试").performClick();check(sent.stream().anyMatch(p->(p[1]&255)==0x57&&p[3]==0),"stop command missing");
            incoming(0x8c,1,3,0,0,0,0,0,0);
            for(int n=0;n<4;n++){int[] d=new int[36];d[0]=1;d[1]=1;d[2]=n;d[3]=4;
                for(int i=0;i<16;i++){double angle=(n*16+i)*Math.PI/16;d[4+i*2]=128+(int)(90*Math.sin(angle));d[5+i*2]=128+(int)(70*Math.sin(angle-.8));}incoming(0x8d,d);}
            LiveToolsState state=(LiveToolsState)field(console,"liveTools");check(state.points!=null,"complete PCM absent");
            View entry=find(console.root,"实时李萨如");check(entry!=null&&entry.isClickable(),"visible live entry missing");entry.performClick();
            LiveToolsPanel panel=(LiveToolsPanel)field(console,"liveDialogPanel");TextView banner=new TextView(activity);banner.setText("自动测试采样 · 无实体板卡");panel.addView(banner,0);
        }catch(Exception e){throw new RuntimeException(e);}});
        waitForIdleSync();
        final Handler pulse=new Handler(Looper.getMainLooper());final Runnable renew=()->{try{LiveToolsState st=(LiveToolsState)field(console,"liveTools");st.xyAt=SystemClock.elapsedRealtime();((LiveToolsPanel)field(console,"liveDialogPanel")).refresh();}catch(Exception e){throw new RuntimeException(e);}};
        runOnMainSync(()->{try{LiveToolsPanel panel=(LiveToolsPanel)field(console,"liveDialogPanel");View plot=(View)field(panel,"plot");plot.requestRectangleOnScreen(new android.graphics.Rect(0,0,plot.getWidth(),plot.getHeight()),true);renew.run();}catch(Exception e){throw new RuntimeException(e);}});
        snapshot("13-live-pcm-test-fixture");
        runOnMainSync(()->{try{renew.run();find((View)field(console,"liveDialogPanel"),"放大观看").performClick();}catch(Exception e){throw new RuntimeException(e);}});waitForIdleSync();SystemClock.sleep(500);
        runOnMainSync(()->{try{renew.run();View large=(View)field(field(console,"liveDialogPanel"),"largePlot");check(large!=null&&large.getHeight()>large.getRootView().getHeight()*.55f&&large.getWidth()>large.getRootView().getWidth()*.85f,"large plot too small: "+(large==null?"null":large.getWidth()+"x"+large.getHeight()+" in "+large.getRootView().getWidth()+"x"+large.getRootView().getHeight()));}catch(Exception e){throw new RuntimeException(e);}});snapshot("15-large-lissajous-test-fixture");
        android.view.accessibility.AccessibilityNodeInfo expanded=getUiAutomation().getRootInActiveWindow();boolean returned=false;
        for(android.view.accessibility.AccessibilityNodeInfo node:expanded.findAccessibilityNodeInfosByText("返回演奏"))if("返回演奏".contentEquals(node.getText()))returned|=node.performAction(android.view.accessibility.AccessibilityNodeInfo.ACTION_CLICK);expanded.recycle();check(returned,"large plot return unavailable");waitForIdleSync();
        runOnMainSync(()->{try{
            LiveToolsState state=(LiveToolsState)field(console,"liveTools");state.xyAt=SystemClock.elapsedRealtime()-2000;
            ((LiveToolsPanel)field(console,"liveDialogPanel")).refresh();check(find((View)field(console,"liveDialogPanel"),"音频数据已过期")!=null,"stale sample not labelled");
        }catch(Exception e){throw new RuntimeException(e);}});snapshot("14-live-expired");
        android.view.accessibility.AccessibilityNodeInfo root=getUiAutomation().getRootInActiveWindow();boolean closed=false;
        if(root!=null){for(android.view.accessibility.AccessibilityNodeInfo node:root.findAccessibilityNodeInfosByText("关闭"))if("关闭".contentEquals(node.getText()))closed|=node.performAction(android.view.accessibility.AccessibilityNodeInfo.ACTION_CLICK);root.recycle();}
        check(closed,"live tools dialog close unavailable");waitForIdleSync();
        runOnMainSync(()->{try{
            check(field(console,"liveDialogPanel")==null,"closed dialog still active");
            LiveToolsPanel embedded=(LiveToolsPanel)field(console,"livePanel");
            check(embedded!=null&&embedded.isAttachedToWindow(),"closing dialog lost embedded plot");
            incoming(0x8c,1,3,0,0,0,0,0,0);
            for(int n=0;n<4;n++){int[] d=new int[36];d[0]=1;d[1]=2;d[2]=n;d[3]=4;java.util.Arrays.fill(d,4,36,144);incoming(0x8d,d);}
            check(find(embedded,"实时音频 · 8 Hz")!=null,"embedded plot stopped refreshing after close");
            Field sub=NativeConsole.class.getDeclaredField("lastLiveSubscription");sub.setAccessible(true);sub.setLong(console,0);
            int before=sent.size();Method tick=NativeConsole.class.getDeclaredMethod("tick");tick.setAccessible(true);tick.invoke(console);
            check(sent.subList(before,sent.size()).stream().anyMatch(p->(p[1]&255)==0x59&&p[3]==1),"embedded subscription lost after close");
        }catch(Exception e){throw new RuntimeException(e);}});
        final LiveToolsPanel[] detached=new LiveToolsPanel[1];
        runOnMainSync(()->{try{find(console.root,"实时李萨如").performClick();detached[0]=(LiveToolsPanel)field(console,"liveDialogPanel");find(detached[0],"放大观看").performClick();}catch(Exception e){throw new RuntimeException(e);}});waitForIdleSync();
        runOnMainSync(()->console.relayout());waitForIdleSync();
        runOnMainSync(()->{try{check(field(detached[0],"largeDialog")==null,"relayout left an orphaned large portrait");check(field(console,"liveDialogPanel")==null&&field(console,"livePanel")!=null,"relayout lost embedded portrait");}catch(Exception e){throw new RuntimeException(e);}});
        runOnMainSync(()->{console.event("disconnected","实时工具测试结束");check(!find(console.root,"5×7 · 35键").isEnabled(),"disconnected test enabled");});
    }
    private int[] recMeta(byte[] bytes,int state,int id,int samples){java.nio.ByteBuffer b=java.nio.ByteBuffer.allocate(24).order(java.nio.ByteOrder.LITTLE_ENDIAN);b.put(new byte[]{1,1,(byte)state,1}).putShort((short)id).putShort((short)12817).putInt(samples).putInt(bytes.length).putInt((int)RecordingTransfer.crc32(bytes)).putInt(384512);int[] out=new int[24];for(int i=0;i<24;i++)out[i]=b.array()[i]&255;return out;}
    private void recordingRegression()throws Exception{
        final Button[] dialogStart={null};
        RecordingScreen r=(RecordingScreen)field(console,"audioRecording");byte[] bytes=new byte[6409];for(int i=0;i<bytes.length;i++)bytes[i]=(byte)(i%6==0?0x77:i%6==3?0xff:0);
        runOnMainSync(()->{try{
            value("page",0);rebuild();console.event("connected","录音界面测试 · 模拟数据，无实体板卡");Method show=NativeConsole.class.getDeclaredMethod("showRecording");show.setAccessible(true);show.invoke(console);dialogStart[0]=(Button)field(r,"start");
            check(!((Button)field(r,"start")).isEnabled(),"old firmware recording enabled");incoming(0x8e,recMeta(new byte[0],0,42,0));((Button)field(r,"start")).performClick();
            byte[] command=null;for(byte[] p:sent)if((p[1]&255)==0x5b)command=p;check(command!=null&&command[3]==1,"record start command missing");int id=(command[4]&255)|(command[5]&255)<<8;
            incoming(0x8e,recMeta(new byte[0],1,id,0));check(((Button)field(r,"stop")).isEnabled(),"recording stop disabled");((Button)field(r,"stop")).performClick();check(sent.get(sent.size()-1)[3]==0,"stop command missing");incoming(0x8e,recMeta(bytes,2,id,12817));((Button)field(r,"download")).performClick();
            for(int offset=0;offset<bytes.length;offset+=64){int n=Math.min(64,bytes.length-offset);int[] d=new int[n+7];d[0]=1;d[1]=id&255;d[2]=id>>8;d[3]=offset&255;d[4]=offset>>8;d[5]=offset>>16;d[6]=n;for(int j=0;j<n;j++)d[7+j]=bytes[offset+j]&255;incoming(0x8f,d);}
            check(!r.transfer.downloading&&r.transfer.position==bytes.length,"record UI incomplete transfer");check(((Button)field(r,"play")).isEnabled()&&((Button)field(r,"export")).isEnabled(),"validated local WAV unavailable");
            File saved=(File)field(r,"saved");check(saved.length()==44+12817*2,"wrong WAV length");File dest=new File(activity.getCacheDir(),"test-record-export.wav");r.exportResult(new Intent().setData(android.net.Uri.fromFile(dest)));check(Arrays.equals(java.nio.file.Files.readAllBytes(saved.toPath()),java.nio.file.Files.readAllBytes(dest.toPath())),"WAV export differs");
            TextView status=(TextView)field(r,"status");status.setText("自动测试音频 · 分包回传及 WAV 导出通过 · 无实体板卡");
        }catch(Exception e){throw new RuntimeException(e);}});snapshot("16-recording-returned-test-fixture");
        runOnMainSync(()->{try{((Button)field(r,"play")).performClick();}catch(Exception e){throw new RuntimeException(e);}});SystemClock.sleep(300);
        runOnMainSync(()->{try{check(field(r,"player")!=null,"WAV MediaPlayer failed");r.background();check(field(r,"player")==null,"background playback leak");console.event("disconnected","录音断线测试");check(!((Button)field(r,"start")).isEnabled()&&!dialogStart[0].isEnabled()&&((Button)field(r,"play")).isEnabled(),"offline cache or capability guard failed");}catch(Exception e){throw new RuntimeException(e);}});snapshot("17-recording-offline-cache");
    }
    public void onStart(){Bundle result=new Bundle();try{
        clearSystemBootDialog();
        Intent intent=new Intent(Intent.ACTION_MAIN).setClassName(getTargetContext(),"com.zitan.fpga.matrix.MainActivity").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        activity=(MainActivity)startActivitySync(intent);
        runOnMainSync(()->{try{Field f=MainActivity.class.getDeclaredField("console");f.setAccessible(true);((NativeConsole)f.get(activity)).destroy();console=new NativeConsole(activity,new NativeConsole.Transport(){public void scan(){}public void disconnect(){console.event("disconnected","测试断开");}public void send(byte[] p){sent.add(p);}});f.set(activity,console);activity.setContentView(console.root);}catch(Exception e){throw new RuntimeException(e);}});
        runOnMainSync(()->{try{layoutRegression();envelopeRegression();rhythmRegression();}catch(Exception e){throw new RuntimeException(e);}});
        keyMappingRegression();
        snapshot("01-performance-offline");click("音色");snapshot("02-instruments");click("包络");snapshot("03-envelope");click("空间");snapshot("04-effects");click("曲谱");snapshot("05-scores");click("管理");click("新建练习");confirmTestDraftReplacement();snapshot("06-local-score");click("设备");snapshot("07-device");
        runOnMainSync(()->{try{
            JSONObject score=new JSONObject("{\"version\":1,\"title\":\"Test\",\"bpm\":90,\"notes\":[{\"beat\":0,\"duration\":1,\"midi\":60}]}");NativeConsole.validateScore(score);score.put("bpm",900);boolean rejected=false;try{NativeConsole.validateScore(score);}catch(Exception e){rejected=true;}check(rejected,"invalid tempo accepted");
        }catch(Exception e){throw new RuntimeException(e);}});
        runOnMainSync(()->{console.event("connected","测试传输 · 无真实硬件");incoming(0x86,5,1,5,3,2,0,1,0,0,0,4,0,0,0,51,0,3,10,0,64,7,20);incoming(0x81,3,3,2,7,0,0,0,0);incoming(0x87,1,3,0,0,9,16,0,32,0,32,9,16,0,0);incoming(0x88,1,1,0,0,0,32,0,0);incoming(0x89,1,1,2,1,2,1,4,0);});
        click("演奏");snapshot("08-injected-hardware-state");
        runOnMainSync(()->{View c4=find(console.root,"C4");check(c4!=null,"C4 missing");c4.performClick();check(sent.stream().anyMatch(p->(p[1]&255)==0x21&&(p[4]&64)!=0),"C4 gate not sent");});SystemClock.sleep(400);
        runOnMainSync(()->{byte[] latest=null;for(byte[] p:sent)if((p[1]&255)==0x21)latest=p;check(latest!=null&&latest[3]==0&&latest[4]==0&&latest[5]==0&&latest[6]==0&&latest[7]==0,"accessibility click must release");console.pause();console.resume();console.event("disconnected","测试断开");});
        runOnMainSync(()->{try{playbackRegression();}catch(Exception e){throw new RuntimeException(e);}});
        click("音色");click("包络");runOnMainSync(()->check(!find(console.root,"应用包络").isEnabled(),"disconnected apply enabled"));
        offlineRegression();liveToolsRegression();recordingRegression();
        result.putString("stream","PASS: large portrait open/return, recording controls, long-frame transfer, WAV cache/export/playback and offline availability; simultaneous 21/28/35 commands, capability gating, stop/ack, coherent live PCM and expired/disconnect states; native C6/C3 drag and tap swaps, draft isolation, four native pages, sound tabs, local score validation, remote gates, disconnect guard, online MIDI/cache, offline adaptation, capability guard and complete upload acknowledgement. Screenshots saved in external files/native-review. OS boot dialogs acknowledged: "+systemBootDialogs+".\n");finish(Activity.RESULT_OK,result);
    }catch(Throwable e){result.putString("stream","FAIL: "+android.util.Log.getStackTraceString(e));finish(Activity.RESULT_CANCELED,result);}}
}
