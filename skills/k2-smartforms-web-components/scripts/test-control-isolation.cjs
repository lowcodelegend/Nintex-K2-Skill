// Local rehearsal for trusted control sources only. Never run arbitrary downloaded code.
// Usage: node test-control-isolation.cjs path/to/control [path/to/second-control ...]
// No arguments runs a positive and negative calibration plus both shipped templates.
'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const {chromium} = require('playwright-core');
const widths = [360, 768, 1280];
const selfTest = process.argv.length === 2;

function load(directory, replacements=[]) {
  const root = fs.realpathSync(directory);
  function read(name) {
    const file = fs.realpathSync(path.resolve(root, name));
    assert(file.startsWith(root+path.sep), 'Resource outside the control directory');
    return fs.readFileSync(file, 'utf8').replace(/^\uFEFF/,'');
  }
  const expand = text => replacements.reduce((s, [a,b]) => s.replaceAll(a,b), text);
  const manifest = JSON.parse(read('manifest.json'));
  const tag = expand(manifest.tagName);
  assert.match(tag,/^[a-z][a-z0-9]*(?:-[a-z0-9]+)+$/);
  const resource = name => ({name:expand(name),text:expand(read(name))});
  return {tag,supports:manifest.supports, source:mode=>({
    styles:manifest[mode+'StyleFileNames'].map(resource),
    scripts:manifest[mode+'ScriptFileNames'].map(resource)
  })};
}

const controls = selfTest ? [
  load(path.join(__dirname,'../assets/starter-control'), [['{{TAG_NAME}}','sample-button'], ['{{DISPLAY_NAME}}','Sample Button']]),
  load(path.join(__dirname,'../assets/case-gantt')),
  load(path.join(__dirname,'../assets/case-gantt'), [['service-case-gantt','sample-other-gantt']])
] : process.argv.slice(2).map(dir=>load(dir));

const shell = '<!doctype html><html lang="en"><head><style>body{margin:0}#pgWizard{container-type:inline-size}#instances{position:fixed;left:0;top:0;width:100%;height:80vh;overflow:auto}*{box-sizing:border-box}</style></head><body>'+
  '<main id="pgWizard"><div class="form-control" customtag="unrelated-control"><div class="controlwrapper" customtag="unrelated-control">'+
  '<unrelated-control><div class="board"><header><strong>Designer</strong></header><p>Browse</p><div class="task"><span class="count">Count</span>'+
  '<button>Browse</button><small>Help</small></div><section class="axis"></section><div class="track"><span class="bar">x</span></div></div></unrelated-control>'+
  '</div></div></main><section id="instances"></section></body></html>';

async function snapshot(page) {
  return page.evaluate(()=>{
    const elements=[document.documentElement,document.body,document.getElementById('pgWizard'),...document.querySelectorAll('#pgWizard *')];
    return elements.map(e=>{
      const css=getComputedStyle(e);
      const rect=e.getBoundingClientRect();
      const props=['display','position','visibility','opacity','font','lineHeight','color','background','border','borderRadius','padding','margin','boxSizing','overflow','transform','width','height','outline','pointerEvents','zIndex'];
      return [e.localName,...props.map(key=>css[key]),rect.x,rect.y,rect.width,rect.height];
    });
  });
}
async function compare(page, expected, phase) {
  const actual=await snapshot(page);
  assert.equal(actual.length,expected.length,phase+': outside DOM changed');
  actual.forEach((values,i)=>{
    if(JSON.stringify(values)!==JSON.stringify(expected[i]))
      throw Error(phase+': outside style or bounds changed on '+expected[i][0]+' #'+i);
  });
}

