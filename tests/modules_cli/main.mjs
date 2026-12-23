import def, { value, add } from './dep.js';
import data from './data.json' with { type: 'json' };
const delayed = await new Promise(resolve => setTimeout(() => resolve(2), 10));
print('sum', add(value, delayed), def.name, data.answer,
  import.meta.url.endsWith('/main.mjs'));
