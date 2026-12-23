#!/usr/bin/env python3
"""Scan user-visible copy for prohibited real-money / gambling compliance terms.

Stdlib-only linter supporting --repo ios|android|backend, --root <path>, and --self-test.
Skip any line containing `compliance-allow:`.
"""

from __future__ import annotations

import argparse
import os
import re
import sys
import tempfile
from dataclasses import dataclass
from pathlib import Path
from typing import Iterable, List, Sequence, Tuple
import xml.etree.ElementTree as ET

ALLOW_MARKER = "compliance-allow:"

BLOCKED_WORD_TERMS: Tuple[str, ...] = (
    "rake",
    "real money",
    "real-money",
    "cashout",
    "cash out",
    "cash-out",
    "agent",
    "union",
    "withdraw",
    "withdrawal",
    "deposit",
    "payout",
    "settlement",
    "debt",
    "owe",
    "owes",
    "owed",
    "upi",
    "inr",
    "usd",
)

BLOCKED_CURRENCY_SYMBOLS: Tuple[str, ...] = ("₹", "$", "€", "£")

BLOCKED_WORD_PATTERNS: List[Tuple[str, re.Pattern[str]]] = [
    (term, re.compile(r"\b" + re.escape(term) + r"\b", re.IGNORECASE))
    for term in BLOCKED_WORD_TERMS
]

# User-visible SwiftUI string literal calls and labeled arguments.
IOS_UI_CALL_RE = re.compile(
    r"""(?:\b(?:Text|Label|Button|navigationTitle|Section|alert)\s*\(\s*(?:verbatim\s*:\s*)?|\b(?:message|title|subtitle)\s*:\s*)"((?:\\.|[^"\\])*)" """,
    re.VERBOSE,
)

# Localizable.strings entry: "key" = "value";
LOCALIZABLE_LINE_RE = re.compile(
    r"""^\s*"(?:\\.|[^"\\])*"\s*=\s*"((?:\\.|[^"\\])*)"\s*;"""
)

# Android Compose/Kotlin UI string literals (best-effort user-facing calls/args).
ANDROID_UI_CALL_RE = re.compile(
    r"""(?:\bText\s*\(\s*(?:text\s*=\s*)?|\b(?:title|subtitle|message|label|contentDescription|placeholder)\s*=\s*)"((?:\\.|[^"\\])*)" """ ,
    re.VERBOSE,
)

# Rust string literals for backend API messages / user-visible error strings.
RUST_STRING_RE = re.compile(r'"((?:\\.|[^"\\])*)"')


@dataclass(frozen=True)
class Finding:
    path: Path
    line: int
    term: str
    snippet: str


def strip_swift_interpolations(raw: str) -> str:
    """Remove Swift `\\(...)` interpolation expressions so identifiers do not false-positive."""
    out: List[str] = []
    i = 0
    n = len(raw)
    while i < n:
        if raw[i] == "\\" and i + 1 < n and raw[i + 1] == "(":
            depth = 1
            i += 2
            while i < n and depth > 0:
                ch = raw[i]
                if ch == "\\":
                    i += 2
                    continue
                if ch == "(":
                    depth += 1
                elif ch == ")":
                    depth -= 1
                i += 1
            out.append(" ")
        else:
            out.append(raw[i])
            i += 1
    return "".join(out)


def unescape_basic(raw: str) -> str:
    return (
        raw.replace(r"\"", '"')
        .replace(r"\'", "'")
        .replace(r"\n", " ")
        .replace(r"\t", " ")
    )


def find_blocked_terms(text: str) -> List[str]:
    hits: List[str] = []
    for term, pattern in BLOCKED_WORD_PATTERNS:
        if pattern.search(text):
            hits.append(term)
    for sym in BLOCKED_CURRENCY_SYMBOLS:
        if sym in text:
            hits.append(sym)
    return hits


def _line_number_at(content: str, offset: int) -> int:
    return content.count("\n", 0, offset) + 1


def _line_text(lines: Sequence[str], line_no: int) -> str:
    if 1 <= line_no <= len(lines):
        return lines[line_no - 1]
    return ""


