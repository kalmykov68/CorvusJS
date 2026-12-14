var sum = 0;
for (var i = 0; i < 5; i++) sum += i;
print(sum);
var n = 0;
while (n < 3) { n++; }
print(n);
do { n--; } while (n > 0);
print(n);
var s = "";
for (var j = 0; j < 5; j++) { if (j === 2) continue; if (j === 4) break; s += j; }
print(s);
function sw(x) { switch (x) { case 1: return "one"; case 2: return "two"; default: return "other"; } }
print(sw(1), sw(2), sw(3));
