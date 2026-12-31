#!/usr/bin/env python3
"""Generate jsunicode.pas from the Unicode Character Database (default UCD 17.0.0 in tmp/ucd-17.0.0).

The generated unit contains compact range tables for General_Category,
Script, Script_Extensions and code-point binary properties, exact alias maps
used by RegExp property escapes, and simple case folding pairs (CaseFolding.txt
statuses C/S) used by u/v ignoreCase matching. Emoji string properties
(RGI_Emoji, Basic_Emoji, ...) still need the separate UCD sequence package
(emoji-sequences.txt / emoji-zwj-sequences.txt) and are intentionally not
included. General_Category aggregates are computed after Cn/Assigned are
materialized (so C/Other includes Cn), and explicit ScriptExtensions.txt ranges
override the Script default instead of being appended to it.

Simple case folding is read from CaseFolding.txt when the UCD directory is
available.  If that file is absent, the generator derives the same C/S pairs
from Python's unicodedata simple upper/lower mappings (with the Unicode
SpecialCasing-identity exceptions U+0130/U+0131) and keeps the full BMP +
non-BMP table.  ``--folds-only`` regenerates just the folding arrays in an
existing jsunicode.pas, which is useful when only the folding source changes.
"""
from pathlib import Path
import re
import sys
import unicodedata

OUT = Path('src/jsunicode.pas')
UCD = Path('tmp/ucd-17.0.0')
UCD_VERSION = '17.0.0'
_argv = sys.argv[1:]
_i = 0
while _i < len(_argv):
    if _argv[_i] == '--ucd' and _i + 1 < len(_argv):
        UCD = Path(_argv[_i + 1]); _i += 2; continue
    if _argv[_i] == '--ucd-version' and _i + 1 < len(_argv):
        UCD_VERSION = _argv[_i + 1]; _i += 2; continue
    _i += 1

# Simple folding ranges must cover supplementary planes as well as the BMP;
# these two Turkish dotted/dotless I characters have no simple C/S mapping.
FOLD_IDENTITY_SPECIALS = {0x0130, 0x0131}


def emit_qword_folds(name, pairs):
    out = []
    out.append(f'  {name}: array[0..{len(pairs)-1}] of QWord = (')
    vals = ['$%016X' % ((t << 32) | src) for src, t in pairs]
    for i in range(0, len(vals), 6):
        chunk = vals[i:i+6]
        out.append('    ' + ', '.join(chunk) +
                   (',' if i + 6 < len(vals) else ''))
    out.append('  );')
    return out


def derive_simple_fold_pairs():
    """Derive CaseFolding C/S simple pairs from Python unicodedata.

    Used only when the system UCD CaseFolding.txt is unavailable.  Single-code
    point lower/upper mappings reproduce the Unicode C/S closure; U+0130 and
    U+0131 are excluded because their SpecialCasing mappings are not simple
    case folding (the same exception as the official table).
    """
    def base_map(cp):
        if cp in FOLD_IDENTITY_SPECIALS:
            return cp
        c = chr(cp)
        lo = c.lower()
        if len(lo) == 1 and ord(lo) != cp:
            return ord(lo)
        up = c.upper()
        if len(up) == 1 and ord(up) != cp:
            lo2 = chr(ord(up)).lower()
            if len(lo2) == 1 and ord(lo2) != cp:
                return ord(lo2)
        return cp

    def canon(cp):
        seen = set()
        while cp not in seen:
            seen.add(cp)
            nxt = base_map(cp)
            if nxt == cp:
                break
            cp = nxt
        return cp

    pairs = []
    for cp in range(0x110000):
        target = canon(cp)
        if target != cp:
            pairs.append((cp, target))
    return sorted(set(pairs))


