"""Offline tests: no API key needed, nothing is billed.  Run: python -m pytest twin"""

from types import SimpleNamespace as NS

import pytest

import chris


@pytest.fixture(autouse=True)
def private_files(tmp_path, monkeypatch):
    """Point every private file at a temp folder so tests never touch your real ones."""
    for name, filename in [("MEMORY_FILE", "memory.md"), ("ENDS_FILE", "ends.json"),
                           ("SESSION_FILE", "session.json"), ("PROFILE_FILE", "profile.json")]:
        monkeypatch.setattr(chris, name, tmp_path / filename)


# --- tools -------------------------------------------------------------------

def test_park_and_close_loose_end():
    ends = []
    assert chris.run_tool("park_loose_end", {"item": "Ring the supplier"}, ends) == ("Parked as #1.", False)
    assert chris.load_ends()[0]["item"] == "Ring the supplier"
    assert chris.run_tool("close_loose_end", {"id": 1}, ends) == ("Closed #1: Ring the supplier", False)
    assert chris.load_ends() == []


@pytest.mark.parametrize("name,args", [
    ("park_loose_end", {"item": ""}),
    ("park_loose_end", {}),              # truncated input from eager streaming
    ("close_loose_end", {"id": "1"}),
    ("close_loose_end", {"id": 99}),
    ("remember_fact", {"fact": "   "}),
    ("no_such_tool", {}),
])
def test_bad_tool_input_is_an_error(name, args):
    _, is_error = chris.run_tool(name, args, [])
    assert is_error


def test_remember_fact_reaches_next_session_prompt():
    chris.run_tool("remember_fact", {"fact": "Switched to back shift in January"}, [])
    assert "Switched to back shift in January" in chris.build_system_prompt()


def test_profile_is_included_when_present():
    assert "WHO CHRIS IS" not in chris.build_system_prompt()
    chris.PROFILE_FILE.write_text('{"preferred_name": "Chris"}', encoding="utf-8")
    assert "WHO CHRIS IS" in chris.build_system_prompt()


# --- shortcuts and resume --------------------------------------------------------

def test_shortcuts():
    assert chris.expand_shortcut("/start hoover the stairs").endswith("hoover the stairs")
    assert "ask me what it is" in chris.expand_shortcut("/triage")
    assert chris.expand_shortcut("just chatting") is None
    assert chris.expand_shortcut("/ends") is None


def test_transcript_round_trip_gives_valid_history():
    transcript = [{"role": "assistant", "text": "stray"},
                  {"role": "user", "text": "hi"}, {"role": "assistant", "text": "hiya"},
                  {"role": "user", "text": "unanswered"}]
    chris.save_transcript(transcript)
    messages = chris.transcript_to_messages(chris.load_transcript())
    assert messages == [{"role": "user", "content": "hi"}, {"role": "assistant", "content": "hiya"}]


def test_corrupt_session_file_starts_fresh():
    chris.SESSION_FILE.write_text("{not json", encoding="utf-8")
    assert chris.load_transcript() == []


# --- full turn with a fake Claude ----------------------------------------------------

class FakeStream:
    def __init__(self, response, texts):
        self.response, self.text_stream = response, iter(texts)

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        return False

    def get_final_message(self):
        return self.response


class FakeClient:
    """Replies with a tool call first, then plain text."""

    def __init__(self):
        self.calls = []
        tool_turn = NS(stop_reason="tool_use", content=[
            NS(type="text", text="Parking that. "),
            NS(type="tool_use", id="tu_1", name="park_loose_end", input={"item": "Book MOT"}),
        ])
        final_turn = NS(stop_reason="end_turn", content=[NS(type="text", text="Right, first step...")])
        self.replies = [(tool_turn, ["Parking that. "]), (final_turn, ["Right, first step..."])]
        self.beta = NS(messages=NS(stream=self.stream))

    def stream(self, **kwargs):
        self.calls.append(kwargs)
        return FakeStream(*self.replies.pop(0))


def test_take_turn_runs_tools_and_loops(capsys):
    client, ends = FakeClient(), []
    messages = [{"role": "user", "content": "MOT's due and I'm stuck on the rota"}]
    reply = chris.take_turn(client, "system", messages, ends)

    assert reply == "Parking that. \nRight, first step..."
    assert ends[0]["item"] == "Book MOT"
    assert len(client.calls) == 2
    assert client.calls[0]["model"] == "claude-opus-5-5"
    # History: user, assistant(tool_use), user(tool_result), assistant(text)
    assert [m["role"] for m in messages] == ["user", "assistant", "user", "assistant"]
    assert messages[2]["content"][0]["tool_use_id"] == "tu_1"
    assert "Right, first step" in capsys.readouterr().out


def test_refusal_stops_the_turn(capsys):
    client = FakeClient()
    client.replies = [(NS(stop_reason="refusal", content=[]), [])]
    chris.take_turn(client, "system", [{"role": "user", "content": "x"}], [])
    assert "declined" in capsys.readouterr().out
