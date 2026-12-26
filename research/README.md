# SafeSMS scam-call research

This package answers the Stage B feasibility question for [issue #162 / US-20](https://github.com/scamurai/scamurai/issues/162).

| Task | Deliverable |
| --- | --- |
| R1 | [Android feasibility memo](r1_android_feasibility.md) |
| R2 | [Literature and dataset review](r2_literature_and_data.md) |
| R3 | [Interim PowerPoint slide](r3_interim_findings.pptx) for 13 January 2027 |
| R4 | [Executed offline experiment notebook](experiment/r4_scam_transcript_experiment.ipynb) |
| R5 | [Stage B recommendation](r5_stage_b_recommendation.md) for 27 January 2027 |

## Rerun R4

Run these commands from the repository root with Python 3.12.

```sh
cd research/experiment
python3.12 -m venv .venv
. .venv/bin/activate
python -m pip install -r requirements.txt
python -m nbconvert --to notebook --execute --inplace r4_scam_transcript_experiment.ipynb
```

The notebook checks the full SHA-256 of each of the three synthetic input tables. On a first run it uses `curl` to download any missing tables from the pinned public source into the ignored `data/` directory. To run offline after installing dependencies, copy the three input CSVs from the supplied research archive into that directory. The [upstream MIT notice](experiment/data/LICENSE-transcripts-MIT.txt) covers the synthetic source text used here.

The committed `asr_transcripts.csv` preserves the archive's cached recognition outputs, generated from synthetic dialogue read by synthetic voices. The rerun recomputes word error rate and classification from the cache. It does not regenerate speech or rerun the recognizer. [Piper LibriTTS-R](https://huggingface.co/rhasspy/piper-voices/tree/main/en/en_US/libritts_r/medium) · [Whisper tiny.en](https://github.com/openai/whisper)

No recordings or transcripts of real calls are needed. Device, carrier, senior-user and local-language validation belong to the proposed Stage B pilot.
