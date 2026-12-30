# Stage contract, version 1

The code in `packages/stage_contract` is the reference. This page is a summary.

## Model

Every object is in exactly one **state** out of a finite list. An **action** changes the states of some objects. **Winning** is a condition over states. Data holds no code and no executable expressions.

| Field | Meaning |
|---|---|
| `schemaVersion` | `1`. Unknown versions are refused. |
| `id`, `chapter`, `order` | unique id, a chapter from `pack.json`, unique place inside the chapter |
| `mechanic` | from `pack.json`; the engine gives the name no meaning |
| `title`, `prompt` | at most 30 and 90 characters |
| `objects[]` | `id`, `layer`, relative `rect` (0 to 1, origin top left), `initial`, `states`, optional `role` |
| `states.*` | `sprite`, screen reader `label`, optional `rect`, `hidden` |
| `actions[]` | `id`, `gesture` (`tap`, `drag`, `rotate`, `scale`), `object`, `target` (drag only), `label`, `when`, `set`, `feedback` |
| `win`, `when` | `{object, state}`, or `all` / `any` / `not` up to depth 4 |
| `hints`, `why`, `joke` | exactly two hints, the explanation and the closing line |
| `solution` | one winning path of action ids, replayed by the validator |

A pack is `pack.json` (chapter and mechanic ids), `sprites.json` and `stages/*.json`, each stage file named after its `id`.

## Rules

`lib/src/rules.dart` is the only definition of an allowed move. Only the stage's own actions are accepted. An action is available while the stage is not won, its object (and target) are visible, and its `when` holds. A touch goes to the highest visible layer.

`rotate` and `scale` also get a 48dp handle, placed by `handlesIn` on the first free corner of the object (bottom left, bottom right, top left, top right).

## What the validator checks

Strict parsing with size limits; references resolve; the stage can be solved and has no dead end; every action can happen; no two actions answer the same touch; every touch target keeps a free 48dp square on a 320x400dp scene; every handle has a free corner.

It cannot check that a stage is fun or that its clues are fair.
