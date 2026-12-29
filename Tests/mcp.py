#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
"""Exercise the packaged stdio server without connecting to a GUI."""
import json
import subprocess
import sys

binary = sys.argv[1]
requests = [
    {"id":1,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{}}},
    {"method":"notifications/initialized"},
    {"id":"list","method":"tools/list"},
    {"id":3,"method":"tools/call","params":{"name":"not_a_tool"}},
    {"id":4,"method":"ping"},
    {"id":5,"method":"resources/list"},
]
wire = "".join(json.dumps(dict(row,jsonrpc="2.0"))+"\n" for row in requests)
result = subprocess.run([binary,"--mcp"],text=True,input=wire,capture_output=True,timeout=10,check=True)
rows = [json.loads(line) for line in result.stdout.splitlines()]
assert [r["id"] for r in rows] == [1,"list",3,4,5]
assert all(r["jsonrpc"]=="2.0" for r in rows)
assert rows[0]["result"]["protocolVersion"]=="2025-11-25"
tools = {t["name"]:t["inputSchema"] for t in rows[1]["result"]["tools"]}
assert set(tools) == {"list_speakers","set_speakers","list_sources","set_mac","set_offset",
                      "get_status","start","stop","load_preset"}
assert tools["set_speakers"]["properties"]["ids"]["uniqueItems"] is True
assert tools["set_offset"]["properties"]["ms"]["minimum"] == -1500
assert rows[2]["error"]["code"] == -32602
assert rows[3]["result"] == {}
assert rows[4]["error"]["code"] == -32601
print("PASS  MCP stdio lifecycle, tools, schemas, notifications and errors")
