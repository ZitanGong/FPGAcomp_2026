package com.zitan.fpga.matrix;

import android.content.Context;
import org.json.*;
import java.io.*;
import java.net.*;
import java.security.MessageDigest;
import java.nio.charset.StandardCharsets;
import java.util.*;

final class OnlineScores {
    static final class Entry {
        final String id,title,composer,credit,url,page,license,hash;
        Entry(JSONObject o)throws JSONException{id=o.getString("id");title=o.getString("title");composer=o.getString("composer");credit=o.getString("credit");url=o.getString("url");page=o.getString("page");license=o.getString("license");hash=o.getString("sha256");if(!id.matches("mutopia-[0-9]+"))throw new IllegalArgumentException("目录编号无效");}
    }
    final List<Entry> entries=new ArrayList<>();private final File directory;private final Context context;String lastSource="";
    OnlineScores(Context c)throws Exception{context=c.getApplicationContext();directory=new File(c.getFilesDir(),"online-scores");if(!directory.exists()&&!directory.mkdirs())throw new IOException("无法创建缓存目录");try(InputStream in=c.getAssets().open("online-scores.json")){JSONArray a=new JSONObject(new String(read(in),StandardCharsets.UTF_8)).getJSONArray("scores");for(int i=0;i<a.length();i++)entries.add(new Entry(a.getJSONObject(i)));}}
    private File file(Entry e){return new File(directory,e.id+"-"+e.hash+".mid");}
    boolean cached(Entry e){return file(e).isFile();}
    static byte[] read(InputStream in)throws IOException{ByteArrayOutputStream out=new ByteArrayOutputStream();byte[] b=new byte[4096];int n;while((n=in.read(b))!=-1){if(out.size()+n>2097152)throw new IOException("曲谱最大 2 MB");out.write(b,0,n);}return out.toByteArray();}
    static void verify(byte[] data,Entry e)throws Exception{StringBuilder b=new StringBuilder();for(byte v:MessageDigest.getInstance("SHA-256").digest(data))b.append(String.format(Locale.ROOT,"%02x",v&255));if(!b.toString().equals(e.hash))throw new IOException("文件校验失败，来源可能已更新，请更新曲库目录");}
    byte[] download(Entry e)throws Exception{
        if(cached(e)){try(InputStream in=new FileInputStream(file(e))){byte[] data=read(in);verify(data,e);lastSource="本地缓存";return data;}catch(Exception ignored){/* Re-download a corrupt cache. */}}
        byte[] data;
        try{data=fetch(e);lastSource="已从 Mutopia 下载";}catch(IOException network){try(InputStream in=context.getAssets().open("scores/"+e.id+".mid")){data=read(in);lastSource="网络暂不可用，已载入随附原谱";}catch(IOException unavailable){throw new IOException("无法下载曲谱，也未找到随附原谱。请检查网络或更新 App。",network);}}
        verify(data,e);new MidiScore(data);
        File temporary=new File(directory,e.id+".part");try(FileOutputStream out=new FileOutputStream(temporary)){out.write(data);out.getFD().sync();}
        if(!temporary.renameTo(file(e)))throw new IOException("无法保存曲谱缓存");return data;
    }
    private byte[] fetch(Entry e)throws Exception{
        URL u=new URL(e.url);byte[] data=null;
        for(int i=0;i<4;i++){
            if(!u.getProtocol().equals("https")||!Arrays.asList("www.mutopiaproject.org","mutopiaproject.org").contains(u.getHost()))throw new IOException("下载来源不在曲库范围");
            HttpURLConnection c=(HttpURLConnection)u.openConnection();c.setConnectTimeout(8000);c.setReadTimeout(8000);c.setInstanceFollowRedirects(false);c.setRequestProperty("User-Agent","TouchStudio/43 MIDI practice");
            try{int code=c.getResponseCode();if(code>=300&&code<400){String location=c.getHeaderField("Location");if(location==null)throw new IOException("下载重定向无效");u=new URL(u,location);continue;}if(code!=200)throw new IOException("下载失败 HTTP "+code);try(InputStream in=c.getInputStream()){data=read(in);}break;}finally{c.disconnect();}
        }
        if(data==null)throw new IOException("下载重定向过多");return data;
    }
}
