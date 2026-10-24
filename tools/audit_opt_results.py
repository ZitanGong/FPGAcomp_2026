"""Collect physical resources and ALL timing categories without hiding recovery.

This is reporting only. It never copies a bitstream into the release directory.
"""
from pathlib import Path
import json,re,hashlib
ROOT=Path(__file__).resolve().parents[1]
rows=[]
for directory in sorted((ROOT/'sim_out/v17-physical').glob('pnr-*')):
    result=directory/'pnr-result.json'
    if not result.exists():continue
    row=json.loads(result.read_text(encoding='utf-8'))
    row.pop('source_sha256',None)
    report=directory/'impl/pnr/synth21_touch_performance_v17.rpt.txt'
    if report.exists():
        content=report.read_text(encoding='utf-8',errors='replace')
        row['resources']={name:(float(m[1]) if '.' in m[1] else int(m[1])) for name in ['Logic','Register','CLS','BSRAM','DSP']
                          if (m:=re.search(r'^\s*'+name+r'\s*\|\s*(\d+(?:\.\d+)?)/',content,re.M))}
        duration=re.search(r'Total Time and Memory Usage:.*',content)
        row['physical_duration']=duration[0] if duration else None
    timing=directory/'impl/pnr/synth21_touch_performance_v17.tr'
    if timing.exists():
        content=timing.read_text(encoding='utf-8',errors='replace')
        categories={}
        for name,body in re.findall(r'3\.1\.\d+ ([^\r\n]+)\r?\n(.*?)(?=\n3\.|\Z)',content,re.S):
            slacks=re.findall(r'^\s*\d+\s+(-?\d+\.\d+)\s',body,re.M)
            if slacks:categories[name]=dict(min_ns=min(map(float,slacks)),negative_reported=any(v.startswith('-') for v in slacks))
        row['all_path_categories']=categories
        row['violated_endpoints']={name:int(value) for name,value in re.findall(r'<Numbers of ([^>]+Violated Endpoints)>:(\d+)',content)}
        row['reported_path_timing_pass']=bool(categories) and all(not v['negative_reported'] for v in categories.values()) and all(v==0 for v in row['violated_endpoints'].values())
        # A report parser cannot certify that false paths are justified or that
        # missing recovery/removal paths are physically safe. In particular,
        # this project inherits HDMI RESET exceptions from the v18 baseline.
        row['full_timing_closed']=None
        row['full_timing_review']='Not certified by this parser; review constraints and reset exceptions.'
    rows.append(row)
out=ROOT/'sim_out/v17-validation/physical-audit.json'
out.write_text(json.dumps(rows,indent=2),encoding='utf-8')
print(json.dumps(rows,indent=2))
