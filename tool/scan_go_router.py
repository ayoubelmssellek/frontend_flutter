"""Scan the main app for go_router misses.

Walks every Dart file under frontend_flutter/lib. Button Navigator.push stays.
A full-screen shell (home, login, driver home, not-approved) uses AppRouter.goHome.
A page opened with AppRouter.pushPage or AppRouter.replaceTop replaces itself
with AppRouter.replaceTop. A navigation queue is forbidden.

Exit 0 when nothing fails. Exit 1 when a call would leave the router location
behind the page on screen.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LIB = ROOT / "lib"
ROUTER_FILE = "lib/router/app_router.dart"

SHELL_PAGES = {
    "ClientHomePage",
    "LoginPage",
    "DeliveryHomePage",
    "NotApprovedPage",
    "LanguageSelectionPage",
    "TokenExpiredPage",
    "DriverAccessDeniedPage",
}

SKIP_WIDGETS = {
    "MaterialPageRoute",
    "PageRouteBuilder",
    "Navigator",
    "FadeTransition",
    "SlideTransition",
    "TrackingStopListener",
    "ValueKey",
    "Key",
    "Object",
    "Builder",
    "SizedBox",
    "Scaffold",
}

FORBIDDEN = [
    (re.compile(r"\bAppNav\b"), "navigation queue AppNav"),
    (re.compile(r"\bpushAndRemoveUntil\b"), "pushAndRemoveUntil clears the shell"),
    (re.compile(r"\b_navChain\b"), "navigation queue _navChain"),
    (re.compile(r"\b_whenNavigatorCanPush\b"), "navigation queue wait"),
    (re.compile(r"\bawesome_notifications\b"), "second notification package"),
    (re.compile(r"\bcontext\s*\.\s*(?:go|push|pushReplacement|replace)\s*\("), "go_router context helper outside AppRouter"),
    (re.compile(r"(?<![\w.])GoRouter\s*\("), "GoRouter( belongs only in app_router.dart"),
    (re.compile(r"\bMaterialApp\s*\("), "MaterialApp( must be MaterialApp.router"),
]

WIDGET_CALL = re.compile(r"\b(_?[A-Z][A-Za-z0-9_]*)\s*\(")
CLASS_LINE = re.compile(r"^class\s+(\w+)\b")
PUSH_REPLACEMENT = re.compile(
    r"Navigator(?:\.of\s*\([^;]*?\))?\s*\.\s*pushReplacement\s*\("
)
PUSH_ONLY = re.compile(
    r"Navigator(?:\.of\s*\([^;]*?\))?\s*\.\s*push\s*\("
)
POP_UNTIL = re.compile(r"\.popUntil\s*\(")
ROUTER_OPEN = re.compile(r"AppRouter\s*\.\s*(pushPage|replaceTop|goHome)\s*\(")
ROUTER_PAGE_ARG = re.compile(
    r"(?:AppRouter\s*\.\s*(?:pushPage|replaceTop)|_pushUnique)\s*\("
)


def strip_comments(src: str) -> str:
    out: list[str] = []
    i = 0
    n = len(src)
    while i < n:
        if src.startswith("//", i):
            while i < n and src[i] != "\n":
                i += 1
            continue
        if src.startswith("/*", i):
            end = src.find("*/", i + 2)
            if end < 0:
                break
            out.append("\n" * src.count("\n", i, end))
            i = end + 2
            continue
        out.append(src[i])
        i += 1
    return "".join(out)


def rel(path: Path) -> str:
    return path.relative_to(ROOT).as_posix()


def dart_files() -> list[Path]:
    return sorted(p for p in LIB.rglob("*.dart") if p.is_file())


def class_at(class_starts: list[tuple[int, str]], line_no: int) -> str:
    name = ""
    for start, class_name in class_starts:
        if start <= line_no:
            name = class_name
        else:
            break
    if name.startswith("_") and name.endswith("State"):
        return name[1:-5]
    return name


def class_starts_of(lines: list[str]) -> list[tuple[int, str]]:
    found: list[tuple[int, str]] = []
    for i, line in enumerate(lines, start=1):
        match = CLASS_LINE.match(line.strip())
        if match:
            found.append((i, match.group(1)))
    return found


def balanced_end(text: str, open_at: int) -> int:
    depth = 0
    i = open_at
    while i < len(text):
        ch = text[i]
        if ch == "(":
            depth += 1
        elif ch == ")":
            depth -= 1
            if depth == 0:
                return i
        i += 1
    return min(len(text), open_at + 600)


def widgets_in(chunk: str) -> list[str]:
    names: list[str] = []
    for match in WIDGET_CALL.finditer(chunk):
        name = match.group(1)
        if name in SKIP_WIDGETS:
            continue
        names.append(name)
    return names


def class_body(text: str, class_name: str) -> str:
    class_match = re.search(rf"^class\s+{re.escape(class_name)}\b", text, re.M)
    if not class_match:
        return ""
    body = text[class_match.start() :]
    next_class = re.search(r"\nclass\s+\w+", body[1:])
    if next_class:
        body = body[: next_class.start() + 1]
    return body


def state_class(name: str) -> str:
    if name.endswith("State"):
        return name
    if name.startswith("_"):
        return f"{name}State"
    return f"_{name}State"


def is_screen(name: str) -> bool:
    return name.endswith("Page") or name.startswith("_Opened")


def router_opened_pages(files: list[Path]) -> set[str]:
    opened: set[str] = set()
    blobs: list[str] = []
    for path in files:
        text = strip_comments(path.read_text(encoding="utf-8"))
        blobs.append(text)
        for match in ROUTER_PAGE_ARG.finditer(text):
            paren = text.find("(", match.start())
            chunk = text[match.start() : balanced_end(text, paren) + 1]
            for name in widgets_in(chunk):
                if is_screen(name):
                    opened.add(name)

    # The page on screen may be what that route widget's build returns.
    extra: set[str] = set()
    for name in list(opened):
        for text in blobs:
            for class_name in (name, state_class(name)):
                body = class_body(text, class_name)
                for returned in re.findall(
                    r"return\s+(?:const\s+)?(_?[A-Z][A-Za-z0-9_]*)\s*\(",
                    body,
                ):
                    if is_screen(returned):
                        extra.add(returned)
    opened |= extra
    return opened


def line_of(text: str, index: int) -> int:
    return text.count("\n", 0, index) + 1


def window_lines(lines: list[str], line_no: int, count: int = 10) -> str:
    start = line_no - 1
    return "\n".join(lines[start : start + count])


def main() -> int:
    files = dart_files()
    opened = router_opened_pages(files)
    fails: list[str] = []
    allowed_replace: list[str] = []
    allowed_pop: list[str] = []
    push_counts: dict[str, int] = {}
    router_calls: list[str] = []

    for path in files:
        raw = path.read_text(encoding="utf-8")
        text = strip_comments(raw)
        lines = text.splitlines()
        file_rel = rel(path)
        starts = class_starts_of(lines)
        is_router = file_rel == ROUTER_FILE

        for pattern, reason in FORBIDDEN:
            if is_router and reason.startswith("GoRouter"):
                continue
            for match in pattern.finditer(text):
                fails.append(f"{file_rel}:{line_of(text, match.start())}  {reason}")

        if file_rel == "lib/pages/delivery/available_orders_page.dart" and "getInitialMessage" in text:
            fails.append(f"{file_rel}  available orders must not call getInitialMessage")

        for match in ROUTER_OPEN.finditer(text):
            router_calls.append(
                f"{file_rel}:{line_of(text, match.start())}  AppRouter.{match.group(1)}"
            )

        for match in POP_UNTIL.finditer(text):
            allowed_pop.append(
                f"{file_rel}:{line_of(text, match.start())}  popUntil leaves the go_router page in place"
            )

        for match in PUSH_ONLY.finditer(text):
            push_counts[file_rel] = push_counts.get(file_rel, 0) + 1

        if is_router:
            continue

        for match in PUSH_REPLACEMENT.finditer(text):
            line_no = line_of(text, match.start())
            chunk = window_lines(lines, line_no)
            targets = widgets_in(chunk)
            shell = [name for name in targets if name in SHELL_PAGES]
            owner = class_at(starts, line_no)
            where = f"{file_rel}:{line_no}"
            if shell:
                fails.append(
                    f"{where}  {shell[0]} replaces the screen with Navigator. Use AppRouter.goHome"
                )
                continue
            if "RoleHomeRouter.homeForRole" in chunk:
                fails.append(f"{where}  role home must use AppRouter.goHome")
                continue
            if owner in opened:
                fails.append(
                    f"{where}  {owner} is opened by go_router. Use AppRouter.replaceTop"
                )
                continue
            shown = ", ".join(targets[:3]) if targets else "page"
            allowed_replace.append(
                f"{where}  ordinary replacement ({owner or 'unknown'} -> {shown})"
            )

    print(f"Scanned {len(files)} Dart files in {LIB}")
    print(f"Pages opened by pushPage/replaceTop: {', '.join(sorted(opened)) or '(none)'}")
    print()

    print(f"FAIL  {len(fails)}")
    for row in fails:
        print(f"  {row}")
    print()

    print(f"AppRouter calls  {len(router_calls)}")
    for row in router_calls:
        print(f"  {row}")
    print()

    print(f"Ordinary Navigator.pushReplacement  {len(allowed_replace)}")
    for row in allowed_replace:
        print(f"  {row}")
    print()

    print(f"popUntil  {len(allowed_pop)}")
    for row in allowed_pop:
        print(f"  {row}")
    print()

    push_total = sum(push_counts.values())
    print(f"Navigator.push (button pages, left as they are)  {push_total} in {len(push_counts)} files")
    for file_rel in sorted(push_counts):
        print(f"  {push_counts[file_rel]:3}  {file_rel}")
    print()

    if fails:
        print("go_router scan failed")
        return 1
    print("go_router scan passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
