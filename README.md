# Scheme-wars

## Chris at His Best (`twin/`)

A terminal chat with your digital twin: a Glaswegian body double, sounding board and triage partner. It runs on Claude.

- `twin/persona.md` is the personality and rules. Edit this to change how it talks.
- `twin/chris.py` is the chat app. It streams replies and keeps a list of **loose ends** in `twin/loose_ends.json` that lasts between sessions (that file is not committed).

### Your profile (private)

Copy `twin/profile.example.json` to `twin/profile.json` and fill it in: who you are, your work, your values and your interests. The app adds it to the twin's background automatically. `profile.json` is git-ignored, so your personal details never end up in this public repo.

### Run it

```bash
pip install -r twin/requirements.txt
ant auth login          # or: export ANTHROPIC_API_KEY=...
python twin/chris.py
```

In the chat: `/ends` shows the parked loose ends, `/clear` starts a fresh conversation, and `/quit` leaves.
