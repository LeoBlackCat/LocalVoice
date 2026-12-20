#!/usr/bin/env python3
"""Grammar-correction model bake-off.

Runs each model over testset.json and scores it the way a speech coach needs:
  - missed       : a planted error the model left untouched (coach stays silent, wrongly)
  - exact fix    : output equals one of the accepted corrections
  - false alarm  : the model edited a sentence that was already fine (coach beeps, wrongly)
  - latency      : median milliseconds per sentence, one sentence at a time

Every model is run in two conditions:
  raw       : the model sees the sentence as spoken, fillers and repetitions included
  filtered  : fillers and repetitions are removed before the model sees it

Usage:
  python bakeoff.py                      # all models
  python bakeoff.py --models gector      # one family
  python bakeoff.py --mock               # no models, checks the scoring pipeline only
"""
from __future__ import annotations

import argparse
import contextlib
import difflib
import io
import json
import re
import statistics
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
ONNX_DIR = "out"

# --------------------------------------------------------------------------
# Text utilities: disfluency pre-filter, normalisation, diff. No model code.
# These are the parts that port to Swift unchanged in logic.
# --------------------------------------------------------------------------

FILLERS = {"um", "uh", "er", "erm", "hmm", "mm", "ah", "eh", "umm", "uhh"}
# Discourse markers are removed only when set off by commas, so the verb
# "like" and a real "I mean it" are left alone.
MARKERS = ["you know", "i mean", "like", "well", "so", "yeah"]


def prefilter(text: str) -> str:
    """Remove fillers, comma-delimited discourse markers and immediate repetitions."""
    def core(w: str) -> str:
        return re.sub(r"[^\w']", "", w).lower()

    # 1. Fillers. The comma hanging before one ("should, uh, start") goes with it.
    kept: list[str] = []
    for w in text.split():
        if core(w) in FILLERS:
            if kept:
                kept[-1] = kept[-1].rstrip(",")
            continue
        kept.append(w)
    t = " ".join(kept)
    # 2. Discourse markers: ", like," in the middle, then "Well, ..." at the start.
    for m in MARKERS:
        t = re.sub(rf",\s*{m}\s*,", " ", t, flags=re.I)
    start = "|".join(MARKERS)
    prev = None
    while prev != t:
        prev = t
        t = re.sub(rf"^\s*(?:{start})\s*,\s*", "", t, flags=re.I)
    kept = t.split()
    # 3. Collapse immediate repetitions of 1-3 word spans: "I I", "the the", "it's it's", "to to".
    changed = True
    while changed:
        changed = False
        for n in (3, 2, 1):
            i = 0
            out = []
            while i < len(kept):
                a = [core(w) for w in kept[i:i + n]]
                b = [core(w) for w in kept[i + n:i + 2 * n]]
                if len(a) == n and a == b and all(a):
                    out.extend(kept[i + n:i + 2 * n])  # keep the second copy (has the punctuation)
                    i += 2 * n
                    changed = True
                else:
                    out.append(kept[i])
                    i += 1
            kept = out
    s = " ".join(kept).strip()
    s = re.sub(r"^[,\s]+", "", s)
    if s:
        s = s[0].upper() + s[1:]
    return s


_CONTRACTIONS = {
    "won't": "will not", "can't": "can not", "shan't": "shall not", "cannot": "can not",
    "i'm": "i am", "gonna": "going to", "wanna": "want to", "gotta": "got to",
}


def normalize(text: str) -> list[str]:
    """Lowercase, expand contractions, drop punctuation. Returns word tokens.

    Punctuation, capitalisation and contraction differences are transcription
    artifacts for speech, so they must never count as grammar edits.
    """
    t = text.lower().replace("\u2019", "'").replace("`", "'")
    # Re-attach clitics that a tokenised model output leaves separated ("do n't", "he 's").
    t = re.sub(r"\s+(n't|'s|'re|'m|'ve|'ll|'d)\b", r"\1", t)
    out: list[str] = []
    for w in re.findall(r"[a-z0-9]+(?:'[a-z]+)?", t):
        if w in _CONTRACTIONS:
            out.extend(_CONTRACTIONS[w].split())
        elif w.endswith("n't"):
            out.extend([w[:-3], "not"])
        elif w.endswith("'re"):
            out.extend([w[:-3], "are"])
        elif w.endswith("'ve"):
            out.extend([w[:-3], "have"])
        elif w.endswith("'ll"):
            out.extend([w[:-3], "will"])
        else:
            out.append(w)  # 's and 'd are ambiguous, left as they are
    return out


def detok(text: str) -> str:
    """Re-attach punctuation and clitics that a tokenised model output leaves separated."""
    t = re.sub(r"\s+(n't|'s|'re|'m|'ve|'ll|'d)\b", r"\1", text)
    t = re.sub(r"\s+([.,!?;:])", r"\1", t)
    return t.strip()


