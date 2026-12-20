#!/usr/bin/env python3
"""Generate Melobi art through OpenRouter, with a hard spend cap.

Usage: generate.py jobs.json      run a batch of jobs
       generate.py --usage        show ledger total and the key's own usage

A job: {"name", "prompt", "refs": [paths], "aspect", "final": bool, "quality"}
The key is read from ../openrouterkey at run time; it is never printed or stored.
"""
import base64, concurrent.futures, csv, datetime, json, pathlib, re, sys, threading, urllib.error, urllib.request

HERE = pathlib.Path(__file__).resolve().parent
LEDGER = HERE / "ledger.csv"
CAP = 5.00
DRAFT, FINAL = "meta/muse-image-2", "openai/gpt-image-2.5-sunburst"
# Deliberately above the expected price; used for reservations and for failures of unknown cost.
ESTIMATE = {(DRAFT, None): 0.012, (FINAL, "low"): 0.04, (FINAL, "medium"): 0.10, (FINAL, "high"): 0.30}
FIELDS = ["time", "name", "model", "quality", "cost_usd", "status", "refs", "prompt"]
lock = threading.Lock()
reserved = 0.0


def key():
    return re.search(r"sk-or-[A-Za-z0-9_-]+", (HERE.parent / "openrouterkey").read_text()).group(0)


def call(path, body=None):
    req = urllib.request.Request(
        "https://openrouter.ai/api/v1" + path,
        data=json.dumps(body).encode() if body else None,
        headers={"Authorization": "Bearer " + key(), "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=300) as r:
        return json.load(r)


def spent():
    if not LEDGER.exists():
        return 0.0
    with LEDGER.open() as f:
        return sum(float(r["cost_usd"]) for r in csv.DictReader(f))


def log(**row):
    new = not LEDGER.exists()
    with LEDGER.open("a", newline="") as f:
        w = csv.DictWriter(f, FIELDS)
        if new:
            w.writeheader()
        w.writerow({"time": datetime.datetime.now().isoformat(timespec="seconds"), **row})


def data_url(p):
    p = pathlib.Path(p)
    mime = {".png": "image/png", ".webp": "image/webp"}.get(p.suffix, "image/jpeg")
    return f"data:{mime};base64," + base64.b64encode(p.read_bytes()).decode()


def run(job):
    global reserved
    model = FINAL if job.get("final") else DRAFT
    quality = job.get("quality", "medium") if job.get("final") else None
    est = ESTIMATE[(model, quality)]
    with lock:
        if spent() + reserved + est > CAP:
            return f"REFUSED {job['name']}: would risk passing ${CAP:.2f} (spent {spent():.4f})"
        reserved += est
    meta = dict(name=job["name"], model=model, quality=quality or "",
                refs=";".join(pathlib.Path(r).name for r in job.get("refs", [])), prompt=job["prompt"])
    body = {"model": model, "prompt": job["prompt"], "n": 1, "aspect_ratio": job.get("aspect", "1:1"), "output_format": "png"}
    if quality:
        body.update(quality=quality, background="transparent")
    if job.get("refs"):
        body["input_references"] = [{"type": "image_url", "image_url": {"url": data_url(r)}} for r in job["refs"]]
    cost, status, msg = est, "unknown cost, estimate logged", ""
    try:
        d = call("/images", body)
        cost = float(d["usage"]["cost"])
        (HERE / "_incoming").mkdir(exist_ok=True)
        (HERE / "_incoming" / f"{job['name']}.png").write_bytes(base64.b64decode(d["data"][0]["b64_json"]))
        status = msg = "ok"
    except urllib.error.HTTPError as e:
        cost, status, msg = 0.0, f"http {e.code}", e.read().decode(errors="replace")[:300]
    except Exception as e:
        msg = repr(e)[:300]
    with lock:
        reserved -= est
        log(cost_usd=f"{cost:.6f}", status=status, **meta)
    return f"{job['name']}: {msg} ${cost:.4f}"


if __name__ == "__main__":
    if sys.argv[1] == "--usage":
        d = call("/key")["data"]
        print(f"ledger ${spent():.4f} | key usage ${d['usage']:.4f} | remaining {d['limit_remaining']}")
    else:
        jobs = json.loads(pathlib.Path(sys.argv[1]).read_text())
        with concurrent.futures.ThreadPoolExecutor(4) as ex:
            for line in ex.map(run, jobs):
                print(line, flush=True)
        print(f"ledger total ${spent():.4f}")
