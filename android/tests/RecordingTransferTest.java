package com.zitan.fpga.matrix;
import java.util.*;
import java.nio.*;
import java.nio.file.*;
public final class RecordingTransferTest {
 static void check(boolean ok,String s){if(!ok)throw new AssertionError(s);}
 static byte[] meta(byte[] data,int state,int id,int samples){ByteBuffer b=ByteBuffer.allocate(24).order(ByteOrder.LITTLE_ENDIAN);b.put(new byte[]{1,1,(byte)state,1}).putShort((short)id).putShort((short)12817).putInt(samples).putInt(data.length).putInt((int)RecordingTransfer.crc32(data)).putInt(384512);return b.array();}
 static byte[] chunk(byte[] data,int offset,int id){int n=Math.min(64,data.length-offset);ByteBuffer b=ByteBuffer.allocate(7+n).order(ByteOrder.LITTLE_ENDIAN);b.put((byte)1).putShort((short)id).put((byte)offset).put((byte)(offset>>8)).put((byte)(offset>>16)).put((byte)n).put(data,offset,n);return b.array();}
 public static void main(String[] args)throws Exception {
  check(RecordingTransfer.crc32("123456789".getBytes("UTF-8"))==0xcbf43926L,"CRC vector");
  byte[] vector={(byte)0x77,(byte)0xff};byte[] w=RecordingTransfer.wav(vector,RecordingTransfer.Meta.parse(meta(vector,2,42,4)));ByteBuffer pcm=ByteBuffer.wrap(w).order(ByteOrder.LITTLE_ENDIAN);
  check(pcm.getInt(24)==12817&&pcm.getInt(40)==8&&pcm.getShort(44)==11&&pcm.getShort(46)==41&&pcm.getShort(48)==-22&&pcm.getShort(50)==-158,"IMA golden WAV");
  check(RecordingTransfer.wav(vector,RecordingTransfer.Meta.parse(meta(vector,2,42,3))).length==50,"odd padding");
  byte[] data=new byte[135];for(int i=0;i<data.length;i++)data[i]=(byte)(i*17);
  List<int[]> sent=new ArrayList<>();List<byte[]> done=new ArrayList<>();RecordingTransfer t=new RecordingTransfer((c,d)->{int[] p=new int[d.length+1];p[0]=c;System.arraycopy(d,0,p,1,d.length);sent.add(p);},(a,m)->done.add(a));
  t.receive(0x8e,meta(data,2,42,270),100);check(t.begin(110),"begin");check(!t.receive(0x8f,chunk(data,0,41),120)&&!t.receive(0x8f,chunk(data,64,42),120),"identity/offset");t.tick(1700,true);check(sent.stream().filter(x->x[0]==0x5c).count()==2,"retry");
  check(t.receive(0x8f,chunk(data,0,42),1710)&&!t.receive(0x8f,chunk(data,0,42),1720),"duplicate");t.disconnected();check(!t.begin(1800),"offline");t.receive(0x8e,meta(data,2,42,270),1900);t.begin(1910);check(Arrays.equals(sent.get(sent.size()-1),new int[]{0x5c,42,0,64,0,0}),"resume exact offset");
  for(long now=3600;now<=8700;now+=1700)t.tick(now,true);check(!t.downloading&&t.position==64,"timeout preserves offset");t.receive(0x8e,meta(data,2,42,270),8800);t.begin(8810);t.receive(0x8f,chunk(data,64,42),8820);t.receive(0x8f,chunk(data,128,42),8830);check(done.size()==1&&done.get(0).length==584,"validated WAV");
  t.receive(0x8e,meta(data,2,43,270),8900);t.begin(8910);byte[] bad=chunk(data,0,43);bad[9]^=1;t.receive(0x8f,bad,8920);t.receive(0x8f,chunk(data,64,43),8930);t.receive(0x8f,chunk(data,128,43),8940);check(done.size()==1&&t.position==0&&t.error.contains("校验失败"),"CRC failure never publishes");
  t.begin(8950);t.receive(0x8f,chunk(data,0,43),8960);t.receive(0x8e,meta(data,2,44,270),8970);check(!t.downloading,"changed recording");t.begin(8980);check(t.position==0,"new buffer");t.pause();check(t.start(9000),"start");int[] first=sent.get(sent.size()-1);t.tick(10600,true);check(Arrays.equals(first,sent.get(sent.size()-1)),"idempotent start retry");int id=first[2]|first[3]<<8;t.receive(0x8e,meta(new byte[0],1,id,0),10610);check(!t.action&&!t.start(10620)&&t.stop(10630),"recording acknowledgement and stop");t.receive(0x8e,meta(new byte[0],3,id,0),10640);check(!t.action&&!t.start(10650),"finalizing");
  byte[] d=chunk(data,0,42),wire=new byte[d.length+4];wire[0]=(byte)165;wire[1]=(byte)0x8f;wire[2]=(byte)d.length;System.arraycopy(d,0,wire,3,d.length);int crc=0;for(int i=1;i<wire.length-1;i++){crc^=wire[i]&255;for(int j=0;j<8;j++)crc=((crc&128)!=0?(crc<<1)^7:crc<<1)&255;}wire[wire.length-1]=(byte)crc;
  for(int cut=1;cut<wire.length;cut++){List<byte[]> got=new ArrayList<>();InstrumentProtocol.Parser p=new InstrumentProtocol.Parser((c,b)->got.add(b));p.feed(Arrays.copyOfRange(wire,0,cut));check(got.isEmpty(),"premature frame");p.feed(Arrays.copyOfRange(wire,cut,wire.length));check(got.size()==1&&Arrays.equals(d,got.get(0)),"75 byte fragmentation");}
  if(args.length==2){byte[] captured=Files.readAllBytes(Paths.get(args[0]));Files.write(Paths.get(args[1]),RecordingTransfer.wav(captured,RecordingTransfer.Meta.parse(meta(captured,2,42,captured.length*2))));}
  System.out.println("PASS recording: IMA/CRC vectors, WAV, long frames, retries, reconnect, duplicate/wrong packet, CRC rejection, idempotent controls");
 }
}
