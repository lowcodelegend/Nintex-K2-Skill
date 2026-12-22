"""Offline accounting adapter. Only mappings and policy authored in accounting.json are applied."""
import calendar
import csv
from datetime import date
from decimal import Decimal, ROUND_HALF_UP
import io
import os
from pathlib import Path
import re

from work import contents, digest, fingerprint, plain

FIELDS={"claim","process","version","costCentre","amount","currency","net","vat","due","description","category","line"}
PENNY=Decimal("0.01")


def money(val):
    return Decimal(str(val)).quantize(PENNY,ROUND_HALF_UP)


def validate_layout(cfg):
    required={"currency","width","approvedState","paymentDays","vatPercent","taxMode","rounding",
              "credit","debit"}
    if "schemaVersion" in cfg and (type(cfg["schemaVersion"])!=int or cfg["schemaVersion"]!=1):
        raise ValueError("Omit accounting.json schemaVersion or use the integer 1.")
    keys=set(cfg)-{"schemaVersion","idempotency"}
    if keys!=required:
        raise ValueError("accounting.json needs exactly the delivery settings. Check "+", ".join(sorted(keys^required)))
    if (type(cfg["width"])!=int or not 10<=cfg["width"]<=128 or not re.fullmatch("[A-Z]{3}",str(cfg["currency"]))
            or not isinstance(cfg["approvedState"],str) or not cfg["approvedState"].strip()
            or not isinstance(cfg["vatPercent"],str) or not re.fullmatch(r"\d{1,2}(?:\.\d{1,2})?",cfg["vatPercent"])
            or cfg["taxMode"] not in ("inclusive","exclusive") or cfg["rounding"] not in ("perLine","total")):
        raise ValueError("accounting.json requires integer width 10–128, a three-letter uppercase currency, nonempty approvedState, vatPercent as a decimal string, inclusive or exclusive taxMode and perLine or total rounding.")
    days=cfg["paymentDays"]
    if (not isinstance(days,list) or len(days)!=2 or not all(type(d)==int for d in days) or not 1<=days[0]<days[1]<=31):
        raise ValueError("accounting.json paymentDays needs two ascending integer days from 1 to 31.")
    for part in ("credit","debit"):
        if not isinstance(cfg[part],dict) or not cfg[part]:
            raise ValueError("accounting.json needs a column map for "+part)
        for field,value in cfg[part].items():
            if (not re.fullmatch(r"[1-9][0-9]{0,2}",field) or int(field)>cfg["width"] or not isinstance(value,str)
                    or value not in FIELDS and not re.fullmatch(r"#[A-Za-z0-9 ._-]{1,40}",value)):
                raise ValueError("accounting.json "+part+" column "+str(field)+" needs a valid position and field name or #literal.")


def validate_key(cfg):
    key=cfg.get("idempotency")
    if (not isinstance(key,list) or not key or any(k not in ("claim","version","process") for k in key)
            or len(set(key))!=len(key)):
        raise ValueError("accounting.json idempotency needs a nonempty array of distinct field names chosen from claim, process and version.")
    return key


def validate_config(cfg):
    validate_layout(cfg)
    validate_key(cfg)


def next_payment(day,days):
    for increment in (0,1):
        year=day.year+(day.month-1+increment)//12
        month=(day.month-1+increment)%12+1
        for n in days:
            d=date(year,month,min(calendar.monthrange(year,month)[1],n))
            if d>day:
                return d
    raise ValueError("No payment day found.")


def compose_entries(cfg,review,lines,completed,cost_centre):
    """Build CSV bytes for the content checks. No publication key or file access."""
    validate_layout(cfg)
    if review["state"]!=cfg["approvedState"]:
        return None
    selected=[r for r in lines if str(r["claim"])==str(review["claim"]) and str(r["version"])==str(review["version"])]
    if not selected or len({r["line"] for r in selected})!=len(selected):
        raise ValueError("Missing or repeated accounting lines.")
    selected.sort(key=lambda r:str(r["line"]))
    amounts=[money(r["amount"]) for r in selected]
    total=sum(amounts)
    if any(not a.is_finite() or a<=0 for a in amounts) or total!=money(review["total"]):
        raise ValueError("The submitted version and its decision total disagree.")
    factor=Decimal(cfg["vatPercent"])/100
    def tax(a):
        return money(a*factor/(1+factor) if cfg["taxMode"]=="inclusive" else a*factor)
    taxes=[tax(a) for a in amounts]
    if cfg["rounding"]=="total":
        taxes[-1]+=tax(total)-sum(taxes)
    owner={k:str(review[k]) for k in ("claim","process","version")}
    due=next_payment(completed,cfg["paymentDays"])
    owner.update(currency=cfg["currency"],due=due.isoformat(),costCentre=cost_centre)
    result=io.StringIO(newline="")
    writer=csv.writer(result,lineterminator="\r\n")
    def row(mapping,amount,vat,detail):
        values=dict(owner,amount=f"{amount:.2f}",net=f"{amount-vat:.2f}",vat=f"{vat:.2f}")
        for key in ("category","line","description"):
            values[key]=str(detail.get(key,""))
        cells=[""]*cfg["width"]
        for position,name in mapping.items():
            text=name[1:] if name.startswith("#") else values[name]
            if text.lstrip().startswith(("=","+","-","@")) or any(ord(c)<32 for c in text):
                raise ValueError("Unsafe spreadsheet content.")
            cells[int(position)-1]=text
        writer.writerow(cells)
    row(cfg["credit"],total,sum(taxes),{})
    for r,a,t in zip(selected,amounts,taxes):
        row(cfg["debit"],a,t,r)
    return result.getvalue().encode("utf-8")


def render(cfg,review,lines,completed,cost_centre):
    key=validate_key(cfg)
    raw=compose_entries(cfg,review,lines,completed,cost_centre)
    if raw is None:
        return None
    return fingerprint([str(review[k]) for k in key]),raw


def publish(directory,document,interrupt=False):
    if document is None:
        return None
    key,raw=document
    if not re.fullmatch("[0-9a-f]{64}",key):
        raise ValueError("Invalid export key.")
    base=plain(directory)
    target=base/(key+".csv")
    if target.exists():
        if contents(target)!=raw:
            raise ValueError("Refusing to change an existing payment.")
        return {"key":key,"hash":digest(raw),"replayed":True}
    pending=base/(key+".pending")
    if pending.exists():
        if contents(pending)!=raw:
            raise ValueError("Inconsistent interrupted payment.")
    else:
        with pending.open("xb") as out:
            out.write(raw)
            out.flush()
            os.fsync(out.fileno())
    if interrupt:
        raise InterruptedError("Injected failure before publishing.")
    # A single operator owns the directory. Never overwrite a prior payment on any platform.
    os.link(pending,target)
    pending.unlink()
    return {"key":key,"hash":digest(raw),"replayed":False}
