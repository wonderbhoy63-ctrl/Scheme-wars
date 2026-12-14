# Scheme-wars

## Chris at His Best (`twin/`)

A terminal chat with your digital twin: a Glaswegian body double, sounding board and triage partner. It runs on Claude.

### Set up (once)

```bash
pip install -r twin/requirements.txt
ant auth login          # or: export ANTHROPIC_API_KEY=...
```

Put your private profile at `twin/profile.json` (start from `twin/profile.example.json`).

### Run it

```bash
python twin/chris.py
```

| Type | What happens |
|---|---|
| anything | just talk to it |
| `/start <task>` | body-double mode: one tiny first step for something you're stuck on |
| `/triage <stuff>` | sorts a messy list into what needs done first, and parks the rest |
| `/reply <message>` | drafts a calm, de-escalating reply (shuts bigots down instead) |
| `/timer 5` | check-in timer: it gives you a shout when the time's up |
| `/ends` | your parked loose ends |
| `/memory` | what it's learned about you |
| `/clear` | fresh conversation (keeps loose ends and memory) |
| `/quit` | leave; next time it offers to pick up where you left off |

### What it keeps, and where

Everything personal stays on your machine and is git-ignored, so it never lands in this public repo:

- `twin/profile.json`: who you are (you write this)
- `twin/memory.md`: facts the twin learns about you in chats (you can edit or delete lines)
- `twin/loose_ends.json`: the loose ends it's parked for you
- `twin/last_session.json`: the last conversation, so you can resume it

`twin/persona.md` is the personality and rules. Edit it to change how the twin talks.

### Tests

```bash
pip install pytest && python -m pytest twin
```

They use a fake Claude, so there's no key needed and no cost.
