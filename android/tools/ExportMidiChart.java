package com.zitan.fpga.matrix;

import java.nio.charset.StandardCharsets;
import java.nio.file.*;

/** Uses exactly the same MIDI parser/adaptation as the installed app. */
public final class ExportMidiChart {
    private static String quote(String s){return "\""+s.replace("\\","\\\\").replace("\"","\\\"").replace("\n","\\n").replace("\r","\\r").replace("\t","\\t")+"\"";}
    public static void main(String[] args)throws Exception{
        if(args.length!=5)throw new IllegalArgumentException("input.mid output.json id title artist");
        MidiScore midi=new MidiScore(Files.readAllBytes(Paths.get(args[0])));
        RhythmEngine.Chart chart=midi.chart(args[2],args[3],-1);
        StringBuilder json=new StringBuilder("{\"id\":").append(quote(chart.id)).append(",\"title\":").append(quote(chart.title)).append(",\"subtitle\":").append(quote(args[4]+" · "+chart.subtitle)).append(",\"bpm\":").append(chart.bpm).append(",\"notes\":[");
        for(int i=0;i<chart.notes.size();i++){RhythmEngine.Note n=chart.notes.get(i);if(i>0)json.append(',');json.append('[').append(n.at).append(',').append(n.duration).append(',').append(n.pitch).append(']');}
        json.append("]}\n");Files.write(Paths.get(args[1]),json.toString().getBytes(StandardCharsets.UTF_8));
        System.out.println(chart.id+": "+chart.notes.size()+" notes, "+chart.end+" ms, shift "+midi.transpose(-1));
        for(int i=0;i<midi.names.size();i++)System.out.println("track "+i+": "+midi.count(i)+" notes");
    }
}
