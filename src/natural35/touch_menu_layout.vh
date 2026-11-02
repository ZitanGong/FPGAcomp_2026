// Shared pad/display contract: HDMI (128+x,64+v), v=575-raw_y.
// Insets are intentionally non-interactive; labels live inside these cards.
function [2:0] menu_tile;
 input [9:0] x,v;
 begin menu_tile={v>=352,x[9:8]}; end
endfunction
function menu_card;
 input [9:0] x,v;
 begin menu_card=x[7:0]>=16 && x[7:0]<240 &&
   ((v>=144 && v<320)||(v>=352 && v<528)); end
endfunction
function [3:0] menu_count;
 input [1:0] page;input [2:0] category;
 begin menu_count=page==1?7:category==0?3:category==1?6:
   category==2?3:category==3?8:category==4?3:category==6?5:7;end
endfunction
function [2:0] menu_note_col;
 input [9:0] x;
 begin menu_note_col=x<152?0:x<296?1:x<440?2:x<584?3:x<728?4:x<872?5:6;end
endfunction
function [9:0] menu_note_left;
 input [2:0] c;
 begin case(c)0:menu_note_left=8;1:menu_note_left=152;2:menu_note_left=296;
  3:menu_note_left=440;4:menu_note_left=584;5:menu_note_left=728;default:menu_note_left=872;endcase end
endfunction
function [2:0] menu_note_row;
 input [9:0] v;
 begin menu_note_row=v<232?4:v<304?3:v<376?2:v<448?1:0;end
endfunction
function [9:0] menu_note_top;
 input [2:0] r;
 begin case(r)4:menu_note_top=160;3:menu_note_top=232;2:menu_note_top=304;
  1:menu_note_top=376;default:menu_note_top=448;endcase end
endfunction
function menu_note_hit;
 input [9:0] x,v;
 reg [9:0] nx,ny;
 begin nx=x-menu_note_left(menu_note_col(x));ny=v-menu_note_top(menu_note_row(v));
  menu_note_hit=x>=8 && x<1016 && v>=160 && v<520 && nx>=4 && nx<140 && ny>=4 && ny<68;end
endfunction

// Discrete settings use labelled cards, continuous values retain sliders.
function menu_choice;input[2:0]c,i;
begin menu_choice=(c==0 && i!=1)||(c==1 && i==5)||
 (c==3 && (i==0 || i==4 || i==6 || i==7))||c==4;end endfunction
function[2:0]menu_choices;input[2:0]c,i;
begin menu_choices=(c==0 && i==0)||(c==3 && i==6)||(c==4 && i==2)?4:
 (c==4 && i==0)||(c==3 && i==7)?3:2;end endfunction
