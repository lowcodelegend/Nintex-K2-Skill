'use strict';
const assert=require('node:assert/strict');
const {plan,verify}=require('./DesignerChecks.cjs');
const id=i=>'00000000-0000-0000-0000-'+String(i).padStart(12,'0');
const app={solutionCode:'TST',rootCategoryPath:'K2 Skills\\TST.Register',
 views:[{name:'TST.Head'},{name:'TST.Browse'}],forms:[{name:'TST.Home',views:['TST.Head','TST.Browse']}]};
const inv={code:'TST',root:app.rootCategoryPath,artifacts:[...app.forms,...app.views].map((o,i)=>
 ({name:o.name,id:id(i+1),version:1,kind:i?'View':'Form'}))};
const [form]=plan(app,inv);
for(const change of [
 x=>x.code='BAD',x=>x.artifacts[1].id=id(1),x=>x.artifacts.splice(2,1),x=>x.artifacts[0].kind='View',
 x=>x.artifacts[0].version=0,x=>x.artifacts[1].name='TST.Unexpected'
]){
 const modified=structuredClone(inv);change(modified);
 assert.throws(()=>plan(app,modified));
}
const result={name:'TST.Home',id:id(1),canvases:[id(2),id(3)],items:[id(3),id(2),id(2)],
 events:12,validations:0,badges:0,popups:0,pageErrors:0};
assert.deepEqual(verify(form,result).viewIds,[id(2),id(3)]);
for(const fault of [{name:'TST.Other'},{id:id(2)},{items:[id(2)]},{items:[...result.items,id(4)]},
 {canvases:[id(2),id(2)]},{events:0},{validations:1},{badges:1},{popups:1},{pageErrors:1}]){
 assert.throws(()=>verify(form,{...result,...fault}));
}
console.log('PASS Designer inventory, exact target, canvas coverage, events, diagnostics and dialog checks.');
