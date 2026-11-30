// EXTREME RACING 3D - online server.
// Rooms with a 4-letter code, a lobby, and a relay for car states.
// Every player drives their own car; the server only passes states around.
console.log("starting... node " + process.version + " PORT=" + process.env.PORT);
process.on("uncaughtException", (e) => console.log("UNCAUGHT", e));
process.on("unhandledRejection", (e) => console.log("UNHANDLED", e));
const http = require("http");
const crypto = require("crypto");
const { WebSocketServer } = require("ws");

const PORT = process.env.PORT || 8080;
const MAX_PLAYERS = 8;
const LOAD_TIMEOUT_MS = 45000;
const LETTERS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";

// ---------------------------------------------------------------- Google login
// Game opens /login?c=CODE in the browser, the player taps the Google button,
// the server checks the Google token and the game collects a signed session token.
const CLIENT_ID = process.env.GOOGLE_CLIENT_ID || "";
const SECRET = process.env.SESSION_SECRET || crypto.randomBytes(16).toString("hex");
const SESSION_DAYS = 60;
const pendingLogins = new Map(); // code -> {token, name, exp}

function b64(s) { return Buffer.from(s).toString("base64url"); }
function signToken(user) {
  const body = b64(JSON.stringify({ sub: user.sub, name: user.name, exp: Date.now() + SESSION_DAYS * 86400000 }));
  const sig = crypto.createHmac("sha256", SECRET).update(body).digest("base64url");
  return body + "." + sig;
}
function checkToken(tok) {
  const [body, sig] = String(tok || "").split(".");
  if (!body || !sig) return null;
  const good = crypto.createHmac("sha256", SECRET).update(body).digest("base64url");
  if (sig.length !== good.length || !crypto.timingSafeEqual(Buffer.from(sig), Buffer.from(good))) return null;
  try {
    const u = JSON.parse(Buffer.from(body, "base64url").toString());
    return u.exp > Date.now() ? u : null;
  } catch (e) { return null; }
}
async function verifyGoogle(credential) {
  const r = await fetch("https://oauth2.googleapis.com/tokeninfo?id_token=" + encodeURIComponent(credential));
  if (!r.ok) return null;
  const t = await r.json();
  if (t.aud !== CLIENT_ID) return null;
  if (String(t.email_verified) !== "true") return null;
  const first = String(t.given_name || t.name || "PLAYER");
  return { sub: String(t.sub), name: first };
}
function readBody(req) {
  return new Promise((ok) => {
    let b = "";
    req.on("data", (c) => { b += c; if (b.length > 20000) req.destroy(); });
    req.on("end", () => ok(b));
  });
}
function json(res, code, obj) {
  res.writeHead(code, { "Content-Type": "application/json" });
  res.end(JSON.stringify(obj));
}
const LOGIN_PAGE = (code) => `<!doctype html><html><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>Extreme Racing 3D</title>
<script src="https://accounts.google.com/gsi/client" async defer></script>
<style>body{margin:0;min-height:100vh;display:flex;flex-direction:column;align-items:center;justify-content:center;
background:#0b0b0f;color:#fff;font-family:sans-serif;text-align:center;padding:16px}
h1{color:#e5202a;letter-spacing:2px}#m{margin-top:20px;font-size:18px}</style></head><body>
<h1>EXTREME RACING 3D</h1><p>Sign in with Google to race online</p>
<div id="g_id_onload" data-client_id="${CLIENT_ID}" data-callback="onCred" data-auto_prompt="false"></div>
<div class="g_id_signin" data-type="standard" data-size="large" data-theme="filled_black" data-text="signin_with" data-shape="pill"></div>
<div id="m"></div>
<script>
function onCred(r){
  document.getElementById("m").textContent="Please wait...";
  fetch("/auth/google",{method:"POST",headers:{"Content-Type":"application/json"},
    body:JSON.stringify({c:${JSON.stringify(code)},credential:r.credential})})
  .then(x=>x.json()).then(j=>{document.getElementById("m").textContent=j.ok?"Done! Go back to the game.":("Failed: "+(j.err||""));})
  .catch(()=>{document.getElementById("m").textContent="Network error, try again.";});
}
</script></body></html>`;

