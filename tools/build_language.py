"""Build lexicon.json + prompts.json for one language.
pip install phonemizer ; install espeak-ng on this PC (apt/brew/choco)
usage: python tools/build_language.py en en-us websters_dict.json
       python tools/build_language.py fr fr-fr fr_50k.txt
       python tools/build_language.py yo yo kaikki.org-dictionary-Yoruba.jsonl
Words file: .json (dict keys / list), .jsonl (kaikki, 'word' field) or .txt (one word per line,
optionally 'word count'). Keep frequency order when you can: earlier = preferred on ties."""
import sys, json, re
from phonemizer.backend import EspeakBackend
from phonemizer.separator import Separator

lang, voice, src = sys.argv[1:4]
LIMIT = int(sys.argv[4]) if len(sys.argv) > 4 else 60000
vocab = json.load(open("assets/model/vocab.json", encoding="utf8"))["tokens"]
toks = sorted({t for t in vocab if t and not t.startswith("<") and t != "|"}, key=len, reverse=True)

def tokenize(ipa):
    out, i = [], 0
    while i < len(ipa):
        for t in toks:
            if ipa.startswith(t, i): out.append(t); i += len(t); break
        else: i += 1  # unknown symbol (stress, etc.) dropped
    return out

def read(p):
    if p.endswith(".jsonl"):
        for l in open(p, encoding="utf8"):
            w = json.loads(l).get("word")
            if w: yield w
    elif p.endswith(".json"):
        d = json.load(open(p, encoding="utf8"))
        for x in (d.keys() if isinstance(d, dict) else d):
            yield x["word"] if isinstance(x, dict) else x
    else:
        for l in open(p, encoding="utf8"):
            if l.strip(): yield l.split()[0]

seen, words = set(), []
for w in read(src):
    w = w.strip().lower()
    if re.fullmatch(r"[^\W\d_]+(['’-][^\W\d_]+)*", w) and w not in seen:
        seen.add(w); words.append(w)
words = words[:LIMIT]
print(len(words), "words, phonemizing…")

be = EspeakBackend(voice, with_stress=False, preserve_punctuation=False)
ipa = be.phonemize(words, separator=Separator(phone="", word=" "), strip=True)
lex = []
for w, p in zip(words, ipa):
    t = tokenize(p.replace(" ", ""))
    if t: lex.append([w, " ".join(t)])

# greedy set cover: few short words covering every phoneme >= 3 times
cand = [(w, p.split()) for w, p in lex[:20000] if 3 <= len(p.split()) <= 8]
allp = {t for _, p in cand for t in p}
need = {t: 3 for t in allp}; prompts = []
while any(v > 0 for v in need.values()) and len(prompts) < 60:
    w, p = max(cand, key=lambda c: sum(1 for t in set(c[1]) if need[t] > 0))
    if sum(1 for t in set(p) if need[t] > 0) == 0: break
    prompts.append([w, " ".join(p)])
    for t in p: need[t] = max(0, need[t] - 1)

import os; os.makedirs(f"assets/lang/{lang}", exist_ok=True)
json.dump({"words": lex}, open(f"assets/lang/{lang}/lexicon.json", "w", encoding="utf8"), ensure_ascii=False)
json.dump(prompts, open(f"assets/lang/{lang}/prompts.json", "w", encoding="utf8"), ensure_ascii=False)
print(f"{len(lex)} lexicon entries, {len(prompts)} training prompts")
