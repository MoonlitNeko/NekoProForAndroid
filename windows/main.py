#!/usr/bin/env python3
"""NekoPro for Windows 1.0.0

轻量 GUI + sing-box-lx 内核。导入订阅、选节点、启停代理、系统代理开关、日志。
第一版只有系统代理（mixed 入站 127.0.0.1:2080），没有 TUN。
"""
import base64
import json
import os
import subprocess
import sys
import threading
import urllib.parse
import urllib.request

APP_NAME = "NekoPro"
VERSION = "1.0.0"
MIXED_PORT = 2080

TENCENT_DOMAINS = [
    "qq.com", "tencent.com", "wechat.com", "weixin.com", "qcloud.com",
    "tencentcloud.com", "tencent-cloud.com", "myqcloud.com", "gtimg.com",
    "qpic.cn", "qlogo.cn", "idqqimg.com", "tenpay.com", "qqmail.com",
    "weiyun.com", "myapp.com", "smtcdns.net", "qq.cn", "tencentvideo.com",
    "qcloudcdn.com", "tencentsuite.com", "wechatpay.com", "tenpay.cn",
    "qqmusic.com", "tencentmusic.com", "kugou.com", "kuwo.cn", "douyu.com",
    "huya.com", "sogou.com",
]


def app_dir():
    if getattr(sys, "frozen", False):
        return os.path.dirname(sys.executable)
    return os.path.dirname(os.path.abspath(__file__))


def data_dir():
    base = os.environ.get("APPDATA") or app_dir()
    path = os.path.join(base, "NekoPro")
    os.makedirs(path, exist_ok=True)
    return path


# ---------- 订阅解析 ----------

def _b64decode(text):
    text = text.strip().replace("-", "+").replace("_", "/")
    text += "=" * (-len(text) % 4)
    return base64.b64decode(text).decode("utf-8", "ignore")


def parse_subscription(raw):
    """返回节点 dict 列表。支持 base64/明文链接列表和 sing-box JSON。"""
    raw = raw.strip()
    if not raw:
        return []
    if raw.startswith("{"):
        try:
            cfg = json.loads(raw)
            nodes = []
            for ob in cfg.get("outbounds", []):
                if ob.get("type") in ("direct", "block", "dns", "selector", "urltest"):
                    continue
                nodes.append({"name": ob.get("tag", ob.get("type", "node")),
                              "label": label_of_outbound(ob),
                              "server": ob.get("server", ""),
                              "outbound": ob})
            if nodes:
                return nodes
        except Exception:
            pass
    text = raw
    if "://" not in raw[:200]:
        try:
            text = _b64decode(raw)
        except Exception:
            text = raw
    nodes = []
    for line in text.splitlines():
        line = line.strip()
        if not line or "://" not in line:
            continue
        node = parse_link(line)
        if node:
            nodes.append(node)
    return nodes


def label_of_outbound(ob):
    t = (ob.get("type") or "").upper()
    transport = (ob.get("transport") or {}).get("type", "")
    if t == "VLESS" and transport in ("xhttp", "splithttp"):
        return "VLESS+XHTTP"
    return t or "NODE"


def _tls_block(params, host):
    security = params.get("security", [""])[0]
    if security not in ("tls", "reality"):
        return None
    tls = {"enabled": True,
           "server_name": params.get("sni", [host])[0] or host}
    alpn = params.get("alpn", [""])[0]
    if alpn:
        tls["alpn"] = [a for a in urllib.parse.unquote(alpn).split(",") if a]
    if params.get("fp", [""])[0]:
        tls["utls"] = {"enabled": True, "fingerprint": params["fp"][0]}
    if params.get("allowInsecure", [""])[0] in ("1", "true"):
        tls["insecure"] = True
    if security == "reality":
        tls["reality"] = {"enabled": True,
                          "public_key": params.get("pbk", [""])[0],
                          "short_id": params.get("sid", [""])[0]}
    return tls


