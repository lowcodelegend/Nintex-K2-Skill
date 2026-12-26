# Browser checks for an authored application

The shipped journeys fit their own recipes. For any other application, write a short script on `scripts/ProjectBrowser.cjs`. It drives the dedicated Edge windows after [sign-in](saved-sign-in.md) and checks the account before each page.

```js
const {connect,check}=require('SKILL_ROOT/scripts/ProjectBrowser.cjs');
(async()=>{
 const k2=await connect({runtime:'https://k2.example/Runtime',code:'LAB',people:{owner:'LABEL:user',peer:'LABEL:other'}});
 try{
  const user=await k2.as('owner'),p=await user.open('LAB.Home');
  await p.tab('Requests');
  const lines=p.list('LAB.Lines');
  await lines.add();await lines.set('Item','Desk');await lines.set('Amount','640.00');
  check(await lines.accept(),'The line was refused.');
  await p.fill('txtTitle','Desk 1042');
  check(await p.click('btnSubmitNew')==='','Submit showed a message.');
  await p.tab('Tasks');
  const task=await user.task(p,{process:'LAB.Approval',text:'Desk 1042'});
  check(task&&(await task.read()).includes('640.00'),'The approver cannot see the total.');
  await task.click('btnApprove');
 }finally{await k2.close()}
})().catch(e=>{console.error(e.message);process.exitCode=1});
```

Set `NODE_PATH` to the folder that holds playwright-core.

| Call | Use |
|---|---|
| `open(form, params, size)` | A new tab. `size` such as `{width:390,height:844}` tests a phone. |
| `fill`, `value`, `click`, `enabled` | Control names from the manifest. `click` returns the message K2 showed, or an empty string. |
| `list(view)` | An editable list: `add`, `edit`, `set`, `attach`, `accept`, `remove`, `row`, `value`. Uses column headings. |
| `select(view, text)` | Opens a row from a read-only list. |
| `task(page, {process, text, form})` | Waits for one matching task and opens it with a real click. Returns null when none arrives. |
| `read`, `shot` | Page text or a screenshot. Both fail when a loading cover hides the page. |

Setting a value through the DOM leaves K2's own copy empty. Use `fill`. After a failed write, check the stored record before trying again. Compare stored rows and workflow history as well as the page.
