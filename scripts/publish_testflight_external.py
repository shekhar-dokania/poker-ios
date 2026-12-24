#!/usr/bin/env python3
"""Attach a TestFlight build to the external beta group and submit for Beta App Review.

Uses stdlib Python + `openssl` (ES256 JWT signing) with zero third-party packages.
Reads ASC_KEY_ID, ASC_ISSUER_ID, and ASC_KEY_PATH from the environment or
~/.appstoreconnect/clubpoker_asc.env. Never prints private keys or JWTs.
"""

from __future__ import annotations

import argparse
import base64
import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

ASC_BASE = "https://api.appstoreconnect.apple.com"
DEFAULT_APP_ID = "6846965652"
DEFAULT_EXTERNAL_GROUP_ID = "ffa16ea2-748b-4bb8-a93d-99f396a22174"
DEFAULT_ENV_FILE = Path.home() / ".appstoreconnect" / "clubpoker_asc.env"
ALREADY_SUBMITTED_STATES = {"WAITING_FOR_REVIEW", "IN_REVIEW", "APPROVED"}


def load_asc_env(env_file: Path) -> tuple[str, str, str]:
    if env_file.is_file():
        for raw_line in env_file.read_text(encoding="utf-8").splitlines():
            line = raw_line.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            key, val = line.split("=", 1)
            key = key.strip()
            val = val.strip().strip('"').strip("'")
            if key in {"ASC_KEY_ID", "ASC_ISSUER_ID", "ASC_KEY_PATH"} and not os.environ.get(key):
                os.environ[key] = val

    key_id = os.environ.get("ASC_KEY_ID", "").strip()
    issuer_id = os.environ.get("ASC_ISSUER_ID", "").strip()
    key_path = os.path.expanduser(os.environ.get("ASC_KEY_PATH", "").strip())
    missing = [
        name
        for name, val in (
            ("ASC_KEY_ID", key_id),
            ("ASC_ISSUER_ID", issuer_id),
            ("ASC_KEY_PATH", key_path),
        )
        if not val
    ]
    if missing:
        raise RuntimeError(f"Missing App Store Connect env var(s): {', '.join(missing)}")
    if not Path(key_path).is_file():
        raise RuntimeError(f"ASC private key file not found at: {key_path}")
    return key_id, issuer_id, key_path


def b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def _read_der_length(buf: bytes, idx: int) -> tuple[int, int]:
    first = buf[idx]
    idx += 1
    if first < 0x80:
        return first, idx
    num_bytes = first & 0x7F
    if num_bytes == 0 or idx + num_bytes > len(buf):
        raise ValueError("Invalid DER length")
    length = int.from_bytes(buf[idx : idx + num_bytes], "big")
    return length, idx + num_bytes


def der_ecdsa_sig_to_raw_rs(der: bytes, coord_size: int = 32) -> bytes:
    idx = 0
    if len(der) < 8 or der[idx] != 0x30:
        raise ValueError("Invalid DER ECDSA signature: missing SEQUENCE tag")
    seq_len, idx = _read_der_length(der, idx + 1)
    if idx + seq_len > len(der):
        raise ValueError("Invalid DER ECDSA signature: truncated SEQUENCE")

    coords = []
    for _ in range(2):
        if idx >= len(der) or der[idx] != 0x02:
            raise ValueError("Invalid DER ECDSA signature: missing INTEGER tag")
        int_len, idx = _read_der_length(der, idx + 1)
        if idx + int_len > len(der):
            raise ValueError("Invalid DER ECDSA signature: truncated INTEGER")
        raw_int = der[idx : idx + int_len]
        idx += int_len
        while len(raw_int) > coord_size and raw_int[0] == 0:
            raw_int = raw_int[1:]
        if len(raw_int) > coord_size:
            raise ValueError(f"ECDSA coordinate exceeds {coord_size} bytes")
        coords.append(raw_int.rjust(coord_size, b"\x00"))
    return coords[0] + coords[1]


