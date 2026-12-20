'use strict';
const {journey,check}=require('./RuntimeChecks.cjs');
const {fixture}=require('./RecordSession.cjs');
journey(async state=>{
 const x=await fixture(state),mode=process.argv[6];
 if(x.expense){
   check(mode==='expense','Unexpected expense journey.');
   return require('./RecordExpense.cjs').expense(x);
 }
 if(mode==='schedule-read'){
   check(x.spec.application.forms.some(f=>f.name===x.code+'.Schedule'),'No schedule found.');
   return require('./RecordSchedule.cjs').schedule(x,true);
 }
 const phases=require('./RecordInvestigation.cjs');
 check(['investigation','completion'].includes(mode),'Choose one investigation test phase.');
 await phases[mode](x);
}).catch(()=>{console.error('Unable to begin the record journey.');process.exitCode=1});
