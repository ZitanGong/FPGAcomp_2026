package com.zitan.fpga.matrix;
public final class LiveToolsStateTest {
 static void check(boolean b){if(!b)throw new AssertionError("live state");}
 static byte[] chunk(int seq,int n){byte[] d=new byte[36];d[0]=1;d[1]=(byte)seq;d[2]=(byte)n;d[3]=4;for(int i=0;i<32;i++)d[4+i]=(byte)(n*32+i);return d;}
 public static void main(String[] args){
  LiveToolsState s=new LiveToolsState();check(!s.capable(10));
  for(int mode=0;mode<4;mode++){check(s.accept(0x8c,new byte[]{1,3,(byte)mode,(byte)136,19,(byte)new int[]{0,35,28,21}[mode],(byte)(mode==0?0:1),0},100));check(s.mode==mode);}
  check(s.capable(3100)&&!s.capable(3101));check(!s.accept(0x8c,new byte[]{1,3,1,0,0,32,1,0},200));
  for(int n:new int[]{2,0,2,3})s.accept(0x8d,chunk(255,n),100+n);check(s.points==null);
  check(s.accept(0x8d,chunk(255,1),110));for(int i=0;i<128;i++)check((s.points[i]&255)==i);
  check(!s.accept(0x8d,chunk(255,1),120)&&s.xyAt==110);
  s.accept(0x8d,chunk(0,0),200);check(!s.accept(0x8d,chunk(254,1),210));
  for(int n:new int[]{1,2,3})s.accept(0x8d,chunk(0,n),220);check(s.xyAt==220);
  for(int n:new int[]{3,2,1,0})s.accept(0x8d,chunk(200,n),3000);check(s.xyAt==3000);
  byte[] bad=chunk(201,0);bad[3]=3;check(!s.accept(0x8d,bad,3100));
  s.reset();check(s.points==null&&s.xyAt==0&&!s.capable(3101));
  System.out.println("PASS live state: capability gates, coherent chunks, dropped/duplicate/old packets, sequence wrap, long gap and disconnect");
 }
}