def mint_asc_jwt(key_id: str, issuer_id: str, key_path: str) -> str:
    now = int(time.time())
    header = {"alg": "ES256", "kid": key_id, "typ": "JWT"}
    payload = {
        "iss": issuer_id,
        "iat": now - 10,
        "exp": now + 600,
        "aud": "appstoreconnect-v1",
    }
    signing_input = (
        f"{b64url(json.dumps(header, separators=(',', ':')).encode('utf-8'))}."
        f"{b64url(json.dumps(payload, separators=(',', ':')).encode('utf-8'))}"
    )
    proc = subprocess.run(
        ["openssl", "dgst", "-sha256", "-sign", key_path],
        input=signing_input.encode("ascii"),
        capture_output=True,
        check=False,
    )
    if proc.returncode != 0:
        err = proc.stderr.decode("utf-8", errors="replace").strip()
        raise RuntimeError(f"openssl ES256 signing failed: {err}")
    raw_sig = der_ecdsa_sig_to_raw_rs(proc.stdout, coord_size=32)
    return f"{signing_input}.{b64url(raw_sig)}"


def asc_request(
    method: str,
    path_or_url: str,
    token: str,
    body: dict | None = None,
) -> tuple[int, dict]:
    url = path_or_url if path_or_url.startswith("http") else f"{ASC_BASE}{path_or_url}"
    data = None
    headers = {
        "Authorization": f"Bearer {token}",
        "Accept": "application/json",
    }
    if body is not None:
        data = json.dumps(body).encode("utf-8")
        headers["Content-Type"] = "application/json"

    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            raw = resp.read().decode("utf-8")
            return resp.status, json.loads(raw) if raw.strip() else {}
    except urllib.error.HTTPError as exc:
        raw = exc.read().decode("utf-8", errors="replace")
        try:
            parsed = json.loads(raw) if raw.strip() else {}
        except json.JSONDecodeError:
            parsed = {"raw_error": raw[:500]}
        return exc.code, parsed


def extract_build_states(build_data: dict, included: list[dict]) -> dict[str, str]:
    attrs = build_data.get("attributes") or {}
    rels = build_data.get("relationships") or {}
    included_map = {(item.get("type"), item.get("id")): item for item in included}

    beta_detail_ref = (rels.get("buildBetaDetail") or {}).get("data") or {}
    beta_detail = included_map.get((beta_detail_ref.get("type"), beta_detail_ref.get("id"))) or {}
    beta_attrs = beta_detail.get("attributes") or {}

    review_ref = (rels.get("betaAppReviewSubmission") or {}).get("data") or {}
    review = included_map.get((review_ref.get("type"), review_ref.get("id"))) or {}
    review_attrs = review.get("attributes") or {}

    return {
        "build_id": str(build_data.get("id") or ""),
        "version": str(attrs.get("version") or ""),
        "processingState": str(attrs.get("processingState") or "UNKNOWN"),
        "internalBuildState": str(beta_attrs.get("internalBuildState") or "UNKNOWN"),
        "externalBuildState": str(beta_attrs.get("externalBuildState") or "UNKNOWN"),
        "betaReviewState": str(review_attrs.get("betaReviewState") or "NOT_SUBMITTED"),
    }


def error_summary(payload: dict) -> str:
    errs = payload.get("errors")
    if isinstance(errs, list) and errs:
        parts = []
        for e in errs:
            code = e.get("code", "")
            title = e.get("title", "")
            detail = e.get("detail", "")
            parts.append(f"{code}: {title} ({detail})".strip())
        return "; ".join(parts)
    return str(payload.get("raw_error") or payload)


