// Protocol conformance test. Works against ANY server speaking the Extreme Racing
// protocol (the Node reference server or the Kotlin server on the phone).
// Usage: node test/protocol_test.js ws://127.0.0.1:8080 [4]
//   NODE_PATH must point at a folder containing the "ws" module (npm install in /server).
const WebSocket = require("ws");
const URL = process.argv[2] || "ws://127.0.0.1:8080";
const MAX = parseInt(process.argv[3] || "4");
let pass = 0, fail = 0;
function ok(c, name) { if (c) { pass++; console.log("  PASS", name); } else { fail++; console.log("  FAIL", name); } }
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

function client() {
  const ws = new WebSocket(URL);
  const c = { ws, msgs: [], id: -1 };
  ws.on("message", (d) => { const m = JSON.parse(d.toString()); c.msgs.push(m); if (m.t === "hello") c.id = m.id; });
  c.open = new Promise((res, rej) => { ws.on("open", res); ws.on("error", rej); });
  c.send = (o) => ws.send(JSON.stringify(o));
  c.last = (t) => [...c.msgs].reverse().find((m) => m.t === t);
  c.count = (t) => c.msgs.filter((m) => m.t === t).length;
  c.wait = async (t, ms = 2000, from = 0) => {
    const end = Date.now() + ms;
    while (Date.now() < end) { const m = c.msgs.slice(from).find((x) => x.t === t); if (m) return m; await sleep(15); }
    return null;
  };
  return c;
}
const prof = (n) => ({ name: n, car: "gt", col: [0.1, 0.2, 0.3] });

(async () => {
  console.log("Server:", URL, " max players:", MAX);
  const a = client(); await a.open; await sleep(100);
  ok(a.last("hello") && a.last("hello").id > 0, "hello carries an id");

  a.send({ t: "create", ...prof("ALICE") });
  const r1 = await a.wait("room");
  ok(r1 && /^[A-HJ-NP-Z2-9]{4}$/.test(r1.code), "create returns 4-char room code");
  ok(r1 && r1.host === a.id && r1.players.length === 1 && r1.laps === 3 && r1.phase === "lobby", "room has host, 1 player, 3 laps, lobby");
  const code = r1.code;

  a.send({ t: "join", code: "ZZZZ", ...prof("X") });
  ok(!!(await a.wait("err")), "joining an unknown room gives err");

  const others = [];
  for (let i = 1; i < MAX; i++) {
    const c = client(); await c.open; others.push(c);
    c.send({ t: "join", code: code.toLowerCase(), ...prof("P" + i) });
    ok(!!(await c.wait("room")), "player " + (i + 1) + " joins (lowercase code accepted)");
  }
  await sleep(150);
  ok(a.last("room").players.length === MAX, "host sees " + MAX + " players");

  const extra = client(); await extra.open;
  extra.send({ t: "join", code, ...prof("EXTRA") });
  const e = await extra.wait("err");
  ok(e && /FULL/i.test(e.msg), "player " + (MAX + 1) + " is rejected with ROOM IS FULL");
  extra.ws.close();

  // setup: only host
  others[0].send({ t: "setup", track: 5, laps: 9 }); await sleep(150);
  ok(a.last("room").track === 0, "non-host setup ignored");
  a.send({ t: "setup", track: 2, laps: 5 }); await sleep(150);
  ok(a.last("room").track === 2 && a.last("room").laps === 5, "host setup applied");
  a.send({ t: "setup", track: 999, laps: 999 }); await sleep(150);
  ok(a.last("room").track === 20 && a.last("room").laps === 30, "setup values clamped");

  // start refused until ready
  const mark = a.msgs.length;
  a.send({ t: "start" });
  ok(!!(await a.wait("err", 1000, mark)), "start refused while players not ready");
  for (const c of others) { c.send({ t: "ready", v: true }); }
  await sleep(200);
  others[0].send({ t: "start" }); await sleep(150);
  ok(a.count("load") === 0, "non-host cannot start");
  a.send({ t: "start" });
  const ld = await a.wait("load");
  ok(ld && ld.track === 20 && ld.order.length === MAX, "load message has track, laps, grid order");

  // begin only after everyone loaded
  a.send({ t: "loaded" }); for (const c of others.slice(0, -1)) c.send({ t: "loaded" });
  await sleep(300);
  ok(a.count("begin") === 0, "no begin while one player still loading");
  others[others.length - 1].send({ t: "loaded" });
  ok(!!(await a.wait("begin")) && !!(await others[0].wait("begin")), "begin once all loaded");

  // state relay
  a.send({ t: "s", p: [1, 2, 3], q: [0, 0, 0, 1], v: [1.5, 0, 12.5], st: 0.3 });
  const s = await others[0].wait("s");
  ok(s && s.id === a.id && s.v[2] === 12.5 && s.p[2] === 3, "state relayed to others with sender id");
  await sleep(100);
  ok(a.count("s") === 0, "state not echoed to sender");

  // disconnect mid-race: others continue
  const leaver = others[others.length - 1];
  const m2 = a.msgs.length;
  leaver.ws.terminate();
  const left = await a.wait("left", 2000, m2);
  ok(left && left.id === leaver.id, "left message sent when a racer disconnects");
  a.send({ t: "s", p: [9, 9, 9], q: [0, 0, 0, 1], v: [0, 0, 1], st: 0 });
  ok(!!(await others[0].wait("s", 1000)), "remaining racers still receive state");

  // race end -> back to lobby
  for (const c of [a, ...others.slice(0, -1)]) c.send({ t: "end" });
  await sleep(300);
  ok(a.last("room").phase === "lobby" && a.last("room").players.every((p) => !p.ready), "all ended -> lobby, ready cleared");

  // host leaves -> host passes on
  a.send({ t: "leave" }); await sleep(200);
  const rr = others[0].last("room");
  ok(rr && rr.host !== a.id, "host migrates when host leaves");

  // garbage must not crash the server
  const g = client(); await g.open;
  g.ws.send("not json"); g.ws.send("{\"t\":\"nope\"}"); g.ws.send("[]"); g.ws.send("null");
  await sleep(200);
  const g2 = client(); await g2.open; await sleep(100);
  ok(!!g2.last("hello"), "server survives garbage input");

  console.log(`\n${pass} passed, ${fail} failed`);
  process.exit(fail ? 1 : 0);
})().catch((e) => { console.error("TEST ERROR", e.message); process.exit(2); });
