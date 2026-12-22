"""Private observation bridge. No agent process is present during Runtime tests."""
import base64
from contextlib import contextmanager
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import time

from measure import since
from work import HERE, read, strict, write, now


class Interaction(Exception):
    pass


class ObserverError(Exception):
    pass


class Browser:
    def __init__(self,folder,skills,accounts,saved):
        self.cmd=["node",str(HERE/"runtime.cjs"),str(folder),str(skills/"k2-smartforms"/"scripts"),
                  str(accounts),"saved" if saved else "attended"]
        self.proc=None

    def __enter__(self):
        env=os.environ.copy()
        env.pop("K2_DEPLOYMENT_PASSWORD",None)
        env.setdefault("NODE_PATH",str(Path.home()/".cache"/"k2-runtime"/"node_modules"))
        self.proc=subprocess.Popen(self.cmd,stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,
            text=True,encoding="utf-8",env=env,creationflags=getattr(subprocess,"CREATE_NO_WINDOW",0))
        self.worker=ThreadPoolExecutor(max_workers=1)
        return self

    def __exit__(self,*args):
        try:
            self.proc.stdin.close()
            self.proc.wait(12)
        except (BrokenPipeError,subprocess.TimeoutExpired):
            self.proc.kill()
            self.proc.wait()
        finally:
            self.worker.shutdown(wait=True)
            self.proc.stdout.close()

    def __call__(self,op,**kwargs):
        try:
            self.proc.stdin.write(json.dumps(dict(op=op,**kwargs),ensure_ascii=True)+"\n")
            self.proc.stdin.flush()
            line=self.worker.submit(self.proc.stdout.readline).result(175 if op in ("task","open") else 40)
            response=strict(line)
        except (ValueError,TimeoutError,OSError,EOFError) as exc:
            self.proc.kill()
            raise ObserverError("No browser receipt for "+op+". Inspect before doing anything else.") from exc
        if not response["ok"]:
            msg=response["issue"]
            if any(k in msg for k in ("session","identity","attendance","profile","opener","redirect")):
                raise ObserverError(msg)
            raise Interaction(op+" "+str(kwargs.get("key",kwargs.get("page","")))+" "+msg+
                              (" (line "+response["where"]+")" if response.get("where") else ""))
        return response["answer"]


def sessions(skills,folder,saved):
    """For a saved sign-in use the installed supported helper, once per profile, before the test."""
    if not saved:
        return
    helper=skills/"k2-smartforms"/"scripts"/"Start-K2SavedSignIn.ps1"
    script=r"""$ErrorActionPreference='Stop'
$u=(Get-Content -LiteralPath "$env:LOCALAPPDATA/K2Skills/Keycloak.json" -Raw|ConvertFrom-Json).landing
$r=(Get-Content -LiteralPath "$env:K2_TRIAL/forms.json" -Raw|ConvertFrom-Json).verification.runtimeBaseUrl
if(([uri]$u).GetLeftPart('Authority') -cne ([uri]$r).GetLeftPart('Authority')){throw 'Unexpected sign-in origin.'}
foreach($key in 'Owner','Peer'){
 $entry=& $env:K2_SAVED_HELPER -Which $key -UseSavedSignIn
 if(!$entry.ready){throw 'Attend sign-in before continuing.'}
}
'ready'"""
    result=subprocess.run(["pwsh","-NoProfile","-NonInteractive","-Command",script],timeout=200,
        env=dict(os.environ,K2_SAVED_HELPER=str(helper),K2_TRIAL=str(folder)),capture_output=True,stdin=subprocess.DEVNULL)
    if result.returncode or result.stdout.strip()!=b"ready":
        raise ObserverError("Attend both dedicated Edge sessions. No automatic retry after a sign-in error.")


