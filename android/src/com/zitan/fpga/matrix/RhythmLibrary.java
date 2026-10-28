package com.zitan.fpga.matrix;

import android.content.Context;
import org.json.*;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.util.*;

final class RhythmLibrary {
    static JSONObject encode(RhythmEngine.Chart chart)throws JSONException{
        JSONObject item=new JSONObject();item.put("id",chart.id);item.put("title",chart.title);item.put("subtitle",chart.subtitle);item.put("bpm",chart.bpm);JSONArray notes=new JSONArray();
        for(RhythmEngine.Note n:chart.notes){JSONArray event=new JSONArray();event.put(n.at);event.put(n.duration);event.put(n.pitch);notes.put(event);}item.put("notes",notes);return item;
    }
    static RhythmEngine.Chart decode(JSONObject item)throws JSONException{
        JSONArray events=item.getJSONArray("notes");if(events.length()>8192)throw new IllegalArgumentException("音符过多");ArrayList<RhythmEngine.Note> notes=new ArrayList<>();
        for(int j=0;j<events.length();j++){JSONArray n=events.getJSONArray(j);notes.add(new RhythmEngine.Note(n.getLong(0),n.getLong(1),n.getInt(2)));}
        return new RhythmEngine.Chart(item.getString("id"),item.getString("title"),item.getString("subtitle"),item.getInt("bpm"),notes);
    }
    static List<RhythmEngine.Chart> load(Context context)throws Exception{
        try(InputStream in=context.getAssets().open("rhythm-library.json")){ByteArrayOutputStream out=new ByteArrayOutputStream();byte[] buffer=new byte[4096];int count;while((count=in.read(buffer))!=-1)out.write(buffer,0,count);
            JSONArray list=new JSONArray(new String(out.toByteArray(),StandardCharsets.UTF_8));ArrayList<RhythmEngine.Chart> charts=new ArrayList<>();
            for(int i=0;i<list.length();i++)charts.add(decode(list.getJSONObject(i)));return charts;
        }
    }
    static RhythmEngine.Chart imported(JSONObject score)throws Exception{
        NativeConsole.validateScore(score);int bpm=score.getInt("bpm");JSONArray events=score.getJSONArray("notes");ArrayList<RhythmEngine.Note> notes=new ArrayList<>();
        int[] scale={0,-1,1,-1,2,3,-1,4,-1,5,-1,6};
        for(int i=0;i<events.length();i++){JSONObject n=events.getJSONObject(i);int midi=n.getInt("midi"),degree=scale[midi%12],pitch=(midi/12-3)*7+degree;
            if(degree<0||pitch<0||pitch>=35)throw new IOException("当前 35 键曲谱需为 C2–B6 自然音；第 "+(i+1)+" 个音符超出支持范围。请先转调。");
            notes.add(new RhythmEngine.Note(Math.round(n.getDouble("beat")*60000/bpm),Math.max(1,Math.round(n.getDouble("duration")*60000/bpm)),pitch));
        }
        String id="local-"+Integer.toHexString(score.toString().hashCode());return new RhythmEngine.Chart(id,score.getString("title"),"我的数字曲谱",bpm,notes);
    }
}
