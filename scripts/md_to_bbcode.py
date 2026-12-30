#!/usr/bin/env python3
"""Convert project Markdown articles to phpBB-style BBCode for forum posts.

Handles headings, bold/italic, inline code, lists, tables and paragraphs.
"""
import re
import sys
from pathlib import Path


def protect_inline_code(text):
    codes = []
    def repl(m):
        val = m.group(1).replace("[", "&#91;").replace("]", "&#93;")
        codes.append(val)
        return f"\x00CODE{len(codes)-1}\x00"
    text = re.sub(r"`([^`\n]+)`", repl, text)
    return text, codes


def restore_inline_code(text, codes):
    for i, val in enumerate(codes):
        text = text.replace(f"\x00CODE{i}\x00", f"[c]{val}[/c]")
    return text


def fmt_inline(text):
    text, codes = protect_inline_code(text)
    text = re.sub(r"\*\*([^*]+)\*\*", r"[b]\1[/b]", text)
    text = re.sub(r"(?<!\*)\*([^*\n]+)\*(?!\*)", r"[i]\1[/i]", text)
    return restore_inline_code(text, codes)


def split_table_row(line):
    """Split a markdown table row on pipes outside inline code."""
    s = line.strip()
    if s.startswith("|"):
        s = s[1:]
    if s.endswith("|"):
        s = s[:-1]
    cells, buf, in_code = [], [], False
    for ch in s:
        if ch == "`":
            in_code = not in_code
            buf.append(ch)
        elif ch == "|" and not in_code:
            cells.append("".join(buf).strip())
            buf = []
        else:
            buf.append(ch)
    cells.append("".join(buf).strip())
    return cells


def is_sep_row(line):
    return bool(re.match(r"^\s*\|?\s*:?-{2,}:?\s*(\|\s*:?-{2,}:?\s*)+\|?\s*$", line))


def convert(md: str) -> str:
    lines = md.splitlines()
    out = []
    i = 0
    n = len(lines)
    while i < n:
        line = lines[i]
        # table block
        if line.lstrip().startswith("|") and i + 1 < n and is_sep_row(lines[i + 1]):
            header = split_table_row(line)
            i += 2
            rows = []
            while i < n and lines[i].lstrip().startswith("|"):
                rows.append(split_table_row(lines[i]))
                i += 1
            out.append("[table]")
            out.append("[tr]" + "".join(f"[th]{fmt_inline(c)}[/th]" for c in header) + "[/tr]")
            for row in rows:
                row = row + [""] * (len(header) - len(row))
                out.append("[tr]" + "".join(f"[td]{fmt_inline(c)}[/td]" for c in row[:len(header)]) + "[/tr]")
            out.append("[/table]")
            continue
        # heading
        m = re.match(r"^(#{1,6})\s+(.*)$", line)
        if m:
            level = len(m.group(1))
            text = fmt_inline(m.group(2).strip())
            if level == 1:
                out.append(f"[size=200][b]{text}[/b][/size]")
            elif level == 2:
                out.append(f"[size=150][b]{text}[/b][/size]")
            else:
                out.append(f"[size=120][b]{text}[/b][/size]")
            i += 1
            continue
        # unordered list block
        if re.match(r"^\s*[-*]\s+", line):
            items = []
            while i < n and re.match(r"^\s*[-*]\s+", lines[i]):
                items.append(re.sub(r"^\s*[-*]\s+", "", lines[i]))
                i += 1
            out.append("[list]")
            for it in items:
                out.append(f"[*]{fmt_inline(it)}")
            out.append("[/list]")
            continue
        # ordered list block
        if re.match(r"^\s*\d+\.\s+", line):
            items = []
            while i < n and re.match(r"^\s*\d+\.\s+", lines[i]):
                items.append(re.sub(r"^\s*\d+\.\s+", "", lines[i]))
                i += 1
            out.append("[list=1]")
            for it in items:
                out.append(f"[*]{fmt_inline(it)}")
            out.append("[/list]")
            continue
        # blank line
        if not line.strip():
            out.append("")
            i += 1
            continue
        # normal paragraph line(s)
        out.append(fmt_inline(line))
        i += 1
    # collapse >2 consecutive blank lines
    text = "\n".join(out)
    text = re.sub(r"\n{3,}", "\n\n", text)
    return text.strip() + "\n"


def main():
    if len(sys.argv) != 3:
        print("usage: md_to_bbcode.py input.md output.txt", file=sys.stderr)
        return 2
    src = Path(sys.argv[1])
    dst = Path(sys.argv[2])
    dst.write_text(convert(src.read_text(encoding="utf-8")), encoding="utf-8")
    print(f"wrote {dst}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
