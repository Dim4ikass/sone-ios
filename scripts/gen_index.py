"""Writes docs/AI_INDEX.md: every Swift file by layer, its length and its non-private signatures, without bodies.

    python scripts/gen_index.py

scripts/typecheck.ps1 runs it. The output has no date in it, so it only changes together with the code.
"""

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SOURCES = ROOT / "Sone"
OUTPUT = ROOT / "docs" / "AI_INDEX.md"
LAYERS = ["App", "Core", "SharedUI", "Features"]
# The list of all texts would be longer than everything else together.
WITHOUT_CASES = {"L10nKey.swift"}

TYPES = {"struct", "class", "enum", "actor", "protocol", "extension"}
CLOSING = {"(": ")", "[": "]", "{": "}"}
DECLARATION = re.compile(
    r"(?P<prefix>(?:@\w+(?:\([^()]*\))?\s+"
    r"|(?:public|internal|private|fileprivate|open|package|static|final|override|mutating|nonmutating|lazy|weak"
    r"|unowned|required|convenience|indirect|nonisolated|dynamic|optional|prefix|postfix|infix|class(?=\s+(?:func|var)))"
    r"(?:\(\w+\))?\s+)*)"
    r"(?P<keyword>struct|class|enum|actor|protocol|extension|func|init|subscript|var|let|case|typealias|associatedtype)"
    r"\b(?!\s*:)"
)
HIDDEN = re.compile(r"\b(?:private|fileprivate)\b(?!\()")
# A line that ends or begins like this belongs to the same statement as its neighbour.
OPEN_END = re.compile(r"(?:->|[,:=&|+*/]|\s\?|\b(?:where|async|throws|rethrows))$")
OPEN_START = re.compile(r"(?:->|where\b|async\b|throws\b|rethrows\b|\{|=(?!=)|[.,:&?+*/|])")


def blank(source):
    """Two copies of the same length: without comments and strings, and without comments only."""
    code, text = list(source), list(source)
    size = len(source)

    def erase(start, end, *targets):
        for i in range(start, end):
            if source[i] != "\n":
                for target in targets:
                    target[i] = " "

    def comment(i):
        if source.startswith("//", i):
            end = source.find("\n", i)
            end = size if end < 0 else end
        else:
            depth, end = 1, i + 2
            while end < size and depth:
                if source.startswith("/*", end):
                    depth, end = depth + 1, end + 2
                elif source.startswith("*/", end):
                    depth, end = depth - 1, end + 2
                else:
                    end += 1
        erase(i, end, code, text)
        return end

    def string(i):
        start = i
        while source[i] == "#":
            i += 1
        hashes = "#" * (i - start)
        quote = '"""' if source.startswith('"""', i) else '"'
        i += len(quote)
        while i < size:
            if source.startswith(quote + hashes, i):
                i += len(quote + hashes)
                break
            if source.startswith("\\" + hashes, i):
                i += 1 + len(hashes)
                i = skip(i + 1, ")") if source.startswith("(", i) else i + 1
            else:
                i += 1
        erase(start, i, code)
        return i

    def skip(i, end=None):
        """Goes on to the bracket that closes an interpolation, or to the end of the file."""
        depth = 0
        while i < size:
            if source.startswith(("//", "/*"), i):
                i = comment(i)
            elif re.match(r'#*"', source[i:i + 8]):
                i = string(i)
            else:
                if end and source[i] == "(":
                    depth += 1
                elif end and source[i] == end:
                    if not depth:
                        return i + 1
                    depth -= 1
                i += 1
        return i

    skip(0)
    return "".join(code), "".join(text)


def close(code, i):
    """The place behind the bracket that closes the one at i."""
    stack = []
    while i < len(code):
        if code[i] in CLOSING:
            stack.append(CLOSING[code[i]])
        elif stack and code[i] == stack[-1]:
            stack.pop()
            if not stack:
                return i + 1
        i += 1
    raise ValueError("bracket is never closed")


def signature_end(code, i, stops):
    """The place where a signature ends: a body, a value, or a line that nothing continues."""
    start = i
    while i < len(code):
        char = code[i]
        if char in stops or char in ";}":
            return i
        if char in "([":
            i = close(code, i)
            continue
        if char == "\n":
            before, after = code[start:i].rstrip(), code[i:].lstrip()
            if not OPEN_END.search(before) and not OPEN_START.match(after):
                return i
        i += 1
    return i


def tidy(text):
    text = re.sub(r"\s+", " ", text).strip()
    return re.sub(r"([(\[]) | ([)\]])", r"\1\2", text)