async function run(browser, mode, group, calibrate=false) {
  const context=await browser.newContext({viewport:{width:1029,height:825},serviceWorkers:'block'});
  const failures=[];
  try {
    await context.route('**/*', route=>{failures.push('unexpected network request');return route.abort()});
    const page=await context.newPage();
    page.setDefaultTimeout(4500);
    page.on('pageerror',e=>failures.push(e.message.substring(0,180)));
    page.on('dialog',dialog=>{failures.push('unexpected dialog');return dialog.dismiss()});
    await page.setContent(shell);
    const baselines=new Map();
    for(const width of widths){
      await page.setViewportSize({width,height:825});
      baselines.set(width,await snapshot(page));
    }
    if(calibrate){
      // The exact failure class that a shadow-only mock cannot detect.
      await page.addStyleTag({content:':host{display:block}div{border:1px solid #ccdbe5;padding:16px}p{padding:4px}'});
      await assert.rejects(compare(page,baselines.get(1280),'calibration'), /outside style/);
      console.log('PASS calibration detected global CSS with zero controls');
      return;
    }
    const payload=group.map(c=>({tag:c.tag,...c.source(mode)}));
    await page.evaluate(items=>{
      const stylesByTag=new Map(items.map(({tag,styles})=>[tag, new Map(styles.map(s=>[s.name,s.text]))]));
      const cache=new Map(); // K2 on this target indexes shadow styles by filename.
      window.SourceCode={Forms:{ControlStyles:{
        loadStyleResources(host, shadow){
          for(const name of new Set([...host.RuntimeStyleFileNames,...host.DesigntimeStyleFileNames])){
            const content=stylesByTag.get(host.localName).get(name);
            if(!content) throw Error('Undeclared style '+name);
            if(cache.has(name)&&cache.get(name)!==host.localName) throw Error('K2 shadow cache name collision '+name);
            cache.set(name,host.localName);
            const style=document.createElement('style');
            style.dataset.id=name;style.textContent=content;shadow.append(style);
          }
          return Promise.resolve();
        }
      }}};
      window.K2={RaisePropertyChanged(host,name){(host.propertyEvents??=[]).push(name)}};
      window.K2BaseControl=class extends HTMLElement{
        constructor(){
          super();
          this._hasRendered=false;
          this.RuntimeStyleFileNames=[];this.DesigntimeStyleFileNames=[];
        }
        ensureShadow(){this._shadow??=this.attachShadow({mode:'open'})}
        connectedCallback(){if(!this._hasRendered)this.render()}
        disconnectedCallback(){}
        attributeChangedCallback(){}
      };
    },payload);

    // Load each file into the actual document FIRST, before any control exists.
    for(const {tag,styles,scripts} of payload){
      for(const style of styles){
        await page.addStyleTag({content:style.text});
        await compare(page, baselines.get(1280), mode+' '+style.name+' with no control');
      }
      for(const s of scripts) await page.addScriptTag({content:s.text});
      assert(await page.evaluate(name=>!!customElements.get(name),tag), 'Missing definition '+tag);
      // A second load must leave the existing registration intact.
      for(const s of scripts) await page.addScriptTag({content:s.text});
    }
    for(const width of widths){
      await page.setViewportSize({width,height:825});
      await compare(page, baselines.get(width), mode+' empty page at '+width);
    }
    for(const {tag,supports} of group){
      await page.evaluate(tag=>{
        const container=document.getElementById('instances');
        for(let index=0;index<2;index++){
          const wrap=document.createElement('div');
          wrap.className='controlwrapper';wrap.setAttribute('customtag',tag);
          const e=document.createElement(tag);e.ControlType=tag;
          wrap.append(e);container.append(wrap);
        }
      },tag);
      const hosts=page.locator('#instances '+tag);
      if(mode==='runtime' && /^[a-z]{3,4}-profile-assets$/.test(tag)){
        assert(await hosts.evaluateAll(els=>els.length===2 && els.every(e=>e.hidden && !e.childElementCount && !e.shadowRoot && !e.getClientRects().length)),
          'A placed profile carrier must remain empty and hidden.');
      }else await page.waitForFunction(t=>[...document.querySelectorAll('#instances '+t)].every(e=>
        (e.shadowRoot||e).querySelector(':scope > :not(style)') || [...(e.shadowRoot||e).children].some(c=>c.localName!=='style')),tag);
      const [first,second]=[hosts.first(),hosts.last()];
      if(selfTest) {
        const expectations=await first.evaluate(e=>({
          light:!e.shadowRoot,
          preview:e.querySelectorAll('.k2-design-preview').length,
          loaded:e.shadowRoot?.querySelectorAll('style[data-id]').length,
          layout:getComputedStyle((e.shadowRoot||e).querySelector('.board,button,.k2-design-preview')).display
        }));
        if(mode==='designtime') assert.deepEqual(expectations,{light:true,preview:1,loaded:undefined,layout:'block'});
        else {
          assert.equal(expectations.light,false);assert.equal(expectations.loaded,1);
          if(tag.endsWith('gantt'))assert.equal(expectations.layout,'flex');
        }
      }
      if(supports.includes('Value')){
        const old=await second.evaluate(e=>e.Value);
        const changes=await first.evaluate(e=>{
          e.propertyEvents=[]; e.Value='42';e.Value='42';
          return e.propertyEvents.filter(name=>name==='Value').length;
        });
        assert.equal(await second.evaluate(e=>e.Value),old,'Value leaked to a second instance');
        if(selfTest)assert.equal(changes,1,'duplicate or missing property notification');
      }
      if(selfTest) {
        const checks=await first.evaluate(async e=>{
          e.Width='237'; e.Height='90';
          const numeric=e.style.width==='237px'&&e.style.height==='90px';
          e.Width='100%';e.Height=undefined;
          e.IsVisible=false;const hidden=getComputedStyle(e).display==='none';e.IsVisible=true;
          e.IsEnabled='false';e.IsReadOnly=true;e.TabIndex='-1';
          e.Value='<img src=x onerror=throw>';await Promise.resolve();
          const safe=!(e.shadowRoot||e).querySelector('img');
          if(e.localName==='sample-button'&&e.shadowRoot){
            const button=e.shadowRoot.querySelector('button');
            if(!button.disabled||button.tabIndex!==-1||button.textContent!==e.Value) throw Error('starter state');
          }
          e.IsEnabled=true;e.IsReadOnly=false;
          const p=e.parentNode;e.remove();p.append(e);await Promise.resolve();
          return [numeric,hidden,safe,e.isConnected];
        });
        assert.deepEqual(checks,[true,true,true,true]);
      }
    }
    for(const width of widths){
      await page.setViewportSize({width,height:825});
      await page.waitForTimeout(40);
      await compare(page, baselines.get(width), mode+' after connection at '+width);
    }
    if(selfTest && mode==='runtime'){
      const button=page.locator('sample-button').first();
      await button.evaluate(e=>{window.clicks=0;e.addEventListener('Clicked',()=>window.clicks++)});
      await button.locator('button').press('Enter');
      await button.locator('button').press('Space');
      assert.equal(await page.evaluate(()=>window.clicks),2);
      const fallback=await page.evaluate(async()=>{
        const original=window.setTimeout;
        const styles=SourceCode.Forms.ControlStyles;
        const load=styles.loadStyleResources;
        const result=[];
        try{
          window.setTimeout=(fn,n,...args)=>original(fn,n===5000?10:n,...args);
          for(const failure of ['throw','reject','stall','reconnect']){
            styles.loadStyleResources=()=>{
              if(failure==='throw')throw new Error('style unavailable');
              return failure==='reject'?Promise.reject(new Error('style unavailable')):new Promise(()=>{});
            };
            const e=document.createElement('sample-button');
            const container=document.getElementById('instances');
            container.append(e);
            if(failure==='reconnect'){
              e.remove();
              styles.loadStyleResources=load;
              container.append(e);
            }
            await new Promise(resolve=>original(resolve,60));
            result.push([e._hasRendered,e.shadowRoot.querySelectorAll('button').length,
              e.shadowRoot.querySelectorAll('[role="status"]').length]);
            e.remove();
          }
        } finally{window.setTimeout=original;styles.loadStyleResources=load;}
        return result;
      });
      assert.deepEqual(fallback,[[true,1,1],[true,1,1],[true,1,1],[true,1,0]]);
    }
    await page.evaluate(()=>document.getElementById('instances').replaceChildren());
    await page.waitForTimeout(70);
    await compare(page,baselines.get(1280),mode+' after removal');
    assert.deepEqual(failures,[]);
    console.log('PASS '+mode+' host isolation at '+widths.join('/')+' px for '+group.map(c=>c.tag).join(', '));
  }finally{await context.close()}
}

(async()=>{
  const browser=await chromium.launch({channel:process.env.K2_BROWSER_CHANNEL||'msedge',headless:true});
  try{
    if(selfTest)await run(browser,'designtime',[],true);
    for(const mode of ['designtime','runtime']){
      await run(browser,mode,controls);
      if(controls.length>1)await run(browser,mode,[...controls].reverse());
    }
  }finally{await browser.close()}
})().catch(error=>{console.error(error);process.exitCode=1});
