// Use reviewed project assets only. Never deploy or change the browser's global routing.
const fs=require("node:fs"),path=require("node:path"),assert=require("node:assert/strict");
const {createHash}=require("node:crypto");
function prepare(input,style,directory){
  const base=new URL(style.hosting.baseUrl);
  assert(base.protocol==="https:"&&base.origin===new URL(input.verification.runtimeBaseUrl).origin);
  assert(!base.username&&!base.password&&!base.search&&!base.hash&&style.hosting.enabled===true);
  assert(input.application.styleProfile&&style.styleProfile.systemName===input.application.styleProfile);
  const dir=fs.realpathSync(directory);
  const targets=new Map();
  for(const file of style.styleProfile.files){
    assert(["js","css"].includes(file.type));
    for(const name of [file.source,file.target])
      assert(/^[a-z0-9][a-z0-9._-]*$/i.test(name)&&name.endsWith("."+file.type));
    const source=fs.realpathSync(path.join(dir,file.source));
    assert.equal(path.dirname(source),dir);
    assert(fs.statSync(source).size<=5*1024*1024);
    const target=base.pathname.replace(/\/+$/,"")+"/"+file.target;
    assert(!targets.has(target));
    const body=fs.readFileSync(source);
    targets.set(target,{body,type:file.type==="js"?"script":"stylesheet",hash:createHash("sha256").update(body).digest("hex")});
  }
  assert(targets.size>0);
  return async function attach(page,safe){
    const used=new Set();
    await page.route(url=>url.origin===base.origin&&targets.has(url.pathname),async route=>{
      const req=route.request(),key=new URL(req.url()).pathname,item=targets.get(key);
      if(!safe(page)||req.method()!=="GET"||req.resourceType()!==item.type||req.frame()!==page.mainFrame())
        return route.abort();
      await route.fulfill({body:item.body,contentType:item.type==="script"?"application/javascript":"text/css"});
      used.add(key);
    });
    return ()=>{
      assert.equal(used.size,targets.size,"Preview assets missing");
      return {assets:used.size,sha256:[...targets.values()].map(item=>item.hash)};
    };
  };
}
module.exports={prepare};