def _transport_block(params, host):
    net = params.get("type", ["tcp"])[0]
    if net == "ws":
        tr = {"type": "ws", "path": urllib.parse.unquote(params.get("path", ["/"])[0])}
        h = params.get("host", [""])[0]
        if h:
            tr["headers"] = {"Host": h}
        return tr
    if net in ("xhttp", "splithttp"):
        tr = {"type": "xhttp",
              "path": urllib.parse.unquote(params.get("path", ["/"])[0])}
        h = params.get("host", [""])[0]
        if h:
            tr["host"] = h
        mode = params.get("mode", [""])[0]
        if mode:
            tr["mode"] = mode
        extra = params.get("extra", [""])[0]
        if extra:
            try:
                tr["extra"] = json.loads(urllib.parse.unquote(extra))
            except Exception:
                pass
        return tr
    if net == "grpc":
        return {"type": "grpc",
                "service_name": params.get("serviceName", [""])[0]}
    if net in ("http", "h2"):
        tr = {"type": "http", "path": urllib.parse.unquote(params.get("path", ["/"])[0])}
        h = params.get("host", [""])[0]
        if h:
            tr["host"] = [h]
        return tr
    return None


def parse_link(link):
    try:
        scheme = link.split("://", 1)[0].lower()
        if scheme == "vmess":
            data = json.loads(_b64decode(link[8:]))
            params = {k: [str(v)] for k, v in {
                "type": data.get("net", "tcp"), "host": data.get("host", ""),
                "path": data.get("path", "/"), "sni": data.get("sni", ""),
                "security": "tls" if data.get("tls") == "tls" else "",
            }.items()}
            ob = {"type": "vmess", "server": data["add"],
                  "server_port": int(data["port"]), "uuid": data["id"],
                  "security": data.get("scy", "auto"),
                  "alter_id": int(data.get("aid", 0))}
            tls = _tls_block(params, data["add"])
            if tls:
                ob["tls"] = tls
            tr = _transport_block(params, data["add"])
            if tr:
                ob["transport"] = tr
            return {"name": data.get("ps", "VMess"), "label": "VMESS",
                    "server": data["add"], "outbound": ob}

        url = urllib.parse.urlparse(link)
        params = urllib.parse.parse_qs(url.query)
        name = urllib.parse.unquote(url.fragment) or (url.hostname or scheme)
        host = url.hostname or ""
        port = url.port or 443
        user = urllib.parse.unquote(url.username or "")

        if scheme == "vless":
            ob = {"type": "vless", "server": host, "server_port": port,
                  "uuid": user}
            flow = params.get("flow", [""])[0]
            if flow:
                ob["flow"] = flow
            tls = _tls_block(params, host)
            if tls:
                ob["tls"] = tls
            tr = _transport_block(params, host)
            if tr:
                ob["transport"] = tr
            label = "VLESS+XHTTP" if (tr and tr["type"] == "xhttp") else "VLESS"
            return {"name": name, "label": label, "server": host, "outbound": ob}

        if scheme == "trojan":
            ob = {"type": "trojan", "server": host, "server_port": port,
                  "password": user}
            tls = _tls_block({**params, "security": ["tls"]}, host)
            if tls:
                ob["tls"] = tls
            tr = _transport_block(params, host)
            if tr:
                ob["transport"] = tr
            return {"name": name, "label": "TROJAN", "server": host, "outbound": ob}

        if scheme in ("hysteria2", "hy2"):
            ob = {"type": "hysteria2", "server": host, "server_port": port,
                  "password": user,
                  "tls": {"enabled": True,
                          "server_name": params.get("sni", [host])[0] or host}}
            if params.get("insecure", [""])[0] in ("1", "true"):
                ob["tls"]["insecure"] = True
            return {"name": name, "label": "HYSTERIA2", "server": host, "outbound": ob}

        if scheme == "tuic":
            password = urllib.parse.unquote(url.password or "")
            ob = {"type": "tuic", "server": host, "server_port": port,
                  "uuid": user, "password": password,
                  "tls": {"enabled": True,
                          "server_name": params.get("sni", [host])[0] or host}}
            return {"name": name, "label": "TUIC", "server": host, "outbound": ob}

        if scheme == "ss":
            rest = link[5:].split("#", 1)[0]
            if "@" in rest:
                cred, server = rest.rsplit("@", 1)
                try:
                    cred = _b64decode(cred)
                except Exception:
                    cred = urllib.parse.unquote(cred)
            else:
                decoded = _b64decode(rest)
                cred, server = decoded.rsplit("@", 1)
            method, password = cred.split(":", 1)
            shost, sport = server.rsplit(":", 1)
            ob = {"type": "shadowsocks", "server": shost,
                  "server_port": int(sport), "method": method,
                  "password": password}
            return {"name": name, "label": "SS", "server": shost, "outbound": ob}
    except Exception:
        return None
    return None