def prefix(found):
    """Modifiers that matter for the caller. Of the attributes only those that change how something is used."""
    words = re.findall(r"@\w+(?:\([^()]*\))?|\w+(?:\(\w+\))?", found["prefix"])
    kept = [w for w in words if not w.startswith("@") or w in ("@MainActor", "@Published", "@ViewBuilder")]
    return "".join(w + " " for w in kept if w not in ("internal", "final", "override"))


def value(code, text, i):
    """The start value of a property without a type, if it is short."""
    end = signature_end(code, i + 1, "{")
    found = tidy(text[i + 1:end])
    is_short = len(found) <= 60 and not code.startswith("{", end)
    return f" = {found}" if is_short else " = …"


def members(code, text, i, end, depth, cases=True, parent=None):
    lines = []
    is_start = True
    while i < end:
        char = code[i]
        if char in CLOSING:
            i = close(code, i)
            is_start = char == "{"
            continue
        if char in "\n;":
            is_start = True
        if char.isspace() or char == ";":
            i += 1
            continue
        if char == "#" and is_start:
            # Conditions of the compiler.
            newline = code.find("\n", i)
            i = end if newline < 0 else newline
            continue
        found = DECLARATION.match(code, i) if is_start else None
        is_start = False
        if not found:
            word = re.compile(r"\w+").match(code, i)
            i = word.end() if word else i + 1
            continue

        keyword = found["keyword"]
        is_hidden = bool(HIDDEN.search(found["prefix"]))
        stops = "{" if keyword in TYPES | {"func", "init", "subscript", "case"} else "{="
        stop = signature_end(code, found.end(), stops)
        line = prefix(found) + tidy(text[found.start("keyword"):stop])
        i = stop
        if keyword in TYPES:
            if not code.startswith("{", stop):
                raise ValueError(f"no body: {line}")
            i = close(code, stop)
            if is_hidden:
                continue
            inner = members(code, text, stop + 1, i - 1, depth + 1, cases, keyword)
            lines.append("  " * depth + line)
            lines += inner
            continue
        if keyword in ("var", "let") and code.startswith("=", stop) and ":" not in line:
            line += value(code, text, stop)
        if keyword == "typealias":
            i = signature_end(code, stop + 1, "")
            line += " " + tidy(text[stop:i])
        if is_hidden or (keyword == "case" and (parent != "enum" or not cases)):
            continue
        lines.append("  " * depth + line)
    return lines


def index(path):
    source = path.read_text(encoding="utf-8")
    code, text = blank(source)
    lines = members(code, text, 0, len(code), 0, path.name not in WITHOUT_CASES)
    if path.name in WITHOUT_CASES:
        lines.append(f"  // {len(re.findall(r'^ *case ', code, re.M))} cases, see the file")
    return source.count("\n"), lines


def main():
    files = sorted(
        (p for p in SOURCES.rglob("*.swift") if not p.name.startswith("Strings+")),
        key=lambda p: (p.relative_to(SOURCES).parent.as_posix(), p.name),
    )
    strays = [p for p in files if p.relative_to(SOURCES).parts[0] not in LAYERS]
    if strays:
        sys.exit("outside of the layers: " + ", ".join(p.relative_to(ROOT).as_posix() for p in strays))

    result = [
        "# Индекс сигнатур",
        "",
        "Создаёт `scripts/gen_index.py`, руками не править. Только объявления без тел; `private` пропущено.",
        "Число после имени файла — строки. Описание модулей — в `ARCHITECTURE.md`. Тексты `Strings+*.swift` не входят.",
    ]
    for layer in LAYERS:
        own = [p for p in files if p.relative_to(SOURCES).parts[0] == layer]
        result += ["", f"## {layer}"]
        folder = None
        for path in own:
            place = path.relative_to(SOURCES).parent.as_posix()
            if place != folder:
                folder = place
                result += ["", f"### Sone/{folder}/"]
            try:
                count, lines = index(path)
            except ValueError as error:
                sys.exit(f"{path.relative_to(ROOT).as_posix()}: {error}")
            result += ["", f"**{path.name}** · {count}", "```swift", *lines, "```"]

    OUTPUT.parent.mkdir(exist_ok=True)
    OUTPUT.write_text("\n".join(result) + "\n", encoding="utf-8", newline="\n")
    print(f"docs/AI_INDEX.md: {len(files)} files, {len(result)} lines")


if __name__ == "__main__":
    main()