def _is_swift_comment_line(line: str) -> bool:
    stripped = line.lstrip()
    return stripped.startswith("//") or stripped.startswith("/*") or stripped.startswith("*")


def _scan_swift_file(path: Path) -> List[Finding]:
    findings: List[Finding] = []
    content = path.read_text(encoding="utf-8", errors="replace")
    lines = content.splitlines()
    for match in IOS_UI_CALL_RE.finditer(content):
        line_no = _line_number_at(content, match.start())
        line_str = _line_text(lines, line_no)
        if ALLOW_MARKER in line_str:
            continue
        if _is_swift_comment_line(line_str):
            continue
        # Also guard against inline `//` comment preceding the match on the same line.
        match_col = match.start() - (content.rfind("\n", 0, match.start()) + 1)
        prefix = line_str[:match_col]
        if "//" in prefix and '"' not in prefix[prefix.index("//"):]:
            continue
        literal = unescape_basic(strip_swift_interpolations(match.group(1)))
        for term in find_blocked_terms(literal):
            findings.append(Finding(path=path, line=line_no, term=term, snippet=line_str.strip()))
    return findings


def _scan_localizable_strings(path: Path) -> List[Finding]:
    findings: List[Finding] = []
    lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
    for idx, line_str in enumerate(lines, start=1):
        if ALLOW_MARKER in line_str or _is_swift_comment_line(line_str):
            continue
        match = LOCALIZABLE_LINE_RE.match(line_str)
        if not match:
            continue
        value = unescape_basic(match.group(1))
        for term in find_blocked_terms(value):
            findings.append(Finding(path=path, line=idx, term=term, snippet=line_str.strip()))
    return findings


def scan_ios(root: Path) -> List[Finding]:
    findings: List[Finding] = []
    app_dir = root / "Sources" / "ClubPokerApp"
    if app_dir.is_dir():
        for swift_file in sorted(app_dir.rglob("*.swift")):
            findings.extend(_scan_swift_file(swift_file))
    # Scan any Localizable.strings under the repo (explicitly ignoring ClubPoker.storekit).
    for strings_file in sorted(root.rglob("Localizable.strings")):
        if ".git" in strings_file.parts or "build" in strings_file.parts or ".build" in strings_file.parts:
            continue
        findings.extend(_scan_localizable_strings(strings_file))
    return findings


def _scan_android_strings_xml(path: Path) -> List[Finding]:
    findings: List[Finding] = []
    raw_lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
    raw_text = "\n".join(raw_lines)
    try:
        root = ET.fromstring(raw_text)
    except ET.ParseError:
        return findings
    for elem in root.findall("string"):
        value = "".join(elem.itertext())
        if not value:
            continue
        name = elem.attrib.get("name", "")
        needle = f'name="{name}"'
        line_no = 1
        for idx, line_str in enumerate(raw_lines, start=1):
            if needle in line_str:
                line_no = idx
                break
        line_str = _line_text(raw_lines, line_no)
        if ALLOW_MARKER in line_str:
            continue
        for term in find_blocked_terms(value):
            findings.append(Finding(path=path, line=line_no, term=term, snippet=line_str.strip()))
    return findings


def _scan_kotlin_file(path: Path) -> List[Finding]:
    findings: List[Finding] = []
    content = path.read_text(encoding="utf-8", errors="replace")
    lines = content.splitlines()
    for match in ANDROID_UI_CALL_RE.finditer(content):
        line_no = _line_number_at(content, match.start())
        line_str = _line_text(lines, line_no)
        if ALLOW_MARKER in line_str or _is_swift_comment_line(line_str):
            continue
        literal = unescape_basic(re.sub(r"\$\{[^}]*\}|\$[A-Za-z_][A-Za-z0-9_]*", " ", match.group(1)))
        for term in find_blocked_terms(literal):
            findings.append(Finding(path=path, line=line_no, term=term, snippet=line_str.strip()))
    return findings