def load_simple_fold_pairs():
    cf_path = UCD / 'CaseFolding.txt'
    if not cf_path.exists():
        pairs = derive_simple_fold_pairs()
        print('CaseFolding.txt unavailable; derived %d simple fold pairs '
              'from Python unicodedata %s' %
              (len(pairs), unicodedata.unidata_version))
        return pairs
    fold_map = {}
    for line in cf_path.read_text(encoding='utf-8').splitlines():
        line = line.split('#', 1)[0].strip()
        if not line:
            continue
        f = [x.strip() for x in line.split(';')]
        if len(f) < 3 or f[1] not in ('C', 'S'):
            continue
        mapping = f[2].split()
        if len(mapping) != 1:
            continue
        src = int(f[0], 16)
        dst = int(mapping[0], 16)
        if src != dst:
            fold_map[src] = dst

    def canon_fold(cp):
        seen = set()
        while cp in fold_map and cp not in seen:
            seen.add(cp)
            cp = fold_map[cp]
        return cp

    pairs = []
    for src, dst in fold_map.items():
        target = canon_fold(dst)
        if target != src:
            pairs.append((src, target))
    return sorted(set(pairs))


def update_folds_only(path, fold_pairs):
    by_source = sorted(fold_pairs, key=lambda x: (x[0], x[1]))
    by_target = sorted(fold_pairs, key=lambda x: (x[1], x[0]))
    text = path.read_text(encoding='utf-8')
    text, n1 = re.subn(r'  JSUnicodeFoldCount = \d+;',
                       '  JSUnicodeFoldCount = %d;' % len(fold_pairs), text)
    src_block = '\n'.join(emit_qword_folds('JSUnicodeFoldsBySource', by_source))
    tgt_block = '\n'.join(emit_qword_folds('JSUnicodeFoldsByTarget', by_target))
    text, n2 = re.subn(
        r'  JSUnicodeFoldsBySource: array\[0\.\.\d+\] of QWord = \(.*?\n  \);',
        lambda m: src_block, text, flags=re.S)
    text, n3 = re.subn(
        r'  JSUnicodeFoldsByTarget: array\[0\.\.\d+\] of QWord = \(.*?\n  \);',
        lambda m: tgt_block, text, flags=re.S)
    if (n1, n2, n3) != (1, 1, 1):
        raise SystemExit('could not find folding blocks in %s' % path)
    path.write_text(text, encoding='utf-8')


if '--folds-only' in sys.argv:
    fold_pairs = load_simple_fold_pairs()
    update_folds_only(OUT, fold_pairs)
    print('sets unchanged; folding pairs', len(fold_pairs))
    print('updated', OUT)
    raise SystemExit(0)

def parse_ucd(path):
    rows = []
    for line in path.read_text(encoding='utf-8').splitlines():
        line = line.split('#', 1)[0].strip()
        if not line:
            continue
        parts = [p.strip() for p in line.split(';')]
        if not parts:
            continue
        rng = parts[0]
        if '..' in rng:
            lo, hi = rng.split('..')
        else:
            lo = hi = rng
        rows.append((int(lo, 16), int(hi, 16), parts[1:]))
    return rows

def parse_aliases(path):
    rows = []
    for line in path.read_text(encoding='utf-8').splitlines():
        line = line.split('#', 1)[0].strip()
        if not line:
            continue
        parts = [p.strip() for p in line.split(';')]
        if len(parts) >= 2:
            rows.append((parts[0], parts[1], parts[2:]))
    return rows

def add_ranges(dst, ranges):
    dst.extend(ranges)

def merge(ranges):
    if not ranges:
        return []
    ranges = sorted(ranges)
    out = []
    lo, hi = ranges[0]
    for l, h in ranges[1:]:
        if l <= hi + 1:
            if h > hi:
                hi = h
        else:
            out.append((lo, hi))
            lo, hi = l, h
    out.append((lo, hi))
    return out

def subtract_ranges(ranges, cuts):
    """Return merged ranges with every interval in cuts removed."""
    cuts = merge(cuts)
    out = []
    for lo, hi in merge(ranges):
        cur = lo
        for clo, chi in cuts:
            if chi < cur:
                continue
            if clo > hi:
                break
            if clo > cur:
                out.append((cur, min(hi, clo - 1)))
            cur = max(cur, chi + 1)
            if cur > hi:
                break
        if cur <= hi:
            out.append((cur, hi))
    return out

def complement(ranges, maxcp=0x10FFFF):
    out = []
    cur = 0
    for lo, hi in merge(ranges):
        if cur < lo:
            out.append((cur, lo - 1))
        cur = max(cur, hi + 1)
    if cur <= maxcp:
        out.append((cur, maxcp))
    return out

