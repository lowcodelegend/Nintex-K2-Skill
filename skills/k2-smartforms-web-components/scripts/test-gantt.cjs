const {chromium} = require('playwright-core');
const assert = require('node:assert/strict');
const path = require('node:path');
const fs = require('node:fs');
const dir = path.resolve(__dirname,'../assets/case-gantt');
(async()=>{
  const browser=await chromium.launch({channel:process.env.K2_BROWSER_CHANNEL || 'msedge',headless:true});
  try {
    for(const mode of ['designtime','runtime']){
      const page = await browser.newPage({viewport:{width:1040,height:650}});
      const errors=[];
      page.on('pageerror',e=>errors.push(e.message));
      await page.setContent('<!doctype html><html lang="en"><body><service-case-gantt></service-case-gantt></body></html>');
      await page.evaluate(css=>{
        window.SourceCode={Forms:{ControlStyles:{loadStyleResources(_host,shadow){
          const style=document.createElement('style');
          style.dataset.id='local';style.textContent=css;shadow.append(style);
        }}}};
        window.K2={RaisePropertyChanged(){}};
        window.K2BaseControl=class extends HTMLElement{
          ensureShadow(){this._shadow ||= this.attachShadow({mode:'open'});}
          connectedCallback(){} disconnectedCallback(){} attributeChangedCallback(){}
        };
      },fs.readFileSync(path.join(dir,'service-case-gantt-'+mode+'.css'),'utf8'));
      await page.addStyleTag({path:path.join(dir,'service-case-gantt-'+mode+'.css')});
      await page.addScriptTag({path:path.join(dir,'service-case-gantt-'+mode+'.js')});
      const host=page.locator('service-case-gantt');
      if(mode==='designtime'){
        assert.equal(await host.evaluate(el=>el.shadowRoot),null);
        assert.match(await host.textContent(),/Design preview/);
        assert.equal(await host.locator('.k2-design-preview p').count(),3);
        assert.equal(await host.locator('.k2-design-preview').evaluate(el=>getComputedStyle(el).borderTopWidth),'1px');
      }else{
        assert.match(await host.evaluate(el=>el.shadowRoot.textContent),/No scheduled/);
        await host.evaluate(el=>{
          window.selected=[];
          el.addEventListener('Changed',()=>window.selected.push(el.Value));
          Date.parse = value => new Date(value); // K2 Runtime
          const first={ActivityId:11,CaseId:7,TaskName:'Inspect <img src=x>',Progress:25,StartDate:'2026-01-01',EndDate:'2026-01-02'};
          const last={...first,ActivityId:12,TaskName:'Complete',StartDate:'2026-01-04',EndDate:'2026-01-04',Progress:100};
          el.listItemsChangedCallback({NewItems:[last,first,first,{...first,ActivityId:13,StartDate:'2026-02-30'}]});
        });
        const buttons=host.locator('button');
        assert.equal(await buttons.count(),2);
        await host.evaluate(el=>{el.dir='rtl'});
        assert.equal(await host.locator('.bar').last().evaluate(el=>getComputedStyle(el).direction),'rtl');
        await host.evaluate(el=>{el.dir='ltr'});
        assert.equal(await host.locator('img').count(),0);
        assert.equal(await host.locator('.bar').first().evaluate(el=>el.style.width),'50%');
        assert.equal(await host.locator('.bar').last().evaluate(el=>el.style.insetInlineStart),'75%');
        await buttons.first().press('Enter');
        await buttons.first().press('Space');
        assert.deepEqual(await page.evaluate(()=>window.selected),['11']);
        assert.equal(await buttons.first().getAttribute('aria-pressed'),'true');
        for(const width of [320,768,1280]){
          await page.setViewportSize({width,height:650});
          assert(await host.locator('.board').evaluate(el=>el.scrollWidth<=el.clientWidth));
        }
        await host.evaluate(el=>{
          const past={ActivityId:41,StartDate:'2000-01-01',EndDate:'2000-01-02',TaskName:'Closed',Progress:0};
          el.listItemsChangedCallback({NewItems:['Completed','Skipped','Cancelled','Active'].map((StageStatus,i)=>
            ({...past,StageStatus,ActivityId:41+i}))});
        });
        assert.equal(await host.locator('.late').count(),1);
        assert.equal(await host.locator('.count').innerText(),'4 activities · 1 overdue');
        await host.evaluate(el=>{el.Data=[{ActivityId:45,StartDate:'2000-01-01',EndDate:'2000-01-02',
          CalendarDate:{Value:'2000-01-02'},TaskName:'Current in business calendar',Progress:50}]});
        assert.equal(await host.locator('.late').count(),0);
        assert.equal(await host.locator('.today').evaluate(el=>el.style.insetInlineStart),'75%');
        if(process.argv[2]){
          const rows=JSON.parse(fs.readFileSync(process.argv[2],'utf8').replace(/^\uFEFF/,''));
          assert(rows.length>0 && rows.length<=200);
          await host.evaluate((el,items)=>el.listItemsChangedCallback({NewItems:items}),rows);
          assert.equal(await buttons.count(),rows.length);
          for(const row of rows) assert((await host.evaluate(el=>el.shadowRoot.textContent)).includes(row.TaskName));
          console.log('PASS SmartObject row fixture ('+rows.length+')');
        }
        await host.evaluate(el=>{el.IsReadOnly=true});
        assert(await buttons.first().isDisabled());
        await host.evaluate(el=>{el.IsReadOnly=false;el.IsEnabled=false});
        assert(await buttons.last().isDisabled());
        await host.evaluate(el=>{el.Data='{';});
        assert.match(await host.evaluate(el=>el.shadowRoot.textContent),/Invalid activity data/);
        await host.evaluate(el=>{el.Data=[];el.IsVisible=false;});
        assert(!await host.isVisible());
        await host.evaluate(el=>{
          window.loads=0;
          el.addEventListener("LoadRequested",()=>window.loads++);
          el.IsEnabled=true; el.LoadOnVisible=true;
        });
        await page.waitForTimeout(100);
        assert.equal(await page.evaluate(()=>window.loads),0);
        await host.evaluate(el=>{el.IsVisible=true;});
        await page.waitForFunction(()=>window.loads===1,null,{timeout:2500});
        await host.evaluate(el=>{el.listItemsChangedCallback({NewItems:[]});el.IsVisible=false;});
        await page.waitForTimeout(100);
        await host.evaluate(el=>{el.IsVisible=true;});
        await page.waitForTimeout(100);
        assert.equal(await page.evaluate(()=>window.loads),1);
        await host.getByRole("button",{name:"Refresh schedule"}).click({timeout:2000});
        await host.evaluate(el=>{
          el.refreshSchedule(); el.refreshSchedule();
          if(window.loads!==2) throw Error("parallel requests");
          el.listItemsChangedCallback({NewItems:[{TaskName:"stale"}]});
          if(window.loads!==3 || el.Data.length) throw Error("stale data");
          el.listItemsChangedCallback({NewItems:[]});
        });
      }
      assert.deepEqual(errors,[]);
      console.log('PASS '+mode);
      await page.close();
    }
  }finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
