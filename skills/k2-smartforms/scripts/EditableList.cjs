'use strict';
// Drive a native editable list. Rows stay in the browser until the Form saves them.
const wait=ms=>new Promise(r=>setTimeout(r,ms));
function editableList(t,view,Failure=Error){
  const check=(test,reason)=>{if(!test)throw new Failure(reason)};
  const until=async(fn,why,ms)=>{const end=Date.now()+ms;while(Date.now()<end){if(await fn())return;await wait(150)}throw new Failure(why)};
  const grid=t.locator('.grid[name='+JSON.stringify(view)+']:visible').first();
  const editor=grid.locator('tr.edit-template-row:visible');
  const plain=text=>text.replace(/\s+/g,' ').trim();
  const column=async caption=>{
    // Themes can show headings in capitals. Compare the authored text.
    const heads=(await grid.locator('td[role=columnheader]:visible').allTextContents()).map(plain);
    const at=heads.findIndex(h=>h===caption);
    check(at>=0&&heads.lastIndexOf(caption)===at,'Expected one list column named '+caption);
    return at;
  };
  const cell=async caption=>editor.locator('xpath=./td').nth(await column(caption));
  const press=async label=>{
    await grid.locator('a.toolbar-button:visible').filter({hasText:label}).getByText(label,{exact:true}).first().click();await wait(350);
  };
  const open=async label=>{await press(label);await editor.waitFor();check(await editor.count()===1,'Expected one open row editor.')};
  const set=async(caption,value)=>{
    const area=await cell(caption),choice=area.locator('a.dropdown:visible');
    if(await choice.count()){
      await choice.first().scrollIntoViewIfNeeded();await wait(300);
      await choice.first().click();
      await t.getByText(value,{exact:true}).filter({visible:true}).last().click();
    }else{
      const input=area.locator('input:visible,textarea:visible').first();
      await input.fill(String(value));await input.press('Tab');
    }
    await wait(250);
  };
  const attach=async(caption,file)=>{
    const area=(await cell(caption)).locator('[id$="_FilePanel"]').first();
    const id=(await area.getAttribute('id')).replace(/_FilePanel$/,'');
    await t.locator('[id='+JSON.stringify(id+'_file-inputId')+']').setInputFiles(file);
    await until(async()=>(await area.innerText()).includes(file.name)&&
      await area.evaluate(e=>e.classList.contains('uploaded')),'The row did not accept the file.',12000);
    await wait(200);
  };
  // Enter accepts the row. A row that fails validation keeps its editor open.
  const accept=async()=>{
    await editor.locator('input[type=text]:visible').last().press('Enter');await wait(400);
    return await editor.count()===0;
  };
  // Unsaved rows have no aria-rowindex. The header table is also inside the grid body.
  const body=()=>grid.locator('.grid-body tr:not(.edit-template-row):visible').filter({hasNot:t.locator('td[role=columnheader]')});
  const row=text=>body().filter({has:t.getByText(String(text),{exact:true})});
  const select=async text=>{
    check(await row(text).count()===1,'Expected one list row for '+text);
    await row(text).getByText(String(text),{exact:true}).first().click();await wait(700);
  };
  // K2 ignores Edit until it has finished selecting the row. Opening the editor saves nothing, so try twice.
  const edit=async text=>{
    for(let i=0;i<2;i++){
      await select(text);await press('Edit');
      if(await editor.waitFor({timeout:2500}).then(()=>true,()=>false))return;
    }
    throw new Failure('The row editor did not open.');
  };
  const value=async(text,caption)=>plain(await row(text).locator('xpath=./td').nth(await column(caption)).innerText());
  return {grid,editor,add:()=>open('Add'),edit,
    remove:async text=>{await select(text);await press('Delete')},set,attach,accept,row,rows:body,value};
}
module.exports={editableList};
