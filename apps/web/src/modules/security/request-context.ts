import { createHash, createHmac } from "node:crypto";

const SENSITIVE_KEY = /authorization|cookie|password|secret|token|binary/i;
const UUID_PATTERN =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

export function requestId(value?: string | null): string {
  return value && UUID_PATTERN.test(value) ? value : crypto.randomUUID();
}

export function redactLogContext(
  value: Record<string, unknown>,
): Record<string, unknown> {
  return Object.fromEntries(
    Object.entries(value).map(([key, item]) => [
      key,
      SENSITIVE_KEY.test(key) ? "[REDACTED]" : item,
    ]),
  );
}

export function structuredLog(
  event: string,
  requestIdValue: string,
  context: Record<string, unknown> = {},
) {
  console.info(
    JSON.stringify({
      event,
      requestId: requestIdValue,
      ...redactLogContext(context),
    }),
  );
}

export function subjectHash(subject: string, pepper?: string): string {
  return pepper
    ? createHmac("sha256", pepper).update(subject).digest("hex")
    : createHash("sha256").update(subject).digest("hex");
}