def scan_android(root: Path) -> List[Finding]:
    findings: List[Finding] = []
    res_dir = root / "app" / "src" / "main" / "res"
    if res_dir.is_dir():
        for xml_file in sorted(res_dir.glob("values*/strings.xml")):
            findings.extend(_scan_android_strings_xml(xml_file))
    for sub in ("java", "kotlin"):
        src_dir = root / "app" / "src" / "main" / sub
        if src_dir.is_dir():
            for kt_file in sorted(src_dir.rglob("*.kt")):
                findings.extend(_scan_kotlin_file(kt_file))
    return findings


def scan_backend(root: Path) -> List[Finding]:
    findings: List[Finding] = []
    skip_dirs = {".git", "target", "migrations", "tests", "benches"}
    for rs_file in sorted(root.rglob("*.rs")):
        if any(part in skip_dirs for part in rs_file.parts):
            continue
        if rs_file.name.endswith("_test.rs"):
            continue
        lines = rs_file.read_text(encoding="utf-8", errors="replace").splitlines()
        in_test_mod = False
        for idx, line_str in enumerate(lines, start=1):
            stripped = line_str.strip()
            if stripped == "#[cfg(test)]":
                in_test_mod = True
            if in_test_mod:
                continue
            if ALLOW_MARKER in line_str or _is_swift_comment_line(line_str):
                continue
            for match in RUST_STRING_RE.finditer(line_str):
                literal = unescape_basic(match.group(1))
                for term in find_blocked_terms(literal):
                    findings.append(Finding(path=rs_file, line=idx, term=term, snippet=stripped))
    return findings


def scan_repo(repo: str, root: Path) -> List[Finding]:
    if repo == "ios":
        return scan_ios(root)
    if repo == "android":
        return scan_android(root)
    if repo == "backend":
        return scan_backend(root)
    raise ValueError(f"Unsupported repo: {repo}")


