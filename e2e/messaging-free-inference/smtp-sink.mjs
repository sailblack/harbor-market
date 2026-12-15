// Minimal local SMTP sink for the isolated Harbor test instance. Writes each mail to mails/.
import net from "node:net";
import fs from "node:fs";
const dir = (process.env.HARBOR_E2E_DIR || "/workspace/harbor-messaging-e2e") + "/mails";
fs.mkdirSync(dir, { recursive: true });
net.createServer((sock) => {
  let buf = "", inData = false, data = "";
  sock.write("220 sink\r\n");
  sock.on("data", (c) => {
    buf += c.toString("utf8");
    let i;
    while ((i = buf.indexOf("\r\n")) >= 0) {
      const line = buf.slice(0, i); buf = buf.slice(i + 2);
      if (inData) {
        if (line === ".") { inData = false; fs.writeFileSync(`${dir}/${Date.now()}-${Math.random().toString(36).slice(2, 7)}.eml`, data); data = ""; sock.write("250 ok\r\n"); }
        else data += line + "\n";
        continue;
      }
      const u = line.toUpperCase();
      if (u.startsWith("EHLO") || u.startsWith("HELO")) sock.write("250-sink\r\n250 OK\r\n");
      else if (u.startsWith("DATA")) { inData = true; sock.write("354 go\r\n"); }
      else if (u.startsWith("QUIT")) { sock.write("221 bye\r\n"); sock.end(); }
      else sock.write("250 ok\r\n");
    }
  });
  sock.on("error", () => {});
}).listen(2526, "127.0.0.1", () => console.log("smtp sink on 2526"));