# ---------- 配置生成 ----------

def build_config(node):
    outbound = dict(node["outbound"])
    outbound["tag"] = "proxy"
    return {
        "log": {"level": "info", "timestamp": True},
        "dns": {
            "servers": [
                {"type": "https", "tag": "remote", "server": "dns.google",
                 "detour": "proxy"},
                {"type": "udp", "tag": "local", "server": "223.5.5.5"},
            ],
            "rules": [
                {"rule_set": ["geosite-cn"], "server": "local"},
                {"domain_suffix": TENCENT_DOMAINS, "server": "local"},
            ],
            "final": "remote",
        },
        "inbounds": [
            {"type": "mixed", "tag": "mixed-in", "listen": "127.0.0.1",
             "listen_port": MIXED_PORT},
        ],
        "outbounds": [
            outbound,
            {"type": "direct", "tag": "direct"},
        ],
        "route": {
            "rules": [
                {"action": "sniff"},
                {"protocol": "dns", "action": "hijack-dns"},
                {"ip_is_private": True, "outbound": "direct"},
                {"domain_suffix": TENCENT_DOMAINS, "outbound": "direct"},
                {"rule_set": ["geosite-cn", "geoip-cn"], "outbound": "direct"},
            ],
            "rule_set": [
                {"type": "remote", "tag": "geosite-cn", "format": "binary",
                 "url": "https://raw.githubusercontent.com/SagerNet/sing-geosite/rule-set/geosite-cn.srs",
                 "download_detour": "proxy"},
                {"type": "remote", "tag": "geoip-cn", "format": "binary",
                 "url": "https://raw.githubusercontent.com/SagerNet/sing-geoip/rule-set/geoip-cn.srs",
                 "download_detour": "proxy"},
            ],
            "final": "proxy",
            "auto_detect_interface": True,
        },
    }


# ---------- 系统代理（Windows 注册表） ----------

def set_system_proxy(enabled):
    if sys.platform != "win32":
        return False
    import winreg
    key = winreg.OpenKey(
        winreg.HKEY_CURRENT_USER,
        r"Software\Microsoft\Windows\CurrentVersion\Internet Settings",
        0, winreg.KEY_SET_VALUE)
    winreg.SetValueEx(key, "ProxyEnable", 0, winreg.REG_DWORD,
                      1 if enabled else 0)
    if enabled:
        winreg.SetValueEx(key, "ProxyServer", 0, winreg.REG_SZ,
                          f"127.0.0.1:{MIXED_PORT}")
        winreg.SetValueEx(key, "ProxyOverride", 0, winreg.REG_SZ,
                          "localhost;127.*;10.*;172.16.*;172.17.*;172.18.*;"
                          "172.19.*;172.2*;172.30.*;172.31.*;192.168.*;<local>")
    winreg.CloseKey(key)
    return True


# ---------- GUI ----------

