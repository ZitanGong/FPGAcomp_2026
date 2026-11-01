package com.zitan.fpga.matrix;
import java.nio.file.*;
import java.util.*;
public class OfflinePracticeTest {
 static void check(boolean v,String m){if(!v)throw new AssertionError(m);}
 public static void main(String[] args)throws Exception{
  check(OfflineScore.crc16("123456789".getBytes("UTF-8"))==0x29b1,"CRC standard vector");
  List<RhythmEngine.Note> edge=Arrays.asList(new RhythmEngine.Note(0,10,14),new RhythmEngine.Note(1048450,10,14));
  try{new OfflineScore(new RhythmEngine.Chart("limit","Limit","",120,edge)).adapt(-1,false,0,0);throw new AssertionError("terminal judgement headroom missing");}catch(java.io.IOException expected){}
  for(String id:new String[]{"1","161","68","777"}){
   OfflineScore s=new OfflineScore(new MidiScore(Files.readAllBytes(Paths.get(args[0],id+".mid"))));
   OfflineScore.Adapted a=s.adapt(-1,true,0,30000);
   check(Arrays.equals(a.bytes,Files.readAllBytes(Paths.get(args[0],id+"-web.bin"))),"Java/web event encoding differs: "+id);
   check(a.events[a.events.length-1]>>>20==0,"missing silent terminator");
  }
  List<RhythmEngine.Note> notes=new ArrayList<>();notes.add(new RhythmEngine.Note(0,500,14));notes.add(new RhythmEngine.Note(600,300,15));
  OfflineScore.Adapted a=new OfflineScore(new RhythmEngine.Chart("test","Test","",120,notes)).adapt(-1,false,0,0);
  final List<int[]> commands=new ArrayList<>();final List<String> messages=new ArrayList<>();
  PracticeTransfer t=new PracticeTransfer((c,d)->{int[] p=new int[d.length+1];p[0]=c;System.arraycopy(d,0,p,1,d.length);commands.add(p);},(i,n,m)->messages.add(m));
  t.start(a,0);PracticeTransfer.Status s=new PracticeTransfer.Status();s.token=t.token;s.uploading=true;s.bpm=120;s.total=a.events.length;t.receive(s,1);
  for(int i=1;i<=a.events.length;i++){s.received=i;t.receive(s,i*100);}
  check(t.busy,"must wait for board commit");s.ready=true;s.uploading=false;s.total++;t.receive(s,800);check(t.busy,"wrong total accepted");s.total--;t.receive(s,900);check(!t.busy,"commit acknowledgement");check(messages.get(messages.size()-1).contains("已校验"),"must distinguish verified from sent");
  t.start(a,1000);t.tick(2601);t.tick(4202);t.tick(5803);check(!t.busy,"bounded timeout retries");
  t.start(a,6000);t.cancel("disconnect");check(!t.busy,"disconnect cancels transfer");
  byte[] status=new byte[20];status[0]=1;status[3]=120;status[1]=5;check(PracticeTransfer.Status.decode(status).ready,"status decode");status[0]=2;check(PracticeTransfer.Status.decode(status)==null,"old protocol rejected");
  System.out.println("PASS offline Android: real MIDI / web parity, CRC, acknowledgement, retry, disconnect and status bounds");
 }
}