const server = http.createServer(async (req, res) => {
  const u = new URL(req.url, "http://x");
  try {
    if (u.pathname === "/auth/start" && req.method === "POST") {
      const code = crypto.randomBytes(6).toString("hex");
      pendingLogins.set(code, { token: null, name: "", exp: Date.now() + 600000 });
      return json(res, 200, { code, enabled: !!CLIENT_ID });
    }
    if (u.pathname === "/login") {
      const c = u.searchParams.get("c") || "";
      if (!CLIENT_ID) { res.writeHead(200, { "Content-Type": "text/plain" }); return res.end("Server has no GOOGLE_CLIENT_ID set."); }
      if (!pendingLogins.has(c)) { res.writeHead(200, { "Content-Type": "text/plain" }); return res.end("Login link expired. Press Sign in again in the game."); }
      res.writeHead(200, { "Content-Type": "text/html" });
      return res.end(LOGIN_PAGE(c));
    }
    if (u.pathname === "/auth/google" && req.method === "POST") {
      let b; try { b = JSON.parse(await readBody(req)); } catch (e) { return json(res, 400, { ok: false, err: "bad request" }); }
      const p = pendingLogins.get(String(b.c));
      if (!p) return json(res, 400, { ok: false, err: "link expired" });
      const user = await verifyGoogle(String(b.credential || ""));
      if (!user) return json(res, 401, { ok: false, err: "google check failed" });
      p.token = signToken(user); p.name = user.name;
      return json(res, 200, { ok: true });
    }
    if (u.pathname === "/auth/poll") {
      const c = u.searchParams.get("c") || "";
      const p = pendingLogins.get(c);
      if (!p || p.exp < Date.now()) { pendingLogins.delete(c); return json(res, 200, { ok: false, expired: true }); }
      if (!p.token) return json(res, 200, { ok: false });
      pendingLogins.delete(c);
      return json(res, 200, { ok: true, token: p.token, name: p.name });
    }
  } catch (e) { return json(res, 500, { ok: false, err: "server error" }); }
  res.writeHead(200, { "Content-Type": "text/plain" });
  res.end("EXTREME RACING 3D server is running. Rooms: " + rooms.size);
});
const wss = new WebSocketServer({ server });
const rooms = new Map();
let nextId = 1;

function newCode() {
  let s;
  do {
    s = "";
    for (let i = 0; i < 4; i++) s += LETTERS[Math.floor(Math.random() * LETTERS.length)];
  } while (rooms.has(s));
  return s;
}

function send(ws, obj) {
  if (ws.readyState === 1) ws.send(JSON.stringify(obj));
}

function broadcast(room, obj, exceptId) {
  const text = JSON.stringify(obj);
  for (const p of room.players.values()) {
    if (p.id !== exceptId && p.ws.readyState === 1) p.ws.send(text);
  }
}

function roomMsg(room) {
  return {
    t: "room",
    code: room.code,
    host: room.hostId,
    track: room.track,
    laps: room.laps,
    phase: room.phase,
    players: [...room.players.values()].map((p) => ({
      id: p.id, name: p.name, car: p.car, col: p.col, ready: p.ready,
    })),
  };
}

function cleanName(s) {
  s = String(s || "PLAYER").replace(/[^\w \-.]/g, "").trim().slice(0, 12);
  return s || "PLAYER";
}

function setProfile(p, m) {
  p.name = cleanName(p.user ? p.user.name : m.name);
  p.car = String(m.car || "").slice(0, 40);
  p.col = Array.isArray(m.col) && m.col.length === 3 ? m.col.map((x) => Math.max(0, Math.min(1, Number(x) || 0))) : [0.8, 0.1, 0.1];
}

function leaveRoom(p) {
  const room = p.room;
  if (!room) return;
  p.room = null;
  room.players.delete(p.id);
  room.loaded.delete(p.id);
  room.returned.delete(p.id);
  if (room.players.size === 0) {
    clearTimeout(room.timer);
    rooms.delete(room.code);
    return;
  }
  if (room.hostId === p.id) room.hostId = room.players.keys().next().value;
  broadcast(room, { t: "left", id: p.id });
  broadcast(room, roomMsg(room));
  if (room.phase === "loading") maybeBegin(room);
  if (room.phase === "racing") maybeBackToLobby(room);
}

function maybeBegin(room) {
  if (room.phase !== "loading") return;
  for (const id of room.players.keys()) if (!room.loaded.has(id)) return;
  beginRace(room);
}

function beginRace(room) {
  clearTimeout(room.timer);
  room.phase = "racing";
  room.returned.clear();
  broadcast(room, { t: "begin" });
}

