(function(root){'use strict';
function arrange(notes,easy){const sorted=notes.map(n=>n.slice()).sort((a,b)=>a[0]-b[0]);if(!easy)return sorted;let last=-1000,out=[];for(let i=0;i<sorted.length;){let j=i+1,best=sorted[i];while(j<sorted.length&&sorted[j][0]-sorted[i][0]<=35){if(sorted[j][2]>best[2])best=sorted[j];j++;}if(best[0]-last>=250){out.push(best);last=best[0];}i=j;}return out;}
class Game{constructor(notes){this.notes=notes;this.state=notes.map(()=>0);this.combo=this.best=this.points=this.miss=this.wrong=0;this.label='';this.judged=-9999;}
 advance(t){this.notes.forEach((n,i)=>{if(!this.state[i]&&t>n[0]+180){this.state[i]=2;this.miss++;this.combo=0;this.label='MISS';this.judged=t;}});}
 hit(lane,t){this.advance(t);if(t<0)return null;let index=-1,distance=181;this.notes.forEach((n,i)=>{let d=Math.abs(n[0]-t);if(!this.state[i]&&n[2]%7===lane&&d<distance){index=i;distance=d;}});this.judged=t;if(index<0){this.wrong++;this.combo=0;this.label='错音';return 14+lane;}this.state[index]=1;this.combo++;this.best=Math.max(this.best,this.combo);this.points+=distance<=60?100:distance<=120?70:40;this.label=distance<=60?'PERFECT':distance<=120?'GOOD':'OK';return this.notes[index][2];}
 score(){return Math.round(this.points*100/(this.notes.length+this.wrong));}
 accuracy(){const judged=this.state.filter(Boolean).length+this.wrong;return judged?Math.round(this.points/judged):100;}}
function maskAt(notes,t){let mask=0n;for(let i=0;i<notes.length;i++){const [at,d,p]=notes[i];if(at>t)break;if(at+d<=t)continue;let end=at+d;for(let j=i+1;j<notes.length&&notes[j][0]<=end+50;j++)if(notes[j][2]===p&&notes[j][0]>at){end=Math.min(end,notes[j][0]-50);break;}if(t<end)mask|=1n<<BigInt(p);}return mask;}
const api={arrange,Game,maskAt};if(typeof module!=='undefined')module.exports=api;root.RhythmCore=api;
})(globalThis);
