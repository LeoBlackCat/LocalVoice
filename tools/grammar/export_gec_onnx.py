#!/usr/bin/env python3
"""Export Unbabel/gec-t5_small to two ONNX files for on-device greedy decoding.

  gec_encoder.onnx   input_ids, attention_mask            -> last_hidden_state
  gec_decoder.onnx   decoder_input_ids, encoder_hidden_states, encoder_attention_mask
                                                           -> next_token (argmax, shape [1])

The decoder returns only the next token id, so the app never touches the 32k-wide
logits. There is no key/value cache: for one spoken sentence (about 20-40 tokens) on
T5-small, re-running the decoder each step is cheap and keeps the app code tiny.

Usage:
  python export_gec_onnx.py --out out            # export, quantize, verify
Needs: torch, transformers<5, sentencepiece, onnx, onnxruntime
"""
from __future__ import annotations

import argparse
import json
import shutil
import time
from pathlib import Path

import numpy as np
import torch
from transformers import AutoTokenizer, T5ForConditionalGeneration

MODEL_ID = "Unbabel/gec-t5_small"
TOKENIZER_ID = "t5-small"
PREFIX = "gec: "
MAX_NEW_TOKENS = 96
PAD, EOS = 0, 1  # T5: decoder starts with PAD, stops at EOS


class Encoder(torch.nn.Module):
    def __init__(self, model):
        super().__init__()
        self.encoder = model.encoder

    def forward(self, input_ids, attention_mask):
        return self.encoder(input_ids=input_ids, attention_mask=attention_mask).last_hidden_state


class DecoderStep(torch.nn.Module):
    def __init__(self, model):
        super().__init__()
        self.model = model

    def forward(self, decoder_input_ids, encoder_hidden_states, encoder_attention_mask):
        out = self.model(
            encoder_outputs=(encoder_hidden_states,),
            attention_mask=encoder_attention_mask,
            decoder_input_ids=decoder_input_ids,
            use_cache=False,
        )
        return out.logits[:, -1, :].argmax(dim=-1)  # shape [1]


def greedy_onnx(enc, dec, ids: list[int]) -> list[int]:
    """The exact loop the Swift code runs."""
    input_ids = np.array([ids], dtype=np.int64)
    mask = np.ones_like(input_ids)
    hidden = enc.run(["last_hidden_state"], {"input_ids": input_ids, "attention_mask": mask})[0]
    out = [PAD]
    for _ in range(MAX_NEW_TOKENS):
        nxt = int(dec.run(["next_token"], {
            "decoder_input_ids": np.array([out], dtype=np.int64),
            "encoder_hidden_states": hidden,
            "encoder_attention_mask": mask,
        })[0][0])
        if nxt == EOS:
            break
        out.append(nxt)
    return out[1:]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default="out")
    ap.add_argument("--sentences", default=None, help="JSON test set (bakeoff testset.json) for verification")
    args = ap.parse_args()
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)

    tok = AutoTokenizer.from_pretrained(TOKENIZER_ID)
    model = T5ForConditionalGeneration.from_pretrained(MODEL_ID).eval()

    if args.sentences:
        texts = [it["text"] for it in json.loads(Path(args.sentences).read_text())["items"]]
    else:
        texts = ["He go to work every day.", "I am agree with you.", "I went to the gym yesterday."]
    # Reference outputs come from PyTorch before anything is exported.
    refs = {}
    for text in texts:
        with torch.no_grad():
            r = model.generate(torch.tensor([tok(PREFIX + text).input_ids]),
                               max_new_tokens=MAX_NEW_TOKENS, num_beams=1, do_sample=False)
        refs[text] = tok.decode(r[0], skip_special_tokens=True)

    sample = tok(PREFIX + "He go to work every day.", return_tensors="pt")
    with torch.no_grad():
        hidden = Encoder(model)(sample.input_ids, sample.attention_mask)

    torch.onnx.export(
        Encoder(model), (sample.input_ids, sample.attention_mask), str(out / "gec_encoder_fp32.onnx"),
        input_names=["input_ids", "attention_mask"], output_names=["last_hidden_state"],
        dynamic_axes={"input_ids": {1: "src"}, "attention_mask": {1: "src"}, "last_hidden_state": {1: "src"}},
        opset_version=17, dynamo=False,
    )
    torch.onnx.export(
        DecoderStep(model), (torch.tensor([[PAD, 216]]), hidden, sample.attention_mask),
        str(out / "gec_decoder_fp32.onnx"),
        input_names=["decoder_input_ids", "encoder_hidden_states", "encoder_attention_mask"],
        output_names=["next_token"],
        dynamic_axes={"decoder_input_ids": {1: "tgt"}, "encoder_hidden_states": {1: "src"},
                      "encoder_attention_mask": {1: "src"}},
        opset_version=17, dynamo=False,
    )

    # 8-bit weights: about a quarter of the size. Verified against fp32 below.
    from onnxruntime.quantization import QuantType, quantize_dynamic
    for part in ("encoder", "decoder"):
        quantize_dynamic(str(out / f"gec_{part}_fp32.onnx"), str(out / f"gec_{part}.onnx"),
                         weight_type=QuantType.QInt8)

    # Tokenizer files the app bundles (swift-transformers reads this folder).
    tdir = out / "gec-t5-tokenizer"
    tdir.mkdir(exist_ok=True)
    tok.save_pretrained(str(tdir))
    for extra in tdir.iterdir():
        if extra.name not in ("tokenizer.json", "tokenizer_config.json"):
            extra.unlink()
    (tdir / "config.json").write_text(json.dumps({"model_type": "t5"}))

    # ---------------- verification ----------------
    import onnxruntime as ort
    so = ort.SessionOptions()
    so.intra_op_num_threads = 2
    sess = {v: (ort.InferenceSession(str(out / f"gec_encoder{s}.onnx"), so),
                ort.InferenceSession(str(out / f"gec_decoder{s}.onnx"), so))
            for v, s in (("fp32", "_fp32"), ("int8", ""))}

    report, vectors = {"fp32_vs_torch": 0, "int8_vs_fp32": 0, "n": len(texts), "diffs": []}, []
    times = {"fp32": [], "int8": []}
    for text in texts:
        ids = tok(PREFIX + text).input_ids
        ref_text = refs[text]
        res = {}
        for v, (enc, dec) in sess.items():
            t0 = time.perf_counter()
            out_ids = greedy_onnx(enc, dec, ids)
            times[v].append((time.perf_counter() - t0) * 1000)
            res[v] = (out_ids, tok.decode(out_ids, skip_special_tokens=True))
        report["fp32_vs_torch"] += res["fp32"][1] == ref_text
        report["int8_vs_fp32"] += res["int8"][1] == res["fp32"][1]
        if res["int8"][1] != res["fp32"][1]:
            report["diffs"].append({"text": text, "fp32": res["fp32"][1], "int8": res["int8"][1]})
        vectors.append({"text": text, "input_ids": ids, "output_ids": res["int8"][0], "output": res["int8"][1]})

    for v in times:
        report[f"median_ms_{v}"] = round(float(np.median(times[v])), 1)
    report["sizes_mb"] = {p.name: round(p.stat().st_size / 1e6, 1) for p in sorted(out.glob("*.onnx"))}
    (out / "verify_report.json").write_text(json.dumps(report, indent=1))
    (out / "gec_test_vectors.json").write_text(json.dumps(vectors[:12], indent=0))
    (out / "onnx_outputs.json").write_text(json.dumps(
        {"int8": {v["text"]: v["output"] for v in vectors}}, indent=0))
    print(json.dumps(report, indent=1))


if __name__ == "__main__":
    main()
