"""Chris at His Best - a terminal chat with your digital twin.

Run:  python twin/chris.py

Shortcuts:
  /start <task>     body-double me: one tiny first step for a task I'm stuck on
  /triage <stuff>   sort a messy list into "what needs done first"
  /reply <message>  draft a calm, de-escalating reply to a message I got
  /timer <minutes>  check-in timer for the step I'm doing (default 5)
Housekeeping:
  /ends     show parked loose ends
  /memory   show what the twin remembers about you
  /clear    start a fresh conversation (loose ends and memory are kept)
  /quit     leave (the conversation is saved so you can pick it up next time)

Private, git-ignored files (all in twin/): profile.json, memory.md,
loose_ends.json, last_session.json.
"""

import json
import sys
import threading
from datetime import date, datetime
from pathlib import Path

import anthropic

MODEL = "claude-opus-5-5"
HERE = Path(__file__).resolve().parent
PERSONA_FILE = HERE / "persona.md"
PROFILE_FILE = HERE / "profile.json"
MEMORY_FILE = HERE / "memory.md"
ENDS_FILE = HERE / "loose_ends.json"
SESSION_FILE = HERE / "last_session.json"

SHORTCUTS = {
    "/start": "Body-double me. I'm stuck getting started on this: {}",
    "/triage": "Triage this for me - what needs done first, and park the rest: {}",
    "/reply": "Draft me a calm, de-escalating reply to this message I got. "
              "If it crosses into bigotry, shut it down cleanly instead: {}",
}


def _tool(name: str, description: str, props: dict) -> dict:
    return {
        "name": name,
        "description": description,
        "input_schema": {"type": "object", "properties": props,
                         "required": list(props), "additionalProperties": False},
        "strict": True,
        "eager_input_streaming": True,
    }


TOOLS = [
    _tool("park_loose_end",
          "Park something Chris needs to remember to do but isn't dealing with right now.",
          {"item": {"type": "string", "description": "Short, plain description."}}),
    _tool("close_loose_end", "Mark a parked loose end as done, by its number.",
          {"id": {"type": "integer"}}),
    _tool("remember_fact",
          "Save a lasting fact about Chris (a preference, a change in his life or work, a plan) "
          "so future conversations know it. Not for to-dos - those are loose ends.",
          {"fact": {"type": "string", "description": "One short sentence."}}),
]


# --- files -----------------------------------------------------------------

def read_text(path: Path) -> str:
    return path.read_text(encoding="utf-8") if path.exists() else ""


def build_system_prompt() -> str:
    """Built once per session so it stays identical (and cached) for every request."""
    parts = [read_text(PERSONA_FILE)]
    profile = read_text(PROFILE_FILE)
    if profile:
        parts.append("# WHO CHRIS IS (background - use it to tailor advice, don't recite it back)\n"
                     + profile)
    memory = read_text(MEMORY_FILE)
    if memory:
        parts.append("# THINGS YOU'VE LEARNED ABOUT CHRIS IN EARLIER CHATS\n" + memory)
    return "\n\n".join(parts)


def load_ends() -> list[dict]:
    return json.loads(ENDS_FILE.read_text(encoding="utf-8")) if ENDS_FILE.exists() else []


def save_ends(ends: list[dict]) -> None:
    ENDS_FILE.write_text(json.dumps(ends, indent=2), encoding="utf-8")


def ends_summary(ends: list[dict]) -> str:
    if not ends:
        return "(none parked)"
    return "\n".join(f"#{e['id']} {e['item']} (parked {e['date']})" for e in ends)


def load_transcript() -> list[dict]:
    if not SESSION_FILE.exists():
        return []
    try:
        return json.loads(SESSION_FILE.read_text(encoding="utf-8"))
    except json.JSONDecodeError:
        return []


def save_transcript(transcript: list[dict]) -> None:
    SESSION_FILE.write_text(json.dumps(transcript, indent=2, ensure_ascii=False), encoding="utf-8")


def transcript_to_messages(transcript: list[dict]) -> list[dict]:
    """Rebuild a resumable conversation from plain text only.

    The saved transcript holds no thinking or tool blocks, so the resumed
    conversation is a clean, valid history for the API.
    """
    messages = [{"role": t["role"], "content": t["text"]} for t in transcript if t.get("text")]
    while messages and messages[0]["role"] != "user":
        messages.pop(0)
    while messages and messages[-1]["role"] != "assistant":
        messages.pop()
    return messages


# --- tools ------------------------------------------------------------------

def run_tool(name: str, args: object, ends: list[dict]) -> tuple[str, bool]:
    """Returns (result text, is_error). Validates input, since eager streaming skips that."""
    if not isinstance(args, dict):
        return "Invalid input: expected an object.", True

    if name == "park_loose_end":
        item = args.get("item")
        if not isinstance(item, str) or not item.strip():
            return "Invalid input: 'item' must be a non-empty string.", True
        new_id = max((e["id"] for e in ends), default=0) + 1
        ends.append({"id": new_id, "item": item.strip(), "date": date.today().isoformat()})
        save_ends(ends)
        return f"Parked as #{new_id}.", False

    if name == "close_loose_end":
        end_id = args.get("id")
        if not isinstance(end_id, int):
            return "Invalid input: 'id' must be an integer.", True
        match = next((e for e in ends if e["id"] == end_id), None)
        if not match:
            return f"No loose end #{end_id}. Current list:\n{ends_summary(ends)}", True
        ends.remove(match)
        save_ends(ends)
        return f"Closed #{end_id}: {match['item']}", False

    if name == "remember_fact":
        fact = args.get("fact")
        if not isinstance(fact, str) or not fact.strip():
            return "Invalid input: 'fact' must be a non-empty string.", True
        with MEMORY_FILE.open("a", encoding="utf-8") as f:
            f.write(f"- {fact.strip()} ({date.today().isoformat()})\n")
        return "Remembered.", False

    return f"Unknown tool {name}.", True


