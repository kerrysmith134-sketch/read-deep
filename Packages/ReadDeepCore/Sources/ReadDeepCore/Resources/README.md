# ReadDeepCore Resources

Shipped with the app, no network:

- `coach-v1.md` — canonical coach prompt (six-section template + guard rules).
  Its SHA-256 is recorded on every `Turn.promptVersion`.
- `coach-assets.json` — generated from `docs/coach/*.yaml` by
  `scripts/build_coach_assets.py` (110 moves, rubrics summary, failure taxonomy).
  Do not hand-edit; regenerate.

Everything here is public product content, never user data.
