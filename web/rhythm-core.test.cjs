const assert=require('node:assert/strict'),{Game,maskAt,arrange}=require('./rhythm-core.js'),fs=require('node:fs');
let g=new Game([[1000,300,14],[2000,300,15]]);assert.equal(g.hit(0,1000),14);assert.equal(g.combo,1);g.hit(0,1001);assert.equal(g.wrong,1);g.advance(2200);assert.equal(g.miss,1);
g=new Game([[1000,300,14]]);g.hit(0,-1);assert.equal(g.wrong,0);assert.equal(g.hit(0,1180),14);assert.equal(g.label,'OK');
assert.equal(maskAt([[0,400,0],[0,500,2],[300,100,0]],249),5n);assert.equal(maskAt([[0,400,0],[300,100,0],[0,500,2]].sort((a,b)=>a[0]-b[0]),260),4n);
assert.equal(maskAt([[0,300,34]],100),1n<<34n);assert.equal(maskAt([[0,300,34]],300),0n);
assert.deepEqual(arrange([[0,100,0],[1,100,7],[100,100,1],[400,100,2]],true),[[1,100,7],[400,100,2]]);
const web=fs.readFileSync(__dirname+'/rhythm-library.json'),android=fs.readFileSync(__dirname+'/../android/assets/rhythm-library.json');assert.deepEqual(web,android);const songs=JSON.parse(web);assert.equal(songs.length,6);for(const c of songs){const ns=arrange(c.notes,false);for(const n of ns){assert(n[2]>=0&&n[2]<35);assert(n[1]>0);}assert.equal(maskAt(ns,Math.max(...ns.map(n=>n[0]+n[1]))),0n);}
console.log('PASS: judgement windows, countdown, wrong/miss, 35-bit gates, repeated-note release, arrangement, six synchronized charts');

const melody=require("./rhythm-core.js").melody;assert.deepEqual(melody([[0,100,5],[0,100,20],[200,100,23],[600,100,21]],17,true),[[0,100,20],[600,100,21]]);assert.throws(()=>melody([[0,100,2]],17));