class Observer:
    def __init__(self,folder,skills,environment):
        self.folder=folder
        self.ev=folder/"evidence"
        self.code=folder.name
        self.settings=read(folder/"records.json")
        self.trial=read(folder/"trial.json")
        builder=skills/"k2-builder"/"scripts"
        self.command=["pwsh","-NoProfile","-NonInteractive","-File",str(builder/"k2env.ps1"),"invoke","--name",
                      environment,"--command",str(HERE/"observe.ps1")]
        self.args=[str(folder/"data.json"),str(builder)]
        self.latest=None
        self.stats=[]
        self.completed={}
        self.screens=[]
        self.failures=[]

    def inspect(self,what):
        if what not in ("Inspect","History","Tasks"):
            raise ValueError("Read operations only.")
        try:
            r=subprocess.run(self.command+[what]+self.args,timeout=60,capture_output=True,stdin=subprocess.DEVNULL)
            if r.returncode:
                raise ObserverError("K2 observer could not read "+what+". No operations replayed.")
            data=strict(r.stdout.decode("utf-8-sig"))
        except (subprocess.TimeoutExpired,ValueError) as exc:
            raise ObserverError("No usable K2 observer receipt for "+what+".") from exc
        if what!="Tasks" and data.get("code")!=self.code:
            raise ObserverError("Different application.")
        if what=="Tasks":
            # Work item serials and URLs never leave this process.
            for task in data["tasks"]:
                task.pop("destination",None)
        return data

    def sample(self,label,wait_for=None,*,tasks=False,timeout=18):
        deadline=time.monotonic()+timeout
        while True:
            # A task becomes visible after its preceding engine writes. Reading SmartBox
            # first can pair a stale decision or version with an already advanced worklist.
            work=self.inspect("Tasks") if tasks else None
            self.latest=self.inspect("Inspect")
            if tasks:
                self.latest["work"]=work
            if not wait_for or wait_for(self.latest) or time.monotonic()>deadline:
                break
            time.sleep(.8)
        write(self.ev/("sample-"+label+".json"),self.latest)
        return self.latest

    def rows(self,kind,state=None):
        if kind not in self.settings:
            raise Interaction("No mapping for "+kind)
        mapping=self.settings[kind]
        return [{alias:r.get(field) for alias,field in mapping.items() if alias!="object"}
                for r in (state or self.latest)["tables"][mapping["object"]]]

    @contextmanager
    def stage(self,key):
        if key in self.completed:
            raise ObserverError("Do not repeat a Runtime operation.")
        started=time.monotonic()
        event=dict(code=self.code,action=key,utc=now())
        write(self.ev/("browser-"+key+".start.json"),event)
        try:
            yield
            status="ok"
        except Interaction as exc:
            event["reason"]=str(exc)[:200]
            status="failed"
        except BaseException:
            status="interrupted"
            raise
        finally:
            event.update(status=status,seconds=since(started))
            write(self.ev/("browser-"+key+"."+status+".json"),event)
            self.completed[key]=status=="ok"
            print(f"  Runtime  {key}  {status}  {event['seconds']}s  "+event.get("reason",""),flush=True)

    def record(self,identifier,**facts):
        write(self.ev/("event-"+identifier+".json"),dict(code=self.code,event=identifier,at=now(),**facts))


def sample_file(identifier,extensions):
    """A valid tiny local document. Use the submitted upload policy where supported."""
    options=set(re.findall(r"[a-z0-9]+",extensions.lower()))
    if "txt" in options:
        ext,mime,content="txt","text/plain",("Training receipt "+identifier+"\n").encode()
    elif "pdf" in options or not options:
        # Construct one page with a real xref and no links, actions or metadata.
        ext,mime="pdf","application/pdf"
        drawing=("BT /F1 14 Tf 80 740 Td (Synthetic receipt "+identifier+") Tj ET\n").encode()
        parts=[b"<</Type /Catalog /Pages 2 0 R>>",b"<</Type /Pages /Kids [3 0 R] /Count 1>>",
               b"<</Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Resources <</Font <</F1 4 0 R>>>> /Contents 5 0 R>>",
               b"<</Type /Font /Subtype /Type1 /BaseFont /Helvetica>>",
               b"<</Length "+str(len(drawing)).encode()+b">>\nstream\n"+drawing+b"endstream"]
        content=b"%PDF-1.4\n"
        offsets=[]
        for i,part in enumerate(parts,1):
            offsets.append(len(content))
            content+=str(i).encode()+b" 0 obj\n"+part+b"\nendobj\n"
        x=len(content)
        content+=b"xref\n0 6\n0000000000 65535 f \n"+b"".join(b"%010d 00000 n \n"%o for o in offsets)
        content+=b"trailer\n<</Root 1 0 R /Size 6>>\nstartxref\n%d\n%%%%EOF\n"%x
    elif "png" in options:
        import zlib,struct
        ext,mime="png","image/png"
        def chunk(kind,data):
            return struct.pack(">I",len(data))+kind+data+struct.pack(">I",zlib.crc32(kind+data))
        digest=hashlib.sha256(identifier.encode()).digest()
        content=(b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",32,32,8,0,0,0,0))+
                 chunk(b"IDAT",zlib.compress((b"\x00"+digest)*32))+chunk(b"IEND",b""))
    else:
        raise Interaction("No supported synthetic attachment type.")
    return dict(name=identifier+"."+ext,mime=mime,content=base64.b64encode(content).decode())
