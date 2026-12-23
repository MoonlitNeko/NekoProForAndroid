import base64
import json
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
from main import build_config, parse_subscription

UUID = "11111111-2222-3333-4444-555555555555"
WS = (f"vless://{UUID}@example.com:443?security=tls&type=ws"
      f"&host=example.com&path=%2Fws&sni=example.com#JP-WS")
XH = (f"vless://{UUID}@example.com:443?security=tls&type=xhttp"
      f"&host=example.com&path=%2Fxh&mode=stream-one&alpn=h2#JP-XHTTP")
REALITY = (f"vless://{UUID}@1.2.3.4:443?security=reality&type=tcp"
           f"&pbk=abc&sid=01&flow=xtls-rprx-vision&sni=www.microsoft.com#R")

nodes = parse_subscription("\n".join([WS, XH, REALITY]))
assert [n["label"] for n in nodes] == ["VLESS", "VLESS+XHTTP", "VLESS"], nodes
assert nodes[1]["outbound"]["transport"]["type"] == "xhttp"
assert nodes[1]["outbound"]["transport"]["mode"] == "stream-one"
assert nodes[1]["outbound"]["tls"]["alpn"] == ["h2"]
assert nodes[2]["outbound"]["tls"]["reality"]["public_key"] == "abc"

b64 = base64.b64encode("\n".join([WS, XH]).encode()).decode()
assert len(parse_subscription(b64)) == 2

cfg = build_config(nodes[1])
json.dumps(cfg)
assert cfg["outbounds"][0]["tag"] == "proxy"
assert cfg["route"]["final"] == "proxy"
assert any("qq.com" in (r.get("domain_suffix") or [])
           for r in cfg["route"]["rules"])
print("ok", len(nodes))
