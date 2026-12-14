var ws = '\u1680\u2000\u200A\u3000\uFEFF';
print(/^\s+$/.test(ws));
print(/\S/.test('\u2000'), /[\s]/.test('\u3000'), /[\S]/.test('\uFEFF'));
print(('\u2000x\u3000').trim() === 'x');
print(parseInt('\u20005'));
print(/[a-z0-9]/i.test('A'), /[0-9a-z]/i.test('Z'));
