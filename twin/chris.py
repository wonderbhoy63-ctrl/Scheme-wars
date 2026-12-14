"""Chris at His Best - a terminal chat with your digital twin.

Run:  python twin/chris.py
Commands inside the chat:
  /ends   show parked loose ends
  /clear  start a fresh conversation (loose ends are kept)
  /quit   leave
"""

import json
import sys
from datetime import date
from pathlib import Path

import anthropic

MODEL = "claude-opus-5-5"
HERE = Path(__file__).resolve().parent
PERSONA = (HERE / "persona.md").read_text(encoding="utf-8")
PROFILE_FILE = HERE / "profile.json"  # private, git-ignored: copy profile.example.json to start
if PROFILE_FILE.exists():
    PERSONA += (
        "\n\n# WHO CHRIS IS (background - use it to tailor advice, don't recite it back)\n"
        + PROFILE_FILE.read_text(encoding="utf-8")
    )
ENDS_FILE = HERE / "loose_ends.json"

TOOLS = [
    {
        "name": "park_loose_end",
        "description": "Park something Chris needs to remember but isn't dealing with right now.",
        "input_schema": {
            "type": "object",
            "properties": {"item": {"type": "string", "description": "Short, plain description."}},
            "required": ["item"],
            "additionalProperties": False,
        },
        "strict": True,
        "eager_input_streaming": True,
    },
    {
        "name": "close_loose_end",
        "description": "Mark a parked loose end as done, by its number.",
        "input_schema": {
            "type": "object",
            "properties": {"id": {"type": "integer"}},
            "required": ["id"],
            "additionalProperties": False,
        },
        "strict": True,
        "eager_input_streaming": True,
    },
]


# --- loose ends, kept on disk so they survive between sessions -------------

def load_ends() -> list[dict]:
    if ENDS_FILE.exists():
        return json.loads(ENDS_FILE.read_text(encoding="utf-8"))
    return []


def save_ends(ends: list[dict]) -> None:
    ENDS_FILE.write_text(json.dumps(ends, indent=2), encoding="utf-8")


def ends_summary(ends: list[dict]) -> str:
    if not ends:
        return "(none parked)"
    return "\n".join(f"#{e['id']} {e['item']} (parked {e['date']})" for e in ends)


def run_tool(name: str, args: object, ends: list[dict]) -> tuple[str, bool]:
    """Returns (result text, is_error). Validates input since eager streaming skips that."""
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
    return f"Unknown tool {name}.", True


# --- one turn: stream the reply, run any tools, loop until Claude's done ----

def take_turn(client: anthropic.Anthropic, messages: list, ends: list[dict]) -> None:
    while True:
        with client.beta.messages.stream(
            model=MODEL,
            max_tokens=64000,
            system=[{"type": "text", "text": PERSONA, "cache_control": {"type": "ephemeral"}}],
            messages=messages,
            tools=TOOLS,
            output_config={"effort": "medium"},
            betas=["server-side-fallback-2026-07-01"],
            fallbacks="default",
        ) as stream:
            for text in stream.text_stream:
                print(text, end="", flush=True)
            response = stream.get_final_message()

        # Keep the full content (thinking, fallback, tool_use blocks) - not just text.
        messages.append({"role": "assistant", "content": response.content})

        if response.stop_reason == "refusal":
            print("\n[That one got declined - try rewording it.]")
            return
        if response.stop_reason == "max_tokens":
            print("\n[Reply got cut off at the length limit.]")
            return
        if response.stop_reason != "tool_use":
            print()
            return

        results = []
        for block in response.content:
            if block.type == "tool_use":
                text, is_error = run_tool(block.name, block.input, ends)
                results.append({"type": "tool_result", "tool_use_id": block.id,
                                "content": text, "is_error": is_error})
        messages.append({"role": "user", "content": results})


def main() -> None:
    client = anthropic.Anthropic()
    ends = load_ends()
    messages: list = []
    print("Chris at His Best. What's on your plate? (/ends, /clear, /quit)\n")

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
        if user == "/clear":
            messages = []
            print("Fresh start. Loose ends still parked.")
            continue

        turn_start = len(messages)
        messages.append({
            "role": "user",
            "content": f"[Loose ends currently parked:\n{ends_summary(ends)}]\n\n{user}",
        })
        print("\nchris> ", end="", flush=True)
        try:
            take_turn(client, messages, ends)
        except anthropic.AuthenticationError:
            sys.exit("No valid credentials. Run `ant auth login` or set ANTHROPIC_API_KEY.")
        except anthropic.RateLimitError:
            print("\n[Rate limited - give it a minute and try again.]")
            del messages[turn_start:]
        except anthropic.APIConnectionError:
            print("\n[Network problem - check your connection.]")
            del messages[turn_start:]
        except anthropic.APIStatusError as e:
            print(f"\n[API error {e.status_code}: {e.message}]")
            del messages[turn_start:]


if __name__ == "__main__":
    main()
