package com.zitan.fpga.matrix;
import java.util.*;
import java.util.zip.CRC32;
import java.nio.*;

/** Reliable pull transfer of an immutable FPGA recording; independent of Android. */
public final class RecordingTransfer {
 public interface Sender {void send(int command,int[] payload);}
 public interface Complete {void accept(byte[] wav,Meta metadata);}
 public static final int[] STEPS={7,8,9,10,11,12,13,14,16,17,19,21,23,25,28,31,34,37,41,45,50,55,60,66,73,80,88,97,107,118,130,143,157,173,190,209,230,253,279,307,337,371,408,449,494,544,598,658,724,796,876,963,1060,1166,1282,1411,1552,1707,1878,2066,2272,2499,2749,3024,3327,3660,4026,4428,4871,5358,5894,6484,7132,7845,8630,9493,10442,11487,12635,13899,15289,16818,18500,20350,22385,24623,27086,29794,32767};
 private static final int[] INDEX={-1,-1,-1,-1,2,4,6,8};
 public static int u(byte[] d,int n){return d[n]&255;}
 public static int word(byte[] d,int n){return u(d,n)|u(d,n+1)<<8;}
 public static long uint(byte[] d,int n){return (u(d,n)|(long)u(d,n+1)<<8|(long)u(d,n+2)<<16|(long)u(d,n+3)<<24);}
 public static long crc32(byte[] d){CRC32 c=new CRC32();c.update(d);return c.getValue();}
 public static final class Meta {
  public int state,id,rate,samples,bytes,limit;public long crc;public String key;
  public static Meta parse(byte[] d){if(d.length!=24||u(d,0)!=1||u(d,1)!=1||u(d,2)>3||u(d,3)!=1)return null;
   long samples=uint(d,8),bytes=uint(d,12),limit=uint(d,20);int rate=word(d,6);
   if(rate<8000||rate>48000||limit<1||limit>393216||samples>limit||bytes>196608)return null;
   if(u(d,2)==2&&(samples==0||bytes!=(samples+1)/2))return null;
   Meta m=new Meta();m.state=u(d,2);m.id=word(d,4);m.rate=rate;m.samples=(int)samples;m.bytes=(int)bytes;m.crc=uint(d,16);m.limit=(int)limit;
   m.key=m.id+":"+m.rate+":"+m.samples+":"+m.bytes+":"+m.crc;return m;}
 }
 public static byte[] wav(byte[] data,Meta m){
  if(data.length!=m.bytes||crc32(data)!=m.crc)throw new IllegalArgumentException("录音校验失败，请重新回传");
  ByteBuffer b=ByteBuffer.allocate(44+m.samples*2).order(ByteOrder.LITTLE_ENDIAN);
  b.put(new byte[]{82,73,70,70}).putInt(b.capacity()-8).put(new byte[]{87,65,86,69,102,109,116,32}).putInt(16).putShort((short)1).putShort((short)1);
  b.putInt(m.rate).putInt(m.rate*2).putShort((short)2).putShort((short)16).put(new byte[]{100,97,116,97}).putInt(m.samples*2);
  int predictor=0,index=0;
  for(int n=0;n<m.samples;n++){int code=(u(data,n/2)>>>((n&1)*4))&15,step=STEPS[index],delta=step>>3;
   if((code&4)!=0)delta+=step;if((code&2)!=0)delta+=step>>1;if((code&1)!=0)delta+=step>>2;
   predictor=Math.max(-32768,Math.min(32767,predictor+((code&8)!=0?-delta:delta)));index=Math.max(0,Math.min(88,index+INDEX[code&7]));b.putShort((short)predictor);}
  return b.array();
 }
 private final Sender sender;private final Complete complete;
 public Meta meta;public long metaAt;public int position;public String key="",error="";public byte[] buffer;
 public boolean downloading,awaiting,action;private boolean startAction;private int token=new Random().nextInt(65536),attempts,retries;private long actionAt,lastSend,lastQuery;
 public RecordingTransfer(Sender s,Complete c){sender=s;complete=c;}
 public boolean capable(long now){return metaAt>0&&now-metaAt<4000;}
 public void disconnected(){metaAt=0;lastQuery=0;downloading=false;awaiting=false;action=false;error=position>0?"连接已断开，重新连接后可继续回传":"";}
 public boolean start(long now){if(!capable(now)||downloading||meta.state==1||meta.state==3)return false;
  token=(Math.max(token,meta.id)+1)&65535;action=true;startAction=true;attempts=0;error="";command(now);return true;}
 public boolean stop(long now){if(!capable(now)||meta.state!=1)return false;action=true;startAction=false;attempts=0;error="";command(now);return true;}
 private void command(long now){attempts++;actionAt=now;sender.send(0x5b,startAction?new int[]{1,token&255,token>>8}:new int[]{0});}
 public boolean begin(long now){if(!capable(now)||meta.state!=2)return false;
  if(!key.equals(meta.key)){key=meta.key;buffer=new byte[meta.bytes];position=0;}error="";downloading=true;awaiting=false;retries=0;request(now);return true;}
 public void pause(){downloading=false;awaiting=false;error="回传已暂停，可继续";}
 private void request(long now){if(!downloading||awaiting)return;if(position==buffer.length){finish();return;}
  awaiting=true;lastSend=now;sender.send(0x5c,new int[]{meta.id&255,meta.id>>8,position&255,position>>8&255,position>>16});}
 private void finish(){try{byte[] result=wav(buffer,meta);downloading=false;awaiting=false;error="校验通过，录音已回传";complete.accept(result,meta);}
  catch(RuntimeException e){downloading=false;awaiting=false;position=0;error=e.getMessage();}}
 public boolean receive(int command,byte[] d,long now){
  if(command==0x8e){Meta m=Meta.parse(d);if(m==null)return false;meta=m;metaAt=now;
   if(downloading&&(m.state!=2||!m.key.equals(key))){downloading=false;awaiting=false;error="板卡录音已改变，请重新回传";}
   if(action&&(startAction?m.id==token&&m.state!=0:m.state!=1)){action=false;error="";}return true;}
  if(command!=0x8f||!downloading||!awaiting||d.length<8||u(d,0)!=1||word(d,1)!=meta.id)return false;
  int offset=u(d,3)|u(d,4)<<8|u(d,5)<<16,count=u(d,6);
  if(count<1||count>64||d.length!=7+count||offset!=position||offset+count>buffer.length)return false;
  System.arraycopy(d,7,buffer,offset,count);position+=count;awaiting=false;retries=0;request(now);return true;
 }
 public void tick(long now,boolean online){if(!online)return;
  if(lastQuery==0||now-lastQuery>1500){sender.send(0x5a,new int[0]);lastQuery=now;}
  if(action&&now-actionAt>1500){if(attempts>=3){action=false;error="板卡未确认录音操作，请检查连接";}else command(now);}
  if(downloading&&awaiting&&now-lastSend>1500){if(++retries>3){pause();error="回传超时，已保留进度，可继续";}else{awaiting=false;request(now);}}
 }
 public String text(){if(action)return startAction?"正在请求录音，等待板卡确认":"正在停止录音，等待保存完成";
  if(downloading)return "正在回传 "+(position*100/buffer.length)+"% · "+position+" / "+buffer.length+" 字节";
  if(!error.isEmpty())return error;if(meta==null)return "连接新版板卡后开始录音";
  if(meta.state==1)return String.format(Locale.ROOT,"录音中 %.1f / %.0f 秒",meta.samples/(double)meta.rate,meta.limit/(double)meta.rate);
  if(meta.state==3)return "正在保存最后的声音";if(meta.state==2)return String.format(Locale.ROOT,"板卡录音 %.1f 秒 · 可回传",meta.samples/(double)meta.rate);
  return "准备好后，开始录下这次演奏";
 }
}
