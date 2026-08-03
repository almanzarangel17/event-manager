import { scanWithClam } from "./lib/clamav.mjs";

const host = process.env.CLAMAV_HOST ?? "127.0.0.1";
const port = Number(process.env.CLAMAV_PORT ?? "3310");
const harmless = await scanWithClam(
  Buffer.from("campaign-control"),
  host,
  port,
);
if (harmless.status !== "clean") throw new Error("Clean fixture was rejected");

// Standard anti-malware test signature, assembled to avoid accidental scanning
// of this source file as a real payload.
const testSignature = [
  "X5O!P%@AP[4\\PZX54(P^)7CC)7}$",
  "EICAR-STANDARD-ANTIVIRUS-TEST-FILE!",
  "$H+H*",
].join("");
const detected = await scanWithClam(Buffer.from(testSignature), host, port);
if (detected.status !== "rejected") {
  throw new Error("ClamAV did not reject the antivirus test fixture");
}

console.log(
  "ClamAV verification passed: clean allowed, test signature rejected.",
);