# --- General_Category -------------------------------------------------------
gc_ranges = {}
gc_sub = {}
assigned = []
first = None
for line in (UCD / 'UnicodeData.txt').read_text(encoding='utf-8').splitlines():
    if not line:
        continue
    f = line.split(';')
    cp = int(f[0], 16)
    cat = f[2]
    if f[1].endswith(', First>'):
        first = (cp, cat)
        continue
    if f[1].endswith(', Last>') and first is not None:
        lo, c = first
        gc_ranges.setdefault(c, []).append((lo, cp))
        assigned.append((lo, cp))
        first = None
        continue
    gc_ranges.setdefault(cat, []).append((cp, cp))
    assigned.append((cp, cp))
for k in gc_ranges:
    gc_ranges[k] = merge(gc_ranges[k])

# Cn (unassigned) and Assigned must be known before aggregating groups so
# that the C/Other group includes Cn.
gc_ranges['Cn'] = complement(assigned)
gc_ranges['Assigned'] = merge(assigned)

groups = {
    'L': ['Lu','Ll','Lt','Lm','Lo'],
    'LC': ['Lu','Ll','Lt'],
    'M': ['Mn','Mc','Me'],
    'N': ['Nd','Nl','No'],
    'P': ['Pc','Pd','Ps','Pe','Pi','Pf','Po'],
    'S': ['Sm','Sc','Sk','So'],
    'Z': ['Zs','Zl','Zp'],
    'C': ['Cc','Cf','Cs','Co','Cn'],
}
for g, subs in groups.items():
    rr = []
    for s in subs:
        rr.extend(gc_ranges.get(s, []))
    gc_ranges[g] = merge(rr)

# --- Scripts / Script_Extensions -------------------------------------------
script_long_to_short = {}
script_aliases = {}  # alias -> short
for line in (UCD / 'PropertyValueAliases.txt').read_text(encoding='utf-8').splitlines():
    line = line.split('#', 1)[0].strip()
    if not line:
        continue
    f = [x.strip() for x in line.split(';')]
    if not f or f[0] not in ('sc', 'scx'):
        continue
    short = f[1]
    names = [short] + [x for x in f[2:] if x]
    for n in names:
        script_aliases[n] = short

script_ranges = {}
for lo, hi, rest in parse_ucd(UCD / 'Scripts.txt'):
    name = rest[0]
    short = script_aliases.get(name, name)
    script_ranges.setdefault(short, []).append((lo, hi))
for k in list(script_ranges):
    script_ranges[k] = merge(script_ranges[k])
# Scripts.txt задаёт Unknown (Zzzz) через @missing, а не явными строками:
# материализуем его как дополнение объединения всех явных скриптов.
# EN: Scripts.txt defines Unknown (Zzzz) via @missing rather than explicit
# ranges; materialize it as the complement of all explicit script ranges.
all_script_ranges = []
for rr in script_ranges.values():
    all_script_ranges.extend(rr)
script_ranges['Zzzz'] = complement(all_script_ranges)
# Explicit ScriptExtensions.txt entries override the Script default: a code
# point listed there has exactly the listed scx set, even if its Script value
# (the default scx) is not among them.  Remove all explicit ranges from the
# default copies first, then assign them only to the listed scripts.
explicit_scx = parse_ucd(UCD / 'ScriptExtensions.txt')
explicit_scx_ranges = merge([(lo, hi) for lo, hi, rest in explicit_scx])
script_ext = {k: subtract_ranges(v, explicit_scx_ranges)
              for k, v in script_ranges.items()}
for lo, hi, rest in explicit_scx:
    for name in rest[0].split():
        short = script_aliases.get(name, name)
        script_ext.setdefault(short, []).append((lo, hi))
for k in list(script_ext):
    script_ext[k] = merge(script_ext[k])

