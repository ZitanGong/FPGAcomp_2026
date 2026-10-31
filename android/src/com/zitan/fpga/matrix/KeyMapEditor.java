package com.zitan.fpga.matrix;

import android.app.AlertDialog;
import android.content.ClipData;
import android.content.Context;
import android.graphics.drawable.GradientDrawable;
import android.view.DragEvent;
import android.view.View;
import android.widget.*;

/** Native drag-and-drop editing is isolated from the playable keyboard. */
final class KeyMapEditor extends LinearLayout {
    final KeyMapping draft;
    final Switch enabled;
    final Button[] pads=new Button[35];
    private final TextView status;
    private int selected=-1,hover=-1,dragging=-1;
    private static final class Source {
        final KeyMapEditor owner;final int position;
        Source(KeyMapEditor owner,int position){this.owner=owner;this.position=position;}
    }
    KeyMapEditor(Context context,int[] mapping,boolean active){
        super(context);draft=new KeyMapping(mapping);setOrientation(VERTICAL);setPadding(dp(16),dp(8),dp(16),dp(8));
        enabled=new Switch(context);enabled.setText("使用手机自定义映射");enabled.setChecked(active);enabled.setMinHeight(dp(48));addView(enabled);
        TextView hint=new TextView(context);hint.setText("长按音符，拖到另一格即可互换；也可依次点选两格。高音在上，低音在下。仅改变手机音垫，保存后生效。");hint.setTextColor(NativeConsole.MUTED);hint.setTextSize(14);hint.setPadding(0,dp(8),0,dp(12));addView(hint);
        status=new TextView(context);
        for(int octave=4;octave>=0;octave--){
            LinearLayout row=new LinearLayout(context);row.setOrientation(HORIZONTAL);
            for(int col=0;col<7;col++){
                final int position=octave*7+col;Button pad=new Button(context);pads[position]=pad;
                pad.setTextSize(13);pad.setAllCaps(false);pad.setPadding(0,0,0,0);pad.setMinWidth(0);pad.setMinimumWidth(0);pad.setMinHeight(dp(48));
                LayoutParams lp=new LayoutParams(0,dp(48),1);lp.setMargins(dp(2),dp(3),dp(2),dp(3));row.addView(pad,lp);
                pad.setOnClickListener(v->{if(selected<0){selected=position;status.setText("已选 "+InstrumentProtocol.note(draft.note(position))+" · 再点一格互换");}else{exchange(selected,position);selected=-1;}paint();});
                pad.setOnLongClickListener(v->{
                    selected=-1;dragging=position;paint();
                    boolean started=v.startDragAndDrop(ClipData.newPlainText("音垫互换",InstrumentProtocol.note(draft.note(position))),new View.DragShadowBuilder(v),new Source(this,position),0);
                    if(!started){dragging=-1;paint();}return started;
                });
                pad.setOnDragListener((v,event)->{
                    if(!(event.getLocalState() instanceof Source)||((Source)event.getLocalState()).owner!=this)return false;
                    Source source=(Source)event.getLocalState();
                    switch(event.getAction()){
                        case DragEvent.ACTION_DRAG_STARTED:return true;
                        case DragEvent.ACTION_DRAG_ENTERED:hover=position;paint();return true;
                        case DragEvent.ACTION_DRAG_EXITED:if(hover==position)hover=-1;paint();return true;
                        case DragEvent.ACTION_DROP:exchange(source.position,position);hover=-1;paint();return true;
                        case DragEvent.ACTION_DRAG_ENDED:dragging=-1;hover=-1;paint();return true;
                        default:return true;
                    }
                });
            }
            addView(row);
        }
        status.setText("例如：把 C6 拖到 C3，两处音符互换。");status.setTextColor(NativeConsole.TEAL);status.setTextSize(13);status.setPadding(0,dp(10),0,dp(8));addView(status);
        Button assign=new Button(context);assign.setText("为一格指定音符");assign.setOnClickListener(v->assign());addView(assign);
        Button reset=new Button(context);reset.setText("恢复顺序映射");reset.setOnClickListener(v->{draft.reset();selected=-1;status.setText("已恢复顺序 · 保存后生效");paint();});addView(reset);paint();
    }
    private int dp(int n){return Math.round(n*getResources().getDisplayMetrics().density);}
    private void exchange(int from,int to){
        String a=InstrumentProtocol.note(draft.note(from)),b=InstrumentProtocol.note(draft.note(to));
        if(draft.swap(from,to)){enabled.setChecked(true);status.setText(a+" ↔ "+b+" · 保存后生效");announceForAccessibility(a+" 与 "+b+" 已互换");}
        else status.setText("同一格，位置未改变");
    }
    private void paint(){for(int p=0;p<35;p++){
        Button pad=pads[p];pad.setText(InstrumentProtocol.note(draft.note(p)));
        pad.setContentDescription("位置 "+InstrumentProtocol.note(p)+"，音符 "+InstrumentProtocol.note(draft.note(p))+"，长按拖动互换");
        boolean marked=p==hover||p==selected;
        GradientDrawable bg=new GradientDrawable();bg.setColor(marked?NativeConsole.PURPLE:NativeConsole.LILAC);bg.setCornerRadius(dp(9));bg.setStroke(dp(1),marked?NativeConsole.PURPLE:NativeConsole.LINE);
        pad.setBackground(bg);pad.setTextColor(marked?NativeConsole.WHITE:NativeConsole.INK);pad.setAlpha(p==dragging?.45f:1f);
    }}
    private void assign(){
        String[] positions=new String[35];for(int n=0;n<35;n++)positions[n]="位置 "+InstrumentProtocol.note(n)+" → "+InstrumentProtocol.note(draft.note(n));
        new AlertDialog.Builder(getContext()).setTitle("选择要修改的音垫").setItems(positions,(d,p)->{
            String[] notes=new String[35];for(int n=0;n<35;n++)notes[n]=InstrumentProtocol.note(n);
            new AlertDialog.Builder(getContext()).setTitle("分配音符").setSingleChoiceItems(notes,draft.note(p),(dialog,n)->{draft.assign(p,n);enabled.setChecked(true);selected=-1;paint();status.setText("音符已修改 · 保存后生效");dialog.dismiss();}).setNegativeButton("取消",null).show();
        }).setNegativeButton("取消",null).show();
    }
}