def score_row(it, cond, model_in, out, ms):
    """Edits are measured between the de-fluffed source and the model output.

    Spoken items in the raw condition: the output still contains the fillers, so it is
    de-fluffed too, which means a model that merely keeps or deletes "um" is not charged
    with a grammar edit. Everything else is compared as is, so a model that stutters
    ("didn't didn't go") is not given credit for it.
    """
    out_clean = detok(out)
    defluff = cond == "raw" and it["group"].startswith("spoken")
    src_tok = normalize(prefilter(model_in) if defluff else model_in)
    hyp_tok = normalize(prefilter(out_clean) if defluff else out_clean)
    edits = diff_edits(src_tok, hyp_tok)
    golds = [normalize(g) for g in it.get("gold", [])]
    return {
        "id": it["id"], "group": it["group"], "type": it.get("type", ""),
        "cond": cond, "input": model_in, "output": out_clean, "edits": edits,
        "flagged": bool(edits), "exact": hyp_tok in golds if golds else None,
        "ms": round(ms, 1),
    }


def diff_edits(src: list[str], hyp: list[str]) -> list[str]:
    """Word-level edits as readable strings, e.g. 'go -> goes', '+a', '-am'."""
    edits = []
    sm = difflib.SequenceMatcher(a=src, b=hyp, autojunk=False)
    for tag, i1, i2, j1, j2 in sm.get_opcodes():
        if tag == "equal":
            continue
        a, b = " ".join(src[i1:i2]), " ".join(hyp[j1:j2])
        if tag == "replace":
            edits.append(f"{a} -> {b}")
        elif tag == "delete":
            edits.append(f"-{a}")
        else:
            edits.append(f"+{b}")
    return edits


# --------------------------------------------------------------------------
# Models
# --------------------------------------------------------------------------

def pick_device(requested: str):
    import torch
    if requested != "auto":
        return torch.device(requested)
    if torch.backends.mps.is_available():
        return torch.device("mps")
    if torch.cuda.is_available():
        return torch.device("cuda")
    return torch.device("cpu")


class MockModel:
    """Returns the first gold answer (or the input). Exercises the pipeline without any model."""
    name = "mock (gold answers)"

    def __init__(self, items):
        self.lookup = {}
        for it in items:
            gold = it.get("gold", [it["text"]])[0]
            self.lookup[it["text"]] = gold
            self.lookup[prefilter(it["text"])] = gold

    def correct(self, text: str) -> str:
        return self.lookup.get(text, text)


class CoEditModel:
    """grammarly/coedit-large: flan-t5-large fine-tuned for instructed text editing."""

    def __init__(self, device, model_id="grammarly/coedit-large"):
        from transformers import AutoTokenizer, T5ForConditionalGeneration
        self.name = model_id.split("/")[-1]
        self.device = device
        self.tok = AutoTokenizer.from_pretrained(model_id)
        self.model = T5ForConditionalGeneration.from_pretrained(model_id).to(device).eval()

    def correct(self, text: str) -> str:
        import torch
        prompt = f"Fix grammatical errors in this sentence: {text}"
        ids = self.tok(prompt, return_tensors="pt").input_ids.to(self.device)
        with torch.no_grad():
            out = self.model.generate(ids, max_new_tokens=96, num_beams=1, do_sample=False)
        return self.tok.decode(out[0], skip_special_tokens=True)


class UnbabelT5Model:
    """Unbabel/gec-t5_small: T5-small trained for grammar correction, Apache-2.0 weights."""

    def __init__(self, device, model_id="Unbabel/gec-t5_small"):
        from transformers import AutoTokenizer, T5ForConditionalGeneration
        self.name = model_id.split("/")[-1]
        self.device = device
        self.tok = AutoTokenizer.from_pretrained("t5-small")
        self.model = T5ForConditionalGeneration.from_pretrained(model_id).to(device).eval()

    def correct(self, text: str) -> str:
        import torch
        ids = self.tok("gec: " + text, return_tensors="pt").input_ids.to(self.device)
        with torch.no_grad():
            out = self.model.generate(ids, max_new_tokens=96, num_beams=5, do_sample=False)
        return self.tok.decode(out[0], skip_special_tokens=True)


