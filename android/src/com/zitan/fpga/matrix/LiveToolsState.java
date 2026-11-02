package com.zitan.fpga.matrix;
/** Only completed, validated PCM snapshots may reach the live plot. */
public final class LiveToolsState {
 public long capabilityAt,xyAt;public int mode,remaining,count;
 public byte[] points;private int sequence=-1,completed=-1,parts;private long partialAt;
 private final byte[] pending=new byte[128];
 public boolean capable(long now){return capabilityAt>0&&now-capabilityAt<=3000;}
 public void reset(){partialAt=capabilityAt=xyAt=0;mode=remaining=count=0;points=null;sequence=completed=-1;parts=0;}
 private static int u(byte[] d,int i){return d[i]&255;}
 public boolean accept(int cmd,byte[] d,long now){
  if(cmd==0x8c){
   if(d.length!=8||u(d,0)!=1||u(d,1)!=3||u(d,2)>3||u(d,5)!=new int[]{0,35,28,21}[u(d,2)]||u(d,6)>3||u(d,7)!=0)return false;
   capabilityAt=now;mode=u(d,2);remaining=u(d,3)|(u(d,4)<<8);count=u(d,5);return true;
  }
  if(cmd!=0x8d||d.length!=36||u(d,0)!=1||u(d,2)>3||u(d,3)!=4)return false;
  if(partialAt==0||now-partialAt>1000){sequence=completed=-1;parts=0;}
  int seq=u(d,1);if(completed==seq)return false;
  if(sequence!=seq){if(sequence>=0&&((seq-sequence)&255)>127)return false;sequence=seq;parts=0;}
  partialAt=now;System.arraycopy(d,4,pending,u(d,2)*32,32);parts|=1<<u(d,2);
  if(parts==15){points=pending.clone();xyAt=now;completed=seq;}
  return true;
 }
}