# --- Binary code-point properties -----------------------------------------
# ECMAScript допускает только фиксированный набор binary properties (Table 66
# плюс Bidi_Mirrored и Changes_When_NFKC_Casefolded); остальные UCD-свойства
# (Grapheme_Link, Hyphen, Other_*, ASCII_Hex_Digit, InCB и т.п.) должны
# отвергаться как invalid property escape.
# EN: ECMAScript allows only the fixed binary-property set (Table 66 plus
# Bidi_Mirrored and Changes_When_NFKC_Casefolded); other UCD properties must be
# rejected as invalid property escapes.
ES_BINARY_PROPERTIES = {
    'Alphabetic', 'Any', 'ASCII', 'ASCII_Hex_Digit', 'Assigned', 'Bidi_Control',
    'Bidi_Mirrored',
    'Case_Ignorable', 'Cased', 'Changes_When_Casefolded',
    'Changes_When_Casemapped', 'Changes_When_Lowercased',
    'Changes_When_NFKC_Casefolded', 'Changes_When_Titlecased',
    'Changes_When_Uppercased', 'Dash', 'Default_Ignorable_Code_Point',
    'Deprecated', 'Diacritic', 'Emoji', 'Emoji_Component', 'Emoji_Modifier',
    'Emoji_Modifier_Base', 'Emoji_Presentation', 'Extended_Pictographic',
    'Extender', 'Grapheme_Base', 'Grapheme_Extend', 'Hex_Digit',
    'IDS_Binary_Operator', 'IDS_Trinary_Operator', 'ID_Continue', 'ID_Start',
    'Ideographic', 'Join_Control', 'Logical_Order_Exception', 'Lowercase',
    'Math', 'Noncharacter_Code_Point', 'Pattern_Syntax', 'Pattern_White_Space',
    'Quotation_Mark', 'Radical', 'Regional_Indicator', 'Sentence_Terminal',
    'Soft_Dotted', 'Terminal_Punctuation', 'Unified_Ideograph', 'Uppercase',
    'Variation_Selector', 'White_Space', 'XID_Continue', 'XID_Start',
}
binary = {}
for fn in ('PropList.txt', 'DerivedCoreProperties.txt', 'emoji/emoji-data.txt'):
    for lo, hi, rest in parse_ucd(UCD / fn):
        if not rest:
            continue
        name = rest[0]
        if name not in ES_BINARY_PROPERTIES:
            continue
        binary.setdefault(name, []).append((lo, hi))
# Дополнительные ES binary properties, которые UCD выносит в отдельные файлы:
# Bidi_Mirrored — extracted/DerivedBinaryProperties.txt, а
# Changes_When_NFKC_Casefolded — DerivedNormalizationProps.txt (там же есть
# не-ES свойства вроде NFC_QC, поэтому берём только разрешённые имена).
# EN: Additional ES binary properties stored by UCD in separate files:
# Bidi_Mirrored (extracted/DerivedBinaryProperties.txt) and
# Changes_When_NFKC_Casefolded (DerivedNormalizationProps.txt; that file also
# contains non-ES properties such as NFC_QC, so filter by allowed names).
extra_binary = {'Bidi_Mirrored', 'Changes_When_NFKC_Casefolded'}
for fn in ('extracted/DerivedBinaryProperties.txt',
           'DerivedNormalizationProps.txt'):
    for lo, hi, rest in parse_ucd(UCD / fn):
        if rest and rest[0] in extra_binary and rest[0] in ES_BINARY_PROPERTIES:
            binary.setdefault(rest[0], []).append((lo, hi))
for k in list(binary):
    binary[k] = merge(binary[k])
# Special ES properties.
binary['Any'] = [(0, 0x10FFFF)]
binary['Assigned'] = gc_ranges['Assigned']
binary['ASCII'] = [(0, 0x7F)]

# Binary property aliases from PropertyAliases.txt.
binary_alias = {}
for short, long, extra in parse_aliases(UCD / 'PropertyAliases.txt'):
    names = [short, long] + extra
    target = long if long in binary else (short if short in binary else None)
    if target:
        for n in names:
            binary_alias[n] = target
for n in ('Any', 'Assigned', 'ASCII'):
    binary_alias.setdefault(n, n)

# --- Simple case folding (CaseFolding.txt statuses C/S, full planes) --------
fold_pairs = load_simple_fold_pairs()
fold_by_source = sorted(fold_pairs, key=lambda x: (x[0], x[1]))
fold_by_target = sorted(fold_pairs, key=lambda x: (x[1], x[0]))

