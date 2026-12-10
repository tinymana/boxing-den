#!/usr/bin/env python3
"""Records the announcers with ElevenLabs.

Reads data/commentary.json and data/fighters/*.json, works out every sentence the game can
say (names and round numbers filled in), and saves one MP3 per sentence into
audio/commentary/. The game finds a file by the SHA-1 of the sentence, so the names must
not be changed by hand. Files that already exist are skipped, so it is safe to run again.

  See what it would cost first (no key needed, nothing is sent):
      python3 tools/generate_commentary.py --dry-run

  Record:
      export ELEVENLABS_API_KEY=...            (your key; it is only read from the environment)
      python3 tools/generate_commentary.py
  (voices come from data/voices.json; --lead, --analyst and --ring override them)

Options: --rounds N (highest round number to record, default 3), --model ID,
--max-chars N (stop before spending more than N characters this run).
Uses only the Python standard library.
"""
import argparse, glob, hashlib, json, os, sys, time, urllib.error, urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "audio", "commentary")


def sentences(rounds):
    lines = json.load(open(os.path.join(ROOT, "data", "commentary.json"), encoding="utf-8"))
    fighters = [json.load(open(p, encoding="utf-8")) for p in sorted(glob.glob(os.path.join(ROOT, "data", "fighters", "*.json")))]
    names = sorted({f["last_name"] for f in fighters})
    found = {}
    for event, options in lines.items():
        if event.startswith("_"):
            continue
        for raw in options:
            voice = {"A|": "analyst", "R|": "ring"}.get(raw[:2], "lead")
            text = raw[2:] if raw[:2] in ("A|", "R|") else raw
            if "{full}" in text or "{nick}" in text:
                for f in fighters:
                    found[text.replace("{full}", f["first_name"] + " " + f["last_name"]).replace("{nick}", f["nickname"])] = voice
                continue
            pairs = [(a, d) for a in names for d in names if a != d] if any(k in text for k in ("{a}", "{d}", "{w}")) else [("", "")]
            numbers = range(1, rounds + 1) if "{n}" in text else [0]
            for a, d in pairs:
                for n in numbers:
                    said = text.replace("{a}", a).replace("{d}", d).replace("{w}", a).replace("{n}", str(n))
                    found[said] = voice
    return found


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    voices = json.load(open(os.path.join(ROOT, "data", "voices.json"), encoding="utf-8"))
    ap.add_argument("--lead", default=voices.get("lead")); ap.add_argument("--analyst", default=voices.get("analyst")); ap.add_argument("--ring", default=voices.get("ring"))
    ap.add_argument("--rounds", type=int, default=3)
    ap.add_argument("--model", default="eleven_multilingual_v2")
    ap.add_argument("--max-chars", type=int, default=0)
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()

    os.makedirs(OUT, exist_ok=True)
    todo = []
    for text, voice in sorted(sentences(args.rounds).items()):
        path = os.path.join(OUT, hashlib.sha1(text.encode("utf-8")).hexdigest()[:12] + ".mp3")
        if not os.path.exists(path):
            todo.append((text, voice, path))
    chars = sum(len(t) for t, _, _ in todo)
    with open(os.path.join(OUT, "script.tsv"), "w", encoding="utf-8") as f:
        for text, voice in sorted(sentences(args.rounds).items()):
            f.write("%s\t%s\t%s\n" % (hashlib.sha1(text.encode("utf-8")).hexdigest()[:12], voice, text))
    print("%d sentences still to record, %d characters (ElevenLabs bills by the character)." % (len(todo), chars))
    if args.dry_run:
        for text, voice, _ in todo[:12]:
            print("  [%s] %s" % (voice, text))
        print("  ... full list in audio/commentary/script.tsv")
        return
    key = os.environ.get("ELEVENLABS_API_KEY")
    if not key:
        sys.exit("Set ELEVENLABS_API_KEY first (or use --dry-run).")
    spent = 0
    for text, voice, path in todo:
        if args.max_chars and spent + len(text) > args.max_chars:
            print("Stopped at the --max-chars limit; run again to continue."); break
        voice_id = {"lead": args.lead, "analyst": args.analyst, "ring": args.ring}[voice]
        body = json.dumps({"text": text, "model_id": args.model}).encode("utf-8")
        req = urllib.request.Request("https://api.elevenlabs.io/v1/text-to-speech/%s?output_format=mp3_44100_128" % voice_id,
                                     data=body, headers={"xi-api-key": key, "Content-Type": "application/json"}, method="POST")
        try:
            with urllib.request.urlopen(req, timeout=60) as resp:
                audio = resp.read()
        except urllib.error.HTTPError as err:
            sys.exit("ElevenLabs refused '%s': %s %s" % (text, err.code, err.read().decode("utf-8", "replace")[:300]))
        with open(path, "wb") as f:
            f.write(audio)
        spent += len(text)
        print("  ok  [%s] %s" % (voice, text))
        time.sleep(0.4)
    print("Recorded %d characters. Open the project in Godot once so it imports the new files." % spent)


if __name__ == "__main__":
    main()
