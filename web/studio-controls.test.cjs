const {test}=require('node:test');const assert=require('node:assert/strict');
const {decode}=require('./studio-controls.js');
test('menu capability decodes signed cents and selected note',()=>{
 assert.deepEqual(decode([1,3,15,56,255,1,3,2,1,15]),{caps:3,note:15,cents:-200,saved:true,page:3,category:2,item:1,selected:15});
});
test('unknown and malformed tuning frames do not enable writes',()=>{
 for(const data of [[2,3,15,0,0,0,0,0,0,14],[1,3,35,0,0,0,0,0,0,14],[1,3,14,201,0,0,0,0,0,14],[1,3,14,55,255,0,0,0,0,14],[1,3,14,0,0,0,4,0,0,14],[1,3,14]])assert.equal(decode(data),null);
});