# --- Build sets and aliases -------------------------------------------------
sets = []          # list of (canonical_name, ranges)
set_id = {}

def add_set(name, ranges):
    if name in set_id:
        return set_id[name]
    sid = len(sets)
    set_id[name] = sid
    sets.append((name, merge(ranges)))
    return sid

gc_alias = {}
for line in (UCD / 'PropertyValueAliases.txt').read_text(encoding='utf-8').splitlines():
    line = line.split('#', 1)[0].strip()
    if not line:
        continue
    f = [x.strip() for x in line.split(';')]
    if not f or f[0] != 'gc':
        continue
    short = f[1]
    names = [short] + [x for x in f[2:] if x]
    for n in names:
        gc_alias[n] = short
for short, rr in gc_ranges.items():
    add_set('gc:' + short, rr)
    gc_alias.setdefault(short, short)
for n, short in gc_alias.items():
    if 'gc:' + short in set_id:
        add_set('gc:' + n, gc_ranges.get(short, []))

for short, rr in script_ranges.items():
    add_set('sc:' + short, rr)
    add_set('scx:' + short, script_ext.get(short, rr))
for alias, short in script_aliases.items():
    if 'sc:' + short in set_id:
        add_set('sc:' + alias, script_ranges.get(short, []))
        add_set('scx:' + alias, script_ext.get(short, script_ranges.get(short, [])))

for name, rr in binary.items():
    add_set('bin:' + name, rr)
for alias, target in binary_alias.items():
    add_set('bin:' + alias, binary.get(target, []))

# flatten ranges per set
flat = []
starts = []
for sid, (name, rr) in enumerate(sets):
    starts.append(len(flat))
    for lo, hi in rr:
        flat.append((sid, lo, hi))
starts.append(len(flat))

alias_rows = []
for key, sid in set_id.items():
    alias_rows.append((key, sid))
alias_rows.sort(key=lambda x: x[0])

# --- Emit Pascal -----------------------------------------------------------
lines = []
lines.append('unit jsunicode;')
lines.append('{$mode objfpc}{$H+}')
lines.append('')
lines.append('{ jsunicode — сгенерированные таблицы Unicode для RegExp property escapes.')
lines.append('  Назначение: General_Category, Script, Script_Extensions, code-point')
lines.append(f'  binary properties (Unicode {UCD_VERSION} UCD) и простое сворачивание регистра')
lines.append('  (C/S simple case folding, BMP + non-BMP). Emoji string properties')
lines.append('  (RGI_Emoji/Basic_Emoji/Emoji_*_Sequence) не входят: для них нужен')
lines.append('  отдельный UCD-пакет emoji-sequences/zwj.')
lines.append('  Устройство: плоский массив ranges + стартовые индексы по set id; пары')
lines.append('  folding Source→Target, отсортированные по Source и по Target.')
lines.append('  Связи: используется jsregex для \\p{...}/\\P{...} и ignoreCase (u/v).')
lines.append('  EN: Generated Unicode tables for RegExp property escapes.')
lines.append('  EN: General_Category, Script, Script_Extensions, code-point binary')
lines.append(f'  EN: properties (Unicode {UCD_VERSION} UCD) and simple case folding (C/S,')
lines.append('  EN: BMP + non-BMP). Emoji string properties are excluded (separate')
lines.append('  EN: UCD sequence package is absent). Flat range array + fold pairs')
lines.append('  EN: sorted by Source and Target. Used by jsregex. }')
lines.append('')
lines.append('interface')
lines.append('')
lines.append('uses SysUtils;')
lines.append('')
lines.append('type')
lines.append('  TJSUnicodeRange = record')
lines.append('    SetId: LongWord;')
lines.append('    Lo, Hi: LongWord;')
lines.append('  end;')
lines.append('')
lines.append('const')
lines.append(f'  JSUnicodeDataVersion = \'{UCD_VERSION}\';')
lines.append(f'  JSUnicodeSetCount = {len(sets)};')
lines.append(f'  JSUnicodeRangeCount = {len(flat)};')
lines.append(f'  JSUnicodeAliasCount = {len(alias_rows)};')
lines.append(f'  JSUnicodeFoldCount = {len(fold_pairs)};')
lines.append('')
lines.append('function JSUnicodeSetHas(ASetId: Integer; ACodePoint: LongWord): Boolean;')
lines.append('function JSUnicodeSetRangeCount(ASetId: Integer): Integer;')
lines.append('function JSUnicodeSetRangeLo(ASetId, AIndex: Integer): LongWord;')
lines.append('function JSUnicodeSetRangeHi(ASetId, AIndex: Integer): LongWord;')
lines.append('function JSUnicodeResolveProperty(const AProperty, AValue: UnicodeString;')
lines.append('  out ASetId: Integer): Boolean;')
lines.append('function JSUnicodeSimpleFold(ACodePoint: LongWord): LongWord;')
lines.append('function JSUnicodeFoldEntrySource(AIndex: Integer): LongWord;')
lines.append('function JSUnicodeFoldEntryTarget(AIndex: Integer): LongWord;')
lines.append('function JSUnicodeFoldMemberCount(ATarget: LongWord): Integer;')
lines.append('function JSUnicodeFoldMember(ATarget: LongWord; AIndex: Integer): LongWord;')
lines.append('function JSUnicodeSetHasFolded(ASetId: Integer; ACodePoint: LongWord): Boolean;')
lines.append('function JSUnicodeSetHasFoldedComplement(ASetId: Integer;')
lines.append('  ACodePoint: LongWord): Boolean;')
lines.append('')
lines.append('implementation')
lines.append('')
lines.append('const')
lines.append(f'  JSUnicodeRanges: array[0..{len(flat)-1}] of TJSUnicodeRange = (')
for i, (sid, lo, hi) in enumerate(flat):
    comma = ',' if i + 1 < len(flat) else ''
    lines.append(f'    (SetId: {sid}; Lo: ${lo:04X}; Hi: ${hi:04X}){comma}')
