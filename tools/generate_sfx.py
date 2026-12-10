#!/usr/bin/env python3
"""Generates the game's sound effects with ElevenLabs (bell, punches, crowd).

Reads data/sfx.json and saves audio/sfx/<id>.mp3 (and _2, _3 variants). Existing files
are skipped. Sound effects are billed differently from speech: the cost of each file is
printed as ElevenLabs reports it, so start with --only bell to see the rate.

      python3 tools/generate_sfx.py --dry-run
      export ELEVENLABS_API_KEY=...
      python3 tools/generate_sfx.py --only bell
      python3 tools/generate_sfx.py
Uses only the Python standard library.
"""
import argparse, json, os, sys, time, urllib.error, urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "audio", "sfx")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--only", help="generate just this id")
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()
    os.makedirs(OUT, exist_ok=True)
    spec = json.load(open(os.path.join(ROOT, "data", "sfx.json"), encoding="utf-8"))
    jobs = []
    for sfx_id, entry in spec.items():
        if sfx_id.startswith("_") or (args.only and args.only != sfx_id):
            continue
        for n in range(1, int(entry.get("variants", 1)) + 1):
            name = sfx_id if n == 1 else "%s_%d" % (sfx_id, n)
            path = os.path.join(OUT, name + ".mp3")
            if not os.path.exists(path):
                jobs.append((name, entry, path))
    print("%d sound files to generate, %.1f seconds in total." % (len(jobs), sum(float(e["seconds"]) for _, e, _ in jobs)))
    if args.dry_run:
        for name, entry, _ in jobs:
            print("  %-16s %4.1fs  %s" % (name, float(entry["seconds"]), entry["prompt"]))
        return
    key = os.environ.get("ELEVENLABS_API_KEY")
    if not key:
        sys.exit("Set ELEVENLABS_API_KEY first (or use --dry-run).")
    total = 0
    for name, entry, path in jobs:
        body = {"text": entry["prompt"], "duration_seconds": float(entry["seconds"]), "prompt_influence": 0.5}
        if entry.get("loop"):
            body["loop"] = True
        req = urllib.request.Request("https://api.elevenlabs.io/v1/sound-generation?output_format=mp3_44100_128", data=json.dumps(body).encode("utf-8"),
                                     headers={"xi-api-key": key, "Content-Type": "application/json"}, method="POST")
        try:
            with urllib.request.urlopen(req, timeout=180) as resp:
                audio = resp.read()
                cost = resp.headers.get("character-cost", "?")
        except urllib.error.HTTPError as err:
            sys.exit("ElevenLabs refused '%s': %s %s" % (name, err.code, err.read().decode("utf-8", "replace")[:300]))
        with open(path, "wb") as f:
            f.write(audio)
        total += int(cost) if str(cost).isdigit() else 0
        print("  ok  %-16s cost %s" % (name, cost))
        time.sleep(0.5)
    print("Done. Reported cost this run: %d. Open the project in Godot once so it imports the new files." % total)


if __name__ == "__main__":
    main()