class OnnxGecModel:
    """The exported ONNX pair, decoded with the same greedy loop the iOS app uses."""

    def __init__(self, onnx_dir, suffix, label):
        import onnxruntime as ort
        from transformers import AutoTokenizer
        self.name = f"gec-t5_small onnx {label} greedy"
        self.tok = AutoTokenizer.from_pretrained("t5-small")
        self.enc = ort.InferenceSession(f"{onnx_dir}/gec_encoder{suffix}.onnx")
        self.dec = ort.InferenceSession(f"{onnx_dir}/gec_decoder{suffix}.onnx")

    def correct(self, text: str) -> str:
        import numpy as np
        ids = np.array([self.tok("gec: " + text).input_ids], dtype=np.int64)
        mask = np.ones_like(ids)
        hidden = self.enc.run(["last_hidden_state"], {"input_ids": ids, "attention_mask": mask})[0]
        out = [0]
        for _ in range(96):
            nxt = int(self.dec.run(["next_token"], {
                "decoder_input_ids": np.array([out], dtype=np.int64),
                "encoder_hidden_states": hidden, "encoder_attention_mask": mask})[0][0])
            if nxt == 1:
                break
            out.append(nxt)
        return self.tok.decode(out[1:], skip_special_tokens=True)


class GectorModel:
    """GECToR tagger (gotutiyan re-implementation). Predicts an edit tag per token."""

    def __init__(self, device, model_id, keep_confidence, min_error_prob, label):
        from transformers import AutoTokenizer
        from gector import GECToR, load_verb_dict
        self.name = f"{model_id.split('/')[-1]} [{label}]"
        self.device = device
        self.keep_confidence = keep_confidence
        self.min_error_prob = min_error_prob
        self.model = GECToR.from_pretrained(model_id).to(device).eval()
        self.tok = AutoTokenizer.from_pretrained(model_id)
        self.encode, self.decode = load_verb_dict(str(HERE / "verb-form-vocab.txt"))

    @staticmethod
    def _tokenize(text: str) -> str:
        # The tagger was trained on spaCy-style tokens: punctuation and clitics split off.
        t = text.replace("\u2019", "'")
        t = re.sub(r"(\w)(n't)\b", r"\1 \2", t)
        t = re.sub(r"(\w)('s|'re|'m|'ve|'ll|'d)\b", r"\1 \2", t)
        t = re.sub(r"([.,!?;:])", r" \1 ", t)
        return " ".join(t.split())

    def correct(self, text: str) -> str:
        from gector import predict
        src = self._tokenize(text)
        with contextlib.redirect_stdout(io.StringIO()):  # predict() prints progress lines
            out = predict(
                self.model, self.tok, [src], self.encode, self.decode,
                keep_confidence=self.keep_confidence,
                min_error_prob=self.min_error_prob,
                n_iteration=5, batch_size=1,
            )
        return out[0]


def build_models(names, items, mock):
    """Yields factories: each takes a device and returns a loaded model."""
    if mock:
        yield lambda device: MockModel(items)
        return
    if "gector" in names:
        mid = "gotutiyan/gector-roberta-base-5k"
        # "default" = no bias. "tuned" = the thresholds its authors report as best on BEA-2019 dev.
        yield lambda device: GectorModel(device, mid, 0.0, 0.0, "default")
        yield lambda device: GectorModel(device, mid, 0.3, 0.6, "tuned")
    if "coedit" in names:
        yield lambda device: CoEditModel(device)
    if "unbabel" in names:
        yield lambda device: UnbabelT5Model(device)
    if "onnx" in names:  # needs --onnx-dir pointing at the export_gec_onnx.py output
        yield lambda device: OnnxGecModel(ONNX_DIR, "_fp32", "fp32")
        yield lambda device: OnnxGecModel(ONNX_DIR, "", "int8")


# --------------------------------------------------------------------------
# Evaluation
# --------------------------------------------------------------------------

def evaluate(model, items, conditions):
    cache: dict[str, tuple[str, float]] = {}

    def run(text):
        if text not in cache:
            t0 = time.perf_counter()
            out = model.correct(text)
            cache[text] = (out, (time.perf_counter() - t0) * 1000)
        return cache[text]

    run(items[0]["text"])  # warm-up, discarded
    cache.clear()

    rows = []
    for cond in conditions:
        for it in items:
            fluent_src = prefilter(it["text"])
            model_in = it["text"] if cond == "raw" else fluent_src
            out, ms = run(model_in)
            rows.append(score_row(it, cond, model_in, out, ms))
    return rows


def summarize(rows, cond):
    r = [x for x in rows if x["cond"] == cond]

    def grp(*names):
        return [x for x in r if x["group"] in names]

    def frac(n, d):
        return f"{n}/{d}" if d else "-"

    err, ok = grp("error"), grp("correct")
    sok, serr = grp("spoken_ok"), grp("spoken_error")
    return {
        "errors: exact fix": frac(sum(1 for x in err if x["exact"]), len(err)),
        "errors: missed": frac(sum(1 for x in err if not x["flagged"]), len(err)),
        "correct: false alarms": frac(sum(1 for x in ok if x["flagged"]), len(ok)),
        "spoken ok: false alarms": frac(sum(1 for x in sok if x["flagged"]), len(sok)),
        "spoken errors: exact fix": frac(sum(1 for x in serr if x["exact"]), len(serr)),
        "spoken errors: missed": frac(sum(1 for x in serr if not x["flagged"]), len(serr)),
        "median ms / sentence": f"{statistics.median(x['ms'] for x in r):.0f}",
    }


