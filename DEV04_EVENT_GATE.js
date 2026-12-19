/* DEV04 V04 bridge event gate. Pure transition; no wallet, reward formula or save duplication.
   Caller must commit validated event to authoritative CORE08 before retaining next state.
   Local browser game only; not a trusted online anti-cheat boundary. */
(function(root){
"use strict";
const create=(schema)=>{
 const r=schema.stageEp1EconomyCapManifest.validRefKeys;
 const sets={ENEMY_KILLED:new Set([...r.overworldRegularEnemies,...r.caveRegularEnemies]),BOSS_DEFEATED:new Set([...r.miniBosses,...r.mainBoss]),CHEST_OPENED:new Set(r.chestsAndRelic),SECRET_FOUND:new Set(r.secretZones),HOSTAGE_RESCUED:new Set(r.hostages),CHECKPOINT_REACHED:new Set(r.checkpoints)};
 const validId=s=>typeof s==="string"&&s!=="__proto__"&&s.length>0&&s.length<=128&&/^[A-Za-z0-9_:-]+$/.test(s);
 const n=v=>Number.isSafeInteger(v)&&v>=0;
 // heroId is selected by the trusted host at run intake, not by the incoming event.
 // A catalog entry is not permission to unlock a career. Host must enforce entitlement.
 const knownHero=id=>validId(id)&&Object.hasOwn(schema.heroCatalog||{H01:true},id)&&schema.heroCatalog?.[id]?.status!=="RESERVED_FUTURE";
 function open({runSessionId,difficulty,potions,manaElixirs,heroId="H01"}){
  if(!validId(runSessionId)||!knownHero(heroId)||!["EASY","NORMAL","HARD"].includes(difficulty)||!n(potions)||!n(manaElixirs))throw Error("Invalid run intake");
  return {runSessionId,heroId,difficulty,potions,manaElixirs,phase:"waiting",seen:{},refs:{},outcome:null};
 }
 function transition(previous,e){
  const reject=reason=>({ok:false,reason,state:previous});
  if(!e||!knownHero(previous.heroId??"H01")||e.runSessionId!==previous.runSessionId||e.heroId!==(previous.heroId??"H01")||e.difficulty!==previous.difficulty||!validId(e.refKey)||typeof e.type!=="string")return reject("scope");
  if(e.eventRefId!==[e.runSessionId,e.type,e.refKey].join(":"))return reject("event_identity");
  const d=e.data||{}, key=e.eventRefId;
  if(typeof d!=="object"||Array.isArray(d))return reject("event_data");
  const sig=JSON.stringify([e.type,e.refKey,d]);
  if(Object.hasOwn(previous.seen,key))return previous.seen[key]===sig?{ok:true,duplicate:true,state:previous}:reject("conflicting_replay");
  if(previous.phase==="returned"||previous.phase==="return_requested")return reject("closed");
  const state=JSON.parse(JSON.stringify(previous)); 
  if(e.type==="STAGE_START"){
    if(state.phase!=="waiting"||d.stageId!==schema.stageId||d.mode!=="full"||d.potions!==state.potions||d.manaElixirs!==state.manaElixirs)return reject("start");
    state.phase="playing";
  }else if(Object.hasOwn(sets,e.type)){
    if(state.phase!=="playing"||!sets[e.type].has(e.refKey))return reject("unregistered_or_not_playing");
    if(e.type==="BOSS_DEFEATED"&&d.role!==(r.mainBoss.includes(e.refKey)?"MAIN_BOSS":"MINIBOSS"))return reject("boss_role");
    if(Object.hasOwn(state.refs,e.refKey))return reject("repeated_ref");
    if(e.type==="CHECKPOINT_REACHED"&&(d.potions!==state.potions||d.manaElixirs!==state.manaElixirs))return reject("checkpoint_inventory");
    state.refs[e.refKey]=e.type;
  }else if(e.type==="ITEM_USED"){
    if(state.phase!=="playing")return reject("item_phase");
    const k=d.itemId==="POTION_HP"?"potions":d.itemId==="ELIXIR_SP"?"manaElixirs":null;
    if(!k||!e.refKey.startsWith(d.itemId+"_")||!n(d.remaining)||state[k]===0||d.remaining!==state[k]-1)return reject("item_count");
    state[k]=d.remaining;
  }else if(e.type==="STAGE_RESULT"){
    if(state.phase==="result"&&state.outcome==="SURRENDER"&&d.outcome==="SURRENDER")return {ok:true,duplicate:true,state:previous};
    if(!["playing","defeat"].includes(state.phase))return reject("result_phase");
    if(!["VICTORY","DEFEAT","SURRENDER"].includes(d.outcome))return reject("outcome");
    if(d.outcome==="VICTORY"&&(e.refKey!=="EP1_VICTORY_FINAL"||state.phase!=="playing"||!r.mainBoss.every(k=>state.refs[k]==="BOSS_DEFEATED")||!state.refs[r.miniBosses[0]]))return reject("missing_boss_proof");
    state.outcome=d.outcome;state.phase=d.outcome==="DEFEAT"?"defeat":"result";
  }else if(e.type==="CHECKPOINT_RESPAWN"){
    if(state.phase!=="defeat"||d.remainingPotions!==state.potions||d.remainingElixirs!==state.manaElixirs)return reject("retry_inventory_or_phase");
    state.phase="playing";state.outcome=null;
  }else if(e.type==="RETURN_TO_CAMP_REQUEST"){
    if(!["result","defeat"].includes(state.phase)||d.outcome!==state.outcome||e.refKey!=="EXIT_"+d.outcome||d.remainingPotions!==state.potions||d.remainingElixirs!==state.manaElixirs)return reject("return_mismatch");
    if(!Array.isArray(d.clearedRefs)||new Set(d.clearedRefs).size!==d.clearedRefs.length||d.clearedRefs.some(k=>!validId(k)||(!Object.hasOwn(state.refs,k)&&!r.destructibleProps.includes(k)))||Object.keys(state.refs).some(k=>!d.clearedRefs.includes(k)))return reject("return_refs_mismatch");
    state.phase="return_requested";
  }else return reject("unsupported_event");
  state.seen[key]=sig;
  return {ok:true,duplicate:false,state,event:{type:e.type,refKey:e.refKey,eventRefId:key,data:JSON.parse(JSON.stringify(d))}};
 }
 return {open,transition};
};
const api={create};if(typeof module!=="undefined"&&module.exports)module.exports=api;else root.DEV04EventGate=api;
})(typeof globalThis!=="undefined"?globalThis:this);
