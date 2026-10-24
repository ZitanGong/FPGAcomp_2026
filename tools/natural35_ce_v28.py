def apply(root):
    p=root/'src/audio/pt8211_tx.v';s=p.read_text()
    old='    assign ce=fall && slot==30;'
    new="""    // Predict the next counter value: ce is high at cnt=975, unchanged.
    reg ce_registered;
    assign ce=ce_registered;
    always @(posedge clk) begin
        if(rst) ce_registered<=0;
        else ce_registered<=(cnt==10'd974);
    end"""
    if old in s:s=s.replace(old,new)
    else:assert new in s
    p.write_text(s)
    p=root/'build_natural35.tcl';p.write_text(p.read_text().replace('synth_natural35_v27','synth_natural35_v28'))
