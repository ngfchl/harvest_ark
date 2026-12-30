#!/usr/bin/env python3
"""使用环境变量测试聚合搜索 SSE 端点。"""
import json
import os
import urllib.request

BASE = os.environ.get("HARVEST_BASE_URL")
USERNAME = os.environ.get("HARVEST_USERNAME")
PASSWORD = os.environ.get("HARVEST_PASSWORD")
KEYWORD = os.environ.get("HARVEST_SEARCH_KEY", "阿凡达")
if not BASE or not USERNAME or not PASSWORD:
    raise SystemExit("请设置 HARVEST_BASE_URL、HARVEST_USERNAME 和 HARVEST_PASSWORD")

BASE = BASE.rstrip("/")
login = urllib.request.Request(
    BASE + "/api/token/pair",
    data=json.dumps({"username": USERNAME, "password": PASSWORD}).encode(),
    headers={"Content-Type": "application/json"},
)
token = json.loads(urllib.request.urlopen(login, timeout=10).read())["data"]["access"]
request = urllib.request.Request(
    BASE + "/api/mysite/search",
    data=json.dumps({"key": KEYWORD, "max_count": 5, "sites": []}).encode(),
    headers={
        "Authorization": "Bearer " + token,
        "Accept": "text/event-stream",
        "Cache-Control": "no-cache",
        "Content-Type": "application/json",
    },
)
try:
    response = urllib.request.urlopen(request, timeout=30)
    print("HTTP", response.status)
    count = 0
    for raw in response:
        line = raw.decode("utf-8", "replace").strip()
        if line:
            count += 1
            if count <= 8:
                print(line[:120])
    print("总行数:", count)
except Exception as error:
    print("失败:", type(error).__name__, str(error))