def main():
    import tkinter as tk
    from tkinter import messagebox, ttk

    state = {"nodes": [], "proc": None}
    settings_path = os.path.join(data_dir(), "settings.json")
    settings = {}
    if os.path.exists(settings_path):
        try:
            with open(settings_path, encoding="utf-8") as f:
                settings = json.load(f)
        except Exception:
            settings = {}

    root = tk.Tk()
    root.title(f"{APP_NAME} {VERSION}")
    root.geometry("760x560")

    def log(msg):
        log_box.insert("end", msg.rstrip() + "\n")
        log_box.see("end")

    def save_settings():
        settings["subscription"] = sub_var.get().strip()
        settings["system_proxy"] = proxy_var.get()
        try:
            with open(settings_path, "w", encoding="utf-8") as f:
                json.dump(settings, f, ensure_ascii=False)
        except Exception:
            pass

    top = ttk.Frame(root, padding=8)
    top.pack(fill="x")
    ttk.Label(top, text="订阅链接").pack(side="left")
    sub_var = tk.StringVar(value=settings.get("subscription", ""))
    ttk.Entry(top, textvariable=sub_var).pack(side="left", fill="x",
                                              expand=True, padx=6)

    def do_import():
        url = sub_var.get().strip()
        if not url:
            messagebox.showwarning(APP_NAME, "先填订阅链接")
            return
        save_settings()
        log(f"正在拉取订阅…")

        def work():
            try:
                if url.startswith("http"):
                    req = urllib.request.Request(
                        url, headers={"User-Agent": "NekoPro/1.0.0"})
                    raw = urllib.request.urlopen(req, timeout=30).read().decode(
                        "utf-8", "ignore")
                else:
                    raw = url
                nodes = parse_subscription(raw)
                root.after(0, lambda: show_nodes(nodes))
            except Exception as e:
                root.after(0, lambda: log(f"订阅拉取失败：{e}"))

        threading.Thread(target=work, daemon=True).start()

    def show_nodes(nodes):
        state["nodes"] = nodes
        tree.delete(*tree.get_children())
        for i, n in enumerate(nodes):
            tree.insert("", "end", iid=str(i),
                        values=(n["name"], n["label"], n["server"]))
        log(f"导入完成，共 {len(nodes)} 个节点")
        if nodes:
            tree.selection_set("0")

    ttk.Button(top, text="导入订阅", command=do_import).pack(side="left")

    tree = ttk.Treeview(root, columns=("name", "label", "server"),
                        show="headings", height=12)
    tree.heading("name", text="节点")
    tree.heading("label", text="协议")
    tree.heading("server", text="服务器")
    tree.column("name", width=380)
    tree.column("label", width=130)
    tree.column("server", width=220)
    tree.pack(fill="both", expand=True, padx=8)

    bar = ttk.Frame(root, padding=8)
    bar.pack(fill="x")
    status_var = tk.StringVar(value="未启动")
    ttk.Label(bar, textvariable=status_var).pack(side="left")
    proxy_var = tk.BooleanVar(value=settings.get("system_proxy", True))
    ttk.Checkbutton(bar, text="系统代理", variable=proxy_var).pack(
        side="right", padx=6)

    def core_path():
        for cand in (os.path.join(app_dir(), "sing-box.exe"),
                     os.path.join(app_dir(), "core", "sing-box.exe")):
            if os.path.exists(cand):
                return cand
        return None

    def do_start():
        sel = tree.selection()
        if not sel:
            messagebox.showwarning(APP_NAME, "先导入订阅并选中一个节点")
            return
        node = state["nodes"][int(sel[0])]
        core = core_path()
        if not core:
            messagebox.showerror(APP_NAME, "找不到 sing-box.exe 内核，"
                                          "请确认它和 NekoPro.exe 在同一目录")
            return
        cfg_path = os.path.join(data_dir(), "config.json")
        with open(cfg_path, "w", encoding="utf-8") as f:
            json.dump(build_config(node), f, ensure_ascii=False, indent=2)
        check = subprocess.run([core, "check", "-c", cfg_path],
                               capture_output=True, text=True)
        if check.returncode != 0:
            log("配置检查失败：\n" + (check.stderr or check.stdout))
            return
        do_stop(silent=True)
        flags = 0x08000000 if sys.platform == "win32" else 0
        proc = subprocess.Popen(
            [core, "run", "-c", cfg_path], stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT, text=True, creationflags=flags)
        state["proc"] = proc
        if proxy_var.get():
            set_system_proxy(True)
        save_settings()
        status_var.set(f"运行中：{node['name']}（127.0.0.1:{MIXED_PORT}）")
        log(f"已启动：{node['name']} [{node['label']}]")

        def pump():
            for line in proc.stdout:
                root.after(0, lambda l=line: log(l))
            root.after(0, lambda: status_var.set("未启动"))

        threading.Thread(target=pump, daemon=True).start()

    def do_stop(silent=False):
        proc = state.get("proc")
        if proc and proc.poll() is None:
            proc.terminate()
            try:
                proc.wait(timeout=5)
            except Exception:
                proc.kill()
        state["proc"] = None
        set_system_proxy(False)
        status_var.set("未启动")
        if not silent:
            log("已停止，系统代理已关闭")

    ttk.Button(bar, text="启动", command=do_start).pack(side="right")
    ttk.Button(bar, text="停止", command=lambda: do_stop()).pack(
        side="right", padx=6)

    log_box = tk.Text(root, height=10)
    log_box.pack(fill="both", expand=True, padx=8, pady=(0, 8))
    log(f"{APP_NAME} {VERSION}，内核 sing-box-lx。"
        f"第一版只有系统代理，没有 TUN。")

    def on_close():
        do_stop(silent=True)
        root.destroy()

    root.protocol("WM_DELETE_WINDOW", on_close)
    if sub_var.get().strip():
        do_import()
    root.mainloop()


if __name__ == "__main__":
    main()
