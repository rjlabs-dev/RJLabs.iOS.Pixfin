"""Minimal Apple Ads Campaign Management API (v5) client.

Credentials come from fastlane/.env (gitignored): ASA_CLIENT_ID, ASA_TEAM_ID, ASA_KEY_ID,
ASA_ORG_ID and ASA_PRIVATE_KEY (the path to the EC private key, kept outside the repo).
Run with: uv run --with pyjwt --with cryptography python <script>
"""
import json
import pathlib
import time
import urllib.error
import urllib.parse
import urllib.request

import jwt

API = "https://api.searchads.apple.com/api/v5"
ENV_FILE = pathlib.Path(__file__).resolve().parents[3] / "fastlane" / ".env"


def load_env(path=ENV_FILE):
    env = {}
    for line in open(path):
        line = line.strip()
        if line.startswith("ASA_") and "=" in line:
            key, value = line.split("=", 1)
            env[key] = value.strip().strip('"')
    return env


def _request(url, data=None, headers=None, method=None):
    request = urllib.request.Request(url, data=data, headers=headers or {}, method=method)
    try:
        with urllib.request.urlopen(request, timeout=60) as response:
            return response.status, json.load(response)
    except urllib.error.HTTPError as error:
        return error.code, error.read().decode()[:1500]


class Client:
    def __init__(self, env=None):
        self.env = env or load_env()
        now = int(time.time())
        secret = jwt.encode(
            {"sub": self.env["ASA_CLIENT_ID"], "iss": self.env["ASA_TEAM_ID"],
             "aud": "https://appleid.apple.com", "iat": now, "exp": now + 3600},
            open(self.env["ASA_PRIVATE_KEY"]).read(), algorithm="ES256",
            headers={"kid": self.env["ASA_KEY_ID"]})
        status, token = _request(
            "https://appleid.apple.com/auth/oauth2/token",
            urllib.parse.urlencode({"grant_type": "client_credentials", "client_id": self.env["ASA_CLIENT_ID"],
                                    "client_secret": secret, "scope": "searchadsorg"}).encode(),
            {"Content-Type": "application/x-www-form-urlencoded"})
        if status != 200:
            raise RuntimeError(f"Apple Ads sign-in failed ({status}): {token}")
        self.headers = {"Authorization": f"Bearer {token['access_token']}",
                        "X-AP-Context": f"orgId={self.env['ASA_ORG_ID']}",
                        "Content-Type": "application/json"}

    def call(self, path, body=None, method=None):
        data = None if body is None else json.dumps(body).encode()
        return _request(API + path, data, self.headers, method)

    def get(self, path):
        status, result = self.call(path)
        if status != 200:
            raise RuntimeError(f"GET {path} failed ({status}): {result}")
        return result["data"]
