---
name: voice-content
description: Use when writing or editing voice-training exercises, curriculum days, practice phrases, warm-ups, safety texts or explanations for the voice app (English and Dutch), in voice_app/assets/content. Covers tone, safety rules, the JSON format and review flags.
---

# Voice training content (en + nl)

Content is data, not code: `voice_app/assets/content/{en,nl}/`. Every exercise exists in **both** languages with the same `id`.

## Audience and tone
- Trans, non-binary and questioning people, who are often anxious about their voice. Be warm, encouraging and plain.
- Never say "male/female voice" as a judgement. Use "brighter/darker", "lighter/heavier", or "feminine-/masculine-perceived".
- Never promise outcomes ("you will pass"). Talk about practice and gradual change.
- Short sentences, with each instruction as one step. Reading level is about 12 years old.
- Dutch: informal "je", natural Dutch rather than a literal translation, and Dutch practice sentences (not translated English idioms).

## Safety rules (every exercise)
- Never instruct pushing, squeezing, whispering for long periods, or practising through pain.
- Add a `stop_if` line: pain, hoarseness, tickle/cough, or fatigue.
- Pitch exercises stay inside the user's target band plus at most 2 semitones.
- Each day starts with a warm-up (2–3 min) and ends with a cool-down (about 1 min). Total day length is at most 20 min.
- No medical claims. Keep to educational wording.

## Exercise JSON format
```json
{
  "id": "res_small_dog_01",
  "track": ["feminize", "androgynous"],
  "skill": "resonance",
  "week": 1,
  "duration_sec": 180,
  "title": "Small dog pant",
  "why": "One sentence on what this trains.",
  "steps": ["Step 1", "Step 2"],
  "feedback": {"metric": "resonance_score", "target": "up"},
  "stop_if": "Stop if your throat hurts, feels tight or you get hoarse.",
  "phrases": ["optional practice sentences"],
  "review": {"slp_reviewed": false, "user_reviewed": false, "sources": ["method or reference"]}
}
```
- `track`: `feminize`, `masculinize`, `androgynous`.
- `skill`: `warmup`, `resonance`, `pitch`, `weight`, `intonation`, `articulation`, `carryover`, `cooldown`.
- `feedback.metric` must be one of the metrics the DSP actually produces (see the voice-dsp skill).
- `review.slp_reviewed` stays `false` until a speech-language pathologist has signed off. Never set it yourself.

## Curriculum (v1, 4 weeks)
1. Resonance basics
2. Pitch placement on top of resonance
3. Intonation, plus a gentle introduction to weight
4. Carryover: reading, then free speech

The masculinize track mirrors this with darker resonance, chest weight and flatter intonation.

## Checklist before committing content
- en and nl files both have every `id`, and the JSON is valid.
- `stop_if` is present; durations add up to ≤ 20 min per day.
- Wording follows the tone rules above.