def run_self_test() -> int:
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)

        # iOS fixtures
        ios_app = root / "Sources" / "ClubPokerApp" / "Screens"
        ios_app.mkdir(parents=True)
        (ios_app / "Sample.swift").write_text(
            "\n".join(
                [
                    'Text("Clean play chips table")',
                    'Text("Total \\(payoutChips) chips")',
                    'Text("Idx \\($0)")',
                    'Text("Zero rake game")',
                    'Label("Cash-Out now", systemImage: "star")',
                    'Button("Request Deposit") {}',
                    'navigationTitle("Union Lobby")',
                    'Section("Payout Summary") {}',
                    'alert("Withdrawal Ready", isPresented: $show)',
                    'foo(title: "Agent Fee", message: "You owe ₹500", subtitle: "USD settlement")',
                    'Text("$4.99") // compliance-allow: Hosting Credit IAP fallback price',
                    '// Text("real money")',
                    'Text("real-money banned")',
                    'Text("Win €10 or £5 or $1")',
                    'Text("UPI debt owed owes")',
                    'Text("INR withdraw cash out cashout")',
                ]
            )
            + "\n",
            encoding="utf-8",
        )
        # ClubPoker.storekit must be ignored
        (root / "Sources" / "ClubPokerApp" / "ClubPoker.storekit").write_text(
            '"displayPrice" : "$4.99", "description" : "USD deposit payout"',
            encoding="utf-8",
        )
        # Localizable.strings must be scanned
        loc_dir = root / "Sources" / "ClubPokerApp" / "en.lproj"
        loc_dir.mkdir(parents=True)
        (loc_dir / "Localizable.strings").write_text(
            '"ok" = "Play Chips Only";\n'
            '"bad" = "Instant cashout via UPI";\n'
            '"allowed" = "Hosting Credits $4.99"; // compliance-allow: IAP copy\n',
            encoding="utf-8",
        )

        ios_findings = scan_ios(root)
        ios_terms = {f.term.lower() for f in ios_findings}
        expected_ios_terms = {
            "rake",
            "cash-out",
            "deposit",
            "union",
            "payout",
            "withdrawal",
            "agent",
            "owe",
            "₹",
            "usd",
            "settlement",
            "real-money",
            "€",
            "£",
            "$",
            "upi",
            "debt",
            "owed",
            "owes",
            "inr",
            "withdraw",
            "cash out",
            "cashout",
        }
        missing = expected_ios_terms - ios_terms
        if missing:
            print(f"SELF-TEST FAIL: iOS missing expected terms: {sorted(missing)}", file=sys.stderr)
            return 1
        # Verify lines 1, 2, 3, 11, 12 had zero findings
        for f in ios_findings:
            if f.path.name == "ClubPoker.storekit":
                print("SELF-TEST FAIL: ClubPoker.storekit must not be scanned", file=sys.stderr)
                return 1
            if f.path.name == "Sample.swift" and f.line in {1, 2, 3, 11, 12}:
                print(f"SELF-TEST FAIL: unexpected finding on clean/allowed line {f}", file=sys.stderr)
                return 1
            if f.path.name == "Localizable.strings" and f.line in {1, 3}:
                print(f"SELF-TEST FAIL: unexpected finding in Localizable.strings: {f}", file=sys.stderr)
                return 1

        # Android fixtures
        res_dir = root / "app" / "src" / "main" / "res" / "values"
        res_dir.mkdir(parents=True)
        (res_dir / "strings.xml").write_text(
            '<resources>\n'
            '  <string name="clean">Virtual Chips</string>\n'
            '  <string name="bad">Request Cash Out</string>\n'
            '  <string name="allowed">$4.99</string> <!-- compliance-allow: IAP -->\n'
            '</resources>\n',
            encoding="utf-8",
        )
        kt_dir = root / "app" / "src" / "main" / "kotlin" / "ui"
        kt_dir.mkdir(parents=True)
        (kt_dir / "Screen.kt").write_text(
            'Text("Hello $userName")\nText("Zero rake")\n',
            encoding="utf-8",
        )
        android_findings = scan_android(root)
        android_terms = {f.term.lower() for f in android_findings}
        if android_terms != {"cash out", "rake"}:
            print(f"SELF-TEST FAIL: unexpected Android findings: {android_findings}", file=sys.stderr)
            return 1

        # Backend fixtures
        rs_dir = root / "crates" / "api" / "src"
        rs_dir.mkdir(parents=True)
        (rs_dir / "main.rs").write_text(
            'let ok = "play chips";\n'
            'let bad = "real money table";\n'
            'let allow = "payout"; // compliance-allow: internal\n'
            '#[cfg(test)]\n'
            'mod tests { const X: &str = "rake"; }\n',
            encoding="utf-8",
        )
        backend_findings = scan_backend(root)
        if [(f.line, f.term) for f in backend_findings] != [(2, "real money")]:
            print(f"SELF-TEST FAIL: unexpected Backend findings: {backend_findings}", file=sys.stderr)
            return 1

    print("SELF-TEST PASS: compliance copy linter checks succeeded.")
    return 0


def parse_args(argv: Iterable[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Lint user-visible copy for compliance terms.")
    parser.add_argument(
        "--repo",
        choices=("ios", "android", "backend"),
        default="ios",
        help="Repository layout to scan (default: ios).",
    )
    parser.add_argument(
        "--root",
        type=Path,
        default=None,
        help="Repository root directory (defaults to parent of scripts/).",
    )
    parser.add_argument(
        "--self-test",
        action="store_true",
        help="Run built-in linter unit tests and exit.",
    )
    return parser.parse_args(list(argv))


def main(argv: Sequence[str] | None = None) -> int:
    args = parse_args(sys.argv[1:] if argv is None else argv)
    if args.self_test:
        return run_self_test()

    root = (args.root or Path(__file__).resolve().parent.parent).resolve()
    if not root.is_dir():
        print(f"ERROR: Root directory does not exist: {root}", file=sys.stderr)
        return 2

    findings = scan_repo(args.repo, root)
    if not findings:
        print(f"COMPLIANCE LINT PASS ({args.repo}): 0 violations found under {root}")
        return 0

    print(f"COMPLIANCE LINT FAIL ({args.repo}): {len(findings)} violation(s) found:", file=sys.stderr)
    for finding in findings:
        try:
            rel = finding.path.relative_to(root)
        except ValueError:
            rel = finding.path
        print(f"  {rel}:{finding.line}: [{finding.term}] {finding.snippet}", file=sys.stderr)
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
