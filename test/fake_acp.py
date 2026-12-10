#!/usr/bin/env python3
"""Minimal deterministic ACP JSON-RPC 2.0 NDJSON mock agent for aivim.vim tests."""
import json
import sys


def send(obj):
    sys.stdout.write(json.dumps({"jsonrpc": "2.0", **obj}) + "\n")
    sys.stdout.flush()


pending_prompt = None

for raw in sys.stdin:
    raw = raw.strip()
    if not raw:
        continue
    msg = json.loads(raw)
    method = msg.get("method")
    req_id = msg.get("id")

    if method == "initialize":
        send({
            "id": req_id,
            "result": {
                "protocolVersion": 1,
                "agentInfo": {"name": "fake-acp", "version": "0.1.0"},
            },
        })
    elif method == "session/new":
        send({"id": req_id, "result": {"sessionId": "sess-test-1"}})
    elif method == "session/prompt":
        params = msg.get("params", {})
        blocks = params.get("prompt", [])
        text = blocks[0].get("text", "") if blocks else ""
        # Emit thought + tool calls + permission request
        send({
            "method": "session/update",
            "params": {
                "update": {
                    "sessionUpdate": "agent_thought_chunk",
                    "content": {"type": "text", "text": "Checking files and references..."},
                }
            },
        })
        send({
            "method": "session/update",
            "params": {
                "update": {
                    "sessionUpdate": "tool_call",
                    "toolCallId": "tc-1",
                    "title": "File plugin/aivim.vim",
                    "kind": "read",
                }
            },
        })
        send({
            "method": "session/update",
            "params": {
                "update": {
                    "sessionUpdate": "tool_call",
                    "toolCallId": "tc-2",
                    "title": "rg -n 'AiToggle' plugin/",
                    "kind": "search",
                }
            },
        })
        pending_prompt = (req_id, text)
        send({
            "id": 9001,
            "method": "session/request_permission",
            "params": {
                "toolCall": {"toolCallId": "tc-1", "title": "Edit file"},
                "options": [
                    {"optionId": "opt-once", "kind": "allow_once"},
                    {"optionId": "opt-always", "kind": "allow_always"},
                    {"optionId": "opt-no", "kind": "reject_once"},
                ],
            },
        })
    elif method is None and req_id == 9001 and pending_prompt is not None:
        outcome = msg.get("result", {}).get("outcome", {})
        prompt_id, prompt_text = pending_prompt
        pending_prompt = None
        first_line = prompt_text.splitlines()[0] if prompt_text else ""
        send({
            "method": "session/update",
            "params": {
                "update": {
                    "sessionUpdate": "agent_message_chunk",
                    "content": {
                        "type": "text",
                        "text": f"OK({outcome.get('optionId')}): ",
                    },
                }
            },
        })
        send({
            "method": "session/update",
            "params": {
                "update": {
                    "sessionUpdate": "agent_message_chunk",
                    "content": {"type": "text", "text": f"reçu {len(prompt_text)} chars [{first_line}]"},
                }
            },
        })
        send({"id": prompt_id, "result": {"stopReason": "end_turn"}})
