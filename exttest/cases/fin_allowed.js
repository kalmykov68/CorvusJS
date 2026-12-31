function probe(v) { return v; }
function run() {
  var o = {a: 1, true: 7};
  var obj = {true: 42};
  var r;
  for (r = probe("a" in o); false; ) {}
  if (r !== true) throw new Error("call args");
  for (r = obj["a" in o]; false; ) {}
  if (r !== 42) throw new Error("computed member");
  for (r = (o?.["a" in o]); false; ) {}
  if (r !== 7) throw new Error("optional computed member");
  for (r = `${"a" in o}`; false; ) {}
  if (r !== "true") throw new Error("template");
  function tag(s, v) { return v; }
  for (r = tag`${"a" in o}`; false; ) {}
  if (r !== true) throw new Error("tagged template");
  function C(v) { this.v = v; }
  for (r = new C("a" in o).v; false; ) {}
  if (r !== true) throw new Error("new arguments");
  return "fin-ok";
}
print(run());