# --- body-double timer --------------------------------------------------------

_timer: threading.Timer | None = None


def start_timer(minutes: float) -> None:
    global _timer
    if _timer:
        _timer.cancel()

    def ding() -> None:
        print(f"\a\n\n⏰ {minutes:g} minutes up. How did that wee step go? Tell me and we'll go again.\n"
              "\nyou> ", end="", flush=True)

    _timer = threading.Timer(minutes * 60, ding)
    _timer.daemon = True
    _timer.start()


# --- one turn: stream the reply, run any tools, loop until Claude's done ------

def take_turn(client: anthropic.Anthropic, system: str, messages: list, ends: list[dict]) -> str:
    """Runs one turn and returns the reply text shown to Chris."""
    shown: list[str] = []
    while True:
        with client.beta.messages.stream(
            model=MODEL,
            max_tokens=64000,
            system=[{"type": "text", "text": system, "cache_control": {"type": "ephemeral"}}],
            messages=messages,
            tools=TOOLS,
            output_config={"effort": "medium"},
            betas=["server-side-fallback-2026-07-01"],
            fallbacks="default",
        ) as stream:
            for text in stream.text_stream:
                print(text, end="", flush=True)
                shown.append(text)
            response = stream.get_final_message()

        # Keep the full content (thinking, fallback, tool_use blocks) - not just text.
        messages.append({"role": "assistant", "content": response.content})

        if response.stop_reason == "refusal":
            print("\n[That one got declined - try rewording it.]")
            break
        if response.stop_reason == "max_tokens":
            print("\n[Reply got cut off at the length limit.]")
            break
        if response.stop_reason != "tool_use":
            print()
            break

        results = []
        for block in response.content:
            if block.type == "tool_use":
                text, is_error = run_tool(block.name, block.input, ends)
                results.append({"type": "tool_result", "tool_use_id": block.id,
                                "content": text, "is_error": is_error})
        messages.append({"role": "user", "content": results})
        shown.append("\n")
    return "".join(shown).strip()


def expand_shortcut(user: str) -> str | None:
    """Turns '/start hoover the stairs' into a full request; None if not a shortcut."""
    cmd, _, rest = user.partition(" ")
    if cmd in SHORTCUTS:
        return SHORTCUTS[cmd].format(rest.strip() or "(I'll tell you in a sec - ask me what it is)")
    return None


def main() -> None:
    client = anthropic.Anthropic()
    system = build_system_prompt()
    ends = load_ends()
    transcript = load_transcript()
    messages: list = []

    print("Chris at His Best. What's on your plate?")
    print("(/start /triage /reply /timer · /ends /memory /clear /quit)\n")

    if transcript:
        answer = input("Pick up where we left off last time? [Y/n] ").strip().lower()
        if answer in ("", "y", "yes", "aye"):
            messages = transcript_to_messages(transcript)
            transcript = [{"role": m["role"], "text": m["content"]} for m in messages]
            print(f"Right, back in. ({len(messages) // 2} exchanges loaded)")
        else:
            transcript = []
            save_transcript(transcript)

    while True:
        try:
            user = input("\nyou> ").strip()
        except (EOFError, KeyboardInterrupt):
            print("\nAye, catch you later.")
            return
        if not user:
            continue

        if user == "/quit":
            print("Aye, catch you later.")
            return
        if user == "/ends":
            print(ends_summary(ends))
            continue
        if user == "/memory":
            print(read_text(MEMORY_FILE) or "(nothing saved yet)")
            continue
        if user == "/clear":
            messages, transcript = [], []
            save_transcript(transcript)
            print("Fresh start. Loose ends and memory still kept.")
            continue
        if user.startswith("/timer"):
            arg = user.partition(" ")[2].strip() or "5"
            try:
                minutes = float(arg)
                if minutes <= 0:
                    raise ValueError
            except ValueError:
                print("Give me a number of minutes, e.g. /timer 5")
                continue
            start_timer(minutes)
            print(f"Timer set for {minutes:g} min. Crack on, I'll give you a shout.")
            continue

        request = expand_shortcut(user) or user
        if request.startswith("/"):
            print("Don't know that one. Try /start, /triage, /reply, /timer, /ends, /memory, /clear or /quit.")
            continue

        now = datetime.now().strftime("%A %d %B %Y, %H:%M")
        turn_start = len(messages)
        messages.append({
            "role": "user",
            "content": f"[Now: {now}]\n[Loose ends currently parked:\n{ends_summary(ends)}]\n\n{request}",
        })
        print("\nchris> ", end="", flush=True)
        try:
            reply = take_turn(client, system, messages, ends)
        except anthropic.AuthenticationError:
            sys.exit("No valid credentials. Run `ant auth login` or set ANTHROPIC_API_KEY.")
        except anthropic.RateLimitError:
            print("\n[Rate limited - give it a minute and try again.]")
            del messages[turn_start:]
            continue
        except anthropic.APIConnectionError:
            print("\n[Network problem - check your connection.]")
            del messages[turn_start:]
            continue
        except anthropic.APIStatusError as e:
            print(f"\n[API error {e.status_code}: {e.message}]")
            del messages[turn_start:]
            continue

        if reply:
            transcript += [{"role": "user", "text": messages[turn_start]["content"]},
                           {"role": "assistant", "text": reply}]
            save_transcript(transcript)


if __name__ == "__main__":
    main()