lines.append('  );')
lines.append('')
lines.append(f'  JSUnicodeSetStart: array[0..{len(sets)}] of LongInt = (')
for i in range(0, len(sets) + 1, 12):
    chunk = starts[i:i+12]
    lines.append('    ' + ', '.join(str(x) for x in chunk) + (', ' if i + 12 < len(sets) + 1 else ''))
lines.append('  );')
lines.append('')
# Alias keys with set ids. Use two parallel arrays to avoid record-string consts.
lines.append(f'  JSUnicodeAliasNames: array[0..{len(alias_rows)-1}] of AnsiString = (')
for i in range(0, len(alias_rows), 4):
    chunk = [alias_rows[j][0] for j in range(i, min(i+4, len(alias_rows)))]
    lines.append('    ' + ', '.join("'" + x.replace("'", "''") + "'" for x in chunk) + (',' if i + 4 < len(alias_rows) else ''))
lines.append('  );')
lines.append('')
lines.append(f'  JSUnicodeAliasSetIds: array[0..{len(alias_rows)-1}] of LongWord = (')
for i in range(0, len(alias_rows), 12):
    chunk = [alias_rows[j][1] for j in range(i, min(i+12, len(alias_rows)))]
    lines.append('    ' + ', '.join(str(x) for x in chunk) + (',' if i + 12 < len(alias_rows) else ''))
