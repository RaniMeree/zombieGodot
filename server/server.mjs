// Local test server for the Godot client: the browser game's multiplayer relay (mp.mjs, copied
// unchanged with the src files it needs), on its own port and with its own world file
// (server/world.json), so nothing here touches the real server, the real world or anyone's save.
// Run: node server/server.mjs   ->  ws://127.0.0.1:8095/mp
import http from "node:http";
import { attachMultiplayer } from "./mp.mjs";

const server = http.createServer((req, res) => { res.writeHead(200, { "Content-Type": "text/plain" }); res.end("Dead City (Godot) test relay\n"); });
attachMultiplayer(server);
const PORT = process.env.PORT || 8095;
server.listen(PORT, "127.0.0.1", () => console.log(`Godot test relay on ws://127.0.0.1:${PORT}/mp`));
