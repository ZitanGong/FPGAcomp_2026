package com.zitan.fpga.matrix;
import android.app.*;
import android.content.*;
import android.graphics.Color;
import android.graphics.drawable.GradientDrawable;
import android.media.MediaPlayer;
import android.os.SystemClock;
import android.view.*;
import android.widget.*;
import java.io.*;
import java.text.SimpleDateFormat;
import java.util.*;
import java.util.function.BooleanSupplier;

/** Recording UI and local WAV cache. Playback stays in the phone. */
public final class RecordingScreen {
 private final Activity activity;private final BooleanSupplier connected;public final RecordingTransfer transfer;
 private final File saved;private MediaPlayer player;private TextView status,time,local;private Button start,stop,download,pause,play,export;private ProgressBar progress;
 private static final class Panel {View root;TextView status,time,local;Button start,stop,download,pause,play,export;ProgressBar progress;Panel(RecordingScreen r,View v){root=v;status=r.status;time=r.time;local=r.local;start=r.start;stop=r.stop;download=r.download;pause=r.pause;play=r.play;export=r.export;progress=r.progress;}}
 private final ArrayList<Panel> panels=new ArrayList<>();
 private int dp(int n){return Math.round(n*activity.getResources().getDisplayMetrics().density);}
 private long now(){return SystemClock.elapsedRealtime();}
 public RecordingScreen(Activity a,RecordingTransfer.Sender send,BooleanSupplier online){activity=a;connected=online;saved=new File(a.getFilesDir(),"last-performance.wav");
  transfer=new RecordingTransfer(send,this::save);
 }
 private void save(byte[] bytes,RecordingTransfer.Meta meta){stopPlayback();try{File temp=new File(activity.getFilesDir(),"performance-writing.wav");try(FileOutputStream out=new FileOutputStream(temp)){out.write(bytes);out.getFD().sync();}
  java.nio.file.Files.move(temp.toPath(),saved.toPath(),java.nio.file.StandardCopyOption.REPLACE_EXISTING);refresh();}catch(IOException e){transfer.error="录音已回传，本机保存失败，请重试";}}
 private TextView label(String text,int size){TextView v=new TextView(activity);v.setText(text);v.setTextSize(size);v.setTextColor(0xff283858);v.setPadding(0,dp(6),0,dp(6));return v;}
 private Button button(String text,Runnable action){Button b=new Button(activity);b.setText(text);b.setAllCaps(false);b.setMinHeight(dp(48));b.setOnClickListener(v->{action.run();refresh();});return b;}
 private void row(LinearLayout parent,Button a,Button b){LinearLayout r=new LinearLayout(activity);for(Button child:new Button[]{a,b}){LinearLayout.LayoutParams lp=new LinearLayout.LayoutParams(0,-2,1);lp.setMargins(0,0,dp(6),0);r.addView(child,lp);}parent.addView(r);}
 public View view(){panels.removeIf(p->!p.root.isAttachedToWindow());LinearLayout box=new LinearLayout(activity);box.setOrientation(LinearLayout.VERTICAL);box.setPadding(dp(18),dp(18),dp(18),dp(20));GradientDrawable bg=new GradientDrawable();bg.setColor(Color.WHITE);bg.setCornerRadius(dp(16));box.setBackground(bg);
  box.addView(label("把这次演奏留下来",23));box.addView(label("录下板卡实际声音，最长约 30 秒。",14));time=label("00:00",32);box.addView(time);
  start=button("开始录音",()->transfer.start(now()));stop=button("结束录音",()->transfer.stop(now()));row(box,start,stop);
  download=button("回传录音",()->transfer.begin(now()));pause=button("暂停回传",()->transfer.pause());row(box,download,pause);
  status=label("连接新版板卡后开始录音",14);status.setAccessibilityLiveRegion(View.ACCESSIBILITY_LIVE_REGION_POLITE);box.addView(status);
  progress=new ProgressBar(activity,null,android.R.attr.progressBarStyleHorizontal);progress.setMax(100);box.addView(progress,new LinearLayout.LayoutParams(-1,dp(8)));
  local=label("",13);box.addView(local);play=button("试听本地录音",this::playback);export=button("导出 WAV",this::export);row(box,play,export);
  box.addView(label("新录音替换板卡上一段；断开手机仍可录完，板卡掉电后未回传的录音会丢失。回传可能需要几分钟，可暂停继续。校验通过后保存到手机。",12));
  box.addView(label("约 12.8 kHz 压缩录音。试听在手机播放，不送回乐器发声。",12));panels.add(new Panel(this,box));refresh();return box;
 }
 public void tick(boolean foreground){transfer.tick(now(),connected.getAsBoolean()&&foreground);refresh();}
 public void receive(int command,byte[] payload){transfer.receive(command,payload,now());refresh();}
 public void disconnected(){transfer.disconnected();refresh();}
 public void background(){if(transfer.downloading)transfer.pause();stopPlayback();}
 public void destroy(){stopPlayback();}
 private boolean hasSaved(){return saved.isFile()&&saved.length()>=44&&saved.length()<=800000;}
 public void refresh(){for(Panel p:panels)refresh(p);}
 private void refresh(Panel p){TextView status=p.status,time=p.time,local=p.local;Button start=p.start,stop=p.stop,download=p.download,pause=p.pause,play=p.play,export=p.export;ProgressBar progress=p.progress;boolean online=connected.getAsBoolean(),cap=online&&transfer.capable(now());RecordingTransfer.Meta m=transfer.meta;
  start.setEnabled(cap&&!transfer.downloading&&!transfer.action&&m.state!=1&&m.state!=3);stop.setEnabled(cap&&!transfer.action&&m.state==1);download.setEnabled(cap&&m.state==2&&!transfer.downloading);pause.setEnabled(transfer.downloading);
  download.setText(m!=null&&transfer.position>0&&transfer.position<m.bytes&&transfer.key.equals(m.key)?"继续回传":"回传录音");status.setText(online?transfer.text():"未连接板卡 · 已保存的本地录音仍可试听");
  int seconds=m==null?0:m.samples/m.rate;time.setText(String.format(Locale.ROOT,"%02d:%02d",seconds/60,seconds%60));progress.setVisibility(transfer.downloading?View.VISIBLE:View.GONE);progress.setProgress(transfer.buffer==null?0:transfer.position*100/transfer.buffer.length);
  boolean exists=hasSaved();play.setEnabled(exists);export.setEnabled(exists);play.setText(player!=null?"停止试听":"试听本地录音");local.setText(exists?"已保存本地录音 · "+new SimpleDateFormat("MM-dd HH:mm",Locale.ROOT).format(new Date(saved.lastModified())):"回传并校验后，在这里试听和导出 WAV");
 }
 private void stopPlayback(){if(player!=null){player.release();player=null;}for(Panel p:panels)p.play.setText("试听本地录音");}
 private void playback(){if(player!=null){stopPlayback();return;}if(!hasSaved())return;
  try{MediaPlayer p=new MediaPlayer();player=p;p.setDataSource(saved.getAbsolutePath());p.setOnPreparedListener(mp->{if(player==mp)mp.start();});p.setOnCompletionListener(mp->{stopPlayback();refresh();});p.setOnErrorListener((mp,what,extra)->{stopPlayback();Toast.makeText(activity,"录音无法播放，请重新回传",Toast.LENGTH_SHORT).show();return true;});p.prepareAsync();}
  catch(IOException e){stopPlayback();Toast.makeText(activity,"录音无法播放",Toast.LENGTH_SHORT).show();}}
 private void export(){if(!hasSaved())return;Intent i=new Intent(Intent.ACTION_CREATE_DOCUMENT);i.addCategory(Intent.CATEGORY_OPENABLE);i.setType("audio/wav");i.putExtra(Intent.EXTRA_TITLE,"弦域录音-"+new SimpleDateFormat("yyyyMMdd-HHmmss",Locale.ROOT).format(new Date(saved.lastModified()))+".wav");activity.startActivityForResult(i,94);}
 public void exportResult(Intent data){if(!hasSaved()||data==null||data.getData()==null)return;try(InputStream in=new FileInputStream(saved);OutputStream out=activity.getContentResolver().openOutputStream(data.getData())){byte[] bytes=new byte[8192];int n;while((n=in.read(bytes))>=0)out.write(bytes,0,n);Toast.makeText(activity,"WAV 已保存",Toast.LENGTH_SHORT).show();}catch(IOException e){Toast.makeText(activity,"WAV 保存失败，请重试",Toast.LENGTH_SHORT).show();}}
}
