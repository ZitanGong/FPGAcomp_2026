import re
def verify(root):
    s=(root/'src/natural35/natural35_ble_link.v').read_text()
    assert re.findall(r'^\s*matrix_layout\s*<=\s*([^;]+);',s,re.M)==['1','d0[1:0]']
    assert "8'h20:if(MATRIX_EN && rx_len==1 && (d0>=1 && d0<=3))begin\n                        matrix_layout<=d0[1:0];" in s
    t=(root/'src/natural35/top_natural35.v').read_text()
    assert 'generate if(TOUCH_CAPTURE) begin: capture_link' in t and 'assign matrix_layout=0;' in t
def apply(root):
    verify(root)
    p=root/'src/natural35/top_natural35.v';s=p.read_text()
    old='wire matrix_active=MATRIX32 && matrix_layout!=0;'
    new='wire matrix_active=MATRIX32 && !TOUCH_CAPTURE; // Layout is reset to 1; only 1..3 are accepted.'
    assert old in s;s=s.replace(old,new);p.write_text(s)
    p=root/'build_natural35.tcl';p.write_text(p.read_text().replace('synth_natural35_v28','synth_natural35_v29').replace('set_option -replicate_resources 0','set_option -replicate_resources 1').replace('set_option -route_maxfan 50','set_option -route_maxfan 25'))
