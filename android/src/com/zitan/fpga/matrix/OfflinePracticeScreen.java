package com.zitan.fpga.matrix;

import android.app.*;
import android.os.*;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.content.Intent;
import android.net.Uri;
import android.view.*;
import android.widget.*;
import java.util.*;
import java.util.function.BooleanSupplier;

/** Native online library and FPGA practice controls; no phone timing for practice. */
final class OfflinePracticeScreen {
    private final Activity activity;private final PracticeTransfer.Sender sender;private final BooleanSupplier linked;
    private final Handler handler=new Handler(Looper.getMainLooper());private final PracticeTransfer transfer;
    private OnlineScores catalog;private String loadError="";private PracticeTransfer.Status board;
    private Dialog dialog;private LinearLayout content,preview;private TextView state,transferText,analysis,readiness;private ProgressBar progress;
    private Button upload,cancel,start,pause,stop,tempo,recheck;private EditText bpm,from,until;private Spinner songs,tracks;private CheckBox fit;
    private OfflineScore source;private OfflineScore.Adapted adapted;private boolean destroyed,downloading,updating;private String lastTransfer="确认适配结果后，再传入板卡。";
    private long queryStarted;private int queries;private boolean wasLinked;
    private int done,total;private List<RhythmEngine.Chart> local=new ArrayList<>();
    OfflinePracticeScreen(Activity a,PracticeTransfer.Sender s,BooleanSupplier connected){activity=a;sender=s;linked=connected;
        transfer=new PracticeTransfer(s,(d,t,m)->{done=d;total=t;lastTransfer=m;refresh();});
        try{catalog=new OnlineScores(a);}catch(Exception e){loadError=e.getMessage();}
    }
    private int dp(int x){return Math.round(x*activity.getResources().getDisplayMetrics().density);}
    private LinearLayout column(){LinearLayout l=new LinearLayout(activity);l.setOrientation(1);return l;}
    private GradientDrawable shape(int color){GradientDrawable d=new GradientDrawable();d.setColor(color);d.setCornerRadius(dp(16));return d;}
    private TextView text(String s,int size,int color){TextView v=new TextView(activity);v.setText(s);v.setTextSize(size);v.setTextColor(color);v.setLineSpacing(dp(4),1);return v;}
    private void add(LinearLayout to,View v){LinearLayout.LayoutParams lp=new LinearLayout.LayoutParams(-1,-2);lp.bottomMargin=dp(12);to.addView(v,lp);}
    private Button button(String s,Runnable action){Button b=new Button(activity);b.setText(s);b.setAllCaps(false);b.setTextSize(15);b.setMinHeight(dp(48));b.setTextColor(0xff304fbc);b.setBackgroundTintList(android.content.res.ColorStateList.valueOf(0xffe3eaff));b.setOnClickListener(v->action.run());return b;}
    private EditText number(String label,int value,LinearLayout parent){add(parent,text(label,14,0xff536580));EditText e=new EditText(activity);e.setText(String.valueOf(value));e.setInputType(android.text.InputType.TYPE_CLASS_NUMBER);e.setMinHeight(dp(48));e.setTextColor(0xff283858);e.setContentDescription(label);add(parent,e);return e;}
    private Spinner spinner(String[] names,LinearLayout parent){Spinner s=new Spinner(activity);ArrayAdapter<String> adapter=new ArrayAdapter<>(activity,android.R.layout.simple_spinner_dropdown_item,names);s.setAdapter(adapter);s.setMinimumHeight(dp(48));add(parent,s);return s;}
    void open(List<RhythmEngine.Chart> charts){local=new ArrayList<>(charts);if(dialog!=null&&dialog.isShowing()){dialog.dismiss();}
        dialog=new Dialog(activity);ScrollView scroll=new ScrollView(activity);content=column();content.setPadding(dp(20),dp(20),dp(20),dp(30));content.setBackgroundColor(0xffeff3fa);scroll.addView(content);dialog.setContentView(scroll);
        add(content,text("把练习留在琴上",25,0xff283858));add(content,text("下载后先检查音域，再传入板卡。手机断开仍可跟弹。",14,0xff536580));add(content,button("返回曲库",()->dialog.dismiss()));
        LinearLayout card=column();card.setPadding(dp(18),dp(18),dp(18),dp(18));card.setBackground(shape(Color.WHITE));add(content,card);
        add(card,text("脱机练习 · C3–B5",21,0xff283858));state=text("等待板卡练习能力回读",15,0xff536580);add(card,state);recheck=button("重新检测板卡",()->{board=null;queryBoard();refresh();});add(card,recheck);
        songs=spinner(new String[]{"音阶练习","小星星","节奏练习","下载曲谱"},card);
        songs.setOnItemSelectedListener(new AdapterView.OnItemSelectedListener(){public void onNothingSelected(AdapterView<?> p){}public void onItemSelected(AdapterView<?> p,View v,int pos,long id){if(updating||board==null||!linked.getAsBoolean())return;if(pos==3&&!board.ready){state.setText("先完整传入一首曲谱，板卡校验后才可选择");return;}if(pos!=board.song)sender.send(0x51,pos);}});
        bpm=number("速度（30–240 BPM）",board==null?120:board.bpm,card);tempo=button("设置速度",()->{try{int b=Integer.parseInt(bpm.getText().toString());if(b<30||b>240)throw new Exception();sender.send(0x52,b,0);}catch(Exception e){state.setText("速度需为 30–240 BPM");}});add(card,tempo);
        start=button("开始 / 继续",()->sender.send(0x50,1));pause=button("暂停",()->sender.send(0x50,2));stop=button("停止",()->sender.send(0x50,0));add(card,start);add(card,pause);add(card,stop);
        add(card,text("四拍预备后开始。左灯提前闪烁、到音常亮，右灯表示实际按下。声音由你演奏；进入触摸菜单会冻结计时。下载曲谱来自手机或电脑传输，当前固件不读取 SD / TF 卡。",14,0xff536580));
        add(content,text("在线曲库",22,0xff283858));add(content,text("Mutopia Project · 公开 MIDI · 本地缓存",14,0xff536580));
        if(catalog==null)add(content,text(loadError,14,0xffa8484e));else for(OnlineScores.Entry entry:catalog.entries){
            LinearLayout row=column();row.setPadding(dp(16),dp(16),dp(16),dp(12));row.setBackground(shape(Color.WHITE));add(content,row);
            TextView title=text(entry.title,18,0xff283858);title.setTypeface(Typeface.DEFAULT,Typeface.BOLD);add(row,title);add(row,text(entry.composer+"\n"+entry.license+" · "+entry.credit,13,0xff536580));
            Button b=button(catalog.cached(entry)?"打开缓存":"下载并适配",()->{});b.setOnClickListener(v->download(entry,b));add(row,b);
            add(row,button("来源与许可",()->activity.startActivity(new Intent(Intent.ACTION_VIEW,Uri.parse(entry.page)))));
        }
        add(content,button("从 App 本地曲库选择",()->{if(local.isEmpty()){Toast.makeText(activity,"先在曲谱页导入 MIDI / JSON",Toast.LENGTH_SHORT).show();return;}String[] titles=new String[local.size()];for(int i=0;i<titles.length;i++)titles[i]=local.get(i).title;new AlertDialog.Builder(activity).setTitle("选择已导入曲谱").setItems(titles,(d,n)->showPreview(new OfflineScore(local.get(n)),local.get(n).title,local.get(n).subtitle)).show();}));
        preview=column();add(content,preview);if(source!=null)buildPreview();
        dialog.show();Window w=dialog.getWindow();if(w!=null){w.setLayout(-1,-1);w.setStatusBarColor(0xffeff3fa);w.setNavigationBarColor(0xffeff3fa);}
        if(linked.getAsBoolean()){wasLinked=true;queryBoard();}refresh();
    }
    private void download(OnlineScores.Entry e,Button b){if(downloading||transfer.busy)return;downloading=true;b.setEnabled(false);b.setText("下载中…");new Thread(()->{
        try{byte[] bytes=catalog.download(e);OfflineScore score=new OfflineScore(new MidiScore(bytes));handler.post(()->{if(destroyed)return;downloading=false;b.setEnabled(true);b.setText("打开缓存");showPreview(score,e.title,e.composer+" · "+e.license+" · "+catalog.lastSource+" · 已缓存");});}
        catch(Exception error){handler.post(()->{if(destroyed)return;downloading=false;b.setEnabled(true);b.setText("重试下载");new AlertDialog.Builder(activity).setTitle("下载未完成").setMessage(error.getMessage()).setPositiveButton("知道了",null).show();});}
    },"score-download").start();}
    private String title="",subtitle="";
    private void showPreview(OfflineScore score,String t,String sub){if(transfer.busy)return;source=score;title=t;subtitle=sub;buildPreview();preview.post(()->preview.requestRectangleOnScreen(new android.graphics.Rect(0,0,preview.getWidth(),dp(240)),false));}
    private void buildPreview(){if(preview==null||source==null)return;preview.removeAllViews();preview.setPadding(dp(16),dp(20),dp(16),dp(20));preview.setBackground(shape(Color.WHITE));
        add(preview,text(title,22,0xff283858));add(preview,text(subtitle,13,0xff536580));add(preview,text("音域适配",18,0xff283858));String[] names=new String[source.tracks.size()+1];names[0]="全部音轨";for(int i=0;i<source.tracks.size();i++)names[i+1]=source.tracks.get(i);tracks=spinner(names,preview);
        from=number("片段起点（秒）",0,preview);until=number("终点（0 为全曲）",0,preview);fit=new CheckBox(activity);fit.setText("适配到 C3–B5：超出音域移八度，黑键近似为相邻白键");fit.setTextColor(0xff536580);fit.setMinHeight(dp(48));add(preview,fit);
        add(preview,button("检查音域适配",this::analyze));analysis=text("",15,0xff283858);add(preview,analysis);
        upload=button("传入板卡",()->{if(adapted==null||board==null||!linked.getAsBoolean())return;transfer.start(adapted,SystemClock.elapsedRealtime());refresh();});add(preview,upload);readiness=text("",14,0xff536580);add(preview,readiness);
        cancel=button("取消传输",()->{sender.send(0x56,transfer.token);transfer.cancel("传输已取消；缓存保留，可重新上传");});add(preview,cancel);
        progress=new ProgressBar(activity,null,android.R.attr.progressBarStyleHorizontal);add(preview,progress);transferText=text(lastTransfer,14,0xff536580);add(preview,transferText);
        add(preview,text("最多 1024 个事件。下载槽断电清除，App 缓存保留。四点节拍为四拍分组，不代表原谱拍号。",13,0xff536580));
        android.text.TextWatcher changed=new android.text.TextWatcher(){public void beforeTextChanged(CharSequence s,int a,int c,int f){}public void onTextChanged(CharSequence s,int a,int b,int c){adapted=null;refresh();}public void afterTextChanged(android.text.Editable e){}};from.addTextChangedListener(changed);until.addTextChangedListener(changed);fit.setOnCheckedChangeListener((v,c)->{adapted=null;refresh();});tracks.setOnItemSelectedListener(new AdapterView.OnItemSelectedListener(){public void onNothingSelected(AdapterView<?> p){}public void onItemSelected(AdapterView<?> p,View v,int n,long id){adapted=null;analyze();}});analyze();
    }
    private void analyze(){adapted=null;try{adapted=source.adapt(tracks.getSelectedItemPosition()-1,fit.isChecked(),Long.parseLong(from.getText().toString())*1000,Long.parseLong(until.getText().toString())*1000);analysis.setText(adapted.summary());}catch(Exception e){analysis.setText(e.getMessage()==null?"片段时间无效":e.getMessage());}refresh();}
    private void queryBoard(){if(!linked.getAsBoolean()||transfer.busy)return;queryStarted=SystemClock.elapsedRealtime();queries=1;sender.send(0x48);}
    private String capability(){return SystemClock.elapsedRealtime()-queryStarted<8000?"正在检测板卡练习功能…":"板卡未返回练习功能。请确认已烧录新版位流，再重新检测；插入 SD / TF 卡不会启用此功能。";}
    private void refresh(){if(dialog==null)return;boolean enabled=linked.getAsBoolean()&&board!=null&&!transfer.busy;
        if(recheck!=null)recheck.setEnabled(linked.getAsBoolean()&&!transfer.busy);
        if(readiness!=null)readiness.setText(!linked.getAsBoolean()?"先连接板卡蓝牙，即可传入已适配的曲谱。":board==null?capability():transfer.busy?"正在传输，请保持蓝牙连接。":adapted==null?"请先完成音域适配检查。":"板卡已就绪，可以传入曲谱；完整校验后才能开始。");
        if(state!=null)state.setText(!linked.getAsBoolean()?"板卡未连接；已开始的脱机练习仍在板卡继续。":board==null?capability():(board.finished?"本轮完成":board.paused?"已暂停":board.active?(board.countIn?"四拍预备":"练习中"):"等待开始")+" · 第 "+(board.beat+1)+" 拍\n命中 "+board.hits+" · 漏音 "+board.misses);
        for(View v:new View[]{songs,bpm,tempo,start,pause,stop})if(v!=null)v.setEnabled(enabled);
        if(board!=null&&songs!=null){updating=true;songs.setSelection(board.song);updating=false;}
        if(board!=null&&bpm!=null&&!bpm.hasFocus())bpm.setText(String.valueOf(board.bpm));
        if(upload!=null)upload.setEnabled(enabled&&adapted!=null);if(cancel!=null)cancel.setVisibility(transfer.busy?View.VISIBLE:View.GONE);
        for(View v:new View[]{tracks,from,until,fit})if(v!=null)v.setEnabled(!transfer.busy);
        if(progress!=null){progress.setMax(Math.max(1,total));progress.setProgress(done);}if(transferText!=null)transferText.setText(lastTransfer+(total>0?" · "+done+"/"+total:""));
    }
    void frame(byte[] d){PracticeTransfer.Status s=PracticeTransfer.Status.decode(d);if(s==null)return;board=s;transfer.receive(s,SystemClock.elapsedRealtime());refresh();}
    void tick(){long now=SystemClock.elapsedRealtime();transfer.tick(now);
        if(dialog==null||!dialog.isShowing())return;
        boolean connected=linked.getAsBoolean();if(connected&&!wasLinked)queryBoard();wasLinked=connected;
        if(connected&&board==null&&!transfer.busy&&queries<3&&now-queryStarted>=queries*2000){queries++;sender.send(0x48);}
        if(board==null)refresh();
    }
    void disconnected(){board=null;wasLinked=false;queries=0;transfer.cancel("蓝牙断开，本次上传未确认，请重新连接后重传");refresh();}
    void destroy(){destroyed=true;transfer.cancel("传输已停止");handler.removeCallbacksAndMessages(null);if(dialog!=null)dialog.dismiss();}
}