def render_markdown(all_results, device_name):
    lines = ["# Grammar model bake-off", "", f"Device: `{device_name}`", ""]
    conds = ["raw", "filtered"]
    for cond in conds:
        lines += [f"## Summary, {cond} input", ""]
        names = list(all_results)
        metrics = list(summarize(all_results[names[0]], cond))
        lines.append("| Metric | " + " | ".join(names) + " |")
        lines.append("|---|" + "---|" * len(names))
        sums = {n: summarize(all_results[n], cond) for n in names}
        for m in metrics:
            lines.append(f"| {m} | " + " | ".join(sums[n][m] for n in names) + " |")
        lines.append("")
    lines += ["## Every output", ""]
    for name, rows in all_results.items():
        lines += [f"### {name}", "", "| id | cond | input | output | edits | verdict |", "|---|---|---|---|---|---|"]
        for x in rows:
            if x["group"] in ("error", "spoken_error"):
                verdict = "exact fix" if x["exact"] else ("MISSED" if not x["flagged"] else "other edit")
            elif x["group"] in ("correct", "spoken_ok"):
                verdict = "FALSE ALARM" if x["flagged"] else "ok (silent)"
            else:
                verdict = "(open)"
            edits = "; ".join(x["edits"]) or "none"
            lines.append(f"| {x['id']} | {x['cond']} | {x['input']} | {x['output']} | {edits} | {verdict} |")
        lines.append("")
    return "\n".join(lines)


def write_out(all_results, device, out_dir):
    out = Path(out_dir)
    out.mkdir(parents=True, exist_ok=True)
    (out / "results.json").write_text(json.dumps(all_results, indent=1))
    md = render_markdown(all_results, str(device))
    (out / "results.md").write_text(md)
    print(md.split("## Every output")[0])
    print(f"Full per-sentence table: {out / 'results.md'}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--models", default="gector,coedit", help="comma list: gector,coedit,unbabel")
    ap.add_argument("--device", default="auto", help="auto | cpu | mps | cuda")
    ap.add_argument("--mock", action="store_true", help="no models; test the scoring pipeline")
    ap.add_argument("--testset", default=str(HERE / "testset.json"))
    ap.add_argument("--out", default=str(HERE / "results"))
    ap.add_argument("--onnx-dir", default="out", help="folder with the exported ONNX files")
    ap.add_argument("--rescore", nargs="+", metavar="RESULTS_JSON",
                    help="re-score saved outputs (one or more results.json) without running models")
    args = ap.parse_args()

    global ONNX_DIR
    ONNX_DIR = args.onnx_dir
    items = json.loads(Path(args.testset).read_text())["items"]
    if args.rescore:
        by_id = {it["id"]: it for it in items}
        all_results, device = {}, "saved outputs"
        for path in args.rescore:
            for name, rows in json.loads(Path(path).read_text()).items():
                all_results[name] = [score_row(by_id[r["id"]], r["cond"], r["input"], r["output"], r["ms"])
                                     for r in rows if r["id"] in by_id]
        write_out(all_results, device, args.out)
        return
    device = "none" if args.mock else pick_device(args.device)
    names = [n.strip() for n in args.models.split(",") if n.strip()]

    all_results = {}
    for factory in build_models(names, items, args.mock):
        # Try the fast device first; if a model does not run there, fall back to CPU.
        attempts = [device] if str(device) in ("cpu", "none") else [device, "cpu"]
        for dev in attempts:
            model = None
            try:
                if dev == "cpu" and not args.mock:
                    import torch
                    dev = torch.device("cpu")
                model = factory(dev)
                print(f"running {model.name} on {dev} ...", file=sys.stderr)
                rows = evaluate(model, items, ["raw", "filtered"])
                all_results[f"{model.name} ({dev})" if not args.mock else model.name] = rows
                break
            except Exception as e:  # one broken model must not lose the others' results
                import traceback
                print(f"!! failed on {dev}: {type(e).__name__}: {e}", file=sys.stderr)
                traceback.print_exc()
            finally:
                del model

    if not all_results:
        print("No model produced results.", file=sys.stderr)
        sys.exit(1)

    write_out(all_results, device, args.out)


if __name__ == "__main__":
    main()
