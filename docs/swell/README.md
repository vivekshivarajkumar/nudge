# Swell, for comparison

Somebody else's design, kept here to compare against ours. Nothing in this folder is our work, and nothing here is built, run or imported by this project. `repo/docs/formal/run.sh` is their script: it is stored, not run.

## What is here

| Path | What it is |
| --- | --- |
| [benchmark-1.6.md](benchmark-1.6.md) | our comparison: Turning Keys 1.6 against SimpleX, Threema, Session, Signal, WhatsApp and Swell, the mechanism table against Swell, the ignore-or-improve matrix, and how to publish |
| [eprint-2026-2924.md](eprint-2026-2924.md) | their paper's abstract and where it sits |
| `repo/` | their repository as fetched, same layout: the specification, threat model, formal results, roadmap, clean-room note, incident response, the ProVerif and Tamarin models, the test vectors, and their licence |

## Where it came from

Fetched on 30 December 2026 from <https://github.com/swellchat/swell-protocol>, commit `4dec1d0b4038b3240f7f139e648aeb3c9c439d68` of 20 November 2026, 31 files. The specification in `repo/docs/SWELL-PROTOCOL-SPEC.md` is draft 3, written 11 November 2026 for their build 27.

Their code is Apache-2.0, see `repo/LICENSE`, which is why that file is here beside the documents. Their paper is CC BY. Both require attribution if anything from them is quoted or reused; the author is Ilyas Akbar Almadani, PT JIJI LABS DIGITAL.

## Why it matters

Their design and ours answer the same question the same way, independently: no phone number, an out-of-band invite instead of a prekey directory, X25519 with ML-KEM-768, a queue or door per contact, groups with no server side, no group key and no sender keys, and a signed roster chain. Nineteen of the twenty-six mechanisms compared are the same or the same idea. Their spec is the earlier public record.

The differences are in [benchmark-1.6.md](benchmark-1.6.md). The short of it: they authenticate classically and reuse one identity key with every contact and in every group state, having dropped per-relationship keys between their draft 2 and draft 3; they ratchet with X25519 and mix a post-quantum epoch key in every 25 messages or 6 hours, and compose the two primitives by hand with no computational proof of the combiner. They have backups, calls, a witnessed relay log, two implementations with shared vectors, and a funded audit plan. Neither project has had an independent audit.
