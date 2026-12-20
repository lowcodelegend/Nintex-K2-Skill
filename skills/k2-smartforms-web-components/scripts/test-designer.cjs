// Read-only in K2. Capture only counts and the requested control tags.
// node test-designer.cjs https://host/Designer/ app-widget [another-tag ...]
'use strict';
const fs=require('node:fs'),path=require('node:path'),{spawnSync}=require('node:child_process');
const {chromium}=require('playwright-core');
const [address,...tags]=process.argv.slice(2);
const absent=tags[0]==='--absent';
if(absent)tags.shift();
const session=process.env.K2_TEST_SESSION||'attended-dev';
let step='validating the dedicated browser and Designer URL';
function requireState(condition){if(!condition)throw Error('check failed')}
(async()=>{
  const root=new URL(address);
  requireState(root.protocol==='https:'&&!root.username&&!root.password&&!root.search&&!root.hash&&/^\/Designer\/?$/i.test(root.pathname));
  requireState(tags.length&&tags.every(t=>/^[a-z][a-z0-9]*(?:-[a-z0-9]+)+$/.test(t))&&new Set(tags).size===tags.length);
  let browser,ctx,page;
  try{
    if(session==='integrated'){
      browser=await chromium.launch({channel:process.env.K2_BROWSER_CHANNEL||'msedge',headless:true});
      ctx=await browser.newContext();
    }else{
      const base=path.resolve(process.env.LOCALAPPDATA,'K2Skills');
      requireState(['attended-dev','attended-peer'].includes(session));
      const s=JSON.parse(fs.readFileSync(path.join(base,'Sessions',session+'.json'),'utf8').replace(/^\uFEFF/,''));
      requireState(s.port===(session==='attended-peer'?9347:9346));
      requireState(path.resolve(s.profilePath).toLowerCase()===path.join(base,'BrowserProfiles',session).toLowerCase());
      requireState(root.origin===s.runtimeOrigin||root.origin==='https://localhost');
      step='connecting to the dedicated signed-in session';
      browser=await chromium.connectOverCDP('http://127.0.0.1:'+s.port,{timeout:6000});
      ctx=browser.contexts()[0];
      // Discarded tabs may be absent from Playwright. The PowerShell preflight independently
      // binds the loopback listener to the Edge process and its dedicated profile.
      step='checking profile ownership before opening Designer';
      const verified=Number.isInteger(s.edgeProcessId)&&s.edgeProcessId>0&&Number(process.env.K2_DESIGNER_PROFILE_PID)===s.edgeProcessId;
      requireState(verified||ctx.pages().some(p=>{
        const u=new URL(p.url());
        return u.origin===s.runtimeOrigin&&/^\/Runtime\//i.test(u.pathname) ||
          u.origin===root.origin&&/^\/(?:Designer|Management)\//i.test(u.pathname);
      }));
    }
    step='opening a fresh Designer landing page (check sign-in)';
    page=await ctx.newPage();page.setDefaultTimeout(18000);
    let pageErrors=0,failedAssets=0;
    page.on('pageerror',()=>pageErrors++);
    page.on('response',r=>{
      const u=new URL(r.url());
      if(u.origin===root.origin&&/GETCUSTOMCONTROL/i.test(u.searchParams.get('method')||'')&&r.status()>=400)failedAssets++;
    });
    // Never take an old browser cache hit as evidence of the live definition.
    await page.route('**/*',route=>route.continue());
    const r=await page.goto(root.href,{waitUntil:'domcontentloaded',timeout:35000});
    requireState(r?.ok()&&new URL(page.url()).origin===root.origin);
    step='checking Designer content and registered custom elements';
    await page.locator('#AppStudioIntroOSB').waitFor({state:'visible'});
    step='checking registered tags in Designer';
    if(!absent)await page.waitForFunction(names=>names.every(name=>!!customElements.get(name)),tags);
    await page.waitForTimeout(1300);
    step='comparing the Designer document with and without the selected control CSS';
    const audit=await page.evaluate(tags=>{
      const list=Array.from(document.styleSheets).filter(s=>{
        if(!s.href)return false;
        const u=new URL(s.href);
        return u.origin===location.origin&&u.searchParams.get('method')==='GETCUSTOMCONTROLSTYLEFILE'&&
          tags.includes(u.searchParams.get('controlName'));
      });
      const styles=list.map(sheet=>({tag:new URL(sheet.href).searchParams.get('controlName'),
        text:Array.from(sheet.cssRules).map(r=>r.cssText).join('\n')}));
      const nodes=[...document.querySelectorAll('body,body div,body p,body section,body header,body a,body button,body span,body input')]
        .filter(e=>!e.closest(tags.map(t=>t+', [customtag="'+t+'"]').join(',')));
      const record=()=>{
        return nodes.map(e=>{
          const s=getComputedStyle(e),r=e.getBoundingClientRect();
          return [r.x,r.y,r.width,r.height,s.padding,s.margin,s.display,s.position,s.opacity,s.visibility,
            s.background,s.color,s.border,s.font,s.overflow,s.pointerEvents].join('|');
        });
      };
      const before=record(), disabled=list.map(s=>s.disabled);
      let diff=0;
      try{
        list.forEach(s=>{s.disabled=true});
        diff=record().filter((x,i)=>x!==before[i]).length;
      }finally{list.forEach((s,i)=>{s.disabled=disabled[i]})}
      const intro=document.getElementById('AppStudioIntroOSB').getBoundingClientRect();
      return {nodes:nodes.length,diff,styles,landingVisible:intro.width>0&&intro.height>0&&intro.bottom>0&&intro.top<innerHeight};
    },tags);
    const {styles,...metrics}=audit;
    const counts=Object.fromEntries(tags.map(tag=>[tag,styles.filter(s=>s.tag===tag).length]));
    const summary={counts,...metrics,pageErrors,failedAssets};
    console.log(JSON.stringify(summary));
    requireState(metrics.nodes>0&&metrics.diff===0&&metrics.landingVisible&&!pageErrors&&!failedAssets);
    if(absent){
      step='checking absence of control CSS and custom elements';
      requireState(tags.length===1&&counts[tags[0]]===0&&await page.evaluate(tag=>!customElements.get(tag),tags[0]));
      console.log('PASS Designer baseline, no registered element or CSS for the absent tag');
      return;
    }
    step='checking that every requested stylesheet was available on the landing page';
    requireState(Object.values(counts).every(n=>n>0));
    step='validating selectors from the browser CSSOM';
    const child=spawnSync('python.exe',['-I','-B','-S','-X','utf8',path.join(__dirname,'control_css.py'),'--designer-stdin'],
      {input:JSON.stringify(styles),timeout:15000,encoding:'utf8',cwd:__dirname,windowsHide:true});
    requireState(!child.error&&child.status===0&&child.stdout.trim()==='OK');
    console.log('PASS Designer landing page and control stylesheet isolation');
  }finally{
    if(page)await page.close().catch(()=>{});
    if(browser)await browser.close();
  }
})().catch(()=>{console.error('Designer verification stopped while '+step+'. No success inferred.');process.exitCode=1});
