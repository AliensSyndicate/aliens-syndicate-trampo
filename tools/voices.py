#!/usr/bin/env python3
"""Speaks every line of the people of the city in Brazilian Portuguese, with the voices of
macOS, into audio/banco/gente. A PROTOTYPE: Apple's voices may not be distributed in a
commercial game, so these files stay out of git. The game plays whatever is there under the
same names, so licensed recordings replace them one by one.  Usage: tools/voices.py"""
import json, os, subprocess, wave

ROOT = os.path.join(os.path.dirname(__file__), "..")
OUT = os.path.join(ROOT, "audio", "banco", "gente")
# Who says each voice of the game: (macOS voice, words a minute, pitch of the result).
VOICES = dict(homem=("Reed", 190, 1.0), mulher=("Luciana", 190, 1.0), idoso=("Grandpa", 170, 1.0),
              idosa=("Grandma", 170, 1.0), crianca=("Flo", 185, 1.28))
ADULTS = ["homem", "mulher", "idoso", "idosa"]
# Groups spoken as part of a job (audio/fauna.gd), and who says each of the others.
JOBS = ["hail", "order", "hungry", "thanks", "parcel", "expecting", "ride_rush", "ride_late", "ride_happy", "ride_unhappy"]
OTHERS = dict(people=["homem", "mulher"], elder=["idoso", "idosa"], child=["crianca"], seat=["homem"])

def main():
    with open(os.path.join(ROOT, "localization", "messages.json")) as f:
        texts = json.load(f)
    texts = texts.get("messages", texts)["pt-BR"]
    made = 0
    for group, speakers in list({g: ADULTS for g in JOBS}.items()) + list(OTHERS.items()):
        for n, line in enumerate(texts["shouts_" + group]):
            for who in speakers:
                name, rate, pitch = VOICES[who]
                path = os.path.join(OUT, "fala_%s%s_%s_l%02d.wav" % ("job_" if group in JOBS else "", who, group, n))
                subprocess.run(["say", "-v", "%s (Português (Brasil))" % name if name != "Luciana" else "Luciana", "-r", str(rate),
                                "-o", path, "--data-format=LEI16@22050", line], check=True)
                if pitch != 1.0:
                    with wave.open(path, "rb") as r:
                        params, data = r.getparams(), r.readframes(r.getnframes())
                    with wave.open(path, "wb") as w:
                        w.setparams(params._replace(framerate=int(params.framerate * pitch)))
                        w.writeframes(data)
                made += 1
    print(made, "lines spoken")

if __name__ == "__main__":
    main()
