var x = 1;
{
  let x = 2;
  print(x);
}
print(x);

let y = 3;
const z = 4;
print(y + z);

try { print(w); } catch (e) { print('tdz'); }
let w = 5;
print(w);

try { z = 9; } catch (e) { print('const'); }

for (let i = 0; i < 3; i++) print(i);

function f() {
  {
    let a = 7;
    return a;
  }
}
print(f());

try { let t = 1; throw 5; } catch (e) { print(e); }

while (true) {
  let q = 1;
  break;
}
print('ok');
