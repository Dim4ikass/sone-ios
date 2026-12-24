"""Writes docs/AI_INDEX.md: every Swift file by layer, its length and what other files can use of it.

App and Core: types, functions and properties. SharedUI and Features: types and the values that they are created with.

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
VIEW_LAYERS = {"SharedUI", "Features"}
# The texts would be longer than everything else together.
TEXTS = re.compile(r"^(?:Strings\+\w+|L10nKey)\.swift$")
# Every agent reads the index at the start of a session.
LIMIT = 20 * 1024
MAX_VALUES = 3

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


def split(text):
    """The parts between the commas that are not inside of brackets."""
    parts, depth, start = [], 0, 0
    for i, char in enumerate(text):
        if char in "([{<":
            depth += 1
        elif char in ")]}" or char == ">" and text[i - 1] != "-":
            depth -= 1
        elif char == "," and not depth:
            parts.append(text[start:i])
            start = i + 1
    return [part.strip() for part in parts + [text[start:]] if part.strip()]


def labels(signature):
    """func play(_ track: Track, in queue: [Track]) async -> Bool   becomes   play(_:in:)"""
    opening = signature.find("(")
    if opening < 0:
        return signature
    inside = signature[opening + 1:close(signature, opening) - 1]
    inside = inside.replace("@ViewBuilder ", "")
    names = "".join(part.split(":")[0].split()[-2 if len(part.split(":")[0].split()) > 1 else -1] + ":"
                    for part in split(inside))
    return re.sub(r"<.*>$", "", signature[:opening]) + f"({names})"


def heading(found, text, stop):
    """Name and parents of a type. Protocols that say nothing to the caller are left out."""
    line = tidy(text[found.start("keyword"):stop])
    line = re.sub(r"^(?:struct|class|enum) ", "", re.sub(r"^extension ", "+", line))
    line = re.sub(r"<.*?>(?=:|$| where)", "", line)
    name, _, parents = line.partition(":")
    silent = {"View", "Equatable", "Hashable", "Sendable", "Identifiable", "Codable", "ViewModifier",
              "ObservableObject", "CaseIterable", "String", "NSObject", "@unchecked Sendable"}
    kept = [p for p in split(parents.split(" where ")[0]) if p not in silent]
    return name.strip() + (": " + ", ".join(kept) if kept else "")


def members(code, text, i, end, is_view, parent=None, depth=0):
    """One string per declaration. A type holds its members in braces."""
    result, values = [], []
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
        words = found["prefix"].split()
        is_hidden = bool(HIDDEN.search(found["prefix"]))
        stop = signature_end(code, found.end(), "{" if keyword in TYPES | {"func", "init", "subscript", "case"} else "{=")
        line = tidy(text[found.end("keyword"):stop])
        i = stop
        if keyword in TYPES:
            if not code.startswith("{", stop):
                raise ValueError(f"no body: {line}")
            i = close(code, stop)
            if not is_hidden:
                inner = members(code, text, stop + 1, i - 1, is_view, keyword, depth + 1)
                name = heading(found, text, stop)
                # The inner types matter only together with what they can do.
                is_plain = depth and not any("(" in member for member in inner)
                if not is_plain and (inner or not name.startswith("+")):
                    result.append(name + (" {" + ", ".join(inner) + "}" if inner else ""))
            continue
        if keyword == "typealias":
            i = signature_end(code, stop + 1, "")
        if is_hidden or "override" in words:
            continue
        if keyword == "func":
            if not is_view or parent in (None, "extension"):
                name = labels(line)
                if name not in result and name not in ("body(content:)", "hash(into:)"):
                    result.append(name)
        elif keyword == "init":
            name = labels("init" + line)
            # A struct whose values are listed is created with them.
            if name not in ("init()", "init(from:)", "init(defaults:)") and not values:
                result.append(name)
        elif keyword in ("var", "let"):
            is_stored = keyword == "let" or not code.startswith("{", stop) or "@ViewBuilder" in words
            # A view is only created with its stored values. Its state is not one of them.
            is_wrapped = any(word.startswith("@") and word not in ("@Binding", "@ViewBuilder", "@Bindable")
                             for word in words)
            if is_view and parent == "struct" and (not is_stored or is_wrapped or "static" in words):
                continue
            # Of an object only the state that it publishes and what it works out, not its inner parts.
            is_inner = is_stored and parent in ("class", "actor") and not {"@Published", "static"} & set(words)
            if is_inner and not re.match(r"on[A-Z]", line):
                continue
            name = line.split(":")[0].split("=")[0].strip()
            if name not in ("body", "id", "description", "errorDescription"):
                values.append(name)
    # The first values tell enough about what a type holds.
    return values[:MAX_VALUES] + ["…"] * (len(values) > MAX_VALUES) + result


def index(path):
    source = path.read_text(encoding="utf-8")
    code, text = blank(source)
    is_view = path.relative_to(SOURCES).parts[0] in VIEW_LAYERS
    return source.count("\n"), members(code, text, 0, len(code), is_view)


def main():
    files = sorted(
        (p for p in SOURCES.rglob("*.swift") if not TEXTS.match(p.name)),
        key=lambda p: (p.relative_to(SOURCES).parent.as_posix(), p.name),
    )
    strays = [p for p in files if p.relative_to(SOURCES).parts[0] not in LAYERS]
    if strays:
        sys.exit("outside of the layers: " + ", ".join(p.relative_to(ROOT).as_posix() for p in strays))
    keys = (SOURCES / "Core/Localization/L10nKey.swift").read_text(encoding="utf-8")
    count = len(re.findall(r"^ *case ", keys, re.M))

    result = [
        "# Индекс кода",
        "",
        "Создаёт `scripts/gen_index.py`, руками не править. Строка: файл, число строк, что в нём доступно снаружи.",
        "`+Тип` — расширение (`+DB` — `LibraryDatabase`), в скобках члены. App и Core: функции (метки параметров) и свойства, без внутренних.",
        "SharedUI и Features: типы и входные параметры. `…` — есть ещё,\n`{` сразу после имени файла или `·` — тип с именем файла. Полные сигнатуры — в файле, назначение — в `ARCHITECTURE.md`.",
        f"Тексты не расписаны: `Core/Localization/L10nKey.swift` ({count} ключей) и `Strings+RU/DE/EN.swift`.",
    ]
    folder = None
    for layer in LAYERS:
        for path in (p for p in files if p.relative_to(SOURCES).parts[0] == layer):
            place = path.relative_to(SOURCES).parent.as_posix()
            if place != folder:
                folder = place
                result += ["", f"## {folder}"]
            try:
                count, lines = index(path)
            except ValueError as error:
                sys.exit(f"{path.relative_to(ROOT).as_posix()}: {error}")
            # The type that gives the file its name is written as a dot.
            lines = [re.sub(rf"^{re.escape(path.stem)}\b(?=$|[ :])", "·", line) for line in lines]
            shown = "" if lines == ["·"] else ": " + "; ".join(lines).replace("· {", "{")
            result.append(f"- {path.stem} {count}{shown}")

    text = ("\n".join(result) + "\n").replace("+LibraryDatabase", "+DB")
    data = text.encode("utf-8")
    OUTPUT.parent.mkdir(exist_ok=True)
    OUTPUT.write_bytes(data)
    if len(data) > LIMIT:
        sys.exit(f"docs/AI_INDEX.md has {len(data)} bytes, the limit is {LIMIT}")
    print(f"docs/AI_INDEX.md, {len(files)} files, {len(data)} bytes")


if __name__ == "__main__":
    main()
