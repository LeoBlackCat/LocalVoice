# Grammar coach tools

Everything used to choose, export and verify the grammar model that ships in the app.

## The model in the app

`Unbabel/gec-t5_small` (T5-small, Apache 2.0), exported to ONNX with 8-bit weights:

| File | Size | Where |
|---|---|---|
| `gec_encoder.onnx` | 36 MB | `LocalAI/Resources/Models/` |
| `gec_decoder.onnx` | 58 MB | `LocalAI/Resources/Models/` |
| `gec_tokenizer.json`, `gec_tokenizer_config.json` | 2.4 MB | `LocalAI/Resources/Data/` (the `t5-small` tokenizer, Apache 2.0) |
| `gec_test_vectors.json` | 3 KB | `LocalAI/Resources/Data/` (self-test inputs and expected outputs) |

Regenerate them with:

```bash
python export_gec_onnx.py --out out --sentences testset.json
```

The script exports, quantizes, then checks the exact greedy loop the app runs:
- fp32 ONNX against PyTorch greedy decoding: 55 of 55 sentences identical.
- 8-bit against fp32: 51 of 55 identical; on the test set it scores 22/26 exact fixes
  (fp32: 23/26), no missed errors, one false alarm in 14 correct sentences.

The model card lists Apache 2.0. Its training data (cLang-8) has its own terms; check
those before a paid release.

## Model bake-off

```bash
./run.sh                                  # GECToR and CoEdIT
./run.sh --models gector,coedit,unbabel   # all three families
./run.sh --models onnx --onnx-dir out     # the exported files, same loop as the app
./run.sh --mock                           # scoring pipeline only, no models
python bakeoff.py --rescore results/results.json   # re-score saved outputs
```

Needs Python 3.11+. Results from the first run are in `bakeoff-results.md`.
The GECToR and CoEdIT weights are non-commercial and are here for comparison only.

Metrics: **missed** (a planted error left untouched), **exact fix** (output equals an
accepted correction; a lower bound), **false alarm** (an edit to a correct sentence).
Each model runs on raw input and on input with fillers removed. Punctuation,
capitalisation, contractions and gonna/wanna never count as edits.

## In the app

`LocalAI/Features/Grammar/`:
- `GrammarText.swift` filler removal, normalisation, word diff, gate (ported from `bakeoff.py`)
- `GrammarCorrector.swift` ONNX Runtime encoder and greedy decoder, as an actor
- `GrammarCoach.swift` the entry point: `await GrammarCoach.shared.check(utterance)`

Debug builds run a self-test on the first check and print `[Grammar] self-test PASS` or
`FAIL` with tokenizer and model counts.
