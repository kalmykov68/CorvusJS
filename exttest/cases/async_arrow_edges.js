function mustReject(code) {
  try {
    eval(code);
    return "ACCEPTED";
  } catch (e) {
    return e.name;
  }
}
function mustAccept(code) {
  try {
    return eval(code);
  } catch (e) {
    return "ERR:" + e.name;
  }
}
print(mustReject("(async(x)) => x"));
print(mustReject("(async)(x) => x"));
print(mustReject("async?.(x) => x"));
print(mustReject('"use strict"; async eval => 1'));
print(mustReject("let f = async await => 1;"));
print(mustReject("let f = async enum => 1;"));
print(mustAccept("typeof (async yield => 1)"));
print(mustAccept("typeof (async let => 1)"));
print(mustAccept("typeof (async static => 1)"));
print(mustAccept("typeof (async implements => 1)"));
print(mustAccept("typeof (async \\u0079ield => 1)"));