def wait_for_valid_build(
    app_id: str,
    build_number: str | None,
    key_id: str,
    issuer_id: str,
    key_path: str,
    wait_seconds: int,
    poll_interval: int = 15,
) -> tuple[dict, list[dict]]:
    deadline = time.monotonic() + max(0, wait_seconds)
    attempt = 0
    while True:
        attempt += 1
        token = mint_asc_jwt(key_id, issuer_id, key_path)
        params = {
            "filter[app]": app_id,
            "sort": "-uploadedDate",
            "limit": "5",
            "include": "buildBetaDetail,betaAppReviewSubmission",
        }
        if build_number:
            params["filter[version]"] = str(build_number)
        query = urllib.parse.urlencode(params)
        status, payload = asc_request("GET", f"/v1/builds?{query}", token)
        if status != 200:
            raise RuntimeError(f"GET /v1/builds failed (HTTP {status}): {error_summary(payload)}")

        items = payload.get("data") or []
        included = payload.get("included") or []
        if items:
            target = items[0]
            states = extract_build_states(target, included)
            proc = states["processingState"]
            print(
                f"[poll {attempt}] build={states['version']} ({states['build_id']}) "
                f"processingState={proc} internal={states['internalBuildState']} "
                f"external={states['externalBuildState']} review={states['betaReviewState']}",
                flush=True,
            )
            if proc == "VALID":
                return target, included
            if proc in {"FAILED", "INVALID"}:
                raise RuntimeError(
                    f"Build {states['version']} ({states['build_id']}) entered terminal state: {proc}"
                )
        else:
            label = f"version={build_number}" if build_number else "latest"
            print(f"[poll {attempt}] Build ({label}) not yet visible in App Store Connect...", flush=True)

        if time.monotonic() >= deadline:
            raise RuntimeError(
                f"Timed out after {wait_seconds}s waiting for build to reach processingState=VALID."
            )
        time.sleep(poll_interval)


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Attach a TestFlight build to the external beta group and submit for Beta App Review."
    )
    parser.add_argument("--app-id", default=DEFAULT_APP_ID, help="App Store Connect app ID")
    parser.add_argument("--group-id", default=DEFAULT_EXTERNAL_GROUP_ID, help="External TestFlight betaGroup ID")
    parser.add_argument("--build-number", default=None, help="Specific CFBundleVersion build number (default: latest)")
    parser.add_argument("--wait-seconds", type=int, default=600, help="Max seconds to wait for VALID state")
    args = parser.parse_args()

    key_id, issuer_id, key_path = load_asc_env(DEFAULT_ENV_FILE)
    build_data, included = wait_for_valid_build(
        app_id=args.app_id,
        build_number=args.build_number,
        key_id=key_id,
        issuer_id=issuer_id,
        key_path=key_path,
        wait_seconds=args.wait_seconds,
    )
    states = extract_build_states(build_data, included)
    build_id = states["build_id"]
    token = mint_asc_jwt(key_id, issuer_id, key_path)

    # 1. Attach to external beta group
    attach_status, attach_payload = asc_request(
        "POST",
        f"/v1/betaGroups/{args.group_id}/relationships/builds",
        token,
        body={"data": [{"type": "builds", "id": build_id}]},
    )
    if attach_status in {200, 204}:
        print(f"==> Attached build {states['version']} ({build_id}) to external beta group {args.group_id}.")
    elif attach_status == 409:
        print(f"==> Build {states['version']} ({build_id}) is already attached to external beta group {args.group_id}.")
    else:
        raise RuntimeError(
            f"Failed to attach build {build_id} to betaGroup {args.group_id} "
            f"(HTTP {attach_status}): {error_summary(attach_payload)}"
        )

    # 2. Submit for Beta App Review (idempotent)
    if states["betaReviewState"] in ALREADY_SUBMITTED_STATES:
        print(f"==> Beta App Review already in state: {states['betaReviewState']}.")
    else:
        rev_status, rev_payload = asc_request(
            "POST",
            "/v1/betaAppReviewSubmissions",
            token,
            body={
                "data": {
                    "type": "betaAppReviewSubmissions",
                    "relationships": {
                        "build": {
                            "data": {"type": "builds", "id": build_id},
                        }
                    },
                }
            },
        )
        if rev_status in {200, 201, 204}:
            print(f"==> Submitted build {states['version']} ({build_id}) for Beta App Review.")
        elif rev_status == 409:
            print(f"==> Beta App Review submission already exists for build {states['version']} ({build_id}).")
        else:
            raise RuntimeError(
                f"Failed to submit build {build_id} for Beta App Review "
                f"(HTTP {rev_status}): {error_summary(rev_payload)}"
            )

    # 3. Re-fetch final state
    final_status, final_payload = asc_request(
        "GET",
        f"/v1/builds/{build_id}?include=buildBetaDetail,betaAppReviewSubmission",
        token,
    )
    if final_status == 200 and final_payload.get("data"):
        final_states = extract_build_states(final_payload["data"], final_payload.get("included") or [])
    else:
        final_states = states

    print("==> Final TestFlight External Status:")
    print(f"    build_id           : {final_states['build_id']}")
    print(f"    version            : {final_states['version']}")
    print(f"    processingState    : {final_states['processingState']}")
    print(f"    internalBuildState : {final_states['internalBuildState']}")
    print(f"    externalBuildState : {final_states['externalBuildState']}")
    print(f"    betaReviewState    : {final_states['betaReviewState']}")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        raise SystemExit(1)
