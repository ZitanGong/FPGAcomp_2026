package com.zitan.fpga.matrix;

/** Stop-and-wait, bounded retries. Complete is reported only after board CRC. */
final class PracticeTransfer {
    interface Sender {void send(int command,int...data);}
    interface Listener {void update(int done,int total,String message);}
    static final class Status {
        boolean active,paused,ready,uploading,finished,countIn;int song,bpm,received,total,token,error,elapsed,beat,feedback,hits,misses;
        static Status decode(byte[] d){if(d.length!=20||InstrumentProtocol.u(d,0)!=1)return null;Status s=new Status();int f=InstrumentProtocol.u(d,1);s.active=(f&1)!=0;s.paused=(f&2)!=0;s.ready=(f&4)!=0;s.uploading=(f&8)!=0;s.finished=(f&16)!=0;s.countIn=(f&32)!=0;s.song=InstrumentProtocol.u(d,2);s.bpm=InstrumentProtocol.word(d,3);s.received=InstrumentProtocol.word(d,5);s.total=InstrumentProtocol.word(d,7);s.token=InstrumentProtocol.u(d,9);s.error=InstrumentProtocol.u(d,10);s.elapsed=InstrumentProtocol.word(d,11)|InstrumentProtocol.u(d,13)<<16;s.beat=InstrumentProtocol.u(d,14);s.feedback=InstrumentProtocol.u(d,15);s.hits=InstrumentProtocol.word(d,16);s.misses=InstrumentProtocol.word(d,18);return s.bpm<30||s.bpm>240||s.song>3||s.received>1024||s.total>1024?null:s;}
    }
    private final Sender sender;private final Listener listener;boolean busy;int token;
    private OfflineScore.Adapted score;private int stage,index,retries,lastCommand;private int[] lastData;private long sentAt;
    PracticeTransfer(Sender s,Listener l){sender=s;listener=l;}
    void start(OfflineScore.Adapted s,long now){if(busy)throw new IllegalStateException("已有传输正在进行");score=s;token=1+new java.util.Random().nextInt(254);stage=0;index=0;busy=true;sender.send(0x50,0);send(0x53,new int[]{1,s.events.length&255,s.events.length>>8,s.bpm,0,s.crc&255,s.crc>>8,token},now);listener.update(0,s.events.length,"等待板卡接收");}
    private void send(int c,int[] d,long now){lastCommand=c;lastData=d;sentAt=now;retries=0;sender.send(c,d);}
    void receive(Status s,long now){if(!busy||s.token!=token||s.total!=score.events.length)return;if(s.error!=0){cancel("板卡拒绝传输，错误码 "+s.error);return;}
        if(stage==0){if(!s.uploading||s.received!=0)return;stage=1;next(now);}
        else if(stage==1){if(!s.uploading||s.received!=index+1)return;index++;listener.update(index,score.events.length,"传输中");next(now);}
        else if(stage==2&&s.ready&&!s.uploading&&s.received==score.events.length){busy=false;listener.update(index,score.events.length,"板卡已校验，可以脱机练习");sender.send(0x51,3);}
    }
    private void next(long now){if(index==score.events.length){stage=2;send(0x55,new int[]{token},now);listener.update(index,index,"板卡正在校验");return;}int[] d=new int[11];d[0]=token;d[1]=index&255;d[2]=index>>8;for(int j=0;j<8;j++)d[j+3]=score.bytes[index*8+j]&255;send(0x54,d,now);}
    void tick(long now){if(busy&&now-sentAt>=1600){if(++retries>=3){cancel("等待板卡确认超时，请重新连接后重传");return;}sentAt=now;sender.send(lastCommand,lastData);}}
    void cancel(String reason){if(busy){busy=false;listener.update(index,score.events.length,reason);}}
}
