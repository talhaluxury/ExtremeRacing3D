# Extreme Racing 3D - online server

Needs Node 18+. Local test: `cd server && npm install && node server.js` (port 8080).

## Put it online (free, from a phone browser) - Render.com
1. render.com -> sign in with GitHub.
2. New + -> Blueprint -> choose the ExtremeRacing3D repo (render.yaml is in the repo root).
   (or New + -> Web Service: Root Directory `server`, Build `npm install`, Start `node server.js`, Free plan)
3. When it is "Live", copy the address, e.g. https://extreme-racing-server.onrender.com
4. In the game: ONLINE -> SERVER box -> type  wss://extreme-racing-server.onrender.com
   (same address, but start with wss:// instead of https://)

The free plan sleeps after ~15 minutes without players; the first connection then
takes about a minute to wake it up.

## Google login
1. console.cloud.google.com > new project > APIs & Services > OAuth consent screen (External) > publish.
2. Credentials > Create credentials > OAuth client ID > "Web application".
3. Authorized JavaScript origins: your server address, e.g. https://extreme-racing-server.onrender.com
4. Copy the Client ID, then on Render: service > Environment > GOOGLE_CLIENT_ID = that ID. Save (it redeploys).