lines.append('  );')
lines.append('')
lines.extend(emit_qword_folds('JSUnicodeFoldsBySource', fold_by_source))
lines.append('')
lines.extend(emit_qword_folds('JSUnicodeFoldsByTarget', fold_by_target))
lines.append('')
lines.append('function FindAlias(const AName: AnsiString): Integer;')
lines.append('var')
lines.append('  L, R, M: Integer;')
lines.append('  Cmp: Integer;')
lines.append('begin')
lines.append('  L := 0;')
lines.append('  R := JSUnicodeAliasCount - 1;')
lines.append('  while L <= R do')
lines.append('  begin')
lines.append('    M := (L + R) div 2;')
lines.append('    Cmp := CompareStr(AName, JSUnicodeAliasNames[M]);')
lines.append('    if Cmp = 0 then')
lines.append('      Exit(M)')
lines.append('    else if Cmp < 0 then')
lines.append('      R := M - 1')
lines.append('    else')
lines.append('      L := M + 1;')
lines.append('  end;')
lines.append('  Result := -1;')
lines.append('end;')
lines.append('')
lines.append('function SetIdFor(const AName: AnsiString): Integer;')
lines.append('var')
lines.append('  I: Integer;')
lines.append('begin')
lines.append('  I := FindAlias(AName);')
lines.append('  if I < 0 then')
lines.append('    Exit(-1);')
lines.append('  Result := Integer(JSUnicodeAliasSetIds[I]);')
lines.append('end;')
lines.append('')
lines.append('function JSUnicodeSetHas(ASetId: Integer; ACodePoint: LongWord): Boolean;')
lines.append('var')
lines.append('  L, R, M: Integer;')
lines.append('begin')
lines.append('  Result := False;')
lines.append('  if (ASetId < 0) or (ASetId >= JSUnicodeSetCount) then')
lines.append('    Exit;')
lines.append('  L := JSUnicodeSetStart[ASetId];')
lines.append('  R := JSUnicodeSetStart[ASetId + 1] - 1;')
lines.append('  while L <= R do')
lines.append('  begin')
lines.append('    M := (L + R) div 2;')
lines.append('    if ACodePoint < JSUnicodeRanges[M].Lo then')
lines.append('      R := M - 1')
lines.append('    else if ACodePoint > JSUnicodeRanges[M].Hi then')
lines.append('      L := M + 1')
lines.append('    else')
lines.append('      Exit(True);')
lines.append('  end;')
lines.append('end;')
lines.append('')
lines.append('function JSUnicodeSetRangeCount(ASetId: Integer): Integer;')
lines.append('begin')
lines.append('  if (ASetId < 0) or (ASetId >= JSUnicodeSetCount) then')
lines.append('    Exit(0);')
lines.append('  Result := JSUnicodeSetStart[ASetId + 1] - JSUnicodeSetStart[ASetId];')
lines.append('end;')
lines.append('')
lines.append('function JSUnicodeSetRangeLo(ASetId, AIndex: Integer): LongWord;')
lines.append('begin')
lines.append('  Result := JSUnicodeRanges[JSUnicodeSetStart[ASetId] + AIndex].Lo;')
lines.append('end;')
lines.append('')
lines.append('function JSUnicodeSetRangeHi(ASetId, AIndex: Integer): LongWord;')
lines.append('begin')
lines.append('  Result := JSUnicodeRanges[JSUnicodeSetStart[ASetId] + AIndex].Hi;')
lines.append('end;')
lines.append('')
lines.append("""function JSUnicodeSimpleFold(ACodePoint: LongWord): LongWord;
var
  L, R, M: Integer;
  V: QWord;
  S: LongWord;
begin
  if ACodePoint < 128 then
  begin
    if (ACodePoint >= Ord('A')) and (ACodePoint <= Ord('Z')) then
      Exit(ACodePoint + 32);
    Exit(ACodePoint);
  end;
  L := 0;
  R := JSUnicodeFoldCount - 1;
  while L <= R do
  begin
    M := (L + R) div 2;
    V := JSUnicodeFoldsBySource[M];
    S := LongWord(V and $FFFFFFFF);
    if ACodePoint < S then
      R := M - 1
    else if ACodePoint > S then
      L := M + 1
    else
      Exit(LongWord(V shr 32));
  end;
  Result := ACodePoint;
end;

function JSUnicodeFoldEntrySource(AIndex: Integer): LongWord;
begin
  Result := LongWord(JSUnicodeFoldsByTarget[AIndex] and $FFFFFFFF);
end;

function JSUnicodeFoldEntryTarget(AIndex: Integer): LongWord;
begin
  Result := LongWord(JSUnicodeFoldsByTarget[AIndex] shr 32);
end;

function FoldGroupStart(ATarget: LongWord): Integer;
var
  L, R, M: Integer;
  T: LongWord;
begin
  L := 0;
  R := JSUnicodeFoldCount - 1;
  while L <= R do
  begin
    M := (L + R) div 2;
    T := LongWord(JSUnicodeFoldsByTarget[M] shr 32);
    if ATarget < T then
      R := M - 1
    else if ATarget > T then
      L := M + 1
    else
    begin
      while (M > 0) and
        (LongWord(JSUnicodeFoldsByTarget[M - 1] shr 32) = ATarget) do
        Dec(M);
      Exit(M);
    end;
  end;
  Result := -1;
end;

function JSUnicodeFoldMemberCount(ATarget: LongWord): Integer;
var
  I: Integer;
begin
  I := FoldGroupStart(ATarget);
  Result := 1;
  if I < 0 then
    Exit;
  while (I < JSUnicodeFoldCount) and
    (LongWord(JSUnicodeFoldsByTarget[I] shr 32) = ATarget) do
  begin
    Inc(Result);
    Inc(I);
  end;
end;

function JSUnicodeFoldMember(ATarget: LongWord; AIndex: Integer): LongWord;
var
  I: Integer;
begin
  if AIndex <= 0 then
    Exit(ATarget);
  I := FoldGroupStart(ATarget);
  if I < 0 then
    Exit(ATarget);
  Inc(I, AIndex - 1);
  if (I < JSUnicodeFoldCount) and
    (LongWord(JSUnicodeFoldsByTarget[I] shr 32) = ATarget) then
    Result := LongWord(JSUnicodeFoldsByTarget[I] and $FFFFFFFF)
  else
    Result := ATarget;
end;

function JSUnicodeSetHasFolded(ASetId: Integer;
  ACodePoint: LongWord): Boolean;
var
  T: LongWord;
  I, N: Integer;
begin
  T := JSUnicodeSimpleFold(ACodePoint);
  if JSUnicodeSetHas(ASetId, T) then
    Exit(True);
  N := JSUnicodeFoldMemberCount(T);
  for I := 1 to N - 1 do
    if JSUnicodeSetHas(ASetId, JSUnicodeFoldMember(T, I)) then
      Exit(True);
  Result := False;
end;

function JSUnicodeSetHasFoldedComplement(ASetId: Integer;
  ACodePoint: LongWord): Boolean;
var
  T: LongWord;
  I, N: Integer;
begin
  T := JSUnicodeSimpleFold(ACodePoint);
  if not JSUnicodeSetHas(ASetId, T) then
    Exit(True);
  N := JSUnicodeFoldMemberCount(T);
  for I := 1 to N - 1 do
    if not JSUnicodeSetHas(ASetId, JSUnicodeFoldMember(T, I)) then
      Exit(True);
  Result := False;
end;

function JSUnicodeResolveProperty(const AProperty, AValue: UnicodeString;
  out ASetId: Integer): Boolean;
var
  P, V: AnsiString;""")
