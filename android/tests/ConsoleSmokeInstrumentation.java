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
    private MainActivity activity; private NativeConsole console;
    private final List<byte[]> sent=new ArrayList<>();
    public void onCreate(Bundle b){super.onCreate(b);start();}
    private void check(boolean ok,String msg){if(!ok)throw new AssertionError(msg);}
    private View find(View v,String text){if(v instanceof TextView&&((TextView)v).getText().toString().equals(text))return v;if(v instanceof ViewGroup){ViewGroup g=(ViewGroup)v;for(int i=0;i<g.getChildCount();i++){View r=find(g.getChildAt(i),text);if(r!=null)return r;}}return null;}
    private void click(String title){runOnMainSync(()->{View v=find(console.root,title);check(v!=null,"missing "+title);if(!v.isClickable())v=(View)v.getParent();check(v.isEnabled(),"disabled "+title);v.performClick();});waitForIdleSync();}
    private void snapshot(String name)throws Exception{waitForIdleSync();SystemClock.sleep(450);Bitmap b=getUiAutomation().takeScreenshot();check(b!=null,"screenshot");File dir=new File(getTargetContext().getExternalFilesDir(null),"native-review");dir.mkdirs();try(FileOutputStream out=new FileOutputStream(new File(dir,name+".png"))){b.compress(Bitmap.CompressFormat.PNG,100,out);}b.recycle();}
    private void incoming(int cmd,int... data){byte[] p=InstrumentProtocol.packet(cmd,data);StringBuilder hex=new StringBuilder();for(byte b:p)hex.append(String.format(Locale.ROOT,"%02x",b&255));console.event("data",hex.toString());}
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
        runOnMainSync(()->{holder[0]=new KeyMapEditor(activity,original,false);activity.setContentView(holder[0]);});waitForIdleSync();SystemClock.sleep(300);
        KeyMapEditor editor=holder[0];final int[] from=new int[2],to=new int[2];
        runOnMainSync(()->{editor.pads[28].getLocationOnScreen(from);editor.pads[7].getLocationOnScreen(to);from[0]+=editor.pads[28].getWidth()/2;from[1]+=editor.pads[28].getHeight()/2;to[0]+=editor.pads[7].getWidth()/2;to[1]+=editor.pads[7].getHeight()/2;});
        long down=SystemClock.uptimeMillis();MotionEvent event=MotionEvent.obtain(down,down,MotionEvent.ACTION_DOWN,from[0],from[1],0);event.setSource(InputDevice.SOURCE_TOUCHSCREEN);check(getUiAutomation().injectInputEvent(event,true),"pointer injection failed");event.recycle();SystemClock.sleep(800);
        for(int step=1;step<=12;step++){event=MotionEvent.obtain(down,SystemClock.uptimeMillis(),MotionEvent.ACTION_MOVE,from[0]+(to[0]-from[0])*step/12f,from[1]+(to[1]-from[1])*step/12f,0);event.setSource(InputDevice.SOURCE_TOUCHSCREEN);check(getUiAutomation().injectInputEvent(event,true),"pointer injection failed");event.recycle();SystemClock.sleep(25);}
        event=MotionEvent.obtain(down,SystemClock.uptimeMillis(),MotionEvent.ACTION_UP,to[0],to[1],0);event.setSource(InputDevice.SOURCE_TOUCHSCREEN);check(getUiAutomation().injectInputEvent(event,true),"pointer injection failed");event.recycle();waitForIdleSync();SystemClock.sleep(350);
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
        runOnMainSync(()->{try{show.invoke(screen,parsed,"Menuet","Mutopia · Public Domain · 缓存已校验");check(!((Button)field(screen,"upload")).isEnabled(),"old firmware must not upload");incoming(0x8b,1,0,0,120,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0);}catch(Exception e){throw new RuntimeException(e);}});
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
    public void onStart(){Bundle result=new Bundle();try{
        Intent intent=new Intent(Intent.ACTION_MAIN).setClassName(getTargetContext(),"com.zitan.fpga.matrix.MainActivity").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        activity=(MainActivity)startActivitySync(intent);
        runOnMainSync(()->{try{Field f=MainActivity.class.getDeclaredField("console");f.setAccessible(true);((NativeConsole)f.get(activity)).destroy();console=new NativeConsole(activity,new NativeConsole.Transport(){public void scan(){}public void disconnect(){console.event("disconnected","测试断开");}public void send(byte[] p){sent.add(p);}});f.set(activity,console);activity.setContentView(console.root);}catch(Exception e){throw new RuntimeException(e);}});
        runOnMainSync(()->{try{layoutRegression();envelopeRegression();rhythmRegression();}catch(Exception e){throw new RuntimeException(e);}});
        keyMappingRegression();
        snapshot("01-performance-offline");click("音色");snapshot("02-instruments");click("包络");snapshot("03-envelope");click("空间");snapshot("04-effects");click("曲谱");snapshot("05-scores");click("管理");click("新建练习");snapshot("06-local-score");click("设备");snapshot("07-device");
        runOnMainSync(()->{try{
            JSONObject score=new JSONObject("{\"version\":1,\"title\":\"Test\",\"bpm\":90,\"notes\":[{\"beat\":0,\"duration\":1,\"midi\":60}]}");NativeConsole.validateScore(score);score.put("bpm",900);boolean rejected=false;try{NativeConsole.validateScore(score);}catch(Exception e){rejected=true;}check(rejected,"invalid tempo accepted");
        }catch(Exception e){throw new RuntimeException(e);}});
        runOnMainSync(()->{console.event("connected","测试传输 · 无真实硬件");incoming(0x86,5,1,5,3,2,0,1,0,0,0,4,0,0,0,51,0,3,10,0,64,7,20);incoming(0x81,3,3,2,7,0,0,0,0);incoming(0x87,1,3,0,0,9,16,0,32,0,32,9,16,0,0);incoming(0x88,1,1,0,0,0,32,0,0);incoming(0x89,1,1,2,1,2,1,4,0);});
        click("演奏");snapshot("08-injected-hardware-state");
        runOnMainSync(()->{View c4=find(console.root,"C4");check(c4!=null,"C4 missing");c4.performClick();check(sent.stream().anyMatch(p->(p[1]&255)==0x21&&(p[4]&64)!=0),"C4 gate not sent");});SystemClock.sleep(400);
        runOnMainSync(()->{byte[] latest=null;for(byte[] p:sent)if((p[1]&255)==0x21)latest=p;check(latest!=null&&latest[3]==0&&latest[4]==0&&latest[5]==0&&latest[6]==0&&latest[7]==0,"accessibility click must release");console.pause();console.resume();console.event("disconnected","测试断开");});
        runOnMainSync(()->{try{playbackRegression();}catch(Exception e){throw new RuntimeException(e);}});
        click("音色");click("包络");runOnMainSync(()->check(!find(console.root,"应用包络").isEnabled(),"disconnected apply enabled"));
        offlineRegression();
        result.putString("stream","PASS: native C6/C3 drag and tap swaps, draft isolation, four native pages, sound tabs, local score validation, remote gates, disconnect guard, online MIDI/cache, offline adaptation, capability guard and complete upload acknowledgement. Screenshots saved in external files/native-review.\n");finish(Activity.RESULT_OK,result);
    }catch(Throwable e){result.putString("stream","FAIL: "+android.util.Log.getStackTraceString(e));finish(Activity.RESULT_CANCELED,result);}}
}
