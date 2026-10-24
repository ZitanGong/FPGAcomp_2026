from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
p=ROOT/'web/natural35.js';s=p.read_text()
def rep(a,b):
 global s
 assert s.count(a)==1,(a,s.count(a));s=s.replace(a,b)
rep("const native=!!root.AndroidNative;", "const native=!!root.AndroidNative;\n let demoMock=[0,0,0,0,1,7,20,0,128,14,40];")
rep("if(cmd===134 && d.length===11 && d[0]===3 && d[1]>=1 && d[1]<=3)","if(cmd===134 && validMatrix(d))")
rep("controls();if(timeout)","controls();root.PerformanceControls?.received?.(d);if(timeout)")
rep("$('source').disabled=linked;paint();}","$('source').disabled=linked;paint();root.PerformanceControls?.refresh?.();}")
rep("function simulate(cmd,d){", "function simulate(cmd,d){\n  if(cmd===34){demoMock[0]=d[0];if(!d[0])demoMock[1]=demoMock[2]=0;}\n  if(cmd>=35&&cmd<=39){const offset=1+(cmd-35)*2;demoMock[offset]=d[0];demoMock[offset+1]=d[1];}")
rep("received(134,[3,actualLayout,", "received(134,[4,actualLayout,")
rep("...maskBytes(actual)]);", "...maskBytes(actual),...demoMock]);")
rep("[CMD.GATE,CMD.GATE21,CMD.VOLUME].includes(cmd)","[CMD.GATE,CMD.GATE21,CMD.VOLUME,35].includes(cmd)")
rep("function disconnected(reason){", "function disconnected(reason){root.PerformanceControls?.reset?.();")
rep("function connected(label){", "function connected(label){\n  root.PerformanceControls?.reset?.();")
rep("build(1);controls();", "root.PerformanceControls.mount({send,release,hold,linked:()=>linked,mock:()=>mock,timbre:()=>Number($('timbre').value),expression:()=>$('expression').checked});\n build(1);controls();")
p.write_text(s,encoding='utf-8')
p=ROOT/'web/natural35.html';s=p.read_text();s=s.replace('<script src="natural35.js">','<script src="performance-controls.js"></script><script src="natural35.js">');p.write_text(s,encoding='utf-8')
