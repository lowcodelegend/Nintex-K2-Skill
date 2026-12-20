'use strict';
const {check,until,wait}=require('./RuntimeChecks.cjs');
const {fit,appearance}=require('./WorkspaceChecks.cjs');

function cents(input){
 const s=String(input).replaceAll(',','');
 if(!/^\d+(?:\.\d{1,2})?$/.test(s))return NaN;
 const [major,minor='']=s.split('.');
 return Number(major)*100+Number(minor.padEnd(2,'0'));
}
async function inspectAmounts(x,capture){
 const {step,mark,owner,peer,run,brief,code,home,panel,spec}=x;
 const selected=brief.spendingReport===true;
 const chart=spec.application.views.find(v=>v.name===code+'.Claim values')?.charts?.[0];
 const styled=Boolean(spec.application.styleProfile);
 check(selected===Boolean(chart)&&selected===spec.application.forms.some(f=>f.name===code+'.Insights'),'Spending report selection changed.');
 if(!selected)return;
 check(chart.controlType==='DynamicChart','Expected the native Dynamic Chart control.');
 const labels=['Visible claims','Approved claims','All amounts ('+brief.currency+')','Approved amount ('+brief.currency+')'];
 const measures=['ClaimCount','ApprovedCount','TotalAmount','ApprovedAmount'];
 const approved=cents(run.total),rejected=cents(run.lower);
 check(approved>0&&rejected>0,'Invalid scenario amounts.');
 for(const who of [owner,peer]){
  const allowed=who===owner;
  step('spending report '+(allowed?'values':'former reviewer'));
  const p=await home(who),t=p.t;
  await p.field('btnInsights').focus();
  await t.keyboard.press('Enter');
  await t.waitForURL(u=>u.pathname.endsWith('/Form/'+code+'.Insights/'),{timeout:15000});
  await who.verify(t);
  const report=panel(t);
  await appearance(x,t,false);
  const container=t.locator('.DynamicChartContainer:visible');
  await container.locator('svg').waitFor();
  await report.seen(allowed?'Rejected':'No items to display');
  await report.equals('dlbClaimCount',allowed?'2':'0');
  const values=[];
  for(const [i,key] of measures.entries()){
   await report.seen(labels[i]);
   const raw=await report.value('dlb'+key);
   check(await report.field('dlb'+key).isVisible()&&raw.length,'Hidden or blank metric.');
   values.push(i<2?Number(raw):cents(raw));
  }
  const expected=allowed?[2,1,approved+rejected,approved]:[0,0,0,0];
  check(values.every((v,i)=>v===expected[i]),'Metric values differ from the expected totals.');
  const rows=await t.locator('table.grid-content-table:visible tbody tr').evaluateAll(ls=>
    ls.map(r=>[...r.querySelectorAll('.runtime-list-item')].map(e=>e.textContent.trim())).filter(row=>row.length));
  const marks=container.locator('.k-chart-point');
  if(allowed){
   await until(async()=>await marks.count()===2,'Expected one chart mark per outcome.');
   const points=await marks.evaluateAll(ls=>ls.map(e=>e.getAttribute('aria-label')));
   const texts=await container.locator('svg text').allTextContents();
   check(rows.length===2&&rows.every((line,i)=>line[0]===['Approved','Rejected'][i]&&line[1]==='1'&&
    texts.includes(line[0])&&cents(line[2])===[approved,rejected][i]&&cents(points[i])===cents(line[2])),
    'Accessible breakdown and plotted data disagree.');
   if(chart.valueDecimals===2){
    const amounts=texts.filter(t=>/^\d+\.\d\d$/.test(t.replaceAll(',',''))).map(cents);
    check(amounts.includes(approved)&&amounts.includes(rejected),'Missing two-place amount labels.');
   }
  }else{
   await report.seen(chart.emptyState);
   check(!rows.length&&!await marks.count()&&!await report.has('Approved')&&!await report.has('Rejected'),'Restricted report revealed an amount.');
  }
  const panels=[];
  for(const width of (allowed?[1366,768,375]:[375])){
   const audit=await fit(t,width,styled);
   const layout=await t.evaluate(({styled,measures})=>{
    const container=document.querySelector('.DynamicChartContainer'),svg=container.querySelector('svg');
    const labels=[...svg.querySelectorAll('text')].filter(e=>e.textContent.trim());
    const bounds=svg.getBoundingClientRect();
    const aligned=Math.abs(bounds.width-container.getBoundingClientRect().width)<4;
    const textFits=labels.every(e=>{const r=e.getBoundingClientRect();return r.left>=bounds.left-1&&r.right<=bounds.right+1});
    const readable=labels.every(e=>parseFloat(getComputedStyle(e).fontSize)>=10);
    const pairs=measures.map(key=>['lbl','dlb'].map(prefix=>document.querySelector('[name="'+prefix+key+'"]').getBoundingClientRect()));
    const pairing=!styled||pairs.every(([a,b])=>Math.abs(a.left-b.left)<=3&&a.bottom<=b.top+2);
    return {aligned,textFits,readable,pairing,figures:document.querySelectorAll('[data-k2-metric]').length};
   },{styled,measures});
   check(layout.aligned&&layout.readable&&layout.textFits&&layout.pairing&&(!styled||layout.figures===8),
    'Review the amount chart or metric layout at '+width+'px.');
   panels.push({width,overflow:audit.overflow,...layout});
   if(allowed&&width!==768){
    await t.evaluate(()=>window.scrollTo(0,0));
    await capture(t,'report-'+width);
    await container.scrollIntoViewIfNeeded();
    await capture(t,'amounts-'+width);
   }
  }
  await report.field('btnReportBack').focus();
  await t.keyboard.press('Enter');
  await t.waitForURL(u=>u.pathname.endsWith('/Form/'+code+'.Home/'),{timeout:15000});
  await p.ready();await who.verify(t);
  await t.close();
  mark(allowed?'native spending metrics, Dynamic Chart, equivalent table and keyboard navigation':'former reviewer receives zero totals, empty chart and no claims',
    {claims:values[0],approved:values[1],totalCents:values[2],approvedCents:values[3],categories:rows.length,panels});
 }
}
module.exports={inspectAmounts,cents};