function maybeBackToLobby(room) {
  for (const id of room.players.keys()) if (!room.returned.has(id)) return;
  room.phase = "lobby";
  for (const p of room.players.values()) p.ready = false;
  broadcast(room, roomMsg(room));
}

wss.on("connection", (ws) => {
  const p = { id: nextId++, ws, name: "PLAYER", car: "", col: [0.8, 0.1, 0.1], ready: false, room: null, alive: true };
  ws.on("pong", () => { p.alive = true; });
  send(ws, { t: "hello", id: p.id, login: !!CLIENT_ID });

  ws.on("message", (data) => {
    let m;
    try { m = JSON.parse(data.toString()); } catch (e) { return; }
    const room = p.room;
    if ((m.t === "create" || m.t === "join") && CLIENT_ID && !p.user) {
      return send(ws, { t: "err", msg: "SIGN IN WITH GOOGLE FIRST" });
    }
    switch (m.t) {
      case "auth": {
        const u = checkToken(m.token);
        if (u) { p.user = u; send(ws, { t: "authed", name: u.name }); }
        else send(ws, { t: "badauth" });
        break;
      }
      case "create": {
        leaveRoom(p);
        setProfile(p, m);
        const r = { code: newCode(), hostId: p.id, players: new Map(), track: 0, laps: 3,
                    phase: "lobby", loaded: new Set(), returned: new Set(), timer: null };
        rooms.set(r.code, r);
        p.room = r; p.ready = false;
        r.players.set(p.id, p);
        send(ws, roomMsg(r));
        break;
      }
      case "join": {
        const r = rooms.get(String(m.code || "").toUpperCase().trim());
        if (!r) return send(ws, { t: "err", msg: "ROOM NOT FOUND" });
        if (r === p.room) return;
        if (r.phase !== "lobby") return send(ws, { t: "err", msg: "RACE ALREADY STARTED" });
        if (r.players.size >= MAX_PLAYERS) return send(ws, { t: "err", msg: "ROOM IS FULL" });
        leaveRoom(p);
        setProfile(p, m);
        p.room = r; p.ready = false;
        r.players.set(p.id, p);
        broadcast(r, roomMsg(r));
        break;
      }
      case "ready":
        if (room && room.phase === "lobby") { p.ready = !!m.v; broadcast(room, roomMsg(room)); }
        break;
      case "setup":
        if (room && room.hostId === p.id && room.phase === "lobby") {
          room.track = Math.max(0, Math.min(20, parseInt(m.track) || 0));
          room.laps = Math.max(1, Math.min(30, parseInt(m.laps) || 3));
          broadcast(room, roomMsg(room));
        }
        break;
      case "start":
        if (room && room.hostId === p.id && room.phase === "lobby") {
          for (const q of room.players.values()) {
            if (q.id !== p.id && !q.ready) return send(ws, { t: "err", msg: "WAIT: " + q.name + " IS NOT READY" });
          }
          room.phase = "loading";
          room.loaded.clear();
          broadcast(room, { t: "load", track: room.track, laps: room.laps, order: [...room.players.keys()] });
          room.timer = setTimeout(() => beginRace(room), LOAD_TIMEOUT_MS);
        }
        break;
      case "loaded":
        if (room && room.phase === "loading") { room.loaded.add(p.id); maybeBegin(room); }
        break;
      case "s":
        if (room && room.phase === "racing") {
          broadcast(room, { t: "s", id: p.id, p: m.p, q: m.q, v: m.v, st: m.st, d: m.d }, p.id);
        }
        break;
      case "end":
        if (room && room.phase === "racing") { room.returned.add(p.id); maybeBackToLobby(room); }
        break;
      case "leave":
        leaveRoom(p);
        break;
    }
  });

  ws.on("close", () => leaveRoom(p));
  ws.on("error", () => {});
  ws._p = p;
});

// drop dead connections (phone went to sleep, etc.)
setInterval(() => {
  for (const [k, v] of pendingLogins) if (v.exp < Date.now()) pendingLogins.delete(k);
  for (const ws of wss.clients) {
    if (ws._p && !ws._p.alive) { ws.terminate(); continue; }
    if (ws._p) ws._p.alive = false;
    ws.ping();
  }
}, 20000);

server.on("error", (e) => console.log("LISTEN ERROR", e));
server.listen(Number(PORT), "0.0.0.0", () => console.log("Extreme Racing server on port " + PORT));