lines.append('  Id: Integer;')
lines.append('begin')
lines.append('  ASetId := -1;')
lines.append('  P := AnsiString(AProperty);')
lines.append('  V := AnsiString(AValue);')
lines.append('  if P = \'\' then')
lines.append('  begin')
lines.append('    Id := SetIdFor(\'bin:\' + V);')
lines.append('    if Id < 0 then')
lines.append('      Id := SetIdFor(\'gc:\' + V);')
lines.append('    if Id < 0 then')
lines.append('      Id := SetIdFor(\'sc:\' + V);')
lines.append('    if Id < 0 then')
lines.append('      Exit(False);')
lines.append('    ASetId := Id;')
lines.append('    Exit(True);')
lines.append('  end;')
lines.append('  if (P = \'gc\') or (P = \'General_Category\') then')
lines.append('    Id := SetIdFor(\'gc:\' + V)')
lines.append('  else if (P = \'sc\') or (P = \'Script\') then')
lines.append('    Id := SetIdFor(\'sc:\' + V)')
lines.append('  else if (P = \'scx\') or (P = \'Script_Extensions\') then')
lines.append('    Id := SetIdFor(\'scx:\' + V)')
lines.append('  else if V = \'\' then')
lines.append('    Id := SetIdFor(\'bin:\' + P)')
lines.append('  else')
lines.append('    Id := -1;')
lines.append('  if Id < 0 then')
lines.append('    Exit(False);')
lines.append('  ASetId := Id;')
lines.append('  Result := True;')
lines.append('end;')
lines.append('')
lines.append('end.')
OUT.write_text('\n'.join(lines) + '\n', encoding='utf-8')
print('sets', len(sets), 'ranges', len(flat), 'aliases', len(alias_rows))
print('wrote', OUT)
