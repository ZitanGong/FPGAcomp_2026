package com.zitan.fpga.matrix;
import java.util.Arrays;
public class KeyMappingTest {
    private static void check(boolean ok){if(!ok)throw new AssertionError();}
    public static void main(String[] args){
        int[] original=new int[35];for(int i=0;i<35;i++)original[i]=i;
        KeyMapping d=new KeyMapping(original);check(d.swap(28,7));check(d.note(7)==28&&d.note(28)==7);
        check(original[7]==7&&original[28]==28); // Cancel leaves the live mapping intact.
        int[] copy=d.snapshot();copy[0]=34;check(d.note(0)==0);
        check(!d.swap(7,7)&&!d.swap(-1,0)&&!d.swap(0,35));
        for(int a=0;a<35;a++)for(int b=0;b<35;b++){int[] before=d.snapshot();d.swap(a,b);d.swap(a,b);check(Arrays.equals(before,d.snapshot()));}
        d.assign(0,28);d.swap(0,7);check(d.note(0)==28&&d.note(7)==28); // Existing duplicates remain valid.
        d.reset();check(Arrays.equals(d.snapshot(),original));
        System.out.println("PASS key mapping: C6/C3 swap, all position pairs, draft isolation, duplicate notes, reset");
    }
}
