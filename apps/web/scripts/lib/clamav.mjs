import net from "node:net";

export function scanWithClam(buffer, host, port) {
  return new Promise((resolve, reject) => {
    const socket = net.createConnection({ host, port, timeout: 30_000 });
    let response = "";
    socket.on("connect", () => {
      socket.write("zINSTREAM\0");
      for (let offset = 0; offset < buffer.length; offset += 64 * 1024) {
        const chunk = buffer.subarray(offset, offset + 64 * 1024);
        const size = Buffer.alloc(4);
        size.writeUInt32BE(chunk.length);
        socket.write(size);
        socket.write(chunk);
      }
      socket.end(Buffer.alloc(4));
    });
    socket.on("data", (data) => {
      response += data.toString("utf8");
    });
    socket.on("timeout", () => socket.destroy(new Error("clamd timeout")));
    socket.on("error", reject);
    socket.on("close", () => {
      const result = response.replaceAll("\0", "").trim();
      if (result.endsWith("OK")) {
        resolve({ details: "ClamAV: clean", status: "clean" });
      } else if (result.includes("FOUND")) {
        resolve({
          details: `ClamAV: ${result.slice(0, 450)}`,
          status: "rejected",
        });
      } else {
        reject(new Error(`Unexpected clamd response: ${result}`));
      }
    });
  });
}
