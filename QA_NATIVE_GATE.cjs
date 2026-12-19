const fs=require('node:fs'), assert=require('node:assert/strict');
const schema=JSON.parse(fs.readFileSync('SCHEMA_V11_REFERENCE.json','utf8').replace(/^\uFEFF/,''));
const gate=require('./DEV04_EVENT_GATE.js').create(schema);
const groups=JSON.parse(fs.readFileSync('NATIVE_EVENTS.json','utf8'));
let count=0;
for(const g of groups){
 let state=gate.open({heroId:g.hero,runSessionId:g.run,difficulty:'NORMAL',potions:3,manaElixirs:1});
 for(const e of g.events.filter(e=>e.type!=='BRIDGE_READY')){
  const result=gate.transition(state,e);assert.equal(result.ok,true,g.hero+' '+e.type+' '+e.refKey+': '+result.reason);
  state=result.state;count++;console.log('PASS',g.hero,e.type,e.refKey);
 }
 assert.equal(state.phase,'return_requested');assert.equal(state.potions,2);assert.equal(state.outcome,'VICTORY');
}
console.log('QA_GATE_RESULT='+JSON.stringify({passed:count,total:count,heroes:groups.length}));
