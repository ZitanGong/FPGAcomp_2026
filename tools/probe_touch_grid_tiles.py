"""Isolated, pixel-exact v15 background ROM compression experiment."""
import hashlib
import json
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'sim_out/touch-patches-v15/grid-tiles-probe'


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    pixels = [int(x, 16) for x in (ROOT/'rom/touch_grid10.hex').read_text().split()]
    tiles, lookup, mapping = [], {}, []
    for ty in range(45):
        for tx in range(80):
            tile = tuple(pixels[(ty*8+y)*640+tx*8+x] for y in range(8) for x in range(8))
            if tile not in lookup:
                lookup[tile] = len(tiles)
                tiles.append(tile)
            mapping.append(lookup[tile])
    assert len(tiles) <= 256
    rebuilt = [tiles[mapping[(y//8)*80+x//8]][(y%8)*8+x%8]
               for y in range(360) for x in range(640)]
    assert rebuilt == pixels
    (OUT/'tile_map.hex').write_text(''.join(f'{v:02x}\n' for v in mapping), encoding='ascii')
    # Pad the pixel ROM to a power of two to avoid synthesis address guards.
    data = [v for tile in tiles for v in tile]
    data += [0]*(16384-len(data))
    (OUT/'tile_pixels.hex').write_text(''.join(f'{v:x}\n' for v in data), encoding='ascii')
    source = (ROOT/'src/hdmi/touch_xy_view.v').read_text()
    start = source.index('    reg [1:0] grid')
    end = source.index('    reg [9:0] ax,ay;', start)
    replacement = '''    wire [1:0] grid_code;
    generate if(MAX_TOUCH>4)begin: tiled_grid
        reg [7:0] map[0:3599] /* synthesis syn_romstyle="block_rom" */;
        reg [1:0] pixels[0:16383] /* synthesis syn_romstyle="block_rom" */;
        reg [7:0] tile;
        reg [5:0] subpixel;
        reg [1:0] value;
        initial begin
            $readmemh("sim_out/touch-patches-v15/grid-tiles-probe/tile_map.hex",map);
            $readmemh("sim_out/touch-patches-v15/grid-tiles-probe/tile_pixels.hex",pixels);
        end
        wire [11:0] map_addr={ay[8:3],6'd0}+{2'd0,ay[8:3],4'd0}+{5'd0,ax[9:3]};
        always @(posedge clk)begin
            tile<=map[map_addr];
            subpixel<={ay[2:0],ax[2:0]};
            value<=pixels[{tile,subpixel}];
        end
        assign grid_code=value;
    end else begin: original_grid
        reg [1:0] grid[0:230399] /* synthesis syn_romstyle="block_rom" */;
        reg [1:0] value;
        initial $readmemh("rom/touch_grid.hex",grid);
        always @(posedge clk)value<=grid[addr];
        assign grid_code=value;
    end endgenerate
'''
    # The RAM output register is the original code stage, not an added stage.
    # Replace all uses of code by the output directly; original code assignment
    # would otherwise introduce a ninth display cycle.
    source = source[:start]+replacement+source[end:]
    source = source.replace('    reg [1:0] code;\n', '')
    source = source.replace('case(code)', 'case(grid_code)')
    source = source.replace('addr<=0;code<=0;', 'addr<=0;')
    source = source.replace('            code<=grid[addr];\n', '')
    source = source.replace('    reg [9:0] ax,ay;\n    reg [17:0] addr;\n', '')
    source = source.replace('    wire [1:0] grid_code;',
                            '    reg [9:0] ax,ay;\n    reg [17:0] addr;\n    wire [1:0] grid_code;')
    target = OUT/'touch_xy_view.v'
    target.write_text(source, encoding='utf-8')
    icarus = ROOT.parent/'tmp/piano-iverilog/bin'
    for name in ['tb_touch_xy_view', 'tb_touch_patch_video']:
        image = OUT/f'{name}.vvp'
        for suffix, command in [
            ('compile', [icarus/'iverilog.exe', '-g2012', '-s', name, '-o', image, target, ROOT/f'sim/{name}.sv']),
            ('replay', [icarus/'vvp.exe', image])]:
            with (OUT/f'{name}-{suffix}.log').open('w') as log:
                subprocess.run(list(map(str,command)), cwd=ROOT, stdout=log, stderr=subprocess.STDOUT, check=True)
        assert 'PASS ' in (OUT/f'{name}-replay.log').read_text()
    record = dict(passed=True, tiles=len(tiles), original_bits=len(pixels)*2,
                  packed_bits=len(mapping)*8+len(data)*2,
                  pixels_checked=921600, pipeline_cycles=8,
                  source_sha256=hashlib.sha256(target.read_bytes()).hexdigest())
    (OUT/'check.json').write_text(json.dumps(record, indent=2)+'\n')
    print(json.dumps(record, indent=2))


if __name__ == '__main__':
    main()
