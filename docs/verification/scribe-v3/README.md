# Scribe v3 and v3 Live: accuracy, delay and cost

Measured on 17 December 2026 with the STT benchmark harness (branch `task/stt-benchmark`, `tools/stt_benchmark/results/20261217`), over the same 62 level-normalised clips as the 2 November comparison: 25 Czech and 25 English FLEURS clips (CC BY 4.0) and 12 synthetic technical sentences (8 Czech, 4 English). One clip at a time at real-time pace, keys from the managed environment, no failed clip in any run. Spend: about $0.35 of speech.

Word error rates are micro-averaged and in %; first words are the median seconds from the first audio byte to the first non-empty text; after Stop is the median seconds from the last audio byte to the final text; cost is the mean over the 62 clips (mean length 8.9 s) at the 17 December prices. Scribe v3 Live and MAI streaming ran twice, pooled below.

| Route | Czech (FLEURS) | English (FLEURS) | Czech technical | Czech, all | English, all | First words, English | First words, Czech | After Stop | Batch request | Cost per clip |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Scribe v3 Live `scribe_v3_live` | 7.4 | 3.9 | 11.1 | 7.9 | 3.8 | 1.06 s | 1.08 s | 0.16 s | – | $0.00054 |
| MAI-Transcribe-2 streaming | 4.2 | 4.2 | 21.6 | 6.8 | 4.0 | 1.11 s | 1.30 s | 0.12 s | – | $0.00134 |
| Scribe v2 Realtime `scribe_v2_realtime` | 11.4 | 4.1 | 14.8 | 11.9 | 4.0 | 2.07 s | 2.08 s | 0.16 s | – | $0.00054 |
| Scribe v3 `scribe_v3` | 3.6 | 2.8 | 11.1 | 4.7 | 2.8 | – | – | – | 0.77 s | $0.00050 |
| MAI-Transcribe-2 batch | 4.2 | 3.4 | 22.2 | 6.8 | 3.3 | – | – | – | 0.52 s | $0.00025 |
| Scribe v2 `scribe_v2` | 4.0 | 5.2 | 11.1 | 5.0 | 4.9 | – | – | – | 0.86 s | $0.00050 |

Prices per audio hour, 17 December 2026 (elevenlabs.io/pricing/api): Scribe v3 Live and v2 Realtime $0.22, Scribe v3 and v2 batch $0.20; MAI streaming $0.54 and batch $0.10 (introductory, 30 October). MAI's after-Stop figure mixes negative values on FLEURS (its final text arrives before the last audio byte) with 0.19–0.26 s on the technical sentences, so it is not comparable with Scribe's.

Paired bootstrap over clips (5,000 resamples, micro WER difference in points, first minus second): Scribe v3 Live against Scribe v2 Realtime, Czech −3.8 (95% interval −7.4 to −0.7), English +0.2 (−1.0 to +1.9); Scribe v3 batch against Scribe v2 batch, Czech −0.4 (−2.4 to +1.9), English −2.1 (−4.3 to −0.2); Scribe v3 Live against MAI streaming, Czech +1.4 (−1.6 to +4.4) and +0.9 (−1.8 to +3.3) in the two runs, English 0.0 (−2.1 to +2.2) and −0.5 (−2.6 to +1.2); Scribe v3 batch against MAI batch, Czech −2.2 (−5.2 to +0.5), English −0.5 (−1.9 to +0.6); Voxtral Small batch (2 November) against Scribe v3 batch, English −0.5 (−1.1 to +0.2), Czech +1.1 (−1.4 to +3.9).

Limits: 62 short, clean public and synthetic clips from one voice and one machine; the first run of each route shared the machine with the others, and MAI's English first words were slower than on 2 November (1.18 s against 0.82 s) in both runs.

The token path of the hosted companion was checked with one single-use realtime token, which opened a `scribe_v3_live` session (`session_started`) as it opens `scribe_v2_realtime`.
