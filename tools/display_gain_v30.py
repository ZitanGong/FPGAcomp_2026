"""Display-only, saturating 8x sensitivity. Audio datapath is unchanged."""
from pathlib import Path

def apply(root):
    path = root / 'src/natural35/top_natural35.v'
    text = path.read_text(encoding='utf-8')
    old = "if(mag >= 16'd8160) peak_level = 8'hFF;   // 255 * 32\n            else peak_level = mag[12:5];"
    new = "if(mag >= 16'd1020) peak_level = 8'hFF;   // Display only: 255 * 4\n            else peak_level = mag[9:2];"
    assert text.count(old) == 1
    text = text.replace(old, new)
    start = text.index('                    // The mixer runs one full-level note')
    end = text.index('                    scope_amp', start)
    text = text[:start] + ('                    // Display-only 8x sensitivity relative to v29; saturate\n'
                          '                    // before narrowing. PCM, audio gain and sample timing\n'
                          '                    // are unchanged. Keep the 128-sample peak window.\n') + text[end:]
    path.write_text(text, encoding='utf-8')
    p = root / 'build_natural35.tcl'
    text = p.read_text().replace('synth_natural35_v29', 'synth_natural35_v30')
    text = text.replace('set_option -replicate_resources 1', 'set_option -replicate_resources 0')
    p.write_text(text)

if __name__ == '__main__':
    apply(Path(__file__).resolve().parents[1])
