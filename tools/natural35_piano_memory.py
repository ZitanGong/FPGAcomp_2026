"""Keep modal states in the existing context RAM instead of a live register copy.

RUN state 1 prefetches the current modal word; state 2 consumes it. State 7
queues the complete updated word and RAM writes it in state 8. The original
arithmetic and per-mode clock schedule are unchanged. Only three scalar context
words need to be swapped at voice boundaries.
"""
import re

def optimize(bank):
    start=bank.index('        // ---- live per-mode state')
    end=bank.index('        // ---- FSM',start)
    bank=bank[:start]+'''        // Modal state lives directly in ctxm, one read/write per mode.
        reg [31:0] next_phase;
        reg [27:0] next_fast,next_slow;
        reg [15:0] next_attack;

'''+bank[end:]
    bank=bank.replace('wire[6:0]read_addr=(ephase==E_SWIN && sub && widx<NWORD-1)?caddr+7\'d1:caddr;',
      "wire[6:0]read_addr=ephase==E_RUN ? slot*NWORD+index : ((ephase==E_SWIN && sub && widx<NWORD-1)?caddr+7'd1:caddr);")
    bank,n=re.subn(r"                if\(w<7'd16\) begin.*?end else if\(w==7'd16\) begin", "                if(w==7'd16) begin",bank,flags=re.S);assert n==1
    bank,n=re.subn(r"            if\(widx<7'd16\) begin.*?end else if\(widx==7'd16\) begin", "            if(widx==7'd16) begin",bank,flags=re.S);assert n==1
    bank=bank.replace('widx<=0','widx<=16')
    bank=bank.replace('ephase<=E_IDLE; slot<=0;', 'next_phase<=0;next_fast<=0;next_slow<=0;next_attack<=0;\n                ephase<=E_IDLE; slot<=0;',1)
    for old,new in [('phases[index]','ctx_q[31:0]'),('fast[index]','ctx_q[59:32]'),('slow[index]','ctx_q[87:60]'),('modal_attack[index]','ctx_q[103:88]')]:
        # RHS replacements must not affect the update targets.
        bank=bank.replace(':'+old,':'+new)
    bank=bank.replace('phases[index]<=','next_phase<=')
    bank=bank.replace('fast[index]<=','next_fast<=')
    bank=bank.replace('slow[index]<=','next_slow<=')
    bank=bank.replace('modal_attack[index]<=','next_attack<=')
    bank=bank.replace('7: begin level_product<=mul_result[32:0]; state<=8; end',
      '''7: begin
                        level_product<=mul_result[32:0]; state<=8;
                        ctx_we<=1;ctx_wa<=slot*NWORD+index;
                        ctx_wd<={next_attack,next_slow,next_fast,next_phase};
                    end''')
    assert not re.search(r'\b(phases|fast|slow|modal_attack)\[',bank)
    return bank
