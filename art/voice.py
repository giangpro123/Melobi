#!/usr/bin/env python3
"""Make Melobi voice lines through OpenRouter's speech endpoint.

Usage: voice.py jobs.json

A job: {"name", "text", "model", "voice", "instructions"}. Writes
art/_incoming/voice/<name>.wav and logs each call in ledger.csv. Cost is read
back from the key's usage before and after the batch (the speech endpoint
returns audio bytes, not a cost), and the batch refuses to start within
$0.25 of the cap in generate.py.
"""
import concurrent.futures, json, pathlib, sys, time, urllib.error, urllib.request

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from generate import CAP, HERE, key, log, spent  # noqa: E402

OUT = HERE / "_incoming" / "voice"


def usage():
    req = urllib.request.Request("https://openrouter.ai/api/v1/key",
                                 headers={"Authorization": "Bearer " + key()})
    with urllib.request.urlopen(req, timeout=60) as r:
        return float(json.load(r)["data"]["usage"])


def speak(job):
    body = {k: job[k] for k in ("model", "voice", "instructions") if job.get(k)}
    body.update(input=job["text"], response_format=job.get("format", "wav"))
    req = urllib.request.Request(
        "https://openrouter.ai/api/v1/audio/speech",
        data=json.dumps(body).encode(),
        headers={"Authorization": "Bearer " + key(), "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=300) as r:
        return r.read()


def main():
    jobs = json.loads(pathlib.Path(sys.argv[1]).read_text())
    if spent() > CAP - 0.25:
        sys.exit(f"refused: ledger ${spent():.4f} is too close to the ${CAP} cap")
    OUT.mkdir(parents=True, exist_ok=True)
    before = usage()
    def one(job):
        try:
            audio = speak(job)
            (OUT / f"{job['name']}.{job.get('format', 'wav')}").write_bytes(audio)
            status = "ok"
            print(f"{job['name']}: ok {len(audio)} bytes", flush=True)
        except urllib.error.HTTPError as e:  # keep going, log the failure
            status = f"error {e.code} {e.read()[:200]!r}"
        except Exception as e:
            status = f"error {e}"
        if status != "ok":
            print(f"{job['name']}: {status}", flush=True)
        log(name=job["name"], model=job.get("model", ""), quality=job.get("voice", ""),
            cost_usd=0, status=status, refs="", prompt=job["text"])

    with concurrent.futures.ThreadPoolExecutor(6) as pool:
        list(pool.map(one, jobs))
    time.sleep(3)
    cost = max(0.0, usage() - before)
    log(name="voice batch total", model="", quality="", cost_usd=round(cost, 6),
        status="ok", refs="", prompt=f"{len(jobs)} lines")
    print(f"batch cost ${cost:.4f}, ledger total ${spent():.4f}")


if __name__ == "__main__":
    main()
