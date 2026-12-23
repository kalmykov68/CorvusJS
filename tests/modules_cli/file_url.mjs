const base = import.meta.url.slice(0, import.meta.url.lastIndexOf('/') + 1);
const ns = await import(base + 'dep.js');
print('fileurl', ns.value, import.meta.url.startsWith('file://'));
