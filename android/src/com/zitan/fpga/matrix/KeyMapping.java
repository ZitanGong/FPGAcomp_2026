package com.zitan.fpga.matrix;

/** The keyboard editor owns a draft; only Save publishes it to preferences. */
public final class KeyMapping {
    private final int[] notes;
    public KeyMapping(int[] source) {
        if(source.length!=35)throw new IllegalArgumentException("35 positions required");
        notes=source.clone();
        for(int n:notes)if(n<0||n>=35)throw new IllegalArgumentException("Invalid note");
    }
    public int note(int position){return notes[position];}
    public boolean swap(int from,int to){
        if(from<0||from>=35||to<0||to>=35||from==to)return false;
        int n=notes[from];notes[from]=notes[to];notes[to]=n;return true;
    }
    public void assign(int position,int note){
        if(position<0||position>=35||note<0||note>=35)throw new IllegalArgumentException("Invalid note");
        notes[position]=note;
    }
    public void reset(){for(int n=0;n<35;n++)notes[n]=n;}
    public int[] snapshot(){return notes.clone();}
}
