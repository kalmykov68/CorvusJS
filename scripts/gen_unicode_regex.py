#!/usr/bin/env python3
"""Generate jsunicode.pas from the system Unicode Character Database.

The generated unit contains compact range tables for General_Category,
Script, Script_Extensions and code-point binary properties, plus exact alias
maps used by RegExp property escapes. Emoji string properties (RGI_Emoji,
Basic_Emoji, ...) are intentionally not included.
"""
from pathlib import Path
import re

UCD = Path('/usr/share/unicode')
OUT = Path('src/jsunicode.pas')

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
gc_ranges['Cn'] = complement(assigned)
gc_ranges['Assigned'] = merge(assigned)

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
script_ext = {k: list(v) for k, v in script_ranges.items()}
for lo, hi, rest in parse_ucd(UCD / 'ScriptExtensions.txt'):
    for name in rest[0].split():
        short = script_aliases.get(name, name)
        script_ext.setdefault(short, []).append((lo, hi))
for k in list(script_ext):
    script_ext[k] = merge(script_ext[k])

# --- Binary code-point properties -----------------------------------------
binary = {}
for fn in ('PropList.txt', 'DerivedCoreProperties.txt', 'emoji/emoji-data.txt'):
    for lo, hi, rest in parse_ucd(UCD / fn):
        if not rest:
            continue
        name = rest[0]
        binary.setdefault(name, []).append((lo, hi))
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
lines.append('  Назначение: General_Category, Script, Script_Extensions и code-point')
lines.append('  binary properties (Unicode 15.1 UCD), без emoji string properties.')
lines.append('  Устройство: плоский массив ranges + стартовые индексы по set id.')
lines.append('  Связи: используется jsregex для \\p{...}/\\P{...}.')
lines.append('  EN: Generated Unicode tables for RegExp property escapes.')
lines.append('  EN: General_Category, Script, Script_Extensions and code-point binary')
lines.append('  EN: properties (Unicode 15.1 UCD), excluding emoji string properties.')
lines.append('  EN: Flat range array plus per-set start indices. Used by jsregex. }')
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
lines.append(f'  JSUnicodeDataVersion = \'15.1.0\';')
lines.append(f'  JSUnicodeSetCount = {len(sets)};')
lines.append(f'  JSUnicodeRangeCount = {len(flat)};')
lines.append(f'  JSUnicodeAliasCount = {len(alias_rows)};')
lines.append('')
lines.append('function JSUnicodeSetHas(ASetId: Integer; ACodePoint: LongWord): Boolean;')
lines.append('function JSUnicodeSetRangeCount(ASetId: Integer): Integer;')
lines.append('function JSUnicodeSetRangeLo(ASetId, AIndex: Integer): LongWord;')
lines.append('function JSUnicodeSetRangeHi(ASetId, AIndex: Integer): LongWord;')
lines.append('function JSUnicodeResolveProperty(const AProperty, AValue: UnicodeString;')
lines.append('  out ASetId: Integer): Boolean;')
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
lines.append('function JSUnicodeResolveProperty(const AProperty, AValue: UnicodeString;')
lines.append('  out ASetId: Integer): Boolean;')
lines.append('var')
lines.append('  P, V: AnsiString;')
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
